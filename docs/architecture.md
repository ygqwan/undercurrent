# 工程结构与会话生命周期

项目使用 Swift Package Manager。`Sources/UndercurrentCore` 是不依赖 AppKit 的会话库，`Sources/Undercurrent` 是 macOS 菜单栏应用。两者通过显示器和电源控制协议连接。

| 路径 | 职责 |
| --- | --- |
| `Sources/UndercurrentCore/Session.swift` | 防休眠类型与连续计时 |
| `Sources/UndercurrentCore/SessionManager.swift` | 独立的防休眠会话生命周期 |
| `Sources/UndercurrentCore/BlackoutController.swift` | 独立黑屏开关，不依赖防休眠会话 |
| `Sources/UndercurrentCore/BlackoutOnboarding.swift` | 首次练习、确认状态和完成记录 |
| `Sources/Undercurrent/Onboarding/SetupAssistantController.swift` | 原生首次说明、真实快捷键练习与启用 |
| `Sources/UndercurrentCore/WakeConfiguration.swift` | 条件与单位校验 |
| `Sources/UndercurrentCore/WakeSessionController.swift` | 启停当前会话，保存下次会话的默认规则 |
| `Sources/Undercurrent/Platform/WakeSessionMonitor.swift` | 精确到期、App 兜底检测、累计时长检查点 |
| `Sources/Undercurrent/Menu/WakeRuleMenus.swift` | 锁屏策略、结束条件、预设时长与选中状态 |
| `Sources/Undercurrent/Menu/MenuPopoverStack.swift` | 父子弹窗、悬停进出和 Esc 逐级关闭 |
| `Sources/Undercurrent/Menu/StatusMenuContent.swift` | 一级菜单行、会话面板及诊断用菜单树 |
| `Sources/Undercurrent/Onboarding/SetupPreferences.swift` | 核对后保存偏好，编辑期间保留正在运行的会话 |
| `Sources/Undercurrent/Menu/WakeSwitchMenuView.swift` | 原生滑动总开关和动态状态行 |
| `Sources/Undercurrent/Menu/WakePanelMenuView.swift` | 同一容器内的总开关、锁屏单选和结束条件 |
| `Sources/Undercurrent/Menu/MenuPopoverController.swift` | 菜单栏原生弹出窗口，保留主窗口与子菜单交互 |
| `Sources/UndercurrentCore/WakeOptions.swift` | 系统/显示器断言生命周期和可选自动锁屏行为 |
| `Sources/Undercurrent/Support/WakeOptionsStore.swift` | 本机锁屏行为偏好保存 |
| `Sources/Undercurrent/Support/WakeConfigurationStore.swift` | 本地保持方式记录 |
| `Sources/UndercurrentCore/SessionPresentation.swift` | 动态摘要和各级选中状态 |
| `Sources/UndercurrentCore/ApplicationSelection.swift` | 搜索筛选与多选保留 |
| `Sources/UndercurrentCore/ControlRequest.swift` | 本地控制请求与参数校验 |
| `Sources/Undercurrent/Menu/StatusMenuController.swift` | 菜单、倒计时、App 选择和自启动设置 |
| `Sources/Undercurrent/Windows/AppPickerWindowController.swift` | 仅用于引导的 App 选择窗口 |
| `Sources/Undercurrent/Menu/AppPickerView.swift` | 菜单与引导共用的原生搜索和多选列表 |
| `Sources/Undercurrent/Windows/AboutWindowController.swift` | 关于窗口与累计时长显示 |
| `Sources/Undercurrent/Updates/UpdateChecker.swift` | 用户主动查询 GitHub Release，打开下载页 |
| `Sources/UndercurrentCore/ReleaseVersion.swift` | 数字版本比较与 v 标签归一化 |
| `Sources/Undercurrent/Platform/ApplicationCatalog.swift` | 后台扫描已安装 App，合并运行列表 |
| `Sources/Undercurrent/Support/UsageStore.swift` | 本地累计防休眠记录 |
| `Sources/Undercurrent/Support/BlackoutUsageStore.swift` | 本地累计黑屏次数，每次成功进入黑屏后原子保存 |
| `Sources/Undercurrent/Menu/ScreenControlMenuView.swift` | 关闭所有屏幕菜单项与独立问号悬停说明 |
| `Sources/Undercurrent/AppDelegate.swift` | 系统睡眠、显示器变化、App 生命周期和进程退出 |
| `Sources/Undercurrent/Platform/DisplayManager.swift` | Gamma 表保存、调黑、恢复与异常恢复 |
| `Sources/Undercurrent/Platform/WakeController.swift` | IOKit 防闲置休眠断言 |
| `Sources/Undercurrent/Platform/ApplicationMonitor.swift` | 正在运行的 App 和按 Bundle ID 查询 |
| `Sources/Undercurrent/Platform/BlackoutHotkey.swift` | 已有的黑屏快捷键 |
| `Resources/Info.plist` | 应用标识与版本 |
| `scripts/` | 构建、安装、单元测试和本机运行验证 |
| `version.json` | 对外版本和单调递增的 macOS 构建号 |
| `.github/workflows/` | 测试、双架构打包与标签发布 |
| `Tests/UndercurrentCoreTests/` | 不改变真实显示器或电源状态的会话测试 |
| `reference/Amphetamine/` | 克隆的参考项目，独立保留 Git 历史 |
| `archive/displaytoggle-before-sessions.zip` | 重构前源码备份 |

