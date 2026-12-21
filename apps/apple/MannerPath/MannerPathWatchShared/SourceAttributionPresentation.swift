import Foundation

nonisolated enum SourceAttributionPresentation {
    static var modificationNotice: String {
        String(localized: "MannerPath extracts and normalizes smoking-place data from the original sources. Some access conditions and opening hours may be treated conservatively; unknown conditions are not confirmation.")
    }

    /// Both licence fields absent is the shape of a reviewed fact reference (ADR-0018 D-R): no open licence, facts only.
    /// A licence URL without a name is incomplete metadata and stays "Unknown", never presented as a fact reference.
    static func licenseLabel(name: String?, url: String?) -> String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return name }
        let hasURL = !(url?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasURL ? String(localized: "Unknown") : String(localized: "None (published facts only)")
    }

    static func licenseURL(_ rawURL: String?) -> URL? {
        guard let rawURL, !rawURL.isEmpty,
              rawURL.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              let components = URLComponents(string: rawURL),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }
}
