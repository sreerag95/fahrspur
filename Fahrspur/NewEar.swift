import AVFoundation
import Speech

/// The speech engine that came with iOS 26. It hears whole recordings, on the phone itself.
/// The older one stays as well: every ear gives readings, and the place search decides which reading exists on the map.
enum NewEar {
    /// Loads the two languages once, so that the first question does not wait for them.
    static func prepare() {
        if #available(iOS 26.0, *) {
            Task.detached(priority: .utility) {
                for id in ["de-DE", "en-IN"] {
                    guard let m = await module(id) else { Log.add("new ear \(id): not on this phone"); continue }
                    do {
                        _ = try? await AssetInventory.reserve(locale: Locale(identifier: id))
                        if let r = try await AssetInventory.assetInstallationRequest(supporting: [m.any]) { Log.add("new ear \(id): loading"); try await r.downloadAndInstall() }
                        Log.add("new ear \(id): ready")
                    } catch { Log.add("new ear \(id): \(error.localizedDescription)") }
                }
            }
        }
    }

    static func hear(_ tape: [AVAudioPCMBuffer], _ id: String, _ names: [String], _ from: Double, _ done: @escaping ([String]) -> Void) {
        guard #available(iOS 26.0, *), let f = tape.first?.format else { done([]); return }
        Task.detached(priority: .userInitiated) {
            var o = [String]()
            do { o = try await read(tape, f, id, names, from) } catch { Log.add("new ear \(id): \(error.localizedDescription)") }
            let out = o
            await MainActor.run { done(out) }
        }
    }

    @available(iOS 26.0, *)
    private enum Kind {
        case new(SpeechTranscriber), old(DictationTranscriber)
        var any: any SpeechModule { switch self { case .new(let t): return t; case .old(let t): return t } }
    }
    @available(iOS 26.0, *)
    private static func module(_ id: String) async -> Kind? {
        let l = Locale(identifier: id)
        if SpeechTranscriber.isAvailable, let s = await SpeechTranscriber.supportedLocale(equivalentTo: l) {
            return .new(SpeechTranscriber(locale: s, transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: []))
        }
        if let s = await DictationTranscriber.supportedLocale(equivalentTo: l) {
            return .old(DictationTranscriber(locale: s, contentHints: [], transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: []))
        }
        return nil
    }
    @available(iOS 26.0, *)
    private static func read(_ tape: [AVAudioPCMBuffer], _ f: AVAudioFormat, _ id: String, _ names: [String], _ from: Double) async throws -> [String] {
        guard let m = await module(id) else { return [] }
        // still loading: this question goes without this ear
        guard await AssetInventory.status(forModules: [m.any]) == .installed else { return [] }
        guard let g = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [m.any]), let c = AVAudioConverter(from: f, to: g) else { return [] }
        c.primeMethod = .none
        let a = SpeechAnalyzer(modules: [m.any]), x = AnalysisContext()
        x.contextualStrings[.general] = names
        try await a.setContext(x)
        let (stream, put) = AsyncStream<AnalyzerInput>.makeStream()
        var t = 0.0
        for b in tape {
            let d = Double(b.frameLength) / b.format.sampleRate; t += d
            if t <= from { continue }
            guard let o = AVAudioPCMBuffer(pcmFormat: g, frameCapacity: AVAudioFrameCount(d * g.sampleRate) + 512) else { continue }
            var given = false, e: NSError?
            c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }
            if e == nil, o.frameLength > 0 { put.yield(AnalyzerInput(buffer: o)) }
        }
        put.finish()
        let get = Task { () -> [[String]] in
            var o = [[String]]()
            switch m {
            case .new(let t): for try await r in t.results where r.isFinal { o.append(([r.text] + Array(r.alternatives.prefix(4))).map { String($0.characters) }) }
            case .old(let t): for try await r in t.results where r.isFinal { o.append(([r.text] + Array(r.alternatives.prefix(4))).map { String($0.characters) }) }
            }
            return o
        }
        if let last = try await a.analyzeSequence(stream) { try await a.finalizeAndFinish(through: last) } else { await a.cancelAndFinishNow() }
        let parts = try await get.value
        // the engine answers in pieces, each with other readings: the best line, then one piece changed at a time
        guard !parts.isEmpty else { return [] }
        let best = parts.map { $0[0] }
        var all = [best]
        for (i, p) in parts.enumerated() { for x in p.dropFirst() { var l = best; l[i] = x; all.append(l) } }
        var seen = Set<String>()
        return Array(all.map { $0.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.prefix(8))
    }
}
