import Foundation
import CoreGraphics
import ColorSync
import UndercurrentCore

struct Gamma: Codable {
    let id: CGDirectDisplayID
    let uuid: String
    let red: [Float]
    let green: [Float]
    let blue: [Float]
    var mirrorSource: CGDirectDisplayID? = nil

    static func uuidFor(_ id: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func read(_ id: CGDirectDisplayID) throws -> Gamma {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 0 else { throw AppFailure.message("显示器 \(id) 不支持 Gamma 表。") }
        var red = [Float](repeating: 0, count: Int(capacity))
        var green = red, blue = red
        var count: UInt32 = 0
        let result = CGGetDisplayTransferByTable(id, capacity, &red, &green, &blue, &count)
        guard result == .success, count > 0 else {
            throw AppFailure.message("读取显示器 \(id) 失败：\(result.rawValue)")
        }
        return Gamma(id: id, uuid: uuidFor(id), red: Array(red.prefix(Int(count))),
                     green: Array(green.prefix(Int(count))), blue: Array(blue.prefix(Int(count))),
                     mirrorSource: CGDisplayMirrorsDisplay(id))
    }

    var peak: Float { max(red.max() ?? 0, green.max() ?? 0, blue.max() ?? 0) }

    var currentID: CGDirectDisplayID? {
        if CGDisplayIsOnline(id) != 0, Self.uuidFor(id) == uuid { return id }
        return (try? DisplayManager.enabledDisplays())?.first { Self.uuidFor($0) == uuid }
    }

    func apply(black: Bool) throws {
        guard let target = currentID else { return }
        guard !red.isEmpty, red.count == green.count, red.count == blue.count else {
            throw AppFailure.message("显示器 \(target) 的恢复备份无效。")
        }
        let zero = [Float](repeating: 0, count: red.count)
        let result = CGSetDisplayTransferByTable(target, UInt32(red.count),
            black ? zero : red, black ? zero : green, black ? zero : blue)
        guard result == .success else { throw AppFailure.message("设置显示器 \(target) 失败：\(result.rawValue)") }
    }
}

final class DisplayManager: DisplayControlling {
    struct ProtectedBackup: Codable { let displays: [Gamma] }
    var protectNextBlackout = false
    private(set) var protectedBackup = false
    private var saved: [Gamma] = []
    private let backupURL: URL
    private var deferredURL: URL { backupURL.appendingPathExtension("deferred") }
    var isDark: Bool { !saved.isEmpty }

    init(backupURL: URL = AppPaths.gammaBackup) { self.backupURL = backupURL }

    static func enabledDisplays() throws -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else {
            throw AppFailure.message("无法读取已连接的显示器。")
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else {
            throw AppFailure.message("无法枚举显示器。")
        }
        // Include hardware mirrors as well as independently drawable displays.
        return ids.prefix(Int(count)).filter { CGDisplayIsActive($0) != 0 || CGDisplayIsInMirrorSet($0) != 0 }
    }

    func recoverIfNeeded() throws {
        guard FileManager.default.fileExists(atPath: backupURL.path) else { return }
        let data = try Data(contentsOf: backupURL)
        if let backup = try? JSONDecoder().decode(ProtectedBackup.self, from: data) {
            saved = backup.displays
            protectedBackup = true
            return
        }
        saved = try JSONDecoder().decode([Gamma].self, from: data)
        try restore()
    }

    func darken() throws {
        guard !isDark else { return }
        let snapshots = try Self.enabledDisplays().map { try Gamma.read($0) }
        guard !snapshots.isEmpty, snapshots.allSatisfy({ $0.peak > 0 && !$0.uuid.isEmpty }) else {
            throw AppFailure.message("没有可用的显示器亮度基线。")
        }
        if protectNextBlackout, Set(snapshots.map(\.uuid)).count != snapshots.count {
            throw AppFailure.message("无法唯一识别所有显示器，请检查镜像设置。")
        }
        let data = protectNextBlackout
            ? try JSONEncoder().encode(ProtectedBackup(displays: snapshots))
            : try JSONEncoder().encode(snapshots)
        try data.write(to: backupURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)
        protectedBackup = protectNextBlackout
        saved = snapshots
        do {
            for gamma in saved { try gamma.apply(black: true) }
            if protectedBackup, try !blackoutIntact() {
                throw AppFailure.message("无法确认所有显示器的 Gamma 已归零。")
            }
            appLog("BLACK: \(saved.count) displays")
        } catch {
            do { try restore() } catch { appLog("Blackout rollback failed: \(error)") }
            throw error
        }
    }

