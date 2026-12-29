import UIKit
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
    /// The last ten minutes, to know where the car was left.
    static private(set) var track: [CLLocation] = []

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
        Self.track.append(p); if Self.track.count > 700 { Self.track.removeFirst(100) }
        Parked.shared.moving(p.speed)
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
    private var best: [String: AVSpeechSynthesisVoice] = [:]
    private var queue = Set<ObjectIdentifier>()
    /// True while the assistant is listening: then the microphone must not be disturbed.
    var hearing: () -> Bool = { false }

    private func open(_ go: @escaping () -> Void) { if hearing() { go() } else { Sound.shared.speak(go) } }
    var active: Bool { opening || s.isSpeaking || !queue.isEmpty || player?.isPlaying == true || clip != nil || coming > 0 || !clips.isEmpty }
    private func close() { if !active && !hearing() { Sound.shared.release() } }
    /// The best installed voice: premium, then enhanced, then the built-in one.
    static func pick(_ lang: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis.voice") }
        return all.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: lang)
    }
    func refresh() { best = [:] }
    /// Pieces of one sentence arrive one after the other, each in its own language, and are queued.
    func say(_ t: String, lang: String) {
        let u = AVSpeechUtterance(string: t)
        if best[lang] == nil { best[lang] = Self.pick(lang) }
        u.voice = best[lang] ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.preUtteranceDelay = 0
        u.postUtteranceDelay = 0
        if lang == "de-DE" { u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95 }
        queue.insert(ObjectIdentifier(u))
        let me = turn
        open { [weak self] in if self?.turn == me { self?.s.speak(u) } }
    }
    func stop() {
        dog?.invalidate(); asked = nil
        turn += 1; coming = 0; clips = []; opening = false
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
    private var asked: Date?
    private var dog: Timer?
    private var opening = false
    /// Speaks. Each part has its language; the same voice says all of them.
    /// All parts of one sentence are joined into one piece of sound before it starts, so nothing can tear it apart.
    func talk(_ parts: [Part], voice: Int) {
        if Sound.shared.blocked { Sound.shared.missed = true; Log.add("not said, a call has the sound"); return }
        guard voice >= 0, natural.usable else { parts.forEach { say($0.text, lang: $0.lang) }; return }
        let me = turn
        if !active { asked = Date() }
        var sentences: [[Part]] = [[]]
        for p in parts {
            sentences[sentences.count - 1].append(p)
            if let e = p.words.trimmingCharacters(in: .whitespaces).last, ".?!".contains(e) { sentences.append([]) }
        }
        for g in sentences where !g.isEmpty {
            coming += 1
            var got: [Data?] = [], gave = false
            // a sentence that comes late is worse than one in the plain voice
            func late() {
                guard self.turn == me, got.count < g.count, !gave else { return }
                if self.clip != nil || self.opening || !self.clips.isEmpty || self.s.isSpeaking { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: late); return }
                gave = true; self.coming -= 1; Log.add("own voice too slow, Apple's voice says it"); g.forEach { self.say($0.text, lang: $0.lang) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: late)
            for p in g {
                natural.make(p.words, p.accent, voice, wanted: { [weak self] in self?.turn == me && !gave }) { [weak self] d in
                    guard let self, self.turn == me, !gave else { return }
                    got.append(d)
                    guard got.count == g.count else { return }
                    self.coming -= 1
                    let all = got.compactMap { $0 }
                    if all.count == g.count { self.clips.append(Natural.join(all)) } else { g.forEach { self.say($0.text, lang: $0.lang) } }
                    self.next()
                }
            }
        }
    }
    private func next() {
        guard clip == nil, !opening, queue.isEmpty else { return }
        guard !clips.isEmpty else {
            if coming == 0, queue.isEmpty { close(); onQuiet?() }
            return
        }
        opening = true
        let me = turn
        open { [weak self] in
            guard let self, self.turn == me else { return }
            self.opening = false
            guard self.clip == nil, !self.clips.isEmpty else { return }
            guard let c = try? AVAudioPlayer(data: self.clips.removeFirst()) else { self.next(); return }
            self.clip = c
            c.delegate = self
            c.prepareToPlay()
            if let a = self.asked { self.asked = nil; Log.add("voice starts \(Int(Date().timeIntervalSince(a) * 1000)) ms after it was asked, \(String(format: "%.1f", c.duration)) s") }
            if !c.play() { Log.add("voice could not play"); self.clip = nil; self.next(); return }
            self.dog?.invalidate()
            self.dog = Timer.scheduledTimer(withTimeInterval: c.duration + 0.8, repeats: false) { [weak self] _ in
                guard let self, self.clip === c else { return }
                Log.add("voice did not finish, going on"); self.clip = nil; self.next()
            }
        }
    }
    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        DispatchQueue.main.async { if p === self.clip { self.clip = nil; self.next() } }
    }
    func beep(_ f: Double, _ n: Int) {
        player = try? AVAudioPlayer(data: Self.tone(f, max(1, min(8, n))))
        open { [weak self] in self?.player?.play() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 * Double(n) + 0.3) { [weak self] in self?.close() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async {
            guard self.queue.remove(ObjectIdentifier(u)) != nil else { return }
            if self.queue.isEmpty { if !self.clips.isEmpty || self.coming > 0 { self.next() } else { self.close(); self.onQuiet?() } }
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
    /// best German text, other readings, a second English reading
    var onAgain: ((String, [String], [String]) -> Void)?
    var onWake: (() -> Void)?
    private let mic = Mic()
    private var task: SFSpeechRecognitionTask?
    private var req: SFSpeechAudioBufferRecognitionRequest?
    private var second: SFSpeechRecognitionTask?
    private var turnB = 0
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
    let siren = Siren()
    private var plain = false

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
        guard let r = Self.hearing(["en-IN", "en-GB", "en-US"]) else { Log.add("speech recognition is not available"); fail(); return }
        Sound.shared.listen()
        text = ""; words = []; tape = []; ending = false; turn += 1
        let me = turn
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.shouldReportPartialResults = true
        q.taskHint = .dictation
        q.contextualStrings = ["navigate to", "petrol pump", "charging station", "take me home", "continue my trip", "Yatra", "Navi"] + names
        if r.supportsOnDeviceRecognition && !Net.up { q.requiresOnDeviceRecognition = true }
        req = q
        guard mic.start({ [weak self] b in
            q.append(b)
            if let c = b.copy2() { DispatchQueue.main.async { if let self, self.turn == me, self.tape.count < 1500 { self.tape.append(c) } } }
        }) else { fail(); return }
        Log.add("listening, \(r.locale.identifier), \(Sound.route)")
        task = r.recognitionTask(with: q) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.turn == me, self.task != nil else { return }
                if let res {
                    let t = res.bestTranscription.formattedString
                    if !t.isEmpty {
                        self.text = t
                        self.words = res.bestTranscription.segments.map { ($0.substring, $0.timestamp) }
                    }
                    if !self.ending {
                        self.onText?(self.text, false, [])
                        // a place is often said in two parts, with a short pause before the town or the number
                        let l = self.text.lowercased()
                        let w = l.split(separator: " "), open = ["to", "in", "at", "the", "of", "near", "and", "am", "my", "a", "number", "from"].contains(w.last.map(String.init) ?? "")
                        let place = l.range(of: "\\b(to|navigate|drive|take|find|going|yatra|navi)\\b", options: .regularExpression) != nil
                        self.wait(open ? 2.4 : place ? (w.count < 4 ? 2.2 : 1.5) : w.count < 3 ? 1.1 : 0.9)
                    }
                }
                if let err, self.text.isEmpty { Log.add("hearing: \(err.localizedDescription)") }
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
        mic.stop()
        req?.endAudio()
        // the own ear starts at once, while the other one still thinks
        let me = turn; DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in if let self, self.turn == me, OwnEar.shared.state == "ready" { self.own(nil) } }
        quiet = Timer.scheduledTimer(withTimeInterval: text.isEmpty ? 0.3 : 0.8, repeats: false) { [weak self] _ in self?.done() }
    }
    private func done() {
        guard task != nil else { return }
        quiet?.invalidate(); quiet = nil
        mic.stop()
        let t = task; task = nil; req = nil
        t?.cancel()
        closeMic()
        onText?(text, true, words)
        startGuard()
    }
    private func closeMic() {
        Sound.shared.release()
    }

    /// The last recording as sounds.
    func own(_ done: OwnEar.Heard?) { OwnEar.shared.hear(tape, turn: turn, done) }
    func keep(_ name: String) { OwnEar.keep(tape, name) }
    /// Plays the last recording, from a given second, to the German recogniser.
    func hearAgain(from: Double, names: [String]) {
        second?.cancel(); second = nil
        guard !tape.isEmpty else { onAgain?("", [], []); return }
        // three ears at once: the older German one, and the new speech engine of iOS 26 in German and in Indian English
        turnB += 1; let me = turnB, tape = self.tape, t00 = CACurrentMediaTime()
        var old: [String]?, neu: [String]?, en: [String]?, sent = false
        let send = { [weak self] in
            guard let self, !sent, self.turnB == me else { return }
            sent = true
            let a = old ?? [], b = neu ?? []
            Log.add(String(format: "ears after %.1f s: older %d, new %d, English %d", CACurrentMediaTime() - t00, a.count, b.count, (en ?? []).count))
            var all = [String](); for i in 0..<6 { if i < b.count { all.append(b[i]) }; if i < a.count { all.append(a[i]) } }
            var seen = Set<String>(); all = all.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            self.onAgain?(all.first ?? "", Array(all.dropFirst().prefix(7)), en ?? [])
        }
        let look = { if old != nil && neu != nil && en != nil { send() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6, execute: send)
        NewEar.hear(tape, "de-DE", names, from) { neu = $0; look() }
        NewEar.hear(tape, "en-IN", names, 0) { en = $0; look() }
        guard let r = Self.hearing(["de-DE", "de-AT", "de-CH"]) else { old = []; look(); return }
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
                _ = self
                old = res.map { [$0.bestTranscription.formattedString] + $0.transcriptions.prefix(6).map(\.formattedString) } ?? []
                look()
            }
        }
    }

    // MARK: hands-free, only with recognition on the phone itself

    static var canWake: Bool { SFSpeechRecognizer(locale: Locale(identifier: "en-IN"))?.supportsOnDeviceRecognition == true || SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true }
    func handsFree(_ on: Bool) {
        if !on {
            let was = wake
            wake = false; stopGuard(); Sound.shared.wake = false
            if was, task == nil { closeMic(); startGuard() }
            return
        }
        allowed { ok in
            guard ok, Self.canWake else { return }
            self.wake = true; Sound.shared.wake = true; self.startGuard()
        }
    }
    /// Sirens use the same microphone.
    func sirens(_ k: Int) {
        guard k != Sound.shared.siren else { return }
        if k == 0 { Sound.shared.siren = 0; stopGuard(); siren.reset(); if wake { startGuard() } else if task == nil { closeMic() }; return }
        AVAudioSession.sharedInstance().requestRecordPermission { ok in
            DispatchQueue.main.async { guard ok else { return }; Sound.shared.siren = k; self.stopGuard(); self.startGuard(); Log.add("listening for sirens: \(Sound.shared.sirenOK)") }
        }
    }
    private func startGuard() {
        guard wake || Sound.shared.siren > 0, task == nil, guardTask == nil, !plain else { return }
        let hear = Sound.shared.sirenOK, siren = self.siren
        if hear && !Sound.shared.wakeOK {
            if Sound.shared.busy() { later(1.5); return }
            if Sound.shared.blocked { later(20); return }
            Sound.shared.wait()
            plain = mic.start { siren.hear($0) }
            if !plain { later(10) }
            return
        }
        guard let r = ["en-IN", "en-US"].compactMap({ SFSpeechRecognizer(locale: Locale(identifier: $0)) }).first(where: { $0.supportsOnDeviceRecognition && $0.isAvailable }) else { later(10); return }
        if Sound.shared.busy() { later(1.5); return }
        guard Sound.shared.wakeOK else { return }
        if UIApplication.shared.applicationState == .background || Sound.shared.blocked { later(20); return }
        Sound.shared.wait()
        let q = SFSpeechAudioBufferRecognitionRequest()
        q.requiresOnDeviceRecognition = true
        q.shouldReportPartialResults = true
        q.contextualStrings = ["Hey Yatra", "Yatra", "Hey Navi", "Navi"]
        guard mic.start({ b in q.append(b); if hear { siren.hear(b) } }) else { later(10); return }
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
    /// How this driver's "Hey Yatra" is usually written down, from the voice lesson.
    static var own: [String] = []
    var recording: Data? { Cloud.wav(tape) }
    static func called(_ t: String) -> Bool {
        if own.contains(where: { $0.count > 4 && t.contains($0) }) { return true }
        return t.range(of: "\\b(hey|hay|hi|he|hello|ok|okay) ?(navi|navy|nabi|navvy|navies|naavi|nav|nubby|yatra|yathra|yaatra|yatre|yatri|jatra|yatta|yachtra|yara|yatara|jathra|\\w?h?[aeiou]{1,2}t+h?[aeiou]?r+[aeiou]h?|chatra|yadra|yaathra)\\b", options: .regularExpression) != nil
    }
    /// The car was connected or left.
    func carChanged() {
        stopGuard()
        if Sound.shared.listening { startGuard() }
    }
    private func later(_ s: Double) {
        again?.invalidate()
        again = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.startGuard() }
    }
    private func stopGuard() {
        again?.invalidate(); again = nil
        if plain { plain = false; mic.stop() }
        guard guardTask != nil else { return }
        let t = guardTask; guardTask = nil; watch += 1
        guardReq?.endAudio(); guardReq = nil
        t?.cancel()
        mic.stop()
    }
}

