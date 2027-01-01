import AppIntents
import Foundation

/// What a button outside the app can ask for: Control Center, the Action button, the lock screen, a home screen widget, the icon itself.
/// Used by the app and by its widgets. iOS opens the app and runs it there.
@available(iOS 16.0, *)
enum Way: String, AppEnum, CaseIterable {
    case home, work, car, sign, drive
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Destination" }
    static var caseDisplayRepresentations: [Way: DisplayRepresentation] {
        [.home: "Home", .work: "Work", .car: "My parked car", .sign: "Parking sign", .drive: "Map"]
    }
    var label: String { ["home": "Home", "work": "Work", "car": "My car", "sign": "Can I park?", "drive": "Yatra"][rawValue]! }
    var symbol: String { ["home": "house.fill", "work": "briefcase.fill", "car": "car.fill", "sign": "parkingsign", "drive": "location.north.fill"][rawValue]! }
    var link: URL { URL(string: "yatra://\(rawValue)")! }
}

@available(iOS 16.0, *)
struct OpenWay: OpenIntent {
    static var title: LocalizedStringResource = "Open Yatra at"
    static var description = IntentDescription("Opens Yatra and starts the way home, to work or to the parked car, or opens the check of a parking sign.")
    @Parameter(title: "Destination") var target: Way
    init() {}
    init(_ w: Way) { target = w }
    func perform() async throws -> some IntentResult {
        #if !LIVE
        Errand.push(target.rawValue)
        #endif
        return .result()
    }
}
