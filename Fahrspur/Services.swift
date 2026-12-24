import Network
#if canImport(FoundationModels)
import FoundationModels
#endif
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
final class Voice: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let s = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    override init() { super.init(); s.delegate = self }

    /// Called when everything queued has been spoken.
    var onQuiet: (() -> Void)?
    /// While the wake word is on, the microphone stays open and the speaker shares its audio session.
    var micOpen = false
    private var best: [String: AVSpeechSynthesisVoice] = [:]
    private var queue = Set<ObjectIdentifier>()
    /// True while the assistant is listening: then the microphone must not be disturbed.
    var hearing: () -> Bool = { false }

    private func open() {
        if hearing() { return }
        let a = AVAudioSession.sharedInstance()
        if micOpen {
            try? a.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        }
        try? a.setActive(true)
    }
    private func close() {
        if s.isSpeaking || !queue.isEmpty || hearing() || player?.isPlaying == true || clip != nil || coming > 0 || !clips.isEmpty { return }
        if micOpen {
            try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    /// The best installed voice: premium, then enhanced, then the built-in one.
    static func pick(_ lang: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis.voice") }
        return all.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: lang)
    }
    func refresh() { best = [:] }
    /// Pieces of one sentence arrive one after the other, each in its own language, and are queued.
    func say(_ t: String, lang: String) {
        open()
        let u = AVSpeechUtterance(string: t)
        if best[lang] == nil { best[lang] = Self.pick(lang) }
        u.voice = best[lang] ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.preUtteranceDelay = 0
        u.postUtteranceDelay = 0
        if lang == "de-DE" { u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95 }
        queue.insert(ObjectIdentifier(u))
        s.speak(u)
    }
    func stop() {
        turn += 1; coming = 0; clips = []
        clip?.delegate = nil; clip?.stop(); clip = nil
        queue = []; s.stopSpeaking(at: .immediate)
        DispatchQueue.main.async { self.close() }
    }

    // MARK: the natural voice, made on the phone by a neural network

    struct Part { let lang, text, words, accent: String }
    let natural = Natural()
    private var clip: AVAudioPlayer?
    private var clips: [Data] = []
    private var coming = 0
    private var turn = 0
    /// Speaks one sentence. Each part has its language; the same voice says all of them.
    func talk(_ parts: [Part], voice: Int) {
        guard voice >= 0, natural.usable else { parts.forEach { say($0.text, lang: $0.lang) }; return }
        let me = turn
        for p in parts {
            coming += 1
            natural.make(p.words, p.accent, voice, wanted: { [weak self] in self?.turn == me }) { [weak self] d in
                guard let self, self.turn == me else { return }
                self.coming -= 1
                if let d { self.clips.append(d) } else { self.say(p.text, lang: p.lang) }
                self.next()
            }
        }
    }
    private func next() {
        guard clip == nil else { return }
        guard !clips.isEmpty else {
            if coming == 0, queue.isEmpty { close(); onQuiet?() }
            return
        }
        open()
        guard let c = try? AVAudioPlayer(data: clips.removeFirst()) else { next(); return }
        clip = c
        c.delegate = self
        if !c.play() { clip = nil; next() }
    }
    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        DispatchQueue.main.async { if p === self.clip { self.clip = nil; self.next() } }
    }
    func beep(_ f: Double, _ n: Int) {
        open()
        player = try? AVAudioPlayer(data: Self.tone(f, max(1, min(8, n))))
        player?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 * Double(n) + 0.3) { [weak self] in self?.close() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async {
            guard self.queue.remove(ObjectIdentifier(u)) != nil else { return }
            if self.queue.isEmpty { self.close(); self.onQuiet?() }
        }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { DispatchQueue.main.async { self.queue.remove(ObjectIdentifier(u)); self.close() } }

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

/// Listens for a command in Indian English and keeps the recording,
/// so that a German recogniser can hear the place name in it again.
final class Ears {
    /// text, finished, words with their start time in seconds
    var onText: ((String, Bool, [(String, Double)]) -> Void)?
    var onAgain: ((String) -> Void)?
    var onWake: (() -> Void)?
    var onOpen: ((Bool) -> Void)?
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var req: SFSpeechAudioBufferRecognitionRequest?
    private var second: SFSpeechRecognitionTask?
    private var quiet: Timer?
    private var text = ""
    private var words: [(String, Double)] = []
    private var tape: [AVAudioPCMBuffer] = []
    private var ending = false
    private var turn = 0
    private var asked = false
    var active: Bool { asked || task != nil }
    // wake word
    private var wake = false
    private var guardTask: SFSpeechRecognitionTask?
    private var guardReq: SFSpeechAudioBufferRecognitionRequest?
    private var again: Timer?
    private var watch = 0

    static func hearing(_ ids: [String]) -> SFSpeechRecognizer? {
        for i in ids { if let r = SFSpeechRecognizer(locale: Locale(identifier: i)), r.isAvailable { return r } }
        return nil
    }
    private func allowed(_ f: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { a in
            AVAudioSession.sharedInstance().requestRecordPermission { ok in
                DispatchQueue.main.async { f(a == .authorized && ok) }
            }
        }
    }
    /// The phone's own microphone; Bluetooth stays on the good music channel.
    private func openMic(duck: Bool) -> Bool {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [duck ? .duckOthers : .mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        do { try s.setActive(true) } catch { return false }
        return true
    }

    func listen(_ names: [String]) {
        if task != nil { finish(); return }
        asked = true
        allowed { ok in
            if ok { self.begin(names) } else { self.onText?("", true, []) }
            self.asked = false
        }
    }
    private func begin(_ names: [String]) {
        if task != nil { return }
        stopGuard()
        guard let r = Self.hearing(["en-IN", "en-GB", "en-US"]), openMic(duck: true) else { fail(); return }
        text = ""; words = []; tape = []; ending = false; turn += 1
        let me = turn
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.shouldReportPartialResults = true
        q.taskHint = .dictation
        q.contextualStrings = ["navigate to", "petrol pump", "charging station", "take me home", "continue my trip", "Navi"] + names
        if r.supportsOnDeviceRecognition && !Net.up { q.requiresOnDeviceRecognition = true }
        req = q
        let n = engine.inputNode, f = n.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { fail(); return }
        n.removeTap(onBus: 0)
        n.installTap(onBus: 0, bufferSize: 1024, format: f) { [weak self] b, _ in
            q.append(b)
            if let c = b.copy2() { DispatchQueue.main.async { if let self, self.turn == me, self.tape.count < 1500 { self.tape.append(c) } } }
        }
        engine.prepare()
        do { try engine.start() } catch { fail(); return }
        task = r.recognitionTask(with: q) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.turn == me, self.task != nil else { return }
                if let res {
                    let t = res.bestTranscription.formattedString
                    if !t.isEmpty {
                        self.text = t
                        self.words = res.bestTranscription.segments.map { ($0.substring, $0.timestamp) }
                    }
                    if !self.ending { self.onText?(self.text, false, []); self.wait(1.3) }
                }
                if err != nil || res?.isFinal == true { self.done() }
            }
        }
        wait(6)
    }
    private func fail() { closeMic(); onText?("", true, []); startGuard() }
    private func wait(_ s: Double) {
        quiet?.invalidate()
        quiet = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.finish() }
    }
    /// Stop recording, then give the recogniser a moment for its final text with word times.
    func finish() {
        guard task != nil, !ending else { return }
        ending = true
        quiet?.invalidate()
        engine.stop(); engine.inputNode.removeTap(onBus: 0)
        req?.endAudio()
        quiet = Timer.scheduledTimer(withTimeInterval: text.isEmpty ? 0.3 : 1.2, repeats: false) { [weak self] _ in self?.done() }
    }
    private func done() {
        guard task != nil else { return }
        quiet?.invalidate(); quiet = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        let t = task; task = nil; req = nil
        t?.cancel()
        closeMic()
        onText?(text, true, words)
        startGuard()
    }
    private func closeMic() {
        if wake { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Plays the last recording, from a given second, to the German recogniser.
    func hearAgain(from: Double, names: [String]) {
        second?.cancel(); second = nil
        guard !tape.isEmpty, let r = Self.hearing(["de-DE", "de-AT", "de-CH"]) else { onAgain?(""); return }
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.shouldReportPartialResults = false
        q.taskHint = .search
        q.contextualStrings = names
        if r.supportsOnDeviceRecognition && !Net.up { q.requiresOnDeviceRecognition = true }
        var t = 0.0
        for b in tape {
            let d = Double(b.frameLength) / b.format.sampleRate
            if t + d > from { q.append(b) }
            t += d
        }
        q.endAudio()
        var open = true
        second = r.recognitionTask(with: q) { [weak self] res, err in
            DispatchQueue.main.async {
                guard open, res?.isFinal == true || err != nil else { return }
                open = false
                self?.onAgain?(res?.bestTranscription.formattedString ?? "")
            }
        }
    }

    // MARK: hands-free, only with recognition on the phone itself

    static var canWake: Bool { SFSpeechRecognizer(locale: Locale(identifier: "en-IN"))?.supportsOnDeviceRecognition == true || SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true }
    func handsFree(_ on: Bool) {
        if !on {
            let was = wake
            wake = false; stopGuard(); onOpen?(false)
            if was, task == nil { closeMic() }
            return
        }
        allowed { ok in
            guard ok, Self.canWake else { return }
            self.wake = true; self.onOpen?(true); self.startGuard()
        }
    }
    private func startGuard() {
        guard wake, task == nil, guardTask == nil else { return }
        guard let r = ["en-IN", "en-US"].compactMap({ SFSpeechRecognizer(locale: Locale(identifier: $0)) }).first(where: { $0.supportsOnDeviceRecognition && $0.isAvailable }), openMic(duck: false) else { later(10); return }
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.requiresOnDeviceRecognition = true
        q.shouldReportPartialResults = true
        q.contextualStrings = ["Hey Navi", "Navi"]
        let n = engine.inputNode, f = n.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { later(10); return }
        n.removeTap(onBus: 0)
        n.installTap(onBus: 0, bufferSize: 2048, format: f) { b, _ in q.append(b) }
        engine.prepare()
        do { try engine.start() } catch { later(10); return }
        guardReq = q
        watch += 1
        let me = watch
        guardTask = r.recognitionTask(with: q) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.watch == me, self.guardTask != nil else { return }
                if let t = res?.bestTranscription.formattedString.lowercased(), Self.called(t) {
                    self.stopGuard(); self.onWake?(); self.later(8); return
                }
                if err != nil || res?.isFinal == true { self.stopGuard(); self.later(err == nil ? 0.2 : 2) }
            }
        }
        // one recognition may not run for ever
        again = Timer.scheduledTimer(withTimeInterval: 50, repeats: false) { [weak self] _ in self?.stopGuard(); self?.startGuard() }
    }
    static func called(_ t: String) -> Bool {
        t.range(of: "\\b(hey|hay|hi|he|hello|ok|okay) ?(navi|navy|nabi|navvy|navies|naavi|nav|nubby)\\b", options: .regularExpression) != nil
    }
    private func later(_ s: Double) {
        again?.invalidate()
        again = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.startGuard() }
    }
    private func stopGuard() {
        again?.invalidate(); again = nil
        guard guardTask != nil else { return }
        let t = guardTask; guardTask = nil; watch += 1
        guardReq?.endAudio(); guardReq = nil
        t?.cancel()
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }
}

