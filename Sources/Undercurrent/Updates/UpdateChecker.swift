import AppKit
import CoreServices

@MainActor
final class UpdateChecker: NSObject, URLSessionDownloadDelegate {
    private var transfer: URLSessionDownloadTask?
    private let session = URLSession(configuration: .ephemeral)
    private var operation: Task<Void, Never>?
    private var asset: UpdateRelease.Asset?
    private var downloaded: URL?
    private(set) var state: UpdatePresentation = .idle { didSet { onChange?() } }
    var onChange: (() -> Void)?

    func check() {
        switch state {
        case .idle, .current, .failed: break
        default: return
        }
        state = .checking
        operation = Task {
            do {
                var request = URLRequest(url: AppMetadata.releasesAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("undercurrent/" + AppMetadata.version, forHTTPHeaderField: "User-Agent")
                let (data, response) = try await session.data(for: request)
                try Task.checkCancellation()
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let release = try JSONDecoder().decode(UpdateRelease.self, from: data)
                try offer(release, current: AppMetadata.version)
            } catch { fail(error, fallback: "暂时无法检查更新，请检查网络后重试。") }
        }
    }

    func offer(_ release: UpdateRelease, current: String) throws {
        asset = try release.update(from: current)
        state = asset == nil ? .current : .available(release.tag_name)
    }

    func performAction() {
        switch state {
        case .idle, .current: check()
        case .checking, .downloading:
            operation?.cancel()
            transfer?.cancel()
            transfer = nil
            state = .idle
            asset = nil
        case .available, .failed:
            if let asset { download(asset) } else { check() }
        case .verifying: break
        case .ready:
            guard let asset, let downloaded else { return }
            state = .verifying
            operation = Task {
                do {
                    try await Self.verify(downloaded, asset: asset)
                    guard NSWorkspace.shared.open(downloaded) else { throw URLError(.cannotOpenFile) }
                    state = .ready
                } catch { fail(error, fallback: "无法打开安装包，请重新下载。") }
            }
        }
    }

    private func download(_ asset: UpdateRelease.Asset) {
        state = .downloading(received: 0, total: asset.size)
        // Completion-handler and async downloads can suppress delegate progress.
        let downloads = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
        transfer = downloads.downloadTask(with: asset.browser_download_url)
        transfer?.resume()
        downloads.finishTasksAndInvalidate()
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated {
            guard transfer === downloadTask, let asset else { return }
            let bytes = UInt64(clamping: totalBytesWritten)
            guard bytes <= asset.size else {
                transfer?.cancel()
                transfer = nil
                state = .failed("安装包大小与发布记录不符。")
                return
            }
            let next = UpdatePresentation.downloading(received: bytes, total: asset.size)
            if state.percentage != next.percentage { state = next }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        // Keep the temporary file before returning from the delegate callback.
        MainActor.assumeIsolated {
            guard transfer === downloadTask, let asset else { return }
            transfer = nil
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                guard let response = downloadTask.response as? HTTPURLResponse,
                      response.statusCode == 200, response.url?.scheme == "https" else {
                    throw URLError(.badServerResponse)
                }
                try FileManager.default.moveItem(at: location, to: temp)
            } catch {
                state = .failed("下载失败，请检查网络和可用空间后重试。")
                return
            }
            state = .verifying
            operation = Task {
                defer { try? FileManager.default.removeItem(at: temp) }
                do {
                    try await Self.verify(temp, asset: asset)
                    downloaded = try Self.cache(temp, asset: asset)
                    state = .ready
                } catch { fail(error, fallback: "无法保存安装包，请检查可用空间后重试。") }
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated {
            guard transfer === task else { return }
            transfer = nil
            state = .failed("下载失败，请检查网络后重试。")
        }
    }

    private nonisolated static func verify(_ file: URL, asset: UpdateRelease.Asset) async throws {
        try asset.verify(file)
    }

    private static func cache(_ temp: URL, asset: UpdateRelease.Asset) throws -> URL {
        let fm = FileManager.default
        let directory = try fm.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(AppPaths.bundleID + "/Updates", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = directory.appendingPathComponent(asset.name)
        // Let macOS apply its normal downloaded software checks when the DMG opens.
        let metadata: [String: Any] = [
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload,
            kLSQuarantineDataURLKey as String: asset.browser_download_url
        ]
        try (temp as NSURL).setResourceValue(metadata, forKey: .quarantinePropertiesKey)
        if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
        try fm.moveItem(at: temp, to: target)
        return target
    }

    private func fail(_ error: Error, fallback: String) {
        guard !Task.isCancelled else { return }
        state = .failed((error as? AppFailure)?.localizedDescription ?? fallback)
    }
}
