import XCTest
@testable import UndercurrentCore

final class LegacyDataMigrationTests: XCTestCase {
    private var home: URL!
    private var defaults: UserDefaults!
    private var legacyDomain: String!
    private var newDomain: String!
    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("undercurrent-migration-" + UUID().uuidString)
        defaults = UserDefaults(suiteName: "undercurrent.test." + UUID().uuidString)!
        legacyDomain = "undercurrent.test.old." + UUID().uuidString
        newDomain = "undercurrent.test.new." + UUID().uuidString
        try FileManager.default.createDirectory(at: oldSupport, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: legacyDomain)
        defaults.removePersistentDomain(forName: newDomain)
        try FileManager.default.removeItem(at: home)
    }
    private var oldSupport: URL { home.appendingPathComponent("Library/Application Support/DisplayToggle") }
    private var newSupport: URL { home.appendingPathComponent("Library/Application Support/undercurrent") }
    private func migrate() throws -> LegacyDataMigration.Report {
        try LegacyDataMigration.prepare(home: home, defaults: defaults, legacyDomain: legacyDomain, newDomain: newDomain)
    }
    func testFilesAndShortcutPreferencesMigrateWithoutRemovingLegacyData() throws {
        for name in ["wake-usage.json", "wake-configuration.json", "gamma-backup.json", "status.json"] {
            try Data(name.utf8).write(to: oldSupport.appendingPathComponent(name))
        }
        let shortcut = Data("shortcut".utf8)
        defaults.setPersistentDomain(["toggleShortcut": shortcut, "selectedApplications": Data("apps".utf8), "unrelated": true], forName: legacyDomain)
        let report = try migrate()
        XCTAssertEqual(report.files, 3)
        XCTAssertEqual(report.preferences, 2)
        XCTAssertEqual(try Data(contentsOf: newSupport.appendingPathComponent("wake-usage.json")), Data("wake-usage.json".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldSupport.appendingPathComponent("wake-usage.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: newSupport.appendingPathComponent("status.json").path))
        XCTAssertEqual(defaults.persistentDomain(forName: newDomain)?["toggleShortcut"] as? Data, shortcut)
        XCTAssertNil(defaults.persistentDomain(forName: newDomain)?["unrelated"])
    }
    func testExistingNewSettingsArePreserved() throws {
        try FileManager.default.createDirectory(at: newSupport, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: oldSupport.appendingPathComponent("wake-usage.json"))
        try Data("new".utf8).write(to: newSupport.appendingPathComponent("wake-usage.json"))
        defaults.setPersistentDomain(["toggleShortcut": Data("old".utf8)], forName: legacyDomain)
        defaults.setPersistentDomain(["toggleShortcut": Data("new".utf8)], forName: newDomain)
        let report = try migrate()
        XCTAssertEqual(report.files, 0)
        XCTAssertEqual(report.preferences, 0)
        XCTAssertEqual(try Data(contentsOf: newSupport.appendingPathComponent("wake-usage.json")), Data("new".utf8))
        XCTAssertEqual(defaults.persistentDomain(forName: newDomain)?["toggleShortcut"] as? Data, Data("new".utf8))
    }
    func testMigrationRunsOnlyOnce() throws {
        try Data("old".utf8).write(to: oldSupport.appendingPathComponent("wake-usage.json"))
        _ = try migrate()
        try FileManager.default.removeItem(at: newSupport.appendingPathComponent("wake-usage.json"))
        XCTAssertTrue(try migrate().alreadyComplete)
        XCTAssertFalse(FileManager.default.fileExists(atPath: newSupport.appendingPathComponent("wake-usage.json").path))
    }
}
