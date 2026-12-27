-- Scenarios for who a control lands on (shared/platform/CastTarget.lua) in Diminishing Returns, Sap and Pick Pocket:
-- a /cast [@focus] Blind, [@mouseover] Sap or Pick Pocket counts on the enemy UNIT_SPELLCAST_SENT names, not on the
-- target; a name no unit in sight carries counts nowhere; a name the client keeps secret leaves the target, as before.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local CHEAP_SHOT, BLIND, SAP, PICK_POCKET = 1833, 2094, 11297, 921

local serial = 0
-- The player casts spellID at the unit the client names name in UNIT_SPELLCAST_SENT, and it succeeds.
local function castAt(name, spellID)
    serial = serial + 1
    local guid = "Cast-3-1-1-1-" .. spellID .. "-" .. serial
    wow.fire("UNIT_SPELLCAST_SENT", "player", name, guid, spellID)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spellID)
end
local function says(word) wow.fire("UNIT_COMBAT", "target", word, "", wow.secret("amount"), 1) end
local function enemy(n) return { guid = "Player-1-0000000" .. n, name = "Враг" .. n, player = true } end
local function retarget(unit, token)
    wow.units.target = unit
    wow.target = token
    wow.fire("PLAYER_TARGET_CHANGED")
end
local function plateFor(token, unit)
    wow.units[token] = unit
    wow.plates[token] = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    return wow.plates[token]
end
-- The DR row shown under plate, or nil.
local function drOn(plate)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "cells") and f.parent == plate and f.shown then return f end
    end
end
local function sapRows(ns)
    local list = ns.ui.TimerList("timers")
    return { list.byKey.sap1, list.byKey.sap2 }
end
local function textOf(row) return tostring(row.name.text) .. " " .. tostring(row.time.text) end

-- A Blind through a focus macro counts under the focus's plate, and the target, never controlled, shows nothing. The
-- target's dodge in the cast's window says nothing of a Blind on the focus.
scenario("cast_target_dr_focus_blind", function()
    boot(nil)
    local first = plateFor("nameplate1", enemy(1))
    local second = plateFor("nameplate2", enemy(2))
    retarget(wow.units.nameplate1, "nameplate1")
    wow.units.focus = wow.units.nameplate2
    castAt("Враг2", BLIND)
    says("DODGE")
    local row = drOn(second)
    check(row and row.cells.disorient.shown and row.cells.disorient.label.text.text == "50%",
        "the focus's plate shows Blind at 50%")
    check(not drOn(first), "the target was never controlled: no row under his plate")
    wow.advance(1)
    castAt("Враг1", CHEAP_SHOT)
    check(drOn(first) and drOn(first).cells.stun.shown, "a Cheap Shot on the target counts on the target")
    noErrors("with a focus Blind")
end)

-- A mouseover Sap with no target counts on the enemy under the mouse, a name no unit in sight carries counts nowhere,
-- and a secret name leaves the target, as before.
scenario("cast_target_dr_mouseover_and_strangers", function()
    local ns = boot(nil)
    ns.platform.SetOption("dr", "anchor", "screen")
    local row = h.screenFrame("Diminishing Returns")
    local plate = plateFor("nameplate3", enemy(3))
    wow.units.mouseover = wow.units.nameplate3
    castAt("Враг3", SAP)
    local under = drOn(plate)
    check(not under, "on the screen only the target's row")
    retarget(enemy(3))
    check(row.cells.incapacitate.shown, "the Sap with no target counted on the mouseover enemy")
    retarget(enemy(1))
    castAt("Незнакомец", BLIND)
    check(not row.cells.disorient.shown and wow.liveTimers("dr") == 1, "a name nobody in sight carries: nothing counted")
    castAt(wow.secret("name"), BLIND)
    check(row.cells.disorient.shown, "a secret name: the target, as before")
    castAt("", CHEAP_SHOT)
    check(row.cells.stun.shown, "an empty name: the target")
    wow.units.target = { guid = "Player-1-00000009", name = wow.secret("hidden"), player = true }
    castAt("Враг9", CHEAP_SHOT)
    noErrors("with a mouseover Sap and strangers")
end)

