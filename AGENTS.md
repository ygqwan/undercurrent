# undercurrent 开发指南

## 工程结构

- `Sources/UndercurrentCore` 管理黑屏、防休眠、会话条件和版本比较。对应测试在 `Tests/UndercurrentCoreTests`，使用替身隔离真实硬件。
- `Sources/Undercurrent` 包含 AppKit 菜单、首次引导、更新检查和 macOS 平台适配。菜单与引导的交互测试在 `Tests/UndercurrentAppKitTests`，需要图形会话。
- 修改模块前可查阅[架构说明](docs/architecture.md)。图标源文件和生成方式见[品牌资源说明](Resources/Brand/README.md)。
- README 面向使用者，保留产品背景、下载入口、主要功能和参考。工程细节写入本文件或 `docs/`。贡献流程见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 构建与验证

在 macOS 上使用 Xcode 或 Xcode Command Line Tools、Swift 5.9+、Python 3 和 zsh。项目没有外部 Swift Package 依赖。在仓库根目录运行以下命令。

```sh
zsh scripts/test.sh               # 核心与 AppKit 测试
python3 scripts/test-release.py   # 版本和发布脚本测试
python3 scripts/version.py check  # 校验 version.json 与 Info.plist
zsh build.sh                      # 构建当前架构，输出 build/undercurrent.app
```

需要替换本机应用时运行 `zsh start.sh`。脚本先编译，再安装到 `~/Applications` 并重启。首次安装默认开启登录启动，更新时保留已有偏好。重启后核对会话原结束时间、黑屏状态和累计次数。重启期间屏幕可能短暂恢复显示。

## 行为与排查

- 黑屏、防自动锁屏和防休眠可独立切换。结束会话不应恢复屏幕或重置另一项计时。真实黑屏测试前先确认恢复快捷键可用。
- 菜单使用非阻塞的 AppKit 弹窗。只更新发生变化的控件，关闭后避免重排。选择时长后保留主菜单，Esc 逐级返回。
- 会话条件通过到期定时器和 App 生命周期通知检查。累计统计每 30 秒落盘，正常退出时刷新。状态文件可能只反映上次采样，查询实时状态用 `~/Applications/undercurrent.app/Contents/MacOS/undercurrent --status`。
- `~/Library/Application Support/undercurrent/status.json` 中，`allowsAutoLock` 表示防锁屏开关是否关闭，`lockSession` 保存独立会话，`preventsDisplaySleep` 表示当前是否持有显示器闲置休眠断言。用同一可执行文件的 `--auto-lock prevent` 或 `--auto-lock allow` 会开启或关闭防锁屏会话。

## 版本与发布

以 `version.json` 为唯一版本来源。用 `python3 scripts/version.py bump patch` 或 `bump minor` 升级版本，用 `set 2.0` 指定版本。脚本同步 Info.plist，构建号独立递增。

```sh
zsh build.sh --universal          # 仅构建 Apple Silicon 和 Intel 通用应用
zsh scripts/package.sh            # 生成 Universal、Apple Silicon、Intel 三种 DMG、源码包和 SHA256SUMS
python3 scripts/verify-release.py # 校验 build/releases/<版本>/ 中的实际产物
```

默认使用本地签名。可通过 `UNDERCURRENT_SIGNING_IDENTITY` 指定钥匙串中的 Developer ID。

[CI](.github/workflows/ci.yml) 在 main 分支、PR 或手动触发时验证并保存预览产物。正式发布时先提交版本变更，再由维护者推送与版本一致的 `v<版本>` 标签。[发布工作流](.github/workflows/release.yml) 也支持手动选择已推送的标签。具体步骤见[发布维护指南](docs/releases.md)。
