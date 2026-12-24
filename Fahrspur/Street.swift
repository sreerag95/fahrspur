import UIKit
import MapKit

/// Real street pictures from Apple's Look Around. Free, without a key, needs internet. Apple does not allow keeping them, so they stay in memory only.
final class Street {
    private var running = 0, waiting: [() -> Void] = []
    /// Tells how much a picture looks along the road.
    var judge: ((CGImage, @escaping (Float) -> Void) -> Void)?
    /// The best picture of some places close together, as JPEG text for the page; nil if Apple has none there.
    /// Apple decides the viewing direction, so the one that looks along the road is taken.
    func picture(_ at: [[Double]], _ w: Double, _ h: Double, _ done: @escaping (String?) -> Void) {
        let go = { [weak self] in
            Task { @MainActor in
                var best: UIImage?, top: Float = -1
                for p in at where p.count == 2 {
                    do {
                        guard let s = try await MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: p[1], longitude: p[0])).scene else { continue }
                        let o = MKLookAroundSnapshotter.Options()
                        o.size = CGSize(width: w, height: h)
                        let i = try await MKLookAroundSnapshotter(scene: s, options: o).snapshot.image
                        var n: Float = 0
                        if at.count > 1, let g = i.cgImage, let judge = self?.judge { n = await withCheckedContinuation { c in judge(g) { c.resume(returning: $0) } } }
                        if n > top { top = n; best = i }
                        if n > 900 { break }
                    } catch { Log.add("street picture: \(error.localizedDescription)") }
                }
                done(best?.jpegData(compressionQuality: 0.72)?.base64EncodedString())
                guard let self else { return }
                self.running -= 1
                if !self.waiting.isEmpty { self.running += 1; self.waiting.removeFirst()() }
            }
        }
        if running < 2 { running += 1; _ = go() } else { waiting.append { _ = go() } }
    }
    /// The full view, to look around by hand. Only for when the car stands.
    func open(_ lat: Double, _ lon: Double, _ from: UIViewController, _ none: @escaping () -> Void) {
        Task { @MainActor in
            guard let s = try? await MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)).scene else { none(); return }
            let v = MKLookAroundViewController(scene: s)
            v.isNavigationEnabled = true
            from.present(v, animated: true)
        }
    }
}
