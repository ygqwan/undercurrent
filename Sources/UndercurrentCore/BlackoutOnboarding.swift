import Foundation

/// Partial progress belongs to the current introduction; only completion is persisted.
public final class BlackoutOnboardingState {
    public private(set) var isCompleted: Bool
    public private(set) var shortcutAvailable = false
    public enum PracticePhase { case awaitingBlackout, awaitingRestore, restored }
    public private(set) var phase = PracticePhase.awaitingBlackout
    public var practiceCompleted: Bool { phase == .restored }
    public private(set) var acknowledged = false
    public var onChange: (() -> Void)?

    public init(isCompleted: Bool = false) { self.isCompleted = isCompleted }
    private var guideIsOpen = false
    public var canEnterBlackout: Bool { isCompleted && shortcutAvailable && !guideIsOpen }
    public func setGuideOpen(_ open: Bool) {
        guideIsOpen = open
        resetPractice()
    }
    public var canAcknowledge: Bool { practiceCompleted && shortcutAvailable }
    public var canComplete: Bool { canAcknowledge && acknowledged }

    public func updateShortcutAvailability(_ available: Bool) {
        guard shortcutAvailable != available else { return }
        shortcutAvailable = available
        if !available { phase = .awaitingBlackout; acknowledged = false }
        onChange?()
    }
    public func resetPractice() {
        phase = .awaitingBlackout
        acknowledged = false
        onChange?()
    }
    public func recordShortcutRelease() {
        guard shortcutAvailable else { return }
        phase = phase == .awaitingRestore ? .restored : .awaitingRestore
        acknowledged = false
        onChange?()
    }
    public func acknowledge(_ value: Bool) {
        acknowledged = value && canAcknowledge
        onChange?()
    }
    /// Persist first so a failed write never unlocks the feature.
    @discardableResult
    public func complete(persist: () throws -> Void) throws -> Bool {
        guard canComplete else { return false }
        try persist()
        isCompleted = true
        onChange?()
        return true
    }
}

public enum BlackoutConsentStore {
    private struct Record: Codable {
        let version: Int
        let completedAt: Date
        let shortcut: String
    }
    public static func isCompleted(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url), let record = try? JSONDecoder().decode(Record.self, from: data) else { return false }
        return record.version == 1 && !record.shortcut.isEmpty
    }
    public static func save(at url: URL, shortcut: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Record(version: 1, completedAt: Date(), shortcut: shortcut)).write(to: url, options: .atomic)
    }
}
