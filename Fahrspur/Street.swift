import UIKit
import MapKit

/// Real street pictures from Apple's Look Around. Free, without a key, needs internet. Apple does not allow keeping them, so they stay in memory only.
final class Street {
    private var running = 0, waiting: [() -> Void] = []
    /// A picture at a place, as JPEG text for the page; nil if Apple has none there.
    func picture(_ lat: Double, _ lon: Double, _ w: Double, _ h: Double, _ done: @escaping (String?) -> Void) {
        let go = { [weak self] in
            Task { @MainActor in
                var o: String?
                do {
                    if let s = try await MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)).scene {
                        let p = MKLookAroundSnapshotter.Options()
                        p.size = CGSize(width: w, height: h)
                        let i = try await MKLookAroundSnapshotter(scene: s, options: p).snapshot.image
                        o = i.jpegData(compressionQuality: 0.72)?.base64EncodedString()
                    }
                } catch { Log.add("street picture: \(error.localizedDescription)") }
                done(o)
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
