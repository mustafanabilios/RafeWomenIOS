#!/usr/bin/env bash
# Rafe screens check. Builds Rafe for the simulator, runs the unit tests,
# opens every screen on an iPhone, an iPhone Duo (closed and open) and an
# iPad, and photographs them. The pictures, the compiler's errors and the
# test results go to ci/out, which the build machine keeps, so they can be
# read without a Mac. Nothing here signs, uploads or releases anything.
#
#   SCREENS   which screens, in order (see RafeRehearsal.Screen)
#   DEVICES   any of: duo (the open iPhone Duo) closed (the closed one) ipad phone
#             or sheets: only how wide sheets open on the open Duo
#             or tests: no screens at all, only the unit tests
#   TESTS     yes or no: run the unit tests too
#
# On GitHub each device is a job of its own.
set -uo pipefail
cd "$(dirname "$0")/.."

APP_ID=com.mustafanabil.rafe
OUT="$PWD/ci/out"
DERIVED="$PWD/ci/derived"
# The Insights deck draws the most and is what a small machine chokes on, so it
# comes last.
SCREENS="${SCREENS:-home stage water history target add typing photo scanned unknownCode labelAim labelRead packWords review adjust rough saving you logWeight levels plans resting onboarding season aboutYou naming yourDays yourTarget planSeed planReveal insights garden macros weight rhythm}"
DEVICES="${DEVICES:-duo closed ipad phone}"
TESTS="${TESTS:-yes}"
SET="$(echo "$DEVICES" | tr ' ' '-')"
FOLDCTL_COMMIT=be3846f6b7371945c7c3eda973ff02ce330c9032
rm -rf "$OUT" "$DERIVED"; mkdir -p "$OUT"
exec > >(tee "$OUT/log-$SET.txt") 2>&1

say() { echo; echo "=== $* ($(date +%H:%M:%S))"; }
errors() {
  grep -hE "error: |Fatal error|Stack dump" "$1" | sort -u | head -120 > "$OUT/errors.txt" || true
  echo "---------------- errors"; cat "$OUT/errors.txt"; echo "----------------"
}

say "Tools"
xcodebuild -version | tee "$OUT/xcode.txt"
git log -1 --format='%H %s' | tee "$OUT/commit.txt"

say "Rules"
./ci/rules.sh | tee "$OUT/rules.txt"

say "Simulators"
xcrun simctl list devicetypes | grep -E "Duo|iPhone 17|iPad Pro 13|iPad Pro 11" || true
xcrun simctl list runtimes available | tee "$OUT/runtimes.txt"
runtimes() { xcrun simctl list runtimes available | grep -E "^iOS" | grep -oE "com\.apple\.CoreSimulator\.SimRuntime\.[A-Za-z0-9.-]+"; }
# The runtime that belongs to this Xcode, not a newer one that is also there.
WANT="iOS-$(xcrun --sdk iphonesimulator --show-sdk-version | tr . -)"
RUNTIME=$(runtimes | grep "$WANT" | grep -v iPhone | tail -1)
RUNTIME=${RUNTIME:-$(runtimes | grep -v iPhone | tail -1)}
# The Duo comes with a runtime of its own on some machines.
DUO_RUNTIME=$(runtimes | grep "$WANT" | grep iPhone | tail -1); DUO_RUNTIME=${DUO_RUNTIME:-$RUNTIME}
echo "runtime: $RUNTIME, duo: $DUO_RUNTIME"
type_of() { xcrun simctl list devicetypes | grep -E "$1" | head -1 | grep -oE "com\.apple\.CoreSimulator\.SimDeviceType\.[A-Za-z0-9.-]+"; }
# A device of our own, or the one the image already has.
make_sim() { # name type-pattern runtime
  local made
  made=$(xcrun simctl create "$1" "$(type_of "$2")" "$3" 2>/dev/null | tail -1)
  if [ -z "$made" ]; then
    # The image's own, on the runtime of this Xcode when it can be told.
    made=$(xcrun simctl list devices available | sed 's/^ *//' | grep -E "$2" | tail -1 | grep -oE "[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}")
  fi
  echo "$made"
}
PHONE=$(make_sim "Rafe iPhone" "^iPhone 17( Pro)? \(" "$RUNTIME")
echo "phone: $PHONE"
# Nothing on a simulator may hold the whole check up. macOS has no timeout.
# (simctl itself, not xcrun: stopping xcrun would leave simctl hanging on.)
limit() { perl -e 'alarm shift; exec @ARGV or die' "$@"; }
SIMCTL="$(xcrun -f simctl)"
# The picture reader's second pair of eyes, fetched while Rafe is built.
(HOMEBREW_NO_AUTO_UPDATE=1 limit 600 brew install tesseract > /dev/null 2>&1 &)
DUO=""; IPAD=""
if [[ " $DEVICES " == *" duo "* || " $DEVICES " == *" closed "* || " $DEVICES " == *" sheets "* ]]; then DUO=$(make_sim "Rafe Duo" "^iPhone Duo" "$DUO_RUNTIME"); echo "duo: $DUO"; fi
if [[ " $DEVICES " == *" ipad "* ]]; then IPAD=$(make_sim "Rafe iPad" "^iPad Pro 13" "$RUNTIME"); echo "ipad: $IPAD"; fi

