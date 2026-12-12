import Foundation
import UndercurrentCore

enum SessionStatusSnapshot {
    static func append(to state: inout [String: Any], manager: SessionManager, configuration: WakeConfiguration, nextDefault: WakeConfiguration, formatter: ISO8601DateFormatter) {
        var configured: [String: Any] = ["kind": configuration.policy.kind, "title": configuration.policy.title]
        if !configuration.policy.applicationTargets.isEmpty {
            configured["applications"] = configuration.policy.applicationTargets.map { ["bundleID": $0.bundleID, "name": $0.name] }
        }
        if case .duration(let seconds, _) = configuration.policy { configured["durationSeconds"] = seconds }
        if let choice = configuration.durationChoice {
            configured["durationChoice"] = ["value": choice.value, "unit": choice.unit.rawValue, "isCustom": choice.isCustom]
        }
        state["configuration"] = configured
        if configuration != nextDefault, let data = try? JSONEncoder().encode(nextDefault) {
            state["nextWakeConfiguration"] = try? JSONSerialization.jsonObject(with: data)
        }
        if let session = manager.active {
            var details: [String: Any] = ["active": true, "kind": session.policy.kind,
                "title": session.policy.title,
                "startedAt": formatter.string(from: session.startedAt)]
            if let remaining = manager.remaining { details["remainingSeconds"] = remaining }
            if let expiresAt = session.expiresAt { details["expiresAt"] = formatter.string(from: expiresAt) }
            let targets = session.policy.applicationTargets
            if targets.count == 1 { details["bundleID"] = targets[0].bundleID }
            if !targets.isEmpty {
                details["applications"] = targets.map { ["bundleID": $0.bundleID, "name": $0.name, "running": ApplicationMonitor.isRunning($0.bundleID)] as [String: Any] }
                details["runningApplicationCount"] = manager.runningApplications.count
            }
            if let choice = session.durationChoice {
                details["durationChoice"] = ["value": choice.value, "unit": choice.unit.rawValue, "isCustom": choice.isCustom]
            }
            state["session"] = details
        } else {
            state["session"] = ["active": false, "lastEndReason": manager.lastEndReason?.rawValue ?? ""]
        }
    }
}
