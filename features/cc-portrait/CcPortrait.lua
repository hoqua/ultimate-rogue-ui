-- CC on the target: one big icon for the crowd control on the target, with the client's own swipe and countdown,
-- picked by the client's CROWD_CONTROL filter, from anyone or only from the player. It stands on the target's body
-- under its nameplate, over the target frame's portrait, or apart on the screen.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

-- How far under the centre of the target's health bar the icon's centre sits before the offset: on the body, clear
-- of the cast bar and of combo points and energy stacked under it.
local BODY = 100

local CcPortrait = platform.Feature("cc-portrait", {
    title = "CC on Target",
    icon = { spell = ns.data.spells.kidneyShot[1] },
    description = "The crowd control on your target, big on its body under the nameplate, or over its portrait, with"
        .. " its time. You see whether your Sap, Blind or Gouge still holds, or someone else's stun, before you hit and"
        .. " break it.",
    defaults = {
        enabled = true,
        onlyMine = false,
        place = "plate",
        offset = { x = 0, y = 0 },
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, 160 } },
    },
    options = {
        { key = "onlyMine", kind = "toggle", label = "Only my crowd control" },
        { key = "place", kind = "select", label = "Position", values = {
            { value = "plate", label = "On the target (nameplate)" },
            { value = "portrait", label = "On the target portrait" },
            { value = "screen", label = "Separate on screen" },
        } },
        { key = "offset", kind = "offset", label = "Offset on the nameplate", min = -150, max = 150 },
    },
})

local icon, settings, events, plates
local warned = false

-- On the target's body the icon follows the target from plate to plate, in combat too, and hides while the target has
-- no plate on the screen. Only the icon's own frame moves: the client's aura button hangs from it, never the reverse.
local function follow()
    if settings.place == "plate" then Nameplates.Attach(icon, "target", "CENTER", BODY, settings.offset) end
end

-- A unit frame addon can take the client's target frame away; the icon then stands on the screen, said once.
local function place(title)
    if settings.place == "plate" then return follow() end
    icon:Show()
    if settings.place == "portrait" and ui.anchors.Portrait(icon) then return end
    ui.anchors.Screen(icon, settings.layout, title)
    if settings.place == "portrait" and not warned then
        warned = true
        print("|cffffd100RogueUI|r " .. title .. ": no target frame, so the icon stands on its own. To move it: /rui unlock")
    end
end

function CcPortrait:OnEnable(db)
    icon = icon or ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big" })
    self:OnSettings(db)
    events = platform.Events.Listen({ PLAYER_TARGET_CHANGED = follow })
    plates = Nameplates.Watch({ added = follow, removed = follow })
end

function CcPortrait:OnSettings(db)
    settings = db
    icon:SetCandidate(db.onlyMine and { isFromPlayerOrPlayerPet = true } or nil)
    place(self.title)
end

function CcPortrait:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    if icon then icon:Hide() end
end
