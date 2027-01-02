import UIKit
import AVFoundation
import CoreImage

/// Pictures and short clips of a drive, so that mistakes can be looked at later. They stay on this phone until the driver shares them.
/// People's heads and the number plates are made unreadable before anything is written. Nothing is recorded all the time:
/// only the last ten seconds are held in memory, and written when something happens.
final class Keep {
    static let shared = Keep()
    #if targetEnvironment(simulator)
    private let q = DispatchQueue(label: "keep", qos: .userInteractive)
    #else
    private let q = DispatchQueue(label: "keep", qos: .utility)
    #endif
    private let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("rides")
    private var dir: URL?, n = 0, clips = 0, bytes = 0, t0 = Date()
    private var ring = [(Double, Data)](), cuts = [(Double, String)](), tRing = 0.0
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private(set) var on = false
    private var ready = true
    static let clipLimit = 24, rideLimit = 90_000_000

    func begin() {
        q.async {
            self.tidy()
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let d = self.root.appendingPathComponent("ride_" + f.string(from: Date()))
            guard (try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)) != nil else { return }
            self.dir = d; self.n = 0; self.clips = 0; self.bytes = 0; self.ring = []; self.cuts = []; self.tRing = 0; self.t0 = Date(); self.packed = Data(); self.boxBytes = 0; self.seeAt = -1; self.on = true; Log.add("keeping moments of this drive")
        }
    }
    func end() { q.async { for c in self.cuts { self.cut(c) }; self.cuts = []; self.flush(); if self.on { Log.add("kept \(self.n) moments, \(self.clips) clips, \(self.bytes / 1000) kB, sensors \(self.boxBytes / 1000) kB") }; self.on = false; self.ring = []
        if let d = self.dir, self.n == 0, self.clips == 0 { try? FileManager.default.removeItem(at: d) }
        self.dir = nil } }

    /// The picture at most `width` long, with heads and number plates as big squares that nobody can read.
    func safe(_ px: CVPixelBuffer, _ o: [FSDet], _ width: CGFloat) -> CGImage? {
        let i = CIImage(cvPixelBuffer: px), k = min(1, width / max(i.extent.width, i.extent.height)), s = i.transformed(by: CGAffineTransform(scaleX: k, y: k))
        guard let g = ci.createCGImage(s, from: s.extent.integral) else { return nil }
        let W = g.width, H = g.height, row = W * 4
        guard let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue), let m = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        c.draw(g, in: CGRect(x: 0, y: 0, width: W, height: H))
        for x in o {
            let w = CGFloat(x.w), h = CGFloat(x.h), l = CGFloat(x.x) - w / 2, t = CGFloat(x.y) - h / 2
            guard h > 26 else { continue }
            var b: CGRect
            switch x.k {
            case 0, 1, 3: b = CGRect(x: l - w * 0.14, y: t - h * 0.07, width: w * 1.28, height: h * 0.34)
            case 2, 4, 5: b = CGRect(x: l + w * 0.03, y: t + h * 0.42, width: w * 0.94, height: h * 0.56)
            default: continue
            }
            b = CGRect(x: b.minX * k, y: b.minY * k, width: b.width * k, height: b.height * k).integral.intersection(CGRect(x: 0, y: 0, width: W, height: H))
            guard !b.isNull, b.width > 1, b.height > 1 else { continue }
            let q = max(5, Int(min(b.width, b.height * 2) / 7)), x1 = Int(b.maxX), y1 = Int(b.maxY)
            var y = Int(b.minY)
            while y < y1 { let ye = min(y + q, y1); var x = Int(b.minX)
                while x < x1 { let xe = min(x + q, x1), n = (xe - x) * (ye - y); var r = 0, gr = 0, bl = 0
                    for j in y..<ye { var p = m + j * row + x * 4; for _ in x..<xe { r += Int(p[0]); gr += Int(p[1]); bl += Int(p[2]); p += 4 } }
                    let R = UInt8(r / n), G = UInt8(gr / n), B = UInt8(bl / n)
                    for j in y..<ye { var p = m + j * row + x * 4; for _ in x..<xe { p[0] = R; p[1] = G; p[2] = B; p += 4 } }
                    x = xe }
                y = ye }
        }
        return c.makeImage()
    }
    private var ms = 0.0, fed = 0

    // The numbers that the networks and the GPS gave during the drive, without pictures and without sound. With them the same drive can be driven
    // again on a desk, to see where the app was wrong. Written in small packed pieces: four bytes length, then the piece.
    private var packed = Data(), boxBytes = 0, seeAt = -1.0
    static let boxLimit = 30_000_000
    func box(_ s: String) {
        guard on else { return }
        let t = Date().timeIntervalSince(t0)
        q.async {
            if s.hasPrefix("window.fsSee") { if t - self.seeAt < 0.18 { return }; self.seeAt = t }
            self.packed.append(Data("\(Int(t * 1000)) \(s)\n".utf8))
            if self.packed.count > 240_000 { self.flush() }
        }
    }
    private func flush() {
        defer { packed = Data() }
        guard let dir, !packed.isEmpty, boxBytes < Self.boxLimit, let z = try? (packed as NSData).compressed(using: .zlib) as Data else { return }
        var n = UInt32(z.count).littleEndian; let d = Data(bytes: &n, count: 4) + z, u = dir.appendingPathComponent("sensors.bin")
        if let h = try? FileHandle(forWritingTo: u) { _ = try? h.seekToEnd(); try? h.write(contentsOf: d); try? h.close() } else { try? d.write(to: u) }
        boxBytes += d.count
    }

    /// Five small pictures a second for the clips. Called from the camera queue; busy times are skipped.
    func feed(_ px: CVPixelBuffer, _ o: [FSDet], _ t: Double, _ gap: Double = 0.19) {
        guard on, ready, t - tRing > gap else { return }
        tRing = t; ready = false
        q.async {
            autoreleasepool {
                let a = CACurrentMediaTime()
                if let d = self.safe(px, o, 854).flatMap({ UIImage(cgImage: $0).jpegData(compressionQuality: 0.5) }) { self.ring.append((t, d)) }
                self.ms += (CACurrentMediaTime() - a) * 1000; self.fed += 1; if self.fed == 5 || self.fed == 20 || self.fed % 1000 == 0 { Log.add(String(format: "recorder: %.1f ms for a picture", self.ms / Double(self.fed))) }
                while let f = self.ring.first, t - f.0 > 16 { self.ring.removeFirst() }
                let due = self.cuts.filter { t - $0.0 > 5 }
                if !due.isEmpty { self.cuts.removeAll { t - $0.0 > 5 }; due.forEach(self.cut) }
            }
            self.ready = true
        }
    }
    private func add(_ name: String, _ d: Data) { guard let dir, bytes < Self.rideLimit else { return }; try? d.write(to: dir.appendingPathComponent(name)); bytes += d.count }

    /// One moment: the camera picture, the screen as the driver saw it, and the numbers behind it.
    func moment(_ px: CVPixelBuffer, _ o: [FSDet], _ t: Double, why: String, info: String, see: String, over: UIImage?, clip: Bool) {
        guard on else { return }
        q.async {
            autoreleasepool {
                guard self.dir != nil, self.n < 400 else { return }
                self.n += 1
                let id = String(format: "%03d", self.n), g = self.safe(px, o, 1280)
                if let d = g.flatMap({ UIImage(cgImage: $0).jpegData(compressionQuality: 0.62) }) { self.add("\(id)_camera.jpg", d) }
                if let over, let c = over.cgImage, let g {
                    let s = CGSize(width: c.width, height: c.height), k = max(s.width / CGFloat(g.width), s.height / CGFloat(g.height)), w = CGFloat(g.width) * k, h = CGFloat(g.height) * k
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
                    let p = UIGraphicsImageRenderer(size: s, format: f).image { _ in
                        UIImage(cgImage: g).draw(in: CGRect(x: (s.width - w) / 2, y: (s.height - h) / 2, width: w, height: h)); UIImage(cgImage: c).draw(in: CGRect(origin: .zero, size: s)) }
                    if let d = p.jpegData(compressionQuality: 0.62) { self.add("\(id)_screen.jpg", d) }
                }
                let line = "{\"id\":\"\(id)\",\"why\":\(Self.quote(why)),\"sec\":\(Int(Date().timeIntervalSince(self.t0))),\"info\":\(info.isEmpty ? "null" : info),\"see\":\(Self.quote(see))}\n"
                let u = self.dir!.appendingPathComponent("moments.jsonl")
                if let h = try? FileHandle(forWritingTo: u) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(line.utf8)); try? h.close() } else { try? Data(line.utf8).write(to: u) }
                if clip, self.clips + self.cuts.count < Self.clipLimit, (self.cuts.last.map { t - $0.0 > 6 } ?? true) { self.cuts.append((t, id)) }
            }
        }
    }
    static func quote(_ s: String) -> String { (try? String(decoding: JSONEncoder().encode(s), as: UTF8.self)) ?? "\"\"" }

    private func cut(_ c: (Double, String)) {
        guard let dir, bytes < Self.rideLimit else { Log.add("no clip: full"); return }
        let f = ring.filter { $0.0 > c.0 - 10.5 && $0.0 < c.0 + 5.5 }
        guard f.count > 6, let one = UIImage(data: f[0].1)?.cgImage else { Log.add("no clip: only \(f.count) pictures of \(ring.count)"); return }
        let w = one.width / 2 * 2, h = one.height / 2 * 2, u = dir.appendingPathComponent("\(c.1)_clip.mp4")
        guard let wr = try? AVAssetWriter(outputURL: u, fileType: .mp4) else { Log.add("no clip: no writer"); return }
        let inp = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_300_000]])
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: inp, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()])
        guard wr.canAdd(inp) else { Log.add("no clip: settings refused"); return }
        wr.add(inp); guard wr.startWriting() else { Log.add("no clip: \(wr.error?.localizedDescription ?? "")"); return }
        wr.startSession(atSourceTime: .zero)
        for x in f {
            autoreleasepool {
                guard let pool = ad.pixelBufferPool, let g = UIImage(data: x.1)?.cgImage, g.width / 2 * 2 == w, g.height / 2 * 2 == h else { return }
                var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b); guard let b else { return }
                ci.render(CIImage(cgImage: g), to: b)
                var tries = 0; while !inp.isReadyForMoreMediaData, tries < 200 { usleep(5000); tries += 1 }
                if inp.isReadyForMoreMediaData { ad.append(b, withPresentationTime: CMTime(seconds: x.0 - f[0].0, preferredTimescale: 600)) }
            }
        }
        inp.markAsFinished()
        let s = DispatchSemaphore(value: 0); wr.finishWriting { s.signal() }; _ = s.wait(timeout: .now() + 12)
        if wr.status == .completed { clips += 1; bytes += (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0 } else { try? FileManager.default.removeItem(at: u); Log.add("clip failed: \(wr.error?.localizedDescription ?? "?")") }
    }

    private func rides() -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("ride_") }.sorted { $0.lastPathComponent < $1.lastPathComponent } }
    /// The five newest drives stay, for two weeks at most.
    private func tidy() {
        let a = rides(); let old = Date().addingTimeInterval(-14 * 86400)
        for (i, u) in a.enumerated() where i < a.count - 4 || ((try? u.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()) < old { try? FileManager.default.removeItem(at: u) }
    }
    func wipe() { q.async { for u in self.rides() where u != self.dir { try? FileManager.default.removeItem(at: u) } } }
    /// "2 drives, 31 pictures, 6 clips, 24 MB"
    func count(_ f: @escaping (Int, Int, Int, Int) -> Void) {
        q.async {
            var p = 0, c = 0, b = 0; let a = self.rides()
            for r in a { for u in (try? FileManager.default.contentsOfDirectory(at: r, includingPropertiesForKeys: [.fileSizeKey])) ?? [] { b += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0; if u.lastPathComponent.hasSuffix("_camera.jpg") { p += 1 }; if u.pathExtension == "mp4" { c += 1 } } }
            DispatchQueue.main.async { f(a.count, p, c, b / 1_000_000) }
        }
    }
    /// The newest drive with the log, in zip files of at most 25 MB, small enough to send in a chat.
    func pack(_ log: URL?, _ done: @escaping ([URL]) -> Void) {
        q.async {
            let fm = FileManager.default, tmp = fm.temporaryDirectory.appendingPathComponent("ride-zip")
            try? fm.removeItem(at: tmp); try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            var parts = [[URL]](), size = 0
            func put(_ u: URL) { let s = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0; if parts.isEmpty || size + s > 25_000_000 { parts.append([]); size = 0 }; parts[parts.count - 1].append(u); size += s }
            if let log { put(log) }
            if let r = self.rides().last { for u in ((try? fm.contentsOfDirectory(at: r, includingPropertiesForKeys: [.fileSizeKey])) ?? []).sorted(by: { ($0.pathExtension == "jsonl" ? "0" : $0.lastPathComponent) < ($1.pathExtension == "jsonl" ? "0" : $1.lastPathComponent) }) { put(u) } }
            var out = [URL]()
            for (i, p) in parts.enumerated() {
                // the log is small and the most important: every part carries it, so nothing is lost when only one part is sent
                let n = parts.count < 2 ? "Yatra-ride" : "Yatra-ride-\(i + 1)-of-\(parts.count)"
                let d = tmp.appendingPathComponent(n); try? fm.createDirectory(at: d, withIntermediateDirectories: true)
                for u in p { try? fm.copyItem(at: u, to: d.appendingPathComponent(u.lastPathComponent)) }
                if i > 0, let log { try? fm.copyItem(at: log, to: d.appendingPathComponent(log.lastPathComponent)) }
                var e: NSError?; let z = tmp.appendingPathComponent(n + ".zip")
                NSFileCoordinator().coordinate(readingItemAt: d, options: .forUploading, error: &e) { t in try? fm.copyItem(at: t, to: z) }
                try? fm.removeItem(at: d)
                if fm.fileExists(atPath: z.path) { out.append(z) }
            }
            DispatchQueue.main.async { done(out) }
        }
    }
}
