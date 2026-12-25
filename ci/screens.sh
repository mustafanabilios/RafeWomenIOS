#!/usr/bin/env bash
# Rafe screens check. Builds Rafe for the simulator, runs the unit tests,
# opens every screen on an iPhone, an iPhone Duo (closed and open) and an
# iPad, and photographs them. The pictures, the compiler's errors and the
# test results go to ci/out, which the build machine keeps, so they can be
# read without a Mac. Nothing here signs, uploads or releases anything.
#
#   SCREENS   which screens, in order (see RafeRehearsal.Screen)
#   DEVICES   any of: phone duo ipad
set -uo pipefail
cd "$(dirname "$0")/.."

APP_ID=com.mustafanabil.rafe
OUT="$PWD/ci/out"
DERIVED="$PWD/ci/derived"
SCREENS="${SCREENS:-home stage insights macros rhythm you add review water target levels plans resting onboarding season}"
DEVICES="${DEVICES:-phone duo ipad}"
FOLDCTL_COMMIT=be3846f6b7371945c7c3eda973ff02ce330c9032
rm -rf "$OUT" "$DERIVED"; mkdir -p "$OUT"
exec > >(tee "$OUT/log.txt") 2>&1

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

say "Unit tests"
xcodebuild test-without-building \
  -project RafeWomen.xcodeproj -scheme RafeWomen \
  -destination "id=$PHONE" -derivedDataPath "$DERIVED" \
  -only-testing:RafeWomenTests > "$OUT/tests.log" 2>&1
if [ $? -eq 0 ]; then echo "tests ok" >> "$OUT/result.txt"; else
  echo "tests failed" >> "$OUT/result.txt"
  grep -E "✘|failed|error:" "$OUT/tests.log" | sort -u | head -80 | tee "$OUT/failed-tests.txt"
fi
tail -5 "$OUT/tests.log"; gzip -f "$OUT/tests.log"

APP=$(find "$DERIVED/Build/Products" -maxdepth 2 -name "RafeWomen.app" | head -1)
echo "app: $APP"

ready() { # udid
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl ui "$1" appearance light || true
  xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
  xcrun simctl install "$1" "$APP"
}
open_screen() { # udid screen extra-arguments
  local udid=$1 screen=$2; shift 2
  xcrun simctl launch --terminate-running-process "$udid" $APP_ID -rafeRehearsal -rafeScreen "$screen" "$@" > /dev/null || echo "could not launch $screen"
  sleep 6
}
photograph() { # udid name display
  local raw="$OUT/$2.png"
  if [ -n "${3:-}" ]; then
    xcrun simctl io "$1" screenshot --type=png --display="$3" "$raw" > /dev/null 2>&1
  else
    xcrun simctl io "$1" screenshot --type=png "$raw" > /dev/null 2>&1
  fi
  [ -s "$raw" ] && echo "  $2 $(sips -g pixelWidth -g pixelHeight "$raw" | awk '/pixel/{printf "%s ", $2}')" || echo "  $2: no picture"
}

if [[ " $DEVICES " == *" phone "* ]]; then
  say "iPhone"
  ready "$PHONE"
  for s in $SCREENS; do open_screen "$PHONE" "$s"; photograph "$PHONE" "phone-$s"; done
fi
xcrun simctl shutdown "$PHONE" || true

if [[ " $DEVICES " == *" duo "* ]]; then
  say "iPhone Duo"
  DUO=$(make_sim "Rafe Duo" "^iPhone Duo" "$DUO_RUNTIME")
  echo "duo: $DUO"
  ready "$DUO"
  xcrun simctl io "$DUO" enumerate > "$OUT/duo-displays.txt" 2>&1 || true
  # Apple has no command that folds the simulator. This small open-source
  # tool does, at a fixed commit, and it never sees this job's secrets.
  FOLD_DIR=$(mktemp -d)
  clean() { env -i PATH="$PATH" HOME="$FOLD_DIR" TMPDIR="${TMPDIR:-/tmp}" DEVELOPER_DIR="$(xcode-select -p)" "$@"; }
  if clean git clone -q https://github.com/tatsuz0u/foldctl.git "$FOLD_DIR/foldctl" \
     && clean git -C "$FOLD_DIR/foldctl" checkout -q "$FOLDCTL_COMMIT"; then
    fold() { clean "$FOLD_DIR/foldctl/foldctl" "$DUO" --hinge "$1" && sleep 3; }
  else
    fold() { return 1; }
  fi
  if fold closed; then
    for s in $SCREENS; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-closed-$s" 1; done
  else
    echo "the Duo could not be folded; closed pictures skipped" | tee -a "$OUT/result.txt"
  fi
  if fold open; then echo "open"; else echo "pose unknown, photographing as it is"; fi
  for s in $SCREENS; do open_screen "$DUO" "$s"; photograph "$DUO" "duo-open-$s" 3; done
  # Unfolding in the middle of something: the page must stay where it was.
  if fold closed; then
    open_screen "$DUO" review; photograph "$DUO" "duo-fold-1-closed" 1
    clean "$FOLD_DIR/foldctl/foldctl" "$DUO" --hinge open
    for i in 1 2 3; do sleep 0.4; photograph "$DUO" "duo-fold-2-opening-$i" 3; done
    sleep 3; photograph "$DUO" "duo-fold-3-open" 3
  fi
  xcrun simctl shutdown "$DUO" || true
fi

if [[ " $DEVICES " == *" ipad "* ]]; then
  say "iPad"
  IPAD=$(make_sim "Rafe iPad" "^iPad Pro 13" "$RUNTIME")
  echo "ipad: $IPAD"
  ready "$IPAD"
  for s in $SCREENS; do open_screen "$IPAD" "$s"; photograph "$IPAD" "ipad-$s"; done
  for s in home insights you review; do
    open_screen "$IPAD" "$s" -rafeLandscape
    photograph "$IPAD" "ipad-wide-$s"
  done
  xcrun simctl shutdown "$IPAD" || true
fi

say "Done"
ls -la "$OUT" | tail -80
