<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Herdr Float 图标">
</p>

<h1 align="center">Herdr Float</h1>

<p align="center">
  不用切回 <a href="https://herdr.dev">Herdr</a>，就能看到每个 coding agent 在做什么。
</p>

<p align="center">
  <a href="README.md">English</a> · <b>简体中文</b>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-zh-dark.webp">
    <img src="docs/images/hero-zh-light.webp" width="448" alt="悬浮窗里列着五个 agent：两个等你处理，两个进行中，一个刚完成">
  </picture>
</p>

Herdr Float 是一个 macOS 菜单栏 App。它在所有窗口之上放一个小悬浮窗，实时显示哪些 agent 在运行、哪些在等你、哪些刚做完。

- **一直看得到。** 悬浮窗浮在所有 App 之上，每个桌面（Space）和全屏 App 里都显示，不抢键盘焦点。
- **菜单栏上有数字。** 图标旁显示进行中的数量，有 agent 等你处理时再加一个橙色的 `!N`。
- **一点就到。** 单击悬浮窗里的一行，或菜单里的任务，直接跳到 Herdr 里对应的 agent。
- **忘了会提醒。** agent 等你超过 5 分钟，菜单栏图标会闪几下，再发一条系统通知，点通知跳到那个 agent。每次等待只提醒一次。

## 显示什么

| | 状态 | 含义 |
|---|---|---|
| 🟠 | **等你**（菜单里叫**等你处理**） | agent 需要你：批准权限、回答问题或登录 |
| 🔵 | **进行中** | agent 正在运行 |
| 🟢 | **刚完成** | 这一轮做完了，你还没去 Herdr 里看。看过之后这一行就消失 |

每行显示标签名（或会话主题）、已用时，以及所在空间和 agent 报的进度。

## 三种大小

<table>
  <tr>
    <td align="center" width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/mini-zh-dark.webp">
        <img src="docs/images/mini-zh-light.webp" width="332" alt="迷你样式：只显示计数的胶囊">
      </picture>
    </td>
    <td align="center" width="50%" rowspan="2">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/large-zh-dark.webp">
        <img src="docs/images/large-zh-light.webp" width="460" alt="大样式：行更宽，进度原文最多显示两行">
      </picture>
    </td>
  </tr>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/idle-zh-dark.webp">
        <img src="docs/images/idle-zh-light.webp" width="197" alt="没有任务时显示的「空闲」胶囊">
      </picture>
    </td>
  </tr>
  <tr>
    <td><b>迷你</b>只显示计数，鼠标移上去展开。没有任务时，悬浮窗缩成<b>空闲</b>胶囊，也可以设成自动隐藏。</td>
    <td><b>大</b>宽 380 pt，agent 报的进度最多显示两行。默认的<b>标准</b>是本页顶部那张 320 pt 的卡片。</td>
  </tr>
</table>

## 安装

**要求：** macOS 14 或更高版本、Apple 芯片，以及正在运行的 Herdr 桌面版。Herdr Float 通过 Herdr 的 `hc` 命令取数据，`hc` 要在 `~/.local/bin` 或 `PATH` 里。

### 下载安装包

