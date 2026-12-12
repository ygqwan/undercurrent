import Foundation
import UndercurrentCore

enum WakeConfigurationStore {
    private static let url = AppPaths.support.appendingPathComponent("wake-configuration.json")
    private static let lockURL = AppPaths.support.appendingPathComponent("lock-configuration.json")
    static func loadLock() -> WakeConfiguration {
        let choice = DurationChoice(value: 30, unit: .minutes)
        return read(lockURL) ?? .init(policy: .duration(seconds: choice.seconds, label: choice.label), durationChoice: choice)
    }
    static func saveLock(_ value: WakeConfiguration) {
        do { try JSONEncoder().encode(value).write(to: lockURL, options: .atomic) }
        catch { appLog("Lock rule save failed: \(error)") }
    }
    static func load() -> WakeConfiguration { read(url) ?? .init() }
    private static func read(_ url: URL) -> WakeConfiguration? {
        guard let data = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(WakeConfiguration.self, from: data),
              let normalized = try? configuration.normalized() else { return nil }
        return normalized
    }
    static func write(_ configuration: WakeConfiguration) throws {
        try JSONEncoder().encode(configuration).write(to: url, options: .atomic)
    }
    static func save(_ configuration: WakeConfiguration) {
        do { try write(configuration) }
        catch { appLog("Keeping method save failed: \(error)") }
    }
}
