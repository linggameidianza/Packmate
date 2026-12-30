import AppKit

/// Information read from the `.app` bundle selected by the user.
struct AppBundleInfo {
    let url: URL
    let name: String
    let version: String
    let build: String
    let bundleIdentifier: String
    let minimumSystemVersion: String
    let copyright: String
    /// Category from `LSApplicationCategoryType`, e.g. "Developer Tools".
    let category: String?
    let icon: NSImage
    var sizeInBytes: Int64?

    init?(url: URL) {
        guard url.pathExtension.lowercased() == "app", let bundle = Bundle(url: url) else { return nil }
        let info = bundle.infoDictionary ?? [:]

        self.url = url
        name = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        version = info["CFBundleShortVersionString"] as? String ?? "1.0"
        build = info["CFBundleVersion"] as? String ?? "-"
        bundleIdentifier = bundle.bundleIdentifier ?? "-"
        minimumSystemVersion = info["LSMinimumSystemVersion"] as? String ?? "-"
        copyright = info["NSHumanReadableCopyright"] as? String ?? ""
        category = (info["LSApplicationCategoryType"] as? String).map { identifier in
            identifier
                .replacingOccurrences(of: "public.app-category.", with: "")
                .split(separator: "-")
                .map { $0.capitalized }
                .joined(separator: " ")
        }
        icon = NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Computes the total bundle size on a background thread.
    nonisolated static func directorySize(of url: URL) async -> Int64 {
        await Task.detached(priority: .utility) {
            computeSize(of: url)
        }.value
    }

    private nonisolated static func computeSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: Set(keys))
            total += Int64(values?.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
