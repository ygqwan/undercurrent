import Foundation

public struct ControlRequest: Codable {
    public enum Action: String, Codable { case start, end, toggle, restore, status, blackout, about, chooseApps, configure, enable, disable, resume, showMenu, autoLock }
    public let action: Action
    public let policy: SessionPolicy?
    public let blackout: Bool?
    public var durationChoice: DurationChoice?
    public var lockSnapshot: Data?
    public var resumeEnabled: Bool?
    public var resumeStartedAt: Date?
    public var resumeExpiresAt: Date?
    public var nextDefault: WakeConfiguration?
    public var resumeWaiting: Bool?
    public var resumeBlackout: Bool?
    public var autoLockAllowed: Bool?

    public init(action: Action, policy: SessionPolicy? = nil, blackout: Bool? = nil) {
        self.action = action
        self.policy = policy
        self.blackout = blackout
    }

    public static func parse(_ arguments: [String]) throws -> ControlRequest {
        if arguments.count == 2, arguments[0] == "--auto-lock", ["allow", "prevent"].contains(arguments[1]) {
            var request = ControlRequest(action: .autoLock)
            request.autoLockAllowed = arguments[1] == "allow"
            return request
        }
        if arguments.first == "--configure" {
            var parameters = arguments
            parameters[0] = "--start"
            let parsed = try parse(parameters)
            var request = ControlRequest(action: .configure, policy: parsed.policy)
            request.durationChoice = parsed.durationChoice
            return request
        }
        if arguments.count == 1 {
            switch arguments[0] {
            case "--end": return .init(action: .end)
            case "--toggle": return .init(action: .toggle)
            case "--restore": return .init(action: .restore)
            case "--status": return .init(action: .status)
            case "--about": return .init(action: .about)
            case "--choose-apps": return .init(action: .chooseApps)
            case "--enable": return .init(action: .enable)
            case "--disable": return .init(action: .disable)
            case "--show-menu": return .init(action: .showMenu)
            default: break
            }
        }
        if arguments.count == 2, arguments[0] == "--blackout", ["on", "off"].contains(arguments[1]) {
            return .init(action: .blackout, blackout: arguments[1] == "on")
        }
        let parameters = arguments
        guard parameters.first == "--start" else { throw UsageError() }
        if parameters == ["--start", "indefinite"] {
            return .init(action: .start, policy: .indefinite)
        }
        if parameters.count >= 3, parameters[1] == "apps", parameters.dropFirst(2).allSatisfy({ !$0.isEmpty }) {
            return .init(action: .start, policy: .applications(parameters.dropFirst(2).map { .init(bundleID: $0, name: $0) }))
        }
        guard parameters.count == 3 else { throw UsageError() }
        if parameters[1] == "app", !parameters[2].isEmpty {
            return .init(action: .start, policy: .application(bundleID: parameters[2], name: parameters[2]))
        }
        let units: [String: (Double, String)] = ["seconds": (1, "秒"), "minutes": (60, "分钟"), "hours": (3600, "小时")]
        guard let (multiplier, label) = units[parameters[1]], let value = Double(parameters[2]),
              value.isFinite, value > 0, value * multiplier <= SessionManager.maximumDuration else { throw UsageError() }
        var request = ControlRequest(action: .start, policy: .duration(seconds: value * multiplier, label: "\(parameters[2]) \(label)"))
        request.durationChoice = DurationChoice(value: value, unit: DurationUnit(rawValue: parameters[1])!)
        return request
    }

    public struct UsageError: LocalizedError {
        public var errorDescription: String? {
            "用法：--start|--configure indefinite|minutes|hours|seconds|app|apps 参数；--enable；--disable；--end；--blackout on|off；--toggle；--restore；--status；--probe"
        }
    }

    public static func fromSavedState(_ data: Data) throws -> ControlRequest {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let configuration = root["configuration"] as? [String: Any],
              let kind = configuration["kind"] as? String else { throw UsageError() }
        let policy: SessionPolicy
        switch kind {
        case "indefinite": policy = .indefinite
        case "duration":
            guard let seconds = configuration["durationSeconds"] as? Double,
                  let title = configuration["title"] as? String else { throw UsageError() }
            policy = .duration(seconds: seconds, label: title)
        case "application":
            guard let apps = configuration["applications"] as? [[String: Any]] else { throw UsageError() }
            let targets = try apps.map { app -> ApplicationTarget in
                guard let id = app["bundleID"] as? String, let name = app["name"] as? String else { throw UsageError() }
                return .init(bundleID: id, name: name)
            }
            policy = .applications(targets)
        default: throw UsageError()
        }
        var request = ControlRequest(action: .resume, policy: policy)
        if let choice = configuration["durationChoice"] as? [String: Any],
           let value = choice["value"] as? Double, let rawUnit = choice["unit"] as? String,
           let unit = DurationUnit(rawValue: rawUnit) {
            request.durationChoice = DurationChoice(value: value, unit: unit, isCustom: choice["isCustom"] as? Bool ?? false)
        }
        let session = root["session"] as? [String: Any] ?? [:]
        if let lock = root["lockSession"] as? [String: Any] {
            request.lockSnapshot = try JSONSerialization.data(withJSONObject: lock)
        }
        request.resumeEnabled = root["wakeEnabled"] as? Bool ?? (session["active"] as? Bool ?? false)
        request.resumeBlackout = root["dark"] as? Bool
        request.autoLockAllowed = root["allowsAutoLock"] as? Bool
        request.resumeWaiting = root["waitingForApplication"] as? Bool
        if let next = root["nextWakeConfiguration"] {
            request.nextDefault = try JSONDecoder().decode(WakeConfiguration.self, from: JSONSerialization.data(withJSONObject: next))
        }
        let formatter = ISO8601DateFormatter()
        request.resumeStartedAt = (session["startedAt"] as? String).flatMap { formatter.date(from: $0) }
        request.resumeExpiresAt = (session["expiresAt"] as? String).flatMap { formatter.date(from: $0) }
        if kind == "duration", request.resumeEnabled == true,
           (request.resumeStartedAt == nil || request.resumeExpiresAt == nil) { throw UsageError() }
        return request
    }
}
