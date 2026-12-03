import Foundation
import Testing
@testable import ReleaseKit

// project.pbxproj as Xcode writes it: one buildSettings block per target and
// configuration, each naming its bundle and, when it has one, its entitlements.
private let pbxproj = """
		97C147031CF9000F007C117D /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				PRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp;
			};
			name = Debug;
		};
		97C147041CF9000F007C117D /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;
				PRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp;
			};
			name = Release;
		};
		D46DE9382EC9162B007F3F4A /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_ENTITLEMENTS = prayer_widgetExtensionExtension.entitlements;
				PRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp.prayerWidget;
			};
			name = Debug;
		};
		D46DE9392EC9162B007F3F4A /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_ENTITLEMENTS = prayer_widgetExtensionExtension.entitlements;
				PRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp.prayerWidget;
			};
			name = Release;
		};
		331C808B294A63AB00263BE5 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_ENTITLEMENTS = RunnerTests.entitlements;
				PRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp.RunnerTests;
			};
			name = Debug;
		};

"""

private func block(_ settings: String) -> String {
    """
    		AAAAAAAA /* Debug */ = {
    			isa = XCBuildConfiguration;
    			buildSettings = {
    \(settings)
    			};
    			name = Debug;
    		};

    """
}

@Test func entitlementsFilesArePairedWithTheirTargets() {
    let files = FlutterProject.entitlementsByBundleID(pbxproj: pbxproj)
    #expect(files == [
        "com.alheekmah.aqimApp": "Runner/Runner.entitlements",
        "com.alheekmah.aqimApp.prayerWidget": "prayer_widgetExtensionExtension.entitlements",
        "com.alheekmah.aqimApp.RunnerTests": "RunnerTests.entitlements",
    ])
}

@Test func aTargetWithoutEntitlementsIsLeftOut() {
    let files = FlutterProject.entitlementsByBundleID(pbxproj: block("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.alheekmah.aqimApp.noEntitlements;"))
    #expect(files.isEmpty)
}

@Test func srcRootPathsAreMadeRelative() {
    let files = FlutterProject.entitlementsByBundleID(pbxproj: block("""
        \t\t\t\tCODE_SIGN_ENTITLEMENTS = "$(SRCROOT)/Share/Share.entitlements";
        \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = "com.alheekmah.aqimApp.share";
        """))
    #expect(files == ["com.alheekmah.aqimApp.share": "Share/Share.entitlements"])
}

@Test func unresolvedBundleIDsAreLeftOut() {
    let files = FlutterProject.entitlementsByBundleID(pbxproj: block("""
        \t\t\t\tCODE_SIGN_ENTITLEMENTS = Share/Share.entitlements;
        \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = "$(APP_IDENTIFIER).share";
        """))
    #expect(files.isEmpty)
}

@Test func anExtensionIsPresignedWithItsEntitlementsFile() {
    let args = PreSigning.arguments(for: URL(fileURLWithPath: "/a/Runner.app/PlugIns/Widget.appex"), bundleID: "com.example.app.widget",
                                    entitlementsByBundleID: ["com.example.app.widget": "Widget/Widget.entitlements"], projectRoot: URL(fileURLWithPath: "/a"))
    #expect(args == ["-f", "-s", "-", "--entitlements", "/a/ios/Widget/Widget.entitlements"])
}

@Test func aFrameworkIsPresignedWithoutEntitlements() {
    let args = PreSigning.arguments(for: URL(fileURLWithPath: "/a/Runner.app/Frameworks/Flutter.framework"), bundleID: "com.example.app.widget",
                                    entitlementsByBundleID: ["com.example.app.widget": "Widget/Widget.entitlements"], projectRoot: URL(fileURLWithPath: "/a"))
    #expect(args == ["-f", "-s", "-"])
}

@Test func anExtensionOutsideTheProjectIsPresignedWithoutEntitlements() {
    let args = PreSigning.arguments(for: URL(fileURLWithPath: "/a/Runner.app/PlugIns/Other.appex"), bundleID: "com.other.app",
                                    entitlementsByBundleID: ["com.example.app.widget": "Widget/Widget.entitlements"], projectRoot: URL(fileURLWithPath: "/a"))
    #expect(args == ["-f", "-s", "-"])
}

@Test func droppedEntitlementKeysAreNamed() {
    let gaps = PreSigning.gaps(expected: ["com.apple.security.application-groups": ["group.a"], "aps-environment": "production"],
                               signed: ["aps-environment": "production"])
    #expect(gaps == ["com.apple.security.application-groups"])
}

@Test func droppedGroupsAreNamed() {
    let gaps = PreSigning.gaps(expected: ["com.apple.security.application-groups": ["group.a", "group.b"]],
                               signed: ["com.apple.security.application-groups": ["group.a"]])
    #expect(gaps == ["com.apple.security.application-groups missing group.b"])
}

@Test func nothingIsNamedWhenEverythingIsSigned() {
    let gaps = PreSigning.gaps(expected: ["com.apple.security.application-groups": ["group.a"], "aps-environment": "production"],
                               signed: ["application-identifier": "TEAM.com.example.app", "com.apple.security.application-groups": ["group.b", "group.a"],
                                        "aps-environment": "production", "get-task-allow": false])
    #expect(gaps.isEmpty)
}

@Test func bundleIDIsReadFromTheInfoPlist() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let bundle = dir.appendingPathComponent("Fake.appex")
    try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(PreSigning.bundleID(of: bundle) == nil)
    let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example.app.widget"], format: .xml, options: 0)
    try data.write(to: bundle.appendingPathComponent("Info.plist"))
    #expect(PreSigning.bundleID(of: bundle) == "com.example.app.widget")
}

// A real, ad-hoc signed extension: the signature is what the export keeps, so
// this is the check that stands between a lost entitlement and the upload.
@Test func anExtensionSignedWithoutItsGroupsIsCaught() async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let app = root.appendingPathComponent("Runner.app")
    let appex = app.appendingPathComponent("PlugIns/Widget.appex")
    try fm.createDirectory(at: appex, withIntermediateDirectories: true)
    try fm.createDirectory(at: root.appendingPathComponent("ios/Widget"), withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example.app.widget", "CFBundleExecutable": "Widget"], format: .xml, options: 0)
    try info.write(to: appex.appendingPathComponent("Info.plist"))
    try fm.copyItem(at: URL(fileURLWithPath: "/bin/ls"), to: appex.appendingPathComponent("Widget"))
    let entitlements = root.appendingPathComponent("ios/Widget/Widget.entitlements")
    try PropertyListSerialization.data(fromPropertyList: ["com.apple.security.application-groups": ["group.example"]], format: .xml, options: 0)
        .write(to: entitlements)
    let files = ["com.example.app.widget": "Widget/Widget.entitlements"]

    _ = try await Shell.capture("/usr/bin/codesign", ["-f", "-s", "-", appex.path])
    let lost = await PreSigning.lostEntitlements(inExtensionsOf: app, entitlementsByBundleID: files, projectRoot: root)
    #expect(lost == ["Widget.appex ships without com.apple.security.application-groups"])

    _ = try await Shell.capture("/usr/bin/codesign", ["-f", "-s", "-", "--entitlements", entitlements.path, appex.path])
    let kept = await PreSigning.lostEntitlements(inExtensionsOf: app, entitlementsByBundleID: files, projectRoot: root)
    #expect(kept.isEmpty)
}
