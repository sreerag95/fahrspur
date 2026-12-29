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

    static var host = "https://generativelanguage.googleapis.com"
    /// Fast ones first, the strong ones behind them. Google renames them often, so the list is asked for once a day.
    private var models: [String] = UserDefaults.standard.stringArray(forKey: "gem.models") ?? ["gemini-3.5-flash-lite", "gemini-flash-lite-latest", "gemini-3.8-flash", "gemini-flash-latest"]
    /// A model that said "too many questions" or "overloaded" rests for a while.
    private var rest = [String: Date](), form = (UserDefaults.standard.dictionary(forKey: "gem.form") as? [String: Int]) ?? [:], warmAt = Date.distantPast
    private let net: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 45; c.httpMaximumConnectionsPerHost = 6; c.waitsForConnectivity = false
        #if targetEnvironment(simulator)
        c.protocolClasses = [FakeGemini.self]
        #endif
        return URLSession(configuration: c) }()

    /// Opens the line while the driver starts to speak, so that the question does not wait for it.
    func warm() {
        guard Date().timeIntervalSince(warmAt) > (UserDefaults.standard.stringArray(forKey: "gem.models") == nil ? 5 : 240), !Self.key.isEmpty else { return }
        warmAt = Date()
        var r = URLRequest(url: URL(string: "\(Self.host)/v1beta/models?pageSize=200")!); r.setValue(Self.key, forHTTPHeaderField: "x-goog-api-key"); r.timeoutInterval = 8
        net.dataTask(with: r) { d, _, _ in
            guard let d, let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let L = o["models"] as? [[String: Any]] else { return }
            var all = [(String, Double, Bool)]()
            for m in L {
                guard (m["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true, let n = (m["name"] as? String)?.replacingOccurrences(of: "models/", with: ""),
                      n.range(of: "^gemini-[0-9.]+-flash(-lite)?$", options: .regularExpression) != nil, let v = Double(n.split(separator: "-")[1]) else { continue }
                all.append((n, v, n.hasSuffix("lite")))
            }
            let lite = all.filter { $0.2 }.sorted { $0.1 > $1.1 }.prefix(3), big = all.filter { !$0.2 }.sorted { $0.1 > $1.1 }.prefix(3)
            guard !lite.isEmpty || !big.isEmpty else { return }
            // fast, fast, strong, then the rest: each has its own free allowance and its own queue
            let o2 = (Array(lite.prefix(2)) + Array(big.prefix(1)) + Array(lite.dropFirst(2)) + Array(big.dropFirst(1))).map { $0.0 }
            DispatchQueue.main.async { if self.models != o2 { self.models = o2; UserDefaults.standard.set(o2, forKey: "gem.models"); Log.add("Gemini models: \(o2.joined(separator: ", "))") } }
        }.resume()
    }

    /// Answers on the main queue: text, or what went wrong. `quick`: the driver waits. `slow`: preparing a trip, time does not matter.
    /// When the first model does not answer soon, a second one gets the same question; the first good answer counts.
    func ask(_ body: String, wav: Data?, pic: Data?, imgs: [String] = [], quick: Bool = false, slow: Bool = false, _ done: @escaping (String?, String?, Int) -> Void) {
        let t0 = Date(), k = Self.key
        guard !k.isEmpty else { DispatchQueue.main.async { done(nil, "key", 0) }; return }
        guard let j = Self.fill(body, wav, pic, imgs) else { DispatchQueue.main.async { done(nil, "form", 0) }; return }
        DispatchQueue.main.async {
            let now = Date()
            var line = self.models.filter { (self.rest[$0] ?? .distantPast) < now }, over = false, out = 0, last = "limit", again = 1
            if line.isEmpty { line = self.models.filter { (self.rest[$0] ?? .distantPast).timeIntervalSince(now) < 30 } }
            let end = { (t: String?, e: String?) in guard !over else { return }; over = true; done(t, e, Int(Date().timeIntervalSince(t0) * 1000)) }
            var next: (() -> Void)!
            next = {
                guard !over else { return }
                if line.isEmpty, again > 0, last == "busy", Date().timeIntervalSince(t0) < (slow ? 30 : 6) { again -= 1; line = Array(self.models.prefix(2)) }
                guard !line.isEmpty else { if out == 0 { end(nil, last); next = nil }; return }
                let m = line.removeFirst(); out += 1
                self.go(m, j, k, quick, slow ? 40 : 14) { t, e in
                    out -= 1
                    if let t { Log.add("Gemini \(m) answered after \(Int(Date().timeIntervalSince(t0) * 1000)) ms"); end(t, nil); return }
                    last = e == "net" && out > 0 ? last : e ?? "busy"
                    if e == "key" { end(nil, "key"); return }
                    if e == "net" { if out == 0 { end(nil, "net") }; return }
                    if next != nil { next() }
                }
            }
            guard !line.isEmpty else { end(nil, "limit"); return }
            next()
            for w in slow ? [15.0, 30.0] : [2.2, 5.0] { DispatchQueue.main.asyncAfter(deadline: .now() + w) { if !over, next != nil, out < 3 { next() } } }
        }
    }
    /// Puts the recording and the picture into the question; without one of them its place is taken out.
    static func fill(_ body: String, _ wav: Data?, _ pic: Data?, _ imgs: [String] = []) -> [String: Any]? {
        guard var j = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any], var c = j["contents"] as? [[String: Any]], !c.isEmpty,
              let parts = c[c.count - 1]["parts"] as? [[String: Any]] else { return nil }
        c[c.count - 1]["parts"] = parts.compactMap { p -> [String: Any]? in
            guard var i = p["inline_data"] as? [String: Any], let s = i["data"] as? String else { return p }
            if s.hasPrefix("@@IMG") {
                guard let n = Int(s.dropFirst(5).dropLast(2)), n < imgs.count, !imgs[n].isEmpty else { return nil }
                i["data"] = imgs[n]; return ["inline_data": i]
            }
            guard let d = s == "@@WAV@@" ? wav : pic else { return nil }
            i["data"] = d.base64EncodedString()
            return ["inline_data": i]
        }
        j["contents"] = c
        return j
    }
    /// One question to one model, in simpler forms when Google refuses a part of it.
    private func go(_ m: String, _ j: [String: Any], _ key: String, _ quick: Bool, _ time: Double, _ end: @escaping (String?, String?) -> Void) {
        let f = form[m] ?? 0 // 0: everything, 1: without "store", 2: other thinking word, 3: plain. Only the light models know "minimal"; what a model refused is remembered
        var b = j, g = j["generationConfig"] as? [String: Any] ?? [:]
        if f < 3 { g["thinkingConfig"] = ["thinkingLevel": quick && f < 2 && m.contains("lite") ? "minimal" : "low"]; b["generationConfig"] = g }
        if f == 0 { b["store"] = false } // Google should not keep the question
        var r = URLRequest(url: URL(string: "\(Self.host)/v1beta/models/\(m):generateContent")!)
        r.httpMethod = "POST"; r.timeoutInterval = time; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        net.dataTask(with: r) { d, a, e in
            DispatchQueue.main.async {
                guard let d, let c = (a as? HTTPURLResponse)?.statusCode else { end(nil, (e as? URLError)?.code == .timedOut ? "slow" : "net"); return }
                let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
                if c == 200 {
                    let p = ((o?["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
                    let t = p.filter { $0["thought"] as? Bool != true }.compactMap { $0["text"] as? String }.joined()
                    end(t.isEmpty ? nil : t, t.isEmpty ? "busy" : nil); return
                }
                let why = (o?["error"] as? [String: Any])?["message"] as? String ?? ""
                Log.add("Gemini \(m): \(c) \(why.prefix(160))")
                if c == 401 || c == 403 || why.lowercased().contains("api key") { end(nil, "key") }
                else if c == 400, f < 3 { self.form[m] = f + 1; UserDefaults.standard.set(self.form, forKey: "gem.form"); self.go(m, j, key, quick, time, end) }
                else if c == 429 {
                    // Google says which limit it was: the one per minute or the one per day
                    self.rest[m] = Date().addingTimeInterval(String(decoding: d, as: UTF8.self).contains("PerDay") ? 7200 : 65); end(nil, "limit")
                }
                else if c == 404 { self.rest[m] = Date().addingTimeInterval(86400); end(nil, "busy") }
                else if c >= 500 { self.rest[m] = Date().addingTimeInterval(25); end(nil, "busy") }
                else { end(nil, "error \(c)") }
            }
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
        let body = "{\"contents\":[{\"role\":\"user\",\"parts\":[{\"text\":\"hello\"},{\"inline_data\":{\"mime_type\":\"image/jpeg\",\"data\":\"@@IMG0@@\"}},{\"inline_data\":{\"mime_type\":\"image/jpeg\",\"data\":\"@@PIC@@\"}},{\"inline_data\":{\"mime_type\":\"audio/wav\",\"data\":\"@@WAV@@\"}}]}],\"generationConfig\":{\"maxOutputTokens\":100}}"
        let w = Cloud.wav(tape); if let o = ProcessInfo.processInfo.environment["FS_OUT"] { try? w?.write(to: URL(fileURLWithPath: o + "/say.wav")) }
        c.ask(body, wav: w, pic: Data([255, 216, 255, 224, 1, 2, 3]), imgs: [Data([255, 216, 255, 9]).base64EncodedString()], quick: true) { t, e, ms in Cloud.save(""); done("\(t ?? "nothing") \(e ?? "") \(ms) ms, key gone \(Cloud.key.isEmpty)") }
    }
}
#endif
