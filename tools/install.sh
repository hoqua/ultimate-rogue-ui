#!/bin/sh
# Copies the addon into the WoW Forever AddOns folder. Run after each change, then /reload in game.
# The client ignores a symlinked addon folder, so the files are copied.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
"$root/tools/check.sh" || { echo "install.sh: check.sh failed, nothing copied" >&2; exit 1; }
dest="/Applications/World of Warcraft/_forever_/Interface/AddOns/RogueUI"
[ -L "$dest" ] && rm "$dest"
mkdir -p "$dest"
# The TOC is the manifest: the game loads exactly these files, so exactly these are copied.
cd "$root"
{ echo RogueUI.toc; grep -v '^#' RogueUI.toc | tr -d '\r' | tr '\\' '/' | sed 's/[[:space:]]*$//' | grep -v '^$'; } > "$root/.install-files"
rsync -a --delete --files-from="$root/.install-files" "$root/" "$dest/"
rm "$root/.install-files"
echo "RogueUI installed to $dest"
