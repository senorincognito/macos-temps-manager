# TempMonitor

A macOS (Apple Silicon) menu bar + window app that shows live temperature, voltage and power sensors read from the SMC (System Management Controller). SwiftUI front end, small C layer for IOKit.

## Build & run

```sh
./build-app.sh          # release build -> TempMonitor.app (ad-hoc signed)
./build-app.sh --install  # same, then copy to /Applications and launch
open TempMonitor.app
swift build -c release  # compile only, no .app bundle
./tools/make-icns.sh    # regenerate AppIcon.icns
```

- Requires only the Command Line Tools (no full Xcode). No sudo needed.
- Swift tools 5.10, macOS 14+ deployment target. No third-party dependencies.
- `build-app.sh` generates `AppIcon.icns` if missing, builds the bundle by hand (copies the binary, writes Info.plist), then `codesign --sign -`.
- A harmless `ld: warning: search path '/Library/Developer/CommandLineTools/Developer/Library/Frameworks' not found` appears on every build; ignore it.

## Layout

```
Package.swift                 two targets: SMC (C) and TempMonitor (Swift executable)
Sources/SMC/smc.c             IOKit AppleSMC client: open, key count, key by index, read key
Sources/SMC/include/smc.h     C API exposed to Swift
Sources/TempMonitor/
  App.swift                   @main; Window scene + MenuBarExtra (label shows hottest temp)
  Monitor.swift               @MainActor ObservableObject: discovers sensors, polls on a Timer, keeps history/min/max
  Sensors.swift               Sensor model, SMCReader (type decoding), SensorCatalog (grouping/friendly names)
  Processes.swift             ProcessMonitor: per-process CPU (libproc), GPU (IOAccelerator client AppUsage), suspicion rules
  LoginItem.swift             SMAppService wrapper for the Launch at Login toggle (menu bar dropdown)
  Views.swift                 ContentView, SummaryBar, SensorList/SensorRow (sparkline via Swift Charts), ProcessList/ProcessRow, MenuBarView
tools/make-icon.swift         draws the 1024px icon with CoreGraphics
tools/make-icns.sh            renders the iconset and runs iconutil -> AppIcon.icns
build-app.sh                  packages TempMonitor.app
```

## How it works

1. `smc_open` opens the `AppleSMC` IOService and calls the struct method (selector 2) with commands: read key info (9), read bytes (5), read key by index (8).
2. On launch `Monitor` enumerates all SMC keys (~2,500) on a background task and keeps those starting with `T`, `V` or `P` whose value decodes to a plausible number: temperatures 10–130 °C, voltages 0.05–30 V, power 0–500 W. This filters out non-sensor keys.
3. A `Timer` (1/2/5 s, user-selectable) re-reads every kept key and appends to a 90-sample history.

## Processes tab

- CPU: `proc_pidinfo(PROC_PIDTASKINFO)` user+system ticks, delta over wall time, converted with `mach_timebase_info` (100% = one core, up to 1800% on 18 cores).
- GPU: `AGXDeviceUserClient` children of `IOAccelerator` expose `IOUserClientCreator` ("pid N, name") and `AppUsage[].accumulatedGPUTime` (ns, cumulative); delta / wall time = % of whole GPU.
- Only processes readable without root appear (~500 of ~800); the rest fail `proc_pidinfo` and are counted in `unreadable`.
- "Suspicious" = heuristic from `SuspicionRules` in Processes.swift (sustained CPU/GPU for N samples, or extreme CPU). It means "worth a look", not malware detection.
- Sampled every 2 s; started from the window's `onAppear`.

## Colour bands

`TempLevel` and `PowerLevel` (Sensors.swift) define the Low/Average/High/Critical cut-offs and colours. Power bands were measured on this Mac mini M5 Pro (idle 16 W, CPU 42 W, GPU 59 W, both 86 W) and apply only to `PowerLevel.systemKeys`. The menu bar label is drawn as an image (`MenuBarBadge`) because menu bar text can't be coloured.

## Gotchas

- **Do not use `@State` / `@Observable` or other SwiftUI macros.** The macro plugin (`SwiftUIMacros`) is missing without full Xcode, so the build fails. View-local state lives in a plain `ObservableObject` (`UIState` in Views.swift) instead.
- **Float endianness:** on Apple Silicon, `flt ` SMC values are little-endian; the fixed-point types (`sp78`, `fpe2`, …) are big-endian. See `SMCReader.decode`.
- Unsupported data types (e.g. `ioft`) return nil and the key is skipped.
- SMC key names are undocumented by Apple. Groupings in `SensorCatalog` are prefix-based heuristics and only a few keys have friendly names (`VD0R` = DC In voltage, `PSTR` = total system power, `PDTR` = DC-in power, `TW0P` = Wi-Fi, etc.). Add more to `friendlyNames` as they are identified.
- Developed on an M5 Pro (Mac17,16), which has no battery sensors. Key sets differ across Mac models; Intel Macs use different key layouts and big-endian types and are untested.
- The app is not sandboxed and is only ad-hoc signed; fine for local use, not for distribution.
- Reading the window via `screencapture` needs Screen Recording permission for the terminal.

## Possible next steps

- More friendly sensor names / better grouping.
- Alert thresholds with notifications; CSV logging.
- Fan speed readings (`F0Ac` etc.) and current (`I*`) keys.
- Launch-at-login toggle.
