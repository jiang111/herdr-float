# Herdr Float 设计

日期：2026-11-22

## 目标

在 Mac 屏幕上放一个全局悬浮窗，实时列出 Herdr 里正在跑的 agent 任务。不用切回 Herdr 就能看到谁在干活、谁在等你、谁刚做完。

## 已定决策

| # | 决策 | 结论 |
|---|---|---|
| 1 | 技术方案 | 原生 Swift 小 App（AppKit 浮动面板 + SwiftUI 画内容），不依赖第三方常驻工具 |
| 2 | 显示哪些任务 | 等你处理 + 正在干活 + 刚完成且你还没看。排序也是这个顺序。子任务（records）不单独列 |
| 3 | 每行内容 | 第一行：状态色点、agent 图标、「空间 › 标签」、已用时；第二行：agent 报的当前进度（status.msg），截断。宽约 320，最多显示 6 行，再多就滚动。半透明毛玻璃，跟随系统深浅色 |
| 4 | 点击一行 | 切到 Herdr 并跳到那个 agent 的窗格；在背景上按住拖动是挪窗口 |
| 5 | 隐藏/显示 | 菜单栏图标点击切换 + 全局快捷键 `⌃⌥H` |
| 6 | 没有任务时 | 缩成小胶囊「Herdr · 空闲」 |
| 7 | 多屏幕 | 菜单里勾选显示在哪块屏；每块屏各记一个位置；指定的屏拔掉时临时放到主屏，插回来自动回去 |
| 8 | 窗口层级 | 浮在所有窗口之上，所有桌面（Space）和全屏 App 里都显示，不抢焦点 |
| 9 | 开机启动 | 默认开，菜单里可关 |
| 10 | 位置 | 源码在 `/Volumes/samsung/code/herdr-float`；App 装到 `~/Applications/Herdr Float.app` |
| 11 | 数据来源 | 监听 herdr-core 的事件推送（`hc events`），不轮询 |

## 数据来源：herdr-core 事件

Herdr.app 的终端和 agent 都由 herdr-core 管理。`hc events --json` 先输出一份所有终端的快照，之后每有变化就推一行：

- 快照：`{"channel":null,"seq":N,"terminals":[Terminal...]}`
- 增量：`{"jsonrpc":"2.0","method":"event","params":{"type":"labels","terminal":"t23","seq":N,"data":{...}}}`。
  type 有 created、lost、restarted、keep、finished、removed、status、turn、title、labels、size、doc
- 每 15 秒一条 `heartbeat`；订阅端落后时会收到 `missed`，然后是一份新快照

用到的 Terminal 字段（herdr-core 0.1.21 的 schema）：

- `address`：如 `t9`
- `state`：只看 `live`
- `status`：agent 用 OSC 7501 报的状态
  - `state`：idle / working / done / blocked / error
  - `msg`：当前进度或结果摘要
  - `app`：如 `claude-code`
  - `kind`：blocked 时为 permission / question / auth
- `status_ms`：状态最后一次变化的时间，用来算已用时
- `turn`：每次离开 working 加 1
- `labels.herdr.space`：有这个标签才算 Herdr 里的终端
- `labels.herdr.seen`：你在 Herdr 里看过的 turn
- `labels.where`：「空间 / 目录 › 标签」
- `title`：终端标题，Claude 会写会话主题

**增量怎么处理**：不按各种 type 拆字段，收到某终端的事件就用 `hc get <t> --json` 重新拉这个终端的完整信息。同一终端 100ms 内的多条事件合并成一次。状态变化频率很低，这样最不容易因为事件格式变了而出错。`removed` 直接删掉；`missed` 之后用新快照整体替换。

## 任务分类（纯函数）

对每个 `state == live`、带 `herdr.space` 标签、`status` 不为空的终端：

- `status.state == "blocked"` → **等你处理**。副标题按 kind 显示：要批准权限 / 在问你问题 / 要登录
- `status.state == "working"` → **正在干活**。已用时 = 现在 − status_ms
- 其余状态（idle / done / error）且 `turn > herdr.seen`（缺省为 0）→ **刚完成**，显示完成了多久
- 其他情况不显示

这里的「刚完成」和 Herdr 自己的 done 判定是同一个口径：你在 Herdr 里看一眼，seen 追上 turn，这一行就消失。

agent 名称和图标：先把 `status.app` 映射成 Herdr 的程序名（claude-code → claude，codex → codex，opencode → opencode，antigravity → antigravity，其他原样），再取 `~/.config/herdr-app/icons/<名>.svg`，找不到就用 `agent.svg`。显示名用一张小表（Claude Code、Codex、OpenCode、Antigravity…），表里没有就显示原字符串。

