import ActivityKit
import Foundation

/// Keeps the card on the lock screen and the CarPlay dashboard up to date.
final class Card {
    private var live: Any?
    private var asked = false
    init() {
        // cards left over from a drive that ended suddenly
        if #available(iOS 16.2, *) { Task { for a in Activity<TripActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) } } }
    }
    func show(_ b: [String: Any]) {
        guard #available(iOS 16.2, *) else { return }
        func t(_ k: String) -> String { b[k] as? String ?? "" }
        guard b["on"] as? Bool == true else {
            let a = live as? Activity<TripActivity>; live = nil; asked = false
            Task { await a?.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let s = ActivityContent(state: TripActivity.ContentState(arrow: t("arrow"), dist: t("dist"), what: t("what"), road: t("road"), eta: t("eta"), left: t("left"), limit: t("limit"), lanes: t("lanes"), works: b["works"] as? Bool ?? false, speed: t("speed"), street: t("street"), next: t("next"), warn: t("warn"), light: t("light"), fast: b["fast"] as? Bool ?? false, free: b["free"] as? Bool ?? false), staleDate: Date().addingTimeInterval(180))
        if let a = live as? Activity<TripActivity> { Task { await a.update(s) }; return }
        guard !asked else { return }
        asked = true
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { Log.add("card: Live Activities are switched off"); return }
        do { live = try Activity.request(attributes: TripActivity(goal: t("goal")), content: s); Log.add("card: shown") } catch { Log.add("card: \(error)") }
    }
}
