# <img src="assets/brand/xg-focus-app.svg" alt="" width="52" align="middle"> XG Focus — 护眼与专注助手

**[⬇ 下载 XG Focus 0.4.1 通用版 DMG（4.8 MB）](https://github.com/Snailclimb/xg-focus/releases/download/v0.4.1/xg-focus-v0.4.1.dmg)**　·　[版本说明](https://github.com/Snailclimb/xg-focus/releases/tag/v0.4.1)　·　[SHA-256 校验文件](https://github.com/Snailclimb/xg-focus/releases/download/v0.4.1/xg-focus-v0.4.1.dmg.sha256)

支持 macOS 13 及以上版本，适用于 Apple Silicon 和 Intel Mac，无需安装 Xcode。

**首次安装**　打开 DMG，把 **XG Focus.app** 拖到 **Applications（应用程序）** 文件夹。从「应用程序」打开 XG Focus，然后点击屏幕右上方的菜单栏图标。应用默认不显示在 Dock 中。

> [!IMPORTANT]
> **首次打开可能被 macOS 拦截。** 0.4.1 没有 Developer ID 发布签名，未经 Apple 公证。若提示无法验证开发者，请先[核对下载文件](#校验下载文件)。仅在确认来源可信后，前往「系统设置 → 隐私与安全性」，找到 XG Focus，点「仍要打开」，再确认「打开」。[查看 Apple 官方说明](https://support.apple.com/zh-cn/102445)

## 关于 XG Focus

XG Focus 是一款常驻 Mac 菜单栏的番茄钟。专注计时和眼休提醒共用一个表盘，开始前就能看出下一次眼休会不会打断这一轮。

离下次眼休还有 **14 分 21 秒**，现在要开一个 25 分钟的番茄吗？

你可以照常开始，中途按提醒休息眼睛。也可以点 **「专注到下次眼休」**，让这一轮在眼休时结束，把两次休息合成一次。这一轮完成后照样计入今日目标，下一轮仍是 25 分钟。

无需账号，记录保存在本机。你可以离线回顾过去 7 天的专注和眼休习惯，导出 Markdown 周报。支持 Apple 设备端模型的 Mac 还可以在本机生成复盘建议。

[安装与更新](#安装与更新) · [开始第一轮](#从菜单栏开始一轮) · [7 天回顾与 AI 复盘](#7-天回顾与-ai-复盘) · [数据存放位置](#数据放在哪里)

| 开始前，选择这一轮的时长 | 专注中，青绿色圆点标出下一次眼休 |
| --- | --- |
| <img src="assets/screenshots/menu-bar-ready.png" alt="按默认时长专注，或专注到下一次眼休" width="320"> | <img src="assets/screenshots/menu-bar-panel.png" alt="表盘标出了下一次眼休，并显示预计结束时间和每日目标" width="320"> |

*截图使用示例数据。默认配色中，橙红代表专注，青绿代表眼休与休息。*

## 安装与更新

### 使用 DMG 安装或更新

1. [下载 0.4.1 安装包](https://github.com/Snailclimb/xg-focus/releases/download/v0.4.1/xg-focus-v0.4.1.dmg)。如果正在运行 XG Focus 或 EyePomo，先从菜单栏退出旧版。
2. 双击 DMG，将 `XG Focus.app` 拖入 `Applications`。如果已有同名应用，选择「替换」。
3. 推出磁盘映像，从「应用程序」打开 XG Focus。等待眼休时菜单栏图标是一只眼睛，工作时段外会变成月亮。[找不到菜单栏图标？](#菜单栏入口提示)

从 EyePomo 升级时，新版会沿用原有设置和记录。确认数据正常后，可将旧的 `EyePomo.app` 移到废纸篓。如果之前启用了登录启动，请检查系统登录项，只保留 XG Focus。

### 校验下载文件

将 DMG 和 [SHA-256 校验文件](https://github.com/Snailclimb/xg-focus/releases/download/v0.4.1/xg-focus-v0.4.1.dmg.sha256) 放在同一文件夹，在该目录打开终端并运行以下命令。

```sh
shasum -a 256 -c xg-focus-v0.4.1.dmg.sha256
```

显示 `xg-focus-v0.4.1.dmg: OK` 表示文件与发布版本一致。如果校验失败，请勿打开，建议从版本发布页重新下载。

### 从源码安装

从源码安装需要支持 Swift 6 的 Xcode，以及向 `/Applications` 写入文件的权限。在仓库根目录运行以下命令。

```sh
swift scripts/install-local.swift
```

脚本会构建 Release 版本、验证签名并用临时数据运行界面自检。通过后会安装并启动 `/Applications/XG Focus.app`。

<details>
<summary>用源码安装脚本更新正在运行的应用，或从 EyePomo 升级</summary>

可以先从菜单栏退出应用再执行上面的命令。要让正在进行的番茄钟继续计时，请改用下面的命令。

```sh
swift scripts/install-local.swift --relaunch
```

构建和自检通过后，脚本会请求应用正常退出。新版在 60 秒内读到这次退出保存的快照时，会沿用原来的截止时间。已暂停的计时保持暂停。

从 EyePomo 升级时，脚本会将 `/Applications/EyePomo.app` 原地升级为 `/Applications/XG Focus.app`，把旧版本移入废纸篓，再启动新版。只有应用和 macOS 均已启用登录启动时，才会为新路径重新注册登录项。如果两个名称的应用都已存在，或安装会导致降级，脚本会停止。本机构建仅供自己使用。

</details>

## 从菜单栏开始一轮

默认一轮专注 25 分钟，眼休每 20 分钟提醒一次，每次 20 秒。两个计时器各自运行。点「开始专注」会保留原定的眼休时间。如果眼休到点时这轮专注只剩 2 分钟或更短，应用会把眼休推迟到专注结束。

- **只改这一轮**　点击开始按钮旁的下拉箭头，可直接启动 10、15、25 或 45 分钟的专注。与默认时长相同的选项只保留在主按钮上。
- **看懂表盘**　表盘上的空心圆沿刻度前进，实心圆标出本轮专注中预计出现的眼休。若两次休息能合并，面板直接显示合并提示。暂停专注、手动眼休和修改设置可能改变下一次提醒时间，已开始的专注时长保持不变。
- **暂停、跳过或重置**　专注时直接点主按钮即可暂停或继续。点击右侧的「⋯」可以选择跳过本轮并进入短休，或重置番茄。
- **用快捷操作**　按住 ⌥ Option 点按菜单栏图标，可开始常规专注、暂停或继续。正在眼休或番茄休息时只切换面板，避免误结束休息。

完整一轮计入每日目标。专注秒数按本地自然日汇总后取整分钟，避免每轮都损失不足一分钟的部分。

点面板右上角的齿轮进入设置。按 ⌘1 到 ⌘6 可依次打开护眼、番茄钟、时间与提醒、声音、数据和界面。在「番茄钟」里调整时长或长休间隔时，上方会预览完整一组所需时间，包含最后一次长休。临时选择的单轮时长不会改变预览。

<details>
<summary>为什么有时看不到「专注到下次眼休」？</summary>

这个选项只在开始新一轮之前出现。看不到时，可以检查下面三点。

- 自动眼休提醒已开启，当前和预计眼休时间都在允许提醒的时段内。选择「稍后」后，这次提醒不会显示该选项。
- 距眼休至少还有 5 分钟，而且按常规时长开始的话，眼休到点时专注还剩 **超过 2 分钟**。如果只剩 2 分钟或更短，应用会自动合并休息。
- 下一次番茄休息的时长足够覆盖眼休。

</details>

<details>
<summary>查看「结束后一起休息」和眼休倒计时</summary>

| 眼休与番茄休息合并 | 眼休中 |
| --- | --- |
| <img src="assets/screenshots/menu-bar-aligned.png" alt="专注结束后一起休息" width="320"> | <img src="assets/screenshots/menu-bar-eye-break.png" alt="眼休倒计时与完成、稍后、跳过操作" width="320"> |

</details>

## 7 天回顾与 AI 复盘

从菜单栏面板点「7 天回顾」，也可以在「设置 → 数据 → 今日」打开。回顾包含今天和之前 6 个本地自然日。图表按完成或跳过的时间归类。今天仍在进行中，空白表示没有相应记录。

<p align="center">
  <img src="assets/screenshots/weekly-review.png" alt="7 天回顾示例，番茄在上方，完成和跳过的眼休在下方" width="660">
</p>

- **找出常被跳过的眼休。** 中线上方是已完成的番茄，下方是已完成和跳过的眼休。悬停可预览数字，单击可固定选择。键盘焦点进入图表后，可用左右方向键切换日期或小时。「按小时」把 7 天里的同一小时合在一起。只有至少 2 天有记录、某个时段有至少 2 次同类记录且单独领先时，应用才会指出高峰。次数无法衡量效率。
- **看看第一轮通常何时开始。** 从同一天能匹配开始和完成记录的番茄里，选出每天最早开始的一轮。最近 7 天中至少 3 天的首轮开始时间落在同一小时范围内，回顾底部才会展示集中时段、匹配天数和时长中位数。跳过、跨日和缺失配对的轮次不会作为样本。两个独立时段并列时不推荐。该分析直接在本机计算，无需 AI。
- **按习惯开始一轮。** 空闲时可用首轮时长中位数开始专注，也可以选较短的试用时长，取常规设置和 15 分钟中较短的一个。下一轮恢复常规时长。已有计时或眼休时会显示当前状态。
- **带走周报。** 「导出 Markdown」让你选择保存位置。文件包含具体日期、每日和分时数字，以及当时保留的设备端建议。可以直接用文本工具阅读。

### 用 AI 看一看

<p align="center">
  <img src="assets/screenshots/ai-review.png" alt="选择复盘主题，预览完整提示词，再决定是否复制或使用设备端模型" width="550">
</p>

点「AI 复盘」后，选「安排明天」「专注时段」或「眼休习惯」。点击「展开全文」可以专心查看提示词。预览里只包含问题和相关的每日、分时汇总，省略了具体日期、文件路径、会话 ID 和原始日志。只选专注时，提示词中没有眼休记录，反之亦然。上图使用示例数据。

1. 在支持当前语言且模型可用的 macOS 26 及以上设备上，点「在本机生成」可调用 Apple 设备端模型。建议仅保留在本次回顾中，关闭窗口、切换语言或对应统计变化后会清除。需要留存时可导出 Markdown。
2. 也可以复制提示词，或点已安装的 ChatGPT、Claude、DeepSeek Harness 等应用。XG Focus 把预览文字复制到这台 Mac 的剪贴板并打开所选应用。粘贴和发送均由你操作，第三方应用可能联网。无需提供日志目录或 API 密钥。

「安排明天」和「专注时段」的提示词会在有足够记录时加入首轮汇总。「眼休习惯」不会包含首轮汇总。图表、时段观察和短专注均可离线使用。

## 更多功能与设置

<details>
<summary>查看护眼、声音、番茄钟、界面和统计页截图</summary>

| 护眼设置 | 声音设置 |
| --- | --- |
| <img src="assets/screenshots/settings-eye-care.png" alt="护眼设置" width="420"> | <img src="assets/screenshots/settings-audio.png" alt="声音设置" width="420"> |

| 番茄钟设置 | 界面设置 |
| --- | --- |
| <img src="assets/screenshots/settings-pomodoro.png" alt="番茄钟设置" width="420"> | <img src="assets/screenshots/settings-appearance.png" alt="界面设置" width="420"> |

<p align="center">
  <img src="assets/screenshots/stats-dashboard.png" alt="数据统计视图" width="720">
</p>

</details>

| 功能 | 可以做什么 |
| --- | --- |
| 20-20-20 眼休 | 在面板或全屏遮罩查看倒计时，选择完成、稍后或跳过。关闭遮罩后仍可从菜单栏操作。 |
| 番茄钟 | 默认专注 25 分钟、短休 5 分钟，每完成 4 轮进入 15 分钟长休。中途修改时长从下一阶段生效。 |
| 每日目标 | 每天可设 1 到 24 个番茄，默认 8 个。跳过专注会直接进入短休，不计入完成数、专注分钟和长休进度。 |
| 工作时段 | 默认在 9:00 到 18:00 自动提醒，时段外仍能手动专注。应用也会根据空闲、锁屏、睡眠和唤醒状态调整提醒。 |
| 会议与静音 | 可从面板开启会议模式，也能右键点菜单栏图标，暂停提醒 1 小时或静音到今天结束。随时可以提前恢复。 |
| 界面与声音 | 可选暖色屏幕滤镜、9 个短提示音和 4 套界面配色。切换配色时能预览自己的计时时长。 |
| 本地统计 | 查看今日、月度和年度统计，包括专注时长、完成和跳过的眼休、推断休息、最长连续使用时间、近 7 天趋势和年度热力图。 |
| 数据管理 | 可更换数据目录，打开日志和缓存目录，或从本地 JSONL 日志重新生成 Markdown 月报和 JSON 摘要。 |

## 为什么做 XG Focus

我试过不少番茄钟和护眼工具，有些功能太多，有些用起来总有几个细节不顺手。于是我花了几个小时用 Codex 写出初版，又花了几个小时打磨日常最常用的操作。

就拿休息提醒来说，眼休和番茄钟各自准时，可能意味着刚休息过，过一两分钟又要停下来。XG Focus 会把这两次休息安排在一起。

我希望 XG Focus 保持轻量。下面这些功能暂时不在计划内。

- 账号、云同步、团队协作、订阅支付。
- 待办事项、项目管理、日历同步。
- App 或网站屏蔽、应用追踪、截图、剪贴板历史。
- Apple Watch / iOS 同步。

## 数据放在哪里

XG Focus 原名 EyePomo。为保留计时、设置和历史记录，应用沿用原来的标识和默认数据目录。升级时无需移动文件。

```text
~/Library/Application Support/EyePomo/
```

也可以在「设置 → 数据」中选择自定义数据目录。切换目录时，XG Focus 只复制下列命名格式的日志、月报和缓存，跳过符号链接与无关文件，保留目标目录中的同名文件。若目标已有同月的事件日志，两个文件不会自动合并，原目录仍保留原始记录。若目标中的 `state.json` 无法识别为 XG Focus 快照，应用会提示另选目录。

主要文件：

- `Logs/events-YYYY-MM.jsonl`：原始事件日志，每行一个 `EventEnvelope`。
- `Journals/YYYY-MM.md`：由事件派生出的月度 Markdown 记录。
- `Summaries/month-YYYY-MM.json`：月度摘要缓存。
- `Summaries/year-YYYY.json`：年度摘要缓存。
- `state.json`：崩溃恢复用的状态快照。

统计只读取 `Logs/events-YYYY-MM.jsonl` 格式的月度日志。遇到损坏或未写完的行，XG Focus 会保留原始内容，继续读取其他有效记录，并在月报中标明跳过的行数。在「设置 → 数据 → 月度 Markdown 摘要」中点「重新生成」，可以从事件日志重建本月记录和摘要缓存。

重复打开统计时，应用会重新读取文件并核对原始字节。未变化的内容可以复用内存中的解析结果，完整行后新增的记录只需解析新增部分。遇到覆盖、截断或未完成的尾行，会重新解析相应文件。内存缓存最多保留 12 个月文件，按原始字节和事件数组估算 16 MiB 预算，不新增磁盘数据库。

专注或番茄休息运行时，应用会在阶段切换和大约每 30 秒保存一次恢复快照。重新打开后，未结束的阶段会停在上次保存的剩余时间，点击「继续」即可恢复。退出期间不累计专注时长，眼休从启动时重新计时。

## 菜单栏入口提示

XG Focus 的主入口在 macOS 菜单栏右侧。小屏幕、刘海屏或菜单栏图标过多时，系统可能会把部分菜单栏项目直接隐藏起来，看起来像是 App 没有入口。外接更大显示器后通常会恢复可见。

如果启动后没有看到 XG Focus：

- 确认 App 已经运行：`pgrep -x "XG Focus"`。
- 在 `系统设置` -> `菜单栏` 中确认 XG Focus 允许显示在菜单栏。
- 如果使用 Bartender、iBar、Hidden Bar、Ice 等菜单栏管理工具，检查 XG Focus 是否被收进隐藏区。
- 临时退出一些菜单栏应用，或连接更大外接显示器，确认是否只是菜单栏空间不足。
- 如果 XG Focus 已在后台运行，也可以从 Finder 或 Launchpad 再次打开 XG Focus，它会弹出设置窗口作为兜底入口。

## 项目结构

```text
.
├── XGFocus.xcodeproj
├── XGFocusApp
│   ├── App
│   ├── Features
│   │   ├── MenuBar
│   │   ├── Overlay
│   │   ├── Settings
│   │   └── Stats
│   ├── Infrastructure
│   └── Resources
├── Packages
│   └── XGFocusCore
└── 护眼番茄钟 Mac App 系统设计方案.md
```

`XGFocusCore` 只放领域逻辑：状态模型、事件、纯 reducer、时间抽象、统计汇总和 Markdown 渲染。它不引入 SwiftUI、AppKit、UserNotifications、ServiceManagement 这类 macOS UI 或系统框架。

`XGFocusApp` 使用 `NSStatusItem` 和 `NSPopover` 实现菜单栏入口，负责设置窗口、通知、登录项、空闲检测、工作区事件、遮罩面板、本地文件路径和事件持久化。用户动作和系统事件会转换成 `AppEvent` 交给核心包处理，App 目标再执行返回的 `AppEffect`。

## 开发与测试

先确认 Xcode scheme：

```sh
xcodebuild -list -project XGFocus.xcodeproj
```

编译 App：

```sh
xcodebuild -project XGFocus.xcodeproj -scheme XGFocus -destination 'platform=macOS' build
```

核心包测试：

```sh
swift test --package-path Packages/XGFocusCore
```

在仓库根目录执行 `swift test`，可验证 JSONL 读写、数据迁移、快照恢复、跨月回顾和 AI 建议处理。测试使用临时目录，不需要已下载的模型。

运行 `swift run XGFocus --run-ui-diagnostics` 可检查原生菜单栏面板、设置与回顾窗口、滤镜、眼休遮罩、本地记录和设备端模型可用性。自检还会确认打开菜单和设置时没有控件被自动选中。若已启用 macOS 键盘导航，还会检查 Tab 能否进入控件。自检使用独立临时目录和默认偏好，运行时会短暂显示窗口和遮罩，完成后自动退出。自检不会生成 AI 建议、复制文字或打开第三方工具。

## 开发约束

- 运行倒计时使用 `AppClock`、`AppInstant`、`Deadline` 这类项目时间抽象，不用墙上时间计算剩余秒数。
- reducer 保持纯函数，不做文件 I/O、定时器、通知、窗口操作或系统 API 调用。
- AppKit 和 SwiftUI 层只负责输入转换与效果执行，不重复实现专注、眼休、合并提醒这些领域决策。
- 事件追加通过 `EventStore` actor 串行写入。
- 增加 macOS 14+ API 时需要可用性检查，并保留 macOS 13 路径。
- 不从 `reference/figma-make-react/` 引入生产依赖。那部分只作为视觉和交互参考。

## 声音素材

内置提示音来自 Kenney Interface Sounds 1.0，许可证为 CC0。仓库只提交转换后的 CAF 文件，没有提交原始 ZIP。

详情见：

```text
XGFocusApp/Resources/Sounds/THIRD_PARTY_AUDIO.md
```

## 许可证

项目代码许可证尚未声明。音频素材按其来源文件中的 CC0 条款使用。
