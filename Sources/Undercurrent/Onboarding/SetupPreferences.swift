import Foundation
import UndercurrentCore

struct SetupPreferences: Equatable {
    var configuration: WakeConfiguration
    var options: WakeOptions
    var launchAtLogin: Bool
}

protocol SetupPreferenceEditing {
    var current: SetupPreferences { get }
    func commit(original: SetupPreferences, draft: SetupPreferences, shortcut: String) throws
}

/// Setup edits a draft. Commit only fields edited in the assistant so unrelated
/// changes from the menu or CLI survive a guide left open in the background.
final class SetupPreferencesController: SetupPreferenceEditing {
    private let session: WakeSessionController
    private let wake: WakeController
    private let login: LoginStartup
    private(set) var defaultOptions: WakeOptions

    init(session: WakeSessionController, wake: WakeController, login: LoginStartup) {
        self.session = session
        self.wake = wake
        self.login = login
        defaultOptions = wake.options
    }

    var current: SetupPreferences {
        .init(configuration: session.defaultConfiguration, options: defaultOptions, launchAtLogin: login.isEnabled)
    }

    func setSessionOptions(_ options: WakeOptions) throws {
        let old = wake.options
        try wake.setOptions(options)
        do { try WakeOptionsStore.save(options) }
        catch { try wake.setOptions(old); throw error }
        defaultOptions = options
    }

    func sessionStateChanged() {
        // No assertion is held once the session has ended.
        if !session.isEnabled { try? wake.setOptions(defaultOptions) }
    }

    func commit(original: SetupPreferences, draft: SetupPreferences, shortcut: String) throws {
        let before = current
        let changeRule = original.configuration != draft.configuration
        let changeLock = original.options != draft.options
        let changeLogin = original.launchAtLogin != draft.launchAtLogin
        let rule = try draft.configuration.normalized()
        do {
            if changeRule { try WakeConfigurationStore.write(rule) }
            if changeLock { try WakeOptionsStore.save(draft.options) }
            if changeLogin { try login.setEnabled(draft.launchAtLogin) }
            try BlackoutConsentStore.save(at: AppPaths.blackoutConsent, shortcut: shortcut)
        } catch {
            if changeRule { try WakeConfigurationStore.write(before.configuration) }
            if changeLock { try WakeOptionsStore.save(before.options) }
            if changeLogin { try login.setEnabled(before.launchAtLogin) }
            throw error
        }
        if changeLock { defaultOptions = draft.options }
        if changeRule { try session.setDefaultConfiguration(rule) }
        sessionStateChanged()
    }
}

