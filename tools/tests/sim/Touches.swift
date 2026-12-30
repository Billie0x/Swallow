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
        usleep(900_000); picture("3-pinched"); say("dump")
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
        openSwitcher()
        for i in 0..<11 {
            say("animation\(i)")
            board.pinch(withScale: 0.3, velocity: -1.5)
            sleep(5)
            at(0.5, 0.5206).tap()
            sleep(6)
            picture("animation\(i)-back")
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
        openSwitcher()
        for i in 0..<4 {
            say("motion\(i)")
            board.pinch(withScale: 0.3, velocity: -1.5)
            sleep(4)
            at(0.5, 0.5206).tap()
            sleep(5)
            picture("motion\(i)-back")
        }
        say("surprise")
        for _ in 0..<3 {
            board.pinch(withScale: 0.3, velocity: -1.5)
            sleep(2); say("which")
            at(0.5, 0.5206).tap()
            sleep(3)
        }
        say("dump"); say("normal")
        at(0.5, 0.998).press(forDuration: 0.02, thenDragTo: at(0.5, 0.6), withVelocity: 3000, thenHoldForDuration: 0)
        sleep(1)
    }

    func testPage() {
        say("page"); sleep(3); say("light")
        for i in 1..<11 { say("pose\(i)"); sleep(1); picture("page-pose\(i)") }
        say("pose0"); sleep(1); picture("page-light")
        press("Vortex"); usleep(500_000); picture("page-vortex"); say("saved")
        at(0.85, 0.7).press(forDuration: 0.05, thenDragTo: at(0.15, 0.7), withVelocity: 1500, thenHoldForDuration: 0)
        sleep(1); picture("page-swiped")
        press("Burn"); usleep(700_000); picture("page-burn"); say("saved")
        press("Surprise Me"); usleep(150_000); picture("page-rolling"); usleep(900_000); picture("page-surprise"); say("saved")
        press("Surprise Me"); sleep(1); say("saved")
        say("motionrow"); sleep(1); picture("page-motion")
        for name in ["Elastic", "Snap", "Bounce"] { press(name); usleep(300_000); say("saved") }
        picture("page-motion-tapped")
        board.buttons["Fast"].firstMatch.tap(); usleep(300_000); say("saved"); board.buttons["Normal"].firstMatch.tap()
        say("bottom"); sleep(1); picture("page-bottom")
        say("dark"); say("pose0"); sleep(1); picture("page-dark-bottom"); say("switches")
        for _ in 0..<2 { at(0.9, 0.362).tap(); sleep(1) } // Haptics off and on
        picture("page-toggled"); say("switches")
        say("top"); sleep(1); picture("page-dark")
        at(0.75, 0.31).press(forDuration: 0.05, thenDragTo: at(0.75, 0.25), withVelocity: 300, thenHoldForDuration: 1.5)
        picture("page-dragged")
        say("normal"); say("closepage")
    }
}