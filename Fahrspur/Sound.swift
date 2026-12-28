import AVFoundation

/// One place for the phone's sound. Changing the sound mode takes half a second and cuts words,
/// so while driving it is set once and then left alone. Only if music plays, it changes to turn the music down.
final class Sound {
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
    /// In a car, an open microphone turns the whole sound into telephone quality. So "Hey Navi" rests there unless wanted.
    var wakeInCar = false { didSet { if oldValue != wakeInCar { settle(); onCar?() } } }
    var onCar: (() -> Void)?
    /// How the voice reaches the driver in a car. 0: over the car, which turns its own music or radio down. 1: the music of the car pauses. 2: the iPhone's own speaker.
    var carWay = 0 { didSet { if oldValue != carWay { now = nil; Log.add("voice in the car: \(["car turns music down", "car pauses music", "iPhone speaker"][min(2, max(0, carWay))])") } } }
    private var told = 0
    private var wasCar = false
    static var car: Bool { let a = AVAudioSession.sharedInstance(); return a.currentRoute.outputs.contains { $0.portType == .carAudio || $0.portType == .bluetoothHFP } || a.availableInputs?.contains { $0.portType == .carAudio } == true }
    /// The siren listener keeps the microphone open too: 1 not with the car's sound, 2 always.
    var siren = 0 { didSet { if oldValue != siren { settle() } } }
    var wakeOK: Bool { wake && (wakeInCar || !Self.car) }
    var sirenOK: Bool { siren == 2 || siren == 1 && !Self.car }
    var listening: Bool { wakeOK || sirenOK }

    private init() {
        let n = NotificationCenter.default
        n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] m in
            let began = (m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Log.add("sound \(began ? "interrupted" : "given back")")
            guard let self else { return }
            self.now = nil; self.blocked = began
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
    func speak(_ go: @escaping () -> Void) {
        closing?.cancel(); closing = nil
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
