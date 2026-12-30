#!/usr/bin/env bash
set -euo pipefail

UDID="${IOS_SIMULATOR_UDID:-}"
if [ -z "$UDID" ]; then
  picker=(python3 scripts/simctl_pick_udid.py --runtime latest-ios --contains iPhone)
  # A cold CoreSimulator service may still be starting on the first query.
  UDID=$("${picker[@]}" --timeout-seconds 15) || {
    status=$?
    [ "$status" -eq 2 ] || exit "$status"
    echo "Retrying iPhone discovery with a 60 second timeout." >&2
    UDID=$("${picker[@]}" --timeout-seconds 60)
  }
fi
if [ -z "$UDID" ]; then
  echo "No available iPhone simulator. Install an iOS simulator runtime in Xcode." >&2
  exit 1
fi
printf '%s\n' "$UDID"
