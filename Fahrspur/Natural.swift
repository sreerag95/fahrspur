import Foundation

/// Natural speech without internet: the Supertonic 3 network, run by sherpa-onnx.
/// English is spoken with an Indian accent ("hi"), German names in German ("de"), by the same person.
final class Natural {
    private let q = DispatchQueue(label: "natural voice", qos: .userInitiated)
    private var tts: OpaquePointer?
    private var kept: [String: Data] = [:]
    private var order: [String] = []
    private(set) var usable: Bool
    private(set) var loadTime = 0.0

    init() {
        let d = Bundle.main.url(forResource: "Speech", withExtension: nil)
        usable = d.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("vocoder.int8.onnx").path) } ?? false
        guard usable, let d else { return }
        // If loading ever stopped the app, this version uses Apple's voice instead of trying again.
        let k = "voiceLoading" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
        if UserDefaults.standard.integer(forKey: k) >= 2 { usable = false; return }
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: k) + 1, forKey: k)
        q.async { self.load(d); _ = self.speech("Red light", "hi", 1); UserDefaults.standard.set(0, forKey: k) }
    }

    private func load(_ d: URL) {
        let t = Date()
        var held: [UnsafeMutablePointer<CChar>] = []
        func c(_ s: String) -> UnsafePointer<CChar> { let p = strdup(s)!; held.append(p); return UnsafePointer(p) }
        func f(_ n: String) -> UnsafePointer<CChar> { c(d.appendingPathComponent(n).path) }
        var k = SherpaOnnxOfflineTtsConfig()
        k.model.supertonic.duration_predictor = f("duration_predictor.int8.onnx")
        k.model.supertonic.text_encoder = f("text_encoder.int8.onnx")
        k.model.supertonic.vector_estimator = f("vector_estimator.int8.onnx")
        k.model.supertonic.vocoder = f("vocoder.int8.onnx")
        k.model.supertonic.tts_json = f("tts.json")
        k.model.supertonic.unicode_indexer = f("unicode_indexer.bin")
        k.model.supertonic.voice_style = f("voice.bin")
        k.model.num_threads = 2
        k.model.provider = c("cpu")
        k.max_num_sentences = 1
        tts = SherpaOnnxCreateOfflineTts(&k)
        held.forEach { free($0) }
        loadTime = Date().timeIntervalSince(t)
        if tts == nil { DispatchQueue.main.async { self.usable = false } }
    }

    /// `wanted` and `done` run on the main thread.
    func make(_ text: String, _ accent: String, _ voice: Int, wanted: @escaping () -> Bool = { true }, done: @escaping (Data?) -> Void) {
        q.async {
            var go = true
            DispatchQueue.main.sync { go = wanted() }
            guard go else { return }
            let d = self.speech(text, accent, voice)
            DispatchQueue.main.async { done(d) }
        }
    }

    /// Prepares sentences that will be needed soon, so that they start at once.
    func prepare(_ parts: [(String, String)], _ voice: Int) {
        guard usable, voice >= 0 else { return }
        for p in parts { q.async { _ = self.speech(p.0, p.1, voice) } }
    }

    private func speech(_ text: String, _ accent: String, _ voice: Int) -> Data? {
        let key = "\(voice) \(accent) \(text)"
        if let d = kept[key] { return d }
        guard let tts else { return nil }
        var g = SherpaOnnxGenerationConfig()
        g.silence_scale = 0.2
        g.speed = accent == "de" ? 1.05 : 1.1
        g.sid = Int32(voice)
        g.num_steps = 8
        let extra = strdup("{\"lang\": \"\(accent)\"}")
        defer { free(extra) }
        g.extra = UnsafePointer(extra)
        guard let a = SherpaOnnxOfflineTtsGenerateWithConfig(tts, text, &g, nil, nil) else { return nil }
        defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(a) }
        guard a.pointee.n > 0, let s = a.pointee.samples else { return nil }
        let d = Self.wav(UnsafeBufferPointer(start: s, count: Int(a.pointee.n)), Int(a.pointee.sample_rate))
        kept[key] = d
        order.append(key)
        if order.count > 80 { kept[order.removeFirst()] = nil }
        return d
    }

    /// Cuts the silence at both ends, evens the loudness, and packs the sound as a WAV file.
    static func wav(_ x: UnsafeBufferPointer<Float>, _ rate: Int) -> Data {
        let a = max(0, (x.firstIndex { abs($0) > 0.012 } ?? 0) - rate / 50)
        let b = min(x.count, (x.lastIndex { abs($0) > 0.012 } ?? x.count - 1) + rate / 14)
        var e: Float = 0
        for i in a..<b { e += x[i] * x[i] }
        let gain = 0.16 / max(0.01, (e / Float(max(1, b - a))).squareRoot())
        var d = Data(capacity: 44 + (b - a) * 2)
        func w32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func w16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); w32(36 + (b - a) * 2); d.append(contentsOf: Array("WAVEfmt ".utf8)); w32(16); w16(1); w16(1); w32(rate); w32(rate * 2); w16(2); w16(16)
        d.append(contentsOf: Array("data".utf8)); w32((b - a) * 2)
        var pcm = [Int16](repeating: 0, count: b - a)
        for i in a..<b {
            let v = x[i] * gain
            // soft limit: loud peaks bend instead of cracking
            pcm[i - a] = Int16(32000 * (abs(v) < 0.6 ? v : (v > 0 ? 1 : -1) * (0.6 + 0.4 * tanh((abs(v) - 0.6) / 0.4))))
        }
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }

    #if targetEnvironment(simulator)
    func check(_ out: String) -> String {
        var r = ""
        q.sync {
            r = "natural voice loaded \(tts != nil) in \(String(format: "%.1f", loadTime)) s"
            for (i, p) in [("In eight hundred metres, take the exit towards A sixty six,", "hi"), ("Frankfurt, Hanau.", "de"), ("Hanauer Straße, Aschaffenburg.", "de"), ("I found a petrol pump two point five kilometres ahead. Shall we go there?", "hi")].enumerated() {
                let t = Date(), d = speech(p.0, p.1, 1)
                try? d?.write(to: URL(fileURLWithPath: out + "/voice\(i).wav"))
                r += String(format: "; %.1f s sound in %.1f s", Double(d?.count ?? 0) / 88200, Date().timeIntervalSince(t))
            }
        }
        return r
    }
    #endif
}
