# Amphetamine 参考记录

- 来源：https://github.com/x74353/Amphetamine
- 克隆位置：`reference/Amphetamine`
- 分析版本：`26aadde93110e7653a97a8c575030049c49ace5f`
- 本次克隆日期：2026-12-10

该版本只有 README、隐私／许可／商标文档和图标资源，没有应用源码或可构建的工程。README 的 Source 段说明 Amphetamine 6 和 PowerProtect 6 的源码计划在此仓库发布。

本项目参考它的会话方式，实现无限期、分钟、小时和指定 App 运行期间保持唤醒。具体会话管理、IOKit 断言和显示器 Gamma 控制由本项目独立实现，没有复制 Amphetamine 应用代码或图标，应用名称保持 undercurrent。

参考仓库的 GPL 和商标说明随原仓库保留。参考仓库不参与本项目构建。

## 发布与许可核对

参考提交的 `.github` 只有 Pull Request 模板，没有 workflows。README 将 Amphetamine 6 指向 TestFlight，将 Amphetamine 5 指向 Mac App Store，并链接 PowerProtect 的 GitHub 发布安装包；无法从这个仓库复用应用的自动构建流程。

undercurrent 使用自己的 Swift Package、GitHub Actions 和 DMG/ZIP 打包流程。协议参考其 GPL v3 或更高版本选择，项目根目录 LICENSE 保留 GPL 官方原文，NOTICE 声明 undercurrent 的 GPL-3.0-or-later 许可。本项目不复用 Amphetamine 的名称或图标，也不要求额外 CLA。
