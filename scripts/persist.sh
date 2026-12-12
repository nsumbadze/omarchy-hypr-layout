#!/bin/bash
# Saves each monitor's arrangement with Omarchy's own per-monitor settings, so
# Omarchy's display panel and the next login keep it.
#
# Arguments come in fives: NAME SCALE MODE POSITION TRANSFORM. Omarchy's
# command checks each value itself and refuses anything out of place.
set -u

# Without Omarchy's command nothing is saved, and the caller must know.
command -v omarchy-hyprland-monitor-persist >/dev/null || exit 1

status=0
while (($# >= 5)); do
  omarchy-hyprland-monitor-persist "$1" "$2" "$3" "$4" "$5" || status=1
  shift 5
done
exit $status
