#!/usr/bin/env bash
# Builds dist/wow-addons-v<N>.zip: every addon (the folder next to each .toc) under
# AddOns/, INSTALL.txt with Windows install steps and the addon list (from each .toc),
# and CHANGELOG.txt. N is the first "## Version N" in CHANGELOG.md.
# Given an addon name, builds dist/<Name>.zip instead: that addon only, versioned by
# its .toc, with INSTALL.txt but no changelog. Other zips in dist/ are left alone.
# Everything in dist/ but the zips is then replaced by the new zip's contents.
#   scripts/package.sh             every addon
#   scripts/package.sh RangeTint   one addon
set -euo pipefail
cd "$(dirname "$0")/.."
only="${1:-}"
if [[ -n "$only" ]]; then
    tocs=(*/"$only"/"$only".toc)
    [[ -f "${tocs[0]}" ]] || { echo "no addon named $only" >&2; exit 1; }
else
    tocs=(*/*/*.toc)
fi

scripts/sync-shared.sh --check
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/AddOns" dist

list=""
for toc in "${tocs[@]}"; do
    dir=$(dirname "$toc")
    name=$(basename "$dir")
    cp -r "$dir" "$stage/AddOns/$name"
    # Files git ignores (a player's own image dropped into the addon, say) aren't shipped.
    while IFS= read -r f; do rm -f "$stage/AddOns/$name/${f#"$dir"/}"; done \
        < <(git ls-files --others --ignored --exclude-standard -- "$dir")
    notes=$(sed -n 's/^## Notes: //p' "$toc" | tr -d '\r')
    deps=$(sed -n 's/^## Dependencies: //p' "$toc" | tr -d '\r')
    list+="- ${name}: ${notes}"
    [[ -n "$deps" ]] && list+=" (needs ${deps})"
    list+=$'\n'
done

if [[ -n "$only" ]]; then
    number=$(sed -n 's/^## Version: //p' "${tocs[0]}" | tr -d '\r')
    title="${only}, a WoW Forever addon"
    seeChangelog=""
    example="$only"
    zipname="${only}.zip"
    about=$'Options: Esc > Options > AddOns. How it works: AddOns\\'"${only}"$'\\README.txt.'
else
    number=$(sed -n 's/^## Version \([0-9]\+\).*/\1/p' CHANGELOG.md | head -1)
    [[ -n "$number" ]] || { echo "CHANGELOG.md has no '## Version N' section" >&2; exit 1; }
    title="WoW Forever addons"
    seeChangelog=$'\nSee CHANGELOG.txt for what changed.'
    example="Notes"
    zipname="wow-addons-v${number}.zip"
    about=$'ADDONS (each folder is separate: copy only the ones you want; options are\nunder Esc > Options > AddOns; each folder has a README.txt)'
fi
version="Version ${number} (build $(git rev-parse --short HEAD)"
[[ -n "$(git status --porcelain)" ]] && version+=", with uncommitted changes"
version+=")"

cat > "$stage/INSTALL.txt" <<TXT
${title}
${version}, $(date +%Y-%m-%d)${seeChangelog}

INSTALL (Windows)
1. Copy everything inside this zip's AddOns folder into:
     C:\\Program Files (x86)\\World of Warcraft\\_forever_\\Interface\\AddOns
   Create Interface\\AddOns if missing. Choose "Replace" if asked.
   Check: C:\\...\\_forever_\\Interface\\AddOns\\${example}\\${example}.toc
2. Start the game, or type /reload if it's running. New addons not showing?
   Restart the game.
3. Press Esc > AddOns and make sure they're ticked (/reload after changes).
   If marked out of date, tick "Load out of date AddOns".

Installed elsewhere? Battle.net app > gear next to Play > Show in Explorer,
then use _forever_\\Interface\\AddOns inside that folder.

UPDATE: repeat steps 1 and 2. Settings are kept (in _forever_\\WTF).
UNINSTALL: delete the addon's folder from Interface\\AddOns.

${about}

${list}
TXT
files=(INSTALL.txt)
if [[ -z "$only" ]]; then
    cp CHANGELOG.md "$stage/CHANGELOG.txt"
    files+=(CHANGELOG.txt)
    rm -f dist/wow-addons*.zip
fi
sed -i 's/$/\r/' "${files[@]/#/$stage/}" "$stage"/AddOns/*/README.txt # Windows line endings for Notepad

rm -f "dist/$zipname"
(cd "$stage" && zip -qr -X "$OLDPWD/dist/$zipname" "${files[@]}" AddOns)
# dist/ also holds the new zip unpacked, to look through; zips stay, everything else goes.
find dist -mindepth 1 -maxdepth 1 ! -name '*.zip' -exec rm -rf {} +
unzip -q "dist/$zipname" -d dist
echo "dist/$zipname ($version)"
