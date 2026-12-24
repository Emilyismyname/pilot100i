# Pilot 100i

iPhone performance and flight planning aid for the Piper Pilot 100i (PA-28-181, POH VB-2960 Rev. 1).

**Under development. Not validated for operational use.** It does not replace the approved POH, the aircraft's weight and balance record, weather, NOTAMs, regulations, school procedures or pilot judgment.

## Status
See [IMPLEMENTATION_PLAN](Documentation/IMPLEMENTATION_PLAN.md) for features and [VALIDATION_REPORT](Documentation/VALIDATION_REPORT.md) for what has really been tested.

## Test the core (Windows, macOS or Linux)
Needs Swift 6. On Windows, Smart App Control must allow the unsigned Swift toolchain (it blocks it on the owner's PC), and you also need Visual Studio Build Tools with the C++ tools and a Windows 11 SDK.

    swift test --package-path Core
    python Tools/check_maths.py

If Windows reports missing or overlong paths, add `--scratch-path C:\some\short\folder`.

## Build the app (macOS with Xcode 16 or later)

    brew install xcodegen
    xcodegen
    open Pilot100i.xcodeproj

Without a Mac, push to GitHub: the CI workflow tests the core and builds the app on a cloud Mac.
To install on an iPhone, see [INSTALL](Documentation/INSTALL.md).

## The POH
Not included, it is Piper's copyright. The dataset records the SHA-256 of the copy that was used.
