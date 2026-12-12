import Foundation

public struct ApplicationCandidate {
    public let target: ApplicationTarget
    public let isRunning: Bool
    public init(target: ApplicationTarget, isRunning: Bool) { self.target = target; self.isRunning = isRunning }
}

public struct ApplicationSelection {
    public enum Filter: Int { case running, all, selected }
    private var selected: [String: ApplicationTarget] = [:]
    public init(targets: [ApplicationTarget] = []) {
        for target in targets { selected[target.bundleID] = target }
    }
    public var count: Int { selected.count }
    public var targets: [ApplicationTarget] {
        selected.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    public func contains(_ id: String) -> Bool { selected[id] != nil }
    public mutating func toggle(_ target: ApplicationTarget) {
        if contains(target.bundleID) { selected.removeValue(forKey: target.bundleID) }
        else { selected[target.bundleID] = target }
    }
    public func filtered(_ candidates: [ApplicationCandidate], query: String, filter: Filter) -> [ApplicationCandidate] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return candidates.filter {
            (filter != .running || $0.isRunning) && (filter != .selected || contains($0.target.bundleID))
                && (query.isEmpty || $0.target.name.localizedCaseInsensitiveContains(query)
                    || $0.target.bundleID.localizedCaseInsensitiveContains(query))
        }.sorted { $0.target.name.localizedStandardCompare($1.target.name) == .orderedAscending }
    }
}
