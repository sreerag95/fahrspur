import UIKit
import UserNotifications

/// Waze runs beside Yatra: it is opened with the same destination, and Yatra comes back to the front.
/// iOS lets no app return by itself. Apple's own Shortcuts app may open both, one after the other, so that way is always tried first.
/// As long as the driver has no such shortcut, a note at the top of the screen brings him back with one tap.
final class Beside {
    static let shared = Beside()
    static let name = "Yatra and Waze"
    private let d = UserDefaults.standard
    private var goal: URL?, at = Date.distantPast, told: ((Bool) -> Void)?
    var onState: (() -> Void)?
    /// "": not tried yet. "ok": it came back by itself. "none": there is no such shortcut. "stop": the shortcut did not get to its end.
    var state: String { get { d.string(forKey: "waz.cut") ?? "" } set { d.set(newValue, forKey: "waz.cut"); Log.add("return from Waze: \(newValue.isEmpty ? "will try the shortcut" : newValue)"); onState?() } }
    static var there: Bool { UIApplication.shared.canOpenURL(URL(string: "waze://")!) }
    /// Where the action of the shortcut shall go to. Without a trip it only opens Waze.
    var next: URL { if let u = goal, Date().timeIntervalSince(at) < 60 { return u }; return URL(string: "waze://")! }

    func go(_ la: Double, _ lo: Double, _ done: @escaping (Bool) -> Void) { open(URL(string: "waze://?ll=\(la),\(lo)&navigate=yes")!, done) }
    /// From the settings, while the car stands: does it come back?
    func trial(_ done: @escaping (Bool) -> Void) { if state != "ok" { state = "" }; open(URL(string: "waze://")!, done) }

    private func open(_ w: URL, _ done: @escaping (Bool) -> Void) {
        guard Self.there, UIApplication.shared.applicationState == .active else { Log.add("Waze not opened: not on this phone, or Yatra is not in front"); return done(false) }
        goal = w; at = Date()
        guard state != "none", let t = w.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let n = Self.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let u = URL(string: "shortcuts://x-callback-url/run-shortcut?name=\(n)&input=text&text=\(t)&x-success=yatra%3A%2F%2Fwaze-ok&x-cancel=yatra%3A%2F%2Fwaze-stop&x-error=yatra%3A%2F%2Fwaze-none") else { return plain(w, done) }
        told = done
        UIApplication.shared.open(u) { ok in
            Log.add("shortcut for Waze started: \(ok)")
            if !ok { self.told = nil; self.plain(w, done) }
        }
    }
    /// Waze opens, and a note brings the driver back.
    private func plain(_ w: URL, _ done: @escaping (Bool) -> Void) {
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async {
                UIApplication.shared.open(w) { opened in
                    Log.add("Waze opened: \(opened), note allowed: \(ok)"); done(opened)
                    guard opened, ok else { return }
                    let n = UNMutableNotificationContent()
                    n.title = "Back to Yatra"; n.body = "Waze is running. Tap here."; n.interruptionLevel = .timeSensitive
                    c.add(UNNotificationRequest(identifier: "waze", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)))
                }
            }
        }
    }
    /// Yatra is in front again.
    func front() {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ["waze"]); c.removeDeliveredNotifications(withIdentifiers: ["waze"])
        // back after the shortcut, and it did not complain: also good if it never says so itself
        if told != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.end(true) } }
    }
    private func end(_ ok: Bool) { let t = told; told = nil; t?(ok) }

    /// Links that open Yatra: from the shortcut, a widget, or an automation.
    func link(_ u: URL) {
        guard u.scheme == "yatra", let h = u.host?.lowercased() else { return }
        let took = Date().timeIntervalSince(at)
        switch h {
        case "waze-ok", "back": if took < 60 { if state != "ok" { state = "ok" }; end(true) }
        case "waze-stop": if took < 60 { state = "stop"; end(true) }
        case "waze-none":
            let why = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "errorMessage" }?.value ?? ""
            Log.add(String(format: "the shortcut says after %.1f s: ", took) + why.prefix(120))
            guard took < 60, let w = goal else { return }
            // at once: there is none. Later: it has opened Waze, and then something failed
            if took > 4 { state = "stop"; return end(true) }
            let f = told; told = nil; state = "none"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.plain(w) { f?($0) } }
        default: if Way(rawValue: h) != nil { Errand.push(h) }
        }
    }
}
