import XCTest
final class UI: XCTestCase {
    override func setUp() { continueAfterFailure = true }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func run(_ b: String, _ wait: Double) {
        let a = XCUIApplication(); a.activate(); sleep(2); if a.buttons["clear"].exists { a.buttons["clear"].tap() }; _ = a.buttons[b].waitForExistence(timeout: 20); a.buttons[b].tap()
        for i in 1...Int(wait / 2) { sleep(2); print("RESULT \(b) after \(i * 2) s: state \(a.state.rawValue) (4 = in front)"); if i == 2 { shot(b + "-4s") } }
        shot(b + "-end"); let front = a.state == .runningForeground; if !front { a.activate(); sleep(1) }
        print("RESULT \(b): in front by itself \(front), log: \(a.staticTexts["log"].label)")
    }
    func dump(_ a: XCUIApplication, _ n: String) { shot(n); print("DUMP \(n)"); for l in a.debugDescription.split(separator: "\n").prefix(150) where l.contains("label:") || l.contains("identifier:") { print("UI " + l.trimmingCharacters(in: .whitespaces).prefix(190)) } }
    func make(_ n: String, _ more: [String] = []) {
        let a = XCUIApplication(); a.launch(); sleep(3); XCUIDevice.shared.press(.home); sleep(1)
        let s = XCUIApplication(bundleIdentifier: "com.apple.shortcuts"); s.launch(); sleep(5); dump(s, "sc1")
        for t in ["Continue", "Get Started", "OK"] where s.buttons[t].exists { s.buttons[t].tap(); sleep(2) }
        dump(s, "sc2")
        let plus = s.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Create' OR label CONTAINS[c] 'New Shortcut' OR label == 'Add' OR identifier CONTAINS[c] 'create'")).firstMatch
        if plus.exists { plus.tap() }; sleep(3); dump(s, "sc3")
        for m in [n] + more {
            let f = s.searchFields.firstMatch; _ = f.waitForExistence(timeout: 8); f.tap(); sleep(2)
            let k = s.buttons["Continue"].firstMatch; if k.exists { k.tap(); sleep(2); if !s.keyboards.firstMatch.exists { f.tap(); sleep(1) } }
            f.typeText(m)
            let r = s.cells.matching(NSPredicate(format: "label == %@", m)).firstMatch
            print("RESULT the action \(m) is in the list: \(r.waitForExistence(timeout: 20))"); if !r.exists { dump(s, "missing " + m) } else { r.tap() }
            sleep(3); dump(s, "after " + m)
        }
        for t in ["Done", "Close"] where s.buttons[t].firstMatch.exists { s.buttons[t].firstMatch.tap(); sleep(2); break }
        dump(s, "sc6")
    }
    func test1() { run("four inside", 14); run("four inside", 14); run("back inside", 12); run("back inside", 12) }
    func test2() { make("Way four"); for _ in 0..<5 { run("run Way four", 14) } }
    func test3() {
        for (b, n) in [("make", "create"), ("auto", "automation")] { let a = XCUIApplication(); a.activate(); sleep(2); a.buttons[b].tap(); sleep(6); dump(XCUIApplication(bundleIdentifier: "com.apple.shortcuts"), n) }
    }
}
