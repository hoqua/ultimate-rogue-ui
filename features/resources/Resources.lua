-- Resources: the energy bar and the combo points, on the screen or on the target's nameplate.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

local ENERGY = Enum.PowerType.Energy
-- What the openers and finishers cost, in energy, for marks on the bar.
local COSTS = { 25, 35, 40, 60 }
local GAP = 2

-- Where the pips sit, by energy placement and then combo placement: in the energy's frame above or below the bar, on
-- the screen in a frame of their own, or on a side of the target's plate. With the energy under the plate, pips meant
-- for under the plate go under the bar.
local PIPS = {
    screen = {
        ["with-energy"] = { "energy", "TOP" },
        ["below-energy"] = { "energy", "BOTTOM" },
        separate = { "screen" },
        ["plate-top"] = { "plate", "TOP" },
        ["plate-bottom"] = { "plate", "BOTTOM" },
    },
    plate = {
        ["with-energy"] = { "energy", "TOP" },
        ["below-energy"] = { "energy", "BOTTOM" },
        separate = { "screen" },
        ["plate-top"] = { "plate", "TOP" },
        ["plate-bottom"] = { "energy", "BOTTOM" },
    },
}
local OTHER_SIDE = { TOP = "BOTTOM", BOTTOM = "TOP" }

local Resources = platform.Feature("resources", {
    title = "Ресурсы",
    defaults = {
        enabled = true,
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, -184 } },
        comboLayout = { point = { "CENTER", "UIParent", "CENTER", 0, -224 } },
        energy = "screen",
        combo = "with-energy",
        costMarks = false,
        text = true,
        width = 180,
        height = 16,
        comboSize = 14,
    },
    options = {
        { key = "energy", kind = "select", label = "Полоса энергии", values = {
            { value = "screen", label = "На экране" },
            { value = "plate", label = "Под плашкой цели" },
        } },
        { key = "combo", kind = "select", label = "Комбо-точки", values = {
            { value = "with-energy", label = "Над полосой энергии" },
            { value = "below-energy", label = "Под полосой энергии" },
            { value = "separate", label = "Отдельно на экране" },
            { value = "plate-top", label = "Над плашкой цели" },
            { value = "plate-bottom", label = "Под плашкой цели" },
        } },
        { key = "costMarks", kind = "toggle", label = "Риски цен приёмов: 25, 35, 40, 60 энергии" },
        { key = "text", kind = "toggle", label = "Число энергии на полосе" },
        { key = "width", kind = "range", label = "Ширина энергии", min = 60, max = 400, step = 5 },
        { key = "height", kind = "range", label = "Высота энергии", min = 6, max = 40, step = 1 },
        { key = "comboSize", kind = "range", label = "Размер комбо-точек", min = 8, max = 32, step = 1 },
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

-- The energy's frame is as big as what it holds: the bar, and the pips above or below it when they go with the energy.
-- The pips' width comes from the theme's spacing, so the frame follows every change of their size, a theme switch too.
-- On a plate in a dungeon the width may read secret; the frame then keeps the bar's width.
local function fit()
    local where = PIPS[settings.energy][settings.combo][1]
    if where == "energy" then
        local width = pips:GetWidth()
        if platform.Secret.Is(width) then width = 0 end
        holder:SetSize(math.max(settings.width, width), settings.height + GAP + settings.comboSize)
    else
        holder:SetSize(settings.width, settings.height)
    end
end

-- Puts whatever follows the target onto its plate. With no target, or a target without a plate, it hides.
local function follow()
    local where, side = unpack(PIPS[settings.energy][settings.combo])
    if settings.energy == "plate" then Nameplates.Attach(holder, "target", "BOTTOM", GAP) end
    if where == "plate" then Nameplates.Attach(pips, "target", side, GAP) end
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
    local where, side = unpack(PIPS[db.energy][db.combo])
    bar:SetMarks(db.costMarks and COSTS or {})
    bar:SetTextShown(db.text)
    bar:SetSize(db.width, db.height)
    pips:SetPipSize(db.comboSize)
    fit()
    bar:ClearAllPoints()
    if where == "energy" then
        bar:SetPoint(OTHER_SIDE[side], holder, OTHER_SIDE[side])
        ui.anchors.Unpin(pips)
        pips:SetParent(holder)
        pips:ClearAllPoints()
        pips:SetPoint(side, holder, side)
        pips:Show()
    else
        bar:SetPoint("CENTER", holder, "CENTER")
    end
    if db.energy == "screen" then
        ui.anchors.Screen(holder, db.layout, self.title)
        holder:Show()
    end
    if where == "screen" then
        ui.anchors.Screen(pips, db.comboLayout, "Комбо-точки")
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
