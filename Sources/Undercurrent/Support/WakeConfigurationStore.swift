import Foundation
import UndercurrentCore

enum WakeConfigurationStore {
    private static let url = AppPaths.support.appendingPathComponent("wake-configuration.json")
    static func load() -> WakeConfiguration {
        guard let data = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(WakeConfiguration.self, from: data),
              let normalized = try? configuration.normalized() else { return .init() }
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
