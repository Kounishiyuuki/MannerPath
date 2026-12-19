import Foundation

/// Build-time switch for the whole report capability (ADR-0022, release gate §4). v1.0 Release ships with it off:
/// no report entry point, no report config fetch, no App Attest, no install ID and no resend. Saved drafts stay on
/// disk untouched until a build turns it on. Only an explicit `YES` enables it; a missing, unresolved or malformed
/// value is off, so a misconfigured build can never start collecting.
enum ReportFeature {
    static let infoKey = "MannerPathReportsEnabled"

    static func isEnabled(info: [String: Any]?) -> Bool {
        switch info?[infoKey] {
        case let flag as Bool: flag
        case let text as String: text == "YES"
        default: false
        }
    }

    static let isEnabled = isEnabled(info: Bundle.main.infoDictionary)
}
