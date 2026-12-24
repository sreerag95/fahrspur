import AVFoundation

/// One place that switches the phone's sound between speaking and listening.
/// Every switch takes time and can cut the first word, so it switches as rarely as possible.
final class Sound {
    static let shared = Sound()
    enum Use { case off, speak, listen, wait }
    private(set) var use = Use.off
    private var closing: DispatchWorkItem?
    private var since = Date.distantPast
    /// Something is using the sound now.
    var busy: () -> Bool = { false }
    /// The wake word keeps the microphone open.
    var wake = false
    var onLost: (() -> Void)?

    private init() {
        let n = NotificationCenter.default
        n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] m in
            let began = (m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            Log.add("sound \(began ? "interrupted" : "given back")")
            if began { self?.use = .off; self?.onLost?() }
        }
        n.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { m in
            Log.add("sound route \(m.userInfo?[AVAudioSessionRouteChangeReasonKey] ?? "?"): \(Self.route)")
        }
        n.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Log.add("sound system restarted"); self?.use = .off; self?.onLost?()
        }
    }
    static var route: String {
        let r = AVAudioSession.sharedInstance().currentRoute
        return "in " + r.inputs.map(\.portType.rawValue).joined(separator: "+") + ", out " + r.outputs.map(\.portType.rawValue).joined(separator: "+") + ", \(Int(AVAudioSession.sharedInstance().sampleRate)) Hz"
    }
    /// Returns true if the sound was just switched on, so that a car or headset needs a moment to wake up.
    @discardableResult
    func open(_ u: Use) -> Bool {
        closing?.cancel(); closing = nil
        if use == u || (u == .speak && use == .listen) { return false }
        let a = AVAudioSession.sharedInstance(), t = Date(), was = use
        do {
            switch u {
            case .speak where !wake: try a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            case .speak, .listen: try a.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            default: try a.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            }
            try a.setActive(true)
            use = u
        } catch { Log.add("sound could not switch to \(u): \(error)"); use = .off }
        let ms = Int(Date().timeIntervalSince(t) * 1000)
        if ms > 150 { Log.add("switching sound took \(ms) ms") }
        return was == .off || was == .wait
    }
    /// Lets music come back after a short pause, unless something else wants to speak.
    func release() {
        closing?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.busy(), self.use != .off else { return }
            if self.wake { self.open(.wait) } else {
                self.use = .off
                do { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } catch { Log.add("sound close: \(error.localizedDescription)") }
            }
        }
        closing = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w)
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
