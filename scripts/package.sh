#!/usr/bin/env bash
# Builds dist/wow-addons-v<N>.zip: every addon (the folder next to each .toc) under
# AddOns/, INSTALL.txt with Windows install steps and the addon list (from each .toc),
# and CHANGELOG.txt. N is the first "## Version N" in CHANGELOG.md.
#   scripts/package.sh
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/sync-shared.sh --check
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/AddOns" dist

list=""
for toc in */*/*.toc; do
    dir=$(dirname "$toc")
    name=$(basename "$dir")
    cp -r "$dir" "$stage/AddOns/$name"
    notes=$(sed -n 's/^## Notes: //p' "$toc" | tr -d '\r')
    deps=$(sed -n 's/^## Dependencies: //p' "$toc" | tr -d '\r')
    list+="- ${name}: ${notes}"
    [[ -n "$deps" ]] && list+=" (needs ${deps})"
    list+=$'\n'
done

number=$(sed -n 's/^## Version \([0-9]\+\).*/\1/p' CHANGELOG.md | head -1)
[[ -n "$number" ]] || { echo "CHANGELOG.md has no '## Version N' section" >&2; exit 1; }
version="Version ${number} (build $(git rev-parse --short HEAD)"
[[ -n "$(git status --porcelain)" ]] && version+=", with uncommitted changes"
version+=")"
zipname="wow-addons-v${number}.zip"

cat > "$stage/INSTALL.txt" <<TXT
WoW Forever addons
${version}, $(date +%Y-%m-%d)
See CHANGELOG.txt for what changed.

INSTALLING ON WINDOWS
=====================

1. Quit the game fully, not just to character select. It only finds new
   addons at startup.

2. Open your WoW Forever folder. With a default install it is:

       C:\\Program Files (x86)\\World of Warcraft\\_forever_

   Installed elsewhere? In the Battle.net app, click the gear next to Play,
   choose "Show in Explorer", then open _forever_.

3. Inside it, open Interface, then AddOns. Create either folder if it's
   missing (right-click > New > Folder), spelled exactly like that.

4. In this zip, open the AddOns folder, select everything in it (Ctrl+A) and
   drag it into the game's AddOns folder. If Windows asks, choose "Replace
   the files in the destination".

   Each addon must sit directly inside AddOns, e.g.

       _forever_\\Interface\\AddOns\\Notes\\Notes.toc

   not AddOns\\AddOns\\Notes or AddOns\\wow-addons\\Notes.

5. Start the game and click "AddOns" on the character select screen to
   check they're listed and ticked. If any show as out of date, tick
   "Load out of date AddOns" at the top of that list.

UPDATING
========

Quit the game and repeat step 4. Your settings and data (notes, prices,
inventories) are kept: they live in _forever_\\WTF, not in the addon folders.

UNINSTALLING
============

Quit the game and delete the addon's folder from Interface\\AddOns.

THE ADDONS
==========

Each folder is a separate addon: install only the ones you want. Each has
options under Esc > Options > AddOns.

${list}
QuestieQuiet only does something if you also use the Questie addon.
TXT
cp CHANGELOG.md "$stage/CHANGELOG.txt"
sed -i 's/$/\r/' "$stage/INSTALL.txt" "$stage/CHANGELOG.txt" # Windows line endings for Notepad

rm -f dist/wow-addons*.zip
(cd "$stage" && zip -qr -X "$OLDPWD/dist/$zipname" INSTALL.txt CHANGELOG.txt AddOns)
echo "dist/$zipname ($version)"
