-- Trackers: the client's own timer for each buff and debuff the rogue keeps up, as bars in the shared timer list, and
-- Death Mark alone and big under the character. The client rings when a tracked buff falls off the player, and, with
-- its own option, when Garrote or Rupture falls off the target.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- order places the entry in the timer list: Slice and Dice first, the debuffs on the target, then the cooldown buffs;
-- Sap's rows come after them. Every entry's bar wears the theme's kind of its own id. big puts the entry apart, as one
-- big icon. sound names the option whose preset rings when the aura falls off: "sound" for the buffs on the player,
-- "targetSound" for the bleeds on the target.
-- AddAuraSound keys a sound by unit token and spell ID alone (UnitAuraSoundInfo in UnitConstantsDocumentation.lua of
-- the live client; the Forever docs name the type without its fields). It has no caster or aura filter, so another
-- rogue's Garrote falling off the target rings too, while the bar shows only the player's. Nothing in the client
-- source says whether "Removed" on "target" fires when the target changes, so the target sound has an option of its
-- own, apart from the buff sound: a target switch may ring it, or it may never ring. See DESIGN.md, "Звук спадания".
local ENTRIES = {
    { id = "sliceAndDice", label = "Slice and Dice", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.sliceAndDice, sound = "sound", order = 10 },
    { id = "rupture", label = "Rupture", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.rupture, sound = "targetSound", order = 20 },
    { id = "garrote", label = "Garrote", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.garrote, sound = "targetSound", order = 21 },
    { id = "exposeArmor", label = "Expose Armor", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.exposeArmor, order = 22 },
    { id = "adrenalineRush", label = "Adrenaline Rush", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.adrenalineRush, sound = "sound", order = 30 },
    { id = "bladeFlurry", label = "Blade Flurry", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.bladeFlurry, sound = "sound", order = 31 },
    { id = "deathMark", label = "Death Mark", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.deathMark, big = true },
}
-- The side of a big AuraIcon, which deathMarkSize scales.
local BIG = 56

local defaults = {
    enabled = true,
    sound = "alarm3",
    targetSound = "raidWarning",
    deathMarkSize = 56,
    -- Left of the timer list's top. A key of its own: the old deathMarkLayout put it at the top of the screen.
    markLayout = { point = { "CENTER", "UIParent", "CENTER", -168, -160 } },
}
local options = {}
for _, entry in ipairs(ENTRIES) do
    defaults[entry.id] = true
    options[#options + 1] = { key = entry.id, kind = "toggle", label = entry.label }
end
options[#options + 1] = { key = "sound", kind = "sound", label = "Sound when a buff on you fades" }
options[#options + 1] = { key = "targetSound", kind = "sound", label = "Sound when a debuff on the target fades" }
options[#options + 1] = { key = "deathMarkSize", kind = "range", label = "Death Mark size", min = 32, max = 112, step = 4 }

local Trackers = platform.Feature("trackers", {
    title = "Timers",
    icon = { spell = data.spells.sliceAndDice[1] },
    description = "Slice and Dice, your bleeds on the target and your cooldowns as bars that run down left of your"
        .. " character, in combat too, with a sound when one falls off, so you refresh them in time. Death Mark gets a"
        .. " big icon of its own under your character.",
    defaults = defaults,
    options = options,
})

-- Timer list rows by entry id, Death Mark's frame and icon.
local rows = {}
local mark, markIcon
-- Fall-off sounds by entry id: { preset, handle }.
local sounds = {}

-- Death Mark's frame sits on the screen at scale 1, so dragging and the saved point ignore the size setting; its
-- content carries the scale. The client shows the icon only while Death Mark is up.
local function newMark(entry)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.content = CreateFrame("Frame", nil, frame)
    frame.content:SetPoint("TOPLEFT")
    frame.content:SetSize(BIG, BIG)
    markIcon = ui.AuraIcon(frame.content, { unit = entry.unit, filter = entry.filter, spellIDs = entry.spells, size = "big" })
    markIcon:SetPoint("TOPLEFT")
    return frame
end

local function layout(db)
    local list = ui.TimerList("timers")
    for _, entry in ipairs(ENTRIES) do
        if entry.big then
            mark = mark or newMark(entry)
            local scale = db.deathMarkSize / BIG
            mark.content:SetScale(scale)
            mark:SetSize(BIG * scale, BIG * scale)
            mark:SetShown(db[entry.id])
        else
            rows[entry.id] = rows[entry.id] or list:AuraRow(entry.id, {
                order = entry.order, unit = entry.unit, filter = entry.filter, spellIDs = entry.spells, kind = entry.id,
            })
            rows[entry.id]:SetEnabled(db[entry.id])
        end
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
    self:OnSettings(db)
    ui.anchors.Screen(mark, db.markLayout, "Death Mark")
end

function Trackers:OnSettings(db)
    layout(db)
    syncSounds(db)
end

function Trackers:OnDisable()
    syncSounds(nil)
    for _, row in pairs(rows) do row:SetEnabled(false) end
    if mark then mark:Hide() end
end
