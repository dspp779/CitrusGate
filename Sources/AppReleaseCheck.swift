import Foundation

/// Finds a newer published CitrusGate Legacy. Legacy cannot use Sparkle, which
/// needs macOS 12, so it only points to the download page.
enum AppReleaseCheck {
    struct Release: Equatable {
        let version: String
    }

    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/dspp779/CitrusGate/releases/latest")!
    static let downloadPage = URL(string: "https://github.com/dspp779/CitrusGate/releases/latest")!
    static let legacyAssetPrefix = "CitrusGate-Legacy-"
    static let checkInterval: TimeInterval = 24 * 60 * 60

    /// The release, or nil when it is a draft, a prerelease, has a tag that is not
    /// a plain version, or carries no Legacy download.
    static func release(fromJSON data: Data) -> Release? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["draft"] as? Bool != true, object["prerelease"] as? Bool != true,
              let tag = object["tag_name"] as? String,
              let assets = object["assets"] as? [[String: Any]],
              assets.contains(where: { ($0["name"] as? String)?.hasPrefix(legacyAssetPrefix) == true })
        else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return components(version) == nil ? nil : Release(version: version)
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        guard var new = components(candidate), var old = components(current) else { return false }
        let count = max(new.count, old.count)
        new += Array(repeating: 0, count: count - new.count)
        old += Array(repeating: 0, count: count - old.count)
        return old.lexicographicallyPrecedes(new)
    }

    /// A last check in the future means the clock changed, so check again.
    static func isDue(lastCheck: Date?, now: Date) -> Bool {
        guard let lastCheck = lastCheck else { return true }
        let elapsed = now.timeIntervalSince(lastCheck)
        return elapsed < 0 || elapsed >= checkInterval
    }

    private static func components(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { part -> Int? in
            part.isEmpty || !part.utf8.allSatisfy({ (48...57).contains($0) }) ? nil : Int(part)
        }
        let numbers = parts.compactMap { $0 }
        return numbers.count == parts.count ? numbers : nil
    }
}
