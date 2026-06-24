#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 3 ]]; then
	echo "Usage: Scripts/configure-signing.sh TEAM_ID BUNDLE_PREFIX APP_GROUP" >&2
	echo "Example: Scripts/configure-signing.sh ABCD123456 com.yourname.TodoCalendar group.com.yourname.TodoCalendar" >&2
	exit 1
fi

TEAM_ID="$1"
BUNDLE_PREFIX="$2"
APP_GROUP="$3"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT_DIR"

python3 - "$TEAM_ID" "$BUNDLE_PREFIX" "$APP_GROUP" <<'PY'
from pathlib import Path
import sys

team, bundle, app_group = sys.argv[1:4]

replacements = {
    "DEVELOPMENT_TEAM: \"\"": f"DEVELOPMENT_TEAM: {team}",
    "PRODUCT_BUNDLE_IDENTIFIER: com.example.TodoCalendar.widgets": f"PRODUCT_BUNDLE_IDENTIFIER: {bundle}.widgets",
    "PRODUCT_BUNDLE_IDENTIFIER: com.example.TodoCalendar.mac.widgets": f"PRODUCT_BUNDLE_IDENTIFIER: {bundle}.mac.widgets",
    "PRODUCT_BUNDLE_IDENTIFIER: com.example.TodoCalendar.mac": f"PRODUCT_BUNDLE_IDENTIFIER: {bundle}.mac",
    "PRODUCT_BUNDLE_IDENTIFIER: com.example.TodoCalendar": f"PRODUCT_BUNDLE_IDENTIFIER: {bundle}",
    "group.com.example.TodoCalendar": app_group,
}

for path in [
    Path("project.yml"),
    Path("Sources/TodoCalendarCore/AppConfiguration.swift"),
    Path("Configuration/App.entitlements"),
    Path("Configuration/Widget.entitlements"),
]:
    text = path.read_text()
    for old, new in replacements.items():
        text = text.replace(old, new)
    path.write_text(text)
PY

xcodegen generate
echo "Signing configured for $BUNDLE_PREFIX with team $TEAM_ID"
