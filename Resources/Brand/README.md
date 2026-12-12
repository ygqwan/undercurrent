# undercurrent 品牌与图标资源

图形以 U 形轮廓与水流线条表达 undercurrent。深蓝色作为应用图标基底，浅色 U 形和青色水流用于识别；菜单栏使用单色模板以适配 macOS 明暗外观。

| 文件 | 用途 |
| --- | --- |
| `brand-spec.json` | 品牌名称、GitHub、包标识和矢量路径的设计源数据 |
| `AppIcon.svg` | 1024 × 1024 应用图标的矢量版本 |
| `AppIcon.png` | 1024 × 1024 RGBA 应用图标 |
| `AppIcon.iconset/` | macOS 16、32、128、256、512 点及各 @2x 尺寸 |
| `AppIcon.icns` | 实际应用与 Finder 使用的 macOS 图标 |
| `Logo.svg` | 适合浅色背景的透明品牌图形 |
| `MenuBarIcon.svg` | 单色菜单栏矢量图 |
| `MenuBarIconTemplate.pdf` | 应用使用的矢量模板，自动适配系统明暗外观 |
| `MenuBarIconTemplate.png`、`@2x.png` | 18px／36px 菜单栏位图备用资源 |

修改 `brand-spec.json` 后，从项目根目录运行 `zsh scripts/generate-icons.sh`。生成过程使用 macOS 的 CoreGraphics、ImageIO 和 iconutil，不需要第三方库。

应用打包时将 ICNS、1024px PNG 和菜单栏 PDF 放入 `Contents/Resources/`，`Info.plist` 的 `CFBundleIconFile` 指向 `AppIcon.icns`。应用图标与菜单栏图标不会从参考项目复制。

项目地址：https://github.com/ygqwan/undercurrent
