import SwiftUI
import AppIntents
import AVFoundation

final class Box: ObservableObject { static let shared = Box(); @Published var log = ""
    func add(_ s: String) { DispatchQueue.main.async { let st = ["active", "inactive", "background"][UIApplication.shared.applicationState.rawValue]; self.log += s + " [" + st + "]; "; print("PROBE", s, st) } } }

@MainActor func maps() async -> Bool { await UIApplication.shared.open(URL(string: "maps://?q=Hanau")!) }

struct Both: AppIntent {
    static var title: LocalizedStringResource = "Waze and back"
    static var description = IntentDescription("Opens Waze, then comes back.")
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    func perform() async throws -> some IntentResult {
        Box.shared.add("intent begins")
        do { try await continueInForeground(alwaysConfirm: false); Box.shared.add("first time in front") } catch { Box.shared.add("first refused \(error)") }
        try await Task.sleep(nanoseconds: 300_000_000)
        let ok = await maps(); Box.shared.add("intent maps \(ok)")
        try await Task.sleep(nanoseconds: 3_000_000_000)
        do { try await continueInForeground(alwaysConfirm: false); Box.shared.add("intent came back") } catch { Box.shared.add("intent refused \(error)") }
        return .result()
    }
}
struct GoThere: AppIntent {
    static var title: LocalizedStringResource = "Only open"
    func perform() async throws -> some IntentResult & OpensIntent { Box.shared.add("only open"); return .result(opensIntent: OpenURLIntent(URL(string: "maps://?q=Hanau")!)) }
}
struct ComeBack: AppIntent { static var title: LocalizedStringResource = "Come back"; static var openAppWhenRun = true; func perform() async throws -> some IntentResult { Box.shared.add("come back"); return .result() } }
struct Cuts: AppShortcutsProvider { static var appShortcuts: [AppShortcut] { AppShortcut(intent: Both(), phrases: ["Open both with \(.applicationName)"], shortTitle: "Waze and back", systemImageName: "car") } }

@main struct ProbeApp: App {
    @StateObject var b = Box.shared
    @State var player: AVAudioPlayer?
    func later(_ s: Double) { Task { @MainActor in
        let t = UIApplication.shared.beginBackgroundTask(); let ok = await maps(); b.add("maps \(ok)")
        try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); let r = await UIApplication.shared.open(URL(string: "probe://back\(s)")!); b.add("back after \(s): \(r)"); UIApplication.shared.endBackgroundTask(t) } }
    func now(_ s: Double) { UIApplication.shared.open(URL(string: "maps://?q=Hanau")!) { ok in b.add("maps \(ok)") }
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { UIApplication.shared.open(URL(string: "probe://now\(s)")!) { r in b.add("back at \(s): \(r)") } } }
    func go(_ u: String) { UIApplication.shared.open(URL(string: u)!) { ok in b.add("open \(ok)") } }
    var body: some Scene { WindowGroup { ScrollView { VStack(spacing: 12) {
        Text(b.log).accessibilityIdentifier("log")
        Button("later3") { later(3) }
        ForEach([0.0, 0.1, 0.3, 0.6, 1.0], id: \.self) { s in Button("now\(s)") { now(s) } }
        Button("intent", intent: Both())
        Button("missing") { go("shortcuts://x-callback-url/run-shortcut?name=Yatra%20and%20Waze&input=text&text=abc&x-success=probe%3A%2F%2Fok&x-cancel=probe%3A%2F%2Fcancel&x-error=probe%3A%2F%2Ferr") }
        Button("plain") { go("shortcuts://run-shortcut?name=Yatra%20and%20Waze") }
        Button("appshortcut") { go("shortcuts://x-callback-url/run-shortcut?name=Waze%20and%20back&x-success=probe%3A%2F%2Fok&x-error=probe%3A%2F%2Ferr") }
    }.padding() }.onOpenURL { u in b.add("URL \(u.absoluteString.prefix(90))") } } }
}
