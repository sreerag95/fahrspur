import MapKit
import UIKit

/// Street photos for the practice drive, from the open projects Panoramax and KartaView. Kept in memory only while practising.
final class Photos {
    private static let hosts = ["api.panoramax.xyz", "api.kartaview.org", "openstreetcam.org", "openstreetmap.fr", "ign.fr", "kartaview.org", "panoramax.xyz", "api.mobidata-bw.de", "api.parkendd.de"]
    /// The free aerial photos of the German states.
    private static let air = ["www.gds-srv.hessen.de", "geoservices.bayern.de", "owsproxy.lgl-bw.de", "www.wms.nrw.de", "geo4.service24.rlp.de", "geoportal.saarland.de", "geodienste.hamburg.de", "isk.geobasis-bb.de", "geodienste.sachsen.de", "www.geodatenportal.sachsen-anhalt.de", "www.geoproxy.geoportal-th.de", "opendata.lgln.niedersachsen.de", "www.geodaten-mv.de"]
    private var eyes: Eyes?
    private let net: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20; c.httpMaximumConnectionsPerHost = 3
        c.httpAdditionalHeaders = ["User-Agent": "Yatra/3.3 (private navigation app)"]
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
    func aerial(_ s: String, _ done: @escaping (String?) -> Void) {
        guard let u = URL(string: s), u.scheme == "https", Self.air.contains(u.host?.lowercased() ?? "") else { Log.add("aerial: address refused"); done(nil); return }
        net.dataTask(with: u) { d, r, e in
            let ok = (r as? HTTPURLResponse)?.statusCode == 200
            let g = ok ? d.flatMap { UIImage(data: $0) } : nil
            if g == nil { Log.add("aerial \(u.host ?? ""): \((r as? HTTPURLResponse)?.statusCode ?? 0) \(e?.localizedDescription ?? "") \(d.flatMap { String(data: $0.prefix(160), encoding: .utf8) } ?? "")") }
            let t = g?.jpegData(compressionQuality: 0.72).map { "data:image/jpeg;base64," + $0.base64EncodedString() }
            DispatchQueue.main.async { done(t) }
        }.resume()
    }
    /// Apple's satellite picture, looking straight down with north up.
    func satellite(_ la: Double, _ lo: Double, _ m: Double, _ done: @escaping (String?) -> Void) {
        let o = MKMapSnapshotter.Options()
        o.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: la, longitude: lo), latitudinalMeters: m, longitudinalMeters: m)
        o.size = CGSize(width: 500, height: 500)
        o.traitCollection = UITraitCollection(displayScale: 2)
        o.mapType = .satellite
        let s = MKMapSnapshotter(options: o)
        s.start { p, e in
            withExtendedLifetime(s) {}
            if let e { Log.add("satellite: \(e.localizedDescription)") }
            done(p?.image.jpegData(compressionQuality: 0.72).map { "data:image/jpeg;base64," + $0.base64EncodedString() })
        }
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
    #if targetEnvironment(simulator)
    /// Test: photos take the way of the camera pictures through recognition into the recorder.
    func record(_ list: [String], _ over: UIImage?, _ done: @escaping () -> Void) {
        let e = Eyes(); e.recording = true; var g = [CGImage](); let all = DispatchGroup()
        for s in list { guard let u = ok(s) else { continue }; all.enter(); net.dataTask(with: u) { d, _, _ in if let i = d.flatMap({ UIImage(data: $0)?.cgImage }) { DispatchQueue.main.async { g.append(i); all.leave() } } else { all.leave() } }.resume() }
        all.notify(queue: .main) {
            Log.add("recorder test with \(g.count) photos"); guard !g.isEmpty else { done(); return }
            Keep.shared.begin()
            func step(_ n: Int) {
                guard n < 44 else { Keep.shared.end(); done(); return }
                Keep.shared.box("window.fsSee&&fsSee({n:\(n)})"); if n == 3 { Keep.shared.box("route {\"why\":\"test\"}") }
                if n % 9 == 4 { e.keep("test \(n)", "{\"n\":\(n)}", over, n == 13) }
                e.photo(g[n / 9 % g.count], seq: "t", pano: false, turn: 0) { _, _, _ in DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { step(n + 1) } }
            }
            step(0)
        }
    }
    #endif
}
