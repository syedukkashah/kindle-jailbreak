#!/usr/bin/env bash
# Copy KOReader (kindlepw2, soft-float) to the Kindle.
# Usage (Git Bash, from repo root):  bash tools/ko-copy.sh [--eject]
# Pre-extract first:  unzip -q vendor/koreader-kindlepw2-*.zip -d vendor/stage/koreader
# Merges koreader/ and extensions/koreader/ into E:\ (other extensions are left alone), verifies, optionally ejects.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$REPO/vendor/stage/koreader"
DST="${KINDLE_ROOT:-/e}"

[ -f "$SRC/koreader/koreader.sh" ] && [ -f "$SRC/extensions/koreader/menu.json" ] \
  || { echo "ERROR: staged KOReader missing at $SRC"; exit 1; }

WAIT="${WAIT:-240}"
echo "Waiting up to ${WAIT}s for Kindle storage at $DST ..."
mounted() { [ -d "$DST/documents" ]; }
for i in $(seq 1 $((WAIT*4))); do mounted && break; sleep 0.25; done
mounted || { echo "ERROR: Kindle not mounted at E: after ${WAIT}s"; exit 1; }

stray="$(find "$DST" -maxdepth 1 \( -iname '*.bin' -o -iname 'update.bin.tmp.partial' \) ! -iname 'Update_hotfix_languagebreak-*.bin')"
[ -n "$stray" ] && { echo "STOP: unexpected update files on Kindle root: $stray"; exit 1; }

mkdir -p "$DST/extensions"
cp -rf "$SRC/koreader" "$DST/" || { echo "ERROR: copy of koreader/ failed"; exit 1; }
cp -rf "$SRC/extensions/koreader" "$DST/extensions/" || { echo "ERROR: copy of extensions/koreader/ failed"; exit 1; }
sync

bad=0
for d in koreader extensions/koreader; do
  if diff -rq "$SRC/$d" "$DST/$d" 2>/dev/null | grep -E "^Only in $SRC|differ"; then bad=1; fi
done
[ $bad = 0 ] || { echo "ERROR: verification failed (see above)"; exit 1; }
echo "OK: KOReader copied and verified ($(date +%T)). Extensions now: $(ls "$DST/extensions" | tr '\n' ' ')"

if [ "${1:-}" = "--eject" ]; then
  for try in 1 2 3; do
    powershell.exe -NoProfile -Command '(New-Object -ComObject Shell.Application).Namespace(17).ParseName("E:").InvokeVerb("Eject")'
    for i in $(seq 1 10); do mounted || break; sleep 0.5; done
    mounted || break
  done
  if mounted; then
    echo ">>> NOT EJECTED: eject the Kindle from the taskbar now."
  else
    echo ">>> EJECTED ($(date +%T)). Safe to continue on the Kindle."
  fi
fi