## 生命周期

一个应用实例最多持有一个防休眠会话和一个系统睡眠断言。`SessionManager` 不依赖显示器控制，`BlackoutController` 不依赖电源服务，两个控制可以任意组合。

- 保持方式单独保存。关闭时禁止修改配置，开启时更换条件立即更新当前会话；配置不因结束或到期而清除。
- 关闭时显示只读设置摘要，开启时显示当前会话与两行规则入口。锁屏行为有两个互斥选项，结束条件菜单包含四种方式，分钟和小时可进一步展开。
- 无限期会话由用户关闭总开关结束。
- 分钟和小时会话使用 `ContinuousClock` 计时，修改系统时间不会延长或提前结束。
- App 会话使用 Bundle ID 集合监测任意所选 App 是否仍有实例运行，集合去重；所有目标都不再运行后结束。
- 时长选择额外保存单位和自定义标记，确保 60 分钟、1 小时和自定义值在原来的分支显示勾选。
- 累计时长使用连续时钟，只统计电源断言持有期间；更换条件不重复累计。每 30 秒及结束时交给串行后台队列写入，正常退出会等待最终值落盘。
- 累计黑屏次数只在一次成功操作将正常显示变为黑屏后增加；重复请求、恢复、失败与屏幕唤醒后重新应用 Gamma 不计数。每次增加立即原子写入独立文件，更新或重启从已保存次数继续。
- `BlackoutController` 在进入黑屏前统一检查首次确认完成与快捷键可用；菜单、Carbon 热键和本地命令共享这道检查。恢复及已黑屏的幂等请求不被限制。
- 首次引导只持久化完整确认。需要用当前可用快捷键完成模拟关闭、恢复并点击最终确认；保存成功后解除限制，不调用黑屏。取消或快捷键变化清除临时进度，重启读取原子保存的确认文件。
- 快捷键在未确认时仍注册以验证可用性；普通执行被禁用。说明窗口为当前 key window 时，Carbon 的组合键释放事件只用于练习；每次释放只推进一个阶段。窗口关闭后立即移除练习回调。
- 切换黑屏或恢复亮度不会改变防休眠状态、开始时间与结束期限。
- 结束防休眠会话只释放系统睡眠断言，保留黑屏。显示器恢复失败不会阻止防休眠会话结束，Gamma 备份保留供重试。
- 手动系统睡眠与应用退出会清理防休眠并恢复屏幕。黑屏期间显示器连接变化只恢复屏幕，保留防休眠会话。
- 默认会话同时持有 `PreventUserIdleSystemSleep` 和 `PreventUserIdleDisplaySleep` 断言。选择允许自动锁屏时只释放显示器断言，不重新建立系统断言或计时；结束会话释放二者。显示器唤醒后按需要重新应用黑屏 Gamma。
- 重启应用时恢复遗留 Gamma 备份，自动启动本身不会开始新的防休眠会话。

所有会话状态操作在主线程执行。定时会话使用一次性到期定时器；App 会话依靠启动／退出通知，并用 15 秒低频检查兜底。只有显示中的定时会话按分钟边界更新标签。总开关开启但所选 App 尚未运行时允许等待和编辑；最后一个运行过的目标退出后关闭开关。等待状态不持有电源断言。

