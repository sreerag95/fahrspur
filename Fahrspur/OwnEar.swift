import AVFoundation
import CryptoKit
import Foundation
import Network

/// The app's own ears, on the phone, without internet: one model (omniASR by Meta, Apache 2.0) turns a recording into sounds,
/// a second one (FastConformer by NVIDIA, loaded from the sherpa-onnx project) writes English and German words.
/// The page then finds the real place or command that fits those sounds best.
final class OwnEar: NSObject, URLSessionDownloadDelegate {
    static let shared = OwnEar()
    private struct Part { let link: URL, sum: String, size: Int64, file: String }
    private static let parts = [
        Part(link: URL(string: "https://github.com/sreerag95/fahrspur/releases/download/ear/ear.onnx")!, sum: "e7c4e54ee4c4c47829cc6667d5d00ed8ea7bef1dcfeef0fce766f77752a2726c", size: 365_352_120, file: "ear.onnx"),
        Part(link: URL(string: "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-fast-conformer-ctc-en-de-es-fr-14288-int8.tar.bz2")!, sum: "ea7434ecff117272a70b8a60b70cfc2f04b9b07553aa0ecb91065b69c7b91ec5", size: 102_875_642, file: "words.tbz")]
    private static let words: Int64 = 132_445_228
    private var at = 0, force = false
    /// state for the page: loading (with progress), wait, opening, ready, failed
    var onState: ((String, Double) -> Void)?
    private(set) var state = "" { didSet { if state != oldValue { Log.add("own ear: \(state)") } } }
    private let q = DispatchQueue(label: "own.ear", qos: .userInitiated)
    private var task: URLSessionDownloadTask?, part: Data?, told = 0.0, tries = 0, net: URLSession?
    struct Said { var T = 0, sounds = "", ms = 0, T2 = 0, words = "", T3 = 0, plain = "", db: Float = 0
        /// as arguments for the page
        var js: String { "\(T),'\(sounds)',\(ms),\(T2),'\(words)',\(T3),'\(plain)',\(Int(db.rounded()))" } }
    typealias Heard = (Said) -> Void
    private var cache: (Int, Said)?, busy = false, waiting: [Heard] = []

