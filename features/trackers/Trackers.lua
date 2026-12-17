-- Trackers: the client's own timer for each buff and bleed the rogue keeps up, in one row on the screen, and Death Mark
-- alone and big at the top of the screen. The client rings when a tracked buff falls off the player, and, with its own
-- option, when Garrote or Rupture falls off the target.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- size picks the AuraIcon size and the screen group. sound names the option whose preset rings when the aura falls
-- off: "sound" for the buffs on the player, "targetSound" for the bleeds on the target.
-- AddAuraSound keys a sound by unit token and spell ID alone (UnitAuraSoundInfo in UnitConstantsDocumentation.lua of
-- the live client; the Forever docs name the type without its fields). It has no caster or aura filter, so another
-- rogue's Garrote falling off the target rings too, while the icon shows only the player's. Nothing in the client
-- source says whether "Removed" on "target" fires when the target changes, so the target sound has an option of its
-- own, apart from the buff sound: a target switch may ring it, or it may never ring. See DESIGN.md, "Звук спадания".
local ENTRIES = {
    { id = "sliceAndDice", label = "Slice and Dice", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.sliceAndDice, sound = "sound" },
    { id = "adrenalineRush", label = "Adrenaline Rush", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.adrenalineRush, sound = "sound" },
    { id = "bladeFlurry", label = "Blade Flurry", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.bladeFlurry, sound = "sound" },
    { id = "rupture", label = "Rupture", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.rupture, sound = "targetSound" },
    { id = "garrote", label = "Garrote", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.garrote, sound = "targetSound" },
    { id = "exposeArmor", label = "Expose Armor", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.exposeArmor },
    { id = "deathMark", label = "Death Mark", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.deathMark, size = "big" },
}

-- One frame on the screen per icon size: where it is saved, which setting sizes it, and the AuraIcon side it scales.
local GROUPS = {
    normal = { layout = "layout", size = "size", px = 32, title = "Таймеры" },
    big = { layout = "deathMarkLayout", size = "deathMarkSize", px = 56, title = "Death Mark" },
}
local GAP = 4

local defaults = {
    enabled = true,
    sound = "alarm3",
    targetSound = "raidWarning",
    size = 32,
    deathMarkSize = 56,
    layout = { point = { "CENTER", "UIParent", "CENTER", 0, -120 } },
    deathMarkLayout = { point = { "TOP", "UIParent", "TOP", 0, -120 } },
}
local options = {}
for _, entry in ipairs(ENTRIES) do
    defaults[entry.id] = true
    options[#options + 1] = { key = entry.id, kind = "toggle", label = entry.label }
end
options[#options + 1] = { key = "sound", kind = "sound", label = "Звук, когда спал бафф на тебе" }
options[#options + 1] = { key = "targetSound", kind = "sound", label = "Звук, когда спал дебафф на цели" }
options[#options + 1] = { key = "size", kind = "range", label = "Размер иконок", min = 20, max = 64, step = 2 }
options[#options + 1] = { key = "deathMarkSize", kind = "range", label = "Размер Death Mark", min = 32, max = 112, step = 4 }

local Trackers = platform.Feature("trackers", { title = "Таймеры", defaults = defaults, options = options })

local holders, icons = {}, {}
-- Fall-off sounds by entry id: { preset, handle }.
local sounds = {}

-- The holder sits on the screen at scale 1, so dragging and the saved point ignore the size setting; its content
-- carries the scale.
local function holder(key)
    local frame = holders[key]
    if not frame then
        frame = CreateFrame("Frame", nil, UIParent)
        frame.content = CreateFrame("Frame", nil, frame)
        frame.content:SetPoint("TOPLEFT")
        holders[key] = frame
    end
    return frame
end

local function layout(db)
    local counts = {}
    for _, entry in ipairs(ENTRIES) do
        local key = entry.size or "normal"
        local shown = db[entry.id]
        if shown and not icons[entry.id] then
            icons[entry.id] = ui.AuraIcon(holder(key).content, {
                unit = entry.unit, filter = entry.filter, spellIDs = entry.spells, size = entry.size,
            })
        end
        local icon = icons[entry.id]
        if icon then
            icon:SetShown(shown)
            if shown then
                local n = counts[key] or 0
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", n * (GROUPS[key].px + GAP), 0)
                counts[key] = n + 1
            end
        end
    end
    for key, group in pairs(GROUPS) do
        local frame, n = holder(key), counts[key] or 0
        local scale = db[group.size] / group.px
        local width = math.max(n, 1) * (group.px + GAP) - GAP
        frame.content:SetScale(scale)
        frame.content:SetSize(width, group.px)
        frame:SetSize(width * scale, group.px * scale)
        frame:SetShown(n > 0)
    end
end

-- Brings the fall-off sounds to what db asks for, or to none without db. Only an entry whose preset changed is
-- registered again, so one option leaves the other sounds alone, and an entry never holds two registrations.
local function syncSounds(db)
    for _, entry in ipairs(ENTRIES) do
        local preset = db and entry.sound and db[entry.id] and db[entry.sound] or false
        local held = sounds[entry.id]
        if held and held.preset ~= preset then
            held.handle.Stop()
            sounds[entry.id] = nil
        end
        if preset and not sounds[entry.id] then
            sounds[entry.id] = { preset = preset, handle = platform.Sound.OnAuraRemoved(entry.unit, entry.spells, preset) }
        end
    end
end

function Trackers:OnEnable(db)
    for key, group in pairs(GROUPS) do
        ui.anchors.Screen(holder(key), db[group.layout], group.title)
    end
    self:OnSettings(db)
end

function Trackers:OnSettings(db)
    layout(db)
    syncSounds(db)
end

function Trackers:OnDisable()
    syncSounds(nil)
    for _, frame in pairs(holders) do frame:Hide() end
end