-- A Sap through a focus macro takes a slot named after the focus. In the open world the focus's aura keeps it, so the
-- target, who has no Sap, never ends it as a break with its sound and a false end in DR.
scenario("cast_target_sap_on_the_focus", function()
    local ns = boot({ version = 2, theme = "blizzard", locked = true, features = {} })
    local rows = sapRows(ns)
    retarget(enemy(1))
    wow.units.focus = enemy(2)
    castAt("Враг2", SAP)
    check(textOf(rows[1]) == "Враг2 45", "the slot is the focus's: " .. textOf(rows[1]))
    wow.units.focus.auras = { [SAP] = { expirationTime = wow.now + 45, duration = 45 } }
    wow.advance(2)
    check(rows[1].shown and #wow.sounds == 0, "the target has no Sap, and the focus's slot runs on silent")
    says("WOUND")
    check(rows[1].shown and #wow.sounds == 0, "the target's wound breaks nothing on the focus")
    castAt("Враг2", SAP)
    check(textOf(rows[1]) == "Враг2 22", "the second Sap on the focus is half: " .. textOf(rows[1]))
    check(not rows[2].shown, "and no slot for the target")
    noErrors("with a focus Sap")
end)

-- In a match a mouseover Sap with no target at all takes a slot named after the enemy under the mouse; a Sap at a name
-- no unit in sight carries takes none.
scenario("cast_target_sap_mouseover_in_a_match", function()
    local ns = boot({ version = 2, theme = "blizzard", locked = true, features = {} })
    wow.restrict("PvPMatch", true)
    local rows = sapRows(ns)
    plateFor("nameplate4", enemy(4))
    wow.units.mouseover = wow.units.nameplate4
    castAt("Враг4", SAP)
    check(textOf(rows[1]) == "Враг4 45", "the mouseover enemy's slot: " .. textOf(rows[1]))
    castAt("Незнакомец", SAP)
    check(not rows[2].shown, "a stranger's Sap takes no slot")
    noErrors("with a mouseover Sap")
end)

-- A Sap macro with /targetenemy, pressed again and again, is on another target when the Sap lands: the slot and the DR
-- are still of the enemy the Sap was sent at, and a later press the client refused does not take them over.
scenario("cast_target_sap_lands_after_the_target_changed", function()
    local ns = boot({ version = 2, theme = "blizzard", locked = true, features = {} })
    wow.restrict("PvPMatch", true)
    local rows = sapRows(ns)
    local function hidden(n) return { guid = wow.secret("guid"), name = "Враг" .. n, player = true } end
    plateFor("nameplate1", hidden(1))
    local second = plateFor("nameplate2", hidden(2))
    local standard = { guid = wow.secret("guid"), name = "Horde Battle Standard" }
    plateFor("nameplate3", standard)
    retarget(wow.units.nameplate1, "nameplate1")
    castAt(wow.secret("sent"), SAP)
    wow.advance(1)
    retarget(wow.units.nameplate2, "nameplate2")
    wow.fire("UNIT_SPELLCAST_SENT", "player", wow.secret("sent"), "Cast-second", SAP)
    retarget(standard, "nameplate3")
    wow.fire("UNIT_SPELLCAST_SENT", "player", wow.secret("sent"), "Cast-refused", SAP)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-second", SAP)
    check(rows[1].shown and rows[1].name.text == "Враг1", "the first Sap keeps its row")
    check(rows[2].shown and rows[2].name.text == "Враг2", "the second Sap has a row: " .. textOf(rows[2]))
    local row = drOn(second)
    check(row and row.cells.incapacitate.shown, "and its DR stands under his plate")
    for _, line in ipairs(wow.printed) do
        check(not line:find("hides the target's GUID", 1, true), "no complaint about the Battle Standard")
    end
    noErrors("with a target changed before the Sap landed")
end)

-- Where the client hides both the GUID and the name, Sap says so once a zone, not on every Sap.
scenario("cast_target_sap_hidden_guid_said_once_a_zone", function()
    boot(nil)
    local function told()
        local n = 0
        for _, line in ipairs(wow.printed) do
            if line:find("hides the target's GUID", 1, true) then n = n + 1 end
        end
        return n
    end
    retarget({ guid = wow.secret("guid"), name = wow.secret("name"), player = true })
    castAt(wow.secret("sent"), SAP)
    wow.advance(20)
    castAt(wow.secret("sent"), SAP)
    check(told() == 1, "said once: " .. told())
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    castAt(wow.secret("sent"), SAP)
    castAt(wow.secret("sent"), SAP)
    check(told() == 2, "once more in the next zone: " .. told())
    noErrors("with hidden GUIDs")
end)

-- Pick Pocket through a mouseover macro marks the mob under the mouse, not the target.
scenario("cast_target_pick_pocket_mouseover", function()
    boot(nil)
    local function mob(token, n, name)
        wow.units[token] = { guid = "Creature-0-1-1-1-116-000000000" .. n, name = name, creature = 7 }
        wow.plates[token] = wow.platerPlate({ x = n * 200 })
        wow.fire("NAME_PLATE_UNIT_ADDED", token)
    end
    local function marked(token)
        for _, f in ipairs(wow.all()) do
            if rawget(f, "slash") and f.parent == wow.plates[token] and f.icon.texture == C_Spell.GetSpellTexture(PICK_POCKET)
                and f.shown then
                return true
            end
        end
        return false
    end
    mob("nameplate1", 1, "Defias Pillager")
    mob("nameplate2", 2, "Defias Thug")
    retarget(wow.units.nameplate1, "nameplate1")
    wow.units.mouseover = wow.units.nameplate2
    castAt("Defias Thug", PICK_POCKET)
    check(marked("nameplate2") and not marked("nameplate1"), "the mob under the mouse marked, the target not")
    noErrors("with a mouseover Pick Pocket")
end)
