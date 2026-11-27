#!/usr/bin/env bash
# Convert comics/manga with KCC for the Kindle Paperwhite 3 (1072x1448), read in KOReader.
# Usage (Git Bash, from repo root):
#   bash tools/manga.sh [--preset manga|comic|webtoon] [--spreads split|rotate|both] [--push] [--dry-run] INPUT... [-- extra KCC flags]
# INPUT: CBZ/CBR/CB7/ZIP/PDF/EPUB file or an image folder (several allowed).
# Output: media/manga/out/ (gitignored). --push copies the results to the Kindle's books/ (the library home):
#   to E:\ if it is mounted, otherwise over SSH (default host `kindle-ko` = KOReader's sshd on port 2222;
#   set KINDLE_SSH=kindle for USBNetwork's sshd).
# Needs the KCC CLI in vendor/kcc/ (tool_cli_c2e_*_AMD64.exe, see vendor/SOURCES.md), or set KCC=/path/to/kcc-c2e.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${OUT:-$REPO/media/manga/out}"
DST="${KINDLE_ROOT:-/e}"
HOST="${KINDLE_SSH:-kindle-ko}"
MDIR="books"   # ZenOS home folder (KOReader home_dir /mnt/base-us/books = /mnt/us/books)
KCC="${KCC:-$(ls -1 "$REPO"/vendor/kcc/tool_cli_c2e_*_AMD64.exe 2>/dev/null | sort -V | tail -1)}"

preset=manga spreads="" push=0 dry=0 inputs=() extra=()
while [ $# -gt 0 ]; do
  case "$1" in
    --preset) preset="$2"; shift 2 ;;
    --spreads) spreads="$2"; shift 2 ;;
    --push) push=1; shift ;;
    --dry-run) dry=1; shift ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; extra=("$@"); break ;;
    *) inputs+=("$1"); shift ;;
  esac
done
[ ${#inputs[@]} -gt 0 ] || { echo "ERROR: no input given (see --help)"; exit 1; }
[ -n "$KCC" ] && [ -x "$KCC" ] || { echo "ERROR: KCC CLI not found (vendor/kcc/ or \$KCC)"; exit 1; }

# Common: exact device profile, CBZ (KOReader reads it natively, no KindleGen),
# upscale small scans to full resolution, crop margins + page numbers, grayscale (KCC default).
args=(-p KPW34 -f CBZ -u -c 2)
case "$preset" in
  manga)   args+=(-m) ;;             # right-to-left page order, spreads split right page first
  comic)   ;;                        # left-to-right
  webtoon) args=(-p KPW34 -f CBZ -w) ;;
  *) echo "ERROR: unknown preset '$preset' (manga|comic|webtoon)"; exit 1 ;;
esac
case "$spreads" in
  "") ;;                             # KCC default: split double pages
  split) args+=(-r 0) ;;
  rotate) args+=(-r 1) ;;            # keep the spread whole, rotated to landscape
  both) args+=(-r 2) ;;              # rotated spread followed by the split halves
  *) echo "ERROR: unknown --spreads '$spreads' (split|rotate|both)"; exit 1 ;;
esac

mkdir -p "$OUT"
# KCC wants full Windows paths.
winpath() { cygpath -w "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
before="$(mktemp)"; find "$OUT" -mindepth 1 -maxdepth 1 -printf '%f\n' > "$before"
rc=0
for in in "${inputs[@]}"; do
  [ -e "$in" ] || { echo "ERROR: not found: $in"; rc=1; continue; }
  cmd=("$KCC" "${args[@]}" "${extra[@]}" -o "$(cygpath -w "$OUT")" "$(winpath "$in")")
  echo "+ ${cmd[*]}"
  [ $dry -eq 1 ] && continue
  "${cmd[@]}" 2>&1 | tail -15; [ "${PIPESTATUS[0]}" -eq 0 ] || { echo "ERROR: KCC failed on $in"; rc=1; }
done
new="$(find "$OUT" -mindepth 1 -maxdepth 1 -printf '%f\n' | grep -vxF -f "$before")"; rm -f "$before"
[ $dry -eq 1 ] && exit $rc
[ -n "$new" ] || { echo "ERROR: KCC produced no new files in $OUT"; exit 1; }
echo "New in $OUT:"; echo "$new" | sed 's/^/  /'

[ $push -eq 1 ] || exit $rc
if [ -d "$DST/documents" ]; then
  stray="$(find "$DST" -maxdepth 1 \( -iname '*.bin' -o -iname 'update.bin.tmp.partial' \) ! -iname 'Update_hotfix_languagebreak-*.bin')"
  [ -n "$stray" ] && { echo "STOP: unexpected update files on Kindle root: $stray"; exit 1; }
  mkdir -p "$DST/$MDIR"
  while IFS= read -r f; do cp -f "$OUT/$f" "$DST/$MDIR/" && cmp -s "$OUT/$f" "$DST/$MDIR/$f" \
    && echo "pushed (USB): $f" || { echo "ERROR: copy failed: $f"; rc=1; }; done <<< "$new"
  sync
else
  ssh "$HOST" 'ls /mnt/us/*.bin /mnt/us/update.bin.tmp.partial 2>/dev/null | grep -v Update_hotfix_languagebreak' \
    | grep -q . && { echo "STOP: unexpected update files on Kindle root"; exit 1; }
  ssh "$HOST" "mkdir -p '/mnt/us/$MDIR'" >/dev/null || { echo "ERROR: E: not mounted and ssh $HOST failed"; exit 1; }
  while IFS= read -r f; do
    scp -q "$OUT/$f" "$HOST:/mnt/us/$MDIR/" || { echo "ERROR: scp failed: $f"; rc=1; continue; }
    l=$(stat -c %s "$OUT/$f"); r=$(ssh -n "$HOST" "stat -c %s '/mnt/us/$MDIR/$f'" 2>/dev/null | tail -1)
    [ "$l" = "$r" ] && echo "pushed (SSH): $f" || { echo "ERROR: size mismatch: $f ($l vs $r)"; rc=1; }
  done <<< "$new"
fi
exit $rc
