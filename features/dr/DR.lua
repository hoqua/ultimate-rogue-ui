-- Diminishing returns of your own control on the current target: what your next Cheap Shot, Kidney Shot, Gouge, Sap
-- or Blind will do. Counted from your casts alone by a tracker of the shared model, platform.Diminish: the client's
-- own DR data is off in the open world (C_SpellDiminish.IsSystemSupported() is false) and the combat log is gone.
-- A cast the target's words say missed, dodged or met immunity counts nothing, and damage the target takes ends a Sap
-- on it, as in the sap feature (platform.Strikes). Only battlegrounds, and only player targets.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish

-- What the next control of a category does after one, two and three in the window, in the theme's tones: half still
-- holds, a quarter is risky, immune fails.
local LEVELS = {
    { text = "50%", tone = "normal" },
    { text = "25%", tone = "warn" },
    { text = "immune", tone = "bad" },
}
local CATEGORIES = { "stun", "kidneyShot", "incapacitate", "disorient" }
local TICK = 0.5
-- Each cell is a column as wide as its widest label, "immune", so labels of neighbours never run together.
local ICON, LABEL_HEIGHT, COLUMN = 22, 14, 40

local DR = platform.Feature("dr", {
    title = "Diminishing Returns",
    tab = "on-enemies",
    icon = { spell = data.spells.cheapShot[1] },
    description = "In battlegrounds, how long your next stun lasts, so you do not stun into immunity.",
    defaults = {
        enabled = true,
        anchor = "screen",
        layout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 260, -110 } },
    },
    options = {
        { key = "anchor", kind = "select", label = "Position", values = {
            { value = "screen", label = "On screen" },
            { value = "nameplate", label = "On target nameplate" },
        } },
    },
})

local settings, tracker, row, cells, events, strikes, plates, ticker

local function live()
    local _, kind = IsInInstance()
    return kind == "pvp"
end

local function render()
    local key, now = Diminish.Key("target"), GetTime()
    local x = 0
    for _, category in ipairs(CATEGORIES) do
        local cell = cells[category]
        local count = key and tracker:Count(key, category, now) or 0
        cell:SetShown(count > 0)
        if count > 0 then
            local level = LEVELS[count]
            cell.label:SetText(level.text)
            cell.label:SetTone(level.tone)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", x, 0)
            x = x + COLUMN
        end
    end
end

-- Every target change and every nameplate change moves the row: plates are reused for other units. Every zone change
-- shows or hides it; hidden on the screen, it takes its mover along.
local function refresh()
    if not live() then
        row:Hide()
    elseif settings.anchor == "nameplate" then
        ui.anchors.Nameplates.Attach(row, "target", "RIGHT", 4)
    else
        row:Show()
    end
    render()
end

local function tick()
    if not tracker:Expire(GetTime()) then
        ticker:Cancel()
        ticker = nil
    end
    render()
end

local function onCast(_, _, spellID)
    if not live() or Secret.Is(spellID) or not Diminish.Category(spellID) then return end
    local key = Diminish.Key("target")
    if not key then return end
    local now = GetTime()
    tracker:Apply(key, spellID, now)
    strikes.Cast(function()
        tracker:Revert(key, Diminish.Category(spellID), now)
        render()
    end)
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    render()
end

local function newRow()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(#CATEGORIES * COLUMN, ICON + LABEL_HEIGHT)
    cells = {}
    for _, category in ipairs(CATEGORIES) do
        local cell = CreateFrame("Frame", nil, frame)
        cell:SetSize(COLUMN, ICON + LABEL_HEIGHT)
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
    tracker = Diminish.Tracker()
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_SPELLCAST_SUCCEEDED = onCast,
        PLAYER_TARGET_CHANGED = refresh,
        PLAYER_ENTERING_WORLD = refresh,
        ZONE_CHANGED_NEW_AREA = refresh,
    }, "player")
    strikes = platform.Strikes.Watch(function(id, at)
        tracker:Wounded(id, at)
        render()
    end)
    plates = ui.anchors.Nameplates.Watch({ added = refresh, removed = refresh })
end

function DR:OnSettings(db)
    settings = db
    if db.anchor == "screen" then ui.anchors.Screen(row, db.layout, self.title) end
    refresh()
end

function DR:OnDisable()
    if events then events.Stop() end
    if strikes then strikes.Stop() end
    if plates then plates.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    tracker = Diminish.Tracker()
    if row and settings then render() end
    if row then row:Hide() end
end
