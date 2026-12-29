#!/usr/bin/env bash
# The few rules that keep Rafe right on every screen (AGENTS.md). Quick, no
# Mac needed:  ./ci/rules.sh
set -u
cd "$(dirname "$0")/../RafeWomen"
bad=0
rule() { # message, pattern, files to leave out
  local hits
  hits=$(grep -rnE "$2" --include='*.swift' . | grep -vE "$3" | grep -vE '^[^:]+:[0-9]+: *//')
  if [ -n "$hits" ]; then echo "✗ $1"; echo "$hits" | sed 's/^/    /'; bad=1; fi
}
rule "Open sheets with .rafePageSheet or .rafeSheet, never .sheet" \
     '\.sheet\((isPresented|item):' 'Stage/RafeStageSystem\.swift'
rule "Ask rafeStage for the room, never the screen or the device" \
     'UIScreen\.main|\.screen\.bounds|userInterfaceIdiom|UIDevice\.current\.orientation|horizontalSizeClass' \
     'Meals/KeyboardKit\.swift|Onboarding/WelcomeFirstPage\.swift'
rule "New system calls (iOS 27 and later) belong in RafeStageSystem.swift" \
     'iOS 2[7-9]|presentationPlacement|reservedRegions|onHingeChange|ArrangementView' 'Stage/RafeStageSystem\.swift'
rule "A half sheet is .rafeHalfSheet(), because .medium is too short on a closed Duo" \
     'presentationDetents\(.*\.medium' 'Stage/RafeStage\.swift'
rule "A camera follows RafeCameraRotation, never a fixed angle" \
     'videoRotationAngle = [0-9]' 'none'
rule "Pages that fill the width use RafeBookSpread, not HStacks of their own" \
     'firstPageWidth\(' 'Stage/|InsightsDeck/InsightsDeckView\.swift|OnboardingV2/OnboardingV2Container\.swift|Services/Rehearsal/'
if grep -q "GEMINI_API_KEY" RafeWomen/ENCRYPTED_KEYS.plist; then
  echo "✗ The Gemini key is in the repo. It belongs in the build service's secrets (release/gemini_key.py)"; bad=1
fi
if [ $bad = 0 ]; then echo "✓ rules kept"; fi
exit $bad
