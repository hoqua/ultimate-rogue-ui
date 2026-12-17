-- Trackers: the client's own timer for each buff and debuff the rogue keeps up, as bars in the shared timer list, and
-- Death Mark alone and big beside it. The client rings when a tracked aura falls off, each timer with a sound of its
-- own or the timer list's, and each bar wears a color of its own or its theme's.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- order places the entry in the timer list: Slice and Dice first, the debuffs on the target, then the cooldown buffs;
-- Sap's rows come before them. Every entry's bar wears the theme's kind of its own id. big puts the entry apart, as one
-- big icon, with neither sound nor color. Every other entry has three options: its toggle under its id, its sound
-- under id .. "Sound" and its bar color under id .. "Color".
-- AddAuraSound keys a sound by unit token and spell ID alone (UnitAuraSoundInfo in UnitConstantsDocumentation.lua of
-- the live client; the Forever docs name the type without its fields). It has no caster or aura filter, so another
-- rogue's Garrote falling off the target rings too, while the bar shows only the player's. Nothing in the client
-- source says whether "Removed" on "target" fires when the target changes, so each timer's sound is its own: a target
-- switch may ring Rupture, and the player can silence Rupture alone. See DESIGN.md, "Звук спадания".
local ENTRIES = {
    { id = "sliceAndDice", label = "Slice and Dice", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.sliceAndDice, order = 10 },
    { id = "rupture", label = "Rupture", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.rupture, order = 20 },
    { id = "garrote", label = "Garrote", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.garrote, order = 21 },
    { id = "exposeArmor", label = "Expose Armor", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.exposeArmor, order = 22 },
    { id = "adrenalineRush", label = "Adrenaline Rush", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.adrenalineRush, order = 30 },
    { id = "bladeFlurry", label = "Blade Flurry", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.bladeFlurry, order = 31 },
    { id = "deathMark", label = "Death Mark", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.deathMark, big = true },
}
-- The side of a big AuraIcon, which deathMarkSize scales.
local BIG = 56

-- A timer's own sound and color default to nil: the timer list's sound and the theme's color of its kind.
local defaults = {
    enabled = true,
    deathMarkSize = 56,
    -- Left of the timer list's top. A key of its own: the old deathMarkLayout put it at the top of the screen.
    markLayout = { point = { "CENTER", "UIParent", "CENTER", -168, -160 } },
}
local options = {}
-- In the settings window a timer's bar color stands beside its checkbox, its sound on the row below, and Death Mark's
-- size beside its own checkbox.
for _, entry in ipairs(ENTRIES) do
    defaults[entry.id] = true
    options[#options + 1] = { key = entry.id, kind = "toggle", label = entry.label }
    if entry.big then
        options[#options + 1] = { key = "deathMarkSize", kind = "range", label = "Death Mark size", min = 32, max = 112,
            step = 4, beside = entry.id }
    else
        options[#options + 1] = { key = entry.id .. "Color", kind = "color", label = entry.label .. " bar color",
            themeKind = entry.id, beside = entry.id }
        options[#options + 1] = { key = entry.id .. "Sound", kind = "timerSound", label = entry.label .. " sound" }
    end
end

local Trackers = platform.Feature("trackers", {
    title = "Timers",
    icon = { spell = data.spells.sliceAndDice[1] },
    description = "Sap, Slice and Dice, your bleeds on the target and your cooldowns as bars that run down under your"
        .. " character, in combat too, with a sound when one falls off, so you refresh them in time. Sap is timed from"
        .. " your own casts on up to two enemies and shortened by diminishing returns. Death Mark gets a big icon of its"
        .. " own beside them.",
    defaults = defaults,
    options = options,
})

-- Timer list rows by entry id, Death Mark's frame and icon.
local rows = {}
local mark, markIcon
-- Fall-off sounds by entry id: { preset, handle }. The settings while on, and the watch on the timer list's sound.
local sounds = {}
local settings, listSound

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
            rows[entry.id]:SetColor(db[entry.id .. "Color"])
        end
    end
end

-- Brings the fall-off sounds to what db asks for, or to none without db: each shown timer rings its own sound, or the
-- timer list's while its own is nil. Only an entry whose preset changed is registered again, so one option, or the
-- list's sound, leaves the other sounds alone, and an entry never holds two registrations.
local function syncSounds(db)
    local list = ui.TimerList("timers")
    for _, entry in ipairs(ENTRIES) do
        local preset = db and not entry.big and db[entry.id] and list:SoundOf(db[entry.id .. "Sound"]) or false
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
    listSound = ui.TimerList("timers"):OnSoundChange(function() syncSounds(settings) end)
end

function Trackers:OnSettings(db)
    settings = db
    layout(db)
    syncSounds(db)
end

function Trackers:OnDisable()
    if listSound then
        listSound.Stop()
        listSound = nil
    end
    syncSounds(nil)
    for _, row in pairs(rows) do row:SetEnabled(false) end
    if mark then mark:Hide() end
end
