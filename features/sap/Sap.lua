-- Sap on up to two targets: the client hides aura timers in combat, so each Sap gets a slot keyed by the target's GUID
-- and a timer from your own cast. Out of combat the aura is readable again, and a slot whose Sap broke early leaves.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

local MAX_SLOTS = 2
local WARN_BELOW = 5
-- The aura lands a moment after the cast succeeds, so a younger slot is not checked against it yet.
local SETTLE = 1
local TICK = 0.1
local WIDTH, ROW_HEIGHT, BAR_HEIGHT = 160, 26, 6
-- Bar's Blizzard skin knows only power colors; the timer borrows energy's until Bar has a duration kind there.
local BAR_KIND = "duration"

local Sap = platform.Feature("sap", {
    title = "Sap",
    defaults = {
        enabled = true,
        sound = "alarm3",
        targetIcon = true,
        layout = { point = { "CENTER", "UIParent", "CENTER", -220, 40 } },
    },
    options = {
        { key = "sound", kind = "sound", label = "Звук, когда Sap спал" },
        { key = "targetIcon", kind = "toggle", label = "Иконка Sap на цели с точным таймером" },
    },
})

-- slots[i] = { guid, name, spellID, startedAt, duration }; GetTime() seconds, all plain.
local slots = {}
-- Units that can show a sapped target out of combat: the target and every nameplate on screen.
local units = { target = true }
local settings, root, rows, targetIcon, events, plates, ticker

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

-- True only when a unit with the slot's GUID is in sight and plainly has no Sap. A read the client refuses, or a
-- secret answer, proves nothing.
local function broke(slot)
    local unit = unitWith(slot.guid)
    if not unit then return false end
    local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, slot.spellID)
    return ok and not Secret.Is(aura) and aura == nil
end

local function render(now)
    for i, row in ipairs(rows) do
        local slot = slots[i]
        row:SetShown(slot ~= nil)
        if slot then
            local left = slot.startedAt + slot.duration - now
            row.label:SetText(("Sap: %s %d с"):format(slot.name, math.ceil(left)))
            row.label:SetTone(left < WARN_BELOW and "warn" or "normal")
            row.bar:SetRange(0, slot.duration)
            row.bar:SetValue(left)
        end
    end
end

local function tick()
    local now = GetTime()
    local verify = platform.Gate.Allows("auraRead")
    for i = #slots, 1, -1 do
        local slot = slots[i]
        local over = now >= slot.startedAt + slot.duration
        if over or (verify and now - slot.startedAt >= SETTLE and broke(slot)) then
            table.remove(slots, i)
            platform.Sound.Play(settings.sound)
        end
    end
    render(now)
    if #slots == 0 then
        ticker:Cancel()
        ticker = nil
    end
end

-- A secret spell ID cannot be told from any other cast, so it passes silently: a message would follow every cast.
local function onCast(_, _, spellID)
    if Secret.Is(spellID) or not data.sapDurations[spellID] then return end
    local guid = UnitGUID("target")
    if Secret.Is(guid) then
        print("|cffffd100RogueUI|r Sap: клиент скрыл GUID цели, таймер не запущен")
        return
    end
    if not guid then return end
    local name = UnitName("target")
    if Secret.Is(name) or not name then name = "цель" end
    local now = GetTime()
    place({ guid = guid, name = name, spellID = spellID, startedAt = now, duration = data.sapDurations[spellID] })
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    render(now)
end

local function newRoot()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH, MAX_SLOTS * ROW_HEIGHT)
    rows = {}
    for i = 1, MAX_SLOTS do
        local row = CreateFrame("Frame", nil, frame)
        row:SetSize(WIDTH, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row.bar = ui.Bar(row, { kind = BAR_KIND })
        row.bar:SetSize(WIDTH, BAR_HEIGHT)
        row.bar:SetPoint("BOTTOMLEFT")
        row.label = ui.Label(row, {})
        row.label:SetPoint("CENTER", row.bar, "TOP", 0, 9)
        row:Hide()
        rows[i] = row
    end
    return frame
end

function Sap:OnEnable(db)
    root = root or newRoot()
    ui.anchors.Screen(root, db.layout, self.title)
    root:Show()
    self:OnSettings(db)
    events = platform.Events.Listen({ UNIT_SPELLCAST_SUCCEEDED = onCast }, "player")
    plates = ui.anchors.Nameplates.Watch({
        added = function(unit) units[unit] = true end,
        removed = function(unit) units[unit] = nil end,
    })
end

function Sap:OnSettings(db)
    settings = db
    if db.targetIcon and not targetIcon then
        targetIcon = ui.AuraIcon(root, { unit = "target", filter = "HARMFUL|PLAYER", spellIDs = data.spells.sap })
        targetIcon:SetPoint("TOPRIGHT", root, "TOPLEFT", -6, 0)
    end
    if targetIcon then targetIcon:SetShown(db.targetIcon) end
end

function Sap:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    slots, units = {}, { target = true }
    if root then
        render(GetTime())
        root:Hide()
    end
end
