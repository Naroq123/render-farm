#!/usr/bin/env bash
# Local-only segment runner. Use with a trusted project outside this repository.
# Usage: bash local-render.sh PRIVATE_PROJECT OUTPUT_DIRECTORY [SEGMENT_COUNT]
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
project=$(realpath -e "${1:?provide private project directory}")
out=$(realpath -m "${2:?provide output directory}")
count=${3:-20}
[[ $count =~ ^[1-9][0-9]?$ ]] || exit 2
for path in "$project" "$out"; do
  case "$path/" in "$root/"*) echo "Keep files outside the public checkout." >&2; exit 2;; esac
done
cd "$project"
for file in render.sh assemble.sh audio.sh; do test -f "$file"; done
mkdir -p "$out" .local-state
exec 9>.local-state/lock
flock -n 9 || { echo "Already active"; exit 3; }
state=.local-state
log=$state/progress
note() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$log"; }
trap 'note "Interrupted or failed at line $LINENO"' ERR
note "Start"
for ((i=0;i<count;i++)); do
  printf -v part "part-%02d" "$i"
  if [[ ! -f $state/$part.ok || ! -s $part.mp4 ]]; then
    note "Rendering $part"
    bash render.sh "$i"
    test -s "$part.mp4"
    touch "$state/$part.ok"
  fi
  note "Ready $part"
done
note "Mixing"
bash audio.sh
note "Joining"
bash assemble.sh
result=${RESULT_FILE:-film.mp4}
test -s "$result"
ln "$result" "$out/.render-in-progress" 2>/dev/null || cp "$result" "$out/.render-in-progress"
mv -n "$out/.render-in-progress" "$out/$(basename "$result")"
test ! -e "$out/.render-in-progress"
note "Complete"
