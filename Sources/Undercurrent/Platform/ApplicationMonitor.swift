import AppKit

enum ApplicationMonitor {
    static func isRunning(_ bundleID: String) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { !$0.isTerminated }
    }

    static var selectableApplications: [NSRunningApplication] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.filter { app in
            guard !app.isTerminated, app.activationPolicy == .regular,
                  let id = app.bundleIdentifier, id != AppPaths.bundleID else { return false }
            return seen.insert(id).inserted
        }.sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }
}
