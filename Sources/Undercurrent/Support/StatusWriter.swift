import Foundation

final class StatusWriter {
    private let queue = DispatchQueue(label: "com.ygqwan.undercurrent.status", qos: .utility)
    func write(_ state: [String: Any]) {
        queue.async {
            do { try JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys]).write(to: AppPaths.status, options: .atomic) }
            catch { appLog("Status write failed: \(error)") }
        }
    }
    func flush() { queue.sync {} }
}
