import Foundation
import Testing
@testable import ReleaseKit

private func tempProject() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rd-defines-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Test func noDartDefineFileAddsNothing() throws {
    let root = try tempProject()
    var recipe = IOSRecipe()
    #expect(try recipe.dartDefineArgs(in: root).isEmpty)
    recipe.dartDefineFile = "   "
    #expect(try recipe.dartDefineArgs(in: root).isEmpty)
}

@Test func dartDefineFileBecomesAnAbsoluteFlutterArgument() throws {
    let root = try tempProject()
    try Data(#"{"API_URL":"https://example.test"}"#.utf8).write(to: root.appendingPathComponent(".app.local.json"))
    var recipe = IOSRecipe()
    recipe.dartDefineFile = ".app.local.json"
    let args = try recipe.dartDefineArgs(in: root)
    #expect(args == ["--dart-define-from-file=\(root.appendingPathComponent(".app.local.json").standardizedFileURL.path)"])
}

@Test func missingDartDefineFileStopsTheRelease() throws {
    let root = try tempProject()
    var recipe = IOSRecipe()
    recipe.dartDefineFile = "missing.json"
    #expect(throws: ReleaseError.self) { try recipe.dartDefineArgs(in: root) }
    recipe.dartDefineFile = "."  // a folder is not a settings file
    #expect(throws: ReleaseError.self) { try recipe.dartDefineArgs(in: root) }
}

@Test func recipesWithoutDartDefineFileStillDecode() throws {
    let json = #"{"exportOptions":"ios/ExportOptions.plist","entitlements":"ios/Runner/Runner.entitlements","cloudSigning":true,"writeBuildNumber":true,"groupIDs":[],"submitForReview":true,"locales":["ar-SA","en-US"]}"#
    let r = try JSONDecoder().decode(IOSRecipe.self, from: Data(json.utf8))
    #expect(r.dartDefineFile == nil)
    var withFile = r
    withFile.dartDefineFile = ".app.local.json"
    let back = try JSONDecoder().decode(IOSRecipe.self, from: JSONEncoder().encode(withFile))
    #expect(back.dartDefineFile == ".app.local.json")
}
