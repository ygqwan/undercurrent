import Darwin
import Foundation

// Keep login.framework loaded for the lifetime of the resolved function.
// This private symbol can disappear on a future macOS release.
enum NativeScreenLock {
    typealias LockFunction = @convention(c) () -> Void
    static let function: LockFunction? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login",
                                   RTLD_NOW | RTLD_LOCAL),
              let symbol = dlsym(library, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: LockFunction.self)
    }()

    static func invoke(_ function: LockFunction?) -> Bool {
        guard let function else { return false }
        function()
        return true
    }
}

// Isolate the undocumented call so a hang or crash cannot take down the
// blackout controller. Normal return does not establish graphical lock state.
@MainActor final class ScreenLockRequest {
    private var current: Process?

    func run(completion: @escaping (Bool) -> Void) {
        guard current == nil, let executable = Bundle.main.executableURL else { completion(false); return }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["--request-system-lock"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.current === process else { return }
                self.current = nil
                completion(process.terminationReason == .exit && process.terminationStatus == 0)
            }
        }
        current = process
        do { try process.run() }
        catch { current = nil; completion(false); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak process] in
            guard let self, let process, self.current === process else { return }
            self.current = nil
            if process.isRunning { process.terminate() }
            completion(false)
        }
    }
}
