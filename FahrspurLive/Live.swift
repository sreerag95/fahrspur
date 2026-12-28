import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LiveBundle: WidgetBundle { var body: some Widget { TripCard() } }

struct TripCard: Widget {
    private let blue = Color(red: 0.04, green: 0.30, blue: 0.64)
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
    var body: some View {
        let small = family == .small
        HStack(spacing: small ? 8 : 16) {
            Image(systemName: s.arrow).font(.system(size: small ? 34 : 50, weight: .bold)).frame(width: small ? 42 : 64)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.dist).font(.system(size: small ? 26 : 34, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                if s.lanes.isEmpty { Text(s.road.isEmpty ? s.what : s.road).font(small ? .subheadline : .headline).lineLimit(small ? 1 : 2).minimumScaleFactor(0.7) } else { lanes(small ? 15 : 22) }
                if !small { Text("\(s.eta)  ·  \(s.left)  ·  \(goal)").font(.subheadline).opacity(0.8).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if !s.limit.isEmpty { sign(small ? 38 : 54) } else if small { Text(s.eta).font(.caption.weight(.semibold)).opacity(0.85) }
        }
        .foregroundStyle(.white)
        .padding(small ? 8 : 16)
    }
    private func lanes(_ h: CGFloat) -> some View {
        HStack(spacing: h * 0.35) {
            ForEach(Array(s.lanes.enumerated()), id: \.offset) { _, c in
                let ok = c.isUppercase, l = c.lowercased()
                Image(systemName: l == "l" ? "arrow.turn.up.left" : l == "r" ? "arrow.turn.up.right" : "arrow.up")
                    .font(.system(size: h, weight: ok ? .black : .semibold)).opacity(ok ? 1 : 0.35)
            }
        }
    }
    private func sign(_ d: CGFloat) -> some View {
        ZStack {
            Circle().fill(.white)
            if s.limit == "no" {
                Circle().strokeBorder(.gray, lineWidth: 1.5)
                Rectangle().fill(.black.opacity(0.75)).frame(width: d * 0.16, height: d * 0.92).rotationEffect(.degrees(45))
            } else {
                Circle().strokeBorder(.red, lineWidth: d * 0.12)
                Text(s.limit).font(.system(size: d * 0.4, weight: .bold)).foregroundStyle(.black).minimumScaleFactor(0.6).padding(d * 0.13)
            }
        }
        .frame(width: d, height: d)
        .padding(s.works ? 4 : 0).background(s.works ? Color.yellow : .clear, in: Circle())
    }
}
