import CoreLocation
import EventKit
import UserNotifications

/// Reminders that also come when the app is closed, and the next appointments of the calendar. Everything stays on the phone.
final class Remind {
    static let shared = Remind()
    private let store = EKEventStore()

    /// `at`: milliseconds since 1970. Two notes: 15 minutes before, and at the time itself.
    func set(_ id: String, _ at: Double, _ title: String, _ text: String, early: Double, _ done: @escaping (Bool) -> Void) {
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert, .sound]) { ok, e in
            Log.add("reminder \(id): allowed \(ok) \(e?.localizedDescription ?? "")")
            c.removePendingNotificationRequests(withIdentifiers: [id + "0", id + "1"])
            guard ok else { DispatchQueue.main.async { done(false) }; return }
            for (i, before) in [early, 0].enumerated() {
                let left = at / 1000 - Date().timeIntervalSince1970 - before * 60
                guard left > 20, i == 1 || before > 0 else { continue }
                let n = UNMutableNotificationContent()
                n.title = title; n.body = text; n.sound = .default; n.interruptionLevel = .timeSensitive
                c.add(UNNotificationRequest(identifier: id + "\(i)", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
            }
            DispatchQueue.main.async { done(true) }
        }
    }
    func clear(_ id: String) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id + "0", id + "1"]) }

    /// The appointments of the next 20 hours that have a place.
    func agenda(_ done: @escaping (String) -> Void) {
        let read = { [store] (ok: Bool, _: Error?) in
            var out = [[String: Any]]()
            if ok {
                let p = store.predicateForEvents(withStart: Date(), end: Date().addingTimeInterval(72000), calendars: nil)
                for e in store.events(matching: p).sorted(by: { $0.startDate < $1.startDate }) where !e.isAllDay && e.startDate > Date() {
                    guard let l = e.location?.trimmingCharacters(in: .whitespacesAndNewlines), !l.isEmpty, !l.lowercased().hasPrefix("http"), out.count < 3 else { continue }
                    var o: [String: Any] = ["title": e.title ?? "", "place": l.replacingOccurrences(of: "\n", with: ", "), "at": e.startDate.timeIntervalSince1970 * 1000]
                    if let g = e.structuredLocation?.geoLocation?.coordinate { o["ll"] = [g.longitude, g.latitude] }
                    out.append(o)
                }
            }
            let t = (try? JSONSerialization.data(withJSONObject: ["ok": ok, "l": out])).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
            DispatchQueue.main.async { done(t) }
        }
        if #available(iOS 17.0, *) { store.requestFullAccessToEvents(completion: read) } else { store.requestAccess(to: .event, completion: read) }
    }
}
