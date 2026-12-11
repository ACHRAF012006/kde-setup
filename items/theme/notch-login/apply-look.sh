#!/usr/bin/env bash
# Apply <values.json> <login|lock> <theme directory> [desktop wallpaper].
set -euo pipefail
values="$1" where="$2" dir="$3" fallback="${4:-}"
[[ -f "$values" && -d "$dir" ]] || exit 0
[[ "$where" == login || "$where" == lock ]]
exec python3 "$(dirname "$0")/appearance.py" "$values" "$where" "$dir" "$fallback"
