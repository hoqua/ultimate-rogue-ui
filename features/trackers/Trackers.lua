-- Trackers: the client's own timer for each buff and debuff the rogue keeps up, as bars in the shared timer list under
-- the character. The client rings when a tracked aura falls off, each timer with a sound of its own or the timer
-- list's, and each bar wears a color of its own or its theme's.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- order places the entry in the timer list: the bleeds and Death Mark on the target, then Slice and Dice and Expose
-- Armor, then the cooldown buffs; Sap's rows come before them. Every entry's bar wears the theme's kind of its own id.
-- Every entry has three options: its toggle under its id, its sound under id .. "Sound" and its bar color under
-- id .. "Color".
-- Ghostly Strike's row times its permit, the buff the next Ambush or Garrote uses up, so the row goes once one of them
-- is cast; its own dodge buff, 14278, is not timed. The client drops the permit itself, in combat too.
-- AddAuraSound keys a sound by unit token and spell ID alone (UnitAuraSoundInfo in UnitConstantsDocumentation.lua of
-- the live client; the Forever docs name the type without its fields). It has no caster or aura filter, so another
-- rogue's Garrote falling off the target rings too, while the bar shows only the player's. Nothing in the client
-- source says whether "Removed" on "target" fires when the target changes, so each timer's sound is its own: a target
-- switch may ring Rupture, and the player can silence Rupture alone. See DESIGN.md, "Звук спадания".
local ENTRIES = {
    { id = "rupture", label = "Rupture", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.rupture, order = 10 },
    { id = "garrote", label = "Garrote", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.garrote, order = 11 },
    { id = "deathMark", label = "Death Mark", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.deathMark, order = 12 },
    { id = "sliceAndDice", label = "Slice and Dice", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.sliceAndDice, order = 13 },
    { id = "exposeArmor", label = "Expose Armor", unit = "target", filter = "HARMFUL|PLAYER", spells = data.spells.exposeArmor, order = 14 },
    { id = "adrenalineRush", label = "Adrenaline Rush", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.adrenalineRush, order = 15 },
    { id = "bladeFlurry", label = "Blade Flurry", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.bladeFlurry, order = 16 },
    { id = "ghostlyStrike", label = "Ghostly Strike", unit = "player", filter = "HELPFUL|PLAYER", spells = data.spells.ghostlyStrikePermit, order = 17 },
}
local LOW, HIGH, STEP, WIDTH = ui.anchors.Column.Widths()

-- A timer's own sound and color default to nil: the timer list's sound and the theme's color of its kind. The width is
-- the timer list's, Sap's rows too.
local defaults = { enabled = true, width = WIDTH, icons = false }
local options = {
    { key = "width", kind = "range", label = "Width", min = LOW, max = HIGH, step = STEP },
    { key = "icons", kind = "toggle", label = "Icons instead of bars" },
}
-- Each timer's toggle shares a row with its color and sound, which show while the toggle is on.
for _, entry in ipairs(ENTRIES) do
    defaults[entry.id] = true
    local function on(db) return db[entry.id] end
    options[#options + 1] = { key = entry.id, kind = "toggle", label = entry.label }
    options[#options + 1] = { key = entry.id .. "Color", kind = "color", label = entry.label .. " bar color",
        themeKind = entry.id, beside = entry.id,
        shown = function(db) return db[entry.id] and not db.icons end }
    options[#options + 1] = { key = entry.id .. "Sound", kind = "timerSound", label = entry.label .. " sound", beside = entry.id,
        shown = on }
end

local Trackers = platform.Feature("trackers", {
    title = "Timers",
    tab = "timers",
    icon = { spell = data.spells.sliceAndDice[1] },
    description = "Buffs and bleeds count down under you, so you renew them before they drop.",
    defaults = defaults,
    options = options,
})

-- Timer list rows by entry id.
local rows = {}
-- Fall-off sounds by entry id: { preset, handle }. The settings while on, and the watch on the timer list's sound.
local sounds = {}
local settings, listSound

local function layout(db)
    local list = ui.TimerList("timers")
    list:SetWidth(db.width)
    list:SetIcons(db.icons)
    for _, entry in ipairs(ENTRIES) do
        rows[entry.id] = rows[entry.id] or list:AuraRow(entry.id, {
            order = entry.order, unit = entry.unit, filter = entry.filter, spellIDs = entry.spells, kind = entry.id,
        })
        rows[entry.id]:SetEnabled(db[entry.id])
        rows[entry.id]:SetColor(db[entry.id .. "Color"])
    end
end

-- Brings the fall-off sounds to what db asks for, or to none without db: each shown timer rings its own sound, or the
-- timer list's while its own is nil. Only an entry whose preset changed is registered again, so one option, or the
-- list's sound, leaves the other sounds alone, and an entry never holds two registrations.
local function syncSounds(db)
    local list = ui.TimerList("timers")
    for _, entry in ipairs(ENTRIES) do
        local preset = db and db[entry.id] and list:SoundOf(db[entry.id .. "Sound"]) or false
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
end