## 验证

`zsh scripts/test.sh` 使用替身显示器、电源服务和时钟验证四种独立组合、正常结束、失败隔离和命令校验。

安装后运行 `python3 scripts/smoke_test.py` 验证真实电源断言、定时结束和 App 退出检测。它只创建保持唤醒会话，并创建、终止独立的测试 App，不会退出用户正在使用的 App。运行前需要关闭黑屏和防休眠。加 `--with-blackout` 会验证真实双屏黑屏与四种组合，最后恢复屏幕。


## 名称、资源与兼容迁移

可执行程序为 `undercurrent`，原生模块为 `Undercurrent`，核心库为 `UndercurrentCore`。`LegacyDataMigration` 在首次启动时迁移旧版数据和两项快捷键／App 选择偏好，保留目标目录现有值；旧版 status.json 不迁移。

`Resources/Brand/brand-spec.json` 是图标设计源数据，生成器同时输出 SVG、PNG、iconset、ICNS 和菜单栏矢量 PDF。应用构建直接复制生成后的资源。

菜单主功能文字共用 `MenuLayout.primaryTextX`，解决自绘屏幕按钮与普通菜单项的横向偏移；三个区域标题使用同一视图和排版规则。


## 展示与菜单跟踪

`WakeSectionHeaderView` 根据完整文本测量宽度并即时布局；`MenuToggleSwitch` 自绘开启/关闭颜色，避免非激活菜单窗口把开启态绘制成灰色。`MenuChoiceRow` 通过菜单内控件处理预设值点击，不结束菜单跟踪。

主界面使用 AppKit `NSPopover` 和 `NSVisualEffectView`，用同一容器呈现防休眠总开关、锁屏单选项与结束条件；具体时长也使用非阻塞 NSPopover。选择预设值后收起两级子菜单并保留主窗口，Esc 每次收起最深一层。NSMenu 仅作为状态和选项数据模型，不管理任何可见控件。

每列菜单只高亮一行。进入同列其他行时，立即清除旧高亮、取消待展开任务并收起旧子菜单。鼠标经过父行与子菜单之间的空隙时，保留 250 毫秒宽限时间，重新检查鼠标是否仍在对应行或弹窗内容内，再决定收起。进入弹窗时取消待关闭任务；切换时长、关闭窗口或退出时也取消任务，避免旧任务关闭新弹窗。该行为使用一次性延迟任务，不增加持续鼠标轮询。

控件保存在独立映射中，不能同时赋给 `NSMenuItem.view`，否则 AppKit 的菜单排版会覆盖弹出窗口中的视图位置。根菜单与防休眠分组采用统一的纵向坐标布局，`menuLayoutFits` 检查实际行边界与相邻行覆盖。

状态回调合并到一次主队列更新，配置和状态未变化时跳过控件赋值。窗口尺寸及行布局只在可见项或尺寸变化时重算；图标和鼠标跟踪区域复用。显示器 Gamma 只在启动、黑屏切换和显示器事件时采样。状态序列化及原子写盘使用串行后台队列，正常退出等待完成。`performance` 诊断字段记录界面更新、标签更新、布局、显示器采样和状态写入次数。

App 条件入口复用 `MenuChoiceRow`，带右侧箭头与动态勾选。选择器优先以右侧第三级弹窗打开。右侧空间不足时，选择器替换中间的条件菜单，避免遮住主菜单。应用成功或取消后保留主菜单。打开时异步扫描应用，搜索只过滤内存中的候选列表，图标按可见行加载。当前会话的 App 名称以顿号分隔，超宽时由 Core Animation 循环滚动，悬停暂停，关闭菜单后移除动画。屏幕操作使用透明按钮接收点击与独立标签绘制文字，避免非激活菜单窗口把文字颜色变淡。

更新恢复路径从保存的状态读取原开始/结束时间，按剩余期限重新建立连续计时，不重置原时长；已经到期的会话保持结束状态。

更新恢复还读取独立黑屏状态；`BlackoutController.resume` 使用相同的首次确认和快捷键可用性检查，重新应用既有黑屏不增加累计次数。恢复命令始终可执行。
