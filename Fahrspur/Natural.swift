import Foundation

/// Natural speech without internet: the Supertonic 3 network, run by sherpa-onnx.
/// English is spoken with an Indian accent ("hi"), German names in German ("de"), by the same person and in one breath:
/// the text carries marks where the language changes, as in "Turn right onto </hi><de> Hauptstraße."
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
        // If loading ever stopped the app, this version uses the phone's voice instead of trying again.
        let k = "voiceLoading" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
        if UserDefaults.standard.integer(forKey: k) >= 2 { usable = false; return }
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: k) + 1, forKey: k)
        q.async { self.load(d); _ = self.speech("Red light.", "hi", 0); UserDefaults.standard.set(0, forKey: k) }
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

    /// rank 0: needed now, 1: soon, 2: some time during this trip
    private struct Job { let text, accent: String; let voice: Int; let rank: Int; var urgent: Bool { rank == 0 }; let wanted: () -> Bool; let done: (Data?) -> Void }
    private var jobs: [Job] = []
    private var working = false
    /// Tells others to use less power while a sentence is needed at once.
    var onWork: ((Bool) -> Void)?
    /// Seconds of work for one second of speech.
    private var pace = 0.3

    /// Called on the main thread; `wanted` and `done` run there too. Sentences needed now go first.
    func make(_ text: String, _ accent: String, _ voice: Int, wanted: @escaping () -> Bool = { true }, done: @escaping (Data?) -> Void) {
        let i = jobs.firstIndex { !$0.urgent } ?? jobs.count
        jobs.insert(Job(text: text, accent: accent, voice: voice, rank: 0, wanted: wanted, done: done), at: i)
        work()
    }

    /// Prepares sentences that will be needed soon, so that they start at once. `later`: the words of the whole trip, after everything else.
    func prepare(_ parts: [(String, String)], _ voice: Int, later: Bool = false) {
        guard usable, voice >= 0 else { return }
        let rank = later ? 2 : 1
        if later { jobs.removeAll { $0.rank == 2 } }
        for p in parts {
            if let i = jobs.firstIndex(where: { $0.text == p.0 && $0.voice == voice }) { if jobs[i].rank <= rank { continue }; jobs.remove(at: i) }
            jobs.insert(Job(text: p.0, accent: p.1, voice: voice, rank: rank, wanted: { true }, done: { _ in }), at: later ? jobs.count : jobs.firstIndex { $0.rank == 2 } ?? jobs.count)
        }
        while jobs.filter({ $0.rank == 1 }).count > 40, let i = jobs.firstIndex(where: { $0.rank == 1 }) { jobs.remove(at: i) }
        while jobs.filter({ $0.rank == 2 }).count > 160 { jobs.removeLast() }
        // a sentence that is needed now often comes in the same moment: let it go first
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.work() }
    }

    private func work() {
        guard !working, !jobs.isEmpty else { return }
        let j = jobs.removeFirst()
        guard j.wanted() else { work(); return }
        working = true
        if j.urgent { onWork?(true) }
        q.async(execute: DispatchWorkItem(qos: j.urgent ? .userInteractive : .userInitiated, flags: .enforceQoS) {
            let d = self.speech(j.text, j.accent, j.voice, j.urgent)
            DispatchQueue.main.async {
                self.working = false
                if !self.jobs.contains(where: \.urgent) { self.onWork?(false) }
                j.done(d)
                self.work()
            }
        })
    }

    private static let shelf: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("voice3")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: u.deletingLastPathComponent().appendingPathComponent("voice2"))
        // keep the newest 500 sentences
        let k: Set<URLResourceKey> = [.contentModificationDateKey]
        let a = ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: Array(k))) ?? [])
            .sorted { ((try? $0.resourceValues(forKeys: k))?.contentModificationDate ?? .distantPast) > ((try? $1.resourceValues(forKeys: k))?.contentModificationDate ?? .distantPast) }
        a.dropFirst(500).forEach { try? FileManager.default.removeItem(at: $0) }
        return u
    }()
    private static func name(_ k: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in k.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 16)
    }

    private func speech(_ text: String, _ accent: String, _ voice: Int, _ urgent: Bool = true) -> Data? {
        let key = "\(voice) \(accent) \(text)"
        if let d = kept[key] { return d }
        // the sentences that never change come with the app: the best of several takes, by the same voice
        if let u = Bundle.main.url(forResource: Self.name(key), withExtension: "m4a", subdirectory: "Said"), let d = try? Data(contentsOf: u) { keep(key, d); return d }
        let file = Self.shelf.appendingPathComponent(Self.name(key) + ".wav")
        if let d = try? Data(contentsOf: file), d.count > 1000 { keep(key, d); return d }
        guard let tts else { return nil }
        let t = Date()
        var g = SherpaOnnxGenerationConfig()
        g.silence_scale = 0.2
        g.speed = 1.05
        g.sid = Int32(voice)
        // six steps sound as good as eight in the tests and are ready a quarter sooner; five only if the phone is very slow just now
        g.num_steps = !urgent ? 8 : pace > 0.9 ? 5 : 6
        let extra = strdup("{\"lang\": \"\(accent)\"}")
        defer { free(extra) }
        g.extra = UnsafePointer(extra)
        var made = SherpaOnnxOfflineTtsGenerateWithConfig(tts, text, &g, nil, nil)
        if (made?.pointee.n ?? 0) == 0 {
            // once more without the language marks, so that the sentence is said in any case
            if let m = made { SherpaOnnxDestroyOfflineTtsGeneratedAudio(m) }
            made = SherpaOnnxOfflineTtsGenerateWithConfig(tts, text.replacingOccurrences(of: "</?[a-z]{2}>", with: "", options: .regularExpression), &g, nil, nil)
        }
        guard let a = made else { return nil }
        defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(a) }
        guard a.pointee.n > 0, let s = a.pointee.samples else { return nil }
        let d = Self.wav(UnsafeBufferPointer(start: s, count: Int(a.pointee.n)), Int(a.pointee.sample_rate))
        let took = Date().timeIntervalSince(t), long = Double(d.count) / 2 / Double(a.pointee.sample_rate)
        pace += (took / max(0.3, long) * 8 / Double(g.num_steps) - pace) * 0.3
        Log.add(String(format: "made %.1f s of speech in %.2f s, %d steps%@", long, took, Int(g.num_steps), urgent ? "" : ", ahead"))
        keep(key, d)
        if g.num_steps > 5 { try? d.write(to: file) }
        return d
    }
    private func keep(_ k: String, _ d: Data) {
        if kept[k] == nil { order.append(k) }
        kept[k] = d
        if order.count > 60 { kept[order.removeFirst()] = nil }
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
            for (i, p) in [("In eight hundred metres, take the exit towards A sixty six, </hi><de> Frankfurt, Hanau.", "hi"), ("Turn right onto </hi><de> Hanauer Straße.", "hi"), ("Turn left onto </hi><de> Friedrich-Ebert-Straße.", "hi"), ("I found a petrol pump two point five kilometres ahead.", "hi")].enumerated() {
                let t = Date(), d = speech(p.0, p.1, 0)
                try? d?.write(to: URL(fileURLWithPath: out + "/voice\(i).wav"))
                r += String(format: "; %.1f s sound in %.1f s", Double(d?.count ?? 0) / 88200, Date().timeIntervalSince(t))
            }
        }
        return r
    }
    #endif
}
