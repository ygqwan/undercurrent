import Foundation

enum BlackoutUsageStore {
    private struct Record: Codable { let accumulatedCount: Int }
    private static let url = AppPaths.support.appendingPathComponent("blackout-usage.json")

    static func load() -> Int {
        guard let data = try? Data(contentsOf: url), let record = try? JSONDecoder().decode(Record.self, from: data) else { return 0 }
        return max(0, record.accumulatedCount)
    }

    static func save(_ count: Int) {
        do { try JSONEncoder().encode(Record(accumulatedCount: count)).write(to: url, options: .atomic) }
        catch { appLog("Blackout count checkpoint failed: \(error)") }
    }
}
