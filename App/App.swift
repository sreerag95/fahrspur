import SwiftUI
import AppIntents
import AVFoundation

final class Box: ObservableObject { static let shared = Box(); @Published var log = ""
    func add(_ s: String) { DispatchQueue.main.async { let st = ["active", "inactive", "background"][UIApplication.shared.applicationState.rawValue]; self.log += s + " [" + st + "]; "; print("PROBE", s, st) } } }

@MainActor func maps() async -> Bool { await UIApplication.shared.open(URL(string: "maps://?q=Hanau")!) }

struct Both: AppIntent {
    static var title: LocalizedStringResource = "Way one"
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    @MainActor func perform() async throws -> some IntentResult {
        let bg = UIApplication.shared.beginBackgroundTask(); defer { UIApplication.shared.endBackgroundTask(bg) }
        if UIApplication.shared.applicationState != .active { do { try await continueInForeground(alwaysConfirm: false); Box.shared.add("first ok") } catch { Box.shared.add("first refused") } }
        for _ in 0..<20 where UIApplication.shared.applicationState != .active { try await Task.sleep(nanoseconds: 100_000_000) }
        let ok = await maps(); Box.shared.add("Both maps \(ok)"); try await Task.sleep(nanoseconds: 3_000_000_000); Box.shared.add("Both waited")
        do { try await continueInForeground(alwaysConfirm: false); Box.shared.add("came back") } catch { Box.shared.add("refused") }
        return .result()
    }
}
struct Two: AppIntent {
    static var title: LocalizedStringResource = "Way two"
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    @MainActor func perform() async throws -> some IntentResult {
        let bg = UIApplication.shared.beginBackgroundTask(); defer { UIApplication.shared.endBackgroundTask(bg) }
        if UIApplication.shared.applicationState != .active { do { try await continueInForeground(alwaysConfirm: false); Box.shared.add("first ok") } catch { Box.shared.add("first refused") } }
        for _ in 0..<20 where UIApplication.shared.applicationState != .active { try await Task.sleep(nanoseconds: 100_000_000) }
        let ok = await maps(); Box.shared.add("Two maps \(ok)"); try await Task.sleep(nanoseconds: 3_000_000_000); Box.shared.add("Two waited")
        
        return .result()
    }
}
struct OpenWait: AppIntent {
    static var title: LocalizedStringResource = "Go and wait"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Box.shared.add("go and wait"); let ok = await maps(); Box.shared.add("maps \(ok)"); return .result() }
}
struct GoThere: AppIntent {
    static var title: LocalizedStringResource = "Only open"
    func perform() async throws -> some IntentResult & OpensIntent { Box.shared.add("only open"); return .result(opensIntent: OpenURLIntent(URL(string: "maps://?q=Hanau")!)) }
}
struct ComeBack: AppIntent { static var title: LocalizedStringResource = "Come back"; static var openAppWhenRun = true; func perform() async throws -> some IntentResult { Box.shared.add("come back"); return .result() } }
struct Cuts: AppShortcutsProvider { static var appShortcuts: [AppShortcut] { AppShortcut(intent: Both(), phrases: ["Open both with \(.applicationName)"], shortTitle: "Way one", systemImageName: "car") } }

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
        Button("second") { go("shortcuts://x-callback-url/run-shortcut?name=Way%20two&x-success=probe%3A%2F%2Fok&x-error=probe%3A%2F%2Ferr") }
        Button("third") { go("shortcuts://x-callback-url/run-shortcut?name=Go%20and%20wait&x-success=probe%3A%2F%2Fok&x-error=probe%3A%2F%2Ferr") }
        Button("appshortcut") { go("shortcuts://x-callback-url/run-shortcut?name=Way%20one&x-success=probe%3A%2F%2Fok&x-error=probe%3A%2F%2Ferr") }
    }.padding() }.onOpenURL { u in b.add("URL \(u.absoluteString.prefix(90))") } } }
}
