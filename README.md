# LidGuard

**Languages:** **English** | [Türkçe](README.tr.md)

**Native macOS menu bar app that restores automatic sleep when closing a MacBook lid with a broken Hall (magnetic) sensor.**

Built specifically for Apple Silicon MacBooks (including **M1 MacBook Air**, which lacks both a Lid Angle Sensor and an internal MEMS accelerometer), **LidGuard** reads the built-in ambient light sensor directly via **IOKit** with zero subprocesses, near-zero CPU/battery overhead, and smart protections against false triggers in dark rooms.

---

## Why LidGuard?

When a MacBook's Hall sensor fails (or a replacement display is missing its lid magnet), closing the lid leaves the screen on and drains the battery in your bag.

Existing shell-script workarounds spawn `ioreg -l | grep ...` every 0.4 seconds and blindly sleep your Mac whenever the room is dark. **LidGuard** solves this cleanly:

- **Native IOKit Sensor Access (Zero Subprocesses):** Queries `IOMobileFramebuffer`'s `AmbientBrightness` directly in Swift — no background `bash`/`ioreg` polling loops, and automatically selects the active display pipe's max reading.
- **Triple False-Trigger Protection:**
  1. **User Activity Guard (`CGEventSource`):** Never sleeps while you are actively using the keyboard or trackpad.
  2. **Dark Room Edge-Trigger Mode:** Only triggers when light *drops* from bright to dark (closing the lid), preventing unexpected sleep if you wake or use your Mac in an already dark room.
  3. **Wake Cooldown:** Automatically pauses for 10 seconds after waking from sleep to prevent sleep loops.
- **Menu Bar Controls:** 1-click **Pause/Resume**, live lux readout, sensitivity presets, 1-click **Calibrate**, **Launch at Login**, and live **Language** switcher (**Auto**, English, Türkçe, Deutsch, Español, Français).
- **Isolated Dry-Run Test Mode:** Test the real ambient light sensor on any Mac **without actually sleeping the machine**.

---

## Compatibility

| Device | Support |
| --- | --- |
| MacBook Air M1 (A2337) | Supported |
| MacBook Air M2 / M3 / M4 | Supported |
| MacBook Pro M1 / M2 / M3 / M4 | Supported |
| macOS 13 Ventura or later | Supported |

---

## Quick Install

### Option 1: Download Prebuilt App (Releases)
1. Download `LidGuard-macOS-arm64.zip` from [GitHub Releases](../../releases).
2. Unzip and move `LidGuard.app` into `/Applications`.
3. Open `LidGuard.app` (on first launch, right-click → **Open** if macOS Gatekeeper prompts for an unsigned developer app).

### Option 2: Build from Source
Requires macOS 13+ with Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/tugayoktayokay/lidguard.git
cd lidguard
chmod +x scripts/build-app.sh
./scripts/build-app.sh
cp -R dist/LidGuard.app /Applications/
open /Applications/LidGuard.app
```

---

## Testing Safely in Isolation

You can verify LidGuard thoroughly **without ever putting your Mac to sleep**:

### 1. Deterministic Unit Tests
Tests the entire state machine (lid close, user typing in dark room, wake cooldown, dark-room edge protection, dry-run mode) in milliseconds with mocked sensor values:

```bash
swift test
```

### 2. Live Sensor Probe (Single Read)
Verify your Mac's ambient light sensor and HID idle timer from Terminal:

```bash
.build/release/LidGuard --probe
```

### 3. Live Dry-Run Test Mode (Real Sensor, Zero Sleep)
Launch the menu bar app in Dry-Run mode:

```bash
/Applications/LidGuard.app/Contents/MacOS/LidGuard --dry-run
```

Or enable **Dry-Run Test Mode (Never Sleeps)** directly from the menu bar icon (`🌙` turns into `🧪`). Cover the ambient light sensor next to the webcam with your finger for ~3 seconds without touching the keyboard/trackpad — LidGuard will beep and log `DRY-RUN sleep` in the menu instead of sleeping your Mac.

---

## Calibration

1. Click the **LidGuard** menu bar icon to inspect **Ambient Light** in real time.
2. Cover the sensor (or dim the room) and either choose a preset under **Sensitivity Threshold** (`10,000` Pitch Black / `50,000` Normal / `100,000` Sensitive) or click **Calibrate (+20% above current light)**.
3. Enable **Launch at Login** from the menu bar once you're happy with the threshold.

> **Note:** Because the hardware Hall sensor is broken, opening the lid will not wake the Mac automatically — press any key or Touch ID to wake it.

---

## License

[MIT](LICENSE)
