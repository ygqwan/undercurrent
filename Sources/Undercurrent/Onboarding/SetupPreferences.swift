import Foundation
import UndercurrentCore

struct SetupPreferences: Equatable {
    var configuration: WakeConfiguration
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
    private let login: LoginStartup

    init(session: WakeSessionController, login: LoginStartup) {
        self.session = session
        self.login = login
    }

    var current: SetupPreferences {
        .init(configuration: session.defaultConfiguration, launchAtLogin: login.isEnabled)
    }

    func commit(original: SetupPreferences, draft: SetupPreferences, shortcut: String) throws {
        let before = current
        let changeRule = original.configuration != draft.configuration
        let changeLogin = original.launchAtLogin != draft.launchAtLogin
        let rule = try draft.configuration.normalized()
        do {
            if changeRule { try WakeConfigurationStore.write(rule) }
            if changeLogin { try login.setEnabled(draft.launchAtLogin) }
            try BlackoutConsentStore.save(at: AppPaths.blackoutConsent, shortcut: shortcut)
        } catch {
            if changeRule { try WakeConfigurationStore.write(before.configuration) }
            if changeLogin { try login.setEnabled(before.launchAtLogin) }
            throw error
        }
        if changeRule { try session.setDefaultConfiguration(rule) }
    }
}

