import AppIntents
import CoreLocation
import Foundation

/// Something Siri, a notification or a shortcut wants from the page. It waits until the page is there.
enum Errand {
    static let note = Notification.Name("yatra.errand")
    private static var next: String?
    static func push(_ k: String, _ t: String = "") {
        DispatchQueue.main.async {
            Log.add("errand: \(k)")
            next = "{\"k\":\(quote(k)),\"t\":\(quote(t))}"
            NotificationCenter.default.post(name: note, object: nil)
        }
    }
    static func take() -> String? { defer { next = nil }; return next }
}

struct TakeMeHome: AppIntent {
    static var title: LocalizedStringResource = "Take me home"
    static var description = IntentDescription("Opens Yatra and starts the way home.")
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { Errand.push("home"); return .result() }
}
struct TakeMeToWork: AppIntent {
    static var title: LocalizedStringResource = "Take me to work"
    static var description = IntentDescription("Opens Yatra and starts the way to work.")
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { Errand.push("work"); return .result() }
}
struct TakeMeToMyCar: AppIntent {
    static var title: LocalizedStringResource = "Take me to my car"
    static var description = IntentDescription("Shows the way to the parked car.")
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { Errand.push("car"); return .result() }
}
struct DriveTo: AppIntent {
    static var title: LocalizedStringResource = "Drive to a place"
    static var description = IntentDescription("Asks where you want to go and starts the way there.")
    static var openAppWhenRun = true
    @Parameter(title: "Place", requestValueDialog: "Where do you want to go?") var place: String
    func perform() async throws -> some IntentResult { Errand.push("place", place); return .result() }
}
struct CheckSign: AppIntent {
    static var title: LocalizedStringResource = "Check the parking sign"
    static var description = IntentDescription("Opens the check of the parking sign.")
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { Errand.push("sign"); return .result() }
}
/// For an automation: when the phone disconnects from the car, also if Yatra is closed.
struct SaveParkedCar: AppIntent {
    static var title: LocalizedStringResource = "Save my parked car"
    static var description = IntentDescription("Saves where the car stands and asks for a photo of the parking sign.")
    static var openAppWhenRun = false
    @Parameter(title: "Place", description: "The current location") var place: CLPlacemark?
    static var parameterSummary: some ParameterSummary { Summary("Save my parked car at \(\.$place)") }
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let given = place?.location
        let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in Parked.shared.save(given) { c.resume(returning: $0) } }
        return .result(dialog: ok ? "Your car is saved. Please check the parking sign." : "I do not know where you are. Open Yatra to save your car.")
    }
}

struct YatraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TakeMeHome(), phrases: ["Take me home with \(.applicationName)", "Drive me home with \(.applicationName)", "Drive home with \(.applicationName)", "Go home with \(.applicationName)", "\(.applicationName) take me home"], shortTitle: "Take me home", systemImageName: "house.fill")
        AppShortcut(intent: TakeMeToWork(), phrases: ["Take me to work with \(.applicationName)", "Drive me to work with \(.applicationName)", "Go to work with \(.applicationName)"], shortTitle: "Take me to work", systemImageName: "briefcase.fill")
        AppShortcut(intent: DriveTo(), phrases: ["Drive with \(.applicationName)", "Navigate with \(.applicationName)", "Start a drive with \(.applicationName)"], shortTitle: "Drive to a place", systemImageName: "location.fill")
        AppShortcut(intent: TakeMeToMyCar(), phrases: ["Find my car with \(.applicationName)", "Take me to my car with \(.applicationName)", "Where is my car in \(.applicationName)"], shortTitle: "My car", systemImageName: "car.fill")
        AppShortcut(intent: CheckSign(), phrases: ["Can I park here \(.applicationName)", "Check the parking sign with \(.applicationName)"], shortTitle: "Can I park here?", systemImageName: "parkingsign")
        AppShortcut(intent: SaveParkedCar(), phrases: ["Save my car with \(.applicationName)", "I parked with \(.applicationName)"], shortTitle: "Save my car", systemImageName: "mappin.and.ellipse")
    }
}
