import XCTest

/// v1.0 (8) shipped with reports compiled off; from 1.1 Release sets `MANNERPATH_REPORTS_ENABLED = YES`. This suite runs only in the
/// `reports-off` phase, whose build sets the flag to NO, and checks that browsing is whole and no report entry,
/// report section or report wording is left behind. Screenshots are the review evidence for the release layout.
final class K_ReportsOffUITests: MannerPathUITestCase {
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipUnless(phase == "reports-off", "Needs the reports-off build (MANNERPATH_REPORTS_ENABLED=NO)")
    }

    private func assertNoReportEntry(file: StaticString = #filePath, line: UInt = #line) {
        for id in ["mapReportButton", "searchReportButton", "sheetReportButton"] {
            XCTAssertFalse(app.buttons[id].exists, "\(id) shown with reports off", file: file, line: line)
        }
        XCTAssertFalse(app.buttons["喫煙所を追加"].exists, file: file, line: line)
        // A build with reporting compiled off shows no intake state at all; the server's pause is for report builds.
        XCTAssertFalse(app.staticTexts["新規申請の受付停止中"].exists, file: file, line: line)
        XCTAssertFalse(app.buttons["新規申請の受付停止中"].exists, file: file, line: line)
    }

    func testBrowsingMapListDetailAndAboutHaveNoReportEntry() {
        launch()
        waitForResults()
        assertNoReportEntry()
        screenshot("r01-nearby")

        let first = resultRows.firstMatch
        scrollTo(first)
        let name = first.label
        first.tap()
        XCTAssertTrue(app.buttons["selectedSpotDirections"].waitForExistence(timeout: 10))
        assertNoReportEntry()
        screenshot("r02-selected")

        let details = app.buttons["selectedSpotDetails"]
        scrollTo(details, upwards: true)
        details.tap()
        waitForDetail()
        XCTAssertTrue(app.navigationBars[name].exists)
        screenshot("r03-detail-top")
        let attribution = app.buttons.matching(NSPredicate(format: "label CONTAINS '出典'")).firstMatch
        scrollTo(attribution)
        screenshot("r04-detail-bottom")
        for gone in ["現地確認", "修正を提案"] {
            XCTAssertFalse(text(gone).exists, "\(gone) shown with reports off")
        }
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS '報告'")).firstMatch.exists)
        assertNoDeveloperText()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["近くの場所"].waitForExistence(timeout: 10))

        app.buttons["データとプライバシー"].tap()
        XCTAssertTrue(app.navigationBars["データとプライバシー"].waitForExistence(timeout: 10))
        screenshot("r05-about-top")
        let diagnostics = textContaining("クラッシュ報告ツールは含まれていません")
        scrollTo(diagnostics)
        XCTAssertFalse(text("報告").exists, "The Reports section is shown with reports off")
        screenshot("r06-about-bottom")
    }

    func testLargestTextNearbyAndDetail() {
        launch(extraArguments: Self.largeText)
        waitForResults()
        assertNoReportEntry()
        screenshot("r07-nearby-ax5")
        let first = resultRows.firstMatch
        scrollTo(first)
        openDetail(fromRow: first)
        waitForDetail()
        screenshot("r08-detail-ax5")
    }
}
