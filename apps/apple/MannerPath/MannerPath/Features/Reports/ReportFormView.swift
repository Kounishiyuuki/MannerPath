import MapKit
import SwiftUI

struct ReportFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var model: ReportModel
    let visualCenter: SpotCoordinate?
    /// Places already on the map near the user, for "is it one of these?" before adding a new one (ADR-0013).
    var nearbySpots: [Spot] = []
    /// Opened from a new-report entry while an earlier report still waits for photos: ask before anything changes.
    var opensWithFollowUpChoice = false
    /// The device's current fix, offered in the pin picker only as a starting point the user then checks and confirms.
    var deviceLocation: ReportDeviceLocation = .denied
    var onRequestDeviceLocation: () -> Void = {}

    @State private var observedDate = Date()
    @State private var hasObservedDate = false
    @State private var choosingPin = false
    @State private var confirmingRetry = false
    @State private var showingTerms = false
    @State private var followUpChoiceMade = false
    @State private var confirmingNewReport = false
    @State private var confirmingDiscard = false
    @State private var newPlaceStep: NewPlaceStep = .location
    @State private var showingMoreDetails = false
    @State private var newPlaceCenter: ReportCoordinate?
    /// The step is restored once per presentation: onAppear fires again when a pushed picker pops back.
    @State private var restoredNewPlaceStep = false
    @FocusState private var additionalDetailFocused: Bool
    @FocusState private var placeNameFocused: Bool

    private var isMissing: Bool { model.draft?.type == .missing }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            Form {
                if choosingFollowUp, let followUp = model.photoFollowUp {
                    followUpChoice(followUp)
                }
                Section {
                    if isMissing {
                        NewPlaceStepHeader(step: newPlaceStep)
                    } else if model.draft != nil {
                        Text("This is a proposal for review. Submitting it does not immediately change the listing.")
                    }
                    // Said first, not only beside the hidden submit button: nothing here can be submitted right now.
                    if let unavailableNotice {
                        Label(unavailableNotice, systemImage: "info.circle")
                            .font(.footnote)
                            .accessibilityIdentifier("report-unavailable-notice")
                    }
                    if isMissing, case .available = model.availability, !model.acceptsNewSpotProposals {
                        Label("New smoking places are not being accepted right now.", systemImage: "pause.circle")
                            .font(.footnote)
                            .accessibilityIdentifier("report-new-spot-closed")
                    }
                    if model.usesIdempotentRetry {
                        Text("This saved submission is fixed for retry. To change it, discard this draft and start a separate report.")
                            .font(.footnote)
                    }
                }

                if let draft = model.draft {
                    if isMissing {
                        switch newPlaceStep {
                        case .location: newPlaceLocationStep
                        case .details: newPlaceDetailsStep(draft)
                        case .review: newPlaceReviewStep(draft)
                        }
                    } else {
                        existingPlaceSections(draft)
                        termsAndSubmitSections(draft)
                    }
                }
                // After acceptance the draft is gone; its photos stay here until every one is sent or given up.
                // Also shown right after acceptance, so unsent photos never block a new report until a restart; the
                // explanation is only for a later launch, where the accepted status below is gone.
                if model.draft == nil, !choosingFollowUp, let followUp = model.photoFollowUp {
                    Section("Received report") {
                        if followUp.isExpired() {
                            Text("The time for adding photos to this report has ended.")
                                .accessibilityIdentifier("report-photo-follow-up-expired")
                        } else if model.photos.closedForPhotos {
                            Text("No more photos can be added to this report. The report itself was received.")
                        } else {
                            if case .idle = model.submission {
                                Text("This report was received, but not all of its photos were. Photos are not kept on this device, so choose them again to send them to the same report. The report itself will not be sent again.")
                                    .accessibilityIdentifier("report-photo-follow-up")
                                Text("Until a photo is received, a new place stays out of review for listing.")
                                    .font(.footnote).foregroundStyle(.secondary)
                                // A photo whose answer was lost may already be on the server; only confirmed ones count here.
                                LabeledContent("Photos confirmed as received", value: "\(model.photos.totalUploaded) / \(model.photos.maxAttachments)")
                                Text("A photo sent just before the app closed may already have been received without being confirmed here. It counts toward the limit of 3.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            if photoIntakePaused {
                                Label("Photo intake is paused. This report keeps waiting for photos; try again later.", systemImage: "pause.circle")
                                    // One element: icon and text are read together and found by one identifier.
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("report-photo-intake-paused")
                            }
                            if model.photoFollowUpNotSaved {
                                Label("This report could not be saved for adding photos later. Keep the app open until the photos are sent; if it closes, they cannot be added to this report.", systemImage: "exclamationmark.triangle")
                                    // One element: icon and text are read together and found by one identifier.
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("report-photo-follow-up-not-saved")
                            }
                        }
                        if case .idle = model.submission {
                            LabeledContent("Report reference", value: followUp.reportId)
                                .textSelection(.enabled)
                        }
                        Button(followUp.isExpired() ? "Dismiss" : "Stop adding photos", role: followUp.isExpired() ? nil : .destructive) {
                            model.endPhotoFollowUp()
                            dismiss()
                        }
                        .disabled(model.photos.busy)
                        .accessibilityIdentifier("report.photo.endFollowUp")
                    }
                }
                if model.draft == nil, !choosingFollowUp, model.photos.enabled, !model.photos.photos.isEmpty || model.canResumePhotos {
                    ReportPhotoSection(photos: model.photos)
                }
                Section { status }
            }
            // Opening the optional details brings them into view instead of leaving them below the fold.
            .onChange(of: showingMoreDetails) { _, open in
                if open { withAnimation { scrollProxy.scrollTo("report.moreDetails", anchor: .top) } }
            }
            }
            // A new step starts at its top, not at the previous step's scroll position.
            .id(isMissing ? newPlaceStep.rawValue : 0)
            .safeAreaInset(edge: .top, spacing: 0) {
                if isAccepted {
                    receivedHeading
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(.bar)
                } else if isAmbiguous && !usesScrollableRetryNotice {
                    ambiguousNotice
                        .padding()
                        .background(.bar)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // While typing, the keyboard and its Done button own the bottom of the screen; at the largest text
                // sizes a second bar above the keyboard would leave almost no room for the field being edited.
                if isMissing, newPlaceStep != .review, model.draft != nil, !placeNameFocused, !additionalDetailFocused {
                    newPlaceStepBar
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .interactiveDismissDisabled(model.isBusy)
            .navigationTitle(isAccepted ? "Report received" : isMissing ? "Add a place" : "Report place information")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    // Only the multi-line note needs a toolbar Done: its return key inserts a line break. The one-line
                    // name ends with the keyboard's own Done key (submitLabel), the standard iOS control, which also
                    // works at accessibility sizes where a toolbar Done was observed not to end editing.
                    if additionalDetailFocused {
                        Spacer()
                        Button("Done") { additionalDetailFocused = false }
                            .accessibilityLabel("Finish editing additional detail")
                            .accessibilityIdentifier("report.note.done")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }.disabled(model.photos.enabled && model.isBusy)
                }
                if model.draft != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Discard draft", role: .destructive) {
                            confirmingDiscard = true
                        }
                        .disabled(isSubmitting)
                    }
                }
            }
            .sheet(isPresented: $showingTerms) {
                if let version = termsVersion { ReportTermsSheet(version: version) }
            }
            .sheet(isPresented: $choosingPin) {
                ReportPinPicker(center: visualCenter, initial: model.draft?.proposedLocation,
                                deviceLocation: deviceLocation, onRequestDeviceLocation: onRequestDeviceLocation) { pin in
                    editDraft { $0.proposedLocation = pin.quantized }
                }
            }
            .confirmationDialog("Discard this saved draft?", isPresented: $confirmingDiscard) {
                Button("Discard draft", role: .destructive) {
                    model.cancel()
                    if model.draft == nil { dismiss() }
                }
                .accessibilityIdentifier("report.discard.confirm")
                Button("Keep draft") {}
                    .accessibilityIdentifier("report.discard.cancel")
            } message: {
                Text("The saved draft and in-app photo selections will be discarded. Originals in your photo library and reports already received by MannerPath are not deleted.")
            }
            .confirmationDialog(model.usesIdempotentRetry
                                ? "Retry the same saved submission? A new security check will be performed."
                                : "The report may already have been received. Submitting again may create a duplicate.",
                                isPresented: $confirmingRetry) {
                Button("Submit again") { Task { await model.retryAmbiguous() } }
                    .accessibilityIdentifier("report.retrySaved.confirm")
            }
            .onAppear {
                if !restoredNewPlaceStep {
                    newPlaceStep = initialNewPlaceStep
                    restoredNewPlaceStep = true
                }
                if let value = model.draft?.observedOn,
                   let parsed = Self.dayFormatter.date(from: value) {
                    observedDate = parsed
                    hasObservedDate = true
                }
            }
        }
    }

    private var isSubmitting: Bool { model.isBusy }

    private var choosingFollowUp: Bool {
        opensWithFollowUpChoice && !followUpChoiceMade && model.draft == nil && model.hasPendingPhotoFollowUp
    }

    /// Nothing changes until the user picks; closing the form keeps the follow-up. Ending it never deletes the
    /// received report, only the chance to add photos to it.
    private func followUpChoice(_ followUp: ReportPhotoFollowUp) -> some View {
        Section {
            Text("A previous report is still here")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report.followUp.choiceTitle")
            Text("It was received, but not all of its photos have been confirmed. Choose what to do next.")
            LabeledContent("Report reference", value: followUp.reportId)
            if confirmingNewReport {
                Text("Adding photos to the previous report will end. The previous report itself stays received and is not deleted.")
                    .accessibilityIdentifier("report.followUp.newReportNotice")
                Button("End adding photos and report a new place", role: .destructive) {
                    model.endPhotoFollowUp()
                    model.startNewSpot(pin: nil)
                }
                .disabled(model.photos.busy)
                .accessibilityIdentifier("report.followUp.confirmNewReport")
                Button("Back") { confirmingNewReport = false }
                    .accessibilityIdentifier("report.followUp.back")
            } else {
                Button("Add photos to the previous report") { followUpChoiceMade = true }
                    .accessibilityIdentifier("report.followUp.resume")
                Button("Report a new smoking place") { confirmingNewReport = true }
                    .accessibilityIdentifier("report.followUp.newReport")
            }
        }
    }

    private var photoIntakePaused: Bool {
        if case .available(let limits) = model.availability { return !limits.acceptsPhotoEvidence }
        return false
    }

    private var newSpotNeedsPhotos: Bool {
        isMissing && !model.acceptsNewSpotProposals
    }

    /// Photo steps only while photo evidence is active (v1.1); v1.0 builds never offer them.
    private var asksForPhotos: Bool { model.photos.enabled && model.acceptsPhotoEvidence }

    private var unavailableNotice: String? {
        switch model.availability {
        case .available: nil
        case .attestationUnsupported: String(localized: "Secure reporting isn't supported on this device. Your draft remains saved.")
        default: String(localized: "Submission is unavailable until reporting availability can be confirmed. Your draft remains saved.")
        }
    }

    private var acceptsFindings: Bool {
        if case .available(let limits) = model.availability { return limits.acceptsExistingSpotFindings }
        return false
    }

    /// The version this deployment records consent to; nil for a deployment that predates report terms.
    private var termsVersion: String? {
        if case .available(let limits) = model.availability { return limits.termsVersion }
        return nil
    }

    private var termsAccepted: Bool {
        guard let termsVersion else { return true }
        return model.draft?.acceptedTermsVersion == termsVersion
    }

    private var isAccepted: Bool {
        if case .accepted = model.submission { return true }
        return false
    }

    private var isAmbiguous: Bool {
        if case .ambiguous = model.submission { return true }
        return false
    }

    private var usesScrollableRetryNotice: Bool { isAmbiguous && dynamicTypeSize.isAccessibilitySize }

    // At accessibility sizes this panel belongs to the Form: a fixed multiline notice otherwise leaves very
    // little room for reviewing the saved inputs. The retry still uses the same model gate and confirmation.
    private var ambiguousNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Delivery could not be confirmed. Review the saved submission. It has not been retried automatically.",
                  systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .accessibilityElement(children: .combine)
            if case .available = model.availability, model.canRetryAmbiguous {
                Button {
                    confirmingRetry = true
                } label: {
                    Text(model.usesIdempotentRetry ? String(localized: "Retry saved submission") : String(localized: "Submit again despite possible duplicate"))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("report.retrySaved")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var status: some View {
        switch model.submission {
        case .idle:
            EmptyView()
        case .preparingSecureSubmission:
            ProgressView("Preparing secure submission…")
        case .submitting:
            ProgressView("Submitting…")
        case .authorizationFailed(let message):
            Text(message)
        case .accepted(let receipt):
            VStack(alignment: .leading, spacing: 8) {
                if model.photos.photos.isEmpty || model.photos.allUploaded {
                    Text("Thanks for your report. It may be reflected after review; the listing has not changed yet.")
                    Text("Reports are not listed automatically. The MannerPath team reviews each one and decides whether to list it.")
                        .accessibilityIdentifier("report.noListingGuarantee")
                } else if model.photos.busy {
                    Text("The report was received. Sending photos…")
                    Text("Until a photo is received, a new place stays out of review for listing.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    let unsent = model.photos.photos.count - model.photos.uploadedCount
                    Text("The report was received, but \(unsent) of \(model.photos.photos.count) photos are not confirmed as received. The report will not be sent again.")
                        .accessibilityIdentifier("report-photos-unsent")
                    if model.photos.canRetry {
                        Text("Retry only the unsent photos. Do not submit a new report for the same place.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Report reference", value: receipt.reportId)
                    .textSelection(.enabled)
                if let cleanupError = model.cleanupError {
                    Label(cleanupError, systemImage: "exclamationmark.triangle")
                        .accessibilityIdentifier("report-cleanup-error")
                }
            }
        case .rejected(let message):
            Text("\(message) You can correct it and submit again.")
        case .rateLimited:
            if let seconds = model.retryAfterSecondsRemaining {
                if seconds == 1 {
                    Text("Too many reports. Try again in about 1 second.")
                } else {
                    Text("Too many reports. Try again in about \(seconds) seconds.")
                }
            } else {
                Text("Too many reports. Please try again later.")
            }
        case .ambiguous:
            Text(model.usesIdempotentRetry
                 ? "Delivery could not be confirmed. The same saved submission can be retried when reporting is available."
                 : model.canRetryAmbiguous
                 ? "Delivery could not be confirmed. The report may already have been received. Submitting again could create a duplicate."
                 : "A previous delivery could not be resolved after the app restarted. This saved draft cannot be submitted again; discard it when you are ready.")
        case .idempotencyConflict:
            Text("This saved submission conflicts with an earlier submission. It cannot be sent again. Review or discard the draft; no new report was created by this attempt.")
        case .idempotencyRetired:
            Text("This earlier submission has already been handled and its receipt has expired. The draft will not be sent again.")
            if let cleanupError = model.cleanupError { Text(cleanupError) }
        case .attestationOwnerChanged:
            Text("This device's security key has changed. The saved submission cannot be retried safely. Review or discard the draft; its earlier delivery remains unconfirmed.")
        case .failed(let message):
            Text(message)
        }
    }

    // Keep the report receipt visible even when several photo previews fill the form.
    private var receivedHeading: some View {
        Label(model.photos.photos.isEmpty || model.photos.allUploaded
              ? "Received — awaiting review" : "Report received — photos still pending",
              systemImage: "checkmark.circle")
            .font(.headline)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(model.photos.photos.isEmpty || model.photos.allUploaded
                                     ? "report.pendingReview" : "report.pendingPhotos")
    }

    private func editDraft(_ edit: (inout ReportDraft) -> Void) {
        guard var draft = model.draft else { return }
        edit(&draft)
        model.saveDraft(draft)
    }

    private func reportSubject(_ draft: ReportDraft) -> String {
        guard draft.spotId != nil else { return String(localized: "A place missing from the map") }
        guard let name = draft.subjectName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return String(localized: "Previously selected place (name unavailable)")
        }
        return name
    }

    private static var dayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }

    private static func dayString(_ date: Date) -> String { dayFormatter.string(from: date) }
}

// MARK: - New place: three steps (location → details → review and send)

/// The add-a-place flow. Each step validates what it owns; the server re-checks everything on submit.
enum NewPlaceStep: Int, CaseIterable {
    case location = 1, details, review

    var title: LocalizedStringResource {
        switch self {
        case .location: "Choose the location"
        case .details: "Smoking place details"
        case .review: "Review and send"
        }
    }
}

private struct NewPlaceStepHeader: View {
    let step: NewPlaceStep

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Step \(step.rawValue) of \(NewPlaceStep.allCases.count)")
                .font(.footnote).foregroundStyle(.secondary)
            Text(step.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report.newPlace.introduction")
    }
}

extension ReportFormView {
    /// Where a reopened draft resumes: a locked or sent submission goes straight to its status on the review step.
    fileprivate var initialNewPlaceStep: NewPlaceStep {
        guard let draft = model.draft, draft.type == .missing else { return .location }
        if draft.pendingSubmission != nil || model.submission != .idle { return .review }
        if draft.proposedLocation == nil { return .location }
        return newPlaceDetailsComplete(draft) ? .review : .details
    }

    fileprivate func newPlaceDetailsComplete(_ draft: ReportDraft) -> Bool {
        guard let claim = draft.claim else { return false }
        return claim.spotType != "unknown" && claim.hasPlaceName
    }

    /// Step 1: move the map under the fixed centre pin. Places already listed near the pin are shown right here.
    @ViewBuilder
    fileprivate var newPlaceLocationStep: some View {
        Section {
            CenterPinMap(start: model.draft?.proposedLocation, fallback: visualCenter, deviceLocation: deviceLocation,
                         onRequestDeviceLocation: onRequestDeviceLocation, center: $newPlaceCenter)
                .listRowInsets(EdgeInsets())
                .disabled(!model.canEditDraft)
        } footer: {
            Text("Move the map so the pin points at the smoking place itself, not only the building.")
        }
        Section {
            if let pin = newPlaceCenter {
                let candidates = DuplicateCandidates.near(pin, in: nearbySpots)
                if candidates.isEmpty {
                    Label("No listed place within \(Int(DuplicateCandidates.radiusMeters)) m of the pin.", systemImage: "checkmark.circle")
                        .font(.footnote)
                        .accessibilityIdentifier("report.duplicates.noMatch")
                } else {
                    ForEach(candidates, id: \.spot.id) { candidate in
                        Button {
                            model.confirmExistingInstead(spotId: candidate.spot.id, subjectName: SpotPresentation.name(candidate.spot))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(SpotPresentation.name(candidate.spot))
                                Text("About \(Int(candidate.distanceMeters.rounded())) m away · tap if this is the place")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44, alignment: .leading)
                        }
                        .disabled(!model.canEditDraft)
                    }
                }
            }
        } header: {
            Text("Already listed nearby?")
        } footer: {
            Text("Based on map data saved on this device; a reviewer checks again.")
        }
    }

    /// Step 2: the two required answers first, everything optional folded below.
    @ViewBuilder
    fileprivate func newPlaceDetailsStep(_ draft: ReportDraft) -> some View {
        let claim = Binding(
            get: { model.draft?.claim ?? ReportClaim() },
            set: { value in editDraft { $0.claim = value } }
        )
        Section {
            TextField("Example: Smoking area at the east exit", text: Binding(
                get: { claim.wrappedValue.hostName ?? "" },
                set: { claim.wrappedValue.hostName = $0.isEmpty ? nil : ReportClaim.clipped($0, toUTF16: ReportClaim.hostNameMaxLength) }
            ))
            .focused($placeNameFocused)
            .submitLabel(.done)
            .onSubmit { placeNameFocused = false }
            .textInputAutocapitalization(.words)
            .accessibilityLabel("Place name (required)")
            .accessibilityIdentifier("report.claim.name")
        } header: {
            RequiredHeader(title: "Place name")
        } footer: {
            Text("A shop or facility name, or a description that identifies it if there is no official name. MannerPath sets the listed name.")
        }
        Section {
            Picker("Kind of smoking place", selection: claim.spotType) {
                Text("Choose").tag("unknown")
                ForEach(SpotKindOption.all, id: \.value) { option in Text(option.title).tag(option.value) }
            }
            .pickerStyle(.navigationLink)
            .onChange(of: claim.wrappedValue.spotType) { _, type in if type == "unknown" { claim.wrappedValue.spotSubtype = nil } }
            .accessibilityIdentifier("report.claim.type")
        } header: {
            RequiredHeader(title: "Kind")
        } footer: {
            Text("What you saw that allows smoking. A convenience store or café by itself is not a smoking place.")
        }
        if asksForPhotos {
            ReportPhotoSection(photos: model.photos, required: false)
                .disabled(isSubmitting)
        }
        Section {
            DisclosureGroup(isExpanded: $showingMoreDetails) {
                NewSpotOptionalFields(claim: claim)
                observedDayFields
                noteField(draft)
            } label: {
                Text("More details (optional)")
                    .frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("report.claim.more")
        } footer: {
            Text("Leave anything you are not sure about as Not stated.")
        }
        .id("report.moreDetails")
        .disabled(!model.canEditDraft)
    }

    /// Step 3: what will be sent, the terms, and the send button.
    @ViewBuilder
    fileprivate func newPlaceReviewStep(_ draft: ReportDraft) -> some View {
        Section {
            LabeledContent("Place name", value: draft.claim?.hostName ?? "")
            LabeledContent("Kind", value: SpotKindOption.title(for: draft.claim?.spotType))
            LabeledContent("Location", value: draft.proposedLocation == nil ? String(localized: "Not set") : String(localized: "Pin set"))
            if let note = draft.note {
                // Shown as sent: a frozen retry is reviewed here, not edited.
                LabeledContent("Note", value: note)
                    .accessibilityIdentifier("report.review.note")
            }
            if asksForPhotos {
                LabeledContent("Photos chosen", value: "\(model.photos.photos.count) / 3")
            }
            if model.canEditDraft, !isAccepted {
                // One row at standard sizes; stacked when the text is too large to fit side by side.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Button("Edit location") { newPlaceStep = .location }
                        Spacer()
                        Button("Edit details") { newPlaceStep = .details }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Button("Edit location") { newPlaceStep = .location }
                        Button("Edit details") { newPlaceStep = .details }
                    }
                }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
            }
        } header: {
            Text("You are sending")
                .accessibilityIdentifier("report.review.summary")
        } footer: {
            // Shown where the report is reviewed and sent, beside the terms it refers to.
            Text("Names and free-text hours are for review and are subject to minimization based on 90 days after receipt. See the terms and privacy policy for processing and separately retained records.")
        }
        // A locked retry sends a fixed payload: its optional answers stay visible, read-only, before it is sent again.
        if !model.canEditDraft, let saved = draft.claim {
            Section {
                NewSpotOptionalFields(claim: .constant(saved))
                if let day = draft.observedOn {
                    LabeledContent("Day you saw it", value: day)
                }
            } header: {
                Text("More details (optional)")
            }
            .disabled(true)
            .accessibilityIdentifier("report.review.optional")
        }
        // A saved submission whose photos were lost to a restart is frozen (no edit buttons), but its photos must be
        // chosen again before the retry: offer the picker here without unlocking the report itself.
        if asksForPhotos, model.ambiguousRetryNeedsPhotos {
            ReportPhotoSection(photos: model.photos, required: false)
                .disabled(isSubmitting)
        }
        termsAndSubmitSections(draft)
    }

    /// Back / Next for steps 1 and 2. Next is enabled only when the step's required answers are present.
    fileprivate var newPlaceStepBar: some View {
        HStack(spacing: 12) {
            if newPlaceStep != .location {
                Button("Back") { newPlaceStep = NewPlaceStep(rawValue: newPlaceStep.rawValue - 1) ?? .location }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("report.step.back")
            }
            Button {
                advanceNewPlaceStep()
            } label: {
                Text(newPlaceStep == .location ? "Use this location" : "Next")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canAdvanceNewPlaceStep)
            .accessibilityIdentifier(newPlaceStep == .location ? "report.pin.confirm" : "report.step.next")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    fileprivate var canAdvanceNewPlaceStep: Bool {
        guard let draft = model.draft else { return false }
        switch newPlaceStep {
        case .location: return model.canEditDraft ? newPlaceCenter?.quantized.isInServiceArea == true : draft.proposedLocation != nil
        case .details: return newPlaceDetailsComplete(draft)
        case .review: return false
        }
    }

    fileprivate func advanceNewPlaceStep() {
        switch newPlaceStep {
        case .location:
            if model.canEditDraft, let pin = newPlaceCenter { editDraft { $0.proposedLocation = pin.quantized } }
            newPlaceStep = .details
        case .details:
            placeNameFocused = false
            newPlaceStep = .review
        case .review:
            break
        }
    }

    // MARK: - Existing place

    @ViewBuilder
    fileprivate func existingPlaceSections(_ draft: ReportDraft) -> some View {
        Section("Report subject") {
            Text(reportSubject(draft))
                .font(.footnote)
        }
        Section("What needs review?") {
            Picker("Report type", selection: Binding(
                get: { draft.type },
                set: { type in
                    var edited = draft
                    edited.type = type
                    if type != .moved { edited.proposedLocation = nil }
                    edited.correction = nil
                    model.saveDraft(edited)
                }
            )) {
                ForEach(ReportType.corrections(acceptsFindings: acceptsFindings) + [.exists], id: \.self) { type in
                    Text(type.title).tag(type)
                }
            }
            .disabled(!model.canEditDraft)
        }
        if draft.type == .moved {
            Section("Proposed place") {
                Button(draft.proposedLocation == nil ? "Choose a map pin" : "Change proposed pin") {
                    choosingPin = true
                }
                .disabled(!model.canEditDraft)
                .frame(minHeight: 44)
                .accessibilityIdentifier("report.pin.choose")
                if draft.proposedLocation != nil {
                    Label("Proposed map pin selected", systemImage: "mappin.and.ellipse")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        if acceptsFindings, let kind = CorrectionKind(draft.type) {
            CorrectionSection(kind: kind, correction: Binding(
                get: { model.draft?.correction ?? ReportCorrection() },
                set: { value in editDraft { $0.correction = value.isEmpty ? nil : value } }
            ))
            .disabled(!model.canEditDraft)
        }
        Section("More details (optional)") {
            observedDayFields
            noteField(draft)
        }
        .disabled(!model.canEditDraft)
        // Photos are offered only while the deployment accepts them. Chosen before consent and submit, which they gate.
        if asksForPhotos {
            ReportPhotoSection(photos: model.photos)
                .disabled(isSubmitting)
        }
    }

    // MARK: - Shared

    @ViewBuilder
    fileprivate var observedDayFields: some View {
        Toggle("Add the day you saw it", isOn: $hasObservedDate)
            .onChange(of: hasObservedDate) { _, enabled in
                editDraft { $0.observedOn = enabled ? Self.dayString(observedDate) : nil }
            }
        if hasObservedDate {
            DatePicker("Day", selection: $observedDate, in: ...Date(), displayedComponents: .date)
                .onChange(of: observedDate) { _, day in
                    editDraft { $0.observedOn = Self.dayString(day) }
                }
        }
    }

    @ViewBuilder
    fileprivate func noteField(_ draft: ReportDraft) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Note").font(.subheadline)
            TextEditor(text: Binding(
                get: { model.draft?.note ?? "" },
                set: { value in editDraft { $0.note = value.isEmpty ? nil : value } }
            ))
            .focused($additionalDetailFocused)
            .frame(minHeight: 88)
            .accessibilityLabel("Additional report detail")
            if case .available(let limits) = model.availability {
                Text("\(draft.note?.utf16.count ?? 0) / \(limits.noteMaxLength)")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityLabel("\(draft.note?.utf16.count ?? 0) of \(limits.noteMaxLength) characters used")
            }
        }
    }

    @ViewBuilder
    fileprivate func termsAndSubmitSections(_ draft: ReportDraft) -> some View {
        if let version = termsVersion {
            Section {
                Button("Read the report terms") { showingTerms = true }
                    .frame(minHeight: 44)
                Toggle("I agree to the report terms", isOn: Binding(
                    get: { draft.acceptedTermsVersion == version },
                    set: { model.setTermsAccepted($0) }
                ))
                .disabled(!model.canEditDraft)
            } header: {
                RequiredHeader(title: "Terms")
            } footer: {
                Text("Terms version \(version)")
            }
        }
        Section {
            if usesScrollableRetryNotice { ambiguousNotice }
            if case .available = model.availability {
                if let message = model.submissionReadinessMessage, !isAmbiguous {
                    Label(message, systemImage: "info.circle")
                        .font(.footnote)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("report.readiness")
                }
                if !usesScrollableRetryNotice {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Button {
                            Task { await model.submit() }
                        } label: {
                            Text("Submit for review").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSubmitting || isAccepted || isAmbiguous || model.isTerminalReceipt || !termsAccepted ||
                                  newSpotNeedsPhotos || model.submissionReadinessMessage != nil ||
                                  (model.retryAfterSecondsRemaining ?? 0) > 0)
                        .accessibilityIdentifier("report.submit")
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                if isAmbiguous && model.ambiguousRetryNeedsPhotos {
                    Text("Photos are not kept on this device. Choose the photos again to retry this saved submission.")
                        .font(.footnote)
                        .accessibilityIdentifier("report-retry-needs-photos")
                }
            } else if case .attestationUnsupported = model.availability {
                Text("Secure reporting isn't supported on this device. Your draft remains saved.")
                    .font(.footnote)
            } else {
                Text("Submission is unavailable until reporting availability can be confirmed. Your draft remains saved.")
                    .font(.footnote)
            }
        } footer: {
            Text("Reviewed before anything is listed. Names and notes are not published as entered.")
        }
    }
}

/// "Required" / "Optional" said in words beside the header, not by colour alone.
private struct RequiredHeader: View {
    let title: LocalizedStringResource

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Text("Required")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.secondary.opacity(0.15)))
        }
        .accessibilityElement(children: .combine)
    }
}

