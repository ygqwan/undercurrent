import Foundation

public enum LegacyDataMigration {
    public struct Report {
        public let files: Int
        public let preferences: Int
        public let alreadyComplete: Bool
    }
    public static func prepare(home: URL, defaults: UserDefaults,
                               legacyDomain: String, newDomain: String) throws -> Report {
        let oldSupport = home.appendingPathComponent("Library/Application Support/DisplayToggle", isDirectory: true)
        let newSupport = home.appendingPathComponent("Library/Application Support/undercurrent", isDirectory: true)
        let marker = newSupport.appendingPathComponent("migration-v1.complete")
        if FileManager.default.fileExists(atPath: marker.path) {
            return Report(files: 0, preferences: 0, alreadyComplete: true)
        }
        try FileManager.default.createDirectory(at: newSupport, withIntermediateDirectories: true)
        var files = 0
        for name in ["gamma-backup.json", "wake-usage.json", "wake-configuration.json"] {
            let source = oldSupport.appendingPathComponent(name)
            let destination = newSupport.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: source.path), !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.copyItem(at: source, to: destination)
                files += 1
            }
        }
        let oldPreferences = defaults.persistentDomain(forName: legacyDomain) ?? [:]
        var newPreferences = defaults.persistentDomain(forName: newDomain) ?? [:]
        var preferences = 0
        for key in ["toggleShortcut", "selectedApplications"] where newPreferences[key] == nil {
            if let value = oldPreferences[key] { newPreferences[key] = value; preferences += 1 }
        }
        if preferences > 0 { defaults.setPersistentDomain(newPreferences, forName: newDomain) }
        try Data("undercurrent migration complete\n".utf8).write(to: marker, options: .atomic)
        return Report(files: files, preferences: preferences, alreadyComplete: false)
    }
}
