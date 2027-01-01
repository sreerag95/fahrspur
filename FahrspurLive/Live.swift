import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LiveBundle: WidgetBundle {
    var body: some Widget { TripCard(); WaysWidget(); HomeButton(); WorkButton(); CarButton(); SignButton(); OpenButton() }
}

struct TripCard: Widget {
    private let blue = Color(red: 0.063, green: 0.078, blue: 0.086)
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivity.self) { c in
            Card(s: c.state, goal: c.attributes.goal)
                .activityBackgroundTint(blue)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: c.state.arrow).font(.system(size: 34, weight: .bold)) }
                DynamicIslandExpandedRegion(.center) { Text(c.state.dist).font(.system(size: 30, weight: .bold)) }
                DynamicIslandExpandedRegion(.trailing) { Text(c.state.eta).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { Text(c.state.road.isEmpty ? c.state.what : c.state.road).font(.headline).lineLimit(2) }
            } compactLeading: {
                Image(systemName: c.state.arrow).fontWeight(.bold)
            } compactTrailing: {
                Text(c.state.dist).fontWeight(.semibold)
            } minimal: {
                Image(systemName: c.state.arrow).fontWeight(.bold)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct Card: View {
    @Environment(\.activityFamily) private var family
    let s: TripActivity.ContentState
    let goal: String
    var body: some View { TripView(s: s, goal: goal, small: family == .small) }
}
