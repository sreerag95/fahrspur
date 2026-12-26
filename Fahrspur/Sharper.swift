import UIKit
import CoreML

/// Makes a piece of a satellite photo twice as fine with a network (Real-ESRGAN, BSD licence). It clears edges, kerbs and lane lines;
/// it cannot show what the photo never had. One small part at a time, so that the camera's networks never wait long.
final class Sharper {
    private let q = DispatchQueue(label: "sharper", qos: .utility)
    private var net: MLModel?, tried = false, ms = 0.0, n = 0
    private(set) var off = false

    func run(_ b64: String, _ done: @escaping (String?) -> Void) {
        q.async {
            let r: String? = autoreleasepool { self.make(b64) }
            DispatchQueue.main.async { done(r) }
        }
    }
    private func make(_ b64: String) -> String? {
        let heat = ProcessInfo.processInfo.thermalState
        guard !off, heat == .nominal || heat == .fair, !ProcessInfo.processInfo.isLowPowerModeEnabled,
              let d = Data(base64Encoded: b64), let g = UIImage(data: d)?.cgImage, g.width == 512, g.height == 512 else { return nil }
        #if targetEnvironment(simulator)
        if n > 2 { return nil } // far too slow there; the pictures are for looking at
        #endif
        if !tried {
            tried = true
            let c = MLModelConfiguration()
            #if targetEnvironment(simulator)
            c.computeUnits = .cpuOnly
            #else
            c.computeUnits = .cpuAndNeuralEngine
            #endif
            if let u = Bundle.main.url(forResource: "AirSharp", withExtension: "mlmodelc") { net = try? MLModel(contentsOf: u, configuration: c) }
            Log.add("satellite sharpening \(net == nil ? "missing" : "ready")")
        }
        guard let net else { off = true; return nil }
        let t0 = CACurrentMediaTime(), P = 24, S = 560, O = 1024, rgb = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.noneSkipLast.rawValue
        // the photo with a mirrored edge around it, so that the pieces fit together
        var a = [UInt8](repeating: 255, count: 512 * 512 * 4)
        a.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 2048, space: rgb, bitmapInfo: info)?.draw(g, in: CGRect(x: 0, y: 0, width: 512, height: 512))
        }
        let m: [Int] = (0..<S).map { let k = $0 - P; return k < 0 ? -k : k > 511 ? 1022 - k : k }
        var out = [UInt8](repeating: 255, count: O * O * 4)
        for by in 0..<2 { for bx in 0..<2 {
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(nil, 304, 304, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pb)
            guard let pb else { return nil }
            CVPixelBufferLockBaseAddress(pb, [])
            let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(pb)
            a.withUnsafeBufferPointer { a in
                for y in 0..<304 { let sy = m[by * 256 + y] * 2048, o = base + y * row
                    for x in 0..<304 { let s = sy + m[bx * 256 + x] * 4; o[x * 4] = a[s + 2]; o[x * 4 + 1] = a[s + 1]; o[x * 4 + 2] = a[s]; o[x * 4 + 3] = 255 } }
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            guard let i = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: pb)]), let r = try? net.prediction(from: i),
                  let v = r.featureValue(for: "sharp")?.multiArrayValue, v.count == 3 * 512 * 512 else { Log.add("satellite sharpening failed"); off = true; return nil }
            let f = MLShapedArray<Float>(converting: v).scalars
            f.withUnsafeBufferPointer { f in out.withUnsafeMutableBufferPointer { o in
                let K = 512 * 512
                for y in 0..<512 { var p = ((by * 512 + y) * O + bx * 512) * 4, k = y * 512
                    for _ in 0..<512 { o[p] = UInt8(max(0, min(255, f[k] * 255 + 0.5))); o[p + 1] = UInt8(max(0, min(255, f[K + k] * 255 + 0.5))); o[p + 2] = UInt8(max(0, min(255, f[2 * K + k] * 255 + 0.5))); p += 4; k += 1 } }
            } }
        } }
        let jpg: Data? = out.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: O, height: O, bitsPerComponent: 8, bytesPerRow: O * 4, space: rgb, bitmapInfo: info)?.makeImage().flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.82) }
        }
        ms += (CACurrentMediaTime() - t0) * 1000; n += 1
        if n == 1 || n == 12 || n % 100 == 0 { Log.add(String(format: "satellite sharpening: %d pieces, %.0f ms each", n, ms / Double(n))) }
        #if targetEnvironment(simulator)
        if n < 4, let o = ProcessInfo.processInfo.environment["FS_OUT"] { try? d.write(to: URL(fileURLWithPath: o + "/air\(n)_before.jpg")); try? jpg?.write(to: URL(fileURLWithPath: o + "/air\(n)_after.jpg")) }
        #else
        if n == 12, ms / 12 > 1500 { off = true; Log.add("satellite sharpening is too slow on this phone, switched off") }
        #endif
        return jpg.map { "data:image/jpeg;base64," + $0.base64EncodedString() }
    }
}
