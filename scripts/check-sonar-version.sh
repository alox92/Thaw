#!/bin/sh
set -eu

# Fails when sonar.projectVersion in sonar-project.properties differs from
# MARKETING_VERSION in the Xcode project, so a release that raises one raises both.

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
app=$(sed -n 's/^[[:space:]]*MARKETING_VERSION = "\{0,1\}\([^";]*\)"\{0,1\};$/\1/p' "$ROOT/Thaw.xcodeproj/project.pbxproj" | sort -u)
sonar=$(sed -n 's/^sonar\.projectVersion[[:space:]]*=[[:space:]]*//p' "$ROOT/sonar-project.properties")

if [ "$app" != "$sonar" ]; then
    echo "error: sonar.projectVersion is '$sonar' but MARKETING_VERSION is '$app'. Set both to the same version." >&2
    exit 1
fi
echo "sonar.projectVersion matches MARKETING_VERSION ($app)."
