import Foundation

/// Finds and removes what earlier releases left on disk: the per-version
/// folders under `build/<ios|macos>/release-desk` (archive, export, .ipa or
/// .pkg) and app bundles downloaded from GitHub into the temporary folder.
public enum BuildCleanup {
    /// Prefix of the temporary folders that hold a cloud-built .aab.
    public static let cloudBundlePrefix = "ReleaseDesk-aab-"

    public struct Result: Sendable, Equatable {
        public var removed: [URL] = []
        public var bytes: Int64 = 0
        public var failed: [URL] = []
    }

    /// The version folders of `platform` ("ios" or "macos") in the project,
    /// except `keep` ("<version>-<build>") and any folder in `busy`.
    public static func oldBuilds(in root: URL, platform: String, keep: String, busy: Set<String> = []) -> [URL] {
        let dir = root.appendingPathComponent("build/\(platform)/release-desk", isDirectory: true)
        return folders(in: dir).filter { $0.lastPathComponent != keep && !busy.contains($0.standardizedFileURL.path) }
    }

    /// Cloud bundle folders in `tmp`, except any in `busy`.
    public static func cloudBundles(in tmp: URL = FileManager.default.temporaryDirectory, busy: Set<String> = []) -> [URL] {
        folders(in: tmp).filter {
            $0.lastPathComponent.hasPrefix(cloudBundlePrefix) && !busy.contains($0.standardizedFileURL.path)
        }
    }

    /// Deletes the folders and adds up the space they took.
    public static func remove(_ urls: [URL]) -> Result {
        var result = Result()
        for url in urls {
            let size = allocatedSize(of: url)
            do {
                try FileManager.default.removeItem(at: url)
                result.removed.append(url)
                result.bytes += size
            } catch {
                result.failed.append(url)
            }
        }
        return result
    }

    public static func allocatedSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in items {
            let v = try? item.resourceValues(forKeys: Set(keys))
            total += Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
        }
        return total
    }

    private static func folders(in dir: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }
}
