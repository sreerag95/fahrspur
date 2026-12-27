import AVFoundation
import CryptoKit
import Foundation
import Network

/// The app's own ear: a speech model (omniASR by Meta, Apache 2.0) that turns a recording into sounds, on the phone, without internet.
/// The page then finds the real place or command that fits those sounds best.
final class OwnEar: NSObject, URLSessionDownloadDelegate {
    static let shared = OwnEar()
    private static let link = URL(string: "https://github.com/sreerag95/fahrspur/releases/download/ear/ear.onnx")!
    private static let sum = "e7c4e54ee4c4c47829cc6667d5d00ed8ea7bef1dcfeef0fce766f77752a2726c"
    private static let size: Int64 = 365_352_120
    /// state for the page: loading (with progress), wait, opening, ready, failed
    var onState: ((String, Double) -> Void)?
    private(set) var state = "" { didSet { if state != oldValue { Log.add("own ear: \(state)") } } }
    private let q = DispatchQueue(label: "own.ear", qos: .userInitiated)
    private var task: URLSessionDownloadTask?, part: Data?, told = 0.0, tries = 0, net: URLSession?
    private var cache: (Int, Int, String, Int)?, busy = false, waiting: [(Int, String, Int) -> Void] = []

    private static var file: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("ear.onnx")
    }
    private func tell(_ s: String, _ p: Double = 0) { DispatchQueue.main.async { self.state = s; self.onState?(s, p) } }

    /// Opens the model, or loads it first: by itself on Wi-Fi, otherwise when the driver asks for it.
    func get(now: Bool) {
        if state == "ready" || state == "opening" { onState?(state, 1); return }
        let n = (try? FileManager.default.attributesOfItem(atPath: Self.file.path)[.size] as? Int64) ?? 0
        if n == Self.size { open(); return }
        if task != nil, !now { onState?(state, told); return }
        task?.cancel(); task = nil
        let c = URLSessionConfiguration.default
        c.allowsExpensiveNetworkAccess = now; c.allowsConstrainedNetworkAccess = now
        c.waitsForConnectivity = true; c.timeoutIntervalForResource = 7200
        let s = URLSession(configuration: c, delegate: self, delegateQueue: nil)
        net?.finishTasksAndInvalidate(); net = s
        let t = part.map { s.downloadTask(withResumeData: $0) } ?? s.downloadTask(with: Self.link)
        part = nil; task = t; told = 0; tell(now ? "loading" : "wait"); t.resume()
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData b: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        let p = Double(w) / Double(Self.size)
        if p - told > 0.01 || state != "loading" { told = p; tell("loading", p) }
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        let f = Self.file
        guard (t.response as? HTTPURLResponse)?.statusCode ?? 0 < 300, Self.right(u) else { Log.add("own ear: the file is not right"); return }
        try? FileManager.default.removeItem(at: f)
        do {
            try FileManager.default.moveItem(at: u, to: f)
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            var g = f; try? g.setResourceValues(v)
        } catch { Log.add("own ear: \(error.localizedDescription)") }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        DispatchQueue.main.async {
            guard t === self.task else { return }
            self.task = nil
            if FileManager.default.fileExists(atPath: Self.file.path) { self.open(); return }
            if let e { Log.add("own ear: \(e.localizedDescription)"); self.part = (e as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data }
            self.tries += 1
            if self.tries < 5 { DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.get(now: self.state == "loading") } } else { self.tell("failed") }
        }
    }
    private static func right(_ u: URL) -> Bool {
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
            let ok = d.withUnsafeBytes { ear_load(Self.file.path, $0.bindMemory(to: UInt8.self).baseAddress!, Int32(d.count), 3) }
            if ok == 0 { Log.add("own ear: \(String(cString: ear_error()))"); try? FileManager.default.removeItem(at: Self.file); self.tell("failed"); return }
            // the first run is the slowest: do it now, not when the driver speaks
            var out: UnsafeMutablePointer<UInt8>?; let x = (0..<32000).map { sinf(Float($0) * 0.05) * 0.1 }; _ = ear_hear(x, 32000, &out); free(out)
            Log.add("own ear: open after \(Int(Date().timeIntervalSince(t0) * 1000)) ms"); self.tell("ready", 1)
        }
    }

    /// 16 kHz sound from the recording. `turn` tells the recordings apart, so that the answer can be prepared before the page asks for it.
    func hear(_ tape: [AVAudioPCMBuffer], turn: Int, _ done: ((Int, String, Int) -> Void)?) {
        if let c = cache, c.0 == turn { done?(c.1, c.2, c.3); return }
        if let done { waiting.append(done) }
        if busy { return }
        guard state == "ready", let w = Cloud.wav(tape) else { flush(0, "", 0); return }
        busy = true
        q.async {
            let t0 = Date(), n = (w.count - 44) / 2
            var x = [Float](repeating: 0, count: n)
            w.withUnsafeBytes { p in for i in 0..<n { x[i] = Float(Int16(littleEndian: p.loadUnaligned(fromByteOffset: 44 + i * 2, as: Int16.self))) / 32768 } }
            var out: UnsafeMutablePointer<UInt8>?
            let T = Int(ear_hear(x, Int32(n), &out))
            let b = T > 0 && out != nil ? Data(bytes: out!, count: T * Int(EAR_SOUNDS)).base64EncodedString() : ""
            free(out)
            if T <= 0 { Log.add("own ear: \(String(cString: ear_error()))") }
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            DispatchQueue.main.async { self.busy = false; self.cache = (turn, max(0, T), b, ms); self.flush(max(0, T), b, ms) }
        }
    }
    private func flush(_ T: Int, _ b: String, _ ms: Int) { let w = waiting; waiting = []; w.forEach { $0(T, b, ms) } }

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
    func test(_ u: URL, _ done: @escaping (Int, String, Int) -> Void) {
        guard let f = try? AVAudioFile(forReading: u), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: b)) != nil else { done(-1, "no file", 0); return }
        hear([b], turn: -7, done)
    }
    #endif
}