    static func file(_ n: String) -> URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent(n)
    }
    private static func bytes(_ n: String) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: file(n).path)[.size]) as? NSNumber)?.int64Value ?? 0 }
    private static func have(_ i: Int) -> Bool { i == 0 ? bytes("ear.onnx") == parts[0].size : bytes("words.onnx") == words && bytes("pieces.txt") > 1000 }
    private func tell(_ s: String, _ p: Double = 0) { DispatchQueue.main.async { self.state = s; self.onState?(s, p) } }

    /// Opens the model, or loads it first: by itself on Wi-Fi, otherwise when the driver asks for it.
    func get(now: Bool) {
        if state == "ready" || state == "opening" { onState?(state, 1); return }
        guard let i = (0..<2).first(where: { !Self.have($0) }) else { open(); return }
        if task != nil, !now { onState?(state, told); return }
        task?.cancel(); task = nil
        if i != at { at = i; part = nil }
        let c = URLSessionConfiguration.default
        c.allowsExpensiveNetworkAccess = now; c.allowsConstrainedNetworkAccess = now
        c.waitsForConnectivity = true; c.timeoutIntervalForResource = 7200
        let s = URLSession(configuration: c, delegate: self, delegateQueue: nil)
        net?.finishTasksAndInvalidate(); net = s
        let t = part.map { s.downloadTask(withResumeData: $0) } ?? s.downloadTask(with: Self.parts[i].link)
        part = nil; task = t; told = 0; force = now; tell(now || i > 0 ? "loading" : "wait", i > 0 ? 0.78 : 0); t.resume()
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData b: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        let p = at == 0 ? 0.78 * Double(w) / Double(Self.parts[0].size) : 0.78 + 0.2 * Double(w) / Double(Self.parts[1].size)
        if p - told > 0.01 || state != "loading" { told = p; tell("loading", p) }
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        let f = Self.file(Self.parts[at].file)
        guard (t.response as? HTTPURLResponse)?.statusCode ?? 0 < 300, Self.right(u, Self.parts[at].sum) else { Log.add("own ear: the file is not right"); return }
        try? FileManager.default.removeItem(at: f)
        do {
            try FileManager.default.moveItem(at: u, to: f)
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            var g = f; try? g.setResourceValues(v)
            if at == 1 {
                tell("loading", 0.99)
                if word_unpack(f.path, Self.file("words.onnx").path, Self.file("pieces.txt").path) == 0 { Log.add("own ear: \(String(cString: ear_error()))") }
                try? FileManager.default.removeItem(at: f)
                var h = Self.file("words.onnx"); try? h.setResourceValues(v)
            }
        } catch { Log.add("own ear: \(error.localizedDescription)") }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        DispatchQueue.main.async {
            guard t === self.task else { return }
            self.task = nil
            if Self.have(self.at) { self.tries = 0; self.get(now: self.force); return }
            if let e { Log.add("own ear: \(e.localizedDescription)"); self.part = (e as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data }
            self.tries += 1
            if self.tries < 5 { DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.get(now: self.force) } } else if self.at == 1 { self.open() } else { self.tell("failed") } // the first ear alone is better than none
        }
    }
    private static func right(_ u: URL, _ sum: String) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: u) else { return false }
        var s = SHA256()
        while autoreleasepool(invoking: { () -> Bool in guard let d = try? h.read(upToCount: 4 << 20), !d.isEmpty else { return false }; s.update(data: d); return true }) {}
        return s.finalize().map { String(format: "%02x", $0) }.joined() == sum
    }
    private func open() {
        tell("opening")
        q.async {
            let t0 = Date()
            guard let m = Bundle.main.url(forResource: "earmap", withExtension: "bin", subdirectory: "web"), let d = try? Data(contentsOf: m) else { self.tell("failed"); return }
            let ok = d.withUnsafeBytes { ear_load(Self.file("ear.onnx").path, $0.bindMemory(to: UInt8.self).baseAddress!, Int32(d.count), 3) }
            if ok == 0 { Log.add("own ear: \(String(cString: ear_error()))"); try? FileManager.default.removeItem(at: Self.file("ear.onnx")); self.tell("failed"); return }
            // the first run is the slowest: do it now, not when the driver speaks
            var out: UnsafeMutablePointer<UInt8>?; let x = (0..<32000).map { sinf(Float($0) * 0.05) * 0.1 }; _ = ear_hear(x, 32000, &out); free(out)
            if Self.have(1) {
                if word_load(Self.file("words.onnx").path, 3) == 0 { Log.add("second ear: \(String(cString: ear_error()))") } else { out = nil; _ = word_hear(x, 32000, &out); free(out) }
            }
            Log.add("own ear: open after \(Int(Date().timeIntervalSince(t0) * 1000)) ms, second ear \(word_ready() != 0)"); self.tell("ready", 1)
        }
    }

    // MARK: the big ear needs 400 MB. When the phone is short of memory it rests, and it is opened again as soon as somebody taps the microphone

    private var asleep = false
    func rest() {
        guard state == "ready", !busy, waiting.isEmpty else { return }
        q.async { guard !self.asleep else { return }; ear_free(); self.asleep = true; Log.add("own ear rests, now \(Log.memory) MB") }
    }
    func rise() { nap?.cancel(); nap = nil; q.async { self.awake() } }
    /// On a drive the map, the camera and perhaps Waze need the memory. Then the big ear sleeps between two questions;
    /// it wakes up while the driver is still speaking.
    var driving = false { didSet { if driving != oldValue { doze(driving ? 8 : nil) } } }
    private var nap: DispatchWorkItem?
    private func doze(_ s: Double?) {
        nap?.cancel(); nap = nil
        guard let s else { return }
        let w = DispatchWorkItem { [weak self] in guard let self, self.driving else { return }; self.rest() }
        nap = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }
    private func awake() {
        guard asleep, let m = Bundle.main.url(forResource: "earmap", withExtension: "bin", subdirectory: "web"), let d = try? Data(contentsOf: m) else { return }
        let t0 = Date(), ok = d.withUnsafeBytes { ear_load(Self.file("ear.onnx").path, $0.bindMemory(to: UInt8.self).baseAddress!, Int32(d.count), 3) }
        asleep = false
        Log.add(ok == 0 ? "own ear: \(String(cString: ear_error()))" : "own ear is back after \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
    }

    /// 16 kHz sound from the recording. `turn` tells the recordings apart, so that the answer can be prepared before the page asks for it.
    func hear(_ tape: [AVAudioPCMBuffer], turn: Int, _ done: Heard?) {
        if let c = cache, c.0 == turn { done?(c.1); return }
        if let done { waiting.append(done) }
        if busy { return }
        guard state == "ready", let w = Cloud.wav(tape) else { flush(Said()); return }
        busy = true
        q.async {
            self.awake()
            let t0 = Date(), n = (w.count - 44) / 2
            var x = [Float](repeating: 0, count: n)
            w.withUnsafeBytes { p in for i in 0..<n { x[i] = Float(Int16(littleEndian: p.loadUnaligned(fromByteOffset: 44 + i * 2, as: Int16.self))) / 32768 } }
            // the steady noise of the car goes out first; the second ear listens to both, because the cleaning also takes a little of the voice
            var y = x, r = Said()
            r.db = sound_clean(x, Int32(n), &y)
            func words(_ s: [Float]) -> (Int, String) {
                var o: UnsafeMutablePointer<UInt8>?; defer { free(o) }
                let T = Int(word_hear(s, Int32(n), &o))
                return T > 0 && o != nil ? (T, Data(bytes: o!, count: T * Int(WORD_TOP) * 3).base64EncodedString()) : (0, "")
            }
            var out: UnsafeMutablePointer<UInt8>?
            r.T = max(0, Int(ear_hear(y, Int32(n), &out)))
            if r.T > 0, let o = out { r.sounds = Data(bytes: o, count: r.T * Int(EAR_SOUNDS)).base64EncodedString() } else { Log.add("own ear: \(String(cString: ear_error()))") }
            free(out)
            (r.T2, r.words) = words(y)
            if r.db < 24 { (r.T3, r.plain) = words(x) }
            r.ms = Int(Date().timeIntervalSince(t0) * 1000)
            let a = r
            DispatchQueue.main.async { self.busy = false; self.cache = (turn, a); self.flush(a); if self.driving { self.doze(60) } }
        }
    }
    private func flush(_ r: Said) { let w = waiting; waiting = []; w.forEach { $0(r) } }

    // MARK: the ear checks what the app's own voice says

    var canCheck: Bool { state == "ready" && word_ready() != 0 && !busy }
    private lazy var pieces: [String] = {
        var a: [String] = []
        for l in ((try? String(contentsOf: Self.file("pieces.txt"), encoding: .utf8)) ?? "").split(separator: "\n") { let p = l.split(separator: " "); if p.count == 2, let i = Int(p[1]), i < 20000 { while a.count <= i { a.append("") }; a[i] = String(p[0]) } }
        return a
    }()
    /// How well a name is understood, 0 to 1. The sound has 44100 values a second.
    func check(_ x: [Float], _ name: String) -> Float {
        let k: Float = 44100 / 16000, n = Int(Float(x.count - 4) / k), pad = 4000
        guard n > 1600 else { return 0 }
        var y = [Float](repeating: 0, count: n + 2 * pad)
        for i in 0..<n { let p = Float(i) * k, j = Int(p), f = p - Float(j); y[pad + i] = ((x[max(0, j - 1)] + x[j] + x[j + 1]) * (1 - f) + (x[j] + x[j + 1] + x[j + 2]) * f) / 3 }
        var text = ""
        q.sync {
            var o: UnsafeMutablePointer<UInt8>?; defer { free(o) }
            let T = Int(word_hear(y, Int32(y.count), &o)), W = Int(WORD_TOP) * 3
            guard T > 0, let o else { return }
            var last = -1
            for t in 0..<T {
                // the first entry is silence, the second one the most likely piece
                let silent = o[t * W + 2] <= o[t * W + 5], id = Int(o[t * W + 3]) | Int(o[t * W + 4]) << 8
                if silent { last = -1; continue }
                if id != last, id < pieces.count { text += pieces[id].replacingOccurrences(of: "\u{2581}", with: " ") }
                last = id
            }
        }
        return Self.alike(name, text)
    }
    /// Letters that sound the same count as the same.
    static func sound(_ s: String) -> [Character] {
        var a = s.lowercased()
        for (p, q) in [("ß", "s"), ("ä", "e"), ("eu", "oi"), ("äu", "oi"), ("oe", "ö"), ("ey", "ei"), ("ai", "ei"), ("ay", "ei"), ("ph", "f"), ("th", "t"), ("dt", "t"), ("ck", "k"), ("tz", "z"), ("ie", "i"), ("y", "i"), ("qu", "kw"), ("v", "f")] { a = a.replacingOccurrences(of: p, with: q) }
        var o: [Character] = []
        for c in a where c.isLetter || c.isNumber { if c == "h", let l = o.last, "aeiouöü".contains(l) { continue }; if o.last != c { o.append(c) } }
        return o
    }
    static func alike(_ a: String, _ b: String) -> Float {
        let x = sound(a), y = sound(b)
        if x.isEmpty || y.isEmpty { return 0 }
        var r = Array(0...y.count)
        for i in 1...x.count { var d = r[0]; r[0] = i; for j in 1...y.count { let u = r[j]; r[j] = min(u + 1, r[j - 1] + 1, d + (x[i - 1] == y[j - 1] ? 0 : 1)); d = u } }
        return 1 - Float(r[y.count]) / Float(max(x.count, y.count))
    }

    // MARK: the recordings of the voice lesson stay on the phone until the driver sends them

    static var shelf: URL { let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("voice"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }
    static func keep(_ tape: [AVAudioPCMBuffer], _ name: String) {
        guard let w = Cloud.wav(tape) else { return }
        let n = name.map { $0.isLetter || $0.isNumber || $0 == " " ? $0 : " " }.reduce(into: "") { $0.append($1) }.trimmingCharacters(in: .whitespaces)
        let L = recordings(); if L.count > 80 { try? FileManager.default.removeItem(at: L[0]) }
        let f = DateFormatter(); f.dateFormat = "MMdd HHmmss"
        try? w.write(to: shelf.appendingPathComponent("\(f.string(from: Date())) \(n.prefix(50)).wav"))
    }
    static func recordings() -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: shelf, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "wav" }.sorted { $0.lastPathComponent < $1.lastPathComponent } }

    #if targetEnvironment(simulator)
    /// Plays a file to the ear, as if it had just been spoken.
    func test(_ u: URL, _ done: @escaping Heard) {
        guard let f = try? AVAudioFile(forReading: u), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil else { done(Said(T: -1, sounds: "no file")); return }
        hear([b], turn: -7, done)
    }
    #endif
}
