<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Herdr Float icon">
</p>

<h1 align="center">Herdr Float</h1>

<p align="center">
  See what every coding agent in <a href="https://herdr.dev">Herdr</a> is doing, without switching back to it.
</p>

<p align="center">
  <b>English</b> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-en-dark.webp">
    <img src="docs/images/hero-en-light.webp" width="448" alt="The floating window listing five agents: two waiting for you, two working, one just finished">
  </picture>
</p>

Herdr Float is a macOS menu bar app. It keeps a small floating window on top of everything and shows, live, which agents are working, which are waiting for you, and which just finished.

- **Always in view.** The window floats above every app, on every desktop (Space) and over full-screen apps. It never takes keyboard focus.
- **A count in the menu bar.** The icon shows how many agents are working, plus an orange `!N` when some are waiting for you.
- **One click to the agent.** Click a row, or a task in the menu, to jump to that agent in Herdr.
- **A reminder when you forget.** If an agent has waited more than 5 minutes, the menu bar icon flashes and a notification arrives. Click the notification to jump there. Each wait reminds you once.

## What it shows

| | State | Meaning |
|---|---|---|
| 🟠 | **Waiting** (**Needs you** in the menu) | The agent needs you: approve a permission, answer a question, or sign in |
| 🔵 | **Working** | The agent is running |
| 🟢 | **Just finished** | The turn is done and you have not looked at it in Herdr yet. The row goes away once you do |

Each row shows the tab name (or the session topic), the elapsed time, and the space plus the progress the agent reports.

## Three sizes

<table>
  <tr>
    <td align="center" width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/mini-en-dark.webp">
        <img src="docs/images/mini-en-light.webp" width="402" alt="Mini style: a capsule showing only the counts">
      </picture>
    </td>
    <td align="center" width="50%" rowspan="2">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/large-en-dark.webp">
        <img src="docs/images/large-en-light.webp" width="460" alt="Large style: wider rows with up to two lines of progress text">
      </picture>
    </td>
  </tr>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/idle-en-dark.webp">
        <img src="docs/images/idle-en-light.webp" width="193" alt="The idle capsule shown when there are no tasks">
      </picture>
    </td>
  </tr>
  <tr>
    <td><b>Mini</b> shows only the counts and expands when you point at it. With no tasks, the window shrinks to an <b>Idle</b> capsule, or hides itself if you prefer.</td>
    <td><b>Large</b> is 380 pt wide and shows up to two lines of the agent's progress. <b>Standard</b>, the default, is the 320 pt card at the top of this page.</td>
  </tr>
</table>

## Install

**Requirements:** macOS 14 or later on Apple silicon, and the Herdr desktop app running. Herdr Float talks to Herdr through its `hc` command, which must be in `~/.local/bin` or on your `PATH`.

### Download

