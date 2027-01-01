import XCTest
final class UI: XCTestCase {
    override func setUp() { continueAfterFailure = true }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func run(_ b: String, _ wait: Double) {
        let a = XCUIApplication(); a.launch(); _ = a.buttons[b].waitForExistence(timeout: 20); a.buttons[b].tap()
        for i in 1...Int(wait / 2) { sleep(2); print("RESULT \(b) after \(i * 2) s: state \(a.state.rawValue) (4 = in front)"); if i == 2 { shot(b + "-4s") } }
        shot(b + "-end"); let front = a.state == .runningForeground; if !front { a.activate(); sleep(1) }
        print("RESULT \(b): in front by itself \(front), log: \(a.staticTexts["log"].label)")
    }
    func test2() { for s in ["0.0", "0.3", "1.0"] { run("now" + s, 6) } }
    func dump(_ a: XCUIApplication, _ n: String) { shot(n); print("DUMP \(n)"); for l in a.debugDescription.split(separator: "\n").prefix(150) where l.contains("label:") || l.contains("identifier:") { print("UI " + l.trimmingCharacters(in: .whitespaces).prefix(190)) } }
    func test7() {
        let a = XCUIApplication(); a.launch(); sleep(3); XCUIDevice.shared.press(.home); sleep(1)
        let s = XCUIApplication(bundleIdentifier: "com.apple.shortcuts"); s.launch(); sleep(5); dump(s, "sc1")
        for t in ["Continue", "Get Started", "OK"] where s.buttons[t].exists { s.buttons[t].tap(); sleep(2) }
        dump(s, "sc2")
        let plus = s.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Create' OR label CONTAINS[c] 'New Shortcut' OR label == 'Add' OR identifier CONTAINS[c] 'create'")).firstMatch
        if plus.exists { plus.tap() }; sleep(3); dump(s, "sc3")
        let f = s.searchFields.firstMatch.exists ? s.searchFields.firstMatch : s.textFields.firstMatch
        if f.exists { f.tap(); sleep(1); f.typeText("Waze and back"); sleep(3); dump(s, "sc4") }
        let r = s.cells.containing(NSPredicate(format: "label CONTAINS 'Waze and back'")).firstMatch
        if r.exists { r.tap() } else { let q = s.staticTexts["Waze and back"].firstMatch; if q.exists { q.tap() } }
        sleep(3); dump(s, "sc5")
        for t in ["Done", "Close"] where s.buttons[t].firstMatch.exists { s.buttons[t].firstMatch.tap(); sleep(2); break }
        dump(s, "sc6")
        run("appshortcut", 16)
    }
}
