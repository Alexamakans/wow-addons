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

1. Close the game completely (not just log out). The game only finds new
   addons when it starts.

2. Open your game folder for WoW Forever. With a default install it is:

       C:\\Program Files (x86)\\World of Warcraft\\_forever_

   If you installed the game somewhere else: open the Battle.net app, select
   the game, click the gear icon next to Play and choose "Show in Explorer".
   Then open the _forever_ folder.

3. Inside _forever_, open the Interface folder, then the AddOns folder.
   If either folder doesn't exist, create it (right-click > New > Folder),
   named exactly "Interface" and then "AddOns" inside it.

4. Open this zip file. Open its AddOns folder, select every folder inside it
   (Ctrl+A) and drag them into the game's AddOns folder from step 3.
   If Windows asks about replacing files, choose "Replace the files in the
   destination".

   When done, each addon is its own folder directly inside AddOns, e.g.

       ...\\_forever_\\Interface\\AddOns\\Notes\\Notes.toc

   Not AddOns\\AddOns\\Notes, and not AddOns\\wow-addons\\Notes: the game
   won't find those.

5. Start the game. On the character select screen, click "AddOns" (bottom
   left) to check that they are listed and ticked. If they show as
   "Out of date", tick "Load out of date AddOns" at the top.

UPDATING
========

Close the game and repeat step 4, replacing the files. Your settings and
saved data (notes, prices, inventories) are kept: they are stored in the
_forever_\\WTF folder, not in the addon folders.

UNINSTALLING
============

Close the game and delete the addon's folder from Interface\\AddOns.

THE ADDONS
==========

Install only the ones you want; each folder is a separate addon.
Most have options under Esc > Options > AddOns.

${list}
QuestieQuiet only does something if you also use the Questie addon.
TXT
cp CHANGELOG.md "$stage/CHANGELOG.txt"
sed -i 's/$/\r/' "$stage/INSTALL.txt" "$stage/CHANGELOG.txt" # Windows line endings for Notepad

rm -f dist/wow-addons*.zip
(cd "$stage" && zip -qr -X "$OLDPWD/dist/$zipname" INSTALL.txt CHANGELOG.txt AddOns)
echo "dist/$zipname ($version)"
