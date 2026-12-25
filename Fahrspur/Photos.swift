import UIKit

/// Street photos for the practice drive, from the open projects Panoramax and KartaView. Kept in memory only while practising.
final class Photos {
    private static let hosts = ["api.panoramax.xyz", "api.kartaview.org", "openstreetcam.org", "openstreetmap.fr", "ign.fr", "kartaview.org", "panoramax.xyz"]
    private var eyes: Eyes?
    private let net: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20; c.httpMaximumConnectionsPerHost = 3
        c.httpAdditionalHeaders = ["User-Agent": "Fahrspur/2.6 (private navigation app)"]
        c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 400 << 20)
        return URLSession(configuration: c)
    }()
    private func ok(_ s: String) -> URL? {
        guard let u = URL(string: s), u.scheme == "https", let h = u.host?.lowercased() else { return nil }
        return Self.hosts.contains { h == $0 || h.hasSuffix("." + $0) } || h.contains("panoramax") ? u : nil
    }
    func text(_ s: String, _ done: @escaping (String?) -> Void) {
        guard let u = ok(s) else { Log.add("photos: address refused \(s.prefix(60))"); done(nil); return }
        net.dataTask(with: u) { d, r, e in
            let good = (r as? HTTPURLResponse)?.statusCode == 200
            if !good { Log.add("photos: \((r as? HTTPURLResponse)?.statusCode ?? 0) \(e?.localizedDescription ?? "")") }
            let t = good ? d.flatMap { String(data: $0, encoding: .utf8) } : nil
            DispatchQueue.main.async { done(t) }
        }.resume()
    }
    func look(_ s: String, _ seq: String, _ pano: Bool, _ turn: Double, _ done: @escaping (String?, String?, String?) -> Void) {
        guard let u = ok(s) else { Log.add("photos: address refused \(s.prefix(60))"); done(nil, nil, nil); return }
        let e = eyes ?? Eyes(); eyes = e
        net.dataTask(with: u) { d, r, _ in
            guard let d, (r as? HTTPURLResponse)?.statusCode == 200, let g = UIImage(data: d)?.cgImage else {
                Log.add("photo missing \((r as? HTTPURLResponse)?.statusCode ?? 0)"); DispatchQueue.main.async { done(nil, nil, nil) }; return
            }
            e.photo(g, seq: seq, pano: pano, turn: turn) { a, b, c in DispatchQueue.main.async { done(a, b, c) } }
        }.resume()
    }
    /// Gives the memory of the networks back.
    func end() { eyes = nil }
}
