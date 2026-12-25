import MapKit
import UIKit

/// Apple's own map with live traffic on all roads. It lies below the page, which draws the directions on top.
final class TrafficMap: NSObject, MKMapViewDelegate {
    let view: UIView = { let v = UIView(); v.isHidden = true; return v }()
    private var map: MKMapView?
    private var all = true
    private var sat = false
    private var pad = UIEdgeInsets.zero
    private var route: MKPolyline?

    private func make() -> MKMapView {
        if let map { return map }
        let m = MKMapView(frame: view.bounds)
        m.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        m.delegate = self
        m.showsUserLocation = true
        m.showsCompass = false
        view.addSubview(m)
        map = m
        return m
    }
    private func style(_ m: MKMapView, _ s: Bool) {
        guard s != sat || m.tag == 0 else { return }
        sat = s; m.tag = 1
        let p = MKPointOfInterestFilter(including: [.gasStation, .evCharger, .parking, .hospital])
        if s {
            let c = MKHybridMapConfiguration(elevationStyle: .realistic)
            c.showsTraffic = true; c.pointOfInterestFilter = p; m.preferredConfiguration = c
        } else {
            let c = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .default)
            c.showsTraffic = true; c.pointOfInterestFilter = p; m.preferredConfiguration = c
        }
    }
    func show(_ b: [String: Any]) {
        guard b["on"] as? Bool == true else {
            view.isHidden = true
            map?.removeFromSuperview(); map?.delegate = nil; map = nil; route = nil   // frees its memory
            return
        }
        let m = make()
        view.isHidden = false
        style(m, b["sat"] as? Bool ?? false)
        m.overrideUserInterfaceStyle = b["dark"] as? Bool == true ? .dark : .light
        if let p = b["pad"] as? [Double], p.count == 4 { pad = UIEdgeInsets(top: p[0], left: p[1], bottom: p[2], right: p[3]) }
        all = b["all"] as? Bool ?? true
        if let l = route { m.removeOverlay(l); route = nil }
        let c = (b["pts"] as? [[Double]] ?? []).filter { $0.count == 2 }.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
        guard c.count > 1 else { return }
        let l = MKPolyline(coordinates: c, count: c.count)
        route = l
        m.addOverlay(l, level: .aboveRoads)
        if all { m.setVisibleMapRect(l.boundingMapRect, edgePadding: pad, animated: true) }
    }
    /// Follows the car, looking ahead.
    func follow(_ b: [String: Any]) {
        guard let map, !all, let la = b["lat"] as? Double, let lo = b["lon"] as? Double else { return }
        let hd = b["hd"] as? Double ?? 0, v = b["v"] as? Double ?? 0
        let far = v > 25 ? 1500.0 : v > 14 ? 900.0 : 520.0, r = hd * .pi / 180, ahead = far * 0.16
        let c = CLLocationCoordinate2D(latitude: la + cos(r) * ahead / 111_195, longitude: lo + sin(r) * ahead / (111_195 * cos(la * .pi / 180)))
        UIView.animate(withDuration: 1.0, delay: 0, options: [.curveLinear, .beginFromCurrentState, .allowUserInteraction]) {
            map.camera = MKMapCamera(lookingAtCenter: c, fromDistance: far, pitch: 55, heading: hd)
        }
    }
    func mapView(_ m: MKMapView, rendererFor o: MKOverlay) -> MKOverlayRenderer {
        let r = MKPolylineRenderer(overlay: o)
        r.strokeColor = UIColor(red: 0.12, green: 0.47, blue: 1, alpha: 0.9)
        r.lineWidth = 9
        r.lineCap = .round
        r.lineJoin = .round
        return r
    }
}
