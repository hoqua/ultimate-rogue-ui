-- Diminishing returns of your own control on every enemy player: what your next Cheap Shot, Kidney Shot, Gouge, Sap or
-- Blind does to him, and in how many seconds it lasts in full again. Counted from your casts alone by a tracker of the
-- shared model, platform.Diminish: in combat on Forever the client gives no other evidence (DESIGN.md, «Диминишинг»).
-- A cast the target's words say missed counts nothing, IMMUNE with one control short of immunity in the window says a
-- control you never saw filled it, and damage the target takes ends a Sap on it (platform.Strikes). Players only, in
-- battlegrounds, duels and the open world alike: mobs have no DR.
-- A cell per category: its icon edged in the tone of the next level, the seconds to the reset on it, the level under
-- it, the icon crossed out while the enemy is immune. Shown under every enemy's nameplate, under the target's alone, or
-- for the target on the screen.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish
local Nameplates = ui.anchors.Nameplates

-- What the next control of a category does after one, two and three in the window, in the theme's tones: half still
-- holds, a quarter is risky, immune fails.
local LEVELS = {
    { text = "50%", tone = "normal" },
    { text = "25%", tone = "warn" },
    { text = "immune", tone = "bad" },
}
local CATEGORIES = { "stun", "kidneyShot", "incapacitate", "disorient" }
local TICK = 0.25
-- Each cell is a column as wide as its widest label, "immune", so labels of neighbours never run together.
local ICON, LABEL_HEIGHT, COLUMN = 22, 12, 40
-- On a plate the row joins the stack under the cast bar, after the plate's energy and combo points (orders 1 and 2) and
-- Pick Pocket's mark (3), clear of the marks beside and above the health bar. Its gap lets the edges of the cells, which
-- reach 3 pixels out in the Blizzard theme, at most touch the edge of the part above.
local ORDER, GAP = 4, 6

local DR = platform.Feature("dr", {
    title = "Diminishing Returns",
    tab = "on-enemies",
    icon = { spell = data.spells.cheapShot[1] },
    description = "How long your next stun or Blind lasts on each enemy, so you never stun into immunity.",
    defaults = {
        enabled = true,
        anchor = "plates",
        layout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 260, -110 } },
    },
    options = {
        { key = "anchor", kind = "select", label = "Position", values = {
            { value = "plates", label = "On enemy nameplates" },
            { value = "nameplate", label = "On target nameplate" },
            { value = "screen", label = "On screen" },
        } },
    },
})

-- targetRow shows the target's DR on the screen or on its plate; plateRows[unit] each enemy's on its own plate, rows
-- that plates let go wait in spare. units holds every nameplate unit on screen.
local settings, tracker, targetRow, events, strikes, plates, ticker
local plateRows, spare, units = {}, {}, {}

