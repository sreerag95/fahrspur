import SwiftUI
/// Stands in for the other guide: it only shows which link it was opened with.
@main struct Other: App {
    @State var t = "nothing yet"
    var body: some Scene { WindowGroup { VStack(spacing: 20) { Text("The other guide").font(.largeTitle); Text(t).accessibilityIdentifier("url") }.onOpenURL { t = $0.absoluteString } } }
}
