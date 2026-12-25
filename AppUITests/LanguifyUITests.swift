import UIKit
import XCTest

/// End-to-end UI journeys that don't need a microphone or the AI backend.
/// Each launch uses `-ui-testing`, which resets preferences and uses an
/// in-memory store.
@MainActor
final class LanguifyUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    func testConversationsOptInAndOfflineExit() {
        app.terminate()
        app.launchArguments += ["-conversations", "-ui-testing-dark"]
        app.launch()
        tapContinue()
        tapVisible("language.ar")
        for _ in 0..<7 { tapContinue() }
        tapVisible("pilot.open")
        tapVisible("pilot.hint")
        XCTAssertTrue(app.staticTexts["This attempt will count as assisted."].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["pilot.hint"].label, "Hide phrase")
        snapshot("70-pilot-arabic-dark", expectDark: true)
        XCTAssertTrue(app.buttons["Close"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["home.start"].waitForExistence(timeout: 5))
    }

    func testConversationsLargeText() throws {
        app.terminate()
        app.launchArguments += ["-conversations", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        tapContinue()
        tapVisible("language.es")
        for _ in 0..<7 { tapContinue() }
        tapVisible("pilot.open")
        XCTAssertTrue(app.staticTexts["Situation"].waitForExistence(timeout: 5))
        snapshot("71-pilot-es-choices")
        reveal(app.buttons["pilot.hint"])
        XCTAssertGreaterThan(app.staticTexts["Your private objective"].frame.minY, app.staticTexts["My role"].frame.maxY)
        snapshot("72-pilot-es-large-text")
        try app.performAccessibilityAudit(for: [.textClipped, .hitRegion])
        let role = app.buttons["pilot.choice.My role"]
        reveal(role)
        role.tap()
        let host = app.buttons["Offer options"]
        XCTAssertTrue(host.waitForExistence(timeout: 3))
        host.tap()
        XCTAssertEqual(role.value as? String, "Offer options")
        XCTAssertTrue(app.staticTexts["Listen to the request and offer alternatives. You’ll get the available times when you both accept."].waitForExistence(timeout: 4))
    }

    func testLaunchToResponsiveUI() {
        app.terminate()
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            app.launch()
        }
        XCTAssertTrue(app.buttons["onboarding.continue"].waitForExistence(timeout: 5))
    }

    func testDarkAppearance() {
        app.terminate()
        app.launchArguments.append("-ui-testing-dark")
        app.launch()
        tapContinue()
        tapVisible("language.ml")
        snapshot("60-language-dark", expectDark: true)
        tapVisible("onboarding.example")
        tapVisible("reply.explain")
        snapshot("61-family-dark", expectDark: true)
    }

    /// Journey A: first-time setup without an account.
    func testOnboardingWithoutAccount() {
        snapshot("01-welcome")
        tapContinue()
        tapVisible("language.ml")
        snapshot("02-language")
        tapContinue() // abilities
        snapshot("03-abilities")
        tapContinue() // goals
        snapshot("03b-goals")
        tapContinue() // display
        snapshot("04-display")
        tapContinue() // responses
        snapshot("05-responses")
        tapContinue() // privacy
        snapshot("06-privacy")
        let consent = app.switches["onboarding.cloudConsent"]
        XCTAssertTrue(consent.waitForExistence(timeout: 2))
        XCTAssertFalse(consent.isEnabled)
        tapContinue() // setup
        snapshot("07-setup")
        tapContinue()

        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.start"].exists)
        XCTAssertFalse(app.buttons["pilot.open"].exists)
        snapshot("08-home")
    }

    func testTabsAndLiveRewindIdleState() {
        completeOnboarding()
        app.tabBars.buttons["Rewind"].tap()
        XCTAssertTrue(app.buttons["rewind.start"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Not listening"].exists)
        snapshot("10-rewind-idle")
        app.tabBars.buttons["Learn"].tap()
        XCTAssertTrue(app.buttons["learn.flashcards"].waitForExistence(timeout: 3))
        snapshot("11-learn")
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 3))
        snapshot("12-profile")
        let privacy = app.buttons["Privacy & consent"]
        for _ in 0..<5 where !privacy.isHittable { app.swipeUp() }
        privacy.tap()
        XCTAssertTrue(app.switches["Allow AI explanations"].waitForExistence(timeout: 3) || app.staticTexts["Allow AI explanations"].exists)
        snapshot("13-privacy")
    }

