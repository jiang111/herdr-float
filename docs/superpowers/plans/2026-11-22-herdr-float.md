# Herdr Float 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 做一个 macOS 菜单栏小 App，用全局悬浮窗实时列出 Herdr 里等你处理、正在干活、刚完成的 agent。

**Architecture:** 拆成两个 SwiftPM target。
- `HerdrFloatCore` 是库，放可以单测的逻辑：解析事件行、给任务分类、选屏和算位置、订阅 `hc events`。
- `HerdrFloat` 是可执行程序，放 AppKit/SwiftUI 界面、菜单栏、快捷键、跳转和开机启动。
- `scripts/install.sh` 把编译产物拼成 `.app`，装到 `~/Applications`。

**Tech Stack:** Swift 6.4 编译器（语言模式用 Swift 5）、SwiftPM、AppKit、SwiftUI、Carbon（全局快捷键）、XCTest。

**Spec:** `docs/superpowers/specs/2026-11-22-herdr-float-design.md`

## Global Constraints

- `// swift-tools-version:5.10`，`platforms: [.macOS(.v14)]`。不引入任何第三方依赖
- bundle id `local.herdr-float`，App 名 `Herdr Float`，可执行文件名 `HerdrFloat`，Info.plist 里 `LSUIElement = true`
- 安装位置 `~/Applications/Herdr Float.app`；开机启动的 plist 是 `~/Library/LaunchAgents/local.herdr-float.plist`，label 为 `local.herdr-float`
- 全局快捷键 `⌃⌥H`；悬浮卡片宽 320，最多显示 6 行，再多在卡片内滚动
- 状态色：等你处理橙色、正在干活蓝色（呼吸动画）、刚完成绿色
- 空闲时胶囊显示「Herdr · 空闲」，连不上 core 时显示「Herdr · 未连接」
- hc 路径先找 `~/.local/bin/hc`，再在 PATH 里找；herdr-app 路径先找 `~/.local/bin/herdr-app`，再在 PATH 里找
- 界面文案、注释一律中文

## Review Focus

1. **herdr-core 没启动，或运行中途重启**：应显示「未连接」，core 回来后自动接上并刷新列表（Task 3 的 `testRestartsAfterExit`）
2. **终端 JSON 缺可选字段**（status 为 null、没有 `where` 标签、没有 status_ms、seen 不是数字）：不崩，用兜底文案（Task 1 的 `testDecodesSparseTerminal`，Task 2 的 `testFallbackPlaceAndDetail`）
3. **之前指定的屏幕被拔掉**：回落到主屏；插回来后回到原屏，位置不变（Task 4 的 `testPickFallsBackToMain`、`testPickReturnsWhenBack`）
4. **存的位置超出当前屏幕**（换了分辨率或屏幕变小）：卡片要完整落在屏内（Task 4 的 `testOriginClampedInsideVisible`）
5. **App 被打开两次**（手动双击加上开机启动）：第二个进程立即退出，不出现两个悬浮窗（Task 7 手工验证）

---

## 文件结构

```
Package.swift
Sources/HerdrFloatCore/
  Terminal.swift        终端事实（Decodable，宽松解码）
  FeedLine.swift        hc events 一行 → FeedLine
  AgentTask.swift       任务模型 + classify()
  AppCatalog.swift      status.app → 显示名 / 图标名
  Elapsed.swift         用时格式化
  ScreenMath.swift      选屏与位置换算（纯函数）
  CoreFeed.swift        订阅 hc events，维护终端字典
Sources/HerdrFloat/
  main.swift            NSApplication 启动
  AppDelegate.swift     组装各部件、单实例保护
  FloatPanel.swift      NSPanel + 毛玻璃 + 可拖动的 hosting view
  TaskListView.swift    SwiftUI 列表 / 胶囊
  ScreenPlacer.swift    NSScreen ↔ ScreenMath，读写 UserDefaults
  StatusMenu.swift      菜单栏图标与菜单
  HotKey.swift          Carbon 全局快捷键
  Jump.swift            跳到 agent
  LoginItem.swift       LaunchAgent 开关
Tests/HerdrFloatCoreTests/
  FeedLineTests.swift  ClassifyTests.swift  ScreenMathTests.swift  CoreFeedTests.swift
  Fixtures/fake-hc.sh
scripts/install.sh
```

