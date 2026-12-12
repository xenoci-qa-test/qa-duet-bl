import XCTest

final class OpenInQAUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-noAutoOpen"]
        app.launch()
        return app
    }

    // Looks for a confirmation such as "Open in “OpenInQA”?" in SpringBoard or Safari without
    // answering it, so the log shows whether iOS asked and whether something else answered it.
    private func observePrompt(_ tag: String) {
        let hosts = [("springboard", XCUIApplication(bundleIdentifier: "com.apple.springboard")),
                     ("safari", XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"))]
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            for (name, host) in hosts {
                let alert = host.alerts.firstMatch
                let openButton = host.buttons["Open"]
                guard alert.exists || openButton.exists else { continue }
                let what = alert.exists
                    ? "alert '\(alert.label)' buttons=\(alert.buttons.allElementsBoundByIndex.map { $0.label })"
                    : "button 'Open'"
                print("QA-PROMPT \(tag) seen in \(name): \(what)")
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                shot.name = "prompt-\(tag)"
                shot.lifetime = .keepAlways
                add(shot)
                let target = alert.exists ? alert : openButton
                let gone = NSPredicate(format: "exists == false")
                let result = XCTWaiter.wait(for: [expectation(for: gone, evaluatedWith: target)], timeout: 20)
                print("QA-PROMPT \(tag) " + (result == .completed ? "answered by someone else" : "still open after 20s"))
                return
            }
            usleep(250_000)
        }
        print("QA-PROMPT \(tag) none within 6s")
    }

    // The system opens a deep link to this app: iOS may ask "Open in “OpenInQA”?".
    func testSystemOpensDeepLink() {
        let app = launch()
        XCUIDevice.shared.system.open(URL(string: "openinqa://from-system")!)
        observePrompt("system-deeplink")
        let got = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'from-system'")).firstMatch
        XCTAssertTrue(got.waitForExistence(timeout: 30), "deep link never reached the app")
    }

    // The app opens another app (Maps) with a custom scheme.
    func testAppOpensMaps() {
        let app = launch()
        app.buttons["maps"].tap()
        observePrompt("app-to-maps")
        let maps = XCUIApplication(bundleIdentifier: "com.apple.Maps")
        XCTAssertTrue(maps.wait(for: .runningForeground, timeout: 30), "Maps never came to the front")
    }

    // The app opens an https link in Safari.
    func testAppOpensWebLink() {
        let app = launch()
        app.buttons["web"].tap()
        observePrompt("app-to-safari")
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "Safari never came to the front")
    }

    // Safari opens this app's link: the classic "Open in “OpenInQA”?" question.
    func testSafariOpensDeepLink() throws {
        let app = launch()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        // Tap whatever Safari shows for its address bar, then type into the field that editing opens.
        let candidates = [safari.textFields["Address"], safari.textFields["URL"], safari.buttons["Address"],
                          safari.buttons["TabBarItemTitle"], safari.otherElements["TabBarItemTitle"]]
        var tapped = false
        for candidate in candidates where candidate.waitForExistence(timeout: 3) && candidate.isHittable {
            candidate.tap()
            tapped = true
            break
        }
        guard tapped else { throw XCTSkip("Safari address bar not found") }
        let editor = safari.textFields.firstMatch
        guard editor.waitForExistence(timeout: 5) else { throw XCTSkip("Safari address field did not open") }
        editor.typeText("openinqa://from-safari\n")
        observePrompt("safari-deeplink")
        let got = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'from-safari'")).firstMatch
        let reached = got.waitForExistence(timeout: 30)
        print("QA-SAFARI reached=\(reached) safariState=\(safari.state.rawValue) appState=\(app.state.rawValue) openButtons=\(safari.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open'")).count)")
        XCTAssertTrue(reached, "Safari link never reached the app")
    }
}
