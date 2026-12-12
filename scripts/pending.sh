#!/bin/bash
# The rollback marker: the arrangement to go back to while a display change
# waits for Keep. Each command exits 0 only when it did what it says, so the
# panel applies nothing until the marker is on disk and the service removes
# it only after the old arrangement is back and saved.
#
#   pending.sh save JSON   write JSON to the marker, atomically, only if there
#                          is none: exits 3 and leaves it as it is otherwise,
#                          so a known-good layout is never replaced by a newer
#                          unconfirmed one
#   pending.sh read        print the marker (nothing when there is none)
#   pending.sh clear       remove the marker
#   pending.sh discard     set an unusable marker aside as pending.json.bad
set -euo pipefail

dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-layout"
file="$dir/pending.json"

case "${1:-}" in
  save)
    [ -n "${2:-}" ] || exit 2
    mkdir -p "$dir"
    tmp=$(mktemp "$dir/.pending.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    printf '%s' "$2" > "$tmp"
    sync "$tmp" 2>/dev/null || true
    # A hard link fails, atomically, when the marker already exists.
    if ! ln "$tmp" "$file" 2>/dev/null; then
      [ -e "$file" ] && exit 3
      exit 1
    fi
    sync "$dir" 2>/dev/null || true
    [ "$(cat "$file")" = "$2" ]
    ;;
  read)
    if [ -e "$file" ]; then cat "$file"; fi
    ;;
  clear)
    rm -f "$file"
    [ ! -e "$file" ]
    ;;
  discard)
    if [ -e "$file" ]; then mv -f "$file" "$file.bad"; fi
    ;;
  *)
    exit 2
    ;;
esac
