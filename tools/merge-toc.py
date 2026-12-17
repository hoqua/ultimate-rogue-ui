"""Resolves a merge conflict in RogueUI.toc by keeping both sides' lines, ours first, without duplicates.
Feature branches only add lines above dev\\Probe.lua, so the union is the right result."""
import re
import sys

path = sys.argv[1] if len(sys.argv) > 1 else "RogueUI.toc"
text = open(path, encoding="utf-8").read()
pattern = re.compile(r"<<<<<<< [^\n]*\n(.*?)=======\n(.*?)>>>>>>> [^\n]*\n", re.S)

def union(match):
    lines = []
    for line in (match.group(1) + match.group(2)).splitlines(keepends=True):
        if line not in lines:
            lines.append(line)
    return "".join(lines)

resolved, count = pattern.subn(union, text)
if "<<<<<<<" in resolved or ">>>>>>>" in resolved:
    sys.exit("merge-toc: markers left that this script does not understand")
open(path, "w", encoding="utf-8").write(resolved)
print(f"merge-toc: resolved {count} conflict(s) in {path}")
