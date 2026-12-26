#!/bin/sh
# Copies the addon into the WoW Forever AddOns folder. Run after each change, then /reload in game.
# The client ignores a symlinked addon folder, so the files are copied.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
"$root/tools/check.sh" || { echo "install.sh: check.sh failed, nothing copied" >&2; exit 1; }
dest="/Applications/World of Warcraft/_forever_/Interface/AddOns/UltimateRogueUI"
[ -L "$dest" ] && rm "$dest"
mkdir -p "$dest"
# The client loads Bindings.xml separately from the TOC.
cd "$root"
{ echo UltimateRogueUI.toc; echo Bindings.xml; grep -v '^#' UltimateRogueUI.toc | tr -d '\r' | tr '\\' '/' | sed 's/[[:space:]]*$//' | grep -v '^$'; } > "$root/.install-files"
rsync -a --files-from="$root/.install-files" "$root/" "$dest/"
# rsync's --delete skips files that left the list, so a file the TOC no longer names is removed here.
(cd "$dest" && find . -type f | sed 's|^\./||' | grep -vxF -f "$root/.install-files" | while IFS= read -r stale; do
    rm "$stale"
done; find . -type d -empty -delete)
rm "$root/.install-files"
echo "Ultimate Rogue UI installed to $dest"