    func testCancelParticipantConsentFromHomeAndRewind() {
        completeOnboarding()
        for identifier in ["home.start", "rewind.start"] {
            if identifier == "rewind.start" { app.tabBars.buttons["Rewind"].tap() }
            let start = app.buttons[identifier]
            XCTAssertTrue(start.waitForExistence(timeout: 3))
            start.tap()
            let prompt = app.alerts["Does everyone agree?"]
            XCTAssertTrue(prompt.waitForExistence(timeout: 3))
            snapshot("consent-" + identifier)
            prompt.buttons["Cancel"].tap()
            XCTAssertTrue(prompt.waitForNonExistence(timeout: 3))
        }
        XCTAssertTrue(app.staticTexts["Not listening"].waitForExistence(timeout: 3))
    }

    func testTamilOfflineOnboardingToReview() {
        tapContinue()
        tapVisible("language.ta")
        tapVisible("onboarding.example")
        let explain = app.buttons["reply.explain"]
        XCTAssertTrue(explain.waitForExistence(timeout: 3))
        XCTAssertTrue(explain.label.contains("venum"))
        snapshot("30-tamil-question")
        tapVisible("reply.explain")
        tapVisible("reply.save")
        XCTAssertTrue(app.descendants(matching: .any)["reply.saved"].waitForExistence(timeout: 3))
        snapshot("31-tamil-explanation")
        // Tile positions shuffle. Their identifiers refer to the original word order.
        for index in 0..<3 { tapVisible("reply.tile.\(index)") }
        snapshot("32-tamil-build")
        tapVisible("reply.compare")
        let result = app.staticTexts["reply.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 3))
        XCTAssertEqual(result.label, "You matched the example")
        reveal(result)
        snapshot("33-tamil-reply")
        app.buttons["onboarding.example.done"].tap()
        for _ in 0..<7 { tapContinue() }
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        snapshot("34-home-review")
        app.tabBars.buttons["Vocabulary"].tap()
        let saved = app.staticTexts["venum"]
        XCTAssertTrue(saved.waitForExistence(timeout: 3))
        saved.tap()
        XCTAssertTrue(app.staticTexts["Meaning: want or need"].waitForExistence(timeout: 3))
        snapshot("35-saved-tamil-context")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Practice"].tap()
        tapVisible("flashcard.reveal")
        tapVisible("grade.Good")
        XCTAssertTrue(app.staticTexts["Session complete"].waitForExistence(timeout: 3))
    }

    func testMalayalamOfflinePracticeWithEmptyJournal() {
        completeOnboarding()
        app.tabBars.buttons["Learn"].tap()
        tapVisible("learn.replies")
        XCTAssertTrue(app.buttons["reply.explain"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["reply.explain"].label.contains("venam"))
        tapVisible("reply.explain")
        snapshot("40-malayalam-explanation")
        tapVisible("reply.compare")
        tapVisible("reply.next")
        XCTAssertTrue(app.staticTexts["Planning a visit"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible("learn.quiz")
        XCTAssertTrue(app.staticTexts["Everyday starter words"].waitForExistence(timeout: 3))
        snapshot("41-starter-quiz")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible("learn.pronunciation")
        XCTAssertTrue(app.navigationBars["Say It Out Loud"].waitForExistence(timeout: 3))
        snapshot("42-pronunciation")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible("learn.progress")
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 3))
        snapshot("43-progress")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapVisible("learn.check")
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 3))
        snapshot("44-quick-check")
    }