/// The new-place kinds a reporter can choose (wire values from services/api/src/reports/dto.ts NewSpotClaim).
private enum SpotKindOption {
    static let all: [(value: String, title: LocalizedStringResource)] = [
        ("ashtray", "Ashtray"),
        ("designatedOutdoorArea", "Designated outdoor area"),
        ("publicSmokingRoom", "Public smoking room"),
        ("facilitySmokingRoom", "Smoking room in a facility"),
        ("smokingPermittedVenue", "Smoking permitted inside a shop or café"),
    ]

    static func title(for value: String?) -> String {
        guard let option = all.first(where: { $0.value == value }) else { return String(localized: "Not chosen") }
        return String(localized: option.title)
    }
}

/// The optional half of the ADR-0012 claim. Everything defaults to "not stated"; nothing is inferred from the host.
private struct NewSpotOptionalFields: View {
    @Binding var claim: ReportClaim

    var body: some View {
        if claim.spotType != "unknown" {
            Picker("More specific", selection: $claim.spotSubtype) {
                Text("Not stated").tag(String?.none)
                Text("Smoking corner").tag(String?.some("smokingCorner"))
                Text("Tobacco shop smoking space").tag(String?.some("tobaccoShopSmokingSpace"))
            }
        }
        Picker("Who can use it", selection: $claim.accessType) {
            Text("Not stated").tag(String?.none)
            Text("Anyone").tag(String?.some("public"))
            Text("Customers only").tag(String?.some("customerOnly"))
            Text("Facility users only").tag(String?.some("facilityOnly"))
        }
        .onChange(of: claim.accessType) { _, access in if access != "facilityOnly" { claim.accessDetail = nil } }
        if claim.accessType == "facilityOnly" {
            Toggle("Ticket holders only", isOn: Binding(
                get: { claim.accessDetail == "ticketedUsersOnly" },
                set: { claim.accessDetail = $0 ? "ticketedUsersOnly" : nil }
            ))
        }
        Picker("Where is it", selection: $claim.hostType) {
            Text("Not stated").tag(String?.none)
            Text("Convenience store").tag(String?.some("convenienceStore"))
            Text("Tobacco shop").tag(String?.some("tobaccoShop"))
            Text("Restaurant or café").tag(String?.some("restaurantOrCafe"))
            Text("Station").tag(String?.some("station"))
            Text("Airport").tag(String?.some("airport"))
            Text("Commercial building").tag(String?.some("commercialBuilding"))
            Text("Public facility").tag(String?.some("municipality"))
            Text("Other").tag(String?.some("other"))
        }
        Picker("Indoor or outdoor", selection: $claim.environment) {
            Text("Not stated").tag(String?.none)
            Text("Outdoor").tag(String?.some("outdoor"))
            Text("Covered").tag(String?.some("covered"))
            Text("Indoor").tag(String?.some("indoor"))
        }
        Picker("Paper cigarettes", selection: $claim.supportsPaper) {
            Text("Not stated").tag(String?.none)
            Text("Allowed").tag(String?.some("yes"))
            Text("Not allowed").tag(String?.some("no"))
        }
        Picker("Heated tobacco", selection: $claim.supportsHeated) {
            Text("Not stated").tag(String?.none)
            Text("Allowed").tag(String?.some("yes"))
            Text("Not allowed").tag(String?.some("no"))
        }
        TextField("Opening hours, if you know them", text: Binding(
            get: { claim.hoursNote ?? "" },
            set: { claim.hoursNote = $0.isEmpty ? nil : ReportClaim.clipped($0, toUTF16: ReportClaim.hoursNoteMaxLength) }
        ))
    }
}

