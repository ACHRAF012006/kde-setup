#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Based on Artyom Margaryan's glass-blur-guard. No system writes or KWin restarts.
set -eu
effect=better_blur_dx_local
[[ $(kreadconfig6 --file kwinrc --group Plugins --key "${effect}Enabled") == true ]] || exit 0
effects() { qdbus6 org.kde.KWin /Effects "org.kde.kwin.Effects.$1" "$2"; }
for attempt in {1..12}; do
    if [[ $(effects isEffectLoaded "$effect" 2>/dev/null) == true ]]; then exit 0; fi
    sleep 1
done
# A stale binary wasn't exposed to KWin by the Plasma environment fragment.
# Don't change the user's persistent preferences while restoring blur for this session.
effects loadEffect blur >/dev/null 2>&1 || true
message='Glass could not load. In Setup Store, rebuild Clean Glass Blur, then sign back in.'
if [[ $(effects isEffectLoaded blur 2>/dev/null) == true ]]; then
    message="Standard blur is active. $message"
fi
notify-send -a "Setup Store" -i dialog-warning "Clean Glass" "$message" || echo "$message"
