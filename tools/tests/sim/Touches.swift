import XCTest

// Real touches in SpringBoard: the App Switcher, a swipe, a pinch and "Bring them back".
final class Touches: XCTestCase {
    let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func at(_ x: Double, _ y: Double) -> XCUICoordinate {
        board.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    func say(_ what: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("com.swallow.test.\(what)" as CFString), nil, nil, true)
        usleep(100_000)
    }

    func picture(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["PICTURES"] ?? "/tmp"
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.7)?.write(to: URL(fileURLWithPath: "\(folder)/\(name).jpg"))
    }

    /// How often Swallow's log says something
    func logged(_ what: String) -> Int {
        let folder = ProcessInfo.processInfo.environment["PICTURES"] ?? "/tmp"
        let log = (try? String(contentsOfFile: "\(folder)/log.txt", encoding: .utf8)) ?? ""
        return log.components(separatedBy: what).count - 1
    }

    /// What follows it the last time it was logged
    func last(_ what: String) -> String {
        let folder = ProcessInfo.processInfo.environment["PICTURES"] ?? "/tmp"
        let log = (try? String(contentsOfFile: "\(folder)/log.txt", encoding: .utf8)) ?? ""
        guard let found = log.range(of: what, options: .backwards) else { return "" }
        return String(log[found.upperBound...].prefix { $0 != "\n" })
    }

    /// Closes all and brings them back as soon as that is offered, which it is for five seconds
    func closeAndBringBack(_ name: String, settle: UInt32) {
        let offered = logged("waiting for Bring them back"), back = logged("brought back 3")
        board.pinch(withScale: 0.3, velocity: -1.5)
        for _ in 0..<150 where logged("waiting for Bring them back") == offered { usleep(100_000) }
        usleep(900_000); say("which"); at(0.5, 0.5206).tap()
        sleep(settle)
        if !name.isEmpty { picture(name) }
        XCTAssertEqual(logged("brought back 3"), back + 1, "they didn't come back: \(name)")
    }

    func press(_ name: String) {
        let button = board.buttons[name].firstMatch
        XCTAssert(button.exists, "no \(name)")
        if button.exists { button.tap() }
    }

    func openSwitcher() {
        at(0.5, 0.998).press(forDuration: 0.05, thenDragTo: at(0.5, 0.55), withVelocity: 500, thenHoldForDuration: 1)
        sleep(2)
    }

    func test() {
        for app in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.mobileslideshow", "com.apple.MobileAddressBook"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher(); picture("1-switcher"); say("dump")

        say("SWIPE")
        at(0.5, 0.6).press(forDuration: 0.05, thenDragTo: at(0.5, 0.1), withVelocity: 1500, thenHoldForDuration: 0)
        sleep(2); picture("2-swiped"); say("dump")

        say("PINCH")
        board.pinch(withScale: 0.3, velocity: -1.5)
        usleep(300_000); picture("3-circling"); sleep(2); picture("3-pinched"); say("dump")
        say("TAP")
        at(0.5, 0.5206).tap()
        sleep(2); picture("4-brought-back"); say("dump")

        say("PINCH AGAIN")
        board.pinch(withScale: 0.3, velocity: -1.5)
        sleep(8); picture("5-closed"); say("dump")

        // Leaving for the Home Screen right after: the offer has to follow.
        for app in ["com.apple.Preferences", "com.apple.mobilesafari"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher()
        say("PINCH AND LEAVE")
        board.pinch(withScale: 0.3, velocity: -1.5)
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        picture("6-home"); say("dump")
        at(0.5, 0.828).tap()
        picture("7-still-open"); sleep(6)
        openSwitcher(); picture("8-kept"); say("dump")
    }

    // Every animation, closing all and bringing them back, at a quarter of the speed
    func testAnimations() {
        for app in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.MobileAddressBook"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher(); say("nohole")
        for i in 0..<11 {
            say("animation\(i)")
            closeAndBringBack("animation\(i)-back", settle: 6)

        }
        say("dump"); say("normal")
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        sleep(1)
    }

    // Every motion, slowly, and Surprise Me at full speed
    func testMotions() {
        for app in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.MobileAddressBook"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher(); say("nohole")
        for i in 0..<4 {
            say("motion\(i)")
            closeAndBringBack("motion\(i)-back", settle: 5)

        }
        say("surprise")
        for _ in 0..<3 { closeAndBringBack("", settle: 3) }

        say("dump"); say("normal")
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        sleep(1)
    }

    func testPage() {
        say("manystats"); say("page"); sleep(3); say("light")
        for i in 1..<11 { say("pose\(i)"); sleep(1); picture("page-pose\(i)") }
        say("pose0"); sleep(1); picture("page-light")
        press("Vortex"); usleep(500_000); picture("page-vortex"); say("saved")
        at(0.85, 0.7).press(forDuration: 0.05, thenDragTo: at(0.15, 0.7), withVelocity: 1500, thenHoldForDuration: 0)
        sleep(1); picture("page-swiped")
        press("Burn"); usleep(700_000); picture("page-burn"); say("saved")
        press("Surprise Me"); usleep(150_000); picture("page-rolling"); usleep(900_000); picture("page-surprise"); say("saved")
        press("Surprise Me"); sleep(1); say("saved")
        say("toGPMotionCell"); sleep(1); picture("page-motion")
        for name in ["Elastic", "Snap", "Bounce"] { press(name); usleep(300_000); say("saved") }
        picture("page-motion-tapped")
        board.buttons["Fast"].firstMatch.tap(); usleep(300_000); say("saved"); board.buttons["Normal"].firstMatch.tap()
        say("bottom"); sleep(1); picture("page-bottom")
        say("dark"); say("pose0"); sleep(1); picture("page-dark-bottom"); say("switches")
        say("manystats"); say("toGPStatsCell"); sleep(1); picture("page-stats")
        let row = board.descendants(matching: .any)["Haptics"].firstMatch
        XCTAssert(row.exists, "no Haptics")
        for _ in 0..<2 { at(0.88, Double(row.frame.midY / board.frame.height)).tap(); sleep(1) } // off and on
        picture("page-toggled"); say("switches")
        say("top"); sleep(1); picture("page-dark")
        at(0.75, 0.31).press(forDuration: 0.05, thenDragTo: at(0.75, 0.25), withVelocity: 300, thenHoldForDuration: 1.5)
        picture("page-dragged")
        for _ in 0..<2 where !board.staticTexts["Animation per App"].firstMatch.isHittable { at(0.5, 0.8).press(forDuration: 0.05, thenDragTo: at(0.5, 0.45), withVelocity: 600, thenHoldForDuration: 0.3) }
        picture("page-animation-end")
        board.staticTexts["Animation per App"].firstMatch.tap(); sleep(2); picture("page-apps")
        press("Contacts"); sleep(1); picture("page-apps-menu")
        press("Smoke"); sleep(1); picture("page-apps-chosen")
        say("clearstats"); say("normal"); say("closepage")
    }

    // Touching the island after a swipe, in the App Switcher and on the Home Screen
    func testSpit() {
        for app in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.MobileAddressBook"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher(); say("sounds"); say("clearstats"); say("dump")
        for i in 0..<2 {
            say("SWIPE")
            at(0.5, 0.6).press(forDuration: 0.05, thenDragTo: at(0.5, 0.1), withVelocity: 1500, thenHoldForDuration: 0)
            sleep(1); say("dump"); say("stats")
            say("SPIT"); let before = logged("lastSpit: back in its place")
            at(0.5, 0.037).press(forDuration: 0.7)
            usleep(300_000); picture("spit\(i)-coming")
            sleep(2); picture("spit\(i)-back"); say("cards"); say("dump"); say("stats")
            XCTAssertEqual(logged("lastSpit: back in its place"), before + 1, "the app didn't come back")
        }
        // Settings came back, and has to work like any other card. What shows of it starts at its left edge.
        let left = Double(last("lastSpit: back in its place {{").prefix { $0 != "," }) ?? 0
        at((left + 40) / Double(board.frame.width), 0.3).tap()
        XCTAssert(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 10), "the app that came back doesn't open")
        sleep(1); picture("spit-opened")
        openSwitcher(); say("dump")
        // Three in a row: a full belly, which the real island has to follow
        say("rim")
        for i in 0..<3 {
            say("SWIPE")
            at(0.5, 0.6).press(forDuration: 0.05, thenDragTo: at(0.5, 0.1), withVelocity: 1500, thenHoldForDuration: 0)
            usleep(250_000); picture("belly\(i)"); say("real"); usleep(150_000)
        }
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        say("SPIT HOME"); let opened = logged("lastSpit: opened")
        at(0.5, 0.037).press(forDuration: 0.7)
        let frozen = logged("FROZEN")
        for _ in 0..<50 where logged("lastSpit: opened") == opened { usleep(100_000) }
        XCTAssert(XCUIApplication(bundleIdentifier: last("lastSpit: opened ")).wait(for: .runningForeground, timeout: 10), "the app didn't open")
        sleep(2); picture("spit-home"); say("normal")
        XCTAssertEqual(logged("FROZEN"), frozen, "the phone froze")
        XCTAssert(logged("real island [") > 0, "the real island didn't grow")
        sleep(4); say("real"); picture("rim-after")
        XCTAssert(last("real island ").hasPrefix("as iOS"), "the real island stayed big")
        XCTAssertEqual(logged("lastSpit: opened"), opened + 1, "the app didn't open")
    }

    // An animation per app, and Black hole with every motion, slowly
    func testHole() {
        for app in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.MobileAddressBook"] {
            XCUIApplication(bundleIdentifier: app).activate()
            sleep(1)
        }
        openSwitcher()
        say("perapp"); say("nohole")
        closeAndBringBack("perapp-back", settle: 6)
        say("normal")
        for i in 0..<4 {
            say("motion\(i)"); say("hole")
            closeAndBringBack("hole\(i)-back", settle: 9)

        }
        say("dump"); say("normal")
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        sleep(1)
    }
}