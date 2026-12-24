import ActivityKit

/// What the lock screen, the Dynamic Island and the car's CarPlay dashboard show.
struct TripActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var arrow, dist, what, road, eta, left: String
    }
    var goal: String
}
