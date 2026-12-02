<div align="center">

<img src="assets/banner.svg" alt="LidGuard Banner" width="100%" />

<br/>

**English** · [Türkçe](README.tr.md)

<p>
  <a href="https://github.com/tugayoktayokay/lidguard/releases/latest">
    <img src="https://img.shields.io/github/v/release/tugayoktayokay/lidguard?style=for-the-badge&color=6366f1&label=Download" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-13%2B-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Apple%20Silicon-M1%20%E2%80%93%20M4-10b981?style=for-the-badge" alt="Apple Silicon M1-M4" />
  <img src="https://img.shields.io/badge/Swift-Native%20IOKit-f97316?style=for-the-badge&logo=swift&logoColor=white" alt="Swift Native IOKit" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-64748b?style=for-the-badge" alt="MIT License" />
  </a>
</p>

<h3>
  Restore automatic lid-close sleep on MacBooks with a broken Hall sensor — natively, silently, and safely.
</h3>

<p>
  <a href="https://github.com/tugayoktayokay/lidguard/releases/latest"><b>⬇ Download LidGuard.app</b></a>
  &nbsp;·&nbsp;
  <a href="#how-it-works">How It Works</a>
  &nbsp;·&nbsp;
  <a href="#isolated-testing-without-sleeping-your-mac">Dry-Run Test Mode</a>
  &nbsp;·&nbsp;
  <a href="#installation">Installation</a>
</p>

</div>

---

## Preview

<div align="center">
  <img src="assets/menubar-preview.svg" alt="LidGuard Menu Bar UI Preview" width="820" />
</div>

---

## Why LidGuard?

When a MacBook's Hall (magnetic) sensor fails — or a replacement screen is missing its lid magnet — closing the lid leaves the display on, the Mac unlocked, and the battery draining in your bag.

On **M1 MacBook Air (A2337)**, Apple included neither a hinge **Lid Angle Sensor** (introduced on M2 Air / M1 Pro 14") nor an internal **SPU Accelerometer**. The **Ambient Light Sensor** is the only reliable passive internal sensor left.

### Highlights

- **Native IOKit Sensor Reader:** Reads `AmbientBrightness` directly from the built-in display pipe (`IOMFBSupports2DBL`) with zero subprocesses and near-zero CPU/battery usage.
- **Clamshell / External Monitor Safe:** Automatically pauses sleep while an external display is connected (`CGDisplayIsBuiltin == 0`) and resumes the moment you unplug it, while always reading true `0.00 lux` from the built-in display pipe.
- **4-Layer False-Trigger Protection:** Combines external display pause, keyboard/trackpad idle guard (`≥ 2.5s`), dark-room edge-trigger detection, and a 10-second post-wake cooldown.
- **Clean Menu Bar UX:** Live lux readout, 1-click Pause/Resume, 1-click Calibration, isolated Dry-Run Test Mode, Launch at Login, and 5 languages (**Auto**, English, Türkçe, Deutsch, Español, Français).

---

## How It Works

```mermaid
flowchart LR
    A["Built-in Display Pipe<br/>IOKit AmbientBrightness"] --> B{"Below<br/>Threshold?"}
    B -- No --> C["Reset Counter<br/>Mark Room Bright"]
    B -- Yes --> D{"4-Layer Guard<br/>• No External Display?<br/>• Edge-Trigger OK?<br/>• Idle ≥ 2.5s?<br/>• Wake Cooldown OK?"}
    D -- Blocked --> E["Stay Awake<br/>(No False Sleep)"]
    D -- Passed --> F{"3 Consecutive<br/>Hits (~1.8s)?"}
    F -- Yes --> G["Dry-Run: Beep + Log<br/>Normal: pmset sleepnow"]
```

---

## Installation

### Option 1 — Download Prebuilt App (Recommended)

1. Download **`LidGuard-macOS-arm64.zip`** from [**GitHub Releases**](https://github.com/tugayoktayokay/lidguard/releases/latest).
2. Unzip and drag **`LidGuard.app`** into `/Applications`.
3. On first launch, right-click **`LidGuard.app` → Open** *(ad-hoc signed open-source binary)*.
4. Click **`🌙`** in your menu bar → enable **Launch at Login**.

### Option 2 — Build from Source

```bash
git clone https://github.com/tugayoktayokay/lidguard.git
cd lidguard
./scripts/build-app.sh
open dist/LidGuard.app
```

---

## Isolated Testing (Without Sleeping Your Mac)

LidGuard ships with **3 layers of isolated testing** so you can verify every rule on any Mac without risking unexpected sleep:

| Mode | Command | What It Does |
| :--- | :--- | :--- |
| **Unit Tests** | `swift test` | Runs 12 deterministic tests (normal lid close, clamshell/external monitor pause, dark-room typing, wake cooldown, dry-run, LaunchAgent sync, all 5 languages) in ~4 ms. |
| **Live Sensor Probe** | `/Applications/LidGuard.app/Contents/MacOS/LidGuard --probe` | Prints current built-in lux reading + HID idle seconds and exits immediately. |
| **Live Dry-Run Mode** | `/Applications/LidGuard.app/Contents/MacOS/LidGuard --dry-run` | Launches with **`🧪`** icon. Cover the sensor next to the camera for ~2s — plays a beep and logs the trigger **without sleeping**. |

---

<details>
<summary><b>Technical Details & FAQ</b></summary>

<br/>

- **Why doesn't the screen auto-wake when I open the lid?**  
  `pmset sleepnow` puts macOS into full System Sleep so your battery doesn't drain in your bag. Because the Hall sensor is broken, press any key or Touch ID to wake after opening the lid.
- **How does Launch at Login work if I move the app?**  
  LidGuard writes a standard `~/Library/LaunchAgents/com.tugayoktayokay.lidguard.plist` and automatically syncs the executable path on startup if you move `LidGuard.app` from Downloads to `/Applications`.
- **Supported Languages:** Auto (System), English, Türkçe, Deutsch, Español, Français.

</details>

---

<div align="center">
  Built with Swift & IOKit by <b>Tugay Oktay Okay</b> · Released under the <a href="LICENSE">MIT License</a>
</div>
