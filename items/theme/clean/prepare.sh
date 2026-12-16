#!/usr/bin/env bash
# Keep the historical packages intact for migration checks and the old shell installer.
set -euo pipefail
cp -a look-and-feel "$STORE_STAGE/"
for defaults in "$STORE_STAGE"/look-and-feel/*/contents/defaults; do
    # The menu component owns the application style. A second copy in Plasma's
    # defaults can cause KConfig to discard the explicit per-user setting.
    sed -i -e '/^widgetStyle=/d' \
           -e 's/^name=darkly$/name=org.achref.cleanshell/' "$defaults"
done
