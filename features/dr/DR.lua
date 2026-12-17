-- Diminishing returns of your own control on the current target: what your next Cheap Shot, Kidney Shot, Gouge, Sap
-- or Blind will do. Counted from your casts alone by a tracker of the shared model, platform.Diminish: the client's
-- own DR data is off in the open world (C_SpellDiminish.IsSystemSupported() is false) and the combat log is gone.
-- Mobs have no DR, so the feature shows and counts only in a battleground, unless the player counts mobs too: then
-- everywhere. WoW Forever has no arena.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret, Diminish = platform.Secret, platform.Diminish

-- What the next control of a category does after one, two and three in the window.
local LEVELS = {
    { text = "50%", tone = "good" },
    { text = "25%", tone = "warn" },
    { text = "immune", tone = "bad" },
}
local CATEGORIES = { "stun", "kidneyShot", "incapacitate", "disorient" }
local TICK = 0.5
-- Each cell is a column as wide as its widest label, "immune", so labels of neighbours never run together.
local ICON, LABEL_HEIGHT, COLUMN = 22, 14, 40

local DR = platform.Feature("dr", {
    title = "Diminishing Returns",
    icon = { spell = data.spells.cheapShot[1] },
    description = "On players, the same kind of control lasts half as long the second time, a quarter the third, and"
        .. " then not at all until 18 seconds pass. This shows what your next Cheap Shot, Kidney Shot, Gouge, Sap or"
        .. " Blind will do on your target, counted from your own casts, so you do not waste a stun on an immune player.",
    defaults = {
        enabled = true,
        npcs = false,
        anchor = "screen",
        layout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 260, -110 } },
    },
    options = {
        { key = "npcs", kind = "toggle", label = "Show everywhere and count mobs (they have no DR)" },
        { key = "anchor", kind = "select", label = "Position", values = {
            { value = "screen", label = "On screen" },
            { value = "nameplate", label = "On target nameplate" },
        } },
    },
})

local settings, tracker, row, cells, events, plates, ticker

local function keyOf(unit) return Diminish.Key(unit, settings.npcs) end

-- In a battleground, or anywhere while mobs count too.
local function live()
    if settings.npcs then return true end
    local _, kind = IsInInstance()
    return kind == "pvp"
end

local function render()
    local key, now = keyOf("target"), GetTime()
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
    local key = keyOf("target")
    if not key then return end
    tracker:Apply(key, spellID, GetTime())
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
    plates = ui.anchors.Nameplates.Watch({ added = refresh, removed = refresh })
end

function DR:OnSettings(db)
    settings = db
    if db.anchor == "screen" then ui.anchors.Screen(row, db.layout, self.title) end
    refresh()
end

function DR:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
    tracker = Diminish.Tracker()
    if row and settings then render() end
    if row then row:Hide() end
end
