-- CC on the target: a big icon for the crowd control on the target, with the client's own swipe and countdown,
-- picked by the client's CROWD_CONTROL filter, from anyone or only from the player. One icon stands on the enemy's body
-- in the game world, another over the target frame's portrait; each has its own toggle and both may show at once.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Nameplates = ui.anchors.Nameplates

-- How far under the centre of the target's health bar the body icon's centre sits before the offset. The client
-- tells an addon nothing about where a unit's model is on the screen: the nameplate, over the head, is the only point
-- that follows it. So this is an estimate, not a reading: a two-yard humanoid at melee range under a middle camera
-- zoom spans roughly 100 to 150 of the plate's pixels, and its middle lies about this far under the bar. A camera
-- zoomed far out makes the model smaller and puts the icon lower on it; the player fine-tunes with the offset. The
-- icon is the plate's child, so the client's distance scale of the plate shrinks the icon and this distance alike.
local BODY = 100

local CcPortrait = platform.Feature("cc-portrait", {
    title = "CC on Target",
    icon = { spell = ns.data.spells.kidneyShot[1] },
    description = "The crowd control on your target, big on the enemy's body in the game world, and over its portrait"
        .. " if you like, with its time. You see whether your Sap, Blind or Gouge still holds, or someone else's stun,"
        .. " before you hit and break it.",
    defaults = {
        enabled = true,
        onlyMine = false,
        body = true,
        offset = { x = 0, y = 0 },
        portrait = true,
    },
    options = {
        { key = "body", kind = "toggle", label = "On the enemy's body" },
        { key = "offset", kind = "offset", label = "Offset on the body", min = -150, max = 150 },
        { key = "portrait", kind = "toggle", label = "On the target's portrait" },
        { key = "onlyMine", kind = "toggle", label = "Only my crowd control" },
    },
})

-- icons.body and icons.portrait, each made the first time its toggle is on. The portrait's is round: it fills the
-- round portrait.
local icons = {}
local settings, events, plates
local warned = false

local function iconFor(place)
    icons[place] = icons[place] or ui.AuraIcon(UIParent, { unit = "target", filter = "HARMFUL|CROWD_CONTROL", size = "big",
        shape = place == "portrait" and "round" or "square" })
    return icons[place]
end

-- The body icon follows the target from plate to plate, in combat too, and hides while the target has no plate on the
-- screen. Only the icon's own frame moves: the client's aura button hangs from it, never the reverse.
local function follow()
    if settings.body then Nameplates.Attach(icons.body, "target", "CENTER", BODY, settings.offset) end
end

-- A unit frame addon can take the client's target frame away; the portrait icon then has nowhere to stand, said once.
local function placePortrait(title)
    local icon = iconFor("portrait")
    icon:Show()
    if ui.anchors.Portrait(icon) then return end
    icon:Hide()
    if not warned then
        warned = true
        print("|cffffd100RogueUI|r " .. title .. ": no target frame, so no icon on the portrait. The icon on the"
            .. " enemy's body shows while \"On the enemy's body\" is on.")
    end
end

function CcPortrait:OnEnable(db)
    self:OnSettings(db)
    events = platform.Events.Listen({ PLAYER_TARGET_CHANGED = follow })
    plates = Nameplates.Watch({ added = follow, removed = follow })
end

function CcPortrait:OnSettings(db)
    settings = db
    if db.body then
        iconFor("body")
        follow()
    elseif icons.body then
        icons.body:Hide()
    end
    if db.portrait then
        placePortrait(self.title)
    elseif icons.portrait then
        icons.portrait:Hide()
    end
    for _, icon in pairs(icons) do
        icon:SetCandidate(db.onlyMine and { isFromPlayerOrPlayerPet = true } or nil)
    end
end

function CcPortrait:OnDisable()
    if events then events.Stop() end
    if plates then plates.Stop() end
    for _, icon in pairs(icons) do icon:Hide() end
end
