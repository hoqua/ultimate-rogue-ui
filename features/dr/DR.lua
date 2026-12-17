-- Diminishing returns of your own control on the current target: what your next Cheap Shot, Kidney Shot, Gouge, Sap
-- or Blind will do. Counted from your casts alone: the client's own DR data is off in the open world
-- (C_SpellDiminish.IsSystemSupported() is false) and the combat log is gone.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

-- What the next control of a category does after one, two and three applications.
local LEVELS = {
    { text = "50%", tone = "good" },
    { text = "25%", tone = "warn" },
    { text = "иммун", tone = "bad" },
}
local CATEGORIES = { "stun", "kidneyShot", "incapacitate", "disorient" }
local RESET = 18
local TICK = 0.5
local ICON, LABEL_HEIGHT, GAP = 22, 14, 4

-- Full control in seconds by rank, the longest that talents and combo points allow, so a reset never shows early.
-- Classic values: no Forever source lists durations, and Drpulse assumes 6 s for any control it has not seen land
-- (Drpulse/Runtime/Tracker.lua:16). A rank past the list takes its last value.
local LONGEST_BY_RANK = {
    cheapShot = { 4 },
    kidneyShot = { 5, 6 }, -- 5 combo points
    gouge = { 5.5 }, -- 4 s and 1.5 s from Improved Gouge
    blind = { 10 },
}
local longest = {}
for name, ranks in pairs(LONGEST_BY_RANK) do
    for rank, id in ipairs(data.spells[name]) do longest[id] = ranks[math.min(rank, #ranks)] end
end
for id, seconds in pairs(data.sapDurations) do longest[id] = seconds end

local categoryOf = {}
for category, ids in pairs(data.drCategories) do
    for _, id in ipairs(ids) do categoryOf[id] = category end
end

local DR = platform.Feature("dr", {
    title = "Диминишинг",
    defaults = {
        enabled = true,
        npcs = false,
        anchor = "screen",
        layout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 260, -110 } },
    },
    options = {
        { key = "npcs", kind = "toggle", label = "Считать и на мобах (у них диминишинга нет)" },
        { key = "anchor", kind = "select", label = "Где показывать", values = {
            { value = "screen", label = "На экране" },
            { value = "nameplate", label = "На плашке цели" },
        } },
    },
})

-- states[key][category] = { level = 1..3, resetAt = GetTime() seconds }. A category with no state is at full length.
local states = {}
local settings, row, cells, events, plates, ticker

-- The key of a unit's DR: its GUID, or for a player whose GUID the client hides, as in battlegrounds, the full name,
-- which stays readable there (Drpulse/Runtime/Tracking.lua:43-47). Nil for an untracked or unreadable unit.
local function keyOf(unit)
    local isPlayer = UnitIsPlayer(unit)
    if Secret.Is(isPlayer) or not (isPlayer or settings.npcs) then return nil end
    local guid = UnitGUID(unit)
    if not Secret.Is(guid) then return guid end
    if not isPlayer then return nil end
    local name, realm = UnitName(unit)
    if Secret.Is(name) or Secret.Is(realm) or not name then return nil end
    return "name:" .. name .. "-" .. (realm or "")
end

-- A cast on an immune target lands nothing, so it leaves the window alone.
local function apply(key, category, spellID, now)
    local target = states[key] or {}
    local state = target[category] or { level = 0 }
    if state.level == #LEVELS then return end
    state.level = state.level + 1
    state.resetAt = now + longest[spellID] + RESET
    target[category] = state
    states[key] = target
end

local function expire(now)
    for key, target in pairs(states) do
        for category, state in pairs(target) do
            if now >= state.resetAt then target[category] = nil end
        end
        if next(target) == nil then states[key] = nil end
    end
end

local function render()
    local target = states[keyOf("target")] or {}
    local x = 0
    for _, category in ipairs(CATEGORIES) do
        local cell, state = cells[category], target[category]
        cell:SetShown(state ~= nil)
        if state then
            local level = LEVELS[state.level]
            cell.label:SetText(level.text)
            cell.label:SetTone(level.tone)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", x, 0)
            x = x + ICON + GAP
        end
    end
end

-- Every target change and every nameplate change moves the row: plates are reused for other units.
local function refresh()
    if settings.anchor == "nameplate" then ui.anchors.Nameplates.Attach(row, "target", "RIGHT", 4) end
    render()
end

local function tick()
    expire(GetTime())
    if next(states) == nil then
        ticker:Cancel()
        ticker = nil
    end
    render()
end

local function onCast(_, _, spellID)
    if Secret.Is(spellID) or not categoryOf[spellID] then return end
    local key = keyOf("target")
    if not key then return end
    apply(key, categoryOf[spellID], spellID, GetTime())
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    render()
end

local function newRow()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(#CATEGORIES * (ICON + GAP) - GAP, ICON + LABEL_HEIGHT)
    cells = {}
    for _, category in ipairs(CATEGORIES) do
        local cell = CreateFrame("Frame", nil, frame)
        cell:SetSize(ICON, ICON + LABEL_HEIGHT)
        cell.icon = ui.Indicator(cell, { icon = C_Spell.GetSpellTexture(data.drCategories[category][1]), size = ICON })
        cell.icon:SetPoint("TOP")
        cell.icon:SetActive(true)
        cell.label = ui.Label(cell, {})
        cell.label:SetPoint("CENTER", cell.icon, "BOTTOM", 0, -LABEL_HEIGHT / 2)
        cell:Hide()
        cells[category] = cell
    end
    return frame
end

function DR:OnEnable(db)
    row = row or newRow()
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_SPELLCAST_SUCCEEDED = onCast,
        PLAYER_TARGET_CHANGED = refresh,
    }, "player")
    plates = ui.anchors.Nameplates.Watch({ added = refresh, removed = refresh })
end

function DR:OnSettings(db)
    settings = db
    if db.anchor == "screen" then
        ui.anchors.Screen(row, db.layout, self.title)
        row:Show()
    end
    refresh()
end

function DR:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    states = {}
    if row and settings then render() end
    if row then row:Hide() end
end
