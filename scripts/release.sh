#!/usr/bin/env bash
# Publishes the newest "## Version N (date)" in CHANGELOG.md as GitHub release vN on
# the pushed HEAD of main. Attachments: wow-addons-vN.zip (every addon) and <Name>.zip
# for each addon, all built by scripts/package.sh. Notes: that version's changelog section.
# Refuses to run with uncommitted changes, unpushed commits, or if vN already exists.
#   scripts/release.sh            build and publish
#   scripts/release.sh --dry-run  build and show the notes, publish nothing
set -euo pipefail
cd "$(dirname "$0")/.."
dry=""
[[ "${1:-}" == "--dry-run" ]] && dry=1

heading=$(grep -m1 '^## Version [0-9]' CHANGELOG.md | sed 's/^## //') \
    || { echo "CHANGELOG.md has no '## Version N' section" >&2; exit 1; }
number=$(sed 's/^Version \([0-9]\+\).*/\1/' <<<"$heading")
tag="v${number}"

if [[ -z "$dry" ]]; then
    [[ -z "$(git status --porcelain)" ]] || { echo "uncommitted changes: commit first" >&2; exit 1; }
    git fetch -q origin main
    [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] \
        || { echo "HEAD isn't origin/main: push (or pull) first" >&2; exit 1; }
    if gh release view "$tag" >/dev/null 2>&1; then
        echo "release $tag already exists: add a new '## Version N' to CHANGELOG.md" >&2; exit 1
    fi
fi

# Zips from earlier builds (renamed or removed addons) mustn't be attached.
rm -f dist/*.zip
assets=()
for toc in */*/*.toc; do
    name=$(basename "$(dirname "$toc")")
    scripts/package.sh "$name" >/dev/null
    assets+=("dist/${name}.zip")
done
scripts/package.sh # last, so dist/ is left holding the full package unpacked
assets=("dist/wow-addons-${tag}.zip" "${assets[@]}")

notes=$(mktemp)
trap 'rm -f "$notes"' EXIT
{
    section=$(awk 'f && /^## /{exit} f; /^## Version [0-9]/{f=1}' CHANGELOG.md | sed '/./,$!d')
    echo "$section"
    echo
    echo "---"
    echo
    echo "Download **wow-addons-${tag}.zip** for every addon, or the addon's own zip"' (`ItemLock.zip`, say) for just one.'
    echo "INSTALL.txt inside says where the folders go."
} > "$notes"

if [[ -n "$dry" ]]; then
    echo "Would create release $tag \"$heading\" on $(git rev-parse --short HEAD) with:"
    printf '  %s\n' "${assets[@]}"
    echo
    cat "$notes"
    exit 0
fi

gh release create "$tag" "${assets[@]}" --target "$(git rev-parse HEAD)" \
    --title "$heading" --notes-file "$notes"
