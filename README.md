# EyePomo

EyePomo 是一个 macOS 13+ 菜单栏应用，目标很窄：提醒长时间盯屏的人按 20-20-20 规则休息眼睛，同时提供一套轻量番茄钟。

它常驻菜单栏，不需要账号，也不依赖云服务。专注、眼休、跳过、稍后、空闲推测休息这些行为会写入本地 JSONL 日志，再派生出今日、月度、年度统计、JSON 摘要缓存和 Markdown 月度记录，方便之后用本地 AI 或普通文本工具回看自己的使用节奏。

做 EyePomo 不是为了重复造一个番茄钟或护眼提醒轮子。试过一圈现有工具后，我发现它们要么功能太重，要么一些功能细节没法满足我的使用要求。于是我花了几个小时用 Codex 写出初版，又继续花了几个小时打磨体验细节。现在它保持得很小，但日常使用已经比较简单好用。

## 界面预览

| 开始前 | 专注中 |
| --- | --- |
| <img src="assets/screenshots/menu-bar-ready.png" alt="按默认时长专注，或专注到下一次眼休" width="320"> | <img src="assets/screenshots/menu-bar-panel.png" alt="进度条标出了下一次眼休，并显示预计结束时间和每日目标" width="320"> |

| 眼休与番茄休息合并 | 眼休中 |
| --- | --- |
| <img src="assets/screenshots/menu-bar-aligned.png" alt="专注结束后一起休息" width="320"> | <img src="assets/screenshots/menu-bar-eye-break.png" alt="眼休倒计时与完成、稍后、跳过操作" width="320"> |

<p align="center">
  <img src="assets/screenshots/weekly-review.png" alt="7 天回顾示例，番茄在上方，完成和跳过的眼休在下方" width="660">
</p>

| 护眼设置 | 音频设置 |
| --- | --- |
| <img src="assets/screenshots/settings-eye-care.png" alt="护眼设置" width="420"> | <img src="assets/screenshots/settings-audio.png" alt="音频设置" width="420"> |

| 番茄钟设置 | 界面设置 |
| --- | --- |
| <img src="assets/screenshots/settings-pomodoro.png" alt="番茄钟设置" width="420"> | <img src="assets/screenshots/settings-appearance.png" alt="界面设置" width="420"> |

<p align="center">
  <img src="assets/screenshots/stats-dashboard.png" alt="数据统计视图" width="720">
</p>

## 从菜单栏开始一轮

- **只改这一轮**　点击开始按钮旁的下拉箭头，可直接启动 10、15、25 或 45 分钟的专注。与默认时长相同的选项只保留在主按钮上。
- **专注到下次眼休**　假设下次眼休还剩 14 分 21 秒，常规番茄是 25 分钟。点击这个按钮，本轮就跑 14 分 21 秒，到点进入番茄休息。这个选项在自动提醒有效、距离眼休至少 5 分钟、常规番茄会被眼休打断且休息能合并时出现。稍后提醒期间不会出现。
- **看清下一次打断**　进度条的青色圆点标出本轮专注中预计出现的眼休。若两次休息能合并，面板直接显示合并提示。暂停专注、手动眼休和修改设置可能改变下一次提醒时间，已开始的专注时长保持不变。
- **少点一下**　按住 ⌥ Option 点按菜单栏图标，可开始常规专注、暂停或继续。正在眼休或番茄休息时只切换面板，避免误结束休息。

完整一轮计入每日目标。专注秒数按本地自然日汇总后取整分钟，避免每轮都损失不足一分钟的部分。

## 7 天回顾与 AI 复盘

从菜单栏面板点「7 天回顾」，也可以在「设置 → 数据 → 今日」打开。回顾包含今天和之前 6 个本地自然日。图表按完成或跳过的时间归类。今天仍在进行中，空白表示没有相应记录。

- **找出常被跳过的眼休。** 中线上方是已完成的番茄，下方是已完成和跳过的眼休。悬停可预览数字，单击可固定选择。「按小时」把 7 天里的同一小时合在一起。只有至少 2 天有记录、某个时段有至少 2 次同类记录且单独领先时，应用才会指出高峰。次数无法衡量效率。
- **看看第一轮通常何时开始。** 从同一天能匹配开始和完成记录的番茄里，选出每天最早开始的一轮。最近 7 天中至少 3 天的首轮开始时间落在同一小时范围内，回顾底部才会展示集中时段、匹配天数和时长中位数。跳过、跨日和缺失配对的轮次不会作为样本。两个独立时段并列时不推荐。该分析直接在本机计算，无需 AI。
- **按习惯开始一轮。** 空闲时可用首轮时长中位数开始专注，也可以选较短的试用时长，取常规设置和 15 分钟中较短的一个。下一轮恢复常规时长。已有计时或眼休时会显示当前状态。
- **带走周报。** 「导出 Markdown」让你选择保存位置。文件包含具体日期、每日和分时数字，以及当时保留的设备端建议。可以直接用文本工具阅读。

