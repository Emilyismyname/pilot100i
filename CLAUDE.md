# Pilot 100i performance app

Native iPhone and iPad planning aid for flight training at OU in the Piper Pilot 100i (PA-28-181, POH VB-2960). Accuracy and traceability beat speed.

Starting a new session: read `Documentation/PROJECT_STATUS.md` first.

## Commands
- **On the owner's iMac, use `Tools/imac.sh` first and GitHub second** (decision 61): `check` (core tests and app build, 2 minutes), `app-file` (unsigned .ipa in `/tmp/pilot100i-app-file`, 2 minutes), `shots` (screen test, pictures in `/tmp/shots`, about 32 minutes, one run at a time). `testXWidget` cannot pass there, see `Documentation/PROJECT_STATUS.md`.
- Core tests: `swift test --package-path Core`. **Blocked on the owner's PC**: Smart App Control refuses the unsigned Swift toolchain. Do not work around it. Use the iMac or CI.
- Maths check without Swift: `python Tools/check_maths.py`
- Distance graphs: `python -X utf8 Tools/digitize_charts.py <POH pdf> <empty work folder>` rewrites `distanceCharts` in the dataset (about a minute, Windows). Then run `check_maths.py`.
- Transcription check: `python Tools/check_cruise_tables.py <POH pdf>`
- App pictures on GitHub: first check with `gh run list --branch shots` that no other session's run is going, then `git push -f origin <branch>:shots`, then fetch branch `screenshots` (pictures and `log.txt`, about 5 minutes). Look at the pictures, a pass is not enough.
- App file for a real iPhone (unsigned) on GitHub: `git push -f origin main:build-app`, then fetch branch `app-file` (about 3 minutes).
- App (macOS only): `xcodegen`, then build scheme `Pilot100i`. The iMac has Xcode 26.3 since 2026-12-29. CI (`.github/workflows/ci.yml`) is the backup.
- On Windows the project path can hit the 260-character limit. Keep file names short.

## Rules that must not be broken
- Never invent, estimate or borrow aircraft data. Missing data throws `PerformanceError`, it never yields a number.
- Never extrapolate or clamp. The POH forbids extrapolation (page 5-1). One exception, approved by the owner (decision 15): takeoff and landing below sea level pressure altitude, over 15 kt headwind or under 2,000 lb use the graph's edge, always with the label. A landing proven to be below the bottom of its graph shows that bottom value, also with the label (decision 16). A takeoff or landing below the lowest printed line shows the most it can be, as "or less" (decisions 52 and 58). Colder than the graph uses its coldest temperature, always with the label (decision 58).
- Every POH number lives in `Core/Sources/Resources/*.json` with figure, page and PDF page. None in Swift code.
- `verification` stays `unverified` until a person other than the transcriber has checked the dataset and it is recorded in `Documentation/VALIDATION_REPORT.md`.
- Expected test values come from the POH or another authority, never from running the code.
- This POH has no baggage station, no slope, grass, wet or contamination corrections, and no weight correction for climb or cruise. Do not add any.
- OU's rules live in `Core/Sources/Resources/ou-policy.json` with document, item and page. Never invent, soften or guess one. A row of the FRAT with no box for a value gets no suggestion.
- In the Flight Outlook missing or old data is never favorable, a known violation is never averaged away, and nothing says "go". App-own cautions are labelled as such.
- 17 kt crosswind is demonstrated, not a limit in the POH. OU makes it one (decision 38). Green never means a flight is safe.
- Do not commit the POH, the OU documents or images of their pages (copyright). The same goes for any syllabus, its text included, also in tests and pictures (decision 59). Local copies go in `References/`, which Git ignores.

## Layout
- `Core/`: Swift package `PerformanceCore`. All maths, data, state and saving. No UI imports.
- `App/`: SwiftUI. Thin: no calculations beyond display formatting.
- `Documentation/`: requirements, architecture, roadmap, data inventory, validation, decisions.

## Conventions
- Units are in names: `Ft`, `Lb`, `In`, `Kt`, `C`, `Gal`, `InHg`, `Deg`. Full precision inside, rounding only for display.
- New stored fields in `AppState` and what it contains must be optional or have a custom decoder. Otherwise an app update cannot read the pilot's saved aircraft.
- Nil means "not entered" and is never treated as zero.
- `trace.warnings` are about the current flight and can never be dismissed. Only `trace.notes`, the same on every flight, get "Got it" (decision 17).
- Update PROJECT_STATUS, IMPLEMENTATION_PLAN, TASK_BACKLOG, VALIDATION_REPORT and CHANGELOG with each change that affects them. Say plainly what was not compiled or tested.
