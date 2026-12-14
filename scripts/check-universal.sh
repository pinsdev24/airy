#!/bin/bash
# Fails unless every executable in the app runs natively on both Apple silicon (arm64) and Intel (x86_64).
# Usage: scripts/check-universal.sh path/to/Airy.app
set -euo pipefail
app="$1"
failed=0
checked=0
while IFS= read -r -d '' file; do
  file -b "$file" | grep -q "Mach-O" || continue
  checked=$((checked + 1))
  archs=$(lipo -archs "$file")
  for arch in arm64 x86_64; do
    if ! grep -qw "$arch" <<< "$archs"; then
      echo "::error::${file#"$app"/} has no $arch code (it has: $archs)"
      failed=1
    fi
  done
done < <(find "$app" -type f -print0)
if [ "$checked" = 0 ]; then
  echo "::error::No executables found in $app"
  exit 1
fi
if [ "$failed" = 0 ]; then
  echo "Universal: all $checked executables in $(basename "$app") have arm64 and x86_64 code."
fi
exit "$failed"
