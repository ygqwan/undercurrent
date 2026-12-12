<p align="center">
  <img src="Resources/Brand/AppIcon.png" width="96" alt="undercurrent 应用图标">
</p>

# undercurrent

**屏幕暗下来，Agent 在后台静静工作。**

undercurrent 取名自「暗流」——水面平静，水下仍在流动。

这款 macOS 菜单栏工具可以调黑所有显示器，同时让 Mac 保持唤醒。桌面保持解锁时，已获授权的 Agent 可以继续用 **Computer Use** 技能截屏查看界面、点击按钮、输入文字。

[下载最新版本](https://github.com/ygqwan/undercurrent/releases/latest) · [反馈问题](https://github.com/ygqwan/undercurrent/issues) · [参与贡献](CONTRIBUTING.md)

支持 **macOS 13+**，发布包同时支持 **Apple Silicon 和 Intel**。使用 [GPL-3.0-or-later](LICENSE) 开源协议。

## 让 Agent 在黑屏时继续工作

1. 启动任务，确认 Agent 能截屏并操作桌面。截屏和键鼠操作由 Agent 的 Computer Use 技能执行，所需权限也要授予相应的应用。
2. 在 undercurrent 菜单中开启防休眠，保留默认的「同时防止自动锁屏」。可以设定时长，也可以让 Mac 在 Agent 所在的 App 运行期间保持唤醒。
3. 按 **⌃⌥Q**（默认快捷键）调黑所有屏幕。想查看进度时，再按一次同样的快捷键恢复显示。

**黑屏不等于锁屏。** Agent 使用的仍是你的当前桌面，键盘和鼠标也能照常操作。请在可信环境中使用。手动锁屏或系统强制锁屏可能中断桌面操作。

## 功能

- **所有屏幕黑屏**：一次调黑所有启用的显示器，不改变窗口布局。默认快捷键为 **Control + Option + Q（⌃⌥Q）**，支持自定义。
- **独立防休眠**：支持无限期、分钟、小时，以及所选 App 正在运行时保持唤醒。多个 App 中任意一个运行就继续，全部退出后结束。
- **可选自动锁屏行为**：默认在防休眠期间同时防止普通自动锁屏，也可选择允许系统按原设置锁屏。
- **首次使用引导**：通过五步设置助理练习关闭和恢复，并选择下次会话的默认偏好。
- **清晰的菜单状态**：倒计时或 App 运行状态显示在“休眠”标题右侧，选中条件带勾；预设时长和 App 条件保存后可继续操作菜单。
- **系统与统计**：开机自启动、累计黑屏次数、累计防休眠时长、版本信息及检查更新。

黑屏与防休眠可以任意组合：

| 黑屏 | 防休眠 | 行为 |
| --- | --- | --- |
| 关闭 | 关闭 | 正常显示，按系统设置自动睡眠 |
| 开启 | 关闭 | 软件黑屏，仍允许电脑自动睡眠 |
| 关闭 | 开启 | 正常显示，阻止电脑闲置自动睡眠 |
| 开启 | 开启 | 软件黑屏，同时阻止电脑闲置自动睡眠 |

## 安装

1. 到 [GitHub Releases](https://github.com/ygqwan/undercurrent/releases) 下载 `undercurrent-<版本>-macos-universal.dmg` 或 ZIP。
2. 更新已有安装时，先在菜单中退出旧版。打开 DMG 并拖入 Applications；或解压 ZIP，将 `.app` 复制到 `/Applications` 或 `~/Applications`。
3. 打开 undercurrent。应用在菜单栏显示图标，没有 Dock 图标。
4. 如需开机自启动，在菜单的“系统”区域勾选该项。

默认 GitHub 构建使用本地签名，尚未进行 Apple 公证。若下载后被 macOS 阻止打开，请在确认来源后，通过“系统设置 → 隐私与安全性 → 仍要打开”处理系统提示。无需关闭系统安全功能。详细说明见 [发布包安装指南](docs/install-release.md)。

发布后可在解压目录校验文件：

```sh
shasum -a 256 -c SHA256SUMS
```

## 首次设置

首次启动会打开五步设置助理。

1. 了解多显示器黑屏与电脑防休眠各自的作用。
2. 查看当前黑屏快捷键，或使用原生录入框更换组合。
3. 在练习页按下并松开快捷键两次。第一次调黑示意图中的两块屏幕，第二次恢复。真实显示器在练习中保持原亮度。
4. 选择下次会话的结束条件、锁屏策略及开机自启动偏好。
5. 核对设置并点击“完成设置”。以后可以在“关于 undercurrent”中重新打开引导。

**黑屏后，必须再次使用同一个快捷键才能恢复屏幕显示。** 首次练习和确认完成后才开放黑屏入口。选择“稍后设置”后可以独立使用休眠功能，并从菜单中的“新人引导…”继续。旧版已完成的确认记录仍然有效。

## 休眠设置

总开关关闭时显示已保存的锁屏策略和结束条件。打开后，“当前会话”显示两项效果及其共同生效的时间或 App 条件。所选 App 尚未启动时显示等待状态。

点击或悬停“锁屏行为”和“结束条件”右侧箭头打开子菜单。“分钟”和“小时”继续展开预设值与自定义入口。选择预设后一级菜单保留，Esc 逐级返回。

- **同时防止自动锁屏（默认）**：运行中的会话同时阻止系统和显示器闲置休眠，抑制普通闲置屏保与自动锁屏。软件黑屏仍可独立开启。
- **允许系统自动锁屏**：会话只阻止系统闲置休眠，显示器和锁屏遵循原系统设置，不会立即锁屏。
- 切换锁屏行为立即生效，不重新开始当前计时。选项保存到本机，后续会话与更新保留。
- 手动锁屏、合盖、低电量及设备管理直接下发的强制锁屏仍按系统行为处理；本功能不会修改系统的受管理配置或自动解锁桌面。

- 分钟和小时提供常用值与自定义整数，最长 365 天；剩余时间按分钟更新，实际会话仍按原期限结束。
- 在“结束条件 → 当 App 正在运行时”子菜单中搜索、多选，或切换“正在运行 / 全部 App / 只看已选”。点击“应用”更新当前会话，点击“取消”放弃本次修改。搜索不会清除其他已选项，保存不会启动这些 App。
- “当前会话”用顿号列出所选 App。名单过长时自动循环滚动，鼠标悬停暂停。开启系统“减少动态效果”时，可悬停查看完整名单。
- 开关开启但所选 App 尚未运行时可以等待并继续编辑；所有已经运行的目标退出后结束防休眠。
- 更换条件会立即更新当前会话。到期或关闭休眠开关时，黑屏状态不受影响。

## 更新与数据

在系统菜单或“关于”窗口点击“检查更新”，应用会查询 GitHub 最新正式 Release。发现新版本后可以打开下载页，由用户下载安装；不会在后台下载或自动替换应用。

设置和统计保存在 `~/Library/Application Support/undercurrent/`。更新应用保留配置、快捷键、首次确认和累计统计。黑屏次数只统计成功进入黑屏的次数；防休眠时长只统计实际持有防休眠断言的时间。

应用没有账号和遥测，设置与统计留在本机；只有用户主动检查更新时，应用才向 GitHub API 查询发布信息。

## 行为边界

- 黑屏通过显示器 Gamma 表实现，不会断开显示器、主动锁屏或关闭显示器电源；LCD 背光可能仍亮着。HDR 或部分显示器的效果需要实际验证。
- 选择“允许系统自动锁屏”时，显示器遵循 macOS 的自动熄屏设置；选择“同时防止自动锁屏”时，当前会话也阻止显示器闲置休眠。
- 手动睡眠、合盖和低电量等服从系统行为；系统睡眠、显示器变化与异常退出后有恢复机制。
- 不提供合盖强制唤醒、锁屏控制或防休眠快捷键。

## 从源码构建

需要 Xcode 或 Xcode Command Line Tools、Swift 5.9+、Python 3 和 zsh。无外部 Swift Package 依赖。

```sh
git clone https://github.com/ygqwan/undercurrent.git
cd undercurrent
zsh scripts/test.sh               # 核心测试，不改变真实屏幕
python3 scripts/test-release.py   # 版本管理与发布脚本测试
zsh build.sh                     # 构建当前 Mac 架构
zsh build.sh --universal         # 构建 Apple Silicon / Intel 通用应用
zsh start.sh                     # 安装到 ~/Applications 并启动
```

源码安装脚本首次默认开启登录启动，更新时保留已有开关。安装前编译，重启后恢复当前休眠会话的原结束时间和黑屏状态，避免计时重置或重复增加黑屏次数。应用重启时可能短暂恢复显示。

```sh
zsh scripts/package.sh           # 通用构建、DMG、ZIP、源码包、SHA256SUMS
python3 scripts/verify-release.py # 校验真实发布产物
```

产物位于 `build/releases/<版本>/`。`UNDERCURRENT_SIGNING_IDENTITY` 可指定已经安装到钥匙串的 Developer ID 身份；未指定时使用本地签名。公证和自动更新的扩展方式见 [发布维护指南](docs/releases.md)。

## 版本与自动发布

`version.json` 是版本号与构建号的唯一维护入口。当前对外版本为 **1.0.0**；构建号独立递增，保留此前本地开发版本的升级顺序。

```sh
python3 scripts/version.py check       # 校验 Info.plist 一致性
python3 scripts/version.py bump patch  # 升级补丁版本
python3 scripts/version.py bump minor  # 升级次版本
python3 scripts/version.py set 2.0     # 指定新版本，并递增构建号
```

GitHub Actions 配置：

- [构建与验证](.github/workflows/ci.yml)：main 分支、Pull Request 或手动触发，执行测试、通用构建和安装包校验，保存预览产物。
- [发布版本](.github/workflows/release.yml)：推送与 `version.json` 一致的 `v<版本>` 标签后，自动测试、打包并创建 GitHub Release。也可手动选择已推送的标签。

正式发版前提交版本变更，再推送标签。工作流不会为维护者自动提交源码或创建标签。具体步骤见 [发布维护指南](docs/releases.md)。

## 工程结构

| 目录 | 内容 |
| --- | --- |
| `Sources/Undercurrent` | 原生菜单、首次引导、更新检查与 macOS 平台适配 |
| `Sources/UndercurrentCore` | 独立黑屏与休眠控制、条件、版本比较 |
| `Tests/UndercurrentCoreTests` | 不接触真实硬件的核心测试 |
| `Resources/Brand` | SVG、PNG、ICNS、iconset 与菜单栏矢量图标 |
| `scripts` | 版本管理、构建、安装、打包和验证 |
| `.github/workflows` | CI 与 Release 自动化 |
| `docs` | 架构、安装、发布和设计记录 |

更多细节见 [架构说明](docs/architecture.md) 与 [品牌资源说明](Resources/Brand/README.md)。

界面只更新发生变化的控件，弹出窗口关闭后不重排。具体时长使用非阻塞弹窗，选择后保留主窗口。后台通过到期定时器和 App 生命周期通知检查条件；累计统计每 30 秒落盘，正常退出时刷新最终值。状态文件的时间字段可能是上次采样值，使用 `undercurrent --status` 可以主动获取当前状态。

运行中的应用也支持本地控制，例如 `undercurrent --auto-lock prevent` 或 `undercurrent --auto-lock allow`，用于调整当前防休眠会话的锁屏行为。结果可从 `~/Library/Application Support/undercurrent/status.json` 查看；`allowsAutoLock` 表示已保存选择，`preventsDisplaySleep` 表示当前是否持有显示器闲置休眠断言。

## 参考与协议

产品会话设计参考 [Amphetamine](https://github.com/x74353/Amphetamine)。已分析的仓库只有文档和资源，没有可构建的应用源码或 GitHub workflow；undercurrent 的原生实现与图标独立编写。详见 [参考记录](docs/reference.md) 和 [第三方说明](THIRD_PARTY_NOTICES.md)。

本项目采用 **GNU GPL v3 或更高版本**，与参考项目的开源代码许可选择一致。可使用、修改和再分发；分发修改版本时需遵守 GPL 的源码与许可要求。完整协议见 [LICENSE](LICENSE)，版权与许可声明见 [NOTICE](NOTICE)。
