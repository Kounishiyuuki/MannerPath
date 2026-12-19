import MapKit
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("eligibilityNoticeAccepted") private var eligibilityNoticeAccepted = false
    @State private var model = NearbyComposition.makeModel()
    @State private var reportModel = ReportComposition.makeModel()
    /// Off in v1.0 Release (ReportFeature): every report entry, section and availability check below is left out.
    private let reportsEnabled = ReportFeature.isEnabled
    @State private var showingReport = false
    @State private var showingQuickConfirm = false
    @State private var showingIntakePaused = false
    /// The report form opened from a new-report entry while an earlier report still waits for photos: it first asks
    /// whether to add photos to that report or to report a new place.
    @State private var reportOpensWithFollowUpChoice = false
    @AppStorage("nearbyConfirmationTasksHidden") private var nearbyTasksHidden = false
    @State private var path: [String] = []
    @State private var mapRegion: MKCoordinateRegion?
    @State private var mapRegionRequest = 0
    @State private var mapPositionedByUser = false
    @State private var selectedSnapshot: DetailSelection?
    @State private var filters = WatchPreferenceStore.filters(from: WatchPreferenceStore.load())
    @State private var destinationQuery = ""
    @State private var showingEligibility = false
    @State private var showingFilters = false
    @State private var showingNearbySheet = false
    @State private var sheetDetent: PresentationDetent = .medium
    @State private var selectedSpotID: String?
    /// Bumped on every pin selection, including a re-tap of the selected pin, so the sheet scrolls back to the summary
    /// even when the selection itself does not change (#208 review).
    @State private var summaryScrollRequest = 0
    @FocusState private var searchFocused: Bool
    /// Whether system search is active. Unlike focus, reported reliably for the drawer field, also from collapsed.
    /// iOS lifts the sheet above the keyboard by itself and restores the reader's detent afterwards; forcing `.large`
    /// here left the screen at full height while the selection said collapsed.
    @State private var searchPresented = false

    private static let summaryAnchor = "nearbySheetSummaryAnchor"
    private static let destinationListAnchor = "nearbyDestinationListAnchor"
    private static let searchResultsAnchor = "nearbySearchResultsAnchor"

    // docs/DESIGN.md §5.1–5.5: the map fills the screen and Nearby lives in a standard, non-dismissable sheet over it.
    // The sheet holds its own NavigationStack, so details and every other sheet are presented from inside it.
    var body: some View {
        GeometryReader { proxy in
            nearbyMap(bottomInset: mapBottomInset(screenHeight: proxy.size.height))
        }
        .ignoresSafeArea()
        // Top trailing: the search field lives in the sheet, the compass sits top leading (ClusteredSpotMap), and the
        // sheet covers the bottom half. At the large detent the sheet covers it, so it leaves the accessibility tree and
        // the sheet's bottom bar takes over; while searching, a row under the results does. VoiceOver never meets two.
        // Shown even while intake is paused, so the feature can be found; tapping it then explains the pause.
        .overlay(alignment: .topTrailing) {
            if reportsEnabled, sheetDetent != .large, !searchPresented, !searchFocused, !isShowingSearchResults {
                mapReportButton.padding(.trailing, 16).padding(.top, 8)
            }
        }
        .sheet(isPresented: $showingNearbySheet) {
            nearbySheet
        }
        .onOpenURL { url in
            guard let parsed = NearbyGlance.spotID(from: url) else { return }
            if model.destination != nil { selectDestination(nil) }
            path = []
            if let id = parsed { path.append(id) }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active && eligibilityNoticeAccepted { activateNearby() }
        }
        .fullScreenCover(isPresented: $showingEligibility, onDismiss: { showingNearbySheet = eligibilityNoticeAccepted }) {
            EligibilityNoticeView {
                eligibilityNoticeAccepted = true
                showingEligibility = false
                if scenePhase == .active { activateNearby() }
            }
        }
        .task {
            if eligibilityNoticeAccepted { showingNearbySheet = true } else { showingEligibility = true }
        }
        .onChange(of: mapCenter, initial: true) { _, _ in
            if !mapPositionedByUser { recenterMap() }
        }
        .onChange(of: resultCoordinates) { _, _ in
            if !mapPositionedByUser { recenterMap() }
        }
        .onChange(of: model.destination) { _, _ in
            recenterMap()
        }
        .onChange(of: filters) { _, updated in
            model.setFilters(updated)
            PhoneWatchSync.shared.publish(preferences: WatchPreferenceStore.save(updated))
        }
    }

    private var nearbySheet: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                List {
                    // While a destination search runs or has answers, its results lead the sheet, under the field.
                    if isShowingSearchResults {
                        searchResultsSection
                            .id(Self.searchResultsAnchor)
                            .listRowBackground(Color.clear)
                    }
                    // Searching hides the map and the large-detent bar, so the report entry follows the results: a
                    // place that is not found can be reported from here, with the keyboard still open.
                    if reportsEnabled, searchPresented || searchFocused || isShowingSearchResults {
                        Section { searchReportButton }.listRowBackground(Color.clear)
                    }
                    if model.browsingCoordinate == nil {
                        Section { sheetSummary.id(Self.summaryAnchor) }.listRowBackground(Color.clear)
                    }
                    // Results first, as in Maps: the medium detent shows the summary and the nearest rows; location,
                    // tasks, destination and reporting follow.
                    if model.browsingCoordinate != nil {
                        listSection.listRowBackground(Color.clear)
                    }
                    Section {
                        locationSection
                    }.listRowBackground(Color.clear)
                    if reportsEnabled, model.browsingCoordinate != nil {
                        nearbyTasksSection.listRowBackground(Color.clear)
                    }
                    destinationSection.listRowBackground(Color.clear)
                    if reportsEnabled {
                        Section {
                            reportSection
                        }.listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .listSectionSpacing(.compact)
                // Collapsed, only search and Show List fit; the list would show through behind them half-cut, and
                // VoiceOver would reach rows off screen. Show List brings it back.
                // `hidden()`, not opacity with accessibilityHidden: List cells stayed in the accessibility tree that way.
                .hidden(isCollapsed)
                // The chosen destination and its Clear stay above the list at medium and large, so clearing never needs
                // a scroll to the end of the results (the system field empties when search ends).
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let destination = model.destination, !isCollapsed, !searchPresented {
                        destinationBar(destination)
                    }
                }
                // Codex P2 (#203): a pin selected while the list is scrolled must not leave its summary off screen.
                .onChange(of: summaryScrollRequest) { _, _ in
                    guard selectedSpotID != nil else { return }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(Self.summaryAnchor, anchor: .top) }
                }
                // A new search starts above the old list offset. Do not scroll on each candidate update.
                .onChange(of: isShowingSearchResults) { _, showing in
                    if showing { proxy.scrollTo(Self.searchResultsAnchor, anchor: .top) }
                }
                .onChange(of: model.destination) { _, destination in
                    guard destination != nil else { return }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(Self.destinationListAnchor, anchor: .top) }
                }
            }
            // docs/DESIGN.md §5.9: the system search field; MapKit search behind it is unchanged (ADR-0001), and the
            // query never reaches MannerPath's backend.
            .searchable(text: $destinationQuery, isPresented: $searchPresented,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text("Search a destination in Apple Maps"))
            .searchFocused($searchFocused)
            .onSubmit(of: .search) {
                sheetDetent = .large
                model.searchDestination(destinationQuery)
            }
            // Live search: the model debounces and drops stale answers. Choosing a match writes its name into the
            // field; that echo is not a new query.
            .onChange(of: destinationQuery) { _, query in
                guard model.destination?.name != query, model.resolvingSuggestion?.title != query else { return }
                model.scheduleDestinationSearch(query)
            }
            .navigationTitle("Nearby")
            .navigationBarTitleDisplayMode(.inline)
            // A selected List row can scroll under navigation chrome after a detail pop. Keep its dismissal outside
            // the scroll content, inside the root destination, and above the system keyboard safe area.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isCollapsed {
                    showListButton
                } else if selectedResult != nil {
                    clearSelectionButton
                        .buttonStyle(.borderless)
                        .padding(.horizontal)
                        .background(.bar)
                } else if showsSheetReportBar {
                    sheetReportBar
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(filters == NearbyFilters() ? "Filters" : "Filters active",
                           systemImage: "line.3.horizontal.decrease") {
                        showingFilters = true
                    }
                    .accessibilityHint("Adjust nearby result filters")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(model.destination == nil ? "Recenter" : "Recenter on destination",
                           systemImage: "location.north.line") { recenterMap() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        AboutPrivacyView(sources: model.sources, reportModel: reportModel, showsReports: reportsEnabled,
                                         onSuggestPlace: { openReportEntry() })
                            // Not a `path` push, so the detent follows here: a full page needs the full sheet.
                            .onAppear { sheetDetent = .large }
                    } label: {
                        Label("Data & Privacy", systemImage: "info.circle")
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                if let selection = detailSelection(id: id) {
                    SpotDetailView(
                        result: selection.result,
                        locationAccuracyMeters: selection.area.deviceLocation?.horizontalAccuracyMeters ?? 0,
                        estimateFromPreviousLocation: !selection.area.isDestination &&
                            (selection.area.coordinate != model.displayLocation?.coordinate ||
                             selection.area.deviceLocation?.isLastKnown == true),
                        routeOrigin: model.displayLocation?.isLastKnown == false ? model.displayLocation?.coordinate : nil,
                        nearbySources: selection.nearbySources,
                        reportAvailability: reportModel.availability,
                        hasSavedReport: reportModel.draft != nil,
                        showsReporting: reportsEnabled,
                        distanceFromDestination: selection.area.isDestination,
                        cacheNotice: detailCacheNotice(for: selection.area),
                        onReport: { type in
                            beginNewReport {
                                reportModel.start(type: type, spotId: selection.result.spot.id,
                                                  subjectName: SpotPresentation.name(selection.result.spot))
                                showingReport = true
                            }
                        },
                        onConfirmStillHere: {
                            beginNewReport {
                                reportModel.startQuickConfirm(spotId: selection.result.spot.id,
                                                              subjectName: SpotPresentation.name(selection.result.spot))
                                if reportModel.draft?.type == .exists { showingQuickConfirm = true }
                            }
                        }
                    )
                } else {
                    ContentUnavailableView("Place no longer in nearby results", systemImage: "mappin.slash")
                }
            }
        }
        .sheet(isPresented: $showingReport) {
            ReportFormView(model: reportModel, visualCenter: model.displayLocation?.coordinate,
                           nearbySpots: model.results.map(\.spot),
                           opensWithFollowUpChoice: reportOpensWithFollowUpChoice,
                           deviceLocation: reportDeviceLocation,
                           onRequestDeviceLocation: { model.refreshDeviceLocation() })
        }
        .sheet(isPresented: $showingQuickConfirm) {
            QuickConfirmView(model: reportModel)
        }
        // Presented from inside the sheet: the map entry sits under it, and the root cannot present over the sheet.
        .alert("New place submissions are paused", isPresented: $showingIntakePaused) {
            if case .unknown = reportModel.availability {
                Button("Check reporting again") { Task { await reportModel.refreshAvailability() } }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(intakePausedReason)
        }
        .sheet(isPresented: $showingFilters) {
            NavigationStack {
                Form { NearbyFilterView(filters: $filters) }
                    .navigationTitle("Filters")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingFilters = false }
                        }
                    }
            }
            // The filters are a full Form of sections; open it at full height so every section is reachable.
            .presentationDetents([.large])
        }
        // Collapsed leaves the map to the reader with only search and Show List; medium starts with the summary; large
        // holds the full list, search and details. Collapsed scales with text size (Codex P2 #203: a fixed small
        // fraction clipped content at large text sizes).
        .presentationDetents([.collapsedNearby, .medium, .large], selection: $sheetDetent)
        .presentationDragIndicator(.visible)
        .modifier(NearbySheetSurface())
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .interactiveDismissDisabled()
        .onChange(of: path) { _, newPath in
            // A pushed detail needs the full height; coming back returns to the list over the map.
            sheetDetent = newPath.isEmpty ? .medium : .large
        }
    }

    /// Collapsed and not searching: only search and Show List are on screen. While searching, iOS lifts the sheet.
    private var isCollapsed: Bool {
        sheetDetent == .collapsedNearby && !searchPresented
    }

    /// Programmatic camera moves fit above the sheet. At large the map is covered, so keep the medium framing.
    private func mapBottomInset(screenHeight: CGFloat) -> CGFloat {
        guard sheetDetent == .collapsedNearby else { return screenHeight * 0.5 }
        return CollapsedNearbyDetent.height(dynamicTypeSize: dynamicTypeSize, maxHeight: screenHeight)
    }

    private var showListButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .default) { sheetDetent = .medium }
        } label: {
            Label("Show List", systemImage: "list.bullet")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("showNearbyList")
        .accessibilityHint("Shows nearby places")
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func activateNearby() {
        model.onCachedCorpusChange = { spots, sources, origin in
            PhoneWatchSync.shared.publish(spots: spots, sources: sources, near: origin)
        }
        model.onConfirmedCorpusRefresh = { spots, sources, origin, checkedAt in
            PhoneWatchSync.shared.publish(spots: spots, sources: sources, near: origin, confirmedAt: checkedAt)
        }
        model.onCachedGlanceChange = { spots, location in
            PhoneGlancePublisher.publish(spots: spots, near: location)
        }
        model.publishCachedCorpusForWatch()
        model.setFilters(filters)
        PhoneWatchSync.shared.publish(preferences: WatchPreferenceStore.load())
        model.start()
        if reportsEnabled { Task { await reportModel.refreshAvailability() } }
    }

    /// What the report pin picker may offer as "Use my current location": only a fresh fix, and only on request.
    private var reportDeviceLocation: ReportDeviceLocation {
        switch model.locationState {
        case .notDetermined: .canRequest
        case .locating: .locating
        case .denied, .restricted: .denied
        case .unavailable: .canRequest
        case .usable(let location):
            location.isLastKnown
                ? .canRequest
                : .available(ReportCoordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude),
                             accuracyMeters: location.horizontalAccuracyMeters,
                             approximate: location.isApproximate)
        }
    }

    private func startAddingPlace() {
        reportModel.startNewSpot(pin: nil)
        showingReport = true
    }

    /// The entry is always shown; only a deployment that accepts photo-backed new places lets it start one.
    private var intakePausedReason: LocalizedStringKey {
        switch reportModel.availability {
        case .available: "New smoking places are not being accepted right now."
        case .unknown: "Reporting availability could not be checked. Try again when connected."
        case .unavailable: "Reports are currently unavailable."
        case .incompatible: "Update the app to submit reports."
        case .attestationUnsupported: "Secure reporting isn't supported on this device."
        }
    }

    private var reportEntryTitle: LocalizedStringKey {
        if reportModel.draft != nil { return "Continue saved report" }
        if reportModel.hasPendingPhotoFollowUp { return "Send photos for your received report" }
        return reportModel.acceptsNewSpotProposals ? "Add a smoking place" : "New place submissions paused"
    }

    private var reportEntrySymbol: String {
        if reportModel.draft != nil || reportModel.hasPendingPhotoFollowUp { return "square.and.pencil" }
        return reportModel.acceptsNewSpotProposals ? "plus.circle.fill" : "pause.circle"
    }

    private var reportEntryHint: String {
        ReportEntryCopy.hint(acceptsNewSpotProposals: reportModel.acceptsNewSpotProposals,
                             continuesSavedReport: reportModel.draft != nil || reportModel.hasPendingPhotoFollowUp)
    }

    /// Shown under the search entry only when it starts a new place, the moment a place was not found.
    private var showsSearchReviewNote: Bool {
        reportModel.acceptsNewSpotProposals && reportModel.draft == nil && !reportModel.hasPendingPhotoFollowUp
    }

    /// A saved draft is reopened rather than replaced, as the in-list "Continue saved report" does. Drafts and photo
    /// follow-ups keep their own gates; only a new place needs the deployment to accept new-place proposals.
    private func openReportEntry() {
        if reportModel.hasPendingPhotoFollowUp {
            beginNewReport { startAddingPlace() }
        } else if reportModel.canStartReport {
            if reportModel.acceptsNewSpotProposals { beginNewReport { startAddingPlace() } } else { showingIntakePaused = true }
        } else if reportModel.draft != nil || reportModel.photoFollowUp != nil {
            showingReport = true
        }
    }

    /// An earlier report still waiting for photos is never dropped silently: the form opens on a choice between
    /// adding its photos and reporting a new place, and closing it without choosing keeps everything.
    private func beginNewReport(_ start: () -> Void) {
        guard reportModel.hasPendingPhotoFollowUp else {
            reportOpensWithFollowUpChoice = false
            return start()
        }
        reportOpensWithFollowUpChoice = true
        showingReport = true
    }

    /// At `.large` the sheet covers the map button, so the same labelled entry sits in a fixed bar. A bottom-bar
    /// ToolbarItem would collapse to its icon. Not while searching (the keyboard and suggestions own the bottom) and
    /// not when the empty state already shows its own report button.
    private var showsSheetReportBar: Bool {
        reportsEnabled && sheetDetent == .large && !searchPresented && !searchFocused && !isShowingSearchResults && !emptyStateOffersReport
    }

    private var emptyStateOffersReport: Bool {
        guard reportsEnabled, model.dataState == .refreshed, model.results.isEmpty, !model.hasUnfilteredResults,
              case .available = reportModel.availability else { return false }
        return reportModel.canStartReport || reportModel.hasPendingPhotoFollowUp
    }

    private var sheetReportBar: some View {
        Button { openReportEntry() } label: {
            Label(reportEntryTitle, systemImage: reportEntrySymbol)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(reportModel.isBusy)
        .accessibilityIdentifier("sheetReportButton")
        .accessibilityHint(Text(verbatim: reportEntryHint))
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var searchReportButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { openReportEntry() } label: {
                Label(reportEntryTitle, systemImage: reportEntrySymbol)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .disabled(reportModel.isBusy)
            .accessibilityIdentifier("searchReportButton")
            .accessibilityHint(Text(verbatim: reportEntryHint))
            if showsSearchReviewNote {
                Text(verbatim: ReportEntryCopy.reviewNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("searchReportReviewNote")
            }
        }
    }

    private var mapReportButton: some View {
        Button { openReportEntry() } label: {
            Label(reportEntryTitle, systemImage: reportEntrySymbol)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(.regularMaterial, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .disabled(reportModel.isBusy)
        // A floating map control: capped so it never spans the map at accessibility sizes; the Large Content Viewer
        // and VoiceOver still read the full label.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityShowsLargeContentViewer()
        .accessibilityIdentifier("mapReportButton")
        .accessibilityHint(Text(verbatim: reportEntryHint))
    }

    /// ADR-0013 nearby tasks: a light, ignorable prompt inside the Nearby screen — no push, no streaks, no tracking.
    /// Derived from the results already on screen (coverage-tasks.v1); nothing is sent to find them.
    @ViewBuilder
    private var nearbyTasksSection: some View {
        let waiting = CoverageTasks.nearbyConfirmations(model.results, at: .now)
        if !waiting.isEmpty, case .available = reportModel.availability {
            Section {
                if nearbyTasksHidden {
                    Button("Show places waiting for confirmation") { nearbyTasksHidden = false }
                        .font(.footnote)
                } else {
                    HStack {
                        Text("Places nearby waiting for confirmation")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Hide") { nearbyTasksHidden = true }
                            .buttonStyle(.borderless)
                            .font(.footnote)
                    }
                    Text("If you pass one, you can tell others whether it is still there.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(waiting, id: \.spot.id) { result in
                        Button {
                            openDetail(result)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(SpotPresentation.name(result.spot)).font(.subheadline.weight(.semibold))
                                    Text("\(SpotPresentation.distance(result)) · \(SpotPresentation.confirmationSummary(result.spot))")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("nearbyConfirmationTask")
                    }
                }
            }
        }
    }

    private var mapCenter: SpotCoordinate? {
        model.resultsArea?.coordinate ?? model.browsingCoordinate
    }

    private var adaptiveRowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
    }

    @ViewBuilder
    private var reportSection: some View {
        if reportModel.draft != nil {
            Button("Continue saved report") { showingReport = true }
                .buttonStyle(.bordered)
            Text("Review or discard your saved proposal. It stays on this device until submitted or discarded.")
                .font(.footnote).foregroundStyle(.secondary)
        } else if reportModel.photoFollowUp != nil {
            Button("Send photos for your received report") {
                reportOpensWithFollowUpChoice = false
                showingReport = true
            }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("resumeReportPhotos")
        }
        switch reportModel.availability {
        case .available:
            // The button itself is the map button (medium) or the sheet's report bar (large); one entry at a time.
            if reportModel.draft == nil, reportModel.acceptsNewSpotProposals {
                Text(reportModel.acceptsPhotoEvidence
                     ? "Know a smoking place that isn't listed yet? Send its location and photos. MannerPath reviews them and adds approved information to the map."
                     : "Know a smoking place that isn't listed yet? Send its location and what you know. MannerPath reviews it and adds approved information to the map.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !reportModel.acceptsNewSpotProposals {
                Text("New smoking places are not being accepted right now.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        case .unknown:
            VStack(alignment: .leading, spacing: 8) {
                Text(reportModel.draft == nil
                     ? "Reporting availability could not be checked. Try again when connected."
                     : "Reporting availability is unknown. Your saved draft remains on this device.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Check reporting again") { Task { await reportModel.refreshAvailability() } }
                    .buttonStyle(.bordered)
            }
        case .unavailable:
            Text("Reports are currently unavailable.")
                .font(.footnote).foregroundStyle(.secondary)
        case .incompatible:
            Text("Update the app to submit reports.")
                .font(.footnote).foregroundStyle(.secondary)
        case .attestationUnsupported:
            Text("Secure reporting isn't supported on this device.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var resultCoordinates: [SpotCoordinate] {
        model.results.map { SpotCoordinate(latitude: $0.spot.latitude, longitude: $0.spot.longitude) } +
            (model.destination.map { [$0.coordinate] } ?? [])
    }

    private func recenterMap() {
        guard let centerCoordinate = mapCenter else { return }
        var minLatitude = centerCoordinate.latitude
        var maxLatitude = minLatitude
        var minLongitudeOffset = 0.0
        var maxLongitudeOffset = 0.0
        for coordinate in resultCoordinates {
            minLatitude = min(minLatitude, coordinate.latitude)
            maxLatitude = max(maxLatitude, coordinate.latitude)
            let offset = (coordinate.longitude - centerCoordinate.longitude + 540)
                .truncatingRemainder(dividingBy: 360) - 180
            minLongitudeOffset = min(minLongitudeOffset, offset)
            maxLongitudeOffset = max(maxLongitudeOffset, offset)
        }
        var centerLongitude = centerCoordinate.longitude +
            (minLongitudeOffset + maxLongitudeOffset) / 2
        if centerLongitude > 180 { centerLongitude -= 360 }
        if centerLongitude < -180 { centerLongitude += 360 }
        mapPositionedByUser = false
        mapRegionRequest += 1
        mapRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (minLatitude + maxLatitude) / 2,
                longitude: centerLongitude
            ),
            span: MKCoordinateSpan(
                latitudeDelta: max(0.02, (maxLatitude - minLatitude) * 1.4),
                longitudeDelta: max(0.02, (maxLongitudeOffset - minLongitudeOffset) * 1.4)
            )
        )
    }

    private func openDetail(_ result: NearbyResult) {
        guard let area = model.resultsArea else { return }
        selectedSnapshot = DetailSelection(result: result, area: area, nearbySources: model.sources)
        path.append(result.spot.id)
    }

    private func selectDestination(_ selected: PlaceDestination?) {
        path = []
        selectedSnapshot = nil
        model.selectDestination(selected)
    }

    /// The Nearby data state, for a detail opened from the area that state describes; another area's snapshot gets none.
    private func detailCacheNotice(for area: NearbyArea) -> String? {
        guard let current = model.resultsArea, current.coordinate == area.coordinate,
              current.isDestination == area.isDestination else { return nil }
        return switch model.dataState {
        case .cacheOnly: String(localized: "Showing saved nearby data. Live updates are unavailable.")
        case .refreshFailed: String(localized: "Some nearby data could not be loaded or refreshed. Saved results remain available where possible.")
        default: nil
        }
    }

    private func detailSelection(id: String) -> DetailSelection? {
        if let result = model.result(id: id) ?? model.cachedResult(id: id),
           let area = model.resultsArea {
            return DetailSelection(result: result, area: area, nearbySources: model.sources)
        }
        guard model.displayLocation != nil, selectedSnapshot?.result.spot.id == id else { return nil }
        return switch model.dataState {
        case .readingCache, .refreshing, .waitingForLocation: selectedSnapshot
        default: nil
        }
    }

    // Always on screen, with or without results: an empty, offline or denied state is explained in the sheet, never by
    // replacing the map.
    private func nearbyMap(bottomInset: CGFloat) -> some View {
        ClusteredSpotMap(
            pins: model.results.map { result in
                SpotMapPin(id: result.spot.id, title: SpotPresentation.name(result.spot),
                           coordinate: SpotCoordinate(latitude: result.spot.latitude, longitude: result.spot.longitude),
                           existence: result.spot.verification.existenceTier,
                           // ADR-0017: an area-anchor pin says it is approximate to VoiceOver too.
                           accessibilityValue: [SpotPresentation.evidence(result.spot), SpotPresentation.approximateLocationNote(result.spot)]
                               .compactMap { $0 }.joined(separator: ", "))
            },
            user: model.displayLocation.map { location in
                ClusteredSpotMap.Marker(
                    title: location.isLastKnown || location.coordinate != model.displayLocation?.coordinate
                        ? String(localized: "Last location used for distances") : String(localized: "Your location"),
                    coordinate: location.coordinate)
            },
            destination: model.destination.map {
                ClusteredSpotMap.Marker(title: String(localized: "Destination: \($0.name)"), coordinate: $0.coordinate)
            },
            region: mapRegion,
            regionRequest: mapRegionRequest,
            selectedSpotID: selectedResult?.spot.id,
            bottomInset: bottomInset,
            onUserMovedMap: { mapPositionedByUser = true },
            onSelectSpot: { id in
                guard model.results.contains(where: { $0.spot.id == id }) else { return }
                selectSpot(id)
                // Medium keeps the map in view; at accessibility sizes the summary's directions would sit under the
                // Clear selection bar there (iOS 26.5, AX5), so the summary gets the full sheet.
                sheetDetent = dynamicTypeSize.isAccessibilitySize ? .large : .medium
            }
        )
        .accessibilityIdentifier("nearbyMap")
        .accessibilityLabel("Nearby places map")
        .accessibilityHint("Select a pin to see a summary in the Nearby list")
    }

    /// Pin and list row alike: the summary leads the sheet and the pin is marked; details are one step further.
    private func selectSpot(_ id: String) {
        selectedSpotID = id
        summaryScrollRequest += 1
        path = []
    }

    private var clearSelectionButton: some View {
        Button { selectedSpotID = nil } label: {
            Label("Clear selection", systemImage: "xmark.circle.fill")
                // Floating sheets can scale their contents slightly below 1:1.
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("clearSelectedSpot")
    }

    /// The selected pin, while it is still among the shown results.
    private var selectedResult: NearbyResult? {
        selectedSpotID.flatMap { id in model.results.first { $0.spot.id == id } }
    }

    // What the collapsed sheet shows: the selected place, or the count and nearest place already listed below.
    @ViewBuilder
    private var sheetSummary: some View {
        if let result = selectedResult {
            SelectedSpotSummary(
                result: result,
                locationAccuracyMeters: model.resultsArea?.deviceLocation?.horizontalAccuracyMeters ?? 0,
                onShowDetails: { openDetail(result) },
                onDirections: { AppleMapsHandoff.openWalkingDirections(to: result.spot) }
            )
        } else if model.destination == nil, let nearest = displayResults.first?.nearby {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(model.results.count) places")
                    .font(.headline)
                Text("Nearest: \(SpotPresentation.name(nearest.spot)) · \(SpotPresentation.distance(nearest))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("nearbySheetSummary")
        }
    }

    private var listSection: some View {
        Section {
            if dynamicTypeSize.isAccessibilitySize {
                listSectionTitle
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            // The summary is the section's first row, not its own section, so the medium detent still reaches the
            // nearest result.
            sheetSummary
                .id(Self.summaryAnchor)
            dataStatus
            if model.destination != nil {
                // Named, with Clear, in the bar above the list (`destinationBar`).
                Text("Straight-line distances and bearings below are from the selected destination, not your device location.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .id(Self.destinationListAnchor)
                Button("Refresh", systemImage: "arrow.clockwise") { model.refresh() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("refreshDestination")
                switch model.routeState {
                case .idle: EmptyView()
                case .loading: compactStatus("Checking walking detours. Saved places remain available below.", symbol: "figure.walk")
                case .ready: compactStatus("Routed places rank by added walking time. Other nearby places use straight-line distance and may be off your route.", symbol: "info.circle")
                case .unavailable:
                    Label { Text(verbatim: model.routeUnavailableDescription) }
                    icon: { Image(systemName: "wifi.exclamationmark") }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                case .destinationTooFar:
                    compactStatus("This destination is too far from your location for walking detours. Showing straight-line distance and bearing.",
                                  symbol: "exclamationmark.triangle", important: true)
                case .noPlaces: EmptyView()
                }
            }
            if model.results.isEmpty {
                if model.hasUnfilteredResults {
                    ContentUnavailableView("No places match these filters", systemImage: "line.3.horizontal.decrease.circle")
                    Button("Clear filters") { filters = NearbyFilters() }
                        .buttonStyle(.bordered)
                } else {
                    unfilteredEmptyState
                }
            } else if let area = model.resultsArea {
                ForEach(displayResults, id: \.nearby.spot.id) { ranked in
                    // As a pin does: the summary with directions and details leads the sheet, and the map marks it.
                    Button {
                        selectSpot(ranked.nearby.spot.id)
                    } label: {
                        NearbySpotRow(result: ranked.nearby, detourSeconds: ranked.detourSeconds,
                                      routeMode: model.destination != nil,
                                      locationAccuracyMeters: area.deviceLocation?.horizontalAccuracyMeters ?? 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("nearbyResultRow")
                    .accessibilityHint("Shows directions and details for this place")
                }
            }
        } header: {
            if !dynamicTypeSize.isAccessibilitySize { listSectionTitle }
        }
    }

    /// At accessibility sizes the title wraps to about 125pt; pinned as a plain-List header it covered whole rows, such
    /// as the destination's Refresh, at the medium detent (iOS 18.6, AX5). There it scrolls with the list instead.
    private var listSectionTitle: some View {
        Text(model.destination == nil ? "Nearby places" : "Places near your destination")
    }

    @ViewBuilder
    private var unfilteredEmptyState: some View {
        switch model.dataState {
        case .readingCache, .refreshing:
            ProgressView("Loading nearby places…")
                .frame(maxWidth: .infinity, minHeight: 100)
        case .cacheUnavailable:
            ContentUnavailableView("Saved nearby data unavailable", systemImage: "externaldrive.badge.exclamationmark")
        case .refreshed:
            ContentUnavailableView {
                Label("No published spots in this nearby area", systemImage: "mappin.slash")
            } description: {
                Text(verbatim: NearbyEmptyStateCopy.description(for: reportModel.availability, acceptsNewSpotProposals: reportModel.acceptsNewSpotProposals,
                                                                  asksForPhotos: reportModel.acceptsPhotoEvidence))
            } actions: {
                if emptyStateOffersReport {
                    Button { openReportEntry() } label: {
                        Label(reportEntryTitle, systemImage: reportEntrySymbol)
                    }
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint(Text(verbatim: reportEntryHint))
                }
            }
        case .refreshFailed:
            ContentUnavailableView("Could not load nearby data", systemImage: "wifi.exclamationmark",
                                   description: Text("No saved places are available. Published places may still exist nearby."))
        case .cacheOnly:
            ContentUnavailableView("No saved places nearby", systemImage: "mappin.slash",
                                   description: Text("Live updates are unavailable."))
        case .waitingForLocation:
            EmptyView()
        }
    }

    private var displayResults: [RouteRankedResult] {
        model.destination == nil
            ? RouteDetourRanker.rank(model.results, detours: [:])
            : model.routeResults
    }

    private var isShowingSearchResults: Bool {
        model.searchingDestination || model.destinationSearchFailed || model.destinationSearchFoundNothing
            || !model.destinationMatches.isEmpty || !model.destinationSuggestions.isEmpty
            || !model.publishedSpotMatches.isEmpty
    }

    @ViewBuilder
    private var searchResultsSection: some View {
        // Listed places and destinations never share a section: a destination is only where the user walks to.
        if !model.publishedSpotMatches.isEmpty {
            Section {
                ForEach(model.publishedSpotMatches, id: \.spot.id) { result in
                    PublishedSpotSuggestionRow(result: result) {
                        searchFocused = false
                        path.append(result.spot.id)
                    }
                }
            } header: {
                Text("Listed smoking places")
            }
        }
        Section {
            if model.searchingDestination {
                ProgressView("Searching destinations…")
                    .accessibilityIdentifier("destinationSearchProgress")
                    .controlSize(.small)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if model.destinationSearchFailed {
                compactStatus("Destination search unavailable. Saved nearby places remain available.", symbol: "wifi.exclamationmark", important: true)
            }
            if model.destinationSearchFoundNothing && !model.searchingDestination {
                compactStatus("No matching destination. Try another name, such as a station.", symbol: "magnifyingglass")
            }
            ForEach(model.destinationSuggestions) { suggestion in
                DestinationSuggestionRow(title: suggestion.title, subtitle: suggestion.subtitle,
                                         resolving: model.resolvingSuggestion?.id == suggestion.id) {
                    destinationQuery = suggestion.title
                    searchFocused = false
                    model.selectSuggestion(suggestion)
                }
            }
            ForEach(model.destinationMatches) { match in
                DestinationSuggestionRow(title: match.name, subtitle: match.subtitle) {
                    destinationQuery = match.name
                    searchFocused = false
                    selectDestination(match)
                }
            }
        } header: {
            Text("Walking destination")
        }
    }

    private var destinationSection: some View {
        Section {
        } footer: {
            Text("Destination search stays in this screen and is never added to saved smoking places.")
        }
    }

    private func destinationBar(_ destination: PlaceDestination) -> some View {
        HStack(spacing: 8) {
            Label(String(localized: "Destination: \(destination.name)"), systemImage: "flag.checkered")
                .lineLimit(2)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { selectDestination(nil) } label: {
                Label("Clear destination", systemImage: "xmark.circle.fill")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("clearDestination")
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        // A fixed bar over the list, capped like the system bars and kept to one row: uncapped and stacked at AX5 it
        // covered about 80% of the medium sheet and left the list unusable. The Large Content Viewer and VoiceOver
        // still give the full labels.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("destinationBar")
    }

    @ViewBuilder
    private var dataStatus: some View {
        switch model.dataState {
        case .waitingForLocation:
            EmptyView()
        case .readingCache:
            Label(model.results.isEmpty ? "Reading saved nearby places…" :
                    model.destination == nil
                        ? "Updating nearby places; distances use the previous device location…"
                        : "Updating destination places; distances use the selected destination…",
                  systemImage: "internaldrive")
                .font(.footnote).foregroundStyle(.secondary)
        case .refreshing:
            compactStatus("Showing saved places; refreshing…", symbol: "arrow.clockwise")
        case .refreshed:
            compactStatus("Nearby data refreshed.", symbol: "checkmark.circle")
        case .refreshFailed:
            // The empty state below already explains a failure with nothing saved.
            if !model.results.isEmpty || model.hasUnfilteredResults {
                compactStatus("Some nearby data could not be loaded or refreshed. Saved results remain available where possible.", symbol: "wifi.exclamationmark", important: true)
            }
        case .cacheOnly:
            compactStatus("Showing saved nearby data. Live updates are unavailable.", symbol: "info.circle")
        case .cacheUnavailable:
            compactStatus("Saved nearby data is unavailable on this device.", symbol: "externaldrive.badge.exclamationmark", important: true)
        }
    }

    private func compactStatus(_ title: LocalizedStringKey, symbol: String, important: Bool = false) -> some View {
        Label(title, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(important ? Color.primary : Color.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var locationSection: some View {
        switch model.locationState {
        case .notDetermined:
            VStack(alignment: .leading, spacing: 12) {
                Text("Use your location to rank nearby permitted places by straight-line distance.")
                Button("Use My Location") { model.refreshDeviceLocation() }
                    .buttonStyle(.borderedProminent)
            }
        case .locating:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Finding your location…")
                }
                if model.displayLocation != nil {
                    Text("Showing results from your last device location until this updates.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        case .denied:
            VStack(alignment: .leading, spacing: 12) {
                locationMessage("Location access is off. Allow While Using the App access in Settings to rank nearby places.")
                Button("Open Settings", systemImage: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.bordered)
            }
        case .restricted:
            locationMessage("Location access is restricted on this device.")
        case .unavailable:
            VStack(alignment: .leading, spacing: 12) {
                locationMessage("Location could not be determined. Try again.")
                Button("Try Again") { model.refreshDeviceLocation() }
                    .buttonStyle(.bordered)
            }
        case .usable(let location):
            VStack(alignment: .leading, spacing: 4) {
                adaptiveRowLayout {
                    Text(location.isLastKnown ? "Last device location" : "Device location")
                        .font(.subheadline.weight(.semibold))
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    if model.destination == nil {
                        Button("Refresh", systemImage: "arrow.clockwise") { model.refresh() }
                            .buttonStyle(.bordered)
                    }
                }
                Text("Updated \(location.timestamp.formatted(date: .abbreviated, time: .shortened)) · about \(Int(location.horizontalAccuracyMeters.rounded())) m accuracy")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if location.isApproximate || location.horizontalAccuracyMeters > 100 {
                    Text("Location is approximate; distances may be inaccurate.")
                        .font(.footnote)
                }
            }
        }
    }

    private func locationMessage(_ message: LocalizedStringKey) -> some View {
        Text(message)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DetailSelection {
    let result: NearbyResult
    let area: NearbyArea
    let nearbySources: [SpotSource]
}

@MainActor
/// Entry wording shared by every report entry: a new place is a proposal, never published before operator review.
enum ReportEntryCopy {
    static let reviewNote = String(localized: "Suggestions appear on the map only after MannerPath reviews them.")

    static func hint(acceptsNewSpotProposals: Bool, continuesSavedReport: Bool) -> String {
        if continuesSavedReport { return String(localized: "Opens your saved report.") }
        return acceptsNewSpotProposals ? reviewNote : String(localized: "Explains why new place submissions are paused.")
    }
}

enum NearbyEmptyStateCopy {
    static func description(for availability: ReportAvailability, acceptsNewSpotProposals: Bool = false,
                            asksForPhotos: Bool = false) -> String {
        if case .available = availability, acceptsNewSpotProposals {
            return String(localized: "Know a smoking place that isn't listed yet?") + "\n"
                + (asksForPhotos
                   ? String(localized: "Send its location and photos. MannerPath reviews them and adds approved information to the map.")
                   : String(localized: "Send its location and what you know. MannerPath reviews it and adds approved information to the map."))
        }
        return String(localized: "Coverage varies by area. Only published places are shown.")
    }
}

private struct NearbySpotRow: View {
    let result: NearbyResult
    let detourSeconds: TimeInterval?
    let routeMode: Bool
    let locationAccuracyMeters: Double

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(SpotPresentation.name(result.spot))
                    .font(.headline)
                Text("\(SpotPresentation.distance(result)) straight-line · \(SpotPresentation.bearing(result, accuracyMeters: locationAccuracyMeters))")
                    .fontWeight(.medium)
                    .monospacedDigit()
                Text(typeLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let note = SpotPresentation.approximateLocationNote(result.spot) {
                    Label(note, systemImage: "mappin.and.ellipse").foregroundStyle(.secondary)
                }
                if let detourSeconds {
                    Text("About \(Int((detourSeconds / 60).rounded())) min added walking time")
                        .fontWeight(.semibold)
                } else if routeMode {
                    Text("Walking detour unconfirmed · straight-line fallback")
                        .foregroundStyle(.secondary)
                }
                Label("\(SpotPresentation.evidence(result.spot)) · \(SpotPresentation.confirmation(result))",
                      systemImage: SpotPresentation.existenceSymbol(result.spot.verification.existenceTier))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(SpotPresentation.name(result.spot))
        .accessibilityValue(accessibilitySummary)
    }

    // Type, host (when stated) and access: what the place is, where, and who may use it.
    private var typeLine: String {
        [SpotPresentation.type(result.spot), SpotPresentation.host(result.spot.hostType),
         String(localized: "Access: \(SpotPresentation.access(result.spot))")]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var accessibilitySummary: String {
        var parts = [
            SpotPresentation.type(result.spot),
            String(localized: "Access: \(SpotPresentation.access(result.spot))"),
            String(localized: "\(SpotPresentation.distance(result)) straight-line"),
            SpotPresentation.bearing(result, accuracyMeters: locationAccuracyMeters)
        ]
        // ADR-0017: VoiceOver hears that the pin is approximate, as sighted users read it.
        if let note = SpotPresentation.approximateLocationNote(result.spot) { parts.append(note) }
        if let detourSeconds {
            let minutes = Int((detourSeconds / 60).rounded())
            parts.append(minutes == 1 ? String(localized: "About 1 minute added walking time")
                        : String(localized: "About \(minutes) minutes added walking time"))
        } else if routeMode {
            parts.append(String(localized: "Walking detour unconfirmed; straight-line fallback"))
        }
        parts.append(SpotPresentation.evidence(result.spot))
        parts.append(SpotPresentation.confirmation(result))
        return parts.joined(separator: ", ")
    }
}

/// docs/DESIGN.md §5.5: a tapped pin is summarised in the sheet first; details are one explicit step further.
/// Evidence and the approximate-location note stay separate labels, as in the list row.
private struct SelectedSpotSummary: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let result: NearbyResult
    let locationAccuracyMeters: Double
    let onShowDetails: () -> Void
    let onDirections: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Selected place")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                // At AX5 on iOS 18.6 (taller search bar than 26) the full-size caption and a wrapped name pushed
                // Directions under the Clear selection bar. The caption is capped like the system bars; the name a
                // step less, so it stays larger than the caption and is never truncated.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text(SpotPresentation.name(result.spot))
                .font(.title3.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.accessibility4)
            // At accessibility sizes the facts below fill more than the full sheet, so the actions follow the name;
            // their wording still carries the exact/approximate distinction.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) { actionButtons }
            }
            Text("\(SpotPresentation.distance(result)) straight-line · \(SpotPresentation.bearing(result, accuracyMeters: locationAccuracyMeters))")
                .font(.subheadline)
            // The actions come before the remaining facts, so at medium they stay above the Clear bar under a long,
            // wrapped name. Side by side when both fit; stacked at large text sizes, where a row would truncate them.
            if !dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { actionButtons }
                    VStack(spacing: 8) { actionButtons }
                }
            }
            // What it is and who may use it, before deciding to walk there.
            Text(verbatim: "\(SpotPresentation.type(result.spot)) · \(String(localized: "Access: \(SpotPresentation.access(result.spot))"))")
                .font(.subheadline)
                .accessibilityIdentifier("selectedSpotConditions")
            Label("\(SpotPresentation.evidence(result.spot)) · \(SpotPresentation.confirmation(result))",
                  systemImage: SpotPresentation.existenceSymbol(result.spot.verification.existenceTier))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // Location precision is its own line, apart from evidence; the detail view uses the same note.
            if let note = SpotPresentation.approximateLocationNote(result.spot)
                ?? SpotPresentation.locationNote(result.spot.verification.locationPrecision) {
                Label(note, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("selectedSpotPrecision")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selectedSpotSummary")
    }

    // ADR-0017: 「この場所へ案内」 only for an exact point; approximate and unknown precision say 「この付近へ案内」.
    // Black on MannerPath Yellow: white text on #F5A623 is about 2:1, black is about 10:1.
    // Text only, no symbol: 「この場所へ案内」 vs 「この付近へ案内」 is the exact/approximate distinction itself, and an
    // icon beside it truncated the wording at the largest text sizes.
    @ViewBuilder
    private var actionButtons: some View {
        Button(action: onDirections) {
            Text(SpotPresentation.navigationTitle(result.spot))
                .multilineTextAlignment(.center)
                // A tall summary row squeezed this to 「この場所へ…」 on iOS 18.6 at AX5, losing the exact/approximate wording.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color("MannerPathYellow"))
        .accessibilityHint("Opens walking directions in Apple Maps")
        .accessibilityIdentifier("selectedSpotDirections")
        Button(action: onShowDetails) {
            Text("Show place details")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("selectedSpotDetails")
    }
}

/// The smallest Nearby sheet: navigation bar, search field and Show List, scaled with the text size and never more
/// than half the screen, so the map stays usable even at accessibility sizes.
private struct CollapsedNearbyDetent: CustomPresentationDetent {
    static let baseHeight: CGFloat = 180

    static func height(in context: Context) -> CGFloat? {
        height(dynamicTypeSize: context.dynamicTypeSize, maxHeight: context.maxDetentValue)
    }

    static func height(dynamicTypeSize: DynamicTypeSize, maxHeight: CGFloat) -> CGFloat {
        // The navigation bar and search field grow far less than body text: measured at the largest size they need
        // about 1.65x the default, which is body scaling at accessibility1. Full body scaling filled half the screen.
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(dynamicTypeSize, .accessibility1)))
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: baseHeight, compatibleWith: traits)
        return min(scaled, maxHeight * 0.5)
    }
}

extension PresentationDetent {
    static let collapsedNearby = PresentationDetent.custom(CollapsedNearbyDetent.self)
}

private extension View {
    /// Hidden keeps the layout but removes the view, cells included, from the accessibility tree.
    @ViewBuilder
    func hidden(_ isHidden: Bool) -> some View {
        if isHidden { hidden() } else { self }
    }
}

/// Let modern sheets own their Liquid Glass; legacy sheets use a standard system Material.
/// Rows are transparent content, not glass cards. Reduced transparency always has a solid semantic surface.
private struct NearbySheetSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.presentationBackground(Color(.systemBackground))
        } else if #available(iOS 26, *) {
            content
        } else {
            content.presentationBackground(.regularMaterial)
        }
    }
}

/// Reads the system search environment inside searchable content, so selection actually dismisses its keyboard.
private struct DestinationSuggestionRow: View {
    @Environment(\.dismissSearch) private var dismissSearch
    let title: String
    let subtitle: String?
    var resolving = false
    let onSelect: () -> Void

    var body: some View {
        Button {
            dismissSearch()
            onSelect()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "mappin")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    if let subtitle, subtitle != title {
                        Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if resolving { ProgressView().accessibilityLabel(Text("Opening place…")) }
            }
            .frame(minHeight: 44, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(resolving)
        .accessibilityIdentifier("destinationMatch")
    }
}

/// A MannerPath place matching the query; opens its detail, never becomes a walking destination.
private struct PublishedSpotSuggestionRow: View {
    @Environment(\.dismissSearch) private var dismissSearch
    let result: NearbyResult
    let onSelect: () -> Void

    var body: some View {
        Button {
            dismissSearch()
            onSelect()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: SpotPresentation.existenceSymbol(result.spot.verification.existenceTier))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(SpotPresentation.name(result.spot)).font(.headline)
                    // Confidence is never hidden, even in a suggestion (AGENTS.md).
                    Text([SpotPresentation.distance(result), SpotPresentation.evidence(result.spot)].joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(minHeight: 44, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("publishedSpotMatch")
    }
}
