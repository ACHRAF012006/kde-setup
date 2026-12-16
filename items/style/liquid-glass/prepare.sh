#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Adapt the pinned menu renderer. Preserve its author and license notices.
set -euo pipefail
cp -a "$STORE_SOURCE_GLASS/menu-style" "$STORE_STAGE/menu-style"
python3 adapt.py "$STORE_STAGE/menu-style"
