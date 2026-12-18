#!/usr/bin/env bash
# Apply prepared <values.json> <login|lock> <theme directory>.
set -euo pipefail
values="$1" where="$2" dir="$3"
[[ -f "$values" && -d "$dir" ]]
[[ "$where" == login || "$where" == lock ]]
exec python3 "$(dirname "$0")/appearance.py" "$values" "$where" "$dir"
