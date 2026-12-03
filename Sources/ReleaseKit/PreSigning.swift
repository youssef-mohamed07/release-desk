import Foundation

/// The rules of the ad-hoc pre-sign that comes before cloud signing. Export
/// signs with the entitlements of the archived signature, so a bundle that is
/// pre-signed without them ships without them; on a device, an extension
/// without its App Groups then reads a container of its own.
public enum PreSigning {

    /// `codesign` arguments for one archived framework or extension. An
    /// extension gets the entitlements file its Xcode target names; the paths
    /// in `entitlementsByBundleID` are relative to `ios/`.
    public static func arguments(for bundle: URL, bundleID: String?, entitlementsByBundleID: [String: String], projectRoot: URL) -> [String] {
        guard bundle.pathExtension == "appex", let bundleID, let file = entitlementsByBundleID[bundleID] else { return ["-f", "-s", "-"] }
        return ["-f", "-s", "-", "--entitlements", projectRoot.appendingPathComponent("ios/\(file)").path]
    }

    /// CFBundleIdentifier of a built bundle, read from its Info.plist.
    public static func bundleID(of bundle: URL) -> String? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return plist["CFBundleIdentifier"] as? String
    }

    /// What a signature left out of the entitlements a target asked for: whole
    /// keys, and groups missing from a key that made it.
    public static func gaps(expected: [String: Any], signed: [String: Any]) -> [String] {
        var gaps: [String] = []
        for key in expected.keys.sorted() {
            guard let have = signed[key] else { gaps.append(key); continue }
            if let wanted = expected[key] as? [String], let signedGroups = have as? [String] {
                gaps += wanted.filter { !signedGroups.contains($0) }.map { "\(key) missing \($0)" }
            }
        }
        return gaps
    }

    /// The extensions embedded in an app: `PlugIns/*.appex`, by name.
    public static func extensions(in app: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: app.appendingPathComponent("PlugIns"), includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "appex" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// What a bundle's signature carries, for the log: one entry per key.
    public static func signedSummary(of bundle: URL) async -> String? {
        guard let plist = await signedEntitlements(of: bundle) else { return nil }
        return plist.keys.sorted().map { key in
            let short = key.replacingOccurrences(of: "com.apple.developer.", with: "")
            if let groups = plist[key] as? [Any] { return "\(short) (\(groups.count))" }
            if let value = plist[key] as? String, key == "aps-environment" { return "\(short)=\(value)" }
            if let flag = plist[key] as? Bool { return "\(short)=\(flag)" }
            return short
        }.joined(separator: ", ")
    }

    /// For each extension whose Xcode target names an entitlements file, the
    /// entitlements its signature does not carry, as sentences naming the bundle.
    public static func lostEntitlements(inExtensionsOf app: URL, entitlementsByBundleID: [String: String], projectRoot: URL) async -> [String] {
        var lost: [String] = []
        for bundle in extensions(in: app) {
            guard let id = bundleID(of: bundle), let file = entitlementsByBundleID[id],
                  let data = try? Data(contentsOf: projectRoot.appendingPathComponent("ios/\(file)")),
                  let wanted = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { continue }
            // A signature with no entitlements at all reads as empty, not as unknown.
            let missing = gaps(expected: wanted, signed: (await signedEntitlements(of: bundle)) ?? [:])
            if !missing.isEmpty { lost.append("\(bundle.lastPathComponent) ships without \(missing.joined(separator: ", "))") }
        }
        return lost
    }

    /// The entitlements a bundle's signature carries, read with codesign;
    /// nil when it names none.
    private static func signedEntitlements(of bundle: URL) async -> [String: Any]? {
        guard let xml = try? await Shell.capture("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", bundle.path]),
              let start = xml.range(of: "<?xml") else { return nil }
        return try? PropertyListSerialization.propertyList(from: Data(xml[start.lowerBound...].utf8), format: nil) as? [String: Any]
    }
}