### 用 AI 看一看

<p align="center">
  <img src="assets/screenshots/ai-review.png" alt="选择复盘主题，预览完整提示词，再决定是否复制或使用设备端模型" width="550">
</p>

点「AI 复盘」后，选「安排明天」「专注时段」或「眼休习惯」。预览里只包含问题和相关的每日、分时汇总，省略了具体日期、文件路径、会话 ID 和原始日志。只选专注时，提示词中没有眼休记录，反之亦然。上图使用示例数据。

1. 在支持当前语言且模型可用的 macOS 26 及以上设备上，点「在本机生成」可调用 Apple 设备端模型。建议仅保留在本次回顾中，关闭窗口、切换语言或对应统计变化后会清除。需要留存时可导出 Markdown。
2. 也可以复制提示词，或点已安装的 ChatGPT、Claude、DeepSeek Harness 等应用。EyePomo 把预览文字复制到这台 Mac 的剪贴板并打开所选应用。粘贴和发送均由你操作，第三方应用可能联网。无需提供日志目录或 API 密钥。

「安排明天」和「专注时段」的提示词会在有足够记录时加入首轮汇总。「眼休习惯」不会包含首轮汇总。图表、时段观察和短专注均可离线使用。

## 功能状态

已经落地的部分：

- 菜单栏常驻：使用 `NSStatusItem + NSPopover`，App 默认以 accessory 模式运行，不占 Dock。
- 20-20-20 眼休：默认每 20 分钟提醒一次，每次 20 秒。面板和遮罩同步显示倒计时，关闭遮罩也能从面板完成、稍后或跳过眼休。
- 番茄钟：默认 25 分钟专注、5 分钟短休、15 分钟长休，每完成 4 个专注阶段进入长休。中途修改时长从下一阶段开始生效。
- 每日目标：在「设置 → 番茄钟」中设置每天完成 1 到 24 个番茄，默认 8 个。面板显示今日进度，跨日自动刷新。只有倒计时结束才计入完成数、专注分钟和长休进度。「跳过专注」直接进入短休。
- 临时静音：右键菜单栏图标可暂停提醒 1 小时或静音到当天结束。可在面板和右键菜单中提前恢复眼休提醒。会议模式独立控制。
- 打扰合并：眼休临近番茄休息时会推迟，避免短时间内连续弹提醒。
- 空闲与系统事件：支持 idle、睡眠、唤醒、锁屏、解锁等状态输入。
- 工作时段：默认 9:00 到 18:00 内启用提醒，可在偏好设置中调整。
- 本地统计：数据页支持今日、月度和年度范围，展示番茄、专注时长、眼休完成 / 跳过、推断休息、最长连续使用、近 7 天趋势和年度热力图。
- 本地数据：JSONL 日志是事实来源，Markdown 月度记录和 JSON 摘要缓存都可由事件重建，支持切换数据目录、打开日志 / 缓存目录和生成月度 Markdown。
- 护眼滤镜：可选暖色半透明覆盖层，按屏幕数量创建 AppKit 面板。
- 提示音资源：内置 9 个短提示音，来源见 `EyePomoApp/Resources/Sounds/THIRD_PARTY_AUDIO.md`。

暂时不做的部分：

- 账号、云同步、团队协作、订阅支付。
- 待办事项、项目管理、日历同步。
- App 或网站屏蔽、应用追踪、截图、剪贴板历史。
- Apple Watch / iOS 同步。

## 项目结构

```text
.
├── EyePomo.xcodeproj
├── EyePomoApp
│   ├── App
│   ├── Features
│   │   ├── MenuBar
│   │   ├── Overlay
│   │   ├── Settings
│   │   └── Stats
│   ├── Infrastructure
│   └── Resources
├── Packages
│   └── EyePomoCore
└── 护眼番茄钟 Mac App 系统设计方案.md
```

`EyePomoCore` 只放领域逻辑：状态模型、事件、纯 reducer、时间抽象、统计汇总和 Markdown 渲染。它不引入 SwiftUI、AppKit、UserNotifications、ServiceManagement 这类 macOS UI 或系统框架。

`EyePomoApp` 负责 macOS 表面层：状态栏入口、popover、设置窗口、通知、登录项、空闲检测、工作区事件、遮罩面板、本地文件路径和事件持久化。用户动作和系统事件会转换成 `AppEvent` 交给核心包处理，App 目标再执行返回的 `AppEffect`。

