import AppIntents
import SwiftUI
import WidgetKit

// Buttons for the Control Center, the Action button and the lock screen.
struct HomeButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "yatra.home") { ControlWidgetButton(action: OpenWay(.home)) { Label("Drive home", systemImage: Way.home.symbol) } }
            .displayName("Drive home").description("Opens Yatra and starts the way home.")
    }
}
struct WorkButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "yatra.work") { ControlWidgetButton(action: OpenWay(.work)) { Label("Drive to work", systemImage: Way.work.symbol) } }
            .displayName("Drive to work").description("Opens Yatra and starts the way to work.")
    }
}
struct CarButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "yatra.car") { ControlWidgetButton(action: OpenWay(.car)) { Label("Find my car", systemImage: Way.car.symbol) } }
            .displayName("Find my car").description("Shows the way to your parked car.")
    }
}
struct SignButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "yatra.sign") { ControlWidgetButton(action: OpenWay(.sign)) { Label("Can I park here?", systemImage: Way.sign.symbol) } }
            .displayName("Can I park here?").description("Takes a photo of the parking sign and tells you if you may stay.")
    }
}
struct OpenButton: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "yatra.drive") { ControlWidgetButton(action: OpenWay(.drive)) { Label("Open Yatra", systemImage: Way.drive.symbol) } }
            .displayName("Open Yatra").description("Opens the map.")
    }
}

// The home screen widget: one tap starts the drive.
private struct Now: TimelineEntry { let date: Date }
private struct Once: TimelineProvider {
    func placeholder(in c: Context) -> Now { Now(date: .now) }
    func getSnapshot(in c: Context, completion f: @escaping (Now) -> Void) { f(Now(date: .now)) }
    func getTimeline(in c: Context, completion f: @escaping (Timeline<Now>) -> Void) { f(Timeline(entries: [Now(date: .now)], policy: .never)) }
}
struct WaysWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "yatra.ways", provider: Once()) { _ in WaysView() }
            .configurationDisplayName("Yatra")
            .description("Home, work, your parked car and the parking sign with one tap.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
            .contentMarginsDisabled()
    }
}
struct WaysView: View {
    @Environment(\.widgetFamily) private var family
    private let ground = Color(red: 0.071, green: 0.090, blue: 0.102), key = Color(red: 0.133, green: 0.165, blue: 0.184)
    private func face(_ w: Way, _ light: Bool) -> some View {
        VStack(spacing: 7) {
            Image(systemName: w.symbol).font(.system(size: 22, weight: .semibold)).frame(height: 27)
            Text(w.label).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(light ? Color(red: 0.05, green: 0.07, blue: 0.08) : .white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(light ? Color.white : key, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func link(_ w: Way) -> some View { Link(destination: w.link) { face(w, w == .home) } }
    /// The small widget knows no links, only buttons.
    private func button(_ w: Way) -> some View { Button(intent: OpenWay(w)) { face(w, w == .home) }.buttonStyle(.plain) }
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: Way.home.symbol).font(.system(size: 24, weight: .semibold)) }
                .widgetURL(Way.home.link).containerBackground(.clear, for: .widget)
        case .systemMedium:
            HStack(spacing: 9) { link(.home); link(.work); link(.car); link(.sign) }
                .padding(13).containerBackground(ground, for: .widget)
        default:
            VStack(spacing: 8) {
                HStack(spacing: 8) { button(.home); button(.work) }
                HStack(spacing: 8) { button(.car); button(.sign) }
            }.padding(11).widgetURL(Way.drive.link).containerBackground(ground, for: .widget)
        }
    }
}