1. 在 [Releases](https://github.com/jiang111/herdr-float/releases) 下载 `Herdr-Float-<版本>.zip` 并解压。
2. 把 **Herdr Float.app** 拖进 `/Applications`。
3. App 已签名，但没有经过 Apple 公证，所以第一次打开会被 macOS 拦住。在终端里去掉下载标记：

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Herdr Float.app"
   ```

4. 打开 App。

不想用终端的话：先打开一次 App，关掉警告，再到**系统设置 → 隐私与安全性**里点**仍要打开**。

首次启动会打开**开机启动**，并申请通知权限（用于等你处理的超时提醒）。两项之后都可以关。

### 从源码构建

需要 Xcode。

```bash
git clone https://github.com/jiang111/herdr-float.git
cd herdr-float
SIGN_IDENTITY="-" bash scripts/install.sh
```

脚本会编译 release 版，拼成带图标和版本号的 `Herdr Float.app`，签名，装到 `/Applications` 并启动。再执行一次就是升级。

`SIGN_IDENTITY="-"` 是 ad-hoc 签名，在自己的 Mac 上用足够了。想用证书签名，就把它换成证书名或 SHA-1；`security find-identity -v -p codesigning` 可以列出你有哪些证书。

不设 `SIGN_IDENTITY` 时，脚本用的是作者本人的证书，你的 Mac 上没有。下面每条命令都要带上它。

| 命令 | 结果 |
|---|---|
| `bash scripts/install.sh` | 编译、签名、装到 `/Applications` 并启动 |
| `bash scripts/install.sh --no-install` | 只编译和签名，App 在 `build/` 里 |
| `bash scripts/package.sh` | 打一个给别的 Mac 用的安装包：`build/Herdr-Float-<版本>.zip` |
| `swift scripts/make-icon.swift` | 重新生成 `Resources/AppIcon.icns` |

想让安装包在任何 Mac 上双击就能打开，要用 Developer ID 证书签名并公证：

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="你的 notarytool 凭证名" \
bash scripts/package.sh
```

## 使用

| 操作 | 效果 |
|---|---|
| `⌃⌥H` | 显示或隐藏悬浮窗 |
| 单击菜单栏图标 | 显示或隐藏悬浮窗 |
| 右键单击菜单栏图标 | 打开菜单：任务列表和各项设置 |
| 单击悬浮窗里的一行 | 切到 Herdr 并跳到这个 agent |
| 拖动悬浮窗 | 挪位置。拖到离屏幕角落 48 pt 以内会自动吸附过去 |
| 悬浮窗隐藏时再打开 App | 把悬浮窗叫出来 |

菜单栏放不下时，macOS 会把图标收进 `«` 里。按住 `⌘` 把它拖到右边，图标和数字才会一直显示。

### 设置

所有设置都在右键菜单里。

- **样式**：迷你、标准或大。
- **显示在**：选择显示在哪块屏幕。每块屏各记一个位置；选中的屏幕拔掉时悬浮窗临时放到主屏，插回来自动回去。
- **显示哪些任务**：等你处理、进行中、刚完成，分别打勾。
- **没有任务时**：显示「空闲」胶囊，或自动隐藏。
- **外观**：跟随系统、浅色或深色。
- **透明度**：「工作中」「空闲」各调一档，范围 15% 到 100%，在鼠标不在悬浮窗上时生效。鼠标在上面或有 agent 等你处理时不透明。背景毛玻璃的浓淡单独调，文字不跟着变淡。
- **截图和共享屏幕时尽量隐藏**：系统截图（`screencapture`、`⌘⇧3`、`⌘⇧4`）里看不到悬浮窗。macOS 15.4 起，用 ScreenCaptureKit 的录屏和会议软件可能仍然拍得到，系统没有公开的接口能完全挡住。
- **把悬浮窗放回右上角**、**开机启动**、**退出 Herdr Float**。

### 语言

界面跟随系统语言，支持 34 种：简体中文、繁体中文、英语、日语、韩语、西班牙语、法语、德语、意大利语、葡萄牙语（巴西和葡萄牙）、俄语、乌克兰语、波兰语、捷克语、斯洛伐克语、克罗地亚语、匈牙利语、罗马尼亚语、希腊语、荷兰语、瑞典语、丹麦语、挪威语、芬兰语、加泰罗尼亚语、土耳其语、阿拉伯语、希伯来语、印地语、泰语、越南语、印尼语和马来语。其余语言显示英文。

想单独给这个 App 指定语言：**系统设置 → 通用 → 语言与地区 → 应用程序**。除中英文外的译文由 AI 翻译，未经母语者校对。

## 工作原理

Herdr 的终端和 agent 都跑在 herdr-core 里。Herdr Float 起一个 `hc events --json` 子进程订阅它的事件：先收到一份全部终端的快照，之后每有变化推一条。每收到一条事件，就用 `hc get <终端> --json` 拉这个终端的最新状态。

- 只显示带 `herdr.space` 标签的终端，也就是 Herdr 里的终端。
- 状态来自 agent 通过 OSC 7501 自报的 `working`、`blocked`、`idle`、`done`。
- 「刚完成」的判断和 Herdr 一致：`turn > herdr.seen`。
- 用时取 herdr-core 的 `status_ms`，它只在状态切换时更新。

## 排查

- **悬浮窗显示「未连接」。** herdr-core 没在跑，或者找不到 `hc`。Herdr Float 会自动重连，间隔从 1 秒退避到 30 秒；订阅 45 秒没有任何输出也会重连。
- **菜单栏看不到图标。** 它在 `«` 里，见[使用](#使用)。
- **截图里没有悬浮窗。** 「截图和共享屏幕时尽量隐藏」默认是开的。
- **macOS 提示无法打开 App。** 执行[安装](#下载安装包)一节里的 `xattr` 命令。
- **日志。** 执行 `log stream --predicate 'process == "HerdrFloat"'`，或者在终端里直接运行 `/Applications/Herdr\ Float.app/Contents/MacOS/HerdrFloat` 看输出。
- **设置存在哪。** 执行 `defaults read work.newtab.herdr-float`。删掉这个 domain 就恢复默认。

## 卸载

```bash
pkill -x HerdrFloat
rm -rf "/Applications/Herdr Float.app" ~/Library/LaunchAgents/work.newtab.herdr-float.plist
defaults delete work.newtab.herdr-float
```
