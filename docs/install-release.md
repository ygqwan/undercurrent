# 安装 undercurrent

需要 macOS 13 或更高版本。通用应用同时支持 Apple Silicon 与 Intel。

1. 更新已有安装时，先在菜单中退出旧版 undercurrent。
2. 打开 DMG，将 undercurrent.app 拖入 Applications；或解压 ZIP，将应用复制到 /Applications 或 ~/Applications。
3. 打开 undercurrent.app。它显示在菜单栏，没有 Dock 图标。
4. 首次黑屏前，按说明练习当前快捷键，勾选“我已知道”并启用功能。启用不会立即黑屏。
5. 需要开机自启动时，在菜单的系统区域勾选“开机自启动”。

黑屏后，必须再次使用同一个快捷键才能恢复屏幕显示；其他按键和鼠标操作不会恢复。默认快捷键是 Control + Option + Q。

“检查更新…”只查询 GitHub Releases 并打开下载页，由你下载替换应用。更新时保留本机配置、首次确认记录、累计黑屏次数和累计防休眠时长。

防休眠区域默认选择“同时防止自动锁屏”。如需让系统继续自动锁屏，可在同一分组内选择“允许系统自动锁屏”。切换不重新计时，手动锁屏和设备管理强制策略仍可能执行。

未配置 Apple Developer ID 的构建使用本地签名，尚未公证。下载后若 macOS 阻止打开，请在确认来源是 github.com/ygqwan/undercurrent 后，通过“系统设置 → 隐私与安全性 → 仍要打开”处理系统提示。应用不要求关闭系统安全功能。

项目源码与发布记录：https://github.com/ygqwan/undercurrent
许可证：GPL-3.0-or-later，见随附 LICENSE 与 NOTICE。
