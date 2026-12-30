import SwiftUI

/// The card itself. `small`: CarPlay and the watch; otherwise the lock screen.
struct TripView: View {
    let s: TripActivity.ContentState
    let goal: String
    let small: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: small ? 3 : 8) {
            HStack(spacing: small ? 6 : 12) {
                if s.free {
                    VStack(spacing: -2) {
                        Text(s.speed).font(.system(size: small ? 30 : 46, weight: .semibold)).foregroundStyle(s.fast ? hot : .white)
                        Text("km/h").font(.system(size: small ? 10 : 14, weight: .semibold)).opacity(0.75)
                    }.fixedSize()
                } else {
                    Image(systemName: s.arrow).font(.system(size: small ? 20 : 33, weight: .bold)).frame(width: small ? 34 : 58, height: small ? 34 : 58)
                        .background(Color(red: 0.12, green: 0.39, blue: 0.81), in: RoundedRectangle(cornerRadius: small ? 9 : 15, style: .continuous))
                }
                VStack(alignment: .leading, spacing: small ? 0 : 2) {
                    if !s.free { Text(s.dist).font(.system(size: small ? 22 : 34, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                    Text(s.free ? (s.street.isEmpty ? "Free drive" : s.street) : (s.road.isEmpty ? s.what : s.road))
                        .font(.system(size: small ? (s.free ? 17 : 13) : 19, weight: .medium)).lineLimit(s.free ? 2 : 1).minimumScaleFactor(0.7)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                if !s.lanes.isEmpty { lanes(small ? 12 : 20) }
                if !s.light.isEmpty { lamp(small ? 13 : 21) }
                if !s.limit.isEmpty { sign(small ? 32 : 50) }
            }
            // as much as fits: the longest line that has room
            ViewThatFits(in: .horizontal) { foot(3); foot(2); foot(1); foot(0) }
            .font(.system(size: small ? 11.5 : 16, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, small ? 9 : 16).padding(.vertical, small ? 6 : 14)
    }
    private var hot: Color { Color(red: 1, green: 0.5, blue: 0.45) }
    @ViewBuilder private func foot(_ n: Int) -> some View {
        HStack(spacing: small ? 7 : 12) {
            if !s.warn.isEmpty {
                Label(s.warn, systemImage: "exclamationmark.triangle.fill").labelStyle(Tight()).foregroundStyle(Color(red: 1, green: 0.8, blue: 0.15)).lineLimit(1).fixedSize(horizontal: n > 0, vertical: false).minimumScaleFactor(0.7)
            } else if !s.next.isEmpty, let i = s.next.firstIndex(of: "|") {
                HStack(spacing: 3) { if n > 2 { Text("then") }; Image(systemName: String(s.next[..<i])).fontWeight(.bold); Text(String(s.next[s.next.index(after: i)...])) }.lineLimit(1).fixedSize()
            } else if s.free { Text("Yatra is watching").lineLimit(1).opacity(0.8) }
            Spacer(minLength: 0)
            if !s.free {
                if n > 1 { Text(s.left).lineLimit(1).fixedSize() }
                if n > 0 { Text(s.eta).bold().lineLimit(1).fixedSize() }
                Text("\(s.speed) km/h").foregroundStyle(s.fast ? hot : .white).lineLimit(1).fixedSize()
            }
        }
    }
    private struct Tight: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 3) { c.icon; c.title } } }

    private func lanes(_ h: CGFloat) -> some View {
        HStack(spacing: h * 0.3) {
            ForEach(Array(s.lanes.enumerated()), id: \.offset) { _, c in
                let ok = c.isUppercase, l = c.lowercased()
                Image(systemName: l == "l" ? "arrow.turn.up.left" : l == "r" ? "arrow.turn.up.right" : "arrow.up")
                    .font(.system(size: h, weight: ok ? .black : .semibold)).opacity(ok ? 1 : 0.35)
            }
        }
    }
    private func lamp(_ d: CGFloat) -> some View {
        VStack(spacing: d * 0.14) {
            ForEach(["red", "yellow", "green"], id: \.self) { c in
                Circle().fill(s.light == c ? (c == "red" ? Color.red : c == "yellow" ? .yellow : .green) : Color.white.opacity(0.18)).frame(width: d * 0.62, height: d * 0.62)
            }
        }.padding(d * 0.2).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: d * 0.4))
    }
    private func sign(_ d: CGFloat) -> some View {
        ZStack {
            Circle().fill(.white)
            if s.limit == "no" {
                Circle().strokeBorder(.gray, lineWidth: 1.5)
                Rectangle().fill(.black.opacity(0.75)).frame(width: d * 0.16, height: d * 0.92).rotationEffect(.degrees(45))
            } else {
                Circle().strokeBorder(.red, lineWidth: d * 0.12)
                Text(s.limit).font(.system(size: d * 0.4, weight: .bold)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.6).padding(d * 0.13)
            }
        }
        .frame(width: d, height: d)
        .padding(s.works ? 3 : 0).background(s.works ? Color.yellow : .clear, in: Circle())
    }
}
