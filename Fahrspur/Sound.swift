import AVFoundation
import CallKit

/// One place for the phone's sound. Changing the sound mode takes half a second and cuts words,
/// so while driving it is set once and then left alone. Only if music plays, it changes to turn the music down.
final class Sound: NSObject, CXCallObserverDelegate {
    static let shared = Sound()
    private struct Mode: Equatable { var record = false, duck = false, way = 0 }
    private var now: Mode?
    private var closing: DispatchWorkItem?
    private var changes = 0
    /// Something is using the sound now.
    var busy: () -> Bool = { false }
    var busyListening: () -> Bool = { false }
    /// The wake word keeps the microphone open.
    var wake = false { didSet { if oldValue != wake { settle() } } }
    /// A drive is on: keep the sound ready the whole time.
    var hold = false { didSet { if oldValue != hold { settle() } } }
    var onLost: (() -> Void)?
    /// A call or Siri has the sound. What should have been said then is asked for again afterwards.
    private(set) var blocked = false
    var missed = false
    var onBack: ((Bool) -> Void)?
    var onCar: (() -> Void)?
    /// How the voice reaches the driver in a car. 0: over the car, which turns its own music or radio down. 1: the music of the car pauses. 2: the iPhone's own speaker.
    var carWay = 0 { didSet { if oldValue != carWay { now = nil; Log.add("voice in the car: \(["car turns music down", "car pauses music", "iPhone speaker"][min(2, max(0, carWay))])") } } }
    private var told = 0
    private var wasCar = false

