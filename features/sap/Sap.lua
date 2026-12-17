-- Sap on up to two targets, as rows at the top of the shared timer list. The client hides aura timers in
-- combat, so each Sap gets a slot keyed by the target's GUID and a timer from your own cast, as long as diminishing
-- returns leave it: a Sap or Gouge on the same player within the DR window shortens the next Sap to a half, then a
-- quarter, and then the player is immune (platform.Diminish; mobs have no DR). Whenever auras are readable, the target
-- or a nameplate with the slot's GUID tells the Sap's real end, and a slot whose Sap broke early leaves.
-- For the current target the client's own aura row stands in for the slot's row: the exact time in combat and in a
-- match too, where Lua reads no aura. The slot's row hides while it does, so one Sap never shows twice.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish

local MAX_SLOTS = 2
-- The aura lands a moment after the cast succeeds, so a younger slot is not checked against it yet.
local SETTLE = 1
local TICK = 0.1
-- The timer list puts every Lua row above its aura rows, so the slots' rows lead it; the client's row for the target
-- comes next, before the trackers' bars (orders 10 and up).
local ORDER = 1
local CATEGORY = Diminish.Category(data.spells.sap[1])

local Sap = platform.Feature("sap", {
    title = "Sap",
    defaults = {
        enabled = true,
        sound = "alarm3",
        exactTarget = true,
    },
    options = {
        { key = "sound", kind = "sound", label = "Sound when Sap fades" },
        { key = "exactTarget", kind = "toggle", label = "Exact Sap timer on the target, timed by the client" },
    },
})

-- slots[i] = { guid, key, name, spellID, startedAt, expires, duration }: key is the GUID's DR key, nil for a mob;
-- startedAt and expires are GetTime() seconds, duration the length of the row's bar. All plain.
local slots = {}
-- Units that can show a sapped target out of combat: the target and every nameplate on screen.
local units = { target = true }
local settings, rows, targetRow, tracker, events, plates, gate, ticker

-- A new Sap on a sapped GUID refreshes its slot; on a third GUID it takes the oldest slot.
local function place(slot)
    local at = #slots + 1
    for i, other in ipairs(slots) do
        if other.guid == slot.guid then at = i end
    end
    if at > MAX_SLOTS then
        at = 1
        for i, other in ipairs(slots) do
            if other.startedAt < slots[at].startedAt then at = i end
        end
    end
    slots[at] = slot
end

local function unitWith(guid)
    for unit in pairs(units) do
        local other = UnitGUID(unit)
        if not Secret.Is(other) and other == guid then return unit end
    end
end

-- What a unit with the slot's GUID says of the Sap: false when it plainly has none, the aura when it is the player's
-- and its end reads, nil when nothing is known: no such unit in sight, a read the client refuses, a secret answer, or
-- another rogue's Sap.
local function look(slot)
    local unit = unitWith(slot.guid)
    if not unit then return nil end
    local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, slot.spellID)
    if not ok or Secret.Is(aura) then return nil end
    if aura == nil then return false end
    local mine, expires = aura.isFromPlayerOrPlayerPet, aura.expirationTime
    if Secret.Is(mine) or Secret.Is(expires) or not mine or type(expires) ~= "number" or expires <= 0 then return nil end
    return aura
end

-- The target's slot hides while the client's own row for the target's Sap is live; a secret target GUID hides none.
-- It runs on every target change, and after every gate event: the client's row turns live once the gate lets it be
-- built, at the end of a match or an encounter, and the slot's row must hide in the same moment.
local function render()
    local hidden
    if targetRow and targetRow:Live() then
        hidden = UnitGUID("target")
        if Secret.Is(hidden) then hidden = nil end
    end
    for i, row in ipairs(rows) do
        local slot = slots[i]
        if slot and slot.guid ~= hidden then row:SetTimer(slot.name, slot.expires, slot.duration) else row:Clear() end
    end
end

-- The aura's end corrects the slot, and the DR window with it.
local function correct(slot, aura)
    slot.expires = aura.expirationTime
    local duration = aura.duration
    if not Secret.Is(duration) and type(duration) == "number" and duration > 0 then slot.duration = duration end
    if slot.key then tracker:Ended(slot.key, CATEGORY, slot.startedAt, slot.expires) end
end

local function tick()
    local now = GetTime()
    local verify = platform.Gate.Allows("auraRead")
    for i = #slots, 1, -1 do
        local slot = slots[i]
        local seen
        if verify and now - slot.startedAt >= SETTLE then seen = look(slot) end
        if seen then correct(slot, seen) end
        if seen == false or now >= slot.expires then
            if seen == false and slot.key then tracker:Ended(slot.key, CATEGORY, slot.startedAt, now) end
            table.remove(slots, i)
            platform.Sound.Play(settings.sound)
        end
    end
    render()
    if #slots == 0 then
        ticker:Cancel()
        ticker = nil
    end
end

-- Every Sap and Gouge on the target counts towards DR; a Sap also takes a slot for as long as DR leaves it. A secret
-- spell ID cannot be told from any other cast, so it passes silently: a message would follow every cast.
local function onCast(_, _, spellID)
    if Secret.Is(spellID) or Diminish.Category(spellID) ~= CATEGORY then return end
    local now = GetTime()
    local key = Diminish.Key("target", false)
    local share = 1
    if key then share = tracker:Apply(key, spellID, now) end
    if not data.sapDurations[spellID] then return end
    local guid = UnitGUID("target")
    if Secret.Is(guid) then
        print("|cffffd100RogueUI|r Sap: the client hides the target's GUID, so no timer started")
        return
    end
    -- Immune: the Sap lands nothing, and a Sap still on the target keeps its slot.
    if not guid or share == 0 then return end
    local name = UnitName("target")
    if Secret.Is(name) or not name then name = "Target" end
    local duration = data.sapDurations[spellID] * share
    place({ guid = guid, key = key, name = name, spellID = spellID, startedAt = now, expires = now + duration,
        duration = duration })
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    render()
end

-- Two rows of the timer list, one per slot, with Sap's icon; the name on a row is its target's.
local function newRows()
    local list = ui.TimerList("timers")
    local icon = C_Spell.GetSpellTexture(data.spells.sap[1])
    local made = {}
    for i = 1, MAX_SLOTS do
        made[i] = list:Row("sap" .. i, { order = ORDER + i, kind = "sap", icon = icon })
    end
    return made
end

-- The client's row for your Sap on the target, above the slots' rows.
local function newTargetRow()
    return ui.TimerList("timers"):AuraRow("sapTarget", {
        order = ORDER, unit = "target", filter = "HARMFUL|PLAYER", spellIDs = data.spells.sap, kind = "sap",
    })
end

function Sap:OnEnable(db)
    rows = rows or newRows()
    targetRow = targetRow or newTargetRow()
    tracker = Diminish.Tracker()
    for _, row in ipairs(rows) do row:SetEnabled(true) end
    self:OnSettings(db)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast, PLAYER_TARGET_CHANGED = render }, "player")
    plates = ui.anchors.Nameplates.Watch({
        added = function(unit) units[unit] = true end,
        removed = function(unit) units[unit] = nil end,
    })
    gate = platform.Gate.OnChange(render)
end

function Sap:OnSettings(db)
    settings = db
    targetRow:SetEnabled(db.exactTarget)
    render()
end

function Sap:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if gate then gate.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    slots, units = {}, { target = true }
    if targetRow then targetRow:SetEnabled(false) end
    if rows then
        render()
        for _, row in ipairs(rows) do row:SetEnabled(false) end
    end
end
