import CoreGraphics
import Foundation
import FoundationModels

/// Apple's language model on the phone looks at one camera picture and says what is going on. Nothing leaves the phone.
/// It is slow (about a second) and can be wrong. So it never decides about right of way, lights or going.
final class Scene {
    static let rules = """
    You see one picture from a phone behind the windscreen of a car in Germany. You help a nervous driver to understand the scene. \
    Say only what is clearly visible. If you are not sure, say so. Never say that it is safe, that the way is free or that the driver can go. \
    The traffic lights in the facts were read by a better system than you: never contradict them.
    """
    private var busy = false

    static var state: String {
        guard #available(iOS 27.0, *) else { return "needs iOS 27" }
        return "\(SystemLanguageModel.default.availability)"
    }
    static var ready: Bool {
        guard #available(iOS 27.0, *) else { return false }
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }
    func warm() { if #available(iOS 27.0, *) { LanguageModelSession(instructions: Self.rules).prewarm() } }

    /// With a question: an answer to it. Without: which special situation this is. Gives back a piece of JSON.
    func look(_ g: CGImage, _ question: String?, _ facts: String, _ done: @escaping (String?) -> Void) {
        guard #available(iOS 27.0, *), !busy else { done(nil); return }
        busy = true
        let t0 = Date()
        Task {
            var out: String?
            do {
                let s = LanguageModelSession(instructions: Self.rules)
                if let question {
                    let r = try await s.respond(to: Prompt {
                        "Facts from the car: \(facts)"
                        "The driver asks: \(question)\nAnswer in simple English in at most two short sentences. The answer is read aloud."
                        Attachment(g)
                    }, options: GenerationOptions(maximumResponseTokens: 90))
                    out = "{t:\(quote(r.content)),ms:\(Self.ms(t0))}"
                } else {
                    let r = try await s.respond(to: Prompt {
                        "Facts from the car: \(facts)"
                        "Is there one of the listed special situations on the road in front of the car? Most pictures show normal traffic."
                        Attachment(g)
                    }, generating: Special.self, options: GenerationOptions(maximumResponseTokens: 120))
                    out = "{k:\(quote(r.content.kind.rawValue)),t:\(quote(r.content.what)),sure:\(r.content.certain),ms:\(Self.ms(t0))}"
                }
            } catch { Log.add("scene: \(String("\(error)".prefix(300)))") }
            let o = out
            await MainActor.run { self.busy = false; Log.add("scene, \(Self.ms(t0)) ms: \(o ?? "no answer")"); done(o) }
        }
    }
    private static func ms(_ t: Date) -> Int { Int(Date().timeIntervalSince(t) * 1000) }
}

@available(iOS 27.0, *)
@Generable
struct Special {
    @Guide(description: "What is visible on the road ahead, in at most ten words")
    var what: String
    @Guide(description: "The special situation. normal if nothing on the list is clearly visible")
    var kind: Kind
    @Guide(description: "true only if this is clearly visible and close enough to matter now")
    var certain: Bool

    @Generable
    enum Kind: String {
        case normal, roadworks, laneBlocked, policeOfficerDirectsTraffic, accident, vehicleStoppedInMyLane, peopleOnTheRoad, lightsAreOff, schoolBusOrTramStop, narrowStreet, floodOrObjectOnRoad, roadClosed
    }
}