---

### Task 1: 包骨架 + 终端模型 + 事件行解析

**Files:**
- Create: `Package.swift`、`.gitignore`（忽略 `.build/`）、`Sources/HerdrFloatCore/Terminal.swift`、`Sources/HerdrFloatCore/FeedLine.swift`
- Create: `Sources/HerdrFloat/main.swift`（暂时只放 `print("HerdrFloat")`，让可执行 target 能编过）
- Test: `Tests/HerdrFloatCoreTests/FeedLineTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public struct TerminalStatus: Decodable, Equatable { public var state: String; public var msg: String?; public var app: String?; public var kind: String? }
  public struct Terminal: Decodable, Equatable {
    public var address: String; public var state: String; public var status: TerminalStatus?
    public var statusMs: Int64?; public var turn: Int; public var labels: [String: String]; public var title: String
  }  // JSON 键：address state status status_ms turn labels title；除 address 外全部可缺（缺省 state="live" turn=0 labels=[:] title=""）
  public enum FeedLine: Equatable {
    case snapshot(seq: UInt64, terminals: [Terminal])
    case event(type: String, terminal: String, seq: UInt64)
    case heartbeat, missed, ignored
  }
  public func parseFeedLine(_ line: String) -> FeedLine   // 坏行返回 .ignored，不抛错
  ```

- [ ] **Step 1: 写失败的测试** `FeedLineTests`：
  - `testSnapshot`：`{"channel":null,"seq":900,"terminals":[{"address":"t9","state":"live","status":{"app":"claude-code","state":"idle"},"status_ms":1795265447881,"turn":4,"labels":{"herdr.seen":"4","herdr.space":"sp1","where":"whmcs_monitor / Vps.taxi 网站监控"},"title":"Vps.taxi 网站监控"}]}` → `.snapshot(seq: 900, terminals:)`，其中 `terminals[0].statusMs == 1795265447881`，`turn == 4`，`labels["where"] == "whmcs_monitor / Vps.taxi 网站监控"`
  - `testEvent`：`{"jsonrpc":"2.0","method":"event","params":{"data":{"labels":{}},"seq":916,"terminal":"t23","type":"labels"}}` → `.event(type: "labels", terminal: "t23", seq: 916)`
  - `testHeartbeat`：`{"jsonrpc":"2.0","method":"heartbeat"}` → `.heartbeat`
  - `testMissedWithSnapshot`：`method` 为 `missed` 且 `params` 里带 `seq`、`terminals` → `.snapshot`；不带 `terminals` → `.missed`
  - `testGarbage`：`"not json"` 和 `""` → `.ignored`
  - `testDecodesSparseTerminal`：`{"address":"t5","status":null}` 能解码：`status == nil`，`turn == 0`，`labels.isEmpty`

- [ ] **Step 2: 跑测试确认失败**：`swift test --filter FeedLineTests`，应当编译失败，报类型未定义。

- [ ] **Step 3: 实现** `Terminal`（手写 `init(from:)`，用 `decodeIfPresent` 补缺省值）和 `parseFeedLine`（先用 `JSONSerialization` 看结构：顶层或 `params` 里有 `terminals` 就当快照，再用 `JSONDecoder` 解码 terminals）。

- [ ] **Step 4: 跑测试确认通过**：`swift test --filter FeedLineTests`，全部 PASS。

- [ ] **Step 5: 提交**：`git add -A && git commit -m "feat: 包骨架与 hc events 解析"`

---

### Task 2: 任务分类 + 名称映射 + 用时格式

