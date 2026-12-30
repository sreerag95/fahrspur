#if targetEnvironment(simulator)
import SwiftUI
import UIKit

/// Pictures of the CarPlay card for the automatic test.
enum CardShots {
    @MainActor static func make(_ dir: String) {
        typealias S = TripActivity.ContentState
        let all: [(String, S)] = [
            ("turn", S(arrow: "arrow.turn.up.right", dist: "350 m", what: "Turn right", road: "Hauptstraße", eta: "14:32", left: "8.4 km", limit: "50", lanes: "lsR", works: false, speed: "47", street: "Bahnhofstraße", next: "arrow.turn.up.left|200 m", warn: "", light: "red", fast: false, free: false)),
            ("works", S(arrow: "arrow.up.right", dist: "2.1 km", what: "Take the exit", road: "Karlstein, Hörstein", eta: "08:09", left: "2.9 km", limit: "80", lanes: "", works: true, speed: "99", street: "A 45", next: "", warn: "Roadworks", light: "", fast: true, free: false)),
            ("free", S(arrow: "arrow.up", dist: "", what: "", road: "", eta: "", left: "", limit: "50", lanes: "", works: false, speed: "42", street: "Hanauer Landstraße", next: "", warn: "Traffic jam in 1.2 km, +6 min", light: "green", fast: false, free: true))]
        let blue = Color(red: 0.063, green: 0.078, blue: 0.086)
        for (n, s) in all { for small in [true, false] {
            let v = TripView(s: s, goal: "Destination", small: small).frame(width: small ? 236 : 372, height: small ? 76 : nil).background(blue).clipShape(RoundedRectangle(cornerRadius: small ? 16 : 26)).padding(8)
            let r = ImageRenderer(content: v); r.scale = 3
            if let d = r.uiImage?.pngData() { try? d.write(to: URL(fileURLWithPath: dir + "/card-\(n)-\(small ? "car" : "lock").png")) }
        } }
        Log.add("test: card pictures made")
    }
}
#endif
