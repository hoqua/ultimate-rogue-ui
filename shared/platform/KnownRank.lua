-- The highest rank of a spell the player knows, from its ranks in ns.data.spells, lowest first; nil when he knows none.
local _, ns = ...
ns.platform = ns.platform or {}

function ns.platform.KnownRank(ranks)
    for i = #ranks, 1, -1 do
        if C_SpellBook.IsSpellKnown(ranks[i]) then return ranks[i] end
    end
end
