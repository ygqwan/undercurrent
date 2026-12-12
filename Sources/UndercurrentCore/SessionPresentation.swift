import Foundation

public struct SessionPresentation {
    public enum Branch { case indefinite, minutes, hours, applications }
    public let session: ActiveSession?
    public let remaining: TimeInterval?
    public let runningCount: Int
    public let configuration: WakeConfiguration?
    public init(session: ActiveSession?, remaining: TimeInterval?, runningCount: Int, configuration: WakeConfiguration? = nil) {
        self.session = session; self.remaining = remaining; self.runningCount = runningCount
        self.configuration = configuration
    }
    private var selectedPolicy: SessionPolicy? { configuration?.policy ?? session?.policy }
    private var selectedChoice: DurationChoice? { configuration?.durationChoice ?? session?.durationChoice }
    public var branch: Branch? {
        guard let policy = selectedPolicy else { return nil }
        switch policy {
        case .indefinite: return .indefinite
        case .application, .applications: return .applications
        case .duration:
            switch selectedChoice?.unit {
            case .minutes: return .minutes
            case .hours: return .hours
            default: return nil
            }
        }
    }
    public var header: String {
        guard let session else { return "休眠 · 关闭" }
        if let remaining { return "休眠 · 剩余 " + Self.clockText(remaining) }
        let apps = session.policy.applicationTargets
        if apps.count == 1 { return "休眠 · \(apps[0].name) 运行中" }
        if apps.count > 1 { return "休眠 · \(apps.count) 个 App，\(runningCount) 个运行中" }
        return "休眠 · 无限期"
    }
    public var conditionTitle: String {
        guard let policy = selectedPolicy else { return "保持方式" }
        let apps = policy.applicationTargets
        if apps.count == 1 { return "保持方式：\(apps[0].name) 运行期间" }
        return "保持方式：" + policy.title
    }
    public var applicationTitle: String {
        let count = selectedPolicy?.applicationTargets.count ?? 0
        return count > 0 ? "当 App 正在运行时（\(count) 个）…" : "当 App 正在运行时…"
    }
    public func selects(_ choice: DurationChoice) -> Bool { selectedChoice == choice }
    public var runningStatus: String {
        session == nil ? "已关闭" : header.replacingOccurrences(of: "休眠 · ", with: "已开启 · ")
    }
    public static func clockText(_ duration: TimeInterval) -> String {
        let seconds = Int(max(0, ceil(duration)))
        return String(format: "%02ld:%02ld:%02ld", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    public static func minuteClockText(_ duration: TimeInterval) -> String {
        guard duration.isFinite else { return "—" }
        let minutes = Int(max(0, ceil(duration / 60)))
        if minutes < 60 { return "\(minutes)分钟" }
        let hours = minutes / 60, remainder = minutes % 60
        return remainder == 0 ? "\(hours)小时" : "\(hours)小时\(remainder)分钟"
    }
    public static func nextMinuteChange(after remaining: TimeInterval) -> TimeInterval? {
        guard remaining.isFinite, remaining > 0 else { return nil }
        let minutes = ceil(remaining / 60)
        return max(0.02, remaining - (minutes - 1) * 60 + 0.01)
    }
}
