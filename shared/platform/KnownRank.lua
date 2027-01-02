-- The highest rank of a spell the player knows, from its ranks in ns.data.spells, lowest first; nil when he knows none.
local _, ns = ...
ns.platform = ns.platform or {}

function ns.platform.KnownRank(ranks)
    for i = #ranks, 1, -1 do
        if C_SpellBook.IsSpellKnown(ranks[i]) then return ranks[i] end
    end
end

-- How many points the player has in the talent whose spell is spellID: 0 when he has none, nil when the client does not
-- tell or has no such talent. Forever keeps its talents in the retail trait tree, one node a talent.
function ns.platform.TalentRank(spellID)
    local ok, rank = pcall(function()
        local config = C_ClassTalents.GetActiveConfigID()
        for _, tree in ipairs(C_Traits.GetConfigInfo(config).treeIDs) do
            for _, node in ipairs(C_Traits.GetTreeNodes(tree)) do
                local info = C_Traits.GetNodeInfo(config, node)
                for _, entryID in ipairs(info.entryIDs) do
                    local definition = C_Traits.GetEntryInfo(config, entryID).definitionID
                    if definition and C_Traits.GetDefinitionInfo(definition).spellID == spellID then
                        return info.activeRank
                    end
                end
            end
        end
    end)
    if ok and not ns.platform.Secret.Is(rank) and type(rank) == "number" then return rank end
end
