import Foundation

public struct ApplicationTarget: Codable, Hashable {
    public let bundleID: String
    public let name: String
    public init(bundleID: String, name: String) { self.bundleID = bundleID; self.name = name }
}

public enum DurationUnit: String, Codable { case minutes, hours, seconds
    public var multiplier: Double { self == .hours ? 3600 : (self == .minutes ? 60 : 1) }
    public var title: String { self == .hours ? "小时" : (self == .minutes ? "分钟" : "秒") }
}

public struct DurationChoice: Codable, Equatable {
    public let value: Double
    public let unit: DurationUnit
    public let isCustom: Bool
    public init(value: Double, unit: DurationUnit, isCustom: Bool = false) {
        self.value = value; self.unit = unit; self.isCustom = isCustom
    }
    public var seconds: Double { value * unit.multiplier }
    public var label: String { String(format: "%g", value) + " " + unit.title }
}

public enum SessionPolicy: Equatable, Codable {
    case indefinite
    case duration(seconds: TimeInterval, label: String)
    case application(bundleID: String, name: String)
    case applications([ApplicationTarget])

    public var title: String {
        switch self {
        case .indefinite: return "无限期"
        case .duration(_, let label): return label
        case .application(_, let name): return "当 \(name) 正在运行时"
        case .applications(let apps): return apps.count == 1 ? "当 \(apps[0].name) 正在运行时" : "App（\(apps.count) 个）"
        }
    }

    public var kind: String {
        switch self {
        case .indefinite: return "indefinite"
        case .duration: return "duration"
        case .application, .applications: return "application"
        }
    }

    public var applicationTargets: [ApplicationTarget] {
        switch self {
        case .application(let id, let name): return [.init(bundleID: id, name: name)]
        case .applications(let apps): return apps
        default: return []
        }
    }
}

public enum SessionEndReason: String {
    case manual, expired, applicationQuit, systemSleep, applicationExit
}

public struct ActiveSession {
    public let policy: SessionPolicy
    public let startedAt: Date
    public let expiresAt: Date?
    public let deadline: TimeInterval?
    public let durationChoice: DurationChoice?

    public func remaining(at elapsedTime: TimeInterval) -> TimeInterval? {
        deadline.map { max(0, $0 - elapsedTime) }
    }
}

public enum SessionError: LocalizedError {
    case invalidDuration
    case applicationNotRunning(String)
    case invalidApplications
    case configurationDisabled

    public var errorDescription: String? {
        switch self {
        case .invalidDuration: return "请输入大于零的有效时长，最长支持 365 天。"
        case .applicationNotRunning(let name): return "\(name) 当前没有运行，请先打开该 App。"
        case .invalidApplications: return "请至少选择一个有效的 App。"
        case .configurationDisabled: return "请先开启防休眠总开关，再修改保持方式。"
        }
    }
}

public protocol SessionClock: AnyObject {
    var now: Date { get }
    var elapsedTime: TimeInterval { get }
}

public final class ContinuousSessionClock: SessionClock {
    private let origin = ContinuousClock.now
    public init() {}
    public var now: Date { Date() }
    public var elapsedTime: TimeInterval {
        let components = origin.duration(to: ContinuousClock.now).components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
