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
    func test1() { run("later3", 10) }
    func test2() { for s in ["0.0", "0.1", "0.3", "0.6", "1.0"] { run("now" + s, 6) } }
    func test3() { run("intent", 12) }
    func test4() { run("missing", 14) }
    func test5() { run("plain", 10) }
    func test6() { run("appshortcut", 14) }
}