**Files:**
- Create: `Sources/HerdrFloatCore/AgentTask.swift`、`AppCatalog.swift`、`Elapsed.swift`
- Test: `Tests/HerdrFloatCoreTests/ClassifyTests.swift`

**Interfaces:**
- Consumes: Task 1 的 `Terminal`
- Produces:
  ```swift
  public enum TaskKind: Int, Comparable { case blocked = 0, working = 1, finished = 2 }
  public struct AgentTask: Equatable, Identifiable {
    public let id: String          // 终端地址
    public let kind: TaskKind
    public let appName: String     // "Claude Code"
    public let iconKey: String     // "claude"，对应 ~/.config/herdr-app/icons/<iconKey>.svg
    public let place: String       // 位置
    public let detail: String      // 第二行
    public let since: Date?        // status_ms
  }
  public func classify(_ terminals: [Terminal]) -> [AgentTask]
  public enum AppCatalog { public static func iconKey(_ app: String?) -> String; public static func displayName(_ app: String?) -> String }
  public func formatElapsed(_ seconds: TimeInterval) -> String
  ```

规则（取自 spec）：
- 过滤条件：`state == "live"`，带 `herdr.space` 标签，`status != nil`
- 分类：
  - `blocked` → 等你处理
  - `working` → 正在干活
  - 其余状态（idle / done / error）且 `turn > Int(labels["herdr.seen"]) ?? 0` → 刚完成
  - 其他情况丢弃
- 排序：先按 kind；同一 kind 里，blocked 和 working 按 since 升序（等得最久、干得最久的在前），finished 按 since 降序；since 为 nil 的排在最后
- `place`：取 `labels["where"]`。这是 Herdr 自己维护的「空间 / 目录 › 标签」描述，原样显示。没有就用 `title`，再没有就用地址
- `detail`：
  - blocked：先按 kind 取文案（permission → 要批准权限，question → 在问你问题，auth → 要登录，其他 → 在等你处理）；msg 不为空时拼成「文案：msg」
  - working：msg，或兜底「正在干活」
  - finished：msg，或兜底「已完成」
- `AppCatalog` 映射表：

  | status.app | iconKey | 显示名 |
  |---|---|---|
  | claude-code / claude | claude | Claude Code |
  | codex | codex | Codex |
  | opencode | opencode | OpenCode |
  | antigravity / agy | antigravity | Antigravity |
  | gemini | gemini | Gemini |
  | cursor | cursor | Cursor |
  | copilot | copilot | Copilot |
  | amp | amp | Amp |
  | pi | pi | Pi |

  其他值的 iconKey 和显示名都用原字符串；nil 时为 `agent` / `Agent`。
- `formatElapsed`：不足 60 秒为「N秒」，不足 1 小时为「M分S秒」，否则为「H小时M分」；小于 1 秒按 1 秒算

- [ ] **Step 1: 写失败的测试** `ClassifyTests`：
  - `testBuckets`：分别构造 blocked、working、done 未看（turn 3，seen "2"）、done 已看（turn 3，seen "3"）、没有 herdr.space 的、status 为 nil 的、`state == "finished"` 的终端 → 只留下前三个，kind 依次为 `[.blocked, .working, .finished]`
  - `testOrderWithinKind`：两个 working（since 为 100 和 200）→ 100 在前；两个 finished（100、200）→ 200 在前
  - `testBlockedDetail`：kind 为 `"permission"`、msg 为 `"wants Bash"` → detail 为 `"要批准权限：wants Bash"`；kind 为 nil、msg 为空 → `"在等你处理"`
  - `testFallbackPlaceAndDetail`：没有 where、title 为 `"X"` → place 为 `"X"`；title 也为空 → place 为地址；seen 为 `"abc"` 时按 0 处理；working 且没有 msg → detail 为 `"正在干活"`
  - `testCatalog`：`displayName("claude-code") == "Claude Code"`，`iconKey("claude-code") == "claude"`，`iconKey("foo") == "foo"`，`iconKey(nil) == "agent"`
  - `testElapsed`：0.2 → "1秒"，59 → "59秒"，192 → "3分12秒"，3900 → "1小时5分"

