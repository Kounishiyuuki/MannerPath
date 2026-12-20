import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("watchEligibilityNoticeAccepted") private var eligibilityNoticeAccepted = false
    @State private var model = WatchNearbyModel()

    var body: some View {
        NavigationStack {
            List {
                if !eligibilityNoticeAccepted {
                    Section("Before you continue") {
                        Text("For people legally permitted to smoke. Nearby results do not confirm that smoking is allowed.")
                        Text("In Japan, you must be at least 20 to smoke or enter a smoking area.")
                        Text("Follow posted signs, on-site rules, and local law.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Continue") {
                            eligibilityNoticeAccepted = true
                            model.refreshLocation(requestAuthorization: false)
                        }
                        .accessibilityIdentifier("watch-eligibility-continue")
                    }
                }
                if eligibilityNoticeAccepted && model.snapshot == nil {
                    // No snapshot means nothing was synced yet — not that no smoking place exists nearby.
                    ContentUnavailableView("No saved data", systemImage: "iphone.and.arrow.forward",
                                           description: Text("Nothing is saved on this Watch yet. This does not mean there are no places nearby. On iPhone, use your current location and refresh nearby places, then sync here. Destination searches are not sent to Watch."))
                } else if eligibilityNoticeAccepted {
                    Section(model.snapshotIsOld ? "Saved places · old data" : "Saved nearby places") {
                        ForEach(model.results, id: \.spot.id) { result in
                            NavigationLink {
                                detail(result)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(name(result.spot)).font(.headline)
                                    Text(summary(result.spot)).font(.caption)
                                    Text(result.distanceMeters.isFinite
                                         ? "\(distance(result)) · current location"
                                         : "Distance needs location")
                                        .font(.caption)
                                    if let note = WatchPrecision.listNote(result.spot.locationPrecision,
                                                                          areaName: result.spot.locationAreaName) {
                                        Text(note).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Text(freshness(result))
                                        .font(.caption2).foregroundStyle(.secondary)
                                    if result.spot.existenceTier != "official" {
                                        Text(evidence(result.spot))
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                                .accessibilityElement(children: .combine)
                            }
                            .accessibilityHint("Opens place details")
                            .accessibilityIdentifier("watch-spot-\(result.spot.id)")
                        }
                        if model.snapshot?.spots.isEmpty == true {
                            Text("The saved data has no places for this area. This does not mean there are none.")
                                .font(.footnote)
                        } else if model.results.isEmpty {
                            Text("No saved places match these filters.")
                            Button("Clear Watch filters") { model.clearFilters() }
                                .accessibilityIdentifier("watch-clear-empty-filters")
                        }
                        // Old data is said in text, not colour: the Watch cannot tell offline from an unsynced iPhone.
                        if model.snapshotIsOld {
                            Label(model.snapshot?.generatedAt == .distantPast
                                  ? "Saved data is old. Open iPhone app to refresh."
                                  : "Not updated from iPhone for over an hour. Showing saved data.",
                                  systemImage: "clock.arrow.circlepath")
                                .font(.footnote).foregroundStyle(.secondary)
                                .accessibilityIdentifier("watch-old-data-note")
                        }
                    }
                    if model.locationAuthorizationUndetermined {
                        Section("Location") {
                            Text("Use Watch location for distance and direction.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Use Watch Location") { model.refreshLocation() }
                        }
                    } else if model.latitude == nil {
                        Label(model.locationUnavailable
                              ? "Watch location is unavailable. Saved places remain available."
                              : "Finding Watch location. Saved places are shown first.",
                              systemImage: model.locationUnavailable ? "location.slash" : "location")
                            .font(.footnote)
                    }
                    NavigationLink("Quick filters") { filters }
                        .accessibilityIdentifier("watch-quick-filters")
                }
                if eligibilityNoticeAccepted {
                    Button("Sync saved data from iPhone") { model.requestSync() }
                        .accessibilityIdentifier("watch-sync-from-iphone")
                        .disabled(model.isSyncing)
                    Text("Refresh current-location places on iPhone first. Destination searches are not sent to Watch. Sync requests saved data without refreshing its age.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if model.phoneHasNoSnapshot {
                        Text("iPhone connected, but has no saved nearby data to send. On iPhone, return to your current location and refresh nearby places.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("watch-phone-no-snapshot")
                    }
                    if model.syncRequestFailed {
                        Text("Could not sync with iPhone. Open the iPhone app and try again. Saved data is unchanged.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let snapshot = model.snapshot {
                        Section("Saved data status") {
                            Text("Revision \(snapshot.revision)")
                            if snapshot.generatedAt != .distantPast {
                                Text(snapshot.generatedAt, format: .dateTime.year().month().day().hour().minute())
                            } else {
                                Text("Refresh time unavailable")
                            }
                            Text("This is the iPhone data refresh time, not the time received by Watch.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("watch-snapshot-status")
                    }
                }
            }
            .navigationTitle("Nearby")
            .toolbar {
                if eligibilityNoticeAccepted {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Refresh location", systemImage: "location") { model.refreshLocation() }
                    }
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active && eligibilityNoticeAccepted { model.refreshLocation(requestAuthorization: false) }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { model.refreshClock() }
            }
        }
    }

    private var filters: some View {
        List {
            Section("Tobacco") {
                Picker("Tobacco", selection: Binding(
                    get: { model.preferences.tobaccoType ?? "any" },
                    set: { model.setTobacco($0 == "any" ? nil : $0) }
                )) {
                    Text("Any").tag("any")
                    Text("Paper").tag("paper")
                    Text("Heated").tag("heated")
                }
                .accessibilityIdentifier("watch-tobacco-filter")
                Toggle("Confirmed support", isOn: Binding(
                    get: { model.preferences.requireConfirmedTobaccoSupport },
                    set: { model.setConfirmedTobacco($0) }
                )).disabled(model.preferences.tobaccoType == nil)
                    .accessibilityIdentifier("watch-confirmed-support-filter")
            }
            Section("Place and access") {
                Toggle("Public access", isOn: Binding(
                    get: { model.preferences.publicAccessOnly }, set: { model.setPublicOnly($0) }
                ))
                Toggle("Confirmed public", isOn: Binding(
                    get: { model.preferences.requireConfirmedPublicAccess },
                    set: { model.setConfirmedPublic($0) }
                )).disabled(!model.preferences.publicAccessOnly)
                Picker("Physical type", selection: Binding(
                    get: { model.preferences.spotTypes?.count == 1 ? model.preferences.spotTypes![0] :
                        model.preferences.spotTypes == nil ? "any" : "saved" },
                    set: { if $0 != "saved" { model.setSpotType($0 == "any" ? nil : $0) } }
                )) {
                    Text("Any").tag("any")
                    Text("Saved selection").tag("saved")
                    Text("Outdoor area").tag("designatedOutdoorArea")
                    Text("Public room").tag("publicSmokingRoom")
                    Text("Facility room").tag("facilitySmokingRoom")
                    Text("Ashtray").tag("ashtray")
                    Text("Venue").tag("smokingPermittedVenue")
                    Text("Unknown type").tag("unknown")
                }
            }
            Section("Data") {
                Toggle("Confirmed open now", isOn: Binding(
                    get: { model.preferences.openNowOnly }, set: { model.setOpenNow($0) }
                )).accessibilityIdentifier("watch-open-now-filter")
                Toggle("Official listing", isOn: Binding(
                    get: { model.preferences.officialEvidenceOnly }, set: { model.setOfficialOnly($0) }
                ))
                Picker("Verified within", selection: Binding(
                    get: { model.preferences.verifiedWithinDays ?? 0 },
                    set: { model.setVerifiedDays($0 == 0 ? nil : $0) }
                )) {
                    Text("Any date").tag(0)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("1 year").tag(365)
                }
            }
            Button("Clear Watch filters") { model.clearFilters() }
                .accessibilityIdentifier("watch-clear-filters")
        }
        .navigationTitle("Filters")
    }

    private func detail(_ result: WatchRankedSpot) -> some View {
        List {
            Section {
                Text(type(result.spot.spotType))
                if result.distanceMeters.isFinite && model.latitude != nil {
                    Text("\(distance(result)) straight-line · current location")
                    Text(bearing(result))
                } else {
                    Text("Distance and bearing need Watch location")
                }
                // Precision and evidence are separate rows; neither is inferred from the other.
                Label(WatchPrecision.label(result.spot.locationPrecision, areaName: result.spot.locationAreaName),
                      systemImage: WatchPrecision.symbol(result.spot.locationPrecision))
                    .accessibilityIdentifier("watch-precision")
                if result.spot.isAreaApproximate {
                    Text(ApproximateLocation.detailNote(scope: result.spot.locationAreaScope)).font(.footnote).foregroundStyle(.secondary)
                } else if let note = WatchPrecision.uncertainNote(result.spot.locationPrecision) {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                Label(evidence(result.spot), systemImage: evidenceSymbol(result.spot))
                    .accessibilityIdentifier("watch-evidence")
                Text(freshness(result)).font(.footnote)
                if model.snapshotIsOld {
                    Text("Saved data is old. Open iPhone app to refresh.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if #available(watchOS 11.4, *), let url = WatchNavigation.walkingURL(for: result.spot) {
                    Link(ApproximateLocation.navigationTitle(precision: result.spot.locationPrecision, scope: result.spot.locationAreaScope), destination: url)
                        .accessibilityIdentifier("watch-directions")
                }
                Text(WatchNavigation.fallback(hasLocation: result.distanceMeters.isFinite && model.latitude != nil))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Details") {
                Text("Paper: \(support(result.spot.supportsPaper)) · Heated: \(support(result.spot.supportsHeated))")
                Text("Access: \(accessLabel(result.spot))")
                Text("Follow posted signs, on-site rules, and local law. Unknown details are not confirmation.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            // ADR-0013: confirmations are sent from iPhone, where App Attest, the report terms and the review notice
            // live. The Watch only says where to do it; it has no report form and sends nothing.
            // v1.0 Release compiles iPhone reports off (ReportFeature), so pointing there would send people to
            // a feature that does not exist; Debug keeps the hint alongside the Debug-only iPhone report flow.
            #if DEBUG
            Section("On-site check") {
                Text(result.spot.existenceTier == "communityReported"
                     ? "Reported by one user and waiting for confirmation. If it is here, confirm it on iPhone."
                     : "To confirm it is still here or report a change, open this place on iPhone.")
                    .font(.footnote)
            }
            #endif
            Section("Source") {
                if !(model.snapshot?.sources(for: result.spot).isEmpty ?? true) {
                    Text("MannerPath processing").font(.headline)
                    Text(verbatim: SourceAttributionPresentation.modificationNotice)
                        .font(.footnote)
                        .accessibilityIdentifier("sourceModificationNotice")
                }
                ForEach(model.snapshot?.sources(for: result.spot) ?? [], id: \.self) { source in
                    Text(source.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? String(localized: "Source name unavailable") : source.displayName)
                    if let attribution = source.attributionText { Text(attribution).font(.footnote) }
                    if let license = source.licenseName { Text(license).font(.footnote) }
                    if let url = SourceAttributionPresentation.licenseURL(source.licenseURL) {
                        Link("Open license information", destination: url)
                            .accessibilityIdentifier("sourceLicenseLink")
                    } else if let rawURL = source.licenseURL, !rawURL.isEmpty {
                        Text(verbatim: rawURL).font(.footnote)
                    }
                }
                if result.spot.sourceIDs.isEmpty { Text("Source details unavailable") }
            }
        }
        .navigationTitle(name(result.spot))
    }

    private func name(_ spot: WatchSpot) -> String { spot.name ?? type(spot.spotType) }
    private func type(_ value: String) -> String {
        switch value {
        case "designatedOutdoorArea": String(localized: "Designated outdoor area")
        case "publicSmokingRoom": String(localized: "Public smoking room")
        case "facilitySmokingRoom": String(localized: "Facility smoking room")
        case "ashtray": String(localized: "Ashtray location")
        case "smokingPermittedVenue": String(localized: "Smoking-permitted venue")
        default: String(localized: "Unknown physical type")
        }
    }
    private func access(_ value: String) -> String {
        switch value {
        case "public": String(localized: "Public")
        case "customerOnly": String(localized: "Customers only")
        case "facilityOnly": String(localized: "Facility only")
        default: String(localized: "Unknown")
        }
    }
    private func support(_ value: String) -> String {
        value == "yes" ? String(localized: "Confirmed") : value == "no" ? String(localized: "Not supported") : String(localized: "Unknown")
    }
    private func distance(_ result: WatchRankedSpot) -> String {
        ApproximateLocation.distance(distance(result.distanceMeters), approximate: result.spot.isAreaApproximate)
    }
    private func distance(_ meters: Double) -> String {
        meters < 1_000 ? String(localized: "\(Int(meters.rounded())) m") :
            String(localized: "\((meters / 1_000).formatted(.number.precision(.fractionLength(1)))) km")
    }
    private func bearing(_ result: WatchRankedSpot) -> String {
        guard result.distanceMeters > max(model.accuracyMeters ?? 0, 1) else {
            return String(localized: "Direction uncertain within location accuracy")
        }
        return String(localized: "\(Int(result.bearingDegrees.rounded()))° clockwise from north")
    }
    private func freshness(_ result: WatchRankedSpot) -> String {
        guard let days = result.verificationAgeDays else { return String(localized: "Verification date unknown") }
        if days == 0 { return String(localized: "Verified less than a day ago") }
        if days == 1 { return String(localized: "Verified 1 day ago") }
        return String(localized: "Verified \(days) days ago")
    }
    // One short line: the type, and the access condition only when it restricts who may use the place.
    private func summary(_ spot: WatchSpot) -> String {
        let restricted = spot.accessDetail == "ticketedUsersOnly" || ["customerOnly", "facilityOnly"].contains(spot.accessType)
        return restricted ? "\(type(spot.spotType)) · \(accessLabel(spot))" : type(spot.spotType)
    }
    private func accessLabel(_ spot: WatchSpot) -> String {
        spot.accessDetail == "ticketedUsersOnly" ? String(localized: "Ticket holders only") : access(spot.accessType)
    }
    // A seal only for confirmed evidence, so an unconfirmed or unknown row never looks confirmed.
    private func evidenceSymbol(_ spot: WatchSpot) -> String {
        switch spot.existenceTier {
        case "official", "operator", "communityVerified": "checkmark.seal"
        case "communityReported": "person.crop.circle.badge.questionmark"
        default: "questionmark.circle"
        }
    }
    private func evidence(_ spot: WatchSpot) -> String {
        switch spot.existenceTier {
        case "official": String(localized: "Officially confirmed")
        case "operator": String(localized: "Confirmed by the operator")
        case "communityVerified": String(localized: "Confirmed by users")
        case "communityReported": String(localized: "User report · unconfirmed")
        default: String(localized: "Confirmation status unknown")
        }
    }
}
