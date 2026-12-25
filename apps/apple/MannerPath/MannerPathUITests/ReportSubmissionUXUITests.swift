import XCTest

// Exercises the shipped SwiftUI flow with the existing DEBUG-only, local report stack. A receipt in these tests
// proves client state transitions only, never App Attest, signed-device readiness or production delivery.
final class J_ReportSubmissionUXUITests: MannerPathUITestCase {
    private var submit: XCUIElement { app.buttons["report.submit"] }

    private func settle(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(10)
        var previous = CGRect.null
        while Date() < deadline {
            let frame = element.exists ? element.frame : .null
            if frame == previous, element.isEnabled, element.isHittable { return }
            previous = frame
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("Control did not settle: \(element)", file: file, line: line)
    }

    private func openEntry() {
        let entry = app.buttons["mapReportButton"]
        XCTAssertTrue(entry.waitForExistence(timeout: 90))
        XCTAssertTrue(app.navigationBars["近くの場所"].waitForExistence(timeout: 30))
        settle(entry)
        XCTAssertGreaterThanOrEqual(entry.frame.height, 44)
        XCTAssertTrue(entry.label.contains("喫煙所を追加") || entry.label.contains("保存済みの報告を再開"))
        entry.tap()
        XCTAssertTrue(app.navigationBars["喫煙場所を追加"].waitForExistence(timeout: 10))
    }

    private var usePin: XCUIElement { app.buttons["report.pin.confirm"] }
    private var nextStep: XCUIElement { app.buttons["report.step.next"] }

    /// Step 1 → 2: the map centre, then the two required answers. Stays on step 2.
    private func choosePin() {
        XCTAssertTrue(usePin.waitForExistence(timeout: 10))
        settle(usePin)
        if app.launchArguments.contains("UICTContentSizeCategoryAccessibilityXXXL") {
            screenshot("report-ux-19-pin-large-text-fixture")
        }
        usePin.tap()
        let name = app.textFields["report.claim.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("駅東口の喫煙所")
        // The keyboard's own Done key (submitLabel .done) ends the one-line name, as on a device.
        name.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Done on the keyboard ends editing the name")
        let kind = app.buttons["report.claim.type"]
        scrollTo(kind)
        settle(kind)
        kind.tap()
        app.buttons["灰皿"].firstMatch.tap()
        XCTAssertTrue(kind.waitForExistence(timeout: 10))
    }

    /// Opens "More details (optional)" on step 2, where the note lives.
    private func openMoreDetails() {
        let more = app.buttons["report.claim.more"]
        scrollTo(more)
        settle(more)
        if app.textViews.firstMatch.exists == false { more.tap() }
    }

    /// The optional photo on step 2, then step 3 and the one consent tap.
    private func addPhotoAndAgree() {
        let photo = app.buttons["report.photo.addTest"]
        // With "More details" open the photo row is above the viewport; otherwise below it.
        scrollTo(photo, upwards: app.textViews.firstMatch.exists)
        revealAboveStepBar(photo)
        settle(photo)
        photo.tap()
        settle(nextStep)
        nextStep.tap()
        XCTAssertTrue(app.descendants(matching: .any)["report.review.summary"].waitForExistence(timeout: 10))
        let agree = app.switches["報告に関する規約に同意する"]
        scrollTo(agree)
        let control = agree.switches.firstMatch.exists ? agree.switches.firstMatch : agree
        // At accessibility sizes iOS 18 can expose the row before its nested switch is on screen.
        scrollTo(control)
        settle(control)
        control.tap()
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: agree)
        XCTAssertEqual(XCTWaiter().wait(for: [on], timeout: 5), .completed)
    }

    func testNewApplicantSeesRequirementsThenOneReceiptPendingReview() {
        launch(extraArguments: ["-uiTestPhotoReport", "success"])
        openEntry()
        XCTAssertTrue(app.descendants(matching: .any)["report.newPlace.introduction"].exists)
        screenshot("report-ux-01-introduction-fixture")
        XCTAssertFalse(submit.exists, "Nothing can be sent from step 1")
        XCTAssertTrue(usePin.exists)
        screenshot("report-ux-02-input-needed-fixture")
        choosePin()
        addPhotoAndAgree()
        scrollTo(submit)
        settle(submit)
        XCTAssertTrue(submit.isEnabled, "Optional details left unstated do not block a new-place proposal")
        screenshot("report-ux-03-review-fixture")
        submit.tap()
        XCTAssertTrue(app.buttons["下書きを破棄"].waitForNonExistence(timeout: 15))
        let pending = app.descendants(matching: .any)["report.pendingReview"]
        scrollTo(pending)
        XCTAssertFalse(pending.label.isEmpty)
        XCTAssertFalse(submit.exists, "The accepted report must not be offered for submission again")
        let photoReceipt = app.descendants(matching: .any)["report.photo.receivedSummary"]
        scrollTo(photoReceipt)
        XCTAssertFalse(app.descendants(matching: .any)["report.photo.preparationNotice"].exists,
                       "Already received photos use the receipt explanation, not preparation instructions")
        screenshot("report-ux-04-pending-review-fixture")
    }

    func testCloseAndCancelledDiscardKeepSelectedPinAndPhotos() {
        launch(extraArguments: ["-uiTestPhotoReport", "success"])
        openEntry()
        choosePin()
        addPhotoAndAgree()
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["喫煙場所を追加"].waitForNonExistence(timeout: 10))
        openEntry()
        // Reopening resumes the complete draft on its review step: pin, answers and consent are kept.
        XCTAssertTrue(app.descendants(matching: .any)["report.review.summary"].waitForExistence(timeout: 10))
        app.buttons["下書きを破棄"].tap()
        let keep = app.buttons["report.discard.cancel"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        keep.tap()
        scrollTo(submit)
        XCTAssertTrue(submit.isEnabled, "Closing or cancelling discard keeps pin, in-memory photo and exact consent")
        screenshot("report-ux-05-draft-kept-fixture")
    }

    func testLargestTextKeepsNamedControlsAndKeyboardDraft() {
        launch(extraArguments: ["-uiTestPhotoReport", "success",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openEntry()
        choosePin()
        openMoreDetails()
        let note = app.textViews.firstMatch
        scrollTo(note)
        settle(note)
        XCTAssertFalse(note.label.isEmpty, "The text editor has a VoiceOver label")
        note.tap()
        note.typeText("Entrance sign")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        screenshot("report-ux-06-large-text-keyboard-fixture")
        // The close action preserves text even while the keyboard is up; reopening must not clear the draft.
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["喫煙場所を追加"].waitForNonExistence(timeout: 10))
        openEntry()
        // The draft is complete, so it resumes on step 3, which shows the saved note as text.
        let savedNote = app.descendants(matching: .any)["report.review.note"]
        scrollTo(savedNote)
        XCTAssertTrue(savedNote.label.contains("Entrance sign"))
        screenshot("report-ux-07-large-text-draft-fixture")
    }
    func testUnconfirmedDeliveryRetriesSavedReportWithoutStartingAnother() {
        launch(extraArguments: ["-uiTestPhotoReport", "reportRetry"])
        openEntry()
        choosePin()
        addPhotoAndAgree()
        scrollTo(submit)
        settle(submit)
        submit.tap()
        let retry = app.buttons["report.retrySaved"]
        XCTAssertTrue(retry.waitForExistence(timeout: 15))
        XCTAssertEqual(retry.label, "保存した申請を再送信")
        XCTAssertFalse(submit.exists && submit.isEnabled)
        screenshot("report-ux-08-unconfirmed-delivery-fixture")
        scrollTo(retry)
        settle(retry)
        retry.tap()
        app.buttons["report.retrySaved.confirm"].firstMatch.tap()
        XCTAssertTrue(app.buttons["下書きを破棄"].waitForNonExistence(timeout: 15))
        let pending = app.descendants(matching: .any)["report.pendingReview"]
        scrollTo(pending)
        XCTAssertTrue(textContaining("rp_UITEST1").exists)
        XCTAssertFalse(textContaining("rp_UITEST2").exists)
        XCTAssertFalse(submit.exists)
        screenshot("report-ux-09-retry-received-fixture")
    }

    // Audits accessible names and roles; this does not replace listening to VoiceOver or testing its gestures.
    func testReportFormAccessibilityNamesAndTraits() throws {
        launch(extraArguments: ["-uiTestPhotoReport", "success"])
        openEntry()
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        // VoiceOver hears where the pin is, not only that a map exists.
        let pinValue = app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH '緯度 '")).firstMatch
        XCTAssertTrue(pinValue.waitForExistence(timeout: 10), "The map announces the pin's coordinates")
        choosePin()
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        addPhotoAndAgree()
        scrollTo(submit)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        settle(submit)
        submit.tap()
        let pending = app.descendants(matching: .any)["report.pendingReview"]
        XCTAssertTrue(pending.waitForExistence(timeout: 15))
        let photoReceipt = app.descendants(matching: .any)["report.photo.receivedSummary"]
        scrollTo(photoReceipt)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
    }

    // A partially exposed row can be hittable on iOS 18 while its center lies below the viewport.
    private func fullyRevealInFrontmostForm(_ control: XCUIElement) {
        let form = app.collectionViews.element(boundBy: app.collectionViews.count - 1)
        var drags = 0
        while (!control.exists || !form.frame.contains(control.frame)) && drags < 10 {
            let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3)))
            drags += 1
        }
        XCTAssertTrue(control.exists && form.frame.contains(control.frame), "Control must be fully visible before tapping")
    }

    // Scrolling up can stop with the element above the form's bar and still "hittable" (#367: AX5 note at y=0, h=76
    // under a bar ending at 142); a tap there hits the bar and gives no keyboard focus. Drag it fully below the bar.
    private func revealBelowFormBar(_ control: XCUIElement) {
        let bar = app.navigationBars["喫煙場所を追加"]
        var drags = 0
        while bar.exists && (!control.exists || control.frame.minY < bar.frame.maxY) && drags < 4 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.45)).press(forDuration: 0.05,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.65)))
            drags += 1
        }
        XCTAssertTrue(control.exists && control.frame.minY >= bar.frame.maxY, "Control must be below the form bar before tapping")
    }

    func testLargestTextKeepsUnconfirmedSubmissionAndRetryReachable() {
        launch(extraArguments: ["-uiTestPhotoReport", "reportRetry",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openEntry()
        choosePin()
        openMoreDetails()
        let note = app.textViews.firstMatch
        scrollTo(note)
        revealBelowFormBar(note)
        settle(note)
        note.tap()
        note.typeText("Saved before retry")
        let done = app.buttons["report.note.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        settle(done)
        screenshot("report-ux-20-note-done-fixture")
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        addPhotoAndAgree()
        scrollTo(submit)
        fullyRevealInFrontmostForm(submit)
        settle(submit)
        submit.tap()
        let retry = app.buttons["report.retrySaved"]
        XCTAssertTrue(submit.waitForNonExistence(timeout: 15), "Unconfirmed delivery uses its dedicated retry instead")
        scrollTo(retry)
        fullyRevealInFrontmostForm(retry)
        settle(retry)
        XCTAssertFalse(retry.label.isEmpty)
        XCTAssertGreaterThanOrEqual(retry.frame.height, 44)
        screenshot("report-ux-17-large-text-unconfirmed-fixture")
        // Frozen inputs are reviewed, not edited: require a visible value, not an enabled/hittable editor.
        // iOS 18 also exposes the underlying search sheet; the presented Form is frontmost.
        XCTAssertGreaterThan(app.collectionViews.count, 0)
        let form = app.collectionViews.element(boundBy: app.collectionViews.count - 1)
        XCTAssertTrue(form.buttons["report.retrySaved"].exists)
        let savedNote = app.descendants(matching: .any)["report.review.note"]
        var reviewDrags = 0
        while (!savedNote.exists || savedNote.frame.intersection(form.frame).height < 44) && reviewDrags < 10 {
            form.swipeDown()
            reviewDrags += 1
        }
        XCTAssertTrue(savedNote.exists)
        XCTAssertGreaterThanOrEqual(savedNote.frame.intersection(form.frame).height, 44)
        XCTAssertTrue(savedNote.label.contains("Saved before retry"))
        scrollTo(retry)
        fullyRevealInFrontmostForm(retry)
        settle(retry)
        retry.tap()
        let confirm = app.buttons["report.retrySaved.confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let pending = app.descendants(matching: .any)["report.pendingReview"]
        XCTAssertTrue(pending.waitForExistence(timeout: 15))
        XCTAssertFalse(submit.exists)
        screenshot("report-ux-18-large-text-received-fixture")
    }

    func testPausedIntakeDoesNotAdvertiseAddingAPlace() {
        launch(extraArguments: ["-uiTestPhotoReport", "paused"])
        let entry = app.buttons["mapReportButton"]
        XCTAssertTrue(entry.waitForExistence(timeout: 90))
        XCTAssertTrue(app.navigationBars["近くの場所"].waitForExistence(timeout: 30))
        settle(entry)
        XCTAssertTrue(entry.label.contains("新規申請の受付停止中"))
        screenshot("report-ux-10-paused-entry-fixture")
        entry.tap()
        XCTAssertTrue(app.alerts["現在、申請受付を停止しています"].waitForExistence(timeout: 10))
        screenshot("report-ux-11-paused-alert-fixture")
        assertIntakePausedAlert()
    }

    func testEnglishIntroductionRetainsAccessibleControls() {
        launch(extraArguments: ["-uiTestPhotoReport", "success", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let entry = app.buttons["mapReportButton"]
        XCTAssertTrue(entry.waitForExistence(timeout: 90))
        settle(entry)
        XCTAssertTrue(entry.label.contains("Add a smoking place"))
        entry.tap()
        XCTAssertTrue(app.navigationBars["Add a place"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["report.newPlace.introduction"].exists)
        XCTAssertFalse(usePin.label.isEmpty)
        screenshot("report-ux-12-english-introduction-fixture")
    }

    func testEntryMovesWithSheetAndStepsAsideForSearch() {
        verifyEntryAcrossDetents(largeText: false)
    }

    func testLargestTextEntryWorksAcrossThreeDetents() {
        verifyEntryAcrossDetents(largeText: true)
    }

    private func verifyEntryAcrossDetents(largeText: Bool) {
        var arguments = ["-uiTestPhotoReport", "success"]
        if largeText {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launch(extraArguments: arguments)
        let mapEntry = app.buttons["mapReportButton"]
        XCTAssertTrue(mapEntry.waitForExistence(timeout: 90))
        waitForSheet(Self.mediumSheet, "Initial medium sheet")
        let collapsed = ((app.navigationBars["近くの場所"].frame.minY + 60) / app.windows.firstMatch.frame.height)...1
        checkEntry(mapEntry, screenshotName: "integration-medium", opensForm: true)
        dragSheet(to: 0.98, settlingIn: collapsed, "Collapsed sheet")
        let showList = app.buttons["showNearbyList"]
        XCTAssertTrue(showList.waitForExistence(timeout: 5) && showList.isHittable)
        checkEntry(mapEntry, screenshotName: "integration-collapsed", opensForm: true)
        showList.tap()
        waitForSheet(Self.mediumSheet, "Show List restores medium")
        checkEntry(mapEntry, screenshotName: "integration-medium-restored", opensForm: false)
        dragSheet(to: 0.05, settlingIn: Self.largeSheet, "Large sheet")
        let bar = app.buttons["sheetReportButton"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        XCTAssertFalse(mapEntry.exists)
        checkEntry(bar, screenshotName: "integration-large", opensForm: true)
        destinationSearch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "Search takes priority even before typing")
        XCTAssertFalse(mapEntry.exists)
        let endSearch = app.navigationBars["近くの場所"].buttons
            .matching(NSPredicate(format: "label == 'キャンセル' OR label == '閉じる'")).firstMatch
        XCTAssertTrue(endSearch.waitForExistence(timeout: 5))
        endSearch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "Ending empty search restores the entry")
        settle(bar)
        destinationSearch.tap()
        destinationSearch.typeText("上野")
        screenshot("integration-search-keyboard")
        XCTAssertFalse(bar.exists)
        XCTAssertFalse(mapEntry.exists)
    }

    private func checkEntry(_ entry: XCUIElement, screenshotName: String, opensForm: Bool) {
        settle(entry)
        XCTAssertTrue(entry.label.contains("喫煙所を追加"))
        XCTAssertGreaterThanOrEqual(entry.frame.height, 44)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(entry.frame), "Entry must not be clipped")
        screenshot(screenshotName)
        if opensForm {
            entry.tap()
            XCTAssertTrue(app.navigationBars["喫煙場所を追加"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.descendants(matching: .any)["report.newPlace.introduction"].exists)
            discardReportDraft()
            XCTAssertTrue(app.navigationBars["喫煙場所を追加"].waitForNonExistence(timeout: 10))
        }
    }

    func testPausedEntryStaysHonestAcrossThreeDetents() {
        launch(extraArguments: ["-uiTestPhotoReport", "paused"])
        let mapEntry = app.buttons["mapReportButton"]
        XCTAssertTrue(mapEntry.waitForExistence(timeout: 90))
        waitForSheet(Self.mediumSheet, "Initial medium sheet")
        let collapsed = ((app.navigationBars["近くの場所"].frame.minY + 60) / app.windows.firstMatch.frame.height)...1
        XCTAssertTrue(mapEntry.label.contains("新規申請の受付停止中"))
        dragSheet(to: 0.98, settlingIn: collapsed, "Collapsed paused sheet")
        settle(mapEntry)
        XCTAssertTrue(app.buttons["showNearbyList"].isHittable)
        XCTAssertTrue(mapEntry.label.contains("新規申請の受付停止中"))
        screenshot("integration-paused-collapsed")
        app.buttons["showNearbyList"].tap()
        waitForSheet(Self.mediumSheet, "Paused medium sheet")
        dragSheet(to: 0.05, settlingIn: Self.largeSheet, "Paused large sheet")
        let bar = app.buttons["sheetReportButton"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        settle(bar)
        XCTAssertTrue(bar.label.contains("新規申請の受付停止中"))
        screenshot("integration-paused-large")
        bar.tap()
        assertIntakePausedAlert()
    }

    func testMapEntryYieldsToEmptySearchAtMediumAndCollapsed() {
        for largeText in [false, true] {
            var arguments = ["-uiTestPhotoReport", "success"]
            if largeText {
                arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            launch(extraArguments: arguments)
            let mapEntry = app.buttons["mapReportButton"]
            XCTAssertTrue(mapEntry.waitForExistence(timeout: 90))
            waitForSheet(Self.mediumSheet, "Initial medium sheet")
            let collapsed = ((app.navigationBars["近くの場所"].frame.minY + 60) / app.windows.firstMatch.frame.height)...1
            func verifySearchReturns(to band: ClosedRange<CGFloat>, state: String) {
                settle(mapEntry)
                destinationSearch.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
                XCTAssertTrue(mapEntry.waitForNonExistence(timeout: 10), "Map entry yields before any query is typed")
                XCTAssertFalse(app.buttons["sheetReportButton"].exists)
                screenshot("integration-map-search-\(state)-\(largeText ? "ax5" : "normal")")
                let endSearch = app.navigationBars["近くの場所"].buttons
                    .matching(NSPredicate(format: "label == 'キャンセル' OR label == '閉じる'")).firstMatch
                XCTAssertTrue(endSearch.waitForExistence(timeout: 5))
                endSearch.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
                waitForSheet(band, "Empty search restores the previous detent")
                XCTAssertTrue(mapEntry.waitForExistence(timeout: 10))
                settle(mapEntry)
            }
            verifySearchReturns(to: Self.mediumSheet, state: "medium")
            dragSheet(to: 0.98, settlingIn: collapsed, "Collapsed sheet")
            XCTAssertTrue(app.buttons["showNearbyList"].isHittable)
            verifySearchReturns(to: collapsed, state: "collapsed")
            XCTAssertTrue(app.buttons["showNearbyList"].isHittable)
        }
    }

}