- [ ] **Step 2: 跑测试确认失败**：`swift test --filter ClassifyTests`，应当编译失败。
- [ ] **Step 3: 按上面的规则实现。**
- [ ] **Step 4: 跑测试确认通过**：`swift test --filter ClassifyTests`，PASS。
- [ ] **Step 5: 提交**：`git commit -am "feat: 任务分类与显示文案"`（新文件先 `git add`）

---

### Task 3: CoreFeed 订阅 hc events

**Files:**
- Create: `Sources/HerdrFloatCore/CoreFeed.swift`
- Create: `Tests/HerdrFloatCoreTests/Fixtures/fake-hc.sh`（可执行），并在 `Package.swift` 的测试 target 里声明 `resources: [.copy("Fixtures")]`
- Test: `Tests/HerdrFloatCoreTests/CoreFeedTests.swift`

**Interfaces:**
- Consumes: Task 1 的 `parseFeedLine`、`Terminal`
- Produces:
  ```swift
  @MainActor public final class CoreFeed: ObservableObject {
    @Published public private(set) var terminals: [String: Terminal]
    @Published public private(set) var connected: Bool
    public init(hcPath: String? = nil)                         // nil 时按 Global Constraints 的顺序找 hc
    public func start()
    public var backoff: [TimeInterval] = [1, 2, 4, 8, 16, 30]  // 测试里可以改短
    public static func resolveTool(_ name: String) -> String?  // 先找 ~/.local/bin/<name>，再找 PATH；Task 7 的 Jump 也用它
  }
  ```

行为：
- 用 `Process` 执行 `hc events --json`，从 stdout 读数据，按 `\n` 切行，交给 `parseFeedLine`，结果回到主线程处理
- `.snapshot`：整体替换 `terminals`，`connected = true`，退避次数清零
- `.heartbeat`：`connected = true`
- `.event(type: "removed")`：删除这个终端
- `.event` 的其他类型：对该终端安排一次刷新，100ms 内同一终端的事件只刷新一次。刷新就是执行 `hc get <t> --json`，解码成功就替换，失败就保留旧数据
- `.missed`：不做处理，等后面跟来的快照
- 子进程退出：`connected = false`，按 `backoff` 数组依次取等待时间后重启，取完后一直用最后一个值

`fake-hc.sh` 的行为：
- `events --json`：输出一行快照（t1 working），再输出一行 t1 的 status 事件，然后 `sleep 30`
- `get t1 --json`：输出 t1 的 JSON，title 为 `"refetched"`
- 环境变量 `FAKE_HC_EXIT=1` 时，`events` 先往 `$FAKE_HC_COUNT` 文件追加一行，然后立即 `exit 1`

- [ ] **Step 1: 写失败的测试** `CoreFeedTests`：
  - `testSnapshotThenRefetch`：用 fake-hc 启动，2 秒内 `connected == true`，且 `terminals["t1"]?.title == "refetched"`（主线程用 RunLoop 轮询等待）
  - `testRestartsAfterExit`：设 `FAKE_HC_EXIT=1`，`backoff = [0.1]`，1.5 秒后计数文件不少于 3 行，且 `connected == false`
- [ ] **Step 2: 跑测试确认失败**：`swift test --filter CoreFeedTests`，应当编译失败。
- [ ] **Step 3: 实现 `CoreFeed`。** 环境变量通过 `Process.environment` 继承当前进程的环境；测试用 `setenv` 设置。
- [ ] **Step 4: 跑测试确认通过**：`swift test --filter CoreFeedTests`，PASS。
- [ ] **Step 5: 用真实 core 冒烟**：临时写一个测试或 `swift run` 小片段，用真的 hc 启动，打印 `classify(Array(terminals.values))` 的结果数量。数量大于 0 就删掉这段临时代码。
- [ ] **Step 6: 提交**：`git commit -m "feat: 订阅 hc events 维护终端状态"`