say "Build"
xcodebuild build-for-testing \
  -project RafeWomen.xcodeproj -scheme RafeWomen -configuration Debug \
  -destination "id=$PHONE" -derivedDataPath "$DERIVED" \
  -IDEBuildingContinueBuildingAfterErrors=YES \
  ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO -quiet > "$OUT/build.log" 2>&1
BUILD=$?
if [ $BUILD -ne 0 ]; then
  errors "$OUT/build.log"
  gzip -f "$OUT/build.log"
  echo "build failed" > "$OUT/result.txt"
  exit 1
fi
grep -hE "warning: .*(RafeWomen/|deprecated)" "$OUT/build.log" | sort -u | head -60 > "$OUT/warnings.txt" || true
gzip -f "$OUT/build.log"
echo "build ok" > "$OUT/result.txt"

# Early evening wherever the machine is, so a day with two meals in it looks
# like one.
HOURS=$((20 - 10#$(date -u +%H))); [ $HOURS -gt 14 ] && HOURS=$((HOURS - 24))
if [ $HOURS -ge 0 ]; then export SIMCTL_CHILD_TZ="Etc/GMT-$HOURS"; else export SIMCTL_CHILD_TZ="Etc/GMT+$((-HOURS))"; fi

APP=$(find "$DERIVED/Build/Products" -maxdepth 2 -name "RafeWomen.app" | head -1)
echo "app: $APP"
LOOK="$DERIVED/look"
xcrun --sdk macosx swiftc -O ci/look.swift -o "$LOOK" 2>&1 | grep -E "error" | head -20
SEEN_CRASHES="$DERIVED/crashes.txt"

if [ "$TESTS" = yes ]; then
say "Unit tests"
# Before the screens: they are quick, and a slow machine that runs out of time
# must not take them with it.
xcrun simctl boot "$PHONE" 2>/dev/null || true
xcrun simctl uninstall "$PHONE" $APP_ID || true
TESTED=0
# On their own they run three times: a test that passes only sometimes shows.
for ROUND in $(seq 1 "$([ "$DEVICES" = tests ] && echo 3 || echo 1)"); do
  limit 1200 xcodebuild test-without-building \
    -project RafeWomen.xcodeproj -scheme RafeWomen \
    -destination "id=$PHONE" -derivedDataPath "$DERIVED" \
    -only-testing:RafeWomenTests > "$OUT/tests.log" 2>&1
  TESTED=$?
  echo "round $ROUND: exit $TESTED, $(grep -E "Test run with" "$OUT/tests.log" | tail -1)"
  { [ $TESTED -eq 0 ] && grep -qE "Test run with [0-9]+ tests.* passed" "$OUT/tests.log"; } || break
done
# The exit code alone is no proof: a run that was cut off on 31 Dec 2026 gave 0.
if [ $TESTED -eq 0 ] && grep -qE "Test run with [0-9]+ tests.* passed" "$OUT/tests.log"; then echo "tests ok" >> "$OUT/result.txt"; else
  echo "tests failed" >> "$OUT/result.txt"
  # When the app under test stops, Xcode starts it again and counts only what was
  # left: say where it stopped, and how many tests each part saw.
  grep -nE "Restarting after|unexpected exit|Fatal error|crash|hung|lost connection|Test run (started|with)|Testing (started|failed)" "$OUT/tests.log" | cut -c1-300 | head -30
  STOP=$(grep -nE "Restarting after|unexpected exit|Fatal error" "$OUT/tests.log" | head -1 | cut -d: -f1)
  [ -n "$STOP" ] && { echo "the last words before it stopped:"; sed -n "$((STOP > 25 ? STOP - 25 : 1)),${STOP}p" "$OUT/tests.log" | cut -c1-300; }
  grep -E "✘|↳|error:" "$OUT/tests.log" | grep -v CloudKit | awk '!seen[$0]++' | cut -c1-400 | head -80 | tee "$OUT/failed-tests.txt"
fi
grep -E "Test run with" "$OUT/tests.log" | tail -1; gzip -f "$OUT/tests.log"
xcrun simctl uninstall "$PHONE" $APP_ID || true
fi

ready() { # udid
  xcrun simctl boot "$1" 2>/dev/null || true
  limit 900 "$SIMCTL" bootstatus "$1" -b > /dev/null || echo "slow to start: $1"
  dress "$1"
  limit 300 "$SIMCTL" install "$1" "$APP" || echo "could not install on $1"
  # The very first opening is slow and says nothing about any screen.
  limit 120 "$SIMCTL" launch "$1" $APP_ID -rafeRehearsal -rafeScreen home > /dev/null || true
  local try; for try in $(seq 1 60); do [ -s "$(note_of "$1")" ] && break; sleep 2; done
  dress "$1"   # again: right after its first start it sometimes doesn't take
  echo "ready $(date +%H:%M:%S)"
}
# Rafe writes this file once the asked screen is open (RafeRehearsal.note).
note_of() { echo "$(limit 60 "$SIMCTL" get_app_container "$1" $APP_ID data 2>/dev/null)/Documents/rehearsal.txt"; }
dress() { # udid
  limit 60 "$SIMCTL" ui "$1" appearance light || true
  limit 60 "$SIMCTL" status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
}
# The simulator's own system falls over now and then on these small machines,
# and a Duo comes back from that closed. Start it again as it was.
POSE=""   # how the Duo is held: open or closed, and which way up
ROOM=""   # the window Rafe must measure in that pose
TURNED=""  # an iPad on its side
RESTARTS=0
restart() { # udid
  RESTARTS=$((RESTARTS + 1)); [ $RESTARTS -gt 6 ] && return 1
  echo "  the simulator fell over; starting it again ($(date +%H:%M:%S))"
  limit 120 "$SIMCTL" shutdown "$1" || true
  xcrun simctl boot "$1" 2>/dev/null || true
  limit 600 "$SIMCTL" bootstatus "$1" -b > /dev/null || true
  dress "$1"
  [ -n "$POSE" ] && fold $POSE
  [ -n "$TURNED" ] && turn "$1"
  return 0
}
# A simulator's apps are ordinary processes here. Stopping one directly is
# instant; asking the simulator to do it can hang for minutes when a heavy
# screen keeps this small machine busy.
close_app() { pkill -9 -f "RafeWomen.app/RafeWomen" 2>/dev/null; sleep 2; }
start_app() { limit 120 "$SIMCTL" launch "$1" $APP_ID -rafeRehearsal -rafeScreen "$2" > /dev/null 2>&1; }
# No command turns a simulator, so a one-line UI test does.
turn() { # udid
  limit 600 xcodebuild test-without-building \
    -project RafeWomen.xcodeproj -scheme RafeWomen \
    -destination "id=$1" -derivedDataPath "$DERIVED" \
    -only-testing:RafeWomenUITests/RafeTurn > "$OUT/turn.log" 2>&1
}
open_screen() { # udid screen
  local udid=$1 screen=$2 note try wait
  for try in 1 2 3; do
    note=$(note_of "$udid"); rm -f "$note"
    close_app
    if start_app "$udid" "$screen" || { sleep 8; start_app "$udid" "$screen"; }; then
      for wait in $(seq 1 120); do [ -s "$note" ] && break; sleep 2; done
      # Settled, and in the pose it was put in.
      [ -s "$note" ] && { [ -z "$ROOM" ] || grep -q "window $ROOM" "$note"; } && break
    fi
    [ $try -lt 3 ] && { restart "$udid" || break; }
  done
  if [ -s "$note" ]; then echo "  $(cat "$note")"; else echo "  $screen: never said it was ready"; fi
  ./ci/crash.py "$SEEN_CRASHES"
}
photograph() { # udid name display
  local raw="$OUT/$2.png" try
  for try in 1 2 3; do
    if [ -n "${3:-}" ]; then
      limit 60 "$SIMCTL" io "$1" screenshot --type=png --display="$3" "$raw" > /dev/null 2>&1
    else
      limit 60 "$SIMCTL" io "$1" screenshot --type=png "$raw" > /dev/null 2>&1
    fi
    # A missing or empty picture is worth another try.
    if [ -s "$raw" ] && ! { [ -x "$LOOK" ] && "$LOOK" --plain "$raw"; }; then break; fi
    sleep 4
  done
  [ -s "$raw" ] && echo "  $2 $(sips -g pixelWidth -g pixelHeight "$raw" | awk '/pixel/{printf "%s ", $2}') $(stat -f %z "$raw") bytes" || echo "  $2: no picture"
  # Read it now, so what was seen is in the log even if time runs out.
  close_app
  [ -s "$raw" ] && [ -x "$LOOK" ] && "$LOOK" "$raw" 2> /dev/null | tee -a "$OUT/pictures-$SET.txt"
}
snap() { # udid name display: only the picture, with the app left running
  limit 60 "$SIMCTL" io "$1" screenshot --type=png --display="$3" "$OUT/$2.png" > /dev/null 2>&1
}

if [ -n "$DUO" ]; then
  say "iPhone Duo"
  ready "$DUO"
  xcrun simctl io "$DUO" enumerate > "$OUT/duo-displays.txt" 2>&1 || true
  # Apple has no command that folds the simulator. This small open-source
  # tool does, at a fixed commit, and it never sees this job's secrets.
  FOLD_DIR=$(mktemp -d)
  clean() { env -i PATH="$PATH" HOME="$FOLD_DIR" TMPDIR="${TMPDIR:-/tmp}" DEVELOPER_DIR="$(xcode-select -p)" "$@"; }
  if clean git clone -q https://github.com/tatsuz0u/foldctl.git "$FOLD_DIR/foldctl" \
     && clean git -C "$FOLD_DIR/foldctl" checkout -q "$FOLDCTL_COMMIT"; then
    # Its first use compiles it, which takes minutes.
    limit 900 env -i PATH="$PATH" HOME="$FOLD_DIR" TMPDIR="${TMPDIR:-/tmp}" DEVELOPER_DIR="$(xcode-select -p)" "$FOLD_DIR/foldctl/foldctl" --help > /dev/null 2>&1
    echo "foldctl ready $(date +%H:%M:%S)"
    fold() { limit 90 env -i PATH="$PATH" HOME="$FOLD_DIR" TMPDIR="${TMPDIR:-/tmp}" DEVELOPER_DIR="$(xcode-select -p)" "$FOLD_DIR/foldctl/foldctl" "$DUO" --hinge "$1" --orientation "${2:-portrait}" && sleep 3; }
  else
    fold() { return 1; }
  fi
  if [[ " $DEVICES " == *" sheets "* ]]; then
    # The plans page opens too wide the very first time after installing
    # (653 points, and Rafe brings it back to 459). "asked again 1 times" in
    # the first line is that repair at work; TOO WIDE anywhere is a fault.
    POSE=open; ROOM=951x669
    fold open || restart "$DUO"
    again() { echo "-- $1"; shift; for s in "$@"; do open_screen "$DUO" "$s"; close_app; done; }
    again "first ever" plans plans
    again "after saving a meal" saving plans plans
    restart "$DUO"; again "first after a restart" plans plans
    restart "$DUO"; again "after a restart and a saved meal" saving plans plans
    restart "$DUO"; again "after a restart and Levels" levels plans plans
    restart "$DUO"; again "every other sheet, first after a restart" target add review logWeight
    open_screen "$DUO" plans; photograph "$DUO" "duo-open-plans" 3
    RESTARTS=0
  fi
  if [[ " $DEVICES " == *" duo "* ]]; then
    POSE=open; ROOM=951x669
    fold open || restart "$DUO"
    for s in $SCREENS; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-open-$s" 3; done
    # Sheets once opened wider than their page. No pictures: the note says
    # how wide each one really came out, and whether it had to be told twice.
    echo "sheets again:"
    for s in plans target plans add plans logWeight plans review plans plans; do open_screen "$DUO" "$s"; close_app; done
    limit 60 "$SIMCTL" ui "$DUO" appearance dark
    for s in home add season you; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-dark-$s" 3; done
    limit 60 "$SIMCTL" ui "$DUO" appearance light
    # Turned upright, the open screen is one tall page.
    POSE="open landscape-left"; ROOM=669x951
    if fold $POSE; then
      for s in home add review you season yourDays insights; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-upright-$s" 3; done
    else echo "could not turn the Duo upright"; fi
  fi
  POSE=closed; ROOM=466x678
  if [[ " $DEVICES " != *" closed "* ]]; then :
  elif fold closed || { restart "$DUO"; fold closed; }; then
    for s in $SCREENS; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-closed-$s" 1; done
    # Unfolding in the middle of something: the page must stay where it was.
    open_screen "$DUO" review; snap "$DUO" "duo-fold-1-closed" 1
    POSE=open; ROOM=""
    clean "$FOLD_DIR/foldctl/foldctl" "$DUO" --hinge open
    for i in 1 2 3; do sleep 0.4; snap "$DUO" "duo-fold-2-opening-$i" 3; done
    sleep 3; photograph "$DUO" "duo-fold-3-open" 3
  else
    echo "the Duo could not be folded; closed pictures skipped" | tee -a "$OUT/result.txt"
  fi
  xcrun simctl shutdown "$DUO" || true
  POSE=""; ROOM=""
fi

if [ -n "$IPAD" ]; then
  say "iPad"
  ready "$IPAD"
  for s in $SCREENS; do open_screen "$IPAD" "$s"; photograph "$IPAD" "ipad-$s"; done
  if turn "$IPAD"; then echo "on its side"; TURNED=yes; ROOM=1376x1032
  else echo "could not turn the iPad"; grep -E "error|failed" "$OUT/turn.log" | head -5; fi
  gzip -f "$OUT/turn.log"
  for s in home stage insights macros you add review water plans onboarding season; do
    open_screen "$IPAD" "$s"; photograph "$IPAD" "ipad-wide-$s"
  done
  xcrun simctl shutdown "$IPAD" || true
  ROOM=""
fi

if [[ " $DEVICES " == *" phone "* ]]; then
  say "iPhone"
  ready "$PHONE"
  for s in $SCREENS; do open_screen "$PHONE" "$s"; photograph "$PHONE" "phone-$s"; done
  # The smallest iPhone this Xcode still has.
  SMALL=$(make_sim "Rafe small iPhone" "^iPhone (SE \(3rd|1[23] mini)" "$RUNTIME")
  if [ -n "$SMALL" ]; then
    xcrun simctl shutdown "$PHONE" || true
    ready "$SMALL"
    for s in home add typing photo scanned unknownCode labelAim labelRead packWords review adjust rough target logWeight onboarding season aboutYou yourDays yourTarget planSeed planReveal; do
      open_screen "$SMALL" "$s"; photograph "$SMALL" "small-$s"
    done
    xcrun simctl shutdown "$SMALL" || true
  else echo "this Xcode has no small iPhone"; fi
fi

say "Done"
# Written only when the end was reached; the verdict asks for it.
echo "finished" >> "$OUT/result.txt"
ls -la "$OUT" | grep -v "png$" | tail -40
mv "$OUT/result.txt" "$OUT/result-$SET.txt"