extension AVAudioPCMBuffer {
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
    private static let m: NWPathMonitor = {
        let m = NWPathMonitor()
        m.pathUpdateHandler = { _ in DispatchQueue.main.async { Net.tell() } }
        m.start(queue: .global(qos: .utility))
        return m
    }()
    /// Internet there? Is it mobile data (or low data mode), which costs volume?
    static var onChange: ((Bool, Bool) -> Void)?
    static func tell() { let p = m.currentPath; onChange?(p.status == .satisfied, p.isExpensive || p.isConstrained) }
    static func start() { _ = m }
    static var up: Bool { m.currentPath.status == .satisfied }
}

/// Apple's language model inside newer iPhones, for free questions. Works without internet.
final class Brain {
    static let rules = """
    You are Yatra, the voice assistant of a car navigation app in Germany. The driver speaks Indian English. \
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
    /// The assistant without internet: the same powers, one action at a time.
    func plan(_ q: String, _ facts: String, _ pic: CGImage?, _ done: @escaping (String?) -> Void) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { done(nil); return }
            Task {
                var out: String?
                do {
                    let s = LanguageModelSession(instructions: Plan.rules), text = "Facts: \(facts)\nThe driver says: \(q)"
                    let p: Plan
                    if #available(iOS 27.0, *), let pic {
                        p = try await s.respond(to: Prompt { text; Attachment(pic) }, generating: Plan.self, options: GenerationOptions(temperature: 0)).content
                    } else {
                        p = try await s.respond(to: text, generating: Plan.self, options: GenerationOptions(temperature: 0)).content
                    }
                    out = p.json
                } catch { Log.add("phone brain: \(String("\(error)".prefix(200)))") }
                let o = out
                await MainActor.run { done(o) }
            }
            return
        }
        #endif
        done(nil)
    }
    /// All readings of one sentence together: the place, written as on a German map. The page checks it against what was heard.
    func place(_ heard: [String], _ near: [String], _ done: @escaping (String) -> Void) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { done(""); return }
            Task {
                let s = LanguageModelSession(instructions: """
                Speech recognition wrote down one spoken destination in Germany several times, with mistakes. The speaker has an Indian English accent. \
                Work out which German place, street or shop was said. Answer only with that destination, in correct German spelling, \
                with house number and town if they were said. Never add a town or number that nobody said. No explanation.
                """)
                let a = try? await s.respond(to: "Readings: " + heard.prefix(7).joined(separator: " / ") + "\nTowns nearby: " + near.prefix(45).joined(separator: ", "), options: GenerationOptions(temperature: 0))
                await MainActor.run { done(a?.content ?? "") }
            }
            return
        }
        #endif
        done("")
    }
    static var ready: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return "\(SystemLanguageModel.default.availability)" }
        #endif
        return "none"
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct Plan {
    static let rules = """
    You are Yatra, the voice of a car navigation app in Germany. The driver is Indian and speaks Indian English, and does not know German traffic rules. \
    Decide if the driver wants the app to do something (then choose the action and leave say empty) or asks a question (then action is answer, and say is the answer). \
    say is read aloud: simple English, at most two short sentences. Put German names into [[double brackets]]. \
    Never say that it is safe, that the way is free, or that the driver can go. Never contradict the traffic light in the facts. If you do not know something, say so.
    """
    @Guide(description: "What the app should do. answer if the driver only asks or talks")
    var action: Act
    @Guide(description: "For nearby: the kind of place. For info: arrival_time, distance_left, next_turn, which_lane, destination, my_speed, speed_limit, last_sign, where_am_i, traffic, weather, saved_trips or time. For control: mute, unmute, start_navigation, stop_navigation, other_route, continue_old_trip, show_camera, show_map, big_map, small_map, repeat, missed_turn_new_way, go_to_parked_car, go_home, go_to_work, that_was_wrong, teach_my_voice, share_log or open_settings. For setting: its id. Otherwise empty")
    var what: String
    @Guide(description: "For setting: the new value. Otherwise empty")
    var value: String
    @Guide(description: "For navigate, add_stop and save_place: street, shop or place in German spelling. Otherwise empty")
    var place: String
    @Guide(description: "The town, only if the driver said one")
    var town: String
    @Guide(description: "House number or number of the choice, only if said")
    var number: String
    @Guide(description: "The spoken answer. Empty for an action")
    var say: String

    @Generable
    enum Act: String { case answer, navigate, add_stop, nearby, yes, no, pick, info, control, setting, save_place, remember, forget }

    var json: String {
        let a: [[String: Any]] = action == .answer ? [] : [["do": action.rawValue, "what": what, "value": value, "place": place, "town": town, "number": number]]
        let d = (try? JSONSerialization.data(withJSONObject: ["heard": "", "actions": a, "say": say])) ?? Data()
        return String(decoding: d, as: UTF8.self)
    }
}
#endif
