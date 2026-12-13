#!/usr/bin/env bash
# Runs on the first iOS simulator Flutter lists (avoids a stale IDE device UUID).
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE_ID="$(flutter devices --machine 2>/dev/null | python3 -c "
import json, sys
data = json.load(sys.stdin)
for d in data:
    if d.get('targetPlatform') == 'ios' and d.get('emulator') is True:
        print(d.get('id') or '')
        break
")"

if [[ -z "$DEVICE_ID" ]]; then
  echo "No iOS simulator in 'flutter devices'. Open Simulator, then retry."
  exit 1
fi

exec flutter run -d "$DEVICE_ID"