    // MARK: another guide beside us, for example Waze
    /// Both speak through the car. iOS does not say who speaks, only that another app plays something. A sentence has just begun
    /// and ends soon, music goes on: so our words wait only for a sound that began a moment ago, and never longer than three seconds.
    var beside2 = false {
        didSet {
            guard oldValue != beside2 else { return }
            ear?.invalidate(); ear = nil; began = nil
            Log.add("another guide speaks too: \(beside2)")
            if beside2 { ear = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.look() } }
        }
    }
    private var ear: Timer?
    private var began: Date?
    private func look() {
        if !AVAudioSession.sharedInstance().isOtherAudioPlaying { began = nil } else if began == nil { began = Date() }
    }
    /// True while another app is in the middle of a sentence.
    private var othersTurn: Bool { if let b = began, beside2, AVAudioSession.sharedInstance().isOtherAudioPlaying { return Date().timeIntervalSince(b) < 6 }; return false }
    static var car: Bool { let a = AVAudioSession.sharedInstance(); return a.currentRoute.outputs.contains { $0.portType == .carAudio || $0.portType == .bluetoothHFP } || a.availableInputs?.contains { $0.portType == .carAudio } == true }
    /// In a car, an open microphone stops the music and turns the whole sound into a phone call. So neither the wake word nor
    /// the siren listener ever keeps it open there, whatever is set: it opens only while the driver has tapped the microphone.
    var siren = 0 { didSet { if oldValue != siren { settle() } } }
    var wakeOK: Bool { wake && !Self.car }
    var sirenOK: Bool { siren > 0 && !Self.car }
    var listening: Bool { wakeOK || sirenOK }

    // MARK: phone calls
    private let calls = CXCallObserver()
    /// A phone call is on.
    private(set) var inCall = false
    var onCall: ((Bool) -> Void)?
    private var refusals = 0, blockedAt = Date.distantPast
    func callObserver(_ o: CXCallObserver, callChanged c: CXCall) {
        let on = o.calls.contains { !$0.hasEnded && ($0.hasConnected || $0.isOutgoing) }
        guard on != inCall else { return }
        inCall = on; refusals = 0
        Log.add("phone call \(on ? "begins" : "over")")
        onCall?(on)
        // iOS does not always say that the sound is free again
        if !on { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.free() } }
    }
    private func free() {
        guard blocked, !inCall else { return }
        Log.add("sound taken back after the call")
        now = nil; blocked = false; settle(); let m = missed; missed = false; onBack?(m)
    }
    /// While a call has the sound: a guiding app may speak beside it if it does not record and does not turn the call down.
    func beside() -> Bool {
        if !inCall, blocked, Date().timeIntervalSince(blockedAt) > 20 { free(); return true }
        guard inCall else { return false }
        do {
            let a = AVAudioSession.sharedInstance()
            try a.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers])
            try a.setActive(true)
            if refusals != -1 { refusals = -1; Log.add("speaks beside the call, \(Self.route)") }
            return true
        } catch {
            if refusals < 3 { refusals = max(0, refusals) + 1; Log.add("cannot speak beside the call: \((error as NSError).code)") }
            return false
        }
    }

    private override init() {
        super.init()
        calls.setDelegate(self, queue: .main)
        let n = NotificationCenter.default
        n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] m in
            let began = (m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Log.add("sound \(began ? "interrupted" : "given back")")
            guard let self else { return }
            self.now = nil; self.blocked = began; if began { self.blockedAt = Date() }
            if began { self.onLost?() } else { self.settle(); let m = self.missed; self.missed = false; self.onBack?(m) }
        }
        n.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] m in
            let why = m.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            if why != 3 { Log.add("sound route \(why): \(Self.route)") }
            guard let self, Self.car != self.wasCar else { return }
            self.wasCar = Self.car
            Log.add("sound in the car: \(self.wasCar)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.onCar?(); self.settle() }
        }
        n.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Log.add("sound system restarted"); self?.now = nil; self?.onLost?()
        }
    }
    static var route: String {
        let r = AVAudioSession.sharedInstance().currentRoute
        return "in " + r.inputs.map(\.portType.rawValue).joined(separator: "+") + ", out " + r.outputs.map(\.portType.rawValue).joined(separator: "+") + ", \(Int(AVAudioSession.sharedInstance().sampleRate)) Hz"
    }
    static var speaker: Bool { let o = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType; return o == .builtInSpeaker || o == .builtInReceiver }

    private func set(_ m: Mode) {
        if now == m { return }
        let a = AVAudioSession.sharedInstance(), t = Date(), was = now
        do {
            if m.way == 2 {
                try a.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker])
            } else if m.way == 1, !m.record {
                do { try a.setCategory(.playback, mode: .voicePrompt, options: []); try a.setActive(true) } catch { // not allowed in the background: then beside the music
                    Log.add("the car's music could not pause: \(error.localizedDescription)")
                    try a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
                }
            } else if m.record {
                try a.setCategory(.playAndRecord, mode: .default, options: [m.duck ? .duckOthers : .mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            } else {
                try a.setCategory(.playback, mode: .voicePrompt, options: m.duck ? [.duckOthers, .interruptSpokenAudioAndMixWithOthers] : [.mixWithOthers])
            }
            try a.setActive(true)
            if m.way == 2 { try? a.overrideOutputAudioPort(.speaker) }
            now = m; changes += 1; blocked = false
        } catch { Log.add("sound could not switch: \(error)"); now = nil }
        told += 1
        if !Self.car || told < 8 || told % 10 == 0 { Log.add("sound mode \(changes): \(m.record ? "with" : "without") microphone\(m.duck ? ", music down" : ""), \(Int(Date().timeIntervalSince(t) * 1000)) ms\(was == nil ? ", new" : ""), \(Self.route), other sound of the iPhone \(a.isOtherAudioPlaying), volume \(Int(a.outputVolume * 100)) %") }
    }
    /// The quiet state between two announcements.
    private func settle() {
        guard !busy() else { return }
        if listening || hold && !Self.car { set(Mode(record: listening, duck: false)) } else if now != nil { release() }
    }
    /// Calls back when sound can play without losing the first word. At once, if nothing has to change.
    func speak(_ go: @escaping () -> Void) { speak(go, 0) }
    private func speak(_ go: @escaping () -> Void, _ waited: Double) {
        closing?.cancel(); closing = nil
        if othersTurn, waited < 3 {
            if waited == 0 { Log.add("waits for the other guide") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.speak(go, waited + 0.25) }
            return
        }
        let music = AVAudioSession.sharedInstance().isOtherAudioPlaying
        // while listening, or while music is already down, nothing has to change
        var m = now ?? Mode(record: listening, duck: false)
        if !busyListening() { m.record = listening }
        if music { m.duck = true }
        // The music of the car itself (radio, USB, another phone) is not visible from here. The car turns it down only
        // if the sound asks for it, and only at the moment when it is switched on. So in a car: on for every sentence, off after it.
        if Self.car, !busyListening() { m.duck = true; m.way = carWay } else if !busyListening() { m.way = 0 }
        if m == now { go(); return }
        set(m)
        // the new route needs a moment; a car or headset needs a longer one
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.speaker ? 0.25 : 0.55), execute: go)
    }
    func listen() {
        closing?.cancel(); closing = nil
        set(Mode(record: true, duck: Self.car || AVAudioSession.sharedInstance().isOtherAudioPlaying))
    }
    func wait() { if now?.record != true { set(Mode(record: true, duck: false)) } }
    /// Lets music come back after a pause, unless something else wants to speak.
    func release() {
        closing?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.busy(), self.now != nil else { return }
            if self.listening || self.hold && !Self.car {
                if self.now?.duck == true || self.now?.way != 0 || self.now?.record != self.listening { self.set(Mode(record: self.listening, duck: false)) }
            } else {
                self.now = nil
                do { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } catch { Log.add("sound close: \(error.localizedDescription)") }
            }
        }
        closing = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.car ? 0.7 : 3), execute: w)
    }
}

/// The microphone. A new engine for every use, because an old one can stop the app when the sound route has changed.
final class Mic {
    private var e: AVAudioEngine?
    func start(_ f: @escaping (AVAudioPCMBuffer) -> Void) -> Bool {
        stop()
        var ok = false
        let bad = FSCatch {
            let e = AVAudioEngine(), n = e.inputNode, h = n.inputFormat(forBus: 0)
            guard h.sampleRate > 0, h.channelCount > 0 else { Log.add("microphone gives no sound format"); return }
            n.installTap(onBus: 0, bufferSize: 1024, format: nil) { b, _ in f(b) }
            e.prepare()
            do { try e.start(); self.e = e; ok = true } catch { Log.add("microphone: \(error)"); n.removeTap(onBus: 0) }
        }
        if let bad { Log.add("microphone refused: \(bad)"); e = nil; return false }
        return ok
    }
    func stop() {
        guard let e else { return }
        self.e = nil
        if let bad = FSCatch({ e.stop(); e.inputNode.removeTap(onBus: 0) }) { Log.add("microphone stop: \(bad)") }
    }
}
