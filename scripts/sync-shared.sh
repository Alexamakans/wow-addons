#!/usr/bin/env bash
# Copies shared/Common.lua into every addon (the folder next to each .toc).
#   scripts/sync-shared.sh          update the copies
#   scripts/sync-shared.sh --check  fail if any copy differs (nothing is written)
set -euo pipefail
cd "$(dirname "$0")/.."
src=shared/Common.lua
status=0
for toc in */*/*.toc; do
    dest="$(dirname "$toc")/Common.lua"
    if [[ "${1:-}" == "--check" ]]; then
        if ! cmp -s "$src" "$dest"; then echo "out of date: $dest"; status=1; fi
    elif ! cmp -s "$src" "$dest"; then
        cp "$src" "$dest"
        echo "updated $dest"
    fi
done
exit $status
