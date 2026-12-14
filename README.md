<p align="center">
  <img src="Resources/Brand/AppIcon.png" width="96" alt="undercurrent 应用图标">
</p>

# undercurrent

**屏幕暗下来，Agent 在后台静静工作。**

[下载最新版本](https://github.com/ygqwan/undercurrent/releases/latest) · macOS 13 及以上 · Apple Silicon / Intel

## 为什么做 undercurrent

用 Computer Use 让 Agent 操作 Mac 时，锁屏可能中断任务，离开电脑又不想让屏幕一直亮着。

undercurrent 是一款 macOS 菜单栏工具。它可以调黑所有屏幕，同时让 Mac 保持唤醒。桌面仍然解锁，已获授权的 Agent 就能继续查看界面、点击和输入。这也是名字里「暗流」的意思——水面平静，水下仍在流动。

## 功能

- **一键黑屏**　按 ⌃⌥Q（Control + Option + Q）调黑所有显示器，再按一次恢复。快捷键可自定义，窗口布局保持不变。
- **黑屏隐私保护**　开启后仅用自定义快捷键恢复。检测到非快捷键亮屏时，自动尝试锁定 Mac。默认关闭，使用前请阅读[设置与恢复说明](docs/blackout-privacy.md)。
- **独立防休眠**　可以一直保持唤醒，也可以设定时长，或让 Mac 在指定 App 运行时保持唤醒。选中多个 App 时，最后一个退出后会话结束。
- **防止自动锁屏**　通过保持显示器唤醒来减少闲置锁屏。可以单独设置时长或指定 App，和防休眠分别计时。
- **应用内更新**　在“关于”里下载适合这台 Mac 的安装包，校验通过后打开 DMG 手动安装。

**黑屏不等于锁屏。** 键盘和鼠标仍能操作桌面，请只在可信环境中使用。

## 参考与协议

会话设计参考 [Amphetamine](https://github.com/x74353/Amphetamine)，代码与图标独立完成。项目采用 [GPL-3.0-or-later](LICENSE) 协议。