    func testAccessibilityTextSizeOnboarding() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        tapContinue()
        tapVisible("language.ta")
        snapshot("50-language-large-text")
        try app.performAccessibilityAudit(for: [.textClipped, .hitRegion])
        tapContinue()
        reveal(app.sliders["Speaking"])
    }

    /// Journey G (manual path): add a word, find it, review it with flashcards.
    func testAddWordSearchAndReview() {
        completeOnboarding()
        app.tabBars.buttons["Vocabulary"].tap()
        snapshot("20-vocab-empty")
        app.buttons["Add a word yourself"].tap()
        enterWord("madi", meaning: "laziness")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["madi"].waitForExistence(timeout: 3))
        snapshot("21-vocab-list")

        app.staticTexts["madi"].tap()
        XCTAssertTrue(app.staticTexts["Meaning: laziness"].waitForExistence(timeout: 3))
        snapshot("22-vocab-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["Practice"].tap()
        XCTAssertTrue(app.buttons["flashcard.reveal"].waitForExistence(timeout: 3))
        snapshot("23-flashcard-front")
        app.buttons["flashcard.reveal"].tap()
        reveal(app.buttons["grade.Good"])
        snapshot("24-flashcard-back")
        app.buttons["grade.Good"].tap()
        XCTAssertTrue(app.staticTexts["Session complete"].waitForExistence(timeout: 3))
    }

    func testDeleteWordFromJournal() {
        completeOnboarding()
        app.tabBars.buttons["Vocabulary"].tap()
        app.buttons["Add a word yourself"].tap()
        enterWord("vellam", meaning: "water")
        app.buttons["Save"].tap()
        let cell = app.staticTexts["vellam"]
        XCTAssertTrue(cell.waitForExistence(timeout: 3))
        app.cells.containing(.staticText, identifier: "vellam").firstMatch.swipeLeft()
        // A long swipe deletes immediately; a short one reveals the button.
        let delete = app.buttons["Delete"]
        if delete.waitForExistence(timeout: 1) { delete.tap() }
        XCTAssertTrue(app.staticTexts["No words yet"].waitForExistence(timeout: 3))
    }

    func testMandarinReply() { practiseReply("zh", focus: "xiǎng") }
    func testHindiReply() { practiseReply("hi", focus: "chaahiye") }
    func testSpanishReply() { practiseReply("es", focus: "quieres") }
    func testArabicReply() { practiseReply("ar", focus: "nashrab") }
    func testFrenchReply() { practiseReply("fr", focus: "veux") }

    private func practiseReply(_ code: String, focus: String) {
        tapContinue()
        XCTAssertTrue(app.buttons["language.ta"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["onboarding.continue"].isEnabled)
        tapVisible("language." + code)
        tapVisible("onboarding.example")
        let explain = app.buttons["reply.explain"]
        reveal(explain)
        XCTAssertTrue(explain.label.contains(focus))
        snapshot("70-" + code + "-question")
        explain.tap()
        tapVisible("reply.save")
        XCTAssertTrue(app.descendants(matching: .any)["reply.saved"].waitForExistence(timeout: 4))
        tapVisible("reply.compare")
        reveal(app.staticTexts["reply.result"])
        snapshot("71-" + code + "-reply")
        tapVisible("reply.hide")
        tapVisible("reply.hint")
        XCTAssertTrue(app.descendants(matching: .any)["reply.confidence"].waitForExistence(timeout: 5))
        app.buttons["onboarding.example.done"].tap()
        for _ in 0..<7 { tapContinue() }
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 6))
        app.tabBars.buttons["Learn"].tap()
        tapVisible("learn.retry")
        XCTAssertTrue(app.buttons["reply.explain"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["reply.explain"].label.contains(focus))
        app.tabBars.buttons["Vocabulary"].tap()
        XCTAssertTrue(app.staticTexts[focus].waitForExistence(timeout: 5))
        app.tabBars.buttons["Rewind"].tap()
        XCTAssertTrue(app.buttons["rewind.start"].waitForExistence(timeout: 4))
    }

    // MARK: Helpers

    // A hosted simulator delivered only the initial "l" from a single
    // typeText("laziness") event. Observe each keystroke before continuing,
    // so Save never races input and a dropped character fails at its source.
    private func enterWord(_ reading: String, meaning: String) {
        for (identifier, text) in [("vocabulary.reading", reading), ("English meaning", meaning)] {
            let field = app.textFields[identifier]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            var typed = ""
            for character in text {
                typed.append(character)
                field.typeText(String(character))
                XCTAssertEqual(field.value as? String, typed)
            }
        }
    }

    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 4))
        for _ in 0..<10 where !element.isHittable {
            let above = !element.frame.isEmpty && element.frame.midY < app.frame.midY
            if above { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
        XCTAssertTrue(element.isHittable)
    }

    private func tapVisible(_ identifier: String) {
        let button = app.buttons[identifier]
        reveal(button)
        button.tap()
    }

    private func tapContinue() {
        let button = app.buttons["onboarding.continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 3))
        button.tap()
    }

    private func completeOnboarding() {
        tapContinue()
        tapVisible("language.ml")
        for _ in 0..<7 { tapContinue() }
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
    }

    private func snapshot(_ name: String, expectDark: Bool = false) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if expectDark {
            // Check actual pixels. A requested appearance alone is insufficient evidence.
            guard let image = shot.image.cgImage,
                  let context = CGContext(data: nil, width: 24, height: 48, bitsPerComponent: 8,
                                          bytesPerRow: 24, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let data = context.data else {
                return XCTFail("Could not read the screenshot")
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 24, height: 48))
            withExtendedLifetime(context) {
                let pixels = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: 24 * 48)
                XCTAssertGreaterThan(pixels.filter { $0 < 128 }.count, pixels.count / 2, "Expected a predominantly dark screen")
            }
        }
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
