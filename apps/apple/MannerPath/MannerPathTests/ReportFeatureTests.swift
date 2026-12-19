import Foundation
import Testing
@testable import MannerPath

struct ReportFeatureTests {
    @Test func onlyAnExplicitYesEnablesReports() {
        let key = ReportFeature.infoKey
        #expect(ReportFeature.isEnabled(info: [key: "YES"]))
        #expect(ReportFeature.isEnabled(info: [key: true]))
        // Missing, unresolved, empty and malformed values are all off.
        for info: [String: Any]? in [nil, [:], [key: ""], [key: "$(MANNERPATH_REPORTS_ENABLED)"], [key: "NO"],
                                     [key: "yes"], [key: "1"], [key: 1], [key: false]] {
            #expect(!ReportFeature.isEnabled(info: info))
        }
    }

    /// Off builds get no API client: availability never becomes `.available`, so submit, resend, App Attest and the
    /// install ID (all behind that guard in ReportModel.submitOnce) cannot run, and nothing is fetched.
    @Test @MainActor func disabledCompositionNeverBecomesAvailableOrCreatesAnInstallID() async {
        let defaults = UserDefaults.standard
        let installKey = "MannerPathReportInstallID"
        let before = defaults.string(forKey: installKey)
        let model = ReportComposition.makeModel(enabled: false)
        await model.refreshAvailability()
        #expect(model.availability == .unknown)
        await model.submit()
        #expect(model.availability == .unknown)
        #expect(defaults.string(forKey: installKey) == before)
    }
}
