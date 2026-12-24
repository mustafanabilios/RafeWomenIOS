#!/usr/bin/env bash
# Puts ci/out on the branch "ci/screens": one commit, replaced every run, no
# app code in it. Uses the same write key as the daily numbers.
set -uo pipefail
cd "$(dirname "$0")/.."
[ -d ci/out ] || { echo "nothing to keep"; exit 0; }
if [ -z "${GH_DEPLOY_KEY_B64:-}" ]; then echo "GH_DEPLOY_KEY_B64 is not set; the results stay in this build's artifacts"; exit 0; fi

BOX=$(mktemp -d); KEYDIR=$(mktemp -d)
trap 'rm -rf "$KEYDIR" "$BOX"' EXIT
cp -R ci/out/. "$BOX/"
# The Duo and iPad pictures stay full size (the store pictures are made from
# them, release/store-shots); the iPhone ones only need to be readable.
( cd "$BOX" && for f in *.png; do
    [ -e "$f" ] || continue
    case "$f" in phone-*) limit=1500 ;; *) limit=2853 ;; esac
    sips -Z $limit -s format jpeg -s formatOptions 88 "$f" --out "${f%.png}.jpg" > /dev/null 2>&1 && rm -f "$f"
  done )
echo "$GH_DEPLOY_KEY_B64" | base64 --decode > "$KEYDIR/key"; chmod 600 "$KEYDIR/key"
export GIT_SSH_COMMAND="ssh -i $KEYDIR/key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
cd "$BOX"
git init -q -b ci/screens
git config user.name "Rafe Check"; git config user.email "check@rafe.invalid"
git add -A
git commit -q -m "screens $(date -u '+%F %H:%M') [skip ci]"
git push -q --force git@github.com:mustafanabilios/RafeWomenIOS.git ci/screens && echo "results are on ci/screens"