/// A map under a fixed centre pin: the pin is wherever the map's centre is. No coordinate fields; VoiceOver users get
/// nudge actions instead. The device location only recentres the map, it is never chosen for the user.
struct CenterPinMap: View {
    let start: ReportCoordinate?
    let fallback: SpotCoordinate?
    let deviceLocation: ReportDeviceLocation
    let onRequestDeviceLocation: () -> Void
    @Binding var center: ReportCoordinate?

    @State private var position: MapCameraPosition = .automatic
    @State private var span = 0.004

    var body: some View {
        VStack(spacing: 0) {
            Map(position: $position)
                // Continuous: a tap while the map is still coasting must confirm the point under the visible pin.
                .onMapCameraChange(frequency: .continuous) { context in
                    center = ReportCoordinate(latitude: context.region.center.latitude,
                                              longitude: context.region.center.longitude)
                    span = context.region.span.latitudeDelta
                }
                .overlay {
                    // A dot marks the exact centre; the pin head stands above it. MannerPath Yellow marks the one
                    // selected thing on screen, outlined so it reads on light and dark map styles alike.
                    ZStack {
                        Circle()
                            .fill(.black.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 40))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color("MannerPathYellow"))
                            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                            .offset(y: -24)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .frame(height: 300)
                .accessibilityElement()
                .accessibilityLabel("Map with the proposed pin at its centre")
                // The pin's position is announced and updates as it moves, so it can be checked before confirming.
                .accessibilityValue(center.map {
                    String(localized: "Latitude \($0.latitude.formatted(.number.precision(.fractionLength(5)))), longitude \($0.longitude.formatted(.number.precision(.fractionLength(5))))")
                } ?? "")
                .accessibilityHint("Pan the map, or use the actions to move the pin about 10 metres.")
                .accessibilityActions {
                    Button("Move pin north") { nudge(north: 1, east: 0) }
                    Button("Move pin south") { nudge(north: -1, east: 0) }
                    Button("Move pin east") { nudge(north: 0, east: 1) }
                    Button("Move pin west") { nudge(north: 0, east: -1) }
                }
                .accessibilityIdentifier("report.pin.map")
            currentLocationRow
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .onAppear {
            let latitude = start?.latitude ?? fallback?.latitude ?? 35.68
            let longitude = start?.longitude ?? fallback?.longitude ?? 139.76
            move(to: ReportCoordinate(latitude: latitude, longitude: longitude), span: 0.004)
        }
    }

    @ViewBuilder
    private var currentLocationRow: some View {
        switch deviceLocation {
        case let .available(coordinate, accuracy, approximate):
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    move(to: coordinate, span: 0.002)
                } label: {
                    Label("Move to my location", systemImage: "location.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("report.pin.useCurrentLocation")
                // Accuracy is always stated: the fix only recentres the map; the user still checks and moves the pin.
                Text("Current location accuracy: about \(Int(accuracy.rounded())) m. Check the pin on the map and move it to the smoking place before confirming.")
                    .font(.footnote)
                    .accessibilityIdentifier("report.pin.currentLocationAccuracy")
                if approximate || accuracy > 100 {
                    Label("Your location is approximate. Choose the place on the map instead.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                }
            }
        case .locating:
            ProgressView("Finding your location…")
                .font(.footnote)
                .frame(minHeight: 44)
        case .canRequest:
            Button {
                onRequestDeviceLocation()
            } label: {
                Label("Find my location", systemImage: "location")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("report.pin.requestLocation")
        case .denied:
            Text("Location is off. Move the map to the place.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .accessibilityIdentifier("report.pin.locationUnavailable")
        }
    }

    /// About 10 m per action: 0.00009° latitude; longitude scaled by latitude.
    private func nudge(north: Double, east: Double) {
        guard let current = center else { return }
        let metres = 10.0
        let dLat = north * metres / 111_320
        let dLon = east * metres / (111_320 * max(cos(current.latitude * .pi / 180), 0.01))
        move(to: ReportCoordinate(latitude: current.latitude + dLat, longitude: current.longitude + dLon), span: nil)
    }

    private func move(to coordinate: ReportCoordinate, span: Double?) {
        let delta = span ?? self.span
        position = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            span: MKCoordinateSpan(latitudeDelta: delta, longitudeDelta: delta)
        ))
        center = coordinate
    }
}

/// What the pin picker can offer as the device's location. Never chosen for the user: a tap places it as the
/// candidate pin, which is then checked, moved if needed and confirmed like any other pin.
enum ReportDeviceLocation: Equatable {
    case available(ReportCoordinate, accuracyMeters: Double, approximate: Bool)
    case locating
    /// Not asked yet, or only an old fix: asking may show the When In Use prompt.
    case canRequest
    case denied
}

/// The moved-place pin: the same centre-pin map as adding a place, confirmed before returning.
private struct ReportPinPicker: View {
    @Environment(\.dismiss) private var dismiss
    let center: SpotCoordinate?
    let initial: ReportCoordinate?
    let deviceLocation: ReportDeviceLocation
    let onRequestDeviceLocation: () -> Void
    let onConfirm: (ReportCoordinate) -> Void

    @State private var candidate: ReportCoordinate?

    var body: some View {
        NavigationStack {
            ScrollView {
                CenterPinMap(start: initial, fallback: center, deviceLocation: deviceLocation,
                             onRequestDeviceLocation: onRequestDeviceLocation, center: $candidate)
                Text("Move the map so the pin points at where the smoking place is now.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    if let candidate { onConfirm(candidate.quantized) }
                    dismiss()
                } label: {
                    Text("Use this location").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(candidate?.quantized.isInServiceArea != true)
                .padding()
                .background(.bar)
                .accessibilityIdentifier("report.pin.confirm")
            }
            .navigationTitle("Choose proposed pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}

/// Which correction claim a report type carries (docs/API.md `claim` on existing-spot reports).
private enum CorrectionKind {
    case type, access, tobacco

    init?(_ type: ReportType) {
        switch type {
        case .typeChanged: self = .type
        case .accessChanged: self = .access
        case .tobaccoTypeChanged: self = .tobacco
        default: return nil
        }
    }
}

private extension ReportCorrection {
    var isEmpty: Bool { self == ReportCorrection() }
}

/// ADR-0013: what the user saw instead. Optional; "Not stated" sends no claim.
private struct CorrectionSection: View {
    let kind: CorrectionKind
    @Binding var correction: ReportCorrection

    var body: some View {
        Section {
            switch kind {
            case .type:
                Picker("What it actually is", selection: $correction.spotType) {
                    Text("Not stated").tag(String?.none)
                    Text("Ashtray").tag(String?.some("ashtray"))
                    Text("Designated outdoor area").tag(String?.some("designatedOutdoorArea"))
                    Text("Public smoking room").tag(String?.some("publicSmokingRoom"))
                    Text("Smoking room in a facility").tag(String?.some("facilitySmokingRoom"))
                    Text("Smoking permitted inside a shop or café").tag(String?.some("smokingPermittedVenue"))
                }
                .onChange(of: correction.spotType) { _, type in if type == nil { correction.spotSubtype = nil } }
            case .access:
                Picker("Who can actually use it", selection: $correction.accessType) {
                    Text("Not stated").tag(String?.none)
                    Text("Anyone").tag(String?.some("public"))
                    Text("Customers only").tag(String?.some("customerOnly"))
                    Text("Facility users only").tag(String?.some("facilityOnly"))
                }
                .onChange(of: correction.accessType) { _, access in if access != "facilityOnly" { correction.accessDetail = nil } }
                if correction.accessType == "facilityOnly" {
                    Toggle("Ticket holders only", isOn: Binding(
                        get: { correction.accessDetail == "ticketedUsersOnly" },
                        set: { correction.accessDetail = $0 ? "ticketedUsersOnly" : nil }
                    ))
                }
            case .tobacco:
                Picker("Paper cigarettes", selection: $correction.supportsPaper) {
                    Text("Not stated").tag(String?.none)
                    Text("Allowed").tag(String?.some("yes"))
                    Text("Not allowed").tag(String?.some("no"))
                }
                Picker("Heated tobacco", selection: $correction.supportsHeated) {
                    Text("Not stated").tag(String?.none)
                    Text("Allowed").tag(String?.some("yes"))
                    Text("Not allowed").tag(String?.some("no"))
                }
            }
        } header: {
            Text("What did you see? (optional)")
        } footer: {
            Text("A reviewer compares this with other reports and sources. One report never changes the listing by itself.")
        }
    }
}