## 数据放在哪里

默认数据目录：

```text
~/Library/Application Support/EyePomo/
```

也可以在「设置 → 数据」中选择自定义数据目录。切换目录时，EyePomo 只复制下列命名格式的日志、月报和缓存，跳过符号链接与无关文件，保留目标目录中的同名文件。若目标已有同月的事件日志，两个文件不会自动合并，原目录仍保留原始记录。若目标中的 `state.json` 无法识别为 EyePomo 快照，应用会提示另选目录。

主要文件：

- `Logs/events-YYYY-MM.jsonl`：原始事件日志，每行一个 `EventEnvelope`。
- `Journals/YYYY-MM.md`：由事件派生出的月度 Markdown 记录。
- `Summaries/month-YYYY-MM.json`：月度摘要缓存。
- `Summaries/year-YYYY.json`：年度摘要缓存。
- `state.json`：崩溃恢复用的状态快照。

统计只读取 `Logs/events-YYYY-MM.jsonl` 格式的月度日志。遇到损坏或未写完的行，EyePomo 会保留原始内容，继续读取其他有效记录，并在月报中标明跳过的行数。在「设置 → 数据 → 月度 Markdown 摘要」中点「重新生成」，可以从事件日志重建本月记录和摘要缓存。

重复打开统计时，应用会重新读取文件并核对原始字节。未变化的内容可以复用内存中的解析结果，完整行后新增的记录只需解析新增部分。遇到覆盖、截断或未完成的尾行，会重新解析相应文件。内存缓存最多保留 12 个月文件，按原始字节和事件数组估算 16 MiB 预算，不新增磁盘数据库。

专注或番茄休息运行时，应用会在阶段切换和大约每 30 秒保存一次恢复快照。重新打开后，未结束的阶段会停在上次保存的剩余时间，点击「继续」即可恢复。退出期间不累计专注时长，眼休从启动时重新计时。

## 编译运行

### 本机更新

先从菜单栏退出 EyePomo，再在仓库根目录执行以下命令。需要安装 Xcode 并对 `/Applications` 有写入权限。

```sh
swift scripts/install-local.swift
```

脚本构建 Release 版本并检查签名，使用临时数据运行界面自检。通过后会更新并启动 `/Applications/EyePomo.app`。更新沿用原应用路径和数据目录，旧应用移到废纸篓。脚本拒绝降级，不会清理其他目录的开发副本或更改登录项。本机构建只供自己使用。

### 开发与测试

先确认 Xcode scheme：

```sh
xcodebuild -list -project EyePomo.xcodeproj
```

编译 App：

```sh
xcodebuild -project EyePomo.xcodeproj -scheme EyePomo -destination 'platform=macOS' build
```

核心包测试：

```sh
swift test --package-path Packages/EyePomoCore
```

在仓库根目录执行 `swift test`，可验证 JSONL 读写、数据迁移、快照恢复、跨月回顾和 AI 建议处理。测试使用临时目录，不需要已下载的模型。

运行 `swift run EyePomo --run-ui-diagnostics` 可检查原生菜单栏面板、设置与回顾窗口、滤镜、眼休遮罩、本地记录和设备端模型可用性。自检还会确认打开菜单和设置时没有控件被自动选中。若已启用 macOS 键盘导航，还会检查 Tab 能否进入控件。自检使用独立临时目录和默认偏好，运行时会短暂显示窗口和遮罩，完成后自动退出。自检不会生成 AI 建议、复制文字或打开第三方工具。

## 菜单栏入口提示

EyePomo 的主入口在 macOS 菜单栏右侧。小屏幕、刘海屏或菜单栏图标过多时，系统可能会把部分菜单栏项目直接隐藏起来，看起来像是 App 没有入口。外接更大显示器后通常会恢复可见。

如果启动后没有看到 EyePomo：

- 确认 App 已经运行：`pgrep -x EyePomo`。
- 在 `系统设置` -> `菜单栏` 中确认 EyePomo 允许显示在菜单栏。
- 如果使用 Bartender、iBar、Hidden Bar、Ice 等菜单栏管理工具，检查 EyePomo 是否被收进隐藏区。
- 临时退出一些菜单栏应用，或连接更大外接显示器，确认是否只是菜单栏空间不足。
- 如果 EyePomo 已在后台运行，也可以从 Finder 或 Launchpad 再次打开 EyePomo，它会弹出设置窗口作为兜底入口。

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
EyePomoApp/Resources/Sounds/THIRD_PARTY_AUDIO.md
```

## 许可证

项目代码许可证尚未声明。音频素材按其来源文件中的 CC0 条款使用。
