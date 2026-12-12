import Foundation

/// View state belongs to the running app, even when About is closed.
enum UpdatePresentation: Equatable {
    case idle, checking, current
    case available(String)
    case downloading(received: UInt64, total: UInt64)
    case verifying, ready
    case failed(String)

    var percentage: Int? {
        guard case let .downloading(received, total) = self, total > 0 else { return nil }
        return Int(min(1, Double(received) / Double(total)) * 100)
    }

    var menuTitle: String {
        switch self {
        case .checking: return "正在检查更新…"
        case .available(let version): return "发现新版本 " + version + "…"
        case .downloading: return percentage.map { "下载更新 \($0)%…" } ?? "正在下载更新…"
        case .verifying: return "正在验证更新…"
        case .ready: return "更新已就绪…"
        default: return "检查更新…"
        }
    }

    var message: String {
        switch self {
        case .idle: return ""
        case .current: return "已是最新版本"
        case .downloading(let received, let total):
            let size = ByteCountFormatter()
            size.countStyle = .file
            func format(_ bytes: UInt64) -> String { size.string(fromByteCount: Int64(clamping: bytes)) }
            guard let percentage else { return "已下载 " + format(received) }
            return "正在下载 \(percentage)%　\(format(received)) / \(format(total))"
        case .failed(let detail): return detail
        case .ready: return "校验通过。请先退出旧版，再将应用拖到原安装位置。"
        default: return menuTitle
        }
    }

    var actionTitle: String? {
        switch self {
        case .checking, .downloading: return "取消"
        case .available: return "下载更新"
        case .ready: return "打开安装包"
        case .verifying: return nil
        case .failed: return "重试"
        default: return "检查更新"
        }
    }
}
