-- CC on the target's portrait: one big icon for the crowd control on the target, picked by the client's own
-- CROWD_CONTROL filter, from anyone or only from the player.
local _, ns = ...
local ui = ns.ui

local CcPortrait = ns.platform.Feature("cc-portrait", {
    title = "CC on Portrait",
    icon = { spell = ns.data.spells.kidneyShot[1] },
    description = "The crowd control on your target, big over its portrait, with its time. You see whether your Sap,"
        .. " Blind or Gouge still holds, or someone else's stun, before you hit and break it.",
    defaults = {
        enabled = true,
        onlyMine = false,
        place = "portrait",
        layout = { point = { "CENTER", "UIParent", "CENTER", 0, 160 } },
    },
    options = {
        { key = "onlyMine", kind = "toggle", label = "Only my crowd control" },
        { key = "place", kind = "select", label = "Position", values = {
            { value = "portrait", label = "On the target portrait" },
            { value = "screen", label = "Separate on screen" },
        } },
    },
})

local icon
local warned = false

-- A unit frame addon can take the client's target frame away; the icon then stands on the screen, said once.
local function place(db, title)
    if db.place == "portrait" and ui.anchors.Portrait(icon) then return end
    ui.anchors.Screen(icon, db.layout, title)
    if db.place == "portrait" and not warned then
        warned = true
        print("|cffffd100RogueUI|r CC on Portrait: no target frame, so the icon stands on its own. To move it: /rui unlock")
    end
end

function CcPortrait:OnEnable(db)
    icon = icon or ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big" })
    self:OnSettings(db)
    icon:Show()
end

function CcPortrait:OnSettings(db)
    icon:SetCandidate(db.onlyMine and { isFromPlayerOrPlayerPet = true } or nil)
    place(db, self.title)
end

function CcPortrait:OnDisable()
    if icon then icon:Hide() end
end
