import Foundation
import UndercurrentCore

enum WakeOptionsStore {
    private static let url = AppPaths.support.appendingPathComponent("wake-options.json")
    static func load() -> WakeOptions {
        guard let data = try? Data(contentsOf: url), let options = try? JSONDecoder().decode(WakeOptions.self, from: data) else { return .init() }
        return options
    }
    static func save(_ options: WakeOptions) throws {
        try JSONEncoder().encode(options).write(to: url, options: .atomic)
    }
}
