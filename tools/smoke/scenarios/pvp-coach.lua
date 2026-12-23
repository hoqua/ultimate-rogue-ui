-- PvP Coach, a trial: the reason of a refused press over the column for a second, in combat too; how to beat an enemy
-- player's class while it reads, out of combat; and at a battleground's gates or on demand, what is missing.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local NO_ENERGY = 3
-- A game error the client names, but not a refused press.
local INVENTORY_FULL = 40
local VANISH, BLIND, SPRINT, EVASION, KICK = 1856, 2094, 2983, 5277, 1766
local GREATER_INSIGNIA = 274445
local POTION, BANDAGE = 929, 1251

local function flash() return h.screenFrame("Failed Press") end
local function box() return h.screenFrame("PvP Coach") end
local function said(label) return label.text.text end
local function lines(frame)
    local out = {}
    for _, line in ipairs(frame.lines) do
        if said(line) ~= "" then out[#out + 1] = said(line) end
    end
    return out
end

local function target(unit)
    wow.units.target = unit
    wow.fire("PLAYER_TARGET_CHANGED")
end

-- Boots a new player and turns the coach on: it starts off.
local function bootOn()
    local ns = boot(nil)
    ns.platform.SetEnabled("pvp-coach", true)
    return ns
end

local function fight(on)
    wow.combat = on
    wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

-- A rogue ready for a battleground: the five spells known, each on a bound key, Vanish through a macro; the PvP
-- trinket worn; a healing potion and a bandage in the bags.
local function ready()
    for _, id in ipairs({ VANISH, BLIND, SPRINT, EVASION, KICK }) do wow.known[id] = true end
    wow.actions[1] = { "spell", KICK }
    wow.actions[2] = { "spell", SPRINT }
    wow.actions[27] = { "spell", EVASION }
    wow.actions[74] = { "spell", BLIND }
    wow.actions[5] = { "macro", 12 }
    wow.macroSpells[12] = VANISH
    for _, command in ipairs({ "ACTIONBUTTON1", "ACTIONBUTTON2", "ACTIONBUTTON5", "MULTIACTIONBAR3BUTTON3" }) do
        wow.bindings[command] = "K"
    end
    wow.equipped[13] = GREATER_INSIGNIA
    wow.itemNames[POTION] = "Healing Potion"
    wow.itemNames[BANDAGE] = "Linen Bandage"
    wow.bags[0] = { POTION, BANDAGE }
end

scenario("pvp_coach_flash_names_the_refused_press", function()
    local ns = bootOn()
    wow.gameErrors[INVENTORY_FULL] = "ERR_INV_FULL"
    local frame = flash()
    check(frame and not frame:IsShown(), "nothing until a press fails")
    fight(true)
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    check(frame:IsShown() and said(frame.label) == "No energy", "in combat, the reason in a word or two")
    check(frame.label.tone == "bad", "in the theme's bad tone")
    wow.advance(0.6)
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    wow.advance(0.6)
    check(frame:IsShown(), "a second refusal keeps it a second more")
    wow.advance(0.5)
    check(not frame:IsShown(), "gone a second after the last")
    wow.fire("UI_ERROR_MESSAGE", INVENTORY_FULL, "Inventory is full.")
    check(not frame:IsShown(), "an error that is no refused press shows nothing")
    wow.fire("UI_ERROR_MESSAGE", 999, ERR_OUT_OF_ENERGY)
    check(frame:IsShown() and said(frame.label) == "No energy", "an error the client does not name, by its text")
    -- The client fills the name in where its string has %s.
    wow.fire("UI_ERROR_MESSAGE", 999, "Missing reagent: Flash Powder")
    check(said(frame.label) == "No reagent", "a missing reagent, by the text before its name")
    wow.fire("UI_ERROR_MESSAGE", 999, "Must have a Dagger equipped in the main hand")
    check(said(frame.label) == "Wrong weapon", "the wrong weapon, by the text before its kind")
    wow.advance(1.1)
    local secret = wow.secret("message")
    wow.fire("UI_ERROR_MESSAGE", wow.secret("errorType"), secret)
    check(frame:IsShown() and said(frame.label) == secret, "a secret error: the client's own text, compared with nothing")
    wow.advance(1.1)
    ns.platform.SetOption("pvp-coach", "flash", false)
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    check(not frame:IsShown(), "off: no flash")
    noErrors("flashing")
end)

scenario("pvp_coach_tips_on_enemy_players_out_of_combat", function()
    local ns = bootOn()
    local frame = box()
    target({ name = "Jaina", player = true, class = "MAGE" })
    check(frame:IsShown() and said(frame.heading) == "How to beat a Mage", "an enemy Mage: how to beat a Mage")
    check(#lines(frame) == 5 and lines(frame)[1]:find("Sap him first", 1, true), "five tips, from the rogue's side")
    target(nil)
    check(not frame:IsShown(), "no target: gone")
    target({ name = "Garrosh", player = true, class = wow.secret("class") })
    check(not frame:IsShown(), "a secret class, as in a battleground: nothing")
    target({ name = "Defias Thug", class = "WARRIOR" })
    check(not frame:IsShown(), "an NPC: nothing")
    wow.attackable.target = false
    target({ name = "Friend", player = true, class = "DRUID" })
    check(not frame:IsShown(), "a player you cannot attack: nothing")
    wow.attackable.target = nil
    wow.fire("UNIT_FACTION", "target")
    check(frame:IsShown() and said(frame.heading) == "How to beat a Druid", "a duel starts: he turns attackable")
    fight(true)
    check(not frame:IsShown(), "combat hides the tips")
    target({ name = "Thrall", player = true, class = "SHAMAN" })
    check(not frame:IsShown(), "no tips in combat")
    fight(false)
    check(frame:IsShown() and said(frame.heading) == "How to beat a Shaman", "after combat, the target's tips")
    ns.platform.SetOption("pvp-coach", "tips", false)
    check(not frame:IsShown(), "off: the tips go")
    target({ name = "Jaina", player = true, class = "MAGE" })
    check(not frame:IsShown(), "off: no tips")
    noErrors("tips")
end)

scenario("pvp_coach_gate_check_at_the_gates", function()
    local ns = bootOn()
    local frame = box()
    wow.instanceType = "pvp"
    wow.restricted = true
    wow.fire("ZONE_CHANGED_NEW_AREA")
    check(not frame:IsShown(), "the check waits for the bags and the bars")
    wow.advance(5)
    check(frame:IsShown() and said(frame.heading) == "Gate check", "in a battleground: the gate check")
    local got = table.concat(lines(frame), " | ")
    check(got == "PvP trinket not worn | No healing potion or healthstone | No bandage",
        "a rogue who knows none of the five: the trinket and the bags, got " .. got)
    wow.advance(20)
    check(not frame:IsShown(), "gone after 20 seconds")

    ready()
    wow.fire("ZONE_CHANGED_NEW_AREA")
    wow.advance(6)
    check(not frame:IsShown(), "once per battleground")
    wow.instanceType = "none"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    wow.instanceType = "pvp"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.advance(5)
    check(said(frame.heading) == "Gate check" and table.concat(lines(frame)) == "Nothing missing"
        and frame.lines[1].tone == "good", "ready: nothing missing, in the good tone")

    -- What a rogue forgot: Blind off the bars, Kick on cooldown, the trinket cooling, the potion drunk. Kick's second
    -- rank on the key counts as Kick.
    wow.actions[1] = { "spell", 1767 }
    wow.actions[74] = nil
    wow.cooldowns[KICK] = { start = wow.now, duration = 10 }
    wow.restricted = false
    wow.itemCooldowns[13] = { wow.now, 120 }
    wow.bags[0] = { BANDAGE }
    local f
    for _, each in ipairs(ns.platform.Features()) do if each.id == "pvp-coach" then f = each end end
    local status = f.status(f.db)
    check(status.button == "Check now", "the settings' status line checks on demand")
    status.click()
    got = table.concat(lines(frame), " | ")
    check(got == "PvP trinket on cooldown | Not on a key: Blind | On cooldown: Kick | No healing potion or healthstone",
        "on demand, what is missing, got " .. got)
    check(status.text ~= "" and f.status(f.db).text:find("Not on a key: Blind", 1, true), "the status line says it too")
    fight(true)
    check(not frame:IsShown(), "combat hides the check")
    noErrors("gate check")
end)

scenario("pvp_coach_gate_check_off_and_in_combat", function()
    local ns = bootOn()
    local frame = box()
    wow.instanceType = "pvp"
    fight(true)
    wow.fire("ZONE_CHANGED_NEW_AREA")
    wow.advance(5)
    check(not frame:IsShown(), "entered in combat: no check")
    fight(false)
    wow.instanceType = "none"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    ns.platform.SetOption("pvp-coach", "gate", false)
    wow.instanceType = "pvp"
    wow.fire("ZONE_CHANGED_NEW_AREA")
    wow.advance(5)
    check(not frame:IsShown(), "off: no check")
    ns.platform.SetEnabled("pvp-coach", false)
    target({ name = "Jaina", player = true, class = "MAGE" })
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    check(not frame:IsShown() and not flash():IsShown(), "the feature off: nothing")
    noErrors("off")
end)
