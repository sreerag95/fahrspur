import AppIntents
import UIKit
import UserNotifications

/// Waze runs beside Yatra: it is opened with the same destination, and Yatra comes back to the front.
/// iOS lets no app return by itself. Apple's Shortcuts app may bring it back, so that way is always tried first: a shortcut with the one
/// action below. As long as the driver has no such shortcut, a note at the top of the screen brings him back with one tap.
final class Beside {
    static let shared = Beside()
    static let name = "Yatra and Waze"
    private let d = UserDefaults.standard
    private var goal: URL?, at = Date.distantPast, told: ((Bool) -> Void)?, touring = false, opened = false
    var onState: (() -> Void)?
    /// How long Waze stays in front: it has to load, find the way and start.
    var stay = 6.0
    /// "": not tried yet. "ok": it came back by itself. "none": there is no such shortcut. "stop": the shortcut did not get to its end. After "none" and "stop" it is tried again only when the driver asks for it.
    var state: String {
        get { d.string(forKey: "waz.cut") ?? "" }
        set { guard newValue != state else { return }; d.set(newValue, forKey: "waz.cut"); Log.add("return from Waze: \(newValue.isEmpty ? "will try the shortcut" : newValue)"); onState?() }
    }
    static var there: Bool { UIApplication.shared.canOpenURL(URL(string: "waze://")!) }
    private var fresh: Bool { Date().timeIntervalSince(at) < 60 }

    func go(_ la: Double, _ lo: Double, _ done: @escaping (Bool) -> Void) { open(URL(string: "waze://?ll=\(la),\(lo)&navigate=yes")!, done) }
    /// From the settings, while the car stands: does it come back?
    func trial(_ done: @escaping (Bool) -> Void) { if state != "ok" { state = "" }; open(URL(string: "waze://")!, done) }

    private func open(_ w: URL, _ done: @escaping (Bool) -> Void) {
        guard Self.there, UIApplication.shared.applicationState == .active else { Log.add("Waze not opened: not on this phone, or Yatra is not in front"); return done(false) }
        goal = w; at = Date()
        guard state == "" || state == "ok", let n = Self.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let u = URL(string: "shortcuts://x-callback-url/run-shortcut?name=\(n)&x-error=yatra%3A%2F%2Fwaze-none") else { return plain(w, done) }
        told = done
        UIApplication.shared.open(u) { ok in
            Log.add("shortcut for Waze started: \(ok)")
            if !ok { self.told = nil; self.plain(w, done) }
        }
    }
    /// What the action of the shortcut does. Yatra is in front for a moment, opens Waze and waits. Then iOS runs "Back to Yatra".
    @MainActor func tour() async {
        touring = true
        let bg = UIApplication.shared.beginBackgroundTask(withName: "waze")
        defer { UIApplication.shared.endBackgroundTask(bg) }
        for _ in 0..<25 where UIApplication.shared.applicationState != .active { try? await Task.sleep(nanoseconds: 100_000_000) }
        let w = fresh ? goal ?? URL(string: "waze://")! : URL(string: "waze://")!
        let ok = await UIApplication.shared.open(w)
        opened = ok
        Log.add("the shortcut opened Waze: \(ok), stays \(Int(stay)) s")
        if ok { try? await Task.sleep(nanoseconds: UInt64(stay * 1e9)) }
    }
    func back() {
        Log.add(String(format: "back from Waze by itself after %.1f s", Date().timeIntervalSince(at)))
        touring = false; state = "ok"; end(opened)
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
        guard told != nil else { return }
        // Shortcuts asked something and was left, or the driver came back with a tap before the time was over
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard self.told != nil, UIApplication.shared.applicationState == .active else { return }
            if self.touring { self.touring = false; return self.end(self.opened) }
            // it never came to the action: so Waze opens the plain way, now and at the next starts
            let f = self.told!; self.told = nil; self.state = "stop"
            if let w = self.goal { self.plain(w, f) } else { f(false) }
        }
    }
    private func end(_ ok: Bool) { let t = told; told = nil; t?(ok) }

    /// Links that open Yatra: from Shortcuts, a widget, or an automation.
    func link(_ u: URL) {
        guard u.scheme == "yatra", let h = u.host?.lowercased() else { return }
        guard h == "waze-none" else { if Way(rawValue: h) != nil { Errand.push(h) }; return }
        let why = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "errorMessage" }?.value ?? ""
        Log.add(String(format: "the shortcut says after %.1f s: ", Date().timeIntervalSince(at)) + why.prefix(120))
        guard fresh, let w = goal, let f = told else { return }
        told = nil
        if touring { touring = false; state = "stop"; return f(true) }
        state = "none"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.plain(w, f) }
    }
}

/// The one action of the shortcut. A new shortcut takes its name from it, and by this name Yatra finds it.
struct YatraAndWaze: AppIntent {
    static var title: LocalizedStringResource = "Yatra and Waze"
    static var description = IntentDescription("Opens Waze beside Yatra, and brings Yatra back to the front after some seconds.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult & OpensIntent {
        await Beside.shared.tour()
        return .result(opensIntent: BackToYatra())
    }
}
struct BackToYatra: AppIntent {
    static var title: LocalizedStringResource = "Back to Yatra"
    static var description = IntentDescription("Brings Yatra to the front.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Beside.shared.back(); return .result() }
}
