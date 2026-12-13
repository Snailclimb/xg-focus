# XG Focus 标志

![应用图标、横版标志、深色背景版与单色版](preview.png)

眼睛轮廓中间的橙色计时器代表专注。指针指向轮廓上的圆点，和菜单面板里标记下一次眼休的圆点呼应。

| 文件 | 用途 |
| --- | --- |
| [xg-focus.svg](xg-focus.svg) | 透明底主标志，适合浅色背景 |
| [xg-focus-dark.svg](xg-focus-dark.svg) | 深色背景用的亮色标志 |
| [xg-focus-mono.svg](xg-focus-mono.svg) | 单色标志，指针镂空，内联使用时通过 `color` 设置颜色 |
| [xg-focus-lockup.svg](xg-focus-lockup.svg) | 横版图文组合，字形已转成路径，无需安装字体 |
| [xg-focus-app.svg](xg-focus-app.svg) | macOS 应用图标母版，已包含透明边距 |

## 更新应用图标

修改 `xg-focus-app.svg` 后，在 Mac 上从仓库根目录运行下面的命令。脚本读取 Xcode 的 `AppIcon.appiconset/Contents.json` 并重新生成各个尺寸的 PNG。

```sh
swift scripts/render-icons.swift
```

菜单面板左上角的 `FocusMark` 由 SwiftUI 按主标志的 256 × 192 坐标绘制，以便跟随所选配色。修改轮廓时，请同步更新 `MenuBarPanelView.swift` 中的路径。
