import ActivityKit

/// What the lock screen, the Dynamic Island and the car's CarPlay dashboard show.
struct TripActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var arrow, dist, what, road, eta, left: String
        /// The speed limit, "no" for none, "?" where only the sign counts. `lanes`: one letter for each lane, a capital letter for a right one.
        var limit = "", lanes = ""
        var works = false
    }
    var goal: String
}
