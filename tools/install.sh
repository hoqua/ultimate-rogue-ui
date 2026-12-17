#!/bin/sh
# Copies the addon into the WoW Forever AddOns folder. Run after each change, then /reload in game.
# The client ignores a symlinked addon folder, so the files are copied.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
"$root/tools/check.sh" || { echo "install.sh: check.sh failed, nothing copied" >&2; exit 1; }
dest="/Applications/World of Warcraft/_forever_/Interface/AddOns/RogueUI"
[ -L "$dest" ] && rm "$dest"
mkdir -p "$dest"
rsync -a --delete --prune-empty-dirs \
	--include='*/' --include='*.toc' --include='*.lua' --include='*.xml' \
	--include='*.tga' --include='*.blp' --include='*.ogg' \
	--exclude='docs/' --exclude='tools/' --exclude='*' \
	"$root/" "$dest/"
echo "RogueUI installed to $dest"
