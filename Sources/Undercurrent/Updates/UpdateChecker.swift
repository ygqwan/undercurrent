import AppKit
import UndercurrentCore

/// Check only when the user asks; downloads and installation remain explicit.
final class UpdateChecker {
    private struct Release: Decodable {
        let tag_name: String
        let html_url: URL
        let draft: Bool
        let prerelease: Bool
    }
    private let session = URLSession(configuration: .ephemeral)
    private(set) var isChecking = false
    var onChange: (() -> Void)?

    func check() {
        guard !isChecking else { return }
        isChecking = true
        onChange?()
        var request = URLRequest(url: AppMetadata.releasesAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("undercurrent/" + AppMetadata.version, forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isChecking = false
                self.onChange?()
                let alert = NSAlert()
                let status = (response as? HTTPURLResponse)?.statusCode
                var download: URL?
                if error == nil, status == 404 {
                    alert.messageText = "暂无可用的正式版本"
                    alert.informativeText = "GitHub 暂未提供可访问的发布版本，请稍后重试。"
                } else if error == nil, status == 200, let data,
                          let release = try? JSONDecoder().decode(Release.self, from: data), !release.draft, !release.prerelease,
                          let latest = ReleaseVersion(release.tag_name), let current = ReleaseVersion(AppMetadata.version),
                          release.html_url.scheme == "https", release.html_url.host == "github.com",
                          release.html_url.path.hasPrefix("/ygqwan/undercurrent/releases/tag/") {
                    if latest > current {
                        alert.messageText = "发现新版本 " + release.tag_name
                        alert.informativeText = "当前版本：\(AppMetadata.version)\n打开 GitHub 下载页，下载后退出旧版并替换应用。你的设置和累计统计会保留。"
                        download = release.html_url
                    } else {
                        alert.messageText = "已是最新版本"
                        alert.informativeText = "当前版本：" + AppMetadata.version
                    }
                } else {
                    alert.messageText = "暂时无法检查更新"
                    alert.informativeText = "请检查网络后重试，也可以到 GitHub 发布页查看版本。"
                }
                if download != nil { alert.addButton(withTitle: "打开下载页"); alert.addButton(withTitle: "稍后") }
                else { alert.addButton(withTitle: "好") }
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn, let download { NSWorkspace.shared.open(download) }
            }
        }.resume()
    }
}
