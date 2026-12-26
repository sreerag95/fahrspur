import AVFoundation
import Foundation
import Security

/// Google Gemini, with the driver's own key. It hears the recording itself and sees one camera picture.
/// Used only when the driver asks something. The key stays in the keychain of this phone.
final class Cloud {
    private static let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "gemini", kSecAttrAccount as String: "key"]
    /// Only when the keychain refuses, which can happen with an app that was signed at home: an encrypted file that is in no backup.
    private static var file: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("gemini.key")
    }
    static var key: String {
        var q = item; q[kSecReturnData as String] = true
        var o: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &o) == errSecSuccess, let d = o as? Data else { return (try? String(contentsOf: file, encoding: .utf8)) ?? "" }
        return String(decoding: d, as: UTF8.self)
    }
    static func save(_ k: String) {
        SecItemDelete(item as CFDictionary)
        try? FileManager.default.removeItem(at: file)
        guard !k.isEmpty else { return }
        var q = item; q[kSecValueData as String] = Data(k.utf8); q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let r = SecItemAdd(q as CFDictionary, nil)
        if r != errSecSuccess {
            Log.add("keychain refused the key: \(r), using a protected file")
            do {
                try Data(k.utf8).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                var u = file, v = URLResourceValues(); v.isExcludedFromBackup = true; try u.setResourceValues(v)
            } catch { Log.add("the key could not be saved: \(error.localizedDescription)") }
        }
    }

    /// Best first. The next one is asked when a model is gone or overloaded.
    static var host = "https://generativelanguage.googleapis.com"
    private let models = ["gemini-3.8-flash", "gemini-3.5-flash-lite", "gemini-flash-latest"]
    private var first = 0, extras = 2
    private let net: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 9; c.waitsForConnectivity = false
        #if targetEnvironment(simulator)
        c.protocolClasses = [FakeGemini.self]
        #endif
        return URLSession(configuration: c) }()

    /// Answers on the main queue: text, or what went wrong.
    func ask(_ body: String, wav: Data?, pic: Data?, _ done: @escaping (String?, String?, Int) -> Void) {
        let t0 = Date(), k = Self.key
        let end = { (t: String?, e: String?) in DispatchQueue.main.async { done(t, e, Int(Date().timeIntervalSince(t0) * 1000)) } }
        guard !k.isEmpty else { end(nil, "key"); return }
        guard let d = Self.fill(body, wav, pic) else { end(nil, "form"); return }
        go(d, k, first, extras, 0, end)
    }
    /// Puts the recording and the picture into the question; without one of them its place is taken out.
    static func fill(_ body: String, _ wav: Data?, _ pic: Data?) -> [String: Any]? {
        guard var j = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any], var c = j["contents"] as? [[String: Any]], !c.isEmpty,
              let parts = c[c.count - 1]["parts"] as? [[String: Any]] else { return nil }
        c[c.count - 1]["parts"] = parts.compactMap { p -> [String: Any]? in
            guard var i = p["inline_data"] as? [String: Any], let s = i["data"] as? String else { return p }
            guard let d = s == "@@WAV@@" ? wav : pic else { return nil }
            i["data"] = d.base64EncodedString()
            return ["inline_data": i]
        }
        j["contents"] = c
        return j
    }
    private func go(_ j: [String: Any], _ key: String, _ m: Int, _ ex: Int, _ n: Int, _ end: @escaping (String?, String?) -> Void) {
        guard m < models.count, n < 5 else { end(nil, "busy"); return }
        var b = j, g = j["generationConfig"] as? [String: Any] ?? [:]
        if ex > 0 { g["thinkingConfig"] = ["thinkingLevel": "low"]; b["generationConfig"] = g }
        if ex > 1 { b["store"] = false } // Google should not keep the question
        var r = URLRequest(url: URL(string: "\(Self.host)/v1beta/models/\(models[m]):generateContent")!)
        r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        net.dataTask(with: r) { d, a, e in
            guard let d, let c = (a as? HTTPURLResponse)?.statusCode else { end(nil, (e as? URLError)?.code == .timedOut ? "slow" : "net"); return }
            let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            if c == 200 {
                self.first = m; self.extras = ex
                let p = ((o?["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
                let t = p.filter { $0["thought"] as? Bool != true }.compactMap { $0["text"] as? String }.joined()
                end(t.isEmpty ? nil : t, t.isEmpty ? "empty" : nil); return
            }
            let why = (o?["error"] as? [String: Any])?["message"] as? String ?? ""
            Log.add("Gemini \(self.models[m]): \(c) \(why.prefix(220))")
            let w = why.lowercased()
            if c == 401 || c == 403 || w.contains("api key") { end(nil, "key") }
            else if c == 400, ex > 0 { self.go(j, key, m, ex - 1, n + 1, end) }
            else if c == 404 || c >= 500 || c == 429 { if m + 1 < self.models.count { self.go(j, key, m + 1, ex, n + 1, end) } else { end(nil, c == 429 ? "limit" : "busy") } }
            else { end(nil, "error \(c)") }
        }.resume()
    }

    /// The recording as a small WAV file: 16 kHz, one channel.
    static func wav(_ tape: [AVAudioPCMBuffer]) -> Data? {
        guard let f = tape.first?.format, let g = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true), let c = AVAudioConverter(from: f, to: g) else { return nil }
        c.primeMethod = .none
        var pcm = Data()
        for b in tape {
            guard let o = AVAudioPCMBuffer(pcmFormat: g, frameCapacity: AVAudioFrameCount(Double(b.frameLength) / f.sampleRate * 16000) + 256) else { continue }
            var given = false, e: NSError?
            c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }
            if e == nil, let p = o.int16ChannelData { pcm.append(Data(bytes: p[0], count: Int(o.frameLength) * 2)) }
        }
        guard pcm.count > 6400 else { return nil }
        var h = Data("RIFF".utf8)
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { h.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { h.append(contentsOf: $0) } }
        u32(36 + pcm.count); h.append(Data("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16); h.append(Data("data".utf8)); u32(pcm.count)
        return h + pcm
    }
}

#if targetEnvironment(simulator)
/// Stands in for Google in the test: refuses the first form of the question, then tells what arrived.
final class FakeGemini: URLProtocol {
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        var d = Data()
        if let s = request.httpBodyStream { s.open(); var b = [UInt8](repeating: 0, count: 65536); while true { let n = s.read(&b, maxLength: b.count); if n <= 0 { break }; d.append(contentsOf: b[0..<n]) }; s.close() }
        let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        var c = 200, t = [String: Any]()
        if j["store"] != nil { c = 400; t = ["error": ["message": "Unknown name store"]] } else {
            let p = ((j["contents"] as? [[String: Any]])?.last?["parts"] as? [[String: Any]]) ?? []
            let k = p.map { q -> String in if let i = q["inline_data"] as? [String: Any] { let x = Data(base64Encoded: i["data"] as? String ?? "") ?? Data(); return "\(i["mime_type"] ?? "") \(x.count) \(x.prefix(4).map { String($0) }.joined(separator: "."))" }; return "text \((q["text"] as? String ?? "").count)" }
            let a = "{\"heard\":\"test\",\"actions\":[],\"say\":\"\(k.joined(separator: ", ")), key \(request.value(forHTTPHeaderField: "x-goog-api-key") ?? "none"), thinking \(((j["generationConfig"] as? [String: Any])?["thinkingConfig"]) != nil)\"}"
            t = ["candidates": [["content": ["parts": [["text": "hidden", "thought": true], ["text": a]]]]]]
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: c, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: t)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
    /// One question with two seconds of sound and a picture.
    static func test(_ c: Cloud, _ done: @escaping (String) -> Void) {
        Cloud.save("test-key")
        let f = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        let tape = (0..<20).map { n -> AVAudioPCMBuffer in let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 4800)!; b.frameLength = 4800; for i in 0..<4800 { b.floatChannelData![0][i] = 0.3 * sin(Float(n * 4800 + i) * 0.06) }; return b }
        let body = "{\"contents\":[{\"role\":\"user\",\"parts\":[{\"text\":\"hello\"},{\"inline_data\":{\"mime_type\":\"image/jpeg\",\"data\":\"@@PIC@@\"}},{\"inline_data\":{\"mime_type\":\"audio/wav\",\"data\":\"@@WAV@@\"}}]}],\"generationConfig\":{\"maxOutputTokens\":100}}"
        let w = Cloud.wav(tape); if let o = ProcessInfo.processInfo.environment["FS_OUT"] { try? w?.write(to: URL(fileURLWithPath: o + "/say.wav")) }
        c.ask(body, wav: w, pic: Data([255, 216, 255, 224, 1, 2, 3])) { t, e, ms in Cloud.save(""); done("\(t ?? "nothing") \(e ?? "") \(ms) ms, key gone \(Cloud.key.isEmpty)") }
    }
}
#endif
