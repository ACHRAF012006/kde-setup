#!/usr/bin/env bash
# Edit only the fingerprint block owned by the Setup Store item.
set -euo pipefail
mode="$1" pam="$2"
[[ "$mode" == install || "$mode" == remove ]]
[[ -f "$pam" ]]

begin='# >>> achref-notch fingerprint'
end='# <<< achref-notch fingerprint'
begin_count="$(grep -Fxc "$begin" "$pam" || true)"
end_count="$(grep -Fxc "$end" "$pam" || true)"
if [[ "$begin_count" != "$end_count" || "$begin_count" -gt 1 ]]; then
    echo "Unexpected fingerprint markers in the SDDM PAM file. Leaving it as-is." >&2
    exit 1
fi
if [[ "$begin_count" == 1 ]]; then
    start="$(grep -Fnx "$begin" "$pam" | cut -d: -f1)"
    stop="$(grep -Fnx "$end" "$pam" | cut -d: -f1)"
    if (( stop <= start )); then
        echo "Unexpected fingerprint marker order. Leaving the SDDM PAM file as-is." >&2
        exit 1
    fi
fi
[[ "$mode" != remove || "$begin_count" == 1 ]] || exit 0
anchor='^auth[[:space:]]\+include[[:space:]]\+system-login\([[:space:]]\|$\)'
if [[ "$mode" == install ]] && ! grep -q "$anchor" "$pam"; then
    echo "No stock system-login include found. Leaving the SDDM PAM file as-is." >&2
    exit 1
fi

stage="$(mktemp "$(dirname "$pam")/.setup-store-sddm.XXXXXX")"
trap 'rm -f -- "$stage"' EXIT
cp -p "$pam" "$stage"
if [[ "$begin_count" == 1 ]]; then
    sed -i "${start},${stop}d" "$stage"
fi
if [[ "$mode" == install ]]; then
    block="$begin\nauth       [success=1 default=ignore]  pam_unix.so try_first_pass nullok nodelay\nauth       sufficient                  pam_fprintd.so max-tries=1 timeout=15\n$end"
    sed -i "0,/$anchor/s//$block\n&/" "$stage"
fi
mv -f "$stage" "$pam"
