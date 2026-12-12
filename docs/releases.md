# 版本与发布维护

## 版本入口

`version.json` 维护 `version` 与 `build`，Info.plist 由 `scripts/version.py` 同步。构建和 CI 会校验二者一致。

- 对外版本支持两段或三段数字：`1.0`、`1.0.1`、`1.1`。
- macOS 构建号独立递增。本次正式编号从 1.0.0 开始，build 为 23；此前 3.x 属于本地开发编号。
- 发布标签必须严格等于 `v` 加版本：`v1.0` 对应 `1.0`。标签不一致或不指向当前构建提交时终止发布。
- `bump build` 用于同一对外版本的本地测试；正式发版必须使用新版本和新标签，不覆盖已有 Release。

```sh
python3 scripts/version.py show
python3 scripts/version.py bump patch
python3 scripts/version.py bump minor
python3 scripts/version.py bump major
python3 scripts/version.py bump build
python3 scripts/version.py set 1.2.3
python3 scripts/version.py sync
python3 scripts/version.py check --tag v1.2.3
```

## 首次发布

先将工程作为 GitHub 仓库 `ygqwan/undercurrent` 的 main 分支提交并推送，开启 Actions。此文中的 Git 操作由维护者执行，脚本不会自动提交或推送。

确认版本为 1.0.0 后：

```sh
python3 scripts/version.py check --tag v1.0.0
zsh scripts/test.sh
python3 scripts/test-release.py
zsh scripts/package.sh
python3 scripts/verify-release.py
git add .
git commit -m "release: undercurrent 1.0.0"
git push origin main
git tag -a v1.0.0 -m "undercurrent 1.0.0"
git push origin v1.0.0
```

如果上述版本变更已经提交，跳过重复提交。后续发版先运行 `version.py bump`，再重复验证、提交和创建相应新标签。

## GitHub Actions

`ci.yml` 在 main、Pull Request 或手动运行时执行：版本校验、脚本测试、核心测试、双架构 Release 构建、三种 DMG 和源码打包，以及实际产物验证。预览产物保存 14 天。

`release.yml` 在推送 `v[0-9]*` 标签时运行，也支持手动填写已存在的版本标签。构建任务只有仓库读权限，发布任务通过内置 `GITHUB_TOKEN` 使用 `contents: write` 创建 GitHub Release，不需要个人访问令牌。

流程为：检出标签 → 校验版本和提交 → 测试 → 构建 arm64 与 x86_64 → lipo 合并 → 本地签名 → 三种 DMG 和源码包 → SHA-256 校验 → 上传产物 → 创建 Release。

已有同名 Release 时创建失败，不静默替换已经分发的文件。

## 发布产物

`build/releases/<版本>/` 包含：

| 文件 | 用途 |
| --- | --- |
| `undercurrent-<版本>-macos-universal.dmg` | 通用版，支持 Apple 芯片和 Intel |
| `undercurrent-<版本>-macos-apple-silicon.dmg` | Apple 芯片（arm64） |
| `undercurrent-<版本>-macos-intel.dmg` | Intel 芯片（x86_64） |
| `undercurrent-<版本>-source.tar.gz` | 可构建源码、脚本、文档与开源协议 |
| `SHA256SUMS` | 下载文件完整性校验 |

源码包不包含本地运行数据、历史备份或克隆的参考项目。GitHub 同时会为标签提供自己的源码归档。

源码安装脚本升级当前运行实例时保存最新状态；恢复原休眠期限与黑屏状态，重新应用黑屏不增加累计次数。安装后需等新的 LaunchAgent PID 写出状态，避免误读旧状态文件。下载版更新按安装指南先退出旧版再替换应用。

## 签名和公证扩展

默认构建以 `codesign --sign -` 本地签名；签名校验通过不代表 Apple 公证通过。当前工作流不依赖 Apple 开发者账号，可生成可安装的开源发布包。

有 Developer ID 时，可在已配置证书的构建环境中设置 `UNDERCURRENT_SIGNING_IDENTITY`，构建脚本会使用时间戳和 hardened runtime。Apple 公证需维护者自行配置凭证后，通过 `xcrun notarytool submit ... --wait` 上传并用 `xcrun stapler staple` 附加凭证；需在最终计算校验和之前完成。当前 workflow 没有导入个人证书或配置公证密钥。

## App 检查更新

菜单和“关于”窗口的检查更新入口只在用户主动操作时请求：

`https://api.github.com/repos/ygqwan/undercurrent/releases/latest`

应用按数字比较正式版本。用户点击“下载更新”后，优先选择当前芯片对应的 DMG，缺少匹配包时回退到 Universal。架构包的文件名和 Release 路径必须与标签一致。发布后请确认 GitHub API 为各 DMG 返回了 size 和 sha256 格式的 digest。

下载由应用持有，关闭“关于”窗口不会取消。文件保存在 `~/Library/Caches/com.ygqwan.undercurrent/Updates/`。下载完成和打开前均核对字节数与 SHA-256。摘要来自同一份 GitHub 发布元数据，只用于校验文件完整性，不提供独立的发布者身份验证。保留 macOS 下载隔离标记。用户点击后打开 DMG，手动退出并拖放替换应用。应用不会自行覆盖或重启。

本地可运行 `UNDERCURRENT_LIVE_DOWNLOAD=1 xcrun swift test --scratch-path build/.swiftpm --filter UpdateTests` 验证真实下载。此测试使用 v1.0.1 的固定通用版安装包，不打开或安装它。
