-- Resources: the player's energy bar.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local ENERGY = Enum.PowerType.Energy

local Resources = platform.Feature("resources", {
    title = "Ресурсы",
    defaults = {
        enabled = true,
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, -180 } },
        width = 180,
        height = 14,
    },
})

local bar, events

-- Energy is secret even out of combat, so it goes into the bar unread.
local function update()
    bar:SetRange(0, UnitPowerMax("player", ENERGY))
    bar:SetValue(UnitPower("player", ENERGY))
end

function Resources:OnEnable(db)
    bar = bar or ui.Bar(UIParent, { kind = "energy", text = true })
    ui.anchors.Screen(bar, db.layout, self.title)
    self:OnSettings(db)
    bar:Show()
    events = platform.Events.Listen({
        UNIT_POWER_FREQUENT = update,
        UNIT_MAXPOWER = update,
        PLAYER_ENTERING_WORLD = update,
    }, "player")
    update()
end

function Resources:OnSettings(db)
    bar:SetSize(db.width, db.height)
end

function Resources:OnDisable()
    events.Stop()
    bar:Hide()
end
