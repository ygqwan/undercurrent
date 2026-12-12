import Foundation

enum AppPaths {
    static let bundleID = "com.ygqwan.undercurrent"
    static let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/undercurrent", isDirectory: true)
    static let gammaBackup = support.appendingPathComponent("gamma-backup.json")
    static let status = support.appendingPathComponent("status.json")
    static let blackoutConsent = support.appendingPathComponent("blackout-consent.json")
}

enum AppFailure: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}

func appLog(_ message: String) {
    fputs("\(ISO8601DateFormatter().string(from: Date())) \(message)\n", stderr)
}
