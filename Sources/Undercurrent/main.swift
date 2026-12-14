import AppKit
import UndercurrentCore

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--check-system-lock"] {
    exit(NativeScreenLock.function == nil ? 1 : 0)
}
if arguments == ["--request-system-lock"] {
    exit(NativeScreenLock.invoke(NativeScreenLock.function) ? 0 : 1)
}
if arguments == ["--probe"] {
    do {
        for id in try DisplayManager.enabledDisplays() {
            let gamma = try Gamma.read(id)
            print("display=\(id) samples=\(gamma.red.count) peak=\(gamma.peak)")
        }
        exit(0)
    } catch { fputs(error.localizedDescription + "\n", stderr); exit(1) }
}
if !arguments.isEmpty {
    do {
        let request: ControlRequest
        if arguments.count == 2, arguments[0] == "--resume-state" {
            request = try ControlRequest.fromSavedState(Data(contentsOf: URL(fileURLWithPath: arguments[1])))
        } else { request = try ControlRequest.parse(arguments) }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: AppPaths.bundleID).contains(where: { !$0.isTerminated }) else {
            throw AppFailure.message("undercurrent 尚未运行，请先打开应用。")
        }
        let data = try JSONEncoder().encode(request)
        DistributedNotificationCenter.default().postNotificationName(.init(AppPaths.bundleID + ".command"),
            object: nil, userInfo: ["request": data], deliverImmediately: true)
        exit(0)
    } catch { fputs(error.localizedDescription + "\n", stderr); exit(1) }
}

if NSRunningApplication.runningApplications(withBundleIdentifier: AppPaths.bundleID)
    .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }) { exit(0) }
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
