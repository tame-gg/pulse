# Pulse

**Pulse** is a beautiful, lightweight macOS menu bar app for system monitoring and thermal awareness — built exclusively for **Apple Silicon**.

Know instantly:

- How hot is my Mac?
- How fast are my fans running?
- How much CPU / GPU / RAM am I using?

Pulse is a modern, Apple-style alternative to tools like Macs Fan Control and iStat Menus: simpler, cleaner, and designed specifically for M-series Macs.

> **Apple Silicon only.** Pulse supports M1, M2, M3, M4, and future Apple chips. Intel Macs are not supported.

---

## Supported Macs

| Supported | Not supported |
|-----------|---------------|
| MacBook Air / Pro (M1–M4+) | Any Intel Mac |
| Mac mini (Apple Silicon) | Hackintosh / VMs without arm64 |
| Mac Studio | |
| iMac (Apple Silicon) | |

If Pulse detects an Intel Mac, it shows an explanation and quits.

---

## Features

- **Menu bar presence** — custom Pulse CPU/thermal icon with live CPU temperature and fan RPM
- **CPU / GPU / Memory** monitoring with macOS memory pressure
- **Optional modules** — Battery, Network, Storage
- **Compact dashboard** — native SwiftUI, materials, dark mode
- **Fan control** — automatic / maximum / manual / curves when the Mac allows it; otherwise RPM read-only with a clear explanation
- **Fan curve editor** — Silent, Balanced, Performance, Gaming, and custom profiles
- **Temperature units** — °C, °F, or both
- **Alerts** — high CPU temp, fan stopped, memory pressure, battery temperature
- **Launch at login**
- **Extremely lightweight** — native Swift / SwiftUI, no Electron

---

## Screenshots

Screenshots live in [`docs/screenshots/`](docs/screenshots/). After building, capture:

1. Menu bar compact view  
2. Dashboard popover  
3. Fan curve editor  
4. Settings  

---

## Installation

### Download (recommended)

1. Open the [latest release](https://github.com/tame-gg/pulse/releases/latest)
2. Download `Pulse-<version>-arm64.dmg` (Apple Silicon only)
3. Open the disk image and drag **Pulse** to Applications
4. Launch Pulse — it appears in the menu bar

On first launch, macOS may ask you to allow notifications (for optional alerts).

### Homebrew (cask)

Once the cask is accepted into homebrew-cask:

```bash
brew install --cask pulse
```

Until then, you can install from this repo’s cask definition:

```bash
brew install --cask ./homebrew/Casks/pulse.rb
```

### Build from source

Requirements:

- Apple Silicon Mac
- macOS 14+
- Xcode 15+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```bash
git clone https://github.com/tame-gg/pulse.git
cd pulse
brew install xcodegen
python3 Scripts/generate_icons.py
xcodegen generate
open Pulse.xcodeproj
```

Or build from the command line:

```bash
chmod +x Scripts/build_release.sh Scripts/test.sh
Scripts/test.sh
Scripts/build_release.sh
```

The release script produces:

- `build/DerivedData/Build/Products/Release/Pulse.app`
- `build/Pulse-<version>-arm64.zip`
- `build/Pulse-<version>-arm64.dmg`

---

## Menu bar

Default modules:

- **CPU temperature** (primary)
- **Fan RPM**

Customize modules, order, refresh rate, and compact vs expanded layout in Settings.

Example (compact):

```text
▦  58°C
   2100 RPM
```

---

## Fan control on Apple Silicon

Apple Silicon fan control is limited compared to Intel Macs.

Pulse:

1. Detects whether fans exist
2. Reads RPM when available
3. Probes whether target RPM writes are accepted
4. If control is unavailable, hides controls and explains why — temperature and RPM still work

Where control is available:

- **Automatic** — let macOS manage fans  
- **Maximum** — max supported RPM  
- **Manual** — fixed RPM slider  
- **Fan curve** — temperature → RPM profiles  

---

## Development

```bash
# Generate Xcode project
xcodegen generate

# Run tests (arm64 only)
Scripts/test.sh

# Package release artifacts
Scripts/build_release.sh
```

Project layout:

```text
Pulse/           App sources (SwiftUI + sensors)
PulseTests/      Unit tests
Scripts/         Build, test, icon generation
homebrew/        Homebrew cask formula
.github/         CI / release workflows
docs/            Screenshots and notes
```

### Architecture notes

- **arm64 only** — `EXCLUDED_ARCHS` includes `x86_64`
- Sensors use IOKit SMC where available, plus `host_statistics`, `sysctl`, and IOPS
- Menu bar app (`LSUIElement`) — no Dock icon by default

---

## Releases & CI

GitHub Actions (`.github/workflows/ci.yml`):

- Runs unit tests on `macos-15`
- Builds an **arm64-only** app
- Packages ZIP + DMG
- On published GitHub Releases, uploads artifacts

Signing / notarization: configure Apple Developer certificates as repository secrets when you are ready for public distribution outside Developer ID / direct download trust prompts.

---

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

---

## License

MIT — see [LICENSE](LICENSE).

---

## Disclaimer

Pulse reads system sensors and may attempt fan target writes only when the hardware accepts them. Use fan overrides carefully. The authors are not responsible for hardware damage from extreme manual settings.
