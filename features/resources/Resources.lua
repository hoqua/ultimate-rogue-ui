-- Resources: the energy bar and the combo points, on the screen or on the target's nameplate.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

local ENERGY = Enum.PowerType.Energy
-- What the openers and finishers cost, in energy, for marks on the bar.
local COSTS = { 25, 35, 40, 60 }
local GAP = 2

-- Where the pips sit, by combo placement: in the energy's frame above or below the bar, on the screen in a frame of
-- their own, above the target's plate, or in the stack under its cast bar.
local PIPS = {
    ["with-energy"] = { "energy", "TOP" },
    ["below-energy"] = { "energy", "BOTTOM" },
    separate = { "screen" },
    ["plate-top"] = { "plate", "TOP" },
    ["plate-bottom"] = { "below" },
}
-- Under the target's plate the pips come first, then the energy: health bar, cast bar, combo points, energy bar.
local PIPS_ORDER, ENERGY_ORDER = 1, 2
local OTHER_SIDE = { TOP = "BOTTOM", BOTTOM = "TOP" }
-- Where a frame's SetPoint point sits on it, as shares of its width and height from its bottom left corner.
local SHARES = {
    TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
local NO_OFFSET = { x = 0, y = 0 }

local Resources = platform.Feature("resources", {
    title = "Resources",
    icon = { atlas = "uf-roguecp-icon-red" },
    description = "Energy and combo points where your eyes already are: under your character, or on the target's"
        .. " nameplate under its cast bar. You pool energy and count points without looking away from the fight.",
    defaults = {
        enabled = true,
        -- Right under the character, above the timer list; combo points on their own go left of the energy.
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, -88 } },
        comboLayout = { point = { "CENTER", "UIParent", "CENTER", -168, -88 } },
        energy = "screen",
        combo = "with-energy",
        energyOffset = { x = 0, y = 0 },
        comboOffset = { x = 0, y = 0 },
        costMarks = false,
        text = true,
        width = 180,
        height = 16,
        comboSize = 14,
        comboEffect = "theme",
        comboFullGlow = true,
    },
    options = {
        { key = "energy", kind = "select", label = "Energy bar", values = {
            { value = "screen", label = "On screen" },
            { value = "plate", label = "Below target nameplate" },
        } },
        { key = "energyOffset", kind = "offset", label = "Energy bar offset", min = -100, max = 100 },
        { key = "combo", kind = "select", label = "Combo points", values = {
            { value = "with-energy", label = "Above the energy bar" },
            { value = "below-energy", label = "Below the energy bar" },
            { value = "separate", label = "Separate on screen" },
            { value = "plate-top", label = "Above target nameplate" },
            { value = "plate-bottom", label = "Below target nameplate" },
        } },
        { key = "comboOffset", kind = "offset", label = "Combo points offset", min = -100, max = 100 },
        { key = "costMarks", kind = "toggle", label = "Ability cost marks: 25, 35, 40, 60 energy" },
        { key = "text", kind = "toggle", label = "Energy value on the bar" },
        { key = "width", kind = "range", label = "Energy bar width", min = 60, max = 400, step = 5 },
        { key = "height", kind = "range", label = "Energy bar height", min = 6, max = 40, step = 1 },
        { key = "comboSize", kind = "range", label = "Combo point size", min = 8, max = 32, step = 1 },
        { key = "comboEffect", kind = "select", label = "Combo animation", values = {
            { value = "theme", label = "Theme's own" },
            { value = "pop", label = "Pop" },
            { value = "flash", label = "Flash" },
            { value = "ring", label = "Shockwave ring" },
            { value = "shine", label = "Shine sweep" },
            { value = "sparks", label = "Spark burst" },
            { value = "none", label = "None" },
        } },
        { key = "comboFullGlow", kind = "toggle", label = "Glow at full combo points" },
    },
})

-- holder: the energy's frame, the bar in it and the pips too when they go with the energy.
local holder, bar, pips
local settings, events, plates

-- Energy, its cap and the combo points may be secret, so they go into the widgets unread.
local function updateEnergy()
    bar:SetRange(0, UnitPowerMax("player", ENERGY))
    bar:SetValue(UnitPower("player", ENERGY))
end

-- instant for a count that changed without a point gained or spent, such as on a new target.
local function updateCombo(instant)
    pips:SetValue(GetComboPoints("player", "target"), instant)
end

local function updateAll()
    updateEnergy()
    updateCombo(true)
end

