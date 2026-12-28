import ActivityKit

/// What the lock screen, the Dynamic Island and the car's CarPlay dashboard show.
struct TripActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var arrow, dist, what, road, eta, left: String
        /// The speed limit, "no" for none, "?" where only the sign counts. `lanes`: one letter for each lane, a capital letter for a right one.
        var limit = "", lanes = ""
        var works = false
        /// speed now, the street, what comes after the next turn ("symbol|distance"), a warning, my traffic light
        var speed = "", street = "", next = "", warn = "", light = ""
        var fast = false, free = false
    }
    var goal: String
}