---

### Task 4: 选屏与位置换算

**Files:**
- Create: `Sources/HerdrFloatCore/ScreenMath.swift`
- Test: `Tests/HerdrFloatCoreTests/ScreenMathTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public struct ScreenInfo: Equatable { public let id: UInt32; public let name: String; public let visible: CGRect; public let isMain: Bool }
  public func pickScreen(savedID: UInt32?, savedName: String?, among screens: [ScreenInfo]) -> ScreenInfo?
  // 先按 id 匹配，再按名称匹配，再取 isMain 的，最后取第一个；列表为空返回 nil
  public func origin(size: CGSize, offset: CGPoint?, in visible: CGRect) -> CGPoint
  // offset 是相对可见区域左上角的偏移（x 向右、y 向下），返回 AppKit 坐标下的窗口原点（左下角）
  // offset 为 nil 时默认放右上角：offset = (visible.width - size.width - 24, 24)
  // 结果要夹在可见区域内，保证窗口完整可见
  public func offset(of frame: CGRect, in visible: CGRect) -> CGPoint   // origin 的逆运算
  ```

- [ ] **Step 1: 写失败的测试** `ScreenMathTests`：
  - `testPickFallsBackToMain`：存的 id 是 7，屏幕列表里只有 id 1（isMain）和 2 → 返回 1
  - `testPickReturnsWhenBack`：存的 id 是 2，列表里有 1 和 2 → 返回 2；id 不匹配但名称是 `"DELL U2720Q"` → 按名称返回
  - `testOriginDefaultTopRight`：visible = (0,0,1512,944)，size = (320,100)，offset 为 nil → (1168, 820)
  - `testOriginRoundTrip`：任取 frame，`origin(size:offset:(offset(of:in:)), in:)` 等于 `frame.origin`
  - `testOriginClampedInsideVisible`：offset = (5000, 5000) → 窗口的 maxX ≤ visible.maxX，minY ≥ visible.minY
  - `testTopLeftStaysWhenHeightChanges`：offset 相同、高度从 100 变成 300 → 两次的窗口顶边（origin.y + height）相等
- [ ] **Step 2: 跑测试确认失败**：`swift test --filter ScreenMathTests`，应当编译失败。
- [ ] **Step 3: 实现。**
- [ ] **Step 4: 跑测试确认通过**：`swift test`，全部 PASS。
- [ ] **Step 5: 提交**：`git commit -m "feat: 选屏与位置换算"`

---

### Task 5: 悬浮窗界面 + 安装脚本

**Files:**
- Create: `Sources/HerdrFloat/AppDelegate.swift`、`FloatPanel.swift`、`TaskListView.swift`、`scripts/install.sh`
- Modify: `Sources/HerdrFloat/main.swift`，改成标准启动流程：`setActivationPolicy(.accessory)`，设置 delegate，然后 `run()`

**Interfaces:**
- Consumes: `CoreFeed`、`classify`、`AgentTask`、`AppCatalog`、`formatElapsed`
- Produces:
  ```swift
  final class FloatPanel: NSPanel {
    init(feed: CoreFeed)
    var onContentSizeChange: ((CGSize) -> Void)?   // Task 6 的 ScreenPlacer 用它保持左上角不动
    var onRowClick: ((String) -> Void)?            // 参数是终端地址；Task 7 接到 Jump 上
  }
  struct TaskListView: View   // 输入：tasks、connected、点击回调
  ```

要点（取自 spec 和 Global Constraints）：
- 面板：
  - `styleMask: [.borderless, .nonactivatingPanel]`，`level = .floating`
  - `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`
  - `hidesOnDeactivate = false`，背景透明，有阴影
- 内容：`NSVisualEffectView`（material 用 `.popover`，`.behindWindow`，`.active`，圆角 12），里面放 `DraggableHostingView`。它继承 `NSHostingView`，覆写 `acceptsFirstMouse` 返回 true、`mouseDownCanMoveWindow` 返回 true
  - 验证时要确认单击一行仍能触发 `onRowClick`
  - 如果拖动和点击冲突，改成在 `mouseDragged` 里调用 `window?.performDrag(with:)`
