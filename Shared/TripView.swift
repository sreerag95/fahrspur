import SwiftUI

/// The card itself. `small`: CarPlay and the watch; otherwise the lock screen.
struct TripView: View {
    let s: TripActivity.ContentState
    let goal: String
    let small: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: small ? 3 : 8) {
            HStack(spacing: small ? 7 : 14) {
                if s.free {
                    VStack(spacing: -2) {
                        Text(s.speed).font(.system(size: small ? 30 : 46, weight: .bold)).foregroundStyle(s.fast ? Color(red: 1, green: 0.45, blue: 0.4) : .white)
                        Text("km/h").font(.system(size: small ? 10 : 14, weight: .semibold)).opacity(0.75)
                    }.fixedSize()
                } else {
                    Image(systemName: s.arrow).font(.system(size: small ? 30 : 48, weight: .bold)).frame(width: small ? 36 : 60)
                }
                VStack(alignment: .leading, spacing: 0) {
                    if !s.free {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(s.dist).font(.system(size: small ? 24 : 34, weight: .bold)).lineLimit(1).fixedSize()
                            if !s.lanes.isEmpty { lanes(small ? 13 : 20) }
                        }
                    }
                    Text(s.free ? (s.street.isEmpty ? "Free drive" : s.street) : (s.road.isEmpty ? s.what : s.road))
                        .font(.system(size: small ? (s.free ? 17 : 13) : 19, weight: .semibold)).lineLimit(s.free ? 2 : 1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                if !s.light.isEmpty { lamp(small ? 15 : 22) }
                if !s.limit.isEmpty { sign(small ? 36 : 54) }
            }
            HStack(spacing: small ? 7 : 12) {
                if !s.warn.isEmpty {
                    Label(s.warn, systemImage: "exclamationmark.triangle.fill").labelStyle(Tight()).foregroundStyle(Color(red: 1, green: 0.8, blue: 0.15)).lineLimit(1).minimumScaleFactor(0.7)
                } else if !s.next.isEmpty, let i = s.next.firstIndex(of: "|") {
                    HStack(spacing: 3) { Text("then"); Image(systemName: String(s.next[..<i])).fontWeight(.bold); Text(String(s.next[s.next.index(after: i)...])) }.lineLimit(1).fixedSize()
                } else if s.free { Text("Yatra is watching").lineLimit(1).opacity(0.8) }
                Spacer(minLength: 0)
                if !s.free {
                    if !small || s.warn.isEmpty { Text(s.left).lineLimit(1).fixedSize() }
                    Text(s.eta).bold().lineLimit(1).fixedSize()
                    Text("\(s.speed) km/h").foregroundStyle(s.fast ? Color(red: 1, green: 0.45, blue: 0.4) : .white).lineLimit(1).fixedSize()
                }
            }
            .font(.system(size: small ? 11.5 : 16, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, small ? 9 : 16).padding(.vertical, small ? 6 : 14)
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
        }.padding(d * 0.2).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: d * 0.35))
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
