#!/bin/bash
# Builds and tests on the owner's iMac. Same commands as .github/workflows, keep them alike.
# Usage: Tools/imac.sh check | shots | app-file
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/opt/xcodegen/bin:$PATH"

job=${1:-}
case $job in
  check | shots | app-file) ;;
  *) echo "Usage: Tools/imac.sh check | shots | app-file" >&2; exit 2 ;;
esac

# One job at a time, and the Mac stays awake until it ends.
if [ -z "${IMAC_LOCKED:-}" ]; then
  code=0
  IMAC_LOCKED=1 lockf -s -t 0 /tmp/pilot100i-imac.lock caffeinate -i "$BASH" "Tools/imac.sh" "$job" || code=$?
  [ $code -ne 75 ] || echo "Another job is already running on this Mac." >&2
  exit $code
fi

xcodegen

# macOS mounts the simulator only when asked, which can take a minute. Without it even the app file fails to build.
for try in {1..40}; do
  xcrun simctl list devices available | grep 'iPhone' > /dev/null && break
  [ "$try" -lt 40 ] || { echo "No iPhone simulator is ready. See: xcrun simctl runtime list" >&2; exit 1; }
  sleep 3
done

case $job in
check)
  # Side by side, they do not depend on each other.
  failed=0
  swift test --package-path Core > /tmp/pilot100i-core.log 2>&1 &
  core=$!
  xcodebuild build -project Pilot100i.xcodeproj -scheme Pilot100i -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO || failed=1
  wait $core || failed=1
  cat /tmp/pilot100i-core.log
  [ $failed -eq 0 ] && echo "CHECK PASSED" || echo "CHECK FAILED" >&2
  exit $failed
  ;;

shots)
  mkdir -p /tmp/shots
  rm -f /tmp/shots/*.png /tmp/shots/log*.txt
  udid=$(xcrun simctl list devices available | grep -m1 'iPhone' | grep -oE '[0-9A-F-]{36}')
  xcrun simctl bootstatus "$udid" -b
  tests=Pilot100iUITests/WalkthroughTests
  failed=0
  part() {
    local name=$1; shift
    # GitHub gives every part a new Mac. Here a fresh app does the same.
    xcrun simctl uninstall "$udid" com.example.pilot100i.Pilot100i
    # Rarely the app does not come to rest and every step waits a minute. Then this records once what the app was doing.
    (until grep -qs 'animations complete notification not received' "/tmp/shots/log-full-$name.txt"; do sleep 5; done
      sample "$(pgrep -n -f 'Pilot100i.app/Pilot100i$')" 5 -file "/tmp/shots/log-stall-$name.txt") > /dev/null 2>&1 &
    local watcher=$!
    xcodebuild test -project Pilot100i.xcodeproj -scheme Pilot100i "$@" -destination "id=$udid" -test-timeouts-enabled YES -maximum-test-execution-time-allowance 1500 -default-test-execution-time-allowance 1500 CODE_SIGN_IDENTITY=- 2>&1 | tee "/tmp/shots/log-full-$name.txt" || failed=1
    kill $watcher 2> /dev/null || true
    grep -E 'error:|warning:|Test Case|AUDIT|\*\*' "/tmp/shots/log-full-$name.txt" | sort -u > "/tmp/shots/log-$name.txt" || true
  }
  # The order of shots.yml. A failed part does not stop the next one.
  part flights "-only-testing:$tests/testAFlightOutlook"
  # Without testXWidget: adding any widget crashes the simulator's own Home Screen on this Mac (SBHRippleSimulation). GitHub still runs it.
  part lesson "-only-testing:$tests/testBLessonBrief"
  part calculators "-skip-testing:$tests/testAFlightOutlook" "-skip-testing:$tests/testBLessonBrief" "-skip-testing:$tests/testXWidget"
  echo "Pictures and logs: /tmp/shots"
  echo "NOT TESTED HERE: the widget (testXWidget). Check it on GitHub or the real iPhone."
  exit $failed
  ;;

app-file)
  build=/tmp/pilot100i-build
  out=/tmp/pilot100i-app-file
  rm -rf "$out"
  mkdir -p "$out/Payload"
  xcodebuild build -project Pilot100i.xcodeproj -scheme Pilot100i -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$build" CODE_SIGNING_ALLOWED=NO
  cp -R "$build/Build/Products/Release-iphoneos/Pilot100i.app" "$out/Payload/"
  # AltStore only gives the app and its widget their shared place when the file asks for it.
  for item in "$out/Payload/Pilot100i.app/PlugIns/Pilot100iWidget.appex" "$out/Payload/Pilot100i.app"; do
    codesign -f -s - --entitlements Support/Shared.entitlements "$item"
    codesign -d --entitlements - --xml "$item" | grep -q group.com.example.pilot100i
  done
  plutil -p "$out/Payload/Pilot100i.app/Info.plist" | grep -E 'MinimumOSVersion|CFBundleIdentifier|CFBundleShortVersionString'
  (cd "$out" && zip -qr Pilot100i.ipa Payload && rm -r Payload)
  echo "App file: $out/Pilot100i.ipa"
  ;;
esac
