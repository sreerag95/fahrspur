import AVFoundation
import CoreLocation
import UIKit
import UserNotifications

/// Notices when the phone leaves the car, saves the place, and asks for a photo of the parking sign. Everything stays on the phone.
final class Parked: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Parked()
    /// The page, when it is there: it knows whether this is the end of the trip.
    var onLeft: ((String) -> Bool)?
    /// A trip is not at its end yet: a stop for fuel is no parking.
    var mid = false
    private let d = UserDefaults.standard
    private var pending: DispatchWorkItem?
    private var fast = 0.0, lastFast = Date.distantPast
    private var once: Once?

    func begin() {
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        c.setNotificationCategories([UNNotificationCategory(identifier: "PARK", actions: [
            UNNotificationAction(identifier: "photo", title: "Take a photo", options: [.foreground]),
            UNNotificationAction(identifier: "none", title: "No sign here", options: [])], intentIdentifiers: [])])
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] m in self?.route(m) }
    }
    /// `quiet`: home and work, where nobody needs to look at a sign.
    func set(on: Bool, quiet: [[Double]], ask: Bool) {
        d.set(on, forKey: "park.auto"); d.set(quiet, forKey: "park.quiet")
        if on, ask { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in Log.add("notes allowed: \(ok)") } }
    }
    private var on: Bool { d.object(forKey: "park.auto") as? Bool ?? true }

    // MARK: which device is the car
    private static func id(_ p: AVAudioSessionPortDescription) -> String { String(p.uid.prefix(17)) }
    private func isCar(_ p: AVAudioSessionPortDescription) -> Bool {
        if p.portType == .carAudio { return true }
        guard [.bluetoothHFP, .bluetoothA2DP, .bluetoothLE].contains(p.portType) else { return false }
        return p.portName.uppercased().contains("BMW") || (d.stringArray(forKey: "park.cars") ?? []).contains(Self.id(p))
    }
    /// A device that stays connected for a minute and a half of real driving, and is no headphone, is the car.
    func moving(_ v: Double) {
        let n = Date(), gap = n.timeIntervalSince(lastFast); lastFast = n
        guard v > 8, gap < 5 else { if v < 3 || gap > 60 { fast = 0 }; return }
        fast += gap
        guard fast > 90 else { return }
        fast = 0
        let r = AVAudioSession.sharedInstance().currentRoute
        var l = d.stringArray(forKey: "park.cars") ?? []
        for p in r.outputs + r.inputs where [.bluetoothHFP, .bluetoothA2DP, .bluetoothLE].contains(p.portType) {
            let n = p.portName.lowercased()
            guard !["airpod", "bud", "beats", "headphone", "ear"].contains(where: n.contains), !l.contains(Self.id(p)) else { continue }
            l.append(Self.id(p)); d.set(Array(l.suffix(3)), forKey: "park.cars"); Log.add("this is the car: \(p.portType.rawValue)")
        }
    }
    private func route(_ m: Notification) {
        let why = AVAudioSession.RouteChangeReason(rawValue: m.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0)
        let now = AVAudioSession.sharedInstance().currentRoute
        if (now.outputs + now.inputs).contains(where: isCar) { if pending != nil { pending?.cancel(); pending = nil; Log.add("car is back") }; return }
        guard on, why == .oldDeviceUnavailable, let r = m.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription, (r.outputs + r.inputs).contains(where: isCar) else { return }
        Log.add("car disconnected"); left(after: 15, tries: 3)
    }
    /// Waits a little: a short break of the connection is not the end of the drive.
    func left(after: Double, tries: Int) {
        pending?.cancel()
        let t = UIApplication.shared.beginBackgroundTask(withName: "parked")
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pending = nil
            if let p = Place.track.last, p.speed > 3, p.timestamp.timeIntervalSinceNow > -12 {
                Log.add("still driving, not parked"); if tries > 0 { self.left(after: 25, tries: tries - 1) }
            } else { self.save(nil) { _ in } }
            UIApplication.shared.endBackgroundTask(t)
        }
        pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + after, execute: w)
    }

    // MARK: the place
    /// Under a roof there is no position: then the last good one before it, marked as "near".
    func save(_ given: CLLocation?, _ done: @escaping (Bool) -> Void) {
        let good = Place.track.last { $0.horizontalAccuracy <= 35 && $0.timestamp.timeIntervalSinceNow > -900 }
        if let p = given { keep(p, false); return done(true) }
        if let g = good, g.timestamp.timeIntervalSinceNow > -120 { keep(g, false); return done(true) }
        once = Once { [weak self] p in
            self?.once = nil
            if let p, p.horizontalAccuracy <= 80 { self?.keep(p, false); done(true) } else if let g = good { self?.keep(g, true); done(true) } else { Log.add("parked, but no position"); done(false) }
        }
    }
    private func keep(_ p: CLLocation, _ near: Bool) {
        let c = p.coordinate, quiet = (d.array(forKey: "park.quiet") as? [[Double]] ?? []).contains { $0.count == 2 && CLLocation(latitude: $0[1], longitude: $0[0]).distance(from: p) < 150 }
        let j = "{\"ll\":[\(c.longitude),\(c.latitude)],\"at\":\(Int(Date().timeIntervalSince1970 * 1000)),\"near\":\(near),\"ask\":\(!quiet)}"
        d.set(j, forKey: "parked.new"); Log.add("car saved\(near ? ", last good position" : "")\(quiet ? ", at home or work" : "")")
        let there = onLeft?(j) == true
        if quiet || mid { return }
        if !there || UIApplication.shared.applicationState != .active { ask() }
    }
    /// Read once by the page.
    func take() -> String? { let j = d.string(forKey: "parked.new"); d.removeObject(forKey: "parked.new"); return j }

    // MARK: the question
    func ask() {
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return Log.add("no notes allowed") }
            for (id, s, title, text) in [("sign0", 1.0, "Your car is saved", "Take a photo of the parking sign? I tell you if you may stay, and how long."), ("sign1", 240.0, "Parking sign not checked yet", "One photo now can save you a fine.")] {
                let n = UNMutableNotificationContent()
                n.title = title; n.body = text; n.sound = .default; n.categoryIdentifier = "PARK"; n.interruptionLevel = .timeSensitive
                c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: s, repeats: false)))
            }
            Log.add("asked for the parking sign")
        }
    }
    func asked() { let c = UNUserNotificationCenter.current(); c.removePendingNotificationRequests(withIdentifiers: ["sign0", "sign1"]); c.removeDeliveredNotifications(withIdentifiers: ["sign0", "sign1"]) }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner, .sound]) }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        if r.notification.request.identifier.hasPrefix("sign") {
            asked()
            if r.actionIdentifier == "photo" || r.actionIdentifier == UNNotificationDefaultActionIdentifier { Errand.push("sign") }
        }
        done()
    }
}

/// One position, or nil after a few seconds.
private final class Once: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var done: ((CLLocation?) -> Void)?
    init(_ f: @escaping (CLLocation?) -> Void) {
        done = f; super.init()
        m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyBest
        guard [.authorizedWhenInUse, .authorizedAlways].contains(m.authorizationStatus) else { DispatchQueue.main.async { self.end(nil) }; return }
        m.requestLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in self?.end(nil) }
    }
    private func end(_ p: CLLocation?) { let f = done; done = nil; f?(p) }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { end(l.last) }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { end(nil) }
}
