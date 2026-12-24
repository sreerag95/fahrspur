import AVFoundation

/// One place for the phone's sound. Changing the sound mode takes half a second and cuts words,
/// so while driving it is set once and then left alone. Only if music plays, it changes to turn the music down.
final class Sound {
    static let shared = Sound()
    private struct Mode: Equatable { var record = false, duck = false }
    private var now: Mode?
    private var closing: DispatchWorkItem?
    private var changes = 0
    /// Something is using the sound now.
    var busy: () -> Bool = { false }
    /// The wake word keeps the microphone open.
    var wake = false { didSet { if oldValue != wake { settle() } } }
    /// A drive is on: keep the sound ready the whole time.
    var hold = false { didSet { if oldValue != hold { settle() } } }
    var onLost: (() -> Void)?

    private init() {
        let n = NotificationCenter.default
        n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] m in
            let began = (m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Log.add("sound \(began ? "interrupted" : "given back")")
            self?.now = nil
            if began { self?.onLost?() } else { self?.settle() }
        }
        n.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { m in
            let why = m.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            if why != 3 { Log.add("sound route \(why): \(Self.route)") }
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
            if m.record {
                try a.setCategory(.playAndRecord, mode: .default, options: [m.duck ? .duckOthers : .mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            } else {
                try a.setCategory(.playback, mode: .voicePrompt, options: m.duck ? [.duckOthers, .interruptSpokenAudioAndMixWithOthers] : [.mixWithOthers])
            }
            try a.setActive(true)
            now = m; changes += 1
        } catch { Log.add("sound could not switch: \(error)"); now = nil }
        Log.add("sound mode \(changes): \(m.record ? "with" : "without") microphone\(m.duck ? ", music down" : ""), \(Int(Date().timeIntervalSince(t) * 1000)) ms\(was == nil ? ", new" : ""), \(Self.route)")
    }
    /// The quiet state between two announcements.
    private func settle() {
        guard !busy() else { return }
        if hold || wake { set(Mode(record: wake, duck: false)) } else if now != nil { release() }
    }
    /// Calls back when sound can play without losing the first word. At once, if nothing has to change.
    func speak(_ go: @escaping () -> Void) {
        closing?.cancel(); closing = nil
        let music = AVAudioSession.sharedInstance().isOtherAudioPlaying
        // while listening, or while music is already down, nothing has to change
        var m = now ?? Mode(record: wake, duck: false)
        if !m.record { m.record = wake }
        if music { m.duck = true }
        if m == now { go(); return }
        set(m)
        // the new route needs a moment; a car or headset needs a longer one
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.speaker ? 0.25 : 0.45), execute: go)
    }
    func listen() {
        closing?.cancel(); closing = nil
        set(Mode(record: true, duck: AVAudioSession.sharedInstance().isOtherAudioPlaying))
    }
    func wait() { if now?.record != true { set(Mode(record: true, duck: false)) } }
    /// Lets music come back after a pause, unless something else wants to speak.
    func release() {
        closing?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.busy(), self.now != nil else { return }
            if self.wake || self.hold {
                if self.now?.duck == true || self.now?.record != self.wake { self.set(Mode(record: self.wake, duck: false)) }
            } else {
                self.now = nil
                do { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } catch { Log.add("sound close: \(error.localizedDescription)") }
            }
        }
        closing = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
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
