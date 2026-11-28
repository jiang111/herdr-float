# Herdr Float

一个 macOS 菜单栏小工具：用全局悬浮窗实时显示 [Herdr](https://herdr.dev) 里 coding agent 的任务状态。不用切回 Herdr，就能看到谁在运行、谁在等你、谁刚做完。

- 悬浮窗浮在所有窗口之上，每个桌面（Space）和全屏 App 里都显示，不抢焦点
- 菜单栏图标旁显示进行中的数量，有等你处理的任务时再加一个橙色「!N」
- 单击一行或菜单里的任务，直接跳到 Herdr 里对应的 agent
- agent 等你处理超过 5 分钟还没理：菜单栏图标闪几下，再发一条系统通知，点通知跳到那个 agent。每次卡住只提醒一次

## 安装

需要 macOS 14+（Apple 芯片）、Xcode，以及在运行的 Herdr 桌面版（herdr-core 的 `hc` 要在 `~/.local/bin` 或 PATH 里）。

```bash
bash scripts/install.sh                   # 打包、签名、装到 /Applications 并启动
bash scripts/install.sh --no-install      # 只打包签名，产物在 build/Herdr Float.app
SIGN_IDENTITY="证书名或 SHA-1" bash scripts/install.sh   # 换签名证书
```

脚本做的事：
1. 编译 release 版（Apple 芯片原生）
2. 拼成带图标和版本号的 `Herdr Float.app`
3. 用开发者证书签名，默认是 `Apple Development: YUESONG JIANG`，开启 Hardened Runtime 并加时间戳
4. 装到 `/Applications`，然后启动

重复执行就是升级：脚本会先等旧进程退出，再启动新版本。以前装在 `~/Applications` 的开发版会被挪进废纸篓。开机启动配置里的路径会自动改成新位置。

用 Apple Development 证书签名的 App 只适合本机使用：`spctl` 检查会显示 rejected。要发给别的 Mac，必须用 Developer ID 证书签名，再交给 Apple 公证。

图标由 `swift scripts/make-icon.swift` 生成，输出到 `Resources/AppIcon.icns`。

首次启动会默认打开开机启动，并申请通知权限（用于「等你处理超时提醒」）。

## 使用

| 操作 | 效果 |
|---|---|
| `⌃⌥H` | 显示 / 隐藏悬浮窗 |
| 左键单击菜单栏图标 | 显示 / 隐藏悬浮窗 |
| 右键单击菜单栏图标 | 打开菜单：任务列表和各项设置 |
| 单击悬浮窗里的一行 | 切到 Herdr 并跳到这个 agent |
| 按住悬浮窗拖动 | 挪位置；拖到离屏幕角落 48pt 以内会自动吸附过去 |
| 悬浮窗隐藏时再打开 App | 把悬浮窗叫出来 |

菜单栏放不下时，macOS 会把图标收进「«」里。按住 ⌘ 把它拖到右边常驻，才能看到数字。

### 显示哪些任务

- **等你处理**（橙色感叹号）：agent 在等你批准权限、回答问题或登录
- **进行中**（系统转圈）：agent 正在运行
- **刚完成**（绿色对勾）：这一轮做完了，你还没去 Herdr 里看。看过之后这一行就消失

每行显示：标签名（或会话主题）、已用时，以及「空间 · agent 报的进度」。

### 菜单里的设置

- **样式**：
  - 迷你：只显示计数的胶囊，鼠标移上去展开
  - 标准：320 宽，每行两行字
  - 大：380 宽，进度原文最多显示两行
- **显示在**：选择显示在哪块屏幕。每块屏各记一个位置；指定的屏幕拔掉时临时放到主屏，插回来自动回去
- **显示哪些任务**：等你处理 / 进行中 / 刚完成，分别打勾
- **没有任务时**：显示「空闲」胶囊，或自动隐藏
- **外观**：跟随系统 / 浅色 / 深色
- **透明度**：
  - 鼠标不在悬浮窗上时，「工作中」「空闲」各调一档，范围 15%~100%
  - 鼠标在上面或有等你处理的任务时不透明
  - 背景毛玻璃的浓淡单独调，文字不跟着变淡
- **截图和共享屏幕时尽量隐藏**：系统截图（`screencapture`、⌘⇧3/4）里看不到悬浮窗。macOS 15.4 起，用 ScreenCaptureKit 的录屏和会议软件可能仍然拍得到，系统没有公开的接口能完全挡住
- **把悬浮窗放回右上角**、**开机启动**、**退出**

### 语言

界面跟随系统语言，支持 34 种：简体中文、繁体中文、英、日、韩、西、法、德、意、葡（巴西 / 葡萄牙）、俄、乌克兰、波兰、捷克、斯洛伐克、克罗地亚、匈牙利、罗马尼亚、希腊、荷兰、瑞典、丹麦、挪威、芬兰、加泰罗尼亚、土耳其、阿拉伯、希伯来、印地、泰、越南、印尼、马来语；其余语言显示英文。想单独给它指定语言：系统设置 → 通用 → 语言与地区 → 应用程序。除中英文外的译文由 AI 翻译，未经母语者校对。

## 工作原理

Herdr 桌面版的终端和 agent 都跑在 herdr-core 里。Herdr Float 起一个 `hc events --json` 子进程订阅它的事件推送：先收到一份全部终端的快照，之后状态一变就推一条，然后用 `hc get <终端> --json` 拉这个终端的最新信息。

- 只显示带 `herdr.space` 标签的终端，也就是 Herdr 里的
- 状态来自 agent 通过 OSC 7501 自报的 `working / blocked / idle / done`
- 「刚完成」的判断和 Herdr 一致：`turn > herdr.seen`
- 用时取 herdr-core 的 `status_ms`，它只在状态切换时更新

## 排查

- **显示「未连接」**：herdr-core 没在跑，或者找不到 `hc`。Herdr Float 会按 1→30 秒退避自动重连；订阅 45 秒没有任何输出也会重连
- **菜单栏看不到图标**：在「«」里，见上面「使用」一节
- **截图里没有悬浮窗**：「截图和共享屏幕时尽量隐藏」默认是开的
- **日志**：`log stream --predicate 'process == "HerdrFloat"'`，或者直接运行 `/Applications/Herdr\ Float.app/Contents/MacOS/HerdrFloat` 看终端输出
- **设置存在哪**：`defaults read work.newtab.herdr-float`。删掉这个 domain 就恢复默认

## 卸载

```bash
pkill -x HerdrFloat
rm -rf /Applications/Herdr\ Float.app ~/Library/LaunchAgents/work.newtab.herdr-float.plist
defaults delete work.newtab.herdr-float
```
