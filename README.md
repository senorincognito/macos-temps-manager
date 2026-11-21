# TempMonitor

A small macOS menu bar and window app that shows live **temperatures, voltages and power** from your Mac's sensors, plus a **process list** that flags processes with sustained high CPU or GPU use.

- **Menu bar:** hottest temperature and total system power (e.g. `81° 16W`), with a dropdown for details, flagged processes and a Launch at Login toggle.
- **Window tabs:** Temperatures, Voltages, Power, Processes. Each sensor has a sparkline and min/max; search filters by name.
- **Processes:** CPU %, GPU % and memory per process. Suspicious ones get a warning and move to the top.

## Requirements

| | |
|---|---|
| Hardware | Apple Silicon Mac (developed on an M5 Pro, Mac17,16). Intel Macs are untested. |
| macOS | 14 (Sonoma) or newer |
| Toolchain | Xcode **Command Line Tools** with Swift 5.10+ (`xcode-select --install`). Full Xcode is not needed. |
| Privileges | None. No sudo, no special entitlements. |
| Dependencies | None. Uses only system frameworks (SwiftUI, Charts, IOKit, ServiceManagement). |

## Build and install

```sh
git clone <this repo> && cd temps    # or just cd into the project folder

./build-app.sh              # builds TempMonitor.app in this folder
./build-app.sh --install    # builds, copies to /Applications and launches it
```

To install by hand: `cp -R TempMonitor.app /Applications/`.

The app is ad-hoc signed. Because you built it yourself, macOS opens it without a Gatekeeper warning. If you copy it to another Mac, right-click → **Open** the first time.

`AppIcon.icns` is committed; `./tools/make-icns.sh` regenerates it from `tools/make-icon.swift`.

## Usage

1. Open **TempMonitor** from Launchpad, Spotlight or `/Applications`. The window opens and a reading appears in the menu bar.
2. Pick a tab. Use the toolbar to change the refresh rate (1/2/5 s) or reset min/max.
3. **Start at login:** menu bar icon → **Launch at Login**. This only works once the app is in `/Applications`. You can also manage it in System Settings → General → Login Items.
4. **Quit:** menu bar icon → Quit.

## Colour bands

The menu bar shows two coloured pills (hottest temperature, system power), and the window uses the same colours.

| Level | Temperature | System power |
|---|---|---|
| Low (blue) | < 45 °C | < 25 W |
| Average (green) | 45–70 °C | 25–50 W |
| High (orange) | 70–90 °C | 50–90 W |
| Critical (red) | ≥ 90 °C | ≥ 90 W |

Power bands were calibrated by measuring a Mac mini M5 Pro (18-core CPU, 20-core GPU): idle ≈ 16 W, all CPU cores ≈ 42 W, GPU only ≈ 59 W, CPU + GPU ≈ 86 W. Other models draw different amounts, so adjust `TempLevel` / `PowerLevel` in [Sensors.swift](Sources/TempMonitor/Sensors.swift) for your machine. Only whole-system power keys (`PSTR`, `PDTR`, `PD0R`) are banded; per-rail wattages are shown in purple.

## How "suspicious" is decided

A process is flagged when any of these is true:

- CPU ≥ 80% of one core for 5 samples in a row (about 10 s)
- GPU ≥ 50% of the GPU for 5 samples in a row
- CPU ≥ 400% at once

CPU 100% means one full core (the maximum is cores × 100%). A flag means "worth a look", not "malware": builds, video encoding and games trigger it legitimately. Thresholds live in `SuspicionRules` in [Processes.swift](Sources/TempMonitor/Processes.swift).

## Limitations

- Sensor names are undocumented by Apple. Most sensors show raw keys such as `TPD3` or `PP2b`; only a few have friendly names. Groupings are best-effort.
- Only processes readable without root appear in the Processes tab (roughly 500 of 800). The tab footer shows how many are skipped.
- Key sets vary between Mac models. Battery sensors appear only on Macs that have them.
- Not sandboxed and not notarized; intended for local use.

## Troubleshooting

- **"Could not open the AppleSMC driver."** The SMC isn't reachable; this is expected on unsupported hardware or in a VM.
- **Build fails with a `SwiftUIMacros` / `@State` error.** The code deliberately avoids SwiftUI macros (they need full Xcode). Use `ObservableObject` instead.
- **`ld: warning: search path ... not found`.** Harmless; ignore it.
- **Dock/Finder shows an old icon.** Run `killall Dock`.
- **Launch at Login shows an error.** Make sure the app is running from `/Applications`, not the build folder.

See [CLAUDE.md](CLAUDE.md) for architecture notes.