    func restore() throws {
        guard isDark else { return }
        if protectedBackup {
            try restoreProtected()
            return
        }
        var failures: [String] = []
        for gamma in saved {
            do { try gamma.apply(black: false) }
            catch { failures.append(error.localizedDescription) }
        }
        if !failures.isEmpty {
            CGDisplayRestoreColorSyncSettings()
            let restored = saved.allSatisfy { gamma in
                guard let id = gamma.currentID else { return true }
                return ((try? Gamma.read(id).peak) ?? 0) > 0
            }
            guard restored else {
                // Retain the backup for a later retry or startup recovery.
                throw AppFailure.message("亮度恢复失败，恢复备份已保留：" + failures.joined(separator: "；"))
            }
            appLog("RESTORED using ColorSync fallback: " + failures.joined(separator: "; "))
        }
        saved = []
        try? FileManager.default.removeItem(at: backupURL)
        appLog("RESTORED: display gamma")
    }

    func blackoutIntact() throws -> Bool {
        guard isDark, try !topologyChanged() else { return false }
        return try saved.allSatisfy {
            let current = try Gamma.read($0.id)
            return current.uuid == $0.uuid && current.mirrorSource == $0.mirrorSource && current.peak == 0
        }
    }

    // Never reset ColorSync globally or overwrite a new nonzero profile.
    private func restoreProtected() throws {
        let ids = try Self.enabledDisplays()
        let offline = saved.filter { gamma in !ids.contains { Gamma.uuidFor($0) == gamma.uuid } }
        if !offline.isEmpty {
            var deferred = try readDeferred()
            deferred.removeAll { old in offline.contains { $0.uuid == old.uuid } }
            try writeDeferred(deferred + offline)
        }
        let pending = restoreMatching(saved.filter { gamma in !offline.contains { $0.uuid == gamma.uuid } }, ids: ids)
        if !pending.isEmpty {
            try JSONEncoder().encode(ProtectedBackup(displays: pending)).write(to: backupURL, options: .atomic)
            saved = pending
            throw AppFailure.message("部分显示器尚未恢复，请检查显示设置后再按黑屏快捷键。")
        }
        try FileManager.default.removeItem(at: backupURL)
        saved = []
        protectedBackup = false
    }

    // An authorized restore can finish for connected monitors while a detached
    // monitor retains its own baseline. Never apply these during a new blackout.
    func retryDeferred() throws {
        guard !isDark else { return }
        let deferred = try readDeferred()
        guard !deferred.isEmpty else { return }
        let pending = restoreMatching(deferred, ids: try Self.enabledDisplays())
        if pending.count != deferred.count { try writeDeferred(pending) }
    }

    private func readDeferred() throws -> [Gamma] {
        guard FileManager.default.fileExists(atPath: deferredURL.path) else { return [] }
        return try JSONDecoder().decode([Gamma].self, from: Data(contentsOf: deferredURL))
    }

    private func writeDeferred(_ values: [Gamma]) throws {
        if values.isEmpty { try FileManager.default.removeItem(at: deferredURL) }
        else { try JSONEncoder().encode(values).write(to: deferredURL, options: .atomic) }
    }

    private func restoreMatching(_ values: [Gamma], ids: [CGDirectDisplayID]) -> [Gamma] {
        var pending: [Gamma] = []
        for gamma in values {
            let matches = ids.filter { Gamma.uuidFor($0) == gamma.uuid }
            guard matches.count == 1, let id = matches.first else {
                pending.append(gamma)
                continue
            }
            do {
                let current = try Gamma.read(id)
                if current.peak > 0 { continue }
                guard current.red.count == gamma.red.count else {
                    pending.append(gamma)
                    continue
                }
                try gamma.apply(black: false)
                if try Gamma.read(id).peak == 0 { pending.append(gamma) }
            } catch { pending.append(gamma) }
        }
        return pending
    }

    func topologyChanged() throws -> Bool {
        guard isDark else { return false }
        let ids = try Self.enabledDisplays()
        return Set(ids) != Set(saved.map(\.id)) || saved.contains { Gamma.uuidFor($0.id) != $0.uuid }
    }

    func reapplyBlackout() throws {
        guard isDark else { return }
        for gamma in saved { try gamma.apply(black: true) }
    }

    func readings() -> [[String: Any]] {
        ((try? Self.enabledDisplays()) ?? []).map { id in
            let gamma = try? Gamma.read(id)
            return ["id": id, "peak": gamma?.peak ?? -1, "samples": gamma?.red.count ?? 0]
        }
    }
}
