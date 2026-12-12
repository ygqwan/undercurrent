import XCTest
import AppKit
@testable import Undercurrent

final class UpdateTests: XCTestCase {
    private func asset(_ variant: String) -> UpdateRelease.Asset {
        let name = "undercurrent-1.0.1-macos-\(variant).dmg"
        return .init(name: name, browser_download_url: URL(string: "https://github.com/ygqwan/undercurrent/releases/download/v1.0.1/" + name)!,
                     size: 1876111, digest: "sha256:b3c99d2b84f59202d3156d74feca8d73d004696b659b64b587a594f18223feab")
    }

    private func release(_ assets: [UpdateRelease.Asset]) -> UpdateRelease {
        .init(tag_name: "v1.0.1", draft: false, prerelease: false, assets: assets)
    }

    func testRealReleaseSchemaAndProgress() throws {
        let data = Data("""
        {"tag_name":"v1.0.1","draft":false,"prerelease":false,"assets":[
          {"name":"undercurrent-1.0.1-macos-universal.dmg",
           "browser_download_url":"https://github.com/ygqwan/undercurrent/releases/download/v1.0.1/undercurrent-1.0.1-macos-universal.dmg",
           "size":1876111,"digest":"sha256:b3c99d2b84f59202d3156d74feca8d73d004696b659b64b587a594f18223feab"}]}
        """.utf8)
        let parsed = try JSONDecoder().decode(UpdateRelease.self, from: data)
        XCTAssertEqual(try parsed.update(from: "1.0"), asset("universal"))
        let state = UpdatePresentation.downloading(received: 3, total: 4)
        XCTAssertEqual(state.percentage, 75)
        XCTAssertTrue(state.menuTitle.contains("75%"))
        XCTAssertEqual(state.actionTitle, "取消")
        XCTAssertEqual(UpdatePresentation.ready.actionTitle, "打开安装包")
    }

    func testNativeThenUniversal() throws {
        let all = release([asset("universal"), asset("apple-silicon"), asset("intel")])
        for variant in ["apple-silicon", "intel"] {
            XCTAssertEqual(try all.update(from: "1.0", architecture: variant), asset(variant))
        }
        XCTAssertNil(try all.update(from: "1.0.1"))
        XCTAssertNil(try all.update(from: "1.1"))
        XCTAssertEqual(try release([asset("universal")]).update(from: "1.0"), asset("universal"))
        XCTAssertThrowsError(try release([asset("intel")]).update(from: "1.0", architecture: "apple-silicon"))
    }

    func testRejectUntrustedLinkMissingHashAndTampering() throws {
        let item = asset("universal")
        let other = URL(string: "https://example.org/" + item.name)!
        XCTAssertThrowsError(try release([.init(name: item.name, browser_download_url: other, size: item.size, digest: item.digest)]).update(from: "1.0"))
        XCTAssertThrowsError(try release([.init(name: item.name, browser_download_url: item.browser_download_url, size: item.size, digest: nil)]).update(from: "1.0"))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let sample = UpdateRelease.Asset(name: item.name, browser_download_url: item.browser_download_url, size: 3,
            digest: "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        try Data("abc".utf8).write(to: file)
        try sample.verify(file)
        try Data("abd".utf8).write(to: file)
        XCTAssertThrowsError(try sample.verify(file))
    }

    @MainActor
    func testCancelAndReopen() throws {
        _ = NSApplication.shared
        let checker = UpdateChecker()
        let about = AboutWindowController(accumulatedDuration: { 0 }, blackoutCount: { 0 }, updater: checker, showSetup: {})
        checker.onChange = { [weak about] in about?.refreshUpdate() }
        try checker.offer(release([asset("universal")]), current: "1.0")
        checker.performAction()
        about.show()
        about.close()
        about.show()
        let stack = try XCTUnwrap(about.window?.contentView?.subviews.compactMap { $0 as? NSStackView }.first)
        let bar = try XCTUnwrap(stack.arrangedSubviews.compactMap { $0 as? NSProgressIndicator }.first)
        XCTAssertFalse(bar.isHidden)
        XCTAssertEqual(checker.state.percentage, 0)
        checker.performAction()
        XCTAssertEqual(checker.state, .idle)
        XCTAssertTrue(bar.isHidden)
        about.close()
    }

    @MainActor
    func testLiveDownload() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UNDERCURRENT_LIVE_DOWNLOAD"] == "1")
        let checker = UpdateChecker()
        var progress = false
        checker.onChange = { [weak checker] in
            if let percent = checker?.state.percentage, percent > 0, percent < 100 { progress = true }
        }
        try checker.offer(release([asset("universal")]), current: "1.0")
        checker.performAction()
        for _ in 0..<2400 {
            if case .failed = checker.state { break }
            if checker.state == .ready { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(checker.state, .ready)
        XCTAssertTrue(progress)
    }
}