private extension AVAudioPCMBuffer {
    /// The microphone reuses its buffers, so keep an own copy.
    func copy2() -> AVAudioPCMBuffer? {
        guard let c = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength), let a = floatChannelData, let b = c.floatChannelData else { return nil }
        c.frameLength = frameLength
        for i in 0..<Int(format.channelCount) { memcpy(b[i], a[i], Int(frameLength) * MemoryLayout<Float>.size * (format.isInterleaved ? Int(format.channelCount) : 1)); if format.isInterleaved { break } }
        return c
    }
}

/// Is there internet?
enum Net {
    private static let m: NWPathMonitor = { let m = NWPathMonitor(); m.start(queue: .global(qos: .utility)); return m }()
    static func start() { _ = m }
    static var up: Bool { m.currentPath.status == .satisfied }
}

/// Apple's language model inside newer iPhones, for free questions. Works without internet.
final class Brain {
    static let rules = """
    You are Navi, the voice assistant of a car navigation app in Germany. The driver speaks Indian English. \
    Answer in simple English, in at most two short sentences, because the answer is read aloud while driving. No lists, no symbols. \
    If the driver wants the app to do something, answer only with DO: and one of these commands: \
    navigate to PLACE, take me home, take me to work, find a petrol station, find a charging station, find a car park, find a restaurant, find a cafe, find a toilet, \
    how much time is left, how far is it, speed limit, traffic ahead, find another route, next turn, where am i, weather, mute, unmute, show the camera, show the road view, continue my trip, stop navigation. \
    If you are not sure about a fact, say that you do not know. Never invent traffic, prices or opening hours.
    """
    func ask(_ q: String, _ facts: String, _ done: @escaping (String?) -> Void) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { done(nil); return }
            Task {
                let s = LanguageModelSession(instructions: Self.rules)
                let a = try? await s.respond(to: "Facts from the car: \(facts)\nThe driver says: \(q)")
                await MainActor.run { done(a?.content) }
            }
            return
        }
        #endif
        done(nil)
    }
    static var ready: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return "\(SystemLanguageModel.default.availability)" }
        #endif
        return "none"
    }
}
