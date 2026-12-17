-- Combat indicator: crossed swords beside each enemy nameplate while that unit is in combat.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

-- Interface\Icons\Ability_DualWield, the crossed swords.
local ICON = 132147
local GAP = 2

local CombatIndicator = platform.Feature("combat-indicator", {
    title = "Combat Indicator",
    icon = { file = "Interface\\Icons\\Ability_DualWield" },
    description = "Crossed swords beside the nameplate of every enemy in combat. Sap works only on a target out of"
        .. " combat, and Distract does not turn one in combat, so you see at a glance who you can still Sap or"
        .. " Distract and who is already fighting.",
    defaults = {
        enabled = true,
        side = "LEFT",
        attackableOnly = true,
        size = 16,
    },
    options = {
        { key = "side", kind = "select", label = "Nameplate side", values = {
            { value = "LEFT", label = "Left" },
            { value = "RIGHT", label = "Right" },
            { value = "TOP", label = "Top" },
        } },
        { key = "attackableOnly", kind = "toggle", label = "Only on units you can attack" },
        { key = "size", kind = "range", label = "Icon size", min = 10, max = 40, step = 1 },
    },
})

-- One indicator per nameplate unit token, reused as plates come and go; onScreen holds the tokens with a plate now.
local indicators, onScreen = {}, {}
local settings, events, plates

-- A unit whose attackability the client will not say gets the indicator.
local function wanted(unit)
    if not settings.attackableOnly then return true end
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok or platform.Secret.Is(attackable) then return true end
    return attackable
end

local function show(unit)
    local indicator = indicators[unit] or ui.Indicator(UIParent, { icon = ICON })
    indicators[unit] = indicator
    indicator:SetSize(settings.size, settings.size)
    if wanted(unit) and Nameplates.Attach(indicator, unit, settings.side, GAP) then
        indicator:SetActive(UnitAffectingCombat(unit))
    else
        indicator:Hide()
    end
end

local function changed(unit)
    if onScreen[unit] then show(unit) end
end

function CombatIndicator:OnEnable(db)
    self:OnSettings(db)
    plates = Nameplates.Watch({
        added = function(unit)
            onScreen[unit] = true
            show(unit)
        end,
        removed = function(unit)
            onScreen[unit] = nil
            indicators[unit]:Hide()
        end,
    })
    events = platform.Events.Listen({ UNIT_FLAGS = changed, UNIT_FACTION = changed })
end

function CombatIndicator:OnSettings(db)
    settings = db
    for unit in pairs(onScreen) do show(unit) end
end

function CombatIndicator:OnDisable()
    if plates then plates.Stop() end
    if events then events.Stop() end
    for _, indicator in pairs(indicators) do indicator:Hide() end
    onScreen = {}
end
