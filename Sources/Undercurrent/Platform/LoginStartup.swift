import Foundation

struct LoginStartup {
    private let agentURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/\(AppPaths.bundleID).plist")
    private var disabledURL: URL { URL(fileURLWithPath: agentURL.path + ".disabled") }
    var isEnabled: Bool { FileManager.default.fileExists(atPath: agentURL.path) }
    var isInstalled: Bool { isEnabled || FileManager.default.fileExists(atPath: disabledURL.path) }
    var canManage: Bool { isInstalled || Bundle.main.bundleURL.pathExtension == "app" }

    func setEnabled(_ enabled: Bool) throws {
        guard enabled != isEnabled else { return }
        if enabled, !FileManager.default.fileExists(atPath: disabledURL.path) {
            guard let executable = Bundle.main.executableURL, Bundle.main.bundleURL.pathExtension == "app" else {
                throw AppFailure.message("请从已安装的 undercurrent.app 设置开机自启动。")
            }
            let record: [String: Any] = ["Label": AppPaths.bundleID, "ProgramArguments": [executable.path],
                                       "RunAtLoad": true, "KeepAlive": ["SuccessfulExit": false],
                                       "LimitLoadToSessionType": "Aqua", "ProcessType": "Interactive"]
            try FileManager.default.createDirectory(at: agentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: record, format: .xml, options: 0).write(to: agentURL, options: .atomic)
            return
        }
        // launchd discovers .plist files at login; this leaves the current session running.
        try FileManager.default.moveItem(at: enabled ? disabledURL : agentURL,
                                        to: enabled ? agentURL : disabledURL)
    }
}
