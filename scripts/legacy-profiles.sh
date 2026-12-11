#!/bin/bash
# Prints the profiles saved by the hypr-layout TUI (~/.config/hypr-layout/profiles/*.conf)
# as one JSON array of {name, text}, so the plugin can bring them along.
set -u

dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr-layout/profiles"
shopt -s nullglob
files=("$dir"/*.conf)

if ((${#files[@]} == 0)) || ! command -v jq >/dev/null; then
  echo "[]"
  exit 0
fi

for file in "${files[@]:0:64}"; do
  name=$(basename "$file" .conf)
  head -c 16384 "$file" | jq -Rs --arg name "$name" '{name: $name, text: .}'
done | jq -s '.'
