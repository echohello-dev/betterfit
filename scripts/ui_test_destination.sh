#!/usr/bin/env bash
set -euo pipefail

UDID="${IOS_SIMULATOR_UDID:-$(python3 scripts/simctl_pick_udid.py --runtime latest-ios --contains iPhone --timeout-seconds 60)}"
if [ -z "$UDID" ]; then
  echo "No available iPhone simulator. Install an iOS simulator runtime in Xcode." >&2
  exit 1
fi
printf '%s\n' "$UDID"
