import Vision
import CoreGraphics
import Foundation

/// Reads words on direction signs and on the small white plates.
/// Vision has two readers. The exact one hung in the middle of real drives and never came back. So the quick one always gives the answer,
/// and the exact one is tried once on a queue of its own. Only when it answers in time it takes over, and it loses the job again when it does not.
final class Words {
    static let shared = Words()
    struct Line { let text: String, sure: Float, box: CGRect }
    private let quick = DispatchQueue(label: "words quick", qos: .userInitiated), keep = NSLock()
    private var exact = 0, tries = 0, told = 0   // exact: 0 not known, 1 works, -1 hangs

    private func ask(_ g: CGImage, _ exactly: Bool, _ words: [String], _ small: Float) -> [Line] {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = exactly ? .accurate : .fast; r.recognitionLanguages = ["de-DE"]; r.usesLanguageCorrection = false; r.customWords = words; if small > 0 { r.minimumTextHeight = small }
        try? VNImageRequestHandler(cgImage: g, options: [:]).perform([r])
        return (r.results ?? []).compactMap { o in o.topCandidates(1).first.map { Line(text: $0.string, sure: $0.confidence, box: o.boundingBox) } }
    }
    private func state() -> Int { keep.lock(); defer { keep.unlock() }; return exact }
    private func set(_ v: Int) { keep.lock(); exact = v; keep.unlock() }

    func read(_ g: CGImage, _ words: [String] = [], small: Float = 0, _ done: @escaping ([Line], String) -> Void) {
        let s = state(), once = NSLock(); var answered = false
        func give(_ l: [Line], _ how: String) { once.lock(); let first = !answered; answered = true; once.unlock(); if first { done(l, how) } }
        func fast() {
            quick.async {
                let t = Date(), l = self.ask(g, false, words, small), ms = Int(Date().timeIntervalSince(t) * 1000)
                if self.told < 4 { self.told += 1; Log.add("words, quick: \(ms) ms, \(l.count) lines") }
                give(l, "quick")
            }
        }
        if s < 1 { fast() }
        guard s >= 0, s == 1 || tries < 2 else { return }
        if s == 0 { tries += 1; set(-1) } // until it has answered once it does not get another picture
        let t = Date()
        DispatchQueue(label: "words exact", qos: .userInitiated).async {
            let l = self.ask(g, true, words, small), sec = Date().timeIntervalSince(t)
            if s == 0 { Log.add(String(format: "words, exact: %.1f s, %d lines", sec, l.count)); if sec < 4 { self.set(1) } else if self.tries < 2 { self.set(0) } }
            give(l, "exact")
        }
        if s == 1 { DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 3) {
            once.lock(); let late = !answered; once.unlock()
            if late { Log.add("words, exact: no answer, the quick one takes over"); self.set(-1); fast() }
        } }
    }
}
