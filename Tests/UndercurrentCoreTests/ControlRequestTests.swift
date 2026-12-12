import XCTest
@testable import UndercurrentCore

final class ControlRequestTests: XCTestCase {
    func testAutoLockControlIsIndependentOfSleepAndBlackout() throws {
        let allow = try ControlRequest.parse(["--auto-lock", "allow"])
        XCTAssertEqual(allow.action, .autoLock)
        XCTAssertEqual(allow.autoLockAllowed, true)
        XCTAssertNil(allow.policy)
        XCTAssertNil(allow.blackout)
        XCTAssertEqual(try ControlRequest.parse(["--auto-lock", "prevent"]).autoLockAllowed, false)
        XCTAssertThrowsError(try ControlRequest.parse(["--auto-lock", "toggle"]))
    }
    func testMinutesAndHoursAreConvertedToSeconds() throws {
        XCTAssertEqual(try ControlRequest.parse(["--start", "minutes", "5"]).policy,
                       .duration(seconds: 300, label: "5 分钟"))
        XCTAssertEqual(try ControlRequest.parse(["--start", "hours", "2"]).policy,
                       .duration(seconds: 7200, label: "2 小时"))
    }

    func testIndependentBlackoutCommands() throws {
        let on = try ControlRequest.parse(["--blackout", "on"])
        XCTAssertEqual(on.action, .blackout)
        XCTAssertEqual(on.blackout, true)
        XCTAssertNil(on.policy)
        XCTAssertEqual(try ControlRequest.parse(["--blackout", "off"]).blackout, false)
        XCTAssertNil(try ControlRequest.parse(["--start", "indefinite"]).blackout)
    }

    func testApplicationAndIndefiniteCommands() throws {
        XCTAssertEqual(try ControlRequest.parse(["--start", "indefinite"]).policy, .indefinite)
        XCTAssertEqual(try ControlRequest.parse(["--start", "app", "test.app"]).policy,
                       .application(bundleID: "test.app", name: "test.app"))
        XCTAssertEqual(try ControlRequest.parse(["--end"]).action, .end)
    }

    func testInvalidAndCoupledCommandsAreRejected() {
        for args in [[String](), ["--start"], ["--start", "minutes", "nan"],
                     ["--start", "minutes", "-1"], ["--start", "hours", "1e300"],
                     ["--start", "app", ""], ["--blackout", "unknown"], ["--end", "extra"],
                     ["--start", "minutes", "30", "--blackout"]] {
            XCTAssertThrowsError(try ControlRequest.parse(args))
        }
    }

    func testRequestRoundTripPreservesIndependentActions() throws {
        let original = try ControlRequest.parse(["--blackout", "on"])
        let recovered = try JSONDecoder().decode(ControlRequest.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(recovered.action, .blackout)
        XCTAssertEqual(recovered.blackout, true)
        XCTAssertNil(recovered.policy)
    }

    func testConfigureDoesNotMeanStartAndCarriesTheKeepingMethod() throws {
        let request = try ControlRequest.parse(["--configure", "hours", "2"])
        XCTAssertEqual(request.action, .configure)
        XCTAssertEqual(request.policy, .duration(seconds: 7200, label: "2 小时"))
        XCTAssertEqual(request.durationChoice, DurationChoice(value: 2, unit: .hours))
        XCTAssertEqual(try ControlRequest.parse(["--enable"]).action, .enable)
        XCTAssertEqual(try ControlRequest.parse(["--disable"]).action, .disable)
        XCTAssertThrowsError(try ControlRequest.parse(["--configure"]))
    }
}