- 列表：
  - 每行两行文字：第一行是色点、16pt 图标、place、用时；第二行是 detail。都是单行截断
  - 用时：working 和 blocked 显示 `formatElapsed(now - since)`，finished 显示「…前」
  - 用 `TimelineView(.periodic(from: .now, by: 1))` 每秒刷新
  - 图标用 `NSImage(contentsOfFile: ~/.config/herdr-app/icons/<iconKey>.svg)`，加载不到就退回 `agent.svg`
- 行数超过 6 行时外层套 `ScrollView`，最大高度为 6 行的高度
- 空闲或未连接时显示胶囊：高 28，圆角 14，文案见 Global Constraints
- 内容尺寸变化时调整面板大小，并回调 `onContentSizeChange`。本任务里先固定放在主屏右上角
- `install.sh`：
  1. `swift build -c release`
  2. 拼出 `~/Applications/Herdr Float.app/Contents/{MacOS,Info.plist}`，Info.plist 包含 CFBundleIdentifier、CFBundleName、CFBundleExecutable、CFBundlePackageType=APPL、LSUIElement、LSMinimumSystemVersion=14.0、CFBundleShortVersionString=0.1.0
  3. `codesign --force -s -`
  4. `pkill -x HerdrFloat`（忽略失败）后 `open` 这个 App

- [ ] **Step 1: 实现上面的文件。**
- [ ] **Step 2: 编译**：`swift build`，没有 error。
- [ ] **Step 3: 安装并启动**：`bash scripts/install.sh`，退出码 0。
- [ ] **Step 4: 截图验证**：`screencapture -x /tmp/hf.png` 后查看截图。屏幕右上角能看到卡片（当前至少有本会话这个 working 的 agent）；拖动卡片能移动；单击一行时，暂时在 `onRowClick` 里打 `NSLog`，用 `log stream --process HerdrFloat` 能看到地址。
- [ ] **Step 5: 提交**：`git add -A && git commit -m "feat: 悬浮窗界面与安装脚本"`

---

### Task 6: 多屏位置 + 菜单栏 + 快捷键

**Files:**
- Create: `Sources/HerdrFloat/ScreenPlacer.swift`、`StatusMenu.swift`、`HotKey.swift`
- Modify: `Sources/HerdrFloat/AppDelegate.swift`（把这些部件接起来）

**Interfaces:**
- Consumes: `FloatPanel`、`pickScreen`、`origin`、`offset(of:in:)`、`ScreenInfo`
- Produces:
  ```swift
  final class ScreenPlacer {
    init(panel: NSPanel)
    func place()                        // 按目标屏和这块屏存的偏移放置面板
    func choose(screenID: UInt32)       // 菜单里选了某块屏
    var screens: [ScreenInfo] { get }   // 给菜单列屏幕用
    var targetID: UInt32? { get }       // 菜单据此给当前目标屏打勾
  }
  final class StatusMenu { init(placer: ScreenPlacer, toggle: @escaping () -> Void, loginItem: LoginItemToggle) }
  protocol LoginItemToggle: AnyObject { var isEnabled: Bool { get }; func setEnabled(_ on: Bool) }  // Task 7 实现
  final class HotKey { init(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) }    // ⌃⌥H：kVK_ANSI_H，controlKey | optionKey
  ```

UserDefaults 键：
- `targetScreenID`（Int）、`targetScreenName`（String）
- `offsets`（`[String: [Double]]`，键为 screen id 的字符串）
- `hidden`（Bool）

