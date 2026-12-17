-- Resources: the energy bar with ability-cost marks and the combo points, on the screen or on the target's nameplate.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

local ENERGY = Enum.PowerType.Energy
-- UnitPowerMax may be secret, so the marks sit on a plain 100, the energy cap the costs are counted against.
local MARKS, MARKS_MAX = { 25, 35, 40, 60 }, 100
local GAP = 2

-- Where the pips sit, by energy placement and then combo placement: on a side of the energy bar, on the screen,
-- or on a side of the target's plate. With the energy under the plate, pips meant for under the plate go under it.
local PIPS = {
    screen = {
        ["with-energy"] = { "energy", "TOP" },
        separate = { "screen" },
        ["plate-top"] = { "plate", "TOP" },
        ["plate-bottom"] = { "plate", "BOTTOM" },
    },
    plate = {
        ["with-energy"] = { "energy", "TOP" },
        separate = { "screen" },
        ["plate-top"] = { "plate", "TOP" },
        ["plate-bottom"] = { "energy", "BOTTOM" },
    },
}
local FACING = { TOP = { "BOTTOM", GAP }, BOTTOM = { "TOP", -GAP } }

local Resources = platform.Feature("resources", {
    title = "Ресурсы",
    defaults = {
        enabled = true,
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, -180 } },
        comboLayout = { point = { "CENTER", "UIParent", "CENTER", 0, -150 } },
        energy = "screen",
        combo = "with-energy",
        marks = true,
        text = true,
        width = 180,
        height = 14,
        comboWidth = 100,
        comboHeight = 8,
    },
    options = {
        { key = "energy", kind = "select", label = "Полоса энергии", values = {
            { value = "screen", label = "На экране" },
            { value = "plate", label = "Под плашкой цели" },
        } },
        { key = "combo", kind = "select", label = "Комбо-точки", values = {
            { value = "with-energy", label = "Над полосой энергии" },
            { value = "separate", label = "Отдельно на экране" },
            { value = "plate-top", label = "Над плашкой цели" },
            { value = "plate-bottom", label = "Под плашкой цели" },
        } },
        { key = "marks", kind = "toggle", label = "Метки цен: 25, 35, 40, 60 энергии" },
        { key = "text", kind = "toggle", label = "Число энергии на полосе" },
        { key = "width", kind = "range", label = "Ширина энергии", min = 60, max = 400, step = 5 },
        { key = "height", kind = "range", label = "Высота энергии", min = 4, max = 40, step = 1 },
        { key = "comboWidth", kind = "range", label = "Ширина отдельных комбо-точек", min = 30, max = 300, step = 5 },
        { key = "comboHeight", kind = "range", label = "Высота комбо-точек", min = 4, max = 30, step = 1 },
    },
})

local bar, text, pips
local settings, events, plates

-- Energy and combo points may be secret, so they go into the widgets unread.
local function update()
    local energy = UnitPower("player", ENERGY)
    bar:SetRange(0, UnitPowerMax("player", ENERGY))
    bar:SetValue(energy)
    text:SetText(energy)
    pips:SetValue(GetComboPoints("player", "target"))
end

-- Puts whatever follows the target onto its plate. With no target, or a target without a plate, it hides.
local function follow()
    local where, side = unpack(PIPS[settings.energy][settings.combo])
    if settings.energy == "plate" then
        local room = side == "TOP" and where == "energy" and settings.comboHeight + GAP or 0
        Nameplates.Attach(bar, "target", "BOTTOM", GAP + room)
    end
    if where == "plate" then
        Nameplates.Attach(pips, "target", side, GAP)
    end
end

function Resources:OnEnable(db)
    if not bar then
        bar = ui.Bar(UIParent, { kind = "energy" })
        text = ui.Label(bar, {})
        text:SetPoint("CENTER")
        text:SetFrameLevel(bar:GetFrameLevel() + 5)
        pips = ui.Pips(UIParent, { count = 5 })
    end
    self:OnSettings(db)
    events = platform.Events.Listen({
        UNIT_POWER_FREQUENT = update,
        UNIT_MAXPOWER = update,
        PLAYER_ENTERING_WORLD = update,
        COMBO_TARGET_CHANGED = update,
        PLAYER_TARGET_CHANGED = function()
            follow()
            update()
        end,
    }, "player")
    plates = Nameplates.Watch({ added = follow, removed = follow })
    update()
end

function Resources:OnSettings(db)
    settings = db
    bar:SetSize(db.width, db.height)
    bar:SetMarks(db.marks and MARKS or {}, MARKS_MAX)
    text:SetShown(db.text)
    if db.energy == "screen" then
        ui.anchors.Screen(bar, db.layout, self.title)
        bar:Show()
    end
    local where, side = unpack(PIPS[db.energy][db.combo])
    if where == "energy" then
        ui.anchors.Unpin(pips)
        pips:SetParent(bar)
        pips:ClearAllPoints()
        pips:SetPoint(FACING[side][1], bar, side, 0, FACING[side][2])
        pips:SetSize(db.width, db.comboHeight)
        pips:Show()
    else
        pips:SetSize(db.comboWidth, db.comboHeight)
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
    if bar then bar:Hide() end
    if pips then pips:Hide() end
end
