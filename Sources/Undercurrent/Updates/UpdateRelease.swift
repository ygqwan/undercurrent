import Foundation
import CryptoKit
import UndercurrentCore

struct UpdateRelease: Decodable {
    struct Asset: Decodable, Equatable {
        let name: String
        let browser_download_url: URL
        let size: UInt64
        let digest: String?

        func verify(_ file: URL) throws {
            let data = try Data(contentsOf: file, options: .mappedIfSafe)
            guard data.count == size,
                  "sha256:" + SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest else {
                throw AppFailure.message("安装包校验失败，请重新下载。")
            }
        }
    }

    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    static var architecture: String {
        #if arch(arm64)
        return "apple-silicon"
        #else
        // An Intel build can also be running under Rosetta on an Apple chip.
        var translated: Int32 = 0
        var size = MemoryLayout.size(ofValue: translated)
        sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0)
        return translated == 1 ? "apple-silicon" : "intel"
        #endif
    }

    func update(from current: String, architecture: String = architecture) throws -> Asset? {
        guard !draft, !prerelease, tag_name.hasPrefix("v"),
              let next = ReleaseVersion(tag_name), let installed = ReleaseVersion(current) else {
            throw AppFailure.message("无法识别正式版本，请到 GitHub 查看。")
        }
        guard next > installed else { return nil }
        for variant in [architecture, "universal"] {
            let name = "undercurrent-\(tag_name.dropFirst())-macos-\(variant).dmg"
            let url = AppMetadata.releases.appendingPathComponent("download/\(tag_name)/\(name)")
            if let asset = assets.first(where: { $0.name == name && $0.browser_download_url == url }),
               (1...100_000_000).contains(asset.size),
               let digest = asset.digest, digest.hasPrefix("sha256:"), digest.count == 71,
               digest.dropFirst(7).allSatisfy({ $0.isHexDigit }) {
                return asset
            }
        }
        throw AppFailure.message("未找到可校验的安装包，请到 GitHub 查看。")
    }
}
