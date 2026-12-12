import Foundation
import CoreGraphics
import IOKit

// Passive validation: read idle time, session lock state and assertion owners;
// never synthesize input, change system settings or unlock the desktop.
let arguments = Array(CommandLine.arguments.dropFirst())
let probe = arguments.first == "--probe"
let maximum = probe ? 0 : (arguments.first.flatMap(Double.init) ?? 600)
let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/undercurrent/status.json")
let origin = ProcessInfo.processInfo.systemUptime
var independentSince: Double?
var maxIdle: Double = 0
var samples: [[String: Any]] = []
var passed = false

func sample() -> [String: Any] {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
    var idle: Double?
    if service != 0 {
        if let number = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber {
            idle = number.doubleValue / 1_000_000_000
        }
        IOObjectRelease(service)
    }
    let console = CGSessionCopyCurrentDictionary() as? [String: Any]
    let onConsole = console?["kCGSSessionOnConsoleKey"] as? Bool ?? console?["CGSSessionOnConsoleKey"] as? Bool
    let locked = console?["CGSSessionScreenIsLocked"] as? Bool ?? (onConsole == true ? false : nil)
    let state = (try? Data(contentsOf: support)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    let pid = state["pid"] as? Int ?? 0
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
    process.arguments = ["-g", "assertions"]
    process.standardOutput = pipe
    try? process.run()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    process.waitUntilExit()
    let lines = output.components(separatedBy: .newlines).filter { $0.contains("pid ") }
    let own = lines.filter { $0.contains("pid \(pid)(undercurrent)") }
    let others = lines.filter { $0.contains("PreventUserIdleDisplaySleep") && !$0.contains("pid \(pid)(undercurrent)") }
    return ["elapsedSeconds": Int(ProcessInfo.processInfo.systemUptime - origin), "idleSeconds": idle as Any? ?? NSNull(),
            "locked": locked as Any? ?? NSNull(), "onConsole": onConsole as Any? ?? NSNull(),
            "wakeEnabled": state["wakeEnabled"] as Any? ?? NSNull(), "allowsAutoLock": state["allowsAutoLock"] as Any? ?? NSNull(),
            "systemAssertion": own.contains { $0.contains("PreventUserIdleSystemSleep") },
            "displayAssertion": own.contains { $0.contains("PreventUserIdleDisplaySleep") },
            "otherDisplayOwners": others]
}

repeat {
    let row = sample()
    samples.append(row)
    let now = ProcessInfo.processInfo.systemUptime
    let idle = row["idleSeconds"] as? Double ?? 0
    maxIdle = max(maxIdle, idle)
    let valid = row["locked"] as? Bool == false && row["onConsole"] as? Bool == true
        && row["wakeEnabled"] as? Bool == true && row["allowsAutoLock"] as? Bool == false
        && row["systemAssertion"] as? Bool == true && row["displayAssertion"] as? Bool == true
        && (row["otherDisplayOwners"] as? [String] ?? ["unknown"]).isEmpty
    if valid { if independentSince == nil { independentSince = now } }
    else { independentSince = nil }
    if probe || samples.count % 3 == 1 {
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        print(String(data: data, encoding: .utf8)!)
        fflush(stdout)
    }
    if probe { break }
    if row["locked"] as? Bool == true { break }
    if valid, let independentSince, now - independentSince >= 330, idle >= 330 { passed = true; break }
    if now - origin >= maximum { break }
    Thread.sleep(forTimeInterval: 10)
} while true

if !probe {
    let lockObserved = samples.contains { $0["locked"] as? Bool == true }
    let status = passed ? "passed" : (lockObserved ? "lock_observed" : "inconclusive")
    let report: [String: Any] = ["passed": passed, "status": status, "maxIdleSeconds": maxIdle,
                               "elapsedSeconds": Int(ProcessInfo.processInfo.systemUptime - origin), "samples": samples]
    let output = URL(fileURLWithPath: "build/verification/idle-wake.json")
    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: output, options: .atomic)
    print(passed ? "PASS: independent wake protection remained active past the 300-second idle threshold without lock"
          : (lockObserved ? "LOCK OBSERVED: inspect build/verification/idle-wake.json"
                          : "INCONCLUSIVE: continuous idle conditions were not met; inspect build/verification/idle-wake.json"))
}
