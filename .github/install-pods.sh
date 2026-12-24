#!/usr/bin/env bash
set -euo pipefail
cd ios
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for attempt in 1 2 3; do
  if pod install 2>&1 | tee "$log"; then
    exit 0
  else
    status=$?
  fi
  # Only retry transport failures. Resolution and configuration errors fail immediately.
  if [[ $attempt == 3 ]] || ! grep -Eqi 'curl: \((5|6|7|18|28|35|52|55|56|92)\)|Connection reset by peer|timed out|HTTP (code|status) (429|50[0234])|returned error: (429|50[0234])' "$log"; then
    exit "$status"
  fi
  echo "::warning::CocoaPods 网络错误，第 $attempt 次安装失败，将重试"
  sleep "$((attempt * 10))"
done
