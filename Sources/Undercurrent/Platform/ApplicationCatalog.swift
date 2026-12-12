import AppKit
import UndercurrentCore

struct InstalledApplication {
    let target: ApplicationTarget
    let url: URL?
}

final class ApplicationCatalog {
    private var installed: [InstalledApplication] = []
    func load(_ completion: @escaping ([InstalledApplication]) -> Void) {
        completion(merged())
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let roots = [URL(fileURLWithPath: "/Applications"),
                         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
                         URL(fileURLWithPath: "/System/Applications")]
            var entries: [InstalledApplication] = []
            for root in roots {
                guard let enumerator = FileManager.default.enumerator(at: root,
                    includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
                for case let url as URL in enumerator where url.pathExtension.lowercased() == "app" {
                    guard self != nil else { return }
                    enumerator.skipDescendants()
                    // Avoid retaining a Bundle and its localized resources for every installed app.
                    guard let info = CFBundleCopyInfoDictionaryForURL(url as CFURL) as? [String: Any],
                          let id = info["CFBundleIdentifier"] as? String, id != AppPaths.bundleID,
                          info["LSBackgroundOnly"] as? Bool != true else { continue }
                    let name = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
                    entries.append(.init(target: .init(bundleID: id, name: name), url: url))
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.installed = entries
                completion(self.merged())
            }
        }
    }
    func merged() -> [InstalledApplication] {
        var byID: [String: InstalledApplication] = [:]
        for entry in installed where byID[entry.target.bundleID] == nil { byID[entry.target.bundleID] = entry }
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, id != AppPaths.bundleID, !app.isTerminated,
                  app.activationPolicy != .prohibited else { continue }
            byID[id] = .init(target: .init(bundleID: id, name: app.localizedName ?? id), url: app.bundleURL)
        }
        return Array(byID.values)
    }
}