local function newRow()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(#CATEGORIES * COLUMN, ICON + LABEL_HEIGHT)
    frame.cells = {}
    for _, category in ipairs(CATEGORIES) do
        local cell = CreateFrame("Frame", nil, frame)
        cell:SetSize(COLUMN, ICON + LABEL_HEIGHT)
        cell.icon = ui.Indicator(cell, { icon = C_Spell.GetSpellTexture(data.drCategories[category][1]), size = ICON })
        cell.icon:SetPoint("TOP")
        cell.icon:SetActive(true)
        cell.edge = ui.IconEdge(cell.icon)
        cell.time = ui.Label(cell.icon, {})
        cell.time:SetPoint("CENTER")
        cell.time:SetFrameLevel(cell.icon:GetFrameLevel() + 7)
        cell.label = ui.Label(cell, {})
        cell.label:SetPoint("CENTER", cell.icon, "BOTTOM", 0, -LABEL_HEIGHT / 2)
        cell:Hide()
        frame.cells[category] = cell
    end
    return frame
end

-- Fills row with the DR of key at now, each live category in a cell packed from the left. Returns how many show. A row
-- in a plate's stack is as wide as its cells, so it stands centred under the plate.
local function fill(row, key, now)
    local shown = 0
    for _, category in ipairs(CATEGORIES) do
        local cell = row.cells[category]
        local count = key and tracker:Count(key, category, now) or 0
        cell:SetShown(count > 0)
        if count > 0 then
            local level = LEVELS[count]
            cell.label:SetText(level.text)
            cell.label:SetTone(level.tone)
            cell.edge:SetTone(level.tone)
            cell.icon:SetCrossed(count == #LEVELS)
            cell.time:SetText(tostring(math.ceil(tracker:ResetAt(key, category, now) - now)))
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", shown * COLUMN, 0)
            shown = shown + 1
        end
    end
    if settings.anchor ~= "screen" then row:SetWidth(math.max(shown, 1) * COLUMN) end
    return shown
end

local function release(unit)
    local row = plateRows[unit]
    if not row then return end
    plateRows[unit] = nil
    row:Hide()
    spare[#spare + 1] = row
end

-- An enemy on screen with DR gets a row under his plate, any other unit none. A plate goes to another unit when its unit
-- leaves, so every plate change places its unit's row again.
local function place(unit, now)
    local key = settings.anchor == "plates" and Diminish.Key(unit)
    local row = plateRows[unit] or table.remove(spare) or newRow()
    plateRows[unit] = row
    if key and fill(row, key, now) > 0 then
        Nameplates.Below(row, unit, ORDER, GAP)
    else
        release(unit)
    end
end

-- The target's row: on the screen it stays, and its mover with it; under the target's plate it follows the plate; with
-- every plate it is not used.
local function placeTarget(now)
    if settings.anchor == "screen" then
        targetRow:Show()
    elseif settings.anchor == "nameplate" then
        Nameplates.Below(targetRow, "target", ORDER, GAP)
    else
        ui.anchors.Unpin(targetRow)
        targetRow:Hide()
    end
    fill(targetRow, Diminish.Key("target"), now)
end

-- Every count change and setting change places all rows again.
local function refresh()
    local now = GetTime()
    placeTarget(now)
    for unit in pairs(units) do place(unit, now) end
end

-- The time on every cell; a row whose windows all closed goes. The ticker stops once no window is open.
local function tick()
    local now = GetTime()
    local open = tracker:Expire(now)
    fill(targetRow, Diminish.Key("target"), now)
    for unit, row in pairs(plateRows) do
        if fill(row, Diminish.Key(unit), now) == 0 then release(unit) end
    end
    if not open then
        ticker:Cancel()
        ticker = nil
    end
end

local function onCast(_, _, spellID)
    if Secret.Is(spellID) or not Diminish.Category(spellID) then return end
    local key = Diminish.Key("target")
    if not key then return end
    local now, category = GetTime(), Diminish.Category(spellID)
    tracker:Apply(key, spellID, now)
    strikes.Cast(function(word)
        tracker:Revert(key, category, now)
        if word == "IMMUNE" then tracker:Immune(key, category, now) end
        refresh()
    end)
    ticker = ticker or C_Timer.NewTicker(TICK, tick)
    refresh()
end

function DR:OnEnable(db)
    targetRow = targetRow or newRow()
    tracker = Diminish.Tracker()
    settings = db
    events = platform.Events.Listen({
        UNIT_SPELLCAST_SUCCEEDED = onCast,
        PLAYER_TARGET_CHANGED = function() placeTarget(GetTime()) end,
    }, "player")
    strikes = platform.Strikes.Watch(function(id, at)
        tracker:Wounded(id, at)
        refresh()
    end)
    plates = Nameplates.Watch({
        added = function(unit)
            units[unit] = true
            place(unit, GetTime())
            placeTarget(GetTime())
        end,
        removed = function(unit)
            units[unit] = nil
            release(unit)
            placeTarget(GetTime())
        end,
    })
    self:OnSettings(db)
end

function DR:OnSettings(db)
    settings = db
    if db.anchor == "screen" then
        targetRow:SetWidth(#CATEGORIES * COLUMN)
        ui.anchors.Screen(targetRow, db.layout, self.title)
    end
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
    for unit in pairs(plateRows) do release(unit) end
    units = {}
    if targetRow then targetRow:Hide() end
end
