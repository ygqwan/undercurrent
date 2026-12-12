import Foundation

public struct WakeConfiguration: Codable, Equatable {
    public let policy: SessionPolicy
    public let durationChoice: DurationChoice?
    public init(policy: SessionPolicy = .indefinite, durationChoice: DurationChoice? = nil) {
        self.policy = policy
        self.durationChoice = durationChoice
    }

    /// Configuration validation deliberately does not require an app to be running.
    public func normalized() throws -> WakeConfiguration {
        var policy = policy
        switch policy {
        case .indefinite:
            guard durationChoice == nil else { throw SessionError.invalidDuration }
        case .duration(let seconds, _):
            guard seconds.isFinite, seconds > 0, seconds <= SessionManager.maximumDuration else {
                throw SessionError.invalidDuration
            }
            if let choice = durationChoice {
                guard choice.seconds.isFinite, abs(choice.seconds - seconds) < 0.001 else {
                    throw SessionError.invalidDuration
                }
            }
        case .application(let id, _):
            guard !id.isEmpty, durationChoice == nil else { throw SessionError.invalidApplications }
        case .applications(let apps):
            guard !apps.isEmpty, apps.allSatisfy({ !$0.bundleID.isEmpty }), durationChoice == nil else {
                throw SessionError.invalidApplications
            }
            var seen = Set<String>()
            policy = .applications(apps.filter { seen.insert($0.bundleID).inserted })
        }
        return WakeConfiguration(policy: policy, durationChoice: durationChoice)
    }
}