要点：
- screen id 取 `NSScreen.deviceDescription["NSScreenNumber"]`，名称取 `localizedName`
- 监听 `NSApplication.didChangeScreenParametersNotification`，触发时调用 `place()`
- 监听面板的 `didMoveNotification`：程序自己挪动时（用一个布尔标志排除）不记录；用户拖动时，把窗口中心所在的屏设为目标屏，并记下在这块屏上的偏移
- `onContentSizeChange` 也调用 `place()`，这样内容高度变化时左上角不动
- 菜单栏：
  - 图标用 SF Symbol `rectangle.stack`
  - 左键单击切换显示/隐藏，右键弹出菜单。实现方式是 `sendAction(on: [.leftMouseUp, .rightMouseUp])`
  - 菜单项：显示/隐藏（⌃⌥H）、显示在 ▸（屏幕列表，勾选当前目标屏）、开机启动 ✓、退出
- 显示/隐藏的状态写进 `hidden`，下次启动时恢复

- [ ] **Step 1: 实现。**
- [ ] **Step 2: 编译、安装**：`swift build && bash scripts/install.sh`，退出码 0。
- [ ] **Step 3: 手工验证**：
  - ⌃⌥H 能隐藏和显示，左键点菜单栏图标也能切换
  - 右键菜单里列出了当前屏幕并打了勾
  - 把卡片拖到左下角，`pkill -x HerdrFloat` 后重新 open，卡片还在左下角
  - 在全屏 App 里按 ⌃⌥H 能看到卡片
  - 每项都截图确认
- [ ] **Step 4: 提交**：`git commit -am "feat: 多屏位置、菜单栏与快捷键"`（新文件先 add）

---

### Task 7: 点击跳转 + 开机启动 + 单实例

**Files:**
- Create: `Sources/HerdrFloat/Jump.swift`、`LoginItem.swift`
- Modify: `Sources/HerdrFloat/AppDelegate.swift`

**Interfaces:**
- Consumes: `CoreFeed.resolveTool`、`FloatPanel.onRowClick`、`LoginItemToggle`
- Produces:
  ```swift
  enum Jump { static func to(terminal: String) }   // 在后台线程执行
  final class LoginItem: LoginItemToggle { }       // isEnabled = plist 文件存在
  ```

要点：
- `Jump.to`：
  1. 执行 `herdr-app do agent.focus '{"terminal":"<地址>"}'`（找不到 herdr-app 或执行失败都忽略）
  2. 再执行 `/usr/bin/open -b dev.herdr.app`
- `LoginItem.setEnabled(true)`：写入 plist，内容为 Label `local.herdr-float`、ProgramArguments 为 `[Bundle.main.executablePath!]`、RunAtLoad true。只写文件，不执行 `bootstrap`，避免立刻再起一个实例；下次登录时由 launchd 加载
- `LoginItem.setEnabled(false)`：执行 `launchctl bootout gui/<uid>/local.herdr-float`（忽略失败），再删除 plist
- 首次启动：UserDefaults 里没有 `loginItemInitialized` 时，先 `setEnabled(true)`，再把这个键置为 true
- 单实例：`applicationDidFinishLaunching` 一开始就检查 `NSRunningApplication.runningApplications(withBundleIdentifier: "local.herdr-float")`。除自己以外还有别的实例，就直接 `NSApp.terminate(nil)`
- 删掉 Task 5 里临时加的 NSLog

- [ ] **Step 1: 实现。**
- [ ] **Step 2: 编译、安装**：`swift build && bash scripts/install.sh`，退出码 0。
- [ ] **Step 3: 手工验证**：
  - 点一行，Herdr 被拉到前台并切到那个 agent
  - `~/Library/LaunchAgents/local.herdr-float.plist` 已经存在，`plutil -lint` 结果为 OK
  - 菜单里关掉开机启动，plist 消失；再打开，plist 重新出现
  - 再 `open` 一次 App，`pgrep -x HerdrFloat | wc -l` 仍然是 1
- [ ] **Step 4: 跑全部测试**：`swift test`，全部 PASS。
- [ ] **Step 5: 提交**：`git commit -am "feat: 点击跳转、开机启动与单实例"`（新文件先 add）
