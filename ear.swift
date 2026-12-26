import Foundation
import AVFoundation
import Speech
let names = ["Göttingen","Braunschweig","Wolfenbüttel","Großburgwedel","Hildesheim","Peine","Celle","Salzgitter","Königslutter","Bahnhof","Hauptbahnhof","Flughafen","Industriegebiet","Gewerbegebiet","Hey Yatra","Yatra"]
func hear(_ u: URL, _ id: String, _ kind: String, _ ctx: Bool) async -> String {
    do {
        let l = Locale(identifier: id); let t0 = Date()
        func run<M: SpeechModule>(_ m: M, _ read: @escaping @Sendable () async throws -> [String]) async throws -> [String] {
            if let r = try await AssetInventory.assetInstallationRequest(supporting: [m]) { try await r.downloadAndInstall() }
            let a = SpeechAnalyzer(modules: [m])
            if ctx { let c = AnalysisContext(); c.contextualStrings[.general] = names; try await a.setContext(c) }
            let f = try AVAudioFile(forReading: u)
            async let res = read()
            if let last = try await a.analyzeSequence(from: f) { try await a.finalizeAndFinish(through: last) } else { await a.cancelAndFinishNow() }
            return try await res
        }
        var out = [String]()
        if kind == "new" {
            let t = SpeechTranscriber(locale: l, transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [])
            out = try await run(t) { var o = [String](); for try await r in t.results where r.isFinal { o.append(([r.text] + Array(r.alternatives.prefix(4))).map { String($0.characters) }.joined(separator: " ~ ")) }; return o }
        } else {
            let t = DictationTranscriber(locale: l, contentHints: [], transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [])
            out = try await run(t) { var o = [String](); for try await r in t.results where r.isFinal { o.append(([r.text] + Array(r.alternatives.prefix(4))).map { String($0.characters) }.joined(separator: " ~ ")) }; return o }
        }
        return String(format: "%.1fs ", Date().timeIntervalSince(t0)) + out.joined(separator: " | ")
    } catch { return "ERR \(error)" }
}
@main struct A { static func main() async {
    print("available", SpeechTranscriber.isAvailable, await SpeechTranscriber.supportedLocales.map(\.identifier).sorted().joined(separator: " "))
    for p in CommandLine.arguments.dropFirst() {
        let u = URL(fileURLWithPath: p); print("=== " + u.lastPathComponent)
        for (id, k, c) in [("en-IN","new",false),("en-IN","new",true),("de-DE","new",false),("de-DE","new",true),("en-IN","old",true),("de-DE","old",true)] { print("  \(id) \(k) \(c ? "names" : "-    "): " + (await hear(u, id, k, c))) }
    }
} }
