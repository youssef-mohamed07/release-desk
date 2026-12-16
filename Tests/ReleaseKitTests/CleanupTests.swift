import Foundation
import Testing
@testable import ReleaseKit

private func scratch() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cleanup-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private func folder(_ url: URL, bytes: Int = 4096) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try Data(count: bytes).write(to: url.appendingPathComponent("file.bin"))
}

@Test func oldBuildsKeepThisVersionAndBusyFolders() throws {
    let root = try scratch()
    defer { try? FileManager.default.removeItem(at: root) }
    let ios = root.appendingPathComponent("build/ios/release-desk")
    for name in ["1.0.0-1", "1.0.0-2", "1.0.0-3", "1.1.0-4"] { try folder(ios.appendingPathComponent(name)) }
    try folder(root.appendingPathComponent("build/macos/release-desk/1.0.0-1"))
    try Data().write(to: ios.appendingPathComponent("stray.txt"))

    let busy: Set<String> = [ios.appendingPathComponent("1.1.0-4").standardizedFileURL.path]
    let old = BuildCleanup.oldBuilds(in: root, platform: "ios", keep: "1.0.0-3", busy: busy)
    #expect(Set(old.map(\.lastPathComponent)) == ["1.0.0-1", "1.0.0-2"])

    let result = BuildCleanup.remove(old)
    #expect(result.removed.count == 2)
    #expect(result.bytes >= 8192)
    #expect(FileManager.default.fileExists(atPath: ios.appendingPathComponent("1.0.0-3").path))
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("build/macos/release-desk/1.0.0-1").path))
}

@Test func oldBuildsOfAProjectWithoutAny() throws {
    let root = try scratch()
    defer { try? FileManager.default.removeItem(at: root) }
    #expect(BuildCleanup.oldBuilds(in: root, platform: "macos", keep: "1.0.0-1").isEmpty)
}

@Test func cloudBundlesMatchOnlyTheirPrefix() throws {
    let tmp = try scratch()
    defer { try? FileManager.default.removeItem(at: tmp) }
    for name in ["ReleaseDesk-aab-1", "ReleaseDesk-aab-2", "ReleaseDesk-ABCD", "other"] { try folder(tmp.appendingPathComponent(name)) }
    let busy: Set<String> = [tmp.appendingPathComponent("ReleaseDesk-aab-2").standardizedFileURL.path]
    #expect(BuildCleanup.cloudBundles(in: tmp, busy: busy).map(\.lastPathComponent) == ["ReleaseDesk-aab-1"])
}
