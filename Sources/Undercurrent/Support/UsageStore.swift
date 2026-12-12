import Foundation

enum UsageStore {
    private struct Record: Codable { let accumulatedSeconds: Double }
    private static let url = AppPaths.support.appendingPathComponent("wake-usage.json")
    private static let queue = DispatchQueue(label: "com.ygqwan.undercurrent.usage", qos: .utility)
    static func load() -> Double {
        guard let data = try? Data(contentsOf: url), let record = try? JSONDecoder().decode(Record.self, from: data),
              record.accumulatedSeconds.isFinite else { return 0 }
        return max(0, record.accumulatedSeconds)
    }
    static func save(_ seconds: Double) {
        queue.async {
            do { try JSONEncoder().encode(Record(accumulatedSeconds: seconds)).write(to: url, options: .atomic) }
            catch { appLog("Usage checkpoint failed: \(error)") }
        }
    }
    static func flush() { queue.sync {} }
}
