import AVFoundation
import SoundAnalysis

/// Listens for sirens with the sound classifier of iOS. Everything stays on the phone, nothing is recorded.
final class Siren: NSObject, SNResultsObserving {
    var onSiren: ((Double) -> Void)?
    /// The app speaks or beeps itself: do not listen then.
    var deaf: () -> Bool = { false }
    static let names = ["siren", "ambulance_siren", "fire_engine_siren", "police_siren", "emergency_vehicle"]
    private var a: SNAudioStreamAnalyzer?
    private var format: AVAudioFormat?
    private var at: AVAudioFramePosition = 0
    private var hits: [Bool] = []
    private var last = Date.distantPast
    private let q = DispatchQueue(label: "siren", qos: .utility)
    var keep: (([SNClassification]) -> Void)?

    private func open(_ f: AVAudioFormat) -> Bool {
        let n = SNAudioStreamAnalyzer(format: f)
        do {
            let r = try SNClassifySoundRequest(classifierIdentifier: .version1)
            r.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
            r.overlapFactor = 0.5
            try n.add(r, withObserver: self)
        } catch { Log.add("siren: \(error)"); return false }
        a = n; format = f; at = 0; hits = []
        return true
    }
    /// Takes a copy, because the microphone uses its memory again.
    func hear(_ b: AVAudioPCMBuffer) {
        guard let c = b.copy2() else { return }
        q.async { self.take(c) }
    }
    func take(_ c: AVAudioPCMBuffer) {
        if format != c.format || a == nil { guard open(c.format) else { return } }
        a?.analyze(c, atAudioFramePosition: at)
        at += AVAudioFramePosition(c.frameLength)
    }
    func reset() { q.async { self.a = nil; self.format = nil } }
    func request(_ r: SNRequest, didProduce x: SNResult) {
        guard let c = x as? SNClassificationResult else { return }
        keep?(c.classifications)
        let p = Self.names.compactMap { c.classification(forIdentifier: $0)?.confidence }.max() ?? 0
        DispatchQueue.main.async {
            // two of the last three looks must agree
            self.hits.append(p > 0.5 && !self.deaf()); self.hits = self.hits.suffix(3)
            if self.hits.filter({ $0 }).count >= 2, Date().timeIntervalSince(self.last) > 5 { self.last = Date(); Log.add("siren heard \(Int(p * 100))"); self.onSiren?(p) }
        }
    }
    func request(_ r: SNRequest, didFailWithError e: Error) { Log.add("siren stopped: \(e.localizedDescription)"); a = nil }

    #if targetEnvironment(simulator)
    /// The two tones of a German siren with street noise, and three sounds that are none.
    static func check() -> String {
        func run(_ name: String, _ f: (Double) -> Double) -> String {
            let k = 44_100.0, F = AVAudioFormat(standardFormatWithSampleRate: k, channels: 1)!, n = Int(k * 6)
            guard let b = AVAudioPCMBuffer(pcmFormat: F, frameCapacity: AVAudioFrameCount(n)) else { return "" }
            b.frameLength = AVAudioFrameCount(n)
            for i in 0..<n { b.floatChannelData![0][i] = Float(f(Double(i) / k)) }
            let s = Siren(); var best: [String: Double] = [:]
            s.keep = { for c in $0.prefix(6) { best[c.identifier] = max(best[c.identifier] ?? 0, c.confidence) } }
            s.take(b); s.a?.completeAnalysis()
            return name + ": " + best.sorted { $0.value > $1.value }.prefix(5).map { "\($0.key) \(Int($0.value * 100))" }.joined(separator: ", ")
        }
        func tone(_ h: Double, _ t: Double) -> Double { (1...7).reduce(0.0) { $0 + sin(2 * .pi * h * Double($1) * t) / Double($1) } * 0.22 }
        func noise() -> Double { Double.random(in: -1...1) * 0.03 }
        return [run("two tones 440/585", { tone(Int($0 / 0.75) % 2 == 0 ? 440 : 585, $0) + noise() }),
                run("two tones in noise", { tone(Int($0 / 0.75) % 2 == 0 ? 410 : 547, $0) * 0.25 + noise() * 2 }),
                run("one horn", { tone(420, $0) + tone(500, $0) }),
                run("road noise", { _ in noise() * 6 }),
                run("our beep", { $0.truncatingRemainder(dividingBy: 2) < 0.2 ? sin(2 * .pi * 900 * $0) * 0.4 : 0 })].joined(separator: "\n")
    }
    #endif
}