1. Download `Herdr-Float-<version>.zip` from [Releases](https://github.com/jiang111/herdr-float/releases) and unzip it.
2. Drag **Herdr Float.app** into `/Applications`.
3. The app is signed but not notarized by Apple, so macOS blocks it the first time. Clear the download flag in Terminal:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Herdr Float.app"
   ```

4. Open the app.

If you would rather not use Terminal: open the app once, dismiss the warning, then go to **System Settings → Privacy & Security** and click **Open Anyway**.

On first launch the app turns on **Launch at Login** and asks for permission to send notifications, which it uses for the waiting reminder. You can turn either off later.

### Build from source

You need Xcode.

```bash
git clone https://github.com/jiang111/herdr-float.git
cd herdr-float
SIGN_IDENTITY="-" bash scripts/install.sh
```

The script builds a release binary, assembles `Herdr Float.app` with its icon and version, signs it, installs it to `/Applications`, and starts it. Run it again to upgrade.

`SIGN_IDENTITY="-"` signs ad hoc, which is enough for your own Mac. To use a certificate, pass its name or SHA-1 instead; run `security find-identity -v -p codesigning` to list yours.

Without `SIGN_IDENTITY`, the scripts sign with the author's own certificate, which your Mac does not have. Set it for every command below.

| Command | Result |
|---|---|
| `bash scripts/install.sh` | Build, sign, install to `/Applications`, launch |
| `bash scripts/install.sh --no-install` | Build and sign only; the app is in `build/` |
| `bash scripts/package.sh` | Build the zip for other Macs: `build/Herdr-Float-<version>.zip` |
| `swift scripts/make-icon.swift` | Regenerate `Resources/AppIcon.icns` |

To make a zip that opens with a double-click on any Mac, sign with a Developer ID certificate and notarize:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-profile" \
bash scripts/package.sh
```

## Use

| Action | Result |
|---|---|
| `⌃⌥H` | Show or hide the floating window |
| Click the menu bar icon | Show or hide the floating window |
| Right-click the menu bar icon | Open the menu: the task list and all settings |
| Click a row in the window | Switch to Herdr and jump to that agent |
| Drag the window | Move it. Within 48 pt of a screen corner it snaps to the corner |
| Open the app again while the window is hidden | Bring the window back |

When the menu bar is full, macOS tucks the icon behind `«`. Hold `⌘` and drag it to the right to keep it, and its count, visible.

### Settings

Everything is in the right-click menu.

- **Style**: Mini, Standard, or Large.
- **Show On**: the display to use. Each display remembers its own position. If the chosen display is unplugged the window moves to the main display, and returns when you plug it back in.
- **Tasks to Show**: tick Needs you, Working, and Just finished separately.
- **When There Are No Tasks**: show the Idle capsule, or hide automatically.
- **Appearance**: Match System, Light, or Dark.
- **Opacity**: one level for working and one for idle, from 15% to 100%, applied while the pointer is away. The window is fully opaque under the pointer or when an agent is waiting. The background glass has its own slider and never fades the text.
- **Try to Hide from Screenshots and Screen Sharing**: system screenshots (`screencapture`, `⌘⇧3`, `⌘⇧4`) leave the window out. From macOS 15.4, recorders and meeting apps built on ScreenCaptureKit may still capture it; macOS has no public way to block them.
- **Move Floating Panel Back to Top Right**, **Launch at Login**, and **Quit Herdr Float**.

### Languages

The interface follows the system language and supports 34: Simplified and Traditional Chinese, English, Japanese, Korean, Spanish, French, German, Italian, Portuguese (Brazil and Portugal), Russian, Ukrainian, Polish, Czech, Slovak, Croatian, Hungarian, Romanian, Greek, Dutch, Swedish, Danish, Norwegian, Finnish, Catalan, Turkish, Arabic, Hebrew, Hindi, Thai, Vietnamese, Indonesian, and Malay. Other languages fall back to English.

To pick a language for this app only, go to **System Settings → General → Language & Region → Applications**. Translations other than Chinese and English are machine-made and have not been reviewed by native speakers.

## How it works

Herdr's terminals and agents run inside herdr-core. Herdr Float starts `hc events --json` as a child process and subscribes to its events: first a snapshot of every terminal, then one event per change. For each event it runs `hc get <terminal> --json` to fetch that terminal's current state.

- Only terminals with a `herdr.space` label, the ones that belong to Herdr, are shown.
- The state is what the agent reports through OSC 7501: `working`, `blocked`, `idle`, or `done`.
- "Just finished" uses the same rule as Herdr: `turn > herdr.seen`.
- The elapsed time is herdr-core's `status_ms`, which changes only when the state changes.

## Troubleshooting

- **The window says "Not connected".** herdr-core is not running, or `hc` cannot be found. Herdr Float retries on its own, backing off from 1 to 30 seconds, and also reconnects if the subscription is silent for 45 seconds.
- **No icon in the menu bar.** It is behind `«`. See [Use](#use).
- **The window is missing from screenshots.** "Try to Hide from Screenshots and Screen Sharing" is on by default.
- **macOS says the app cannot be opened.** Run the `xattr` command from [Install](#download).
- **Logs.** Run `log stream --predicate 'process == "HerdrFloat"'`, or start `/Applications/Herdr\ Float.app/Contents/MacOS/HerdrFloat` in a terminal and read its output.
- **Where settings live.** Run `defaults read work.newtab.herdr-float`. Delete that domain to reset everything.

## Uninstall

```bash
pkill -x HerdrFloat
rm -rf "/Applications/Herdr Float.app" ~/Library/LaunchAgents/work.newtab.herdr-float.plist
defaults delete work.newtab.herdr-float
```
