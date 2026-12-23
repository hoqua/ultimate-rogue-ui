-- How far a unit stands, in steps of about five yards.
local _, ns = ...
ns.platform = ns.platform or {}
local Secret = ns.platform.Secret

-- The client gives an addon no distance to a unit outside its group (UnitDistanceSquared answers only for party and
-- raid), but tells whether a unit stands within an item's reach, carried or not: C_Item.IsItemInRange, not secret by
-- ItemDocumentation.lua. It answers only for an item it has loaded.
local loaded = false
local function load()
    loaded = true
    C_Item.RequestLoadItemDataByID(ns.data.fromEightItem)
    for _, step in ipairs(ns.data.rangeItems) do
        for _, item in ipairs(step.items) do C_Item.RequestLoadItemDataByID(item) end
    end
end

-- Whether unit stands within step's reach: the first answer of its items, true, false or secret; nil with none.
local function within(step, unit)
    for _, item in ipairs(step.items) do
        local ok, answer = pcall(C_Item.IsItemInRange, item, unit)
        if ok and (Secret.Is(answer) or answer ~= nil) then return answer end
    end
end

-- Whether unit, within 10 yards, stands nearer than 8: out of the range of an item or a known ranged attack that reaches
-- from 8 yards on. Nil when none answers.
local function within8(unit)
    local ok, reached = pcall(C_Item.IsItemInRange, ns.data.fromEightItem, unit)
    if ok and not Secret.Is(reached) and reached ~= nil then return not reached end
    for _, id in ipairs(ns.data.rangedAttacks) do
        local answer = C_SpellBook.IsSpellKnown(id) and C_Spell.IsSpellInRange(id, unit)
        if not Secret.Is(answer) and type(answer) == "boolean" and C_SpellBook.IsSpellKnown(id) then return not answer end
    end
end

-- The yards of the nearest step unit stands within and those of the step before it, 0 for the first; math.huge and the
-- farthest step past them all; nil with no answer. In combat the client blocks the check on a
-- unit you cannot attack (LibRangeCheck-3.0's InCombatLockdownRestriction), so a unit not plainly hostile gets no
-- answer then, and neither does a secret answer.
function ns.platform.Range(unit)
    if not loaded then load() end
    if InCombatLockdown() then
        local ok, enemy = pcall(UnitCanAttack, "player", unit)
        if not ok or Secret.Is(enemy) or enemy ~= true then return nil end
    end
    local answered, nearer = false, 0
    for _, step in ipairs(ns.data.rangeItems) do
        local answer = within(step, unit)
        if Secret.Is(answer) then return nil end
        if answer and nearer == 5 then
            local close = within8(unit)
            if close ~= nil then return close and 8 or step.yards, close and 5 or 8 end
        end
        if answer then return step.yards, nearer end
        if answer == false then answered, nearer = true, step.yards end
    end
    if answered then return math.huge, nearer end
end
