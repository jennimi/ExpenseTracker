//
//  KiraUITests.swift
//  KiraUITests
//
//  Drives the real app in demo mode (-KiraDemo: an in-memory sheet with sample data).
//  This month starts at Rp 3.840.000 left of Rp 4.640.000, with Rp 800.000 spent.
//

import XCTest

final class KiraUITests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-KiraDemo"]
        app.launch()
        XCTAssertTrue(app.staticTexts["balanceRemaining"].waitForExistence(timeout: 15), "Plan screen did not load")
        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.840.000")
    }

    @MainActor
    func testPlanScreenShowsTheMonth() {
        XCTAssertEqual(app.staticTexts["balanceTotal"].label, "Rp 4.640.000")
        XCTAssertTrue(item("Weekly groceries").exists)
        screenshot("1 Plan")
    }

    @MainActor
    func testAddingAnExpenseLowersTheBalance() {
        app.buttons["addExpenseButton"].tap()

        let title = app.textFields["titleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Coffee")
        let amount = app.textFields["amountField"]
        amount.tap()
        amount.typeText("25000")
        let done = app.buttons["keyboardDoneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "No Done button above the number pad")
        done.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "Keyboard should be dismissed")
        screenshot("2 Add expense")

        app.buttons["saveExpenseButton"].tap()

        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.815.000")
        XCTAssertTrue(item("Coffee").waitForExistence(timeout: 5))
    }

    @MainActor
    func testEditingAnExpenseFromRecent() {
        item("Weekly groceries").tap()
        let amount = app.textFields["amountField"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Edit Expense"].exists)

        amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()   // cursor at the end
        amount.clearAndType("300000")
        app.buttons["saveExpenseButton"].tap()

        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.890.000")
    }

    @MainActor
    func testSettingABudgetForAnEmptyMonth() {
        app.buttons["Previous month"].tap()
        waitForLabel(app.staticTexts["balanceTotal"], "Rp 4.000.000")   // last month's demo budget
        app.buttons["Previous month"].tap()

        let setBudget = app.buttons["Set Budget"]
        XCTAssertTrue(setBudget.waitForExistence(timeout: 5))
        screenshot("3 No budget")
        setBudget.tap()

        let needs = app.textFields["needsBudgetField"]
        XCTAssertTrue(needs.waitForExistence(timeout: 5))
        needs.tap()
        needs.typeText("1000000")
        let wants = app.textFields["wantsBudgetField"]
        wants.tap()
        wants.typeText("500000")
        waitForLabel(app.staticTexts["budgetTotal"], "Rp 1.500.000")
        screenshot("4 Budget editor")
        app.buttons["saveBudgetButton"].tap()

        waitForLabel(app.staticTexts["balanceTotal"], "Rp 1.500.000")
        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 1.500.000")
    }

    @MainActor
    func testDeletingFromTheList() {
        app.buttons["showAllButton"].tap()
        waitForLabel(app.staticTexts["listTotal"], "Rp 800.000")
        screenshot("5 Expense list")

        // History sits below the pie chart: scroll it clear of the tab bar first.
        for _ in 0..<3 { app.swipeUp() }
        let movie = item("Movie night")
        XCTAssertTrue(movie.waitForExistence(timeout: 5))
        movie.swipeLeft()
        app.buttons["Delete"].tap()

        waitForLabel(app.staticTexts["listTotal"], "Rp 680.000")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.960.000")
    }

    @MainActor
    func testCategoryCardOpensFilteredList() {
        app.buttons["savedInsteadCard"].tap()
        XCTAssertTrue(app.navigationBars["Saved Instead"].waitForExistence(timeout: 5))
        waitForLabel(app.staticTexts["listTotal"], "Rp 900.000")
        XCTAssertTrue(item("Sneakers").exists)
    }

    @MainActor
    func testInsightsTab() {
        app.tabBars.buttons["Insights"].tap()
        let total = app.staticTexts["insightsTotal"]
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        waitForLabel(total, "Rp 800.000")
        XCTAssertTrue(item("Groceries").exists)
        screenshot("6 Insights")
    }

    @MainActor
    func testAskingKiraInTheChatTab() {
        app.tabBars.buttons["Chat"].tap()
        let input = app.textFields["chatInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap()
        input.typeText("How am I doing?")
        app.buttons["chatSendButton"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["userMessage"].waitForExistence(timeout: 5))
        let answer = app.descendants(matching: .any)["kiraMessage"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "No answer appeared")
        XCTAssertTrue(answer.label.contains("Groceries"))
        screenshot("7 Chat")
    }

    @MainActor
    func testProfileNameAndRenamingASubcategory() {
        app.buttons["profileButton"].tap()
        let name = app.textFields["profileNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()   // cursor at the end
        name.clearAndType("Ana Putri")
        waitForLabel(app.staticTexts["profileName"], "Ana Putri")
        XCTAssertTrue(app.descendants(matching: .any)["statSavedAllTime"].label.contains("Rp 900.000"))
        screenshot("8 Profile")

        app.buttons["manageSubCategoriesLink"].tap()
        let groceries = app.buttons["subCategoryRow-Groceries"]
        XCTAssertTrue(groceries.waitForExistence(timeout: 10))
        groceries.tap()
        let field = app.textFields["subCategoryNameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.clearAndType("Supermarket")
        app.buttons["saveSubCategoryButton"].tap()
        XCTAssertTrue(app.buttons["subCategoryRow-Supermarket"].waitForExistence(timeout: 10))
        screenshot("9 Subcategories")

        app.navigationBars.buttons.element(boundBy: 0).tap()   // back to Profile
        app.buttons["profileDoneButton"].tap()

        XCTAssertTrue(app.staticTexts["Hi, Ana"].waitForExistence(timeout: 5))
        XCTAssertTrue(item("Supermarket").waitForExistence(timeout: 10), "Recent expense should show the new name")
    }

    @MainActor
    func testAddingAnExpenseOfflineThenSyncing() {
        // Relaunch so the connection drops once the sample data has loaded.
        app.terminate()
        app.launchArguments = ["-KiraDemo", "-KiraOffline"]
        app.launch()
        XCTAssertTrue(app.staticTexts["balanceRemaining"].waitForExistence(timeout: 15))
        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.840.000")
        XCTAssertTrue(app.staticTexts["You're offline"].waitForExistence(timeout: 5))

        app.buttons["addExpenseButton"].tap()
        let title = app.textFields["titleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Coffee")
        let amount = app.textFields["amountField"]
        amount.tap()
        amount.typeText("25000")
        app.buttons["keyboardDoneButton"].tap()
        app.buttons["saveExpenseButton"].tap()

        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.815.000")
        XCTAssertTrue(item("1 change saved on this phone").waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["pendingSyncBadge"].waitForExistence(timeout: 5))
        screenshot("10 Offline")

        app.buttons["profileButton"].tap()
        let toggle = app.switches["simulateOfflineToggle"]
        XCTAssertTrue(app.textFields["profileNameField"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !toggle.exists || !toggle.isHittable { app.swipeUp() }   // it's further down the list
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.tap()   // back online
        screenshot("11 Profile sync")
        app.buttons["Sync Now"].tap()
        XCTAssertTrue(item("Nothing").waitForExistence(timeout: 10), "Queue should be empty after syncing")
        app.buttons["profileDoneButton"].tap()

        XCTAssertFalse(app.staticTexts["You're offline"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.descendants(matching: .any)["pendingSyncBadge"].exists)
        waitForLabel(app.staticTexts["balanceRemaining"], "Rp 3.815.000")
    }

    // MARK: - Helpers

    /// A row or text whose accessibility label mentions `text` (rows inside buttons merge their texts).
    @MainActor
    private func item(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 10,
                              file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed,
                       "Expected \"\(label)\", found \"\(element.exists ? element.label : "<missing>")\"",
                       file: file, line: line)
    }

    @MainActor
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    @MainActor
    func clearAndType(_ text: String) {
        let current = (value as? String) ?? ""
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }
}
