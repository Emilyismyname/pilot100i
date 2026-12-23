# Pilot 100i performance app

Native iPhone planning aid for the Piper Pilot 100i (PA-28-181, POH VB-2960). Accuracy and traceability beat speed.

Starting a new session: read `Documentation/HANDOFF.md` first.

## Commands
- Core tests: `swift test --package-path Core`. **Blocked on the owner's PC**: Smart App Control refuses the unsigned Swift toolchain. Do not work around it. Use CI, or ask the owner.
- Maths check without Swift: `python Tools/check_maths.py`
- Distance graphs: `python -X utf8 Tools/digitize_charts.py <POH pdf> <empty work folder>` rewrites `distanceCharts` in the dataset (about a minute, Windows). Then run `check_maths.py`.
- Transcription check: `python Tools/check_cruise_tables.py <POH pdf>`
- App pictures: `git push -f origin main:shots`, then fetch branch `screenshots` (pictures and `log.txt`, about 5 minutes). Look at the pictures, a pass is not enough.
- App file for a real iPhone (unsigned): `git push -f origin main:build-app`, then fetch branch `app-file` (about 3 minutes).
- App (macOS only): `xcodegen`, then build scheme `Pilot100i`. The owner works on Windows and their iMac is too old for this project, so CI (`.github/workflows/ci.yml`) is the only app compiler so far.
- On Windows the project path can hit the 260-character limit. Keep file names short.

## Rules that must not be broken
- Never invent, estimate or borrow aircraft data. Missing data throws `PerformanceError`, it never yields a number.
- Never extrapolate or clamp. The POH forbids extrapolation (page 5-1). One exception, approved by the owner (decision 15): takeoff and landing below sea level pressure altitude, over 15 kt headwind or under 2,000 lb use the graph's edge, always with the label. A landing proven to be below the bottom of its graph shows that bottom value, also with the label (decision 16).
- Every POH number lives in `Core/Sources/Resources/*.json` with figure, page and PDF page. None in Swift code.
- `verification` stays `unverified` until a person other than the transcriber has checked the dataset and it is recorded in `Documentation/VALIDATION.md`.
- Expected test values come from the POH or another authority, never from running the code.
- This POH has no baggage station, no slope, grass, wet or contamination corrections, and no weight correction for climb or cruise. Do not add any.
- 17 kt crosswind is demonstrated, not a limit. Green never means a flight is safe.
- Do not commit the POH or images of its pages (copyright).

## Layout
- `Core/`: Swift package `PerformanceCore`. All maths, data, state and saving. No UI imports.
- `App/`: SwiftUI. Thin: no calculations beyond display formatting.
- `Documentation/`: requirements, architecture, roadmap, data inventory, validation, decisions.

## Conventions
- Units are in names: `Ft`, `Lb`, `In`, `Kt`, `C`, `Gal`, `InHg`, `Deg`. Full precision inside, rounding only for display.
- New stored fields in `AppState` and what it contains must be optional or have a custom decoder. Otherwise an app update cannot read the pilot's saved aircraft.
- Nil means "not entered" and is never treated as zero.
- `trace.warnings` are about the current flight and can never be dismissed. Only `trace.notes`, the same on every flight, get "Got it" (decision 17).
- Update ROADMAP, VALIDATION and CHANGELOG with each change that affects them. Say plainly what was not compiled or tested.
