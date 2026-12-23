import Foundation
import CoreLocation
import AVFoundation
import Speech

final class Place: NSObject, CLLocationManagerDelegate {
    var onFix: ((String) -> Void)?
    var onError: ((Int) -> Void)?
    var onSpeed: ((Double) -> Void)?
    private let m = CLLocationManager()
    private var wanted = false

    override init() {
        super.init()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        m.activityType = .automotiveNavigation
        m.pausesLocationUpdatesAutomatically = false
    }
    func start() {
        wanted = true
        switch m.authorizationStatus {
        case .notDetermined: m.requestWhenInUseAuthorization()
        case .denied, .restricted: onError?(1)
        default: m.startUpdatingLocation()
        }
    }
    func stop() { wanted = false; m.stopUpdatingLocation() }
    func driving(_ on: Bool) {
        let ok = m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways
        m.allowsBackgroundLocationUpdates = on && ok
        m.showsBackgroundLocationIndicator = on
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if wanted && m.authorizationStatus != .notDetermined { start() }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let p = l.last, p.horizontalAccuracy >= 0 else { return }
        onSpeed?(max(0, p.speed))
        let v = p.speed >= 0 ? "\(p.speed)" : "null", h = p.course >= 0 ? "\(p.course)" : "null"
        onFix?("{latitude:\(p.coordinate.latitude),longitude:\(p.coordinate.longitude),accuracy:\(p.horizontalAccuracy),speed:\(v),heading:\(h),t:\(Int(p.timestamp.timeIntervalSince1970 * 1000))}")
    }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
        if (e as? CLError)?.code == .denied { onError?(1) }
    }
}

/// Spoken directions. Music gets quieter while the voice speaks.
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let s = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    override init() { super.init(); s.delegate = self }

    private func open() {
        let a = AVAudioSession.sharedInstance()
        try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? a.setActive(true)
    }
    private func close() {
        if s.isSpeaking || player?.isPlaying == true { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    func say(_ t: String, lang: String) {
        open()
        let u = AVSpeechUtterance(string: t)
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang }
        u.voice = all.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: lang)
        s.speak(u)
    }
    func stop() { s.stopSpeaking(at: .immediate) }
    func beep(_ f: Double, _ n: Int) {
        open()
        player = try? AVAudioPlayer(data: Self.tone(f, max(1, min(8, n))))
        player?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 * Double(n) + 0.3) { [weak self] in self?.close() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { DispatchQueue.main.async { self.close() } }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { DispatchQueue.main.async { self.close() } }

    private static func tone(_ f: Double, _ n: Int) -> Data {
        let r = 22050, c = r * 16 / 100 * n
        var d = Data()
        func w32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func w16(_ v: Int) { withUnsafeBytes(of: Int16(truncatingIfNeeded: v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); w32(36 + c * 2); d.append(contentsOf: Array("WAVEfmt ".utf8)); w32(16); w16(1); w16(1); w32(r); w32(r * 2); w16(2); w16(16)
        d.append(contentsOf: Array("data".utf8)); w32(c * 2)
        for i in 0..<c {
            let t = Double(i % (r * 16 / 100)) / Double(r)
            let e = t < 0.1 ? min(1, min(t, 0.1 - t) * 200) : 0
            w16(Int(sin(2 * .pi * f * t) * 14000 * e))
        }
        return d
    }
}

/// Say the destination.
final class Ears {
    var onText: ((String, Bool) -> Void)?
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var req: SFSpeechAudioBufferRecognitionRequest?
    private var quiet: Timer?
    private var text = ""

    func listen(_ lang: String) {
        if task != nil { finish(); return }
        SFSpeechRecognizer.requestAuthorization { a in
            AVAudioSession.sharedInstance().requestRecordPermission { ok in
                DispatchQueue.main.async { a == .authorized && ok ? self.begin(lang) : self.onText?("", true) }
            }
        }
    }
    private func begin(_ lang: String) {
        // Place names here are German, so German recognition fits either language.
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")), r.isAvailable else { onText?("", true); return }
        text = ""
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
        try? s.setActive(true, options: .notifyOthersOnDeactivation)
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.shouldReportPartialResults = true
        q.taskHint = .search
        req = q
        let n = engine.inputNode, f = n.outputFormat(forBus: 0)
        guard f.sampleRate > 0 else { onText?("", true); return }
        n.removeTap(onBus: 0)
        n.installTap(onBus: 0, bufferSize: 1024, format: f) { b, _ in q.append(b) }
        engine.prepare()
        do { try engine.start() } catch { onText?("", true); return }
        task = r.recognitionTask(with: q) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.task != nil else { return }
                if let res { self.text = res.bestTranscription.formattedString; self.onText?(self.text, false); self.wait(1.4) }
                if err != nil || res?.isFinal == true { self.finish() }
            }
        }
        wait(6)
    }
    private func wait(_ s: Double) {
        quiet?.invalidate()
        quiet = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.finish() }
    }
    private func finish() {
        guard task != nil else { return }
        quiet?.invalidate(); quiet = nil
        engine.stop(); engine.inputNode.removeTap(onBus: 0)
        req?.endAudio(); task?.cancel(); task = nil; req = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        onText?(text, true)
    }
}
