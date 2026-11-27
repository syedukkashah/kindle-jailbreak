#!/usr/bin/env bash
# Copy the LanguageBreak payload to the Kindle.
# Usage (Git Bash, from repo root):  bash tools/lb-copy.sh [--eject]
# Waits up to $WAIT (default 240) s for the Kindle to mount at E:, copies, verifies, optionally ejects.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$REPO/vendor/stage/lb/LanguageBreak"
DST="${KINDLE_ROOT:-/e}"

[ -f "$SRC/jb" ] || { echo "ERROR: staged payload missing at $SRC"; exit 1; }

WAIT="${WAIT:-240}"
echo "Waiting up to ${WAIT}s for Kindle storage at $DST ..."
# Mounted = root is listable. Do NOT require documents/: right after Resell the volume is freshly wiped and empty.
mounted() { ls -A "$DST" >/dev/null 2>&1; }
for i in $(seq 1 $((WAIT*4))); do mounted && break; sleep 0.25; done
mounted || { echo "ERROR: Kindle not mounted at E: after ${WAIT}s"; exit 1; }

cp -rf "$SRC/." "$DST/" || { echo "ERROR: copy failed"; exit 1; }
sync

if diff -rq "$SRC" "$DST" 2>/dev/null | grep -E "^Only in $SRC|differ"; then
  echo "ERROR: verification failed (see above)"; exit 1
fi
echo "OK: LanguageBreak payload copied and verified ($(date +%T))"

stray="$(find "$DST" -maxdepth 1 \( -iname '*.bin' -o -iname 'update.bin.tmp.partial' \) ! -iname 'Update_hotfix_languagebreak-*.bin')"
[ -n "$stray" ] && echo "WARNING: unexpected update files on Kindle root: $stray"

if [ "${1:-}" = "--eject" ]; then
  # The first Shell eject sometimes doesn't take; retry up to 3 times.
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