-- The energy's frame around what it holds: the bar, and the pips above or below it when they go with the energy, moved
-- by the combo offset. Returns its bottom and top in pixels from the bar's bottom edge, its width, and the pips' bottom
-- and top. The frame stays centred on the bar, so pips moved sideways widen it on both sides. The pips' width comes
-- from the theme's spacing; on a plate in a dungeon it may read secret, and the frame then keeps the bar's width.
local function frameAround(offset)
    local height = settings.height
    local where, side = unpack(PIPS[settings.combo])
    if where ~= "energy" then return 0, height, settings.width end
    local pipsWidth = pips:GetWidth()
    if platform.Secret.Is(pipsWidth) then pipsWidth = 0 end
    local low = side == "TOP" and height + GAP + offset.y or offset.y - GAP - settings.comboSize
    local high = low + settings.comboSize
    return math.min(0, low), math.max(height, high), math.max(settings.width, pipsWidth) + 2 * math.abs(offset.x), low, high
end

-- The energy's frame is as big as what it holds, and follows every change of the pips' size, a theme switch too.
local function fit()
    local bottom, top, width = frameAround(settings.comboOffset)
    holder:SetSize(width, top - bottom)
end

-- The energy's offset for the anchor that pins its frame by point. Pips moved with the energy grow the frame, and
-- the offset takes that up, so the bar stays put and only the pips move.
local function energyNudge(point)
    local share = SHARES[point]
    local bottom, top, width = frameAround(settings.comboOffset)
    local plainBottom, plainTop, plainWidth = frameAround(NO_OFFSET)
    local offset = settings.energyOffset
    return {
        x = offset.x + (share[1] - 0.5) * (width - plainWidth),
        y = offset.y + bottom + share[2] * (top - bottom) - plainBottom - share[2] * (plainTop - plainBottom),
    }
end

-- Puts whatever follows the target onto its plate, moved by its offset. With no target, or a target without a plate,
-- it hides. The stack hangs a frame by its top.
local function follow()
    local where, side = unpack(PIPS[settings.combo])
    if settings.energy == "plate" then
        Nameplates.Below(holder, "target", ENERGY_ORDER, GAP, energyNudge("TOP"))
    end
    if where == "below" then Nameplates.Below(pips, "target", PIPS_ORDER, GAP, settings.comboOffset) end
    if where == "plate" then Nameplates.Attach(pips, "target", side, GAP, settings.comboOffset) end
end

function Resources:OnEnable(db)
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        bar = ui.Bar(holder, { kind = "energy", text = true, flow = true })
        pips = ui.Pips(holder, { count = 5 })
        pips:HookScript("OnSizeChanged", function() if settings then fit() end end)
    end
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_POWER_FREQUENT = function(_, power)
            if power == "COMBO_POINTS" then updateCombo() else updateEnergy() end
        end,
        UNIT_MAXPOWER = updateEnergy,
        PLAYER_ENTERING_WORLD = updateAll,
        COMBO_TARGET_CHANGED = function() updateCombo(true) end,
        PLAYER_TARGET_CHANGED = function()
            follow()
            updateCombo(true)
        end,
    }, "player")
    plates = Nameplates.Watch({ added = follow, removed = follow })
    updateAll()
end

function Resources:OnSettings(db)
    settings = db
    local where, side = unpack(PIPS[db.combo])
    bar:SetMarks(db.costMarks and COSTS or {})
    bar:SetTextShown(db.text)
    bar:SetSize(db.width, db.height)
    pips:SetPipSize(db.comboSize)
    pips:SetEffect(db.comboEffect)
    pips:SetFullGlow(db.comboFullGlow)
    fit()
    bar:ClearAllPoints()
    if where == "energy" then
        -- The bar on one edge of the frame and the pips on the other, each as far in as the other one reaches out.
        local bottom, top, _, low, high = frameAround(db.comboOffset)
        local other = OTHER_SIDE[side]
        bar:SetPoint(other, holder, other, 0, other == "BOTTOM" and -bottom or db.height - top)
        ui.anchors.Unpin(pips)
        pips:SetParent(holder)
        pips:ClearAllPoints()
        pips:SetPoint(side, holder, side, db.comboOffset.x, side == "TOP" and high - top or low - bottom)
        pips:Show()
    else
        bar:SetPoint("CENTER", holder, "CENTER")
    end
    if db.energy == "screen" then
        ui.anchors.Screen(holder, db.layout, self.title, nil, energyNudge(db.layout.point[1]))
        holder:Show()
    end
    if where == "screen" then
        ui.anchors.Screen(pips, db.comboLayout, "Combo Points", nil, db.comboOffset)
        pips:Show()
    end
    follow()
end

function Resources:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if holder then holder:Hide() end
    if pips then pips:Hide() end
end