## 组件

| 单元 | 职责 | 依赖 |
|---|---|---|
| `CoreFeed` | 起 `hc events --json` 子进程，逐行解析，维护「地址 → 终端」字典，按上面规则刷新。子进程退出就按 1s→2s→…→30s 退避重启。hc 优先用 `~/.local/bin/hc`，再找 PATH | Foundation `Process` |
| `TaskModel` | 终端字典 → 排好序的任务列表（纯函数，可单测） | 无 |
| `FloatPanel` | 无边框 `NSPanel`：nonactivating、浮动层级、所有 Space 和全屏都显示、背景可拖、失焦不隐藏。毛玻璃 `NSVisualEffectView` + 圆角，内容用 `NSHostingView` 放 SwiftUI。每秒刷新一次已用时 | AppKit、SwiftUI |
| `ScreenPlacer` | 记住目标屏（用 `NSScreenNumber` 的 displayID，加屏幕名兜底），以及每块屏上的位置（相对该屏可见区域左上角的偏移，存 UserDefaults）。监听屏幕变化通知：目标屏不在就临时放主屏，回来就复位。拖动结束时把新位置记到当前屏 | AppKit |
| `StatusMenu` | 菜单栏图标，菜单项：显示/隐藏（⌃⌥H）、显示在 ▸ 屏幕列表（勾选当前屏）、开机启动 ✓、退出 | AppKit |
| `HotKey` | Carbon `RegisterEventHotKey` 注册 ⌃⌥H，不需要辅助功能权限 | Carbon |
| `Jump` | 点击一行：执行 `herdr-app do agent.focus '{"terminal":"t9"}'`，再执行 `open -b dev.herdr.app` 把 Herdr 拉到前台 | Process |
| `LoginItem` | 开机启动用 LaunchAgent `~/Library/LaunchAgents/local.herdr-float.plist`（RunAtLoad，不 KeepAlive，所以从菜单退出后不会被拉起），开关时写入或删除这个 plist，并执行 `launchctl bootstrap` / `bootout` | launchctl |

App 形态：`LSUIElement = YES`（没有 Dock 图标），bundle id `local.herdr-float`。用 SwiftPM 编译，`scripts/install.sh` 把产物拼成 `.app`，ad-hoc 签名后装到 `~/Applications`。首次启动时默认打开开机启动。

## 界面

- 有任务：宽 320 的圆角卡片，每个任务占两行，行间有细分隔线。超过 6 个任务就在卡片内滚动。状态色：等你处理橙色、正在干活蓝色并带呼吸动画、刚完成绿色
- 空闲：小胶囊「Herdr · 空闲」
- 连不上 herdr-core：胶囊「Herdr · 未连接」，后台继续重试
- 卡片高度变化时保持左上角不动

## 错误处理

- 找不到 hc 或 core 没跑：显示未连接，按退避重试
- 某行 JSON 解析失败：丢掉这一行并写日志（`NSLog`），不影响后续
- `hc get` 失败：保留这个终端的旧数据，等下一条事件
- `herdr-app do` 失败（比如 Herdr 没开）：只执行 `open -b dev.herdr.app`

## 测试

- 单元测试（`swift test`）：
  - `TaskModel` 的分类、排序、seen/turn 判断、kind 文案、名称和图标映射
  - 事件行解析：快照、增量、heartbeat、missed，以及坏行
- 手工验证清单：
  - 拖动后重启 App 位置还在
  - ⌃⌥H 和菜单栏都能切换显示
  - 全屏 App 里也能看到
  - 点击能跳到对应 agent
  - 开机启动开关后 plist 和 launchctl 状态一致
  - agent 开始干活、结束、等你处理时都能实时出现在列表里
- 多屏：目前只有一块屏，无法实测插拔。用单元测试覆盖「目标屏不在就回落主屏」的选屏逻辑，真机多屏等你接了外接屏再验证

## 不做

远程机器（现在没有）、子任务列表、自定义快捷键、透明度调节、窗口尺寸调节。

## 失效边界

- herdr-core 改了事件或 Terminal 字段（status、turn、labels.herdr.seen、labels.where），解析或分类就会失效。依赖的是 0.1.21 的 schema，升级后先跑单测和手工检查
- Herdr 改了 seen 机制，「刚完成」这一类会不准
- 同时跑的 agent 超过几十个时，6 行加滚动会不好用，到那时需要分组或折叠
