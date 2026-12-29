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
}