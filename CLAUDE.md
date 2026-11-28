# Herdr Float

macOS 菜单栏 App，用全局悬浮窗显示 Herdr 里 agent 的任务状态。用户文档有两份，内容要同步改：`README.md`（英文，默认）和 `README.zh-CN.md`（中文）。设计与计划见 `docs/superpowers/`。

## 命令

```bash
swift build                # 编译
swift test                 # 单元测试（XCTest，约 6 秒，CoreFeedTests 会起假 hc 子进程）
bash scripts/install.sh    # 编 release → 拼 App（图标、版本号）→ Apple Development 证书签名 → 装到 /Applications → 重启
swift scripts/make-icon.swift   # 重新生成 Resources/AppIcon.icns
bash scripts/package.sh    # 打给别的 Mac 用的安装包 build/Herdr-Float-<版本>.zip（个人证书签名、未公证，对方要跑 xattr）
```

改完代码先跑 `swift test`。界面相关的改动要 `install.sh` 装上后实际看一眼。

## 结构

| Target | 内容 | 测试 |
|---|---|---|
| `HerdrFloatCore`（库） | 能单测的逻辑：多语言查表（`L10n` / `tr()`）、事件行解析、终端→任务分类、过滤与计数、选屏/位置/吸附换算、超时提醒判定、透明度计算、`CoreFeed` 订阅 | `Tests/HerdrFloatCoreTests` |
| `HerdrFloat`（可执行） | AppKit / SwiftUI 界面：`FloatPanel`、`TaskListView`、`StatusMenu`、`ScreenPlacer`、`HotKey`、`Jump`、`LoginItem`、`Preferences`、`AppDelegate` | 手工验证 |

新逻辑能放进 Core 写成纯函数就放进去，并先写测试；界面层保持薄。

数据流：
1. `CoreFeed` 订阅 `hc events --json`，维护「地址 → Terminal」字典
2. `classify()` 把它变成 `[AgentTask]`，再经 `TaskFilter` 过滤
3. 过滤结果供 `TaskListView` 渲染，`AppDelegate.refresh()` 用它更新菜单栏数字、透明度和自动隐藏

## 约定

- SwiftPM tools 5.10、Swift 5 语言模式、macOS 14+，不引入第三方依赖
- 注释一律中文。界面文案走 Core 的 `tr()`，key 用中文原文（带参数时是位置参数格式串，如 `%1$@`、`%2$lld`），不要在界面里直接写字符串字面量
- 多语言只有一张表：`Sources/HerdrFloatCore/Resources/<语言>.lproj/Localizable.strings`。加文案要给每种语言都补上，`L10nTests` 会查 key 集合、占位符、漏译。不做复数变格（用缩写单位绕开），要变格的句子得换 `.stringsdict`
- 设置都存在 UserDefaults 的 `work.newtab.herdr-float` domain，由 `Preferences` 统一读写；位置由 `ScreenPlacer` 存（`targetScreenID` / `targetScreenName` / `offsets`）
- `offsets` 的值是 `[x, y, 是否按右边缘, 是否按底边]`，编解码在 Core 的 `encodeOffset` / `decodeOffset`（兼容老的两元素、三元素格式）。按离得近的边记，靠右变宽往左长、靠下变高往上长
- 任务状态的符号和文案在 Core 的 `TaskKind`（`label` / `shortLabel` / `symbolName`），颜色在 `KindStyle.swift`，别在界面里再写一份
- 提交信息用英文 Conventional Commits

## 坑（都是实测踩过的）

- **`status_ms` 只在状态词切换时更新**，进度文字（msg）变化不会刷新它，用时直接用它。不要再自己记开始时刻。
- **增量事件不拆字段**：status 事件里没有 `status_ms` / `turn`，收到事件就 `hc get` 重新拉，并按代数（`generation` / `epoch`）丢弃过期结果，否则已删除的终端会被慢返回的结果复活。
- **窗口尺寸**：用 SwiftUI 的 `onGeometryChange` 上报。`NSHostingView` 的 intrinsicContentSize 和 PreferenceKey 在这里都不触发。
- **拖动**：在 `FloatPanel.sendEvent` 里自己跟手移动窗口，不用 `performDrag`，模拟测试时它位移不准、有时不动。开始拖时补一个落在窗口外的 mouseUp，取消行的按下态。
- **只在用户拖完松手时记位置**，不要监听 `didMove`：系统因拔屏、唤醒挪窗口时也会发 didMove，会把目标屏覆盖成主屏。
- **淡出完成回调**要检查 `wantVisible`，否则快速连按 ⌃⌥H 会丢窗口。
- **关开机启动只删 plist，不要 `launchctl bootout`**：登录时拉起的进程就是这个 job，bootout 会把 App 当场杀掉。开启时也只写文件，不 bootstrap（会立刻再起一个实例）。
- **鼠标悬停**：App 从不激活，tracking area 要用 `.activeAlways`；窗口出现在静止的指针下时系统不发 mouseEntered，`setVisible` 和 `fit` 里要自己补一次判断。悬停提示要开 `allowsToolTipsWhenApplicationIsInactive`。
- **背景玻璃**：毛玻璃（`NSVisualEffectView`）和内容是兄弟视图，调玻璃浓淡不影响文字。容器保留一层 1% 的底色，背景调到 0 时空白处也能点和拖。
- **`sharingType = .none`** 会让 `screencapture` 也截不到悬浮窗。截图验证界面前，先 `defaults write work.newtab.herdr-float hideWhenSharing -bool false` 再重启 App，验证完恢复。另外 macOS 15.4 起 ScreenCaptureKit 可能不认它，菜单里因此叫「尽量隐藏」，别承诺能挡住会议软件。
- **removed 落在 100ms 合并窗口里**：要把排队中的刷新一起取消（`pending` 存的是 DispatchWorkItem），否则刷新回来会把终端复活。
- **自动隐藏期间叫出再收起**：只结束「看一眼」，不能把 `hidden` 存成 true，否则之后有任务也不会自动出现。规则在 Core 的 `toggledVisibility` / `shouldShowPanel`，有单测。
- 菜单打开期间是事件跟踪模式，Combine 的 `receive(on: RunLoop.main)` 要等菜单关了才送达。所以滑块改值时由 `StatusMenu.Actions.appearanceChanged` 同步调用 `refresh()`。

## README 配图

`docs/images/` 里是 `<种类>-<en|zh>-<light|dark>.webp`，README 用 `<picture>` 按深浅色切换。截图用的是演示数据，不要拿真实任务截图（仓库是公开的）。重截的做法：

- 先退出真实 App（单实例检查会让后起的退出），再直接运行 `/Applications` 里的二进制，带 `CFFIXED_USER_HOME=<临时目录>`：`~/.local/bin/hc` 和图标目录都会落到临时目录里，放一个只发演示快照加心跳的假 `hc` 即可
- UserDefaults 不受这个环境变量影响，设置用启动参数临时盖：`-AppleLanguages "(en)" -style large -appearance dark -offsets '<dict>…</dict>'`。只有字符串和 plist 类型的值能这样传，布尔和数字项（`hideWhenSharing`、透明度）传了会被当成字符串而失效
- 窗口后面铺一块渐变底板窗口再按区域截，毛玻璃才有东西可透；单窗口截图（`screencapture -l`）是发灰的
- 菜单这次没截成：对 AX 查到的菜单栏图标位置发 CGEvent 右键，菜单没弹出来，原因没查

## 手工验证

本机给 Herdr Core 开了辅助功能权限，可以用 CGEvent 模拟鼠标键盘做验证（移动、拖动、点击、⌃⌥H）。用 `CGWindowListCopyWindowInfo` 读窗口的位置、尺寸、alpha 来断言。菜单栏图标位置可以用 AX 的 `AXExtrasMenuBar` 查。
