-- Pick Pocket marks: Pick Pocket's icon, crossed out, by the health bar of every mob already picked, so a rogue who
-- picks a camp in Stealth sees which pockets are done. A mob is known by its GUID, which is its spawn's own; a pick is
-- forgotten after FORGET seconds, so the table stays small.
-- A pick is known three ways: your Pick Pocket succeeds on the mob it went to, through a mouseover macro too
-- (platform.CastTarget); the loot window it opens names the mob it came from, which corrects a mob that shares its name
-- with the target; and the client's error for a mob picked already or with no pockets marks the mob the refused
-- Pick Pocket was sent at, mobs picked before a /reload too.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret
local Nameplates = ui.anchors.Nameplates

-- In the row of marks beside the health bar, where Sap Helper's marks stand and on their side: first, next to the
-- bar, as it shows only on a mob Lua knows is picked and leaves the row when it is not; GAP pixels apart, as the Sap
-- Helper's marks stand.
local ORDER, GAP = 1, 2
-- Seconds a pick is remembered: longer than a round of a camp (assumed: no source says when a living mob's pockets
-- fill again). A mark lost too early comes back with the client's error on the next try.
local FORGET = 600
-- Seconds after a Pick Pocket in which a loot window is its pocket, as RogueResources/Extras.lua and
-- UltimateRogue/Rogue.lua count it on this client.
local LOOT_WINDOW = 2
-- The client's errors that say a mob has nothing to pick, by the name GetGameMessageInfo gives an error
-- (GameErrorDocumentation.lua); Leatrix_Plus.lua on this client compares UI_ERROR_MESSAGE's text with the same two.
local EMPTY = { ERR_ALREADY_PICKPOCKETED = true, SPELL_FAILED_TARGET_NO_POCKETS = true }
local PICK_POCKET = data.Set(data.spells.pickPocket)

local PickPocket = platform.Feature("pick-pocket", {
    title = "Pick Pocket",
    -- Beside Lockpicking: a Stealth skill on mobs' pockets, not crowd control.
    tab = "bags",
    icon = { spell = data.spells.pickPocket[1] },
    description = "Marks mobs whose pockets you already picked, so you do not try them again.",
    defaults = { enabled = true, size = 16 },
    options = {
        { key = "size", kind = "range", label = "Icon size", min = 10, max = 40, step = 1 },
    },
})

-- picked: GUID -> GetTime() at which the pick is forgotten. marks and onScreen by plate token. last: the last Pick
-- Pocket, { at, guid, fresh }, guid the mob it went to and fresh whether this cast marked it.
local picked, marks, onScreen = {}, {}, {}
local last, plates, events, casts, settings

local function guidOf(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if ok and not Secret.Is(guid) and type(guid) == "string" then return guid end
end

local function isPicked(guid)
    return guid ~= nil and (picked[guid] or 0) > GetTime()
end

-- Out of the row, so the marks past it close up.
local function drop(mark)
    ui.anchors.Unpin(mark)
    mark:Hide()
end

local function show(unit)
    local mark = marks[unit]
    if isPicked(guidOf(unit)) then
        if not mark then
            mark = ui.Indicator(UIParent, { icon = C_Spell.GetSpellTexture(data.spells.pickPocket[1]), crossed = true })
            mark:SetActive(true)
            marks[unit] = mark
        end
        mark:SetSize(settings.size, settings.size)
        Nameplates.Beside(mark, unit, nil, ORDER, GAP)
    elseif mark then
        drop(mark)
    end
end

local function refresh()
    for unit in pairs(onScreen) do show(unit) end
end

local function forget()
    local now = GetTime()
    for guid, at in pairs(picked) do
        if at <= now then picked[guid] = nil end
    end
    refresh()
end

local function mark(guid)
    if not guid then return end
    picked[guid] = GetTime() + FORGET
    C_Timer.After(FORGET, forget)
    refresh()
end

local function onCast(_, unit)
    local guid = unit and guidOf(unit)
    last = { at = GetTime(), guid = guid, fresh = not isPicked(guid) }
    mark(guid)
end

-- The pocket's source, through GetLootSourceInfo: not in the client's API documentation, but read after Pick Pocket on
-- this client by SBF's GECLoot (Libs/GECLoot-1.0, "verified in-game"). A pocket of another mob moves the mark there.
local function onLoot()
    if not last or GetTime() - last.at > LOOT_WINDOW then return end
    local ok, source = pcall(GetLootSourceInfo, 1)
    if not ok or Secret.Is(source) or type(source) ~= "string" or source == last.guid then return end
    if last.fresh and last.guid then picked[last.guid] = nil end
    last.guid, last.fresh = source, false
    mark(source)
end

local function onError(errorType, message)
    local ok, name = pcall(GetGameMessageInfo, errorType)
    local empty = ok and not Secret.Is(name) and EMPTY[name] == true
    if not empty and type(message) == "string" then
        empty = message == ERR_ALREADY_PICKPOCKETED or message == SPELL_FAILED_TARGET_NO_POCKETS
    end
    if not empty then return end
    -- An error after the cast succeeded is of a mob onCast marked. No cast, or no unit in sight it went to: nobody.
    local unit = casts and casts.Pending(data.spells.pickPocket[1])
    if unit then mark(guidOf(unit)) end
end

function PickPocket:OnEnable(db)
    settings = db
    plates = Nameplates.Watch({
        added = function(unit)
            onScreen[unit] = true
            show(unit)
        end,
        removed = function(unit)
            onScreen[unit] = nil
            if marks[unit] then marks[unit]:Hide() end
        end,
    })
    events = platform.Events.Listen({
        LOOT_READY = onLoot,
        UI_ERROR_MESSAGE = onError,
    })
    casts = platform.CastTarget.Watch(PICK_POCKET, onCast)
end

function PickPocket:OnSettings(db)
    settings = db
    refresh()
end

function PickPocket:OnDisable()
    if plates then plates.Stop() end
    if events then events.Stop() end
    if casts then casts.Stop() end
    for _, m in pairs(marks) do drop(m) end
    onScreen = {}
end
