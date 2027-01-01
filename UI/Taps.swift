import XCTest

final class Taps: XCTestCase {
    let y = XCUIApplication(bundleIdentifier: "app.fahrspur.nav"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard"), other = XCUIApplication(bundleIdentifier: "app.probe.other")
    override func setUp() { continueAfterFailure = true }
    func say(_ s: String) { print("TAPS \(s)") }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    /// Questions of iOS: always yes.
    func ask() {
        for _ in 0..<5 {
            var hit = false
            for n in ["Allow While Using App", "Allow Full Access", "Allow", "OK", "Continue", "Share All Contacts", "Allow Paste", "Always Allow", "Open"] { let b = board.buttons[n].firstMatch; if b.exists && b.isHittable { say("iOS asks: \(board.alerts.firstMatch.label) -> \(n)"); b.tap(); hit = true; sleep(1); break } }
            if !hit { break }
        }
    }
    func b(_ n: String) -> XCUIElement { y.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", n)).firstMatch }
    func back() { let e = y.webViews.buttons["Back"].firstMatch; if e.exists { e.tap() } else { say("NOT THERE: back arrow") } }
    @discardableResult func tap(_ n: String, _ wait: Double = 8) -> Bool {
        let e = b(n); guard e.waitForExistence(timeout: wait) else { say("NOT THERE: \(n)"); return false }
        if e.isHittable { e.tap() } else { say("not hittable, tapped at its place: \(n)"); e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        return true
    }
    func open() { XCUIDevice.shared.orientation = .portrait; y.launch(); sleep(9); ask(); sleep(3); ask(); sleep(4) }
    func both(_ n: String) { shot(n); XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); shot(n + "-side"); XCUIDevice.shared.orientation = .portrait; sleep(2) }

    func test1screens() {
        open(); both("10-home")
        guard tap("Settings") else { return }
        sleep(2); both("11-settings")
        for (i, p) in ["Phone and car", "Driving help", "Warnings", "Camera", "Voice and sound", "Assistant", "Map and view", "Offline map", "Live traffic", "Parking and my car", "My drives", "About Yatra"].enumerated() {
            if i > 6 { y.swipeUp(); sleep(1) }; guard tap(p) else { continue }
            sleep(2); ask(); shot("\(20 + i)-\(p)")
            y.swipeUp(); sleep(1); shot("\(20 + i)-\(p)-more")
            back(); sleep(1)
        }
        tap("Done"); sleep(1); shot("39-home-again")
    }
    func test2drive() {
        open(); let f = y.webViews.textFields.firstMatch
        guard f.waitForExistence(timeout: 8) else { return say("NOT THERE: the search field") }
        f.tap(); sleep(1); f.typeText("Hanau Hauptbahnhof"); sleep(4); shot("40-typed")
        let r = b("Hanau Hauptbahnhof"); if r.exists { r.tap() } else { say("no suggestion"); y.keyboards.buttons["search"].firstMatch.tap(); sleep(4); b("Hanau").tap() }
        sleep(12); both("41-trip"); sleep(8); shot("42-trip-later")
        y.swipeUp(); sleep(2); shot("43-trip-more"); y.swipeDown(); sleep(1)
        let go = b("Go"); if !go.exists { say("NOT THERE: Go, buttons: " + y.webViews.buttons.allElementsBoundByIndex.prefix(30).map(\.label).joined(separator: " | ")) }
        go.tap(); sleep(3); ask(); shot("44-go")
        for i in 1...10 { sleep(2); ask(); say("\(3 + i * 2) s after Go: Yatra \(y.state.rawValue), the other \(other.state.rawValue) (4 is in front)") }
        shot("45-after"); say("the other guide was opened with: \(other.exists ? other.staticTexts["url"].label : "-")")
        y.activate(); sleep(3); both("46-drive")
        if !tap("More buttons") || !y.webViews.staticTexts["Whole route"].waitForExistence(timeout: 4) { say("the menu did not open, buttons: " + y.webViews.buttons.allElementsBoundByIndex.prefix(30).map(\.label).joined(separator: " | ")) }; shot("47-menu"); tap("End navigation"); sleep(2); shot("48-end")
    }
    func makeShortcut() {
        let s = XCUIApplication(bundleIdentifier: "com.apple.shortcuts"); sleep(4)
        for t in ["Continue", "Get Started"] where s.buttons[t].exists { s.buttons[t].tap(); sleep(2) }
        shot("50-shortcuts"); let p = s.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Create' OR label CONTAINS[c] 'New Shortcut' OR label == 'Add' OR identifier CONTAINS[c] 'create'")).firstMatch
        let head = s.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'New Shortcut'")).firstMatch
        for n in 1...3 where !head.exists { let e = p.waitForExistence(timeout: 6); say("plus \(n): \(e)"); if e { p.tap() } else { s.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.097)).tap() }; _ = head.waitForExistence(timeout: 8) }
        say("the editor is open: \(head.exists)")
        let f = s.searchFields.firstMatch; guard f.waitForExistence(timeout: 8) else { return say("no search field") }
        f.tap(); sleep(2); let k = s.buttons["Continue"].firstMatch; if k.exists { k.tap(); sleep(2); if !s.keyboards.firstMatch.exists { f.tap(); sleep(1) } }
        f.typeText("Yatra and"); let r0 = s.cells.matching(NSPredicate(format: "label == %@", "Yatra and Waze")).firstMatch
        for n in 1...5 where !r0.waitForExistence(timeout: 8) { say("not offered yet, \(n), cells: \(s.cells.allElementsBoundByIndex.prefix(5).map(\.label))"); let c = s.buttons["Clear text"].firstMatch; if c.exists { c.tap() } else { f.tap() }; sleep(1); f.typeText(n % 2 == 0 ? "Yatra and" : "Yatra") }
        let r = s.cells.matching(NSPredicate(format: "label == %@", "Yatra and Waze")).firstMatch
        say("the action is offered: \(r.waitForExistence(timeout: 20))"); shot("51-action"); if r.exists { r.tap() }; sleep(4); shot("52-made")
        say("its name at the top: \(s.navigationBars.firstMatch.identifier)"); let bk = s.buttons["Back"].firstMatch; if bk.exists { bk.tap() }; sleep(3); shot("53-list")
        say("in the list: \(s.cells.allElementsBoundByIndex.prefix(4).map(\.label))")
    }
    func test3return() {
        open(); tap("Settings"); tap("Phone and car"); sleep(2); ask()
        let t = b("Try it now"); if t.waitForExistence(timeout: 5) { t.tap() }; sleep(2); ask()
        for i in 1...5 { sleep(2); ask(); say("no shortcut yet, \(i * 2) s: Yatra \(y.state.rawValue), the other \(other.state.rawValue)") }; shot("49-banner")
        let sh = XCUIApplication(bundleIdentifier: "com.apple.shortcuts"); sh.launch(); sleep(230); sh.terminate(); y.activate(); sleep(3); tap("Make the shortcut"); makeShortcut(); y.activate(); sleep(3); shot("54-page")
        for n in 1...4 { if !tap("Try it now") { break }; for i in 1...8 { sleep(2); ask(); say("try \(n), \(i * 2) s: Yatra \(y.state.rawValue), the other \(other.state.rawValue)") }; y.activate(); sleep(2) }
        shot("55-works"); tap("Done"); sleep(1)
    }
    func test4goAgain() { test2drive() }
    func test5outside() {
        XCUIDevice.shared.press(.home); sleep(2)
        let i = board.icons["Yatra"].firstMatch; var n = 0; while !i.isHittable && n < 4 { board.swipeLeft(); sleep(1); n += 1 }
        i.press(forDuration: 1.3); sleep(2); shot("60-icon"); let p = board.buttons["Can I park here?"].firstMatch; say("the icon offers the sign: \(p.exists)")
        if p.exists { p.tap(); sleep(7); ask(); shot("61-sign") }
        XCUIDevice.shared.press(.home); sleep(2)
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2); sleep(2); shot("62-edit")
        let e = board.buttons["Edit"].firstMatch; if e.exists { e.tap(); sleep(1); let a = board.buttons["Add Widget"].firstMatch; if a.exists { a.tap(); sleep(3); shot("63-widgets"); let f = board.searchFields.firstMatch; if f.exists { f.tap(); f.typeText("Yatra"); sleep(3); shot("64-found"); let c = board.cells.firstMatch; if c.waitForExistence(timeout: 8) { c.tap() } else { board.staticTexts["Yatra"].firstMatch.tap() }; sleep(3); shot("65-small"); board.swipeLeft(); sleep(2); shot("66-medium"); let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch; if add.exists { add.tap(); sleep(2); XCUIDevice.shared.press(.home); sleep(2); shot("67-on-screen") } } } }
    }
    /// Another app in front, the phone locked, the page again: nothing may be lost.
    func test6away() {
        open(); guard tap("Settings") else { return }; sleep(2); y.swipeUp(); sleep(1); tap("About Yatra"); sleep(1); tap("Watch a demo drive")
        sleep(12); shot("70-demo"); XCUIDevice.shared.press(.home); sleep(8); y.activate(); sleep(4); shot("71-back"); sleep(20); both("72-later")
    }
}
