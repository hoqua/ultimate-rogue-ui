-- Sap Helper: the two marks, combat and never, apart; secrets, themes, the settings picture and the old settings.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local HUMANOID, BEAST = 7, 1
local SKULL = 237274
local SAP, GOUGE = 6770, 1776

local function sapIcon() return C_Spell.GetSpellTexture(SAP) end
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
-- Whether frame hangs from the token's plate, straight or through one frame, a slot in the row. Diminishing Returns'
-- cells, crossed-out Sap among them, hang deeper, from their row under the cast bar.
local function under(frame, token)
    local plate = wow.plates[token]
    return plate ~= nil and (frame.parent == plate or frame.parent ~= nil and frame.parent.parent == plate)
end
-- The token's mark with texture, Sap's by default; Sap's is the crossed-out one.
local function markOn(token, texture)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and under(f, token) and f.icon.texture == (texture or sapIcon())
            and (texture ~= nil or f.cross.shown) then
            return f
        end
    end
end
local function lit(token, texture)
    local mark = markOn(token, texture)
    return mark ~= nil and mark:IsVisible() and mark.alphaFrom[1] == true
end
-- The token's mark that says Sap works: Sap's icon, not crossed out. Lit while the client's flag is false.
local function canOn(token)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and under(f, token) and f.icon.texture == sapIcon() and not f.cross.shown then return f end
    end
end
local function canLit(token)
    local can = canOn(token)
    return can ~= nil and can:IsVisible() and can.alphaFrom[1] == false and can.alphaFrom[2] == 0
end
local function clear(token)
    return not lit(token) and not lit(token, SKULL)
end
-- Every mark the addon made on the token's plate, shown or not.
local function marksOn(token)
    local found = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and under(f, token) then found[#found + 1] = f end
    end
    return found
end
local function plate(token, unit)
    wow.units[token] = unit
    wow.plates[token] = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
end
local function castOn(token, spellID)
    wow.units.target = wow.units[token]
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. wow.now, spellID)
end

scenario("cant_sap_each_reason", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    plate("nameplate2", { guid = "Creature-2", name = "Wolf", creature = BEAST })
    wow.inCombat.nameplate3 = true
    plate("nameplate3", { guid = "Creature-3", name = "Brawler", creature = HUMANOID })
    plate("nameplate4", { guid = "Player-1", name = "Mage", player = true, creature = HUMANOID })
    plate("nameplate5", { guid = "Player-2", name = "Priest", player = true, creature = HUMANOID })
    local bandit = markOn("nameplate1")
    check(bandit and bandit.icon.texture == sapIcon() and bandit.cross.shown, "the mark is Sap's icon, crossed out")
    check(bandit.shown and bandit.alphaFrom[1] == false, "a Humanoid out of combat: Sap works, no mark")
    check(lit("nameplate2", SKULL) and not lit("nameplate2"), "a Beast: Sap works on Humanoids alone")
    check(lit("nameplate3"), "in combat")
    -- Immunity from your own Saps and Gouges is the Diminishing Returns tab's to show: Sap, Gouge, Sap on one player
    -- adds no mark here, and the player keeps its one combat mark, unlit. The only timer is the one that reads the
    -- combat flags of the plates on screen again.
    check(wow.liveTimers("combat-indicator") == 1, "one timer for every plate")
    castOn("nameplate4", SAP)
    wow.advance(1)
    castOn("nameplate4", GOUGE)
    wow.advance(1)
    castOn("nameplate4", SAP)
    check(clear("nameplate4") and canLit("nameplate4") and #marksOn("nameplate4") == 2,
        "three of the category: still Sap works, out of combat, and no other mark")
    check(clear("nameplate5") and canLit("nameplate5") and #marksOn("nameplate5") == 2, "the other player: the same")
    check(wow.liveTimers("combat-indicator") == 1, "the casts start no timer")
    noErrors("each reason")
end)

-- The mark that says Sap works now: Sap's icon, plain, edged in the good tone, on an enemy whose type is Humanoid while
-- he is out of combat, NPC or player alike. A Beast gets the skull alone. An NPC whose type the client keeps secret, as
-- an Alterac Ram in Alterac Valley, gets neither: Lua cannot tell, so no mark says it can. When the Humanoid enters
-- combat the crossed-out Sap shows in the mark's very spot, read again within 0.25 s with no UNIT_FLAGS; the client
-- flips the two, so a secret flag reaches both untested, and a refused read lights neither.
scenario("cant_sap_can_mark_on_a_humanoid_out_of_combat", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    plate("nameplate2", { guid = "Player-2", name = "Mage", player = true, creature = HUMANOID })
    plate("nameplate3", { guid = "Creature-3", name = "Wolf", creature = BEAST })
    plate("nameplate4", { guid = "Creature-4", name = "Alterac Ram", creature = wow.secret("creature") })
    for _, token in ipairs({ "nameplate1", "nameplate2" }) do
        local can = canOn(token)
        check(can and can.icon.texture == sapIcon() and not can.cross.shown, token .. ": Sap's icon, plain")
        check(can and can.edge and can.edge.tone == "good", token .. ": edged in the good tone")
        check(canLit(token) and not lit(token), token .. ": a Humanoid out of combat: Sap works now")
    end
    check(not canLit("nameplate3") and lit("nameplate3", SKULL), "a Beast: the skull alone")
    check(not canLit("nameplate4") and clear("nameplate4"), "a secret type: no mark says Sap works, none says never")
    local can, combat = canOn("nameplate1"), markOn("nameplate1")
    local l1, b1, w1, h1 = wow.rect(can)
    local l2, b2, w2, h2 = wow.rect(combat)
    check(l1 == l2 and b1 == b2 and w1 == w2 and h1 == h2, "the two marks share one spot in the row")
    wow.inCombat.nameplate1 = true
    wow.advance(0.3)
    check(lit("nameplate1") and not canLit("nameplate1"), "he enters combat: crossed out in the same spot")
    wow.inCombat.nameplate1 = false
    wow.advance(0.3)
    check(canLit("nameplate1") and not lit("nameplate1"), "he leaves combat: Sap works again")
    wow.inCombat.nameplate1 = wow.secret("combat")
    wow.advance(0.3)
    check(issecretvalue(can.alphaFrom[1]) and can.alphaFrom[2] == 0 and can.alphaFrom[3] == 1
        and issecretvalue(combat.alphaFrom[1]) and combat.alphaFrom[2] == 1, "a secret flag: the client flips the two")
    wow.inCombat.nameplate1 = "throw"
    wow.advance(0.3)
    check(not canLit("nameplate1") and not lit("nameplate1"), "a refused flag lights neither")
    noErrors("the can-Sap mark")
end)

-- /rui probe says, for the target, every step from Sap learned to the skull on the plate, so one probe on a beast in
-- the game shows where the skull is lost.
scenario("cant_sap_probe_explains_the_target", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Alterac Ram", creature = BEAST })
    wow.target = "nameplate1"
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ROGUEUI("probe")
    local lines = table.concat(RogueUIDB.probe.rest, "\n")
    check(lines:find("Sap Helper on target: nameplate1; knows Sap true; can attack true; wanted true; creature type "
        .. "Beast, 1; Sap takes the type false; verdict never; skull shown true, alpha 1, on the plate true, visible true;"
        .. " can Sap shown false;", 1, true), "a beast's steps: " .. lines)
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    plate("nameplate1", { guid = "Creature-1", name = "Alterac Ram", creature = wow.secret("creature") })
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ROGUEUI("probe")
    lines = table.concat(RogueUIDB.probe.rest, "\n")
    check(lines:find("creature type secret, secret; Sap takes the type unknown; verdict unknown; skull shown false;", 1, true),
        "a secret type: " .. lines)
    noErrors("the probe of the target")
end)

scenario("cant_sap_secrets_never_error", function()
    wow.instanceType = "pvp"
    boot(nil)
    wow.combat = true
    wow.inCombat.nameplate1 = wow.secret("combat")
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    wow.inCombat.nameplate2 = wow.secret("combat")
    plate("nameplate2", { guid = "Creature-2", name = "Wolf", creature = BEAST })
    plate("nameplate3", { guid = "Creature-3", name = "Shade", creature = wow.secret("creature") })
    plate("nameplate4", { guid = "Creature-4", name = "Ghost", creature = "throw" })
    local bandit = markOn("nameplate1")
    check(bandit.shown and issecretvalue(bandit.alphaFrom[1]), "a secret combat flag reaches the client untouched")
    check(lit("nameplate2", SKULL) and issecretvalue(markOn("nameplate2").alphaFrom[1]),
        "the skull and secret combat flag are independent")
    check(clear("nameplate3") and clear("nameplate4"), "a secret or refused creature type says nothing")
    wow.inCombat.nameplate7 = "throw"
    plate("nameplate7", { guid = "Creature-7", name = "Guard", creature = HUMANOID })
    check(markOn("nameplate7").shown and clear("nameplate7"), "a refused combat flag says nothing")
    castOn("nameplate1", wow.secret("spellID"))
    noErrors("with secrets")
end)

-- In a battleground the rogue waits in Stealth, out of combat, while an enemy player fights his allies. Nothing in the
-- client's source or API documentation says UNIT_FLAGS comes when another unit's combat flag turns, and the mark changed
-- only on it, on a new plate, or on the rogue's own combat, which hides the gap in the open world: there the mob enters
-- combat with the rogue. With no UNIT_FLAGS the mark must still follow the fight.
scenario("cant_sap_combat_mark_follows_a_fight_without_unit_flags", function()
    wow.instanceType = "pvp"
    local p = boot(nil).platform
    wow.restrict("PvPMatch", true)
    wow.advance(0.1)
    local token = "nameplate1"
    plate(token, { guid = wow.secret("guid"), name = "Warrior", player = true, creature = HUMANOID })
    check(markOn(token).shown and clear(token), "out of combat when his plate appears: Sap works")
    wow.inCombat[token] = true
    wow.advance(0.3)
    check(lit(token), "he fights an ally, no UNIT_FLAGS: crossed within 0.25 s")
    wow.inCombat[token] = false
    wow.advance(0.3)
    check(clear(token), "he leaves combat: clear again")
    wow.inCombat[token] = wow.secret("combat")
    wow.advance(0.3)
    check(issecretvalue(markOn(token).alphaFrom[1]), "a secret flag on a later read reaches the client untouched")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(wow.liveTimers("combat-indicator") == 0, "no plate on screen: nothing reads")
    plate(token, { guid = wow.secret("guid"), name = "Mage", player = true, creature = HUMANOID })
    p.SetEnabled("combat-indicator", false)
    check(wow.liveTimers("combat-indicator") == 0, "turned off: nothing reads")
    noErrors("a fight the addon never hears of")
end)

scenario("cant_sap_form_and_combat_change_independently", function()
    local p = boot(nil).platform
    local token = "nameplate1"
    local druid = { guid = "Player-1", name = "Druid", player = true, creature = HUMANOID }
    plate(token, druid)
    check(clear(token), "humanoid out of combat")
    druid.creature = BEAST
    wow.fire("UNIT_MODEL_CHANGED", token)
    check(lit(token, SKULL) and not lit(token), "form alone blocks Sap")
    wow.inCombat[token] = true
    wow.fire("UNIT_FLAGS", token)
    local combat, skull = markOn(token), markOn(token, SKULL)
    check(lit(token) and lit(token, SKULL), "both marks in combat")
    for _, side in ipairs({ "LEFT", "RIGHT", "TOP" }) do
        p.SetOption("combat-indicator", "side", side)
        for _, size in ipairs({ 10, 16, 40 }) do
            p.SetOption("combat-indicator", "size", size)
            -- left, bottom, right, top of each: the skull next to the bar, the combat mark past it, apart.
            local a, b = {}, {}
            for i, frame in ipairs({ combat, skull }) do
                local l, bottom, w, height = wow.rect(frame)
                local r = { l, bottom, l + w, bottom + height }
                if i == 1 then a = r else b = r end
            end
            local apart = (side == "LEFT" and a[3] < b[1]) or (side == "RIGHT" and a[1] > b[3])
                or (side == "TOP" and a[2] > b[4])
            check(apart and skull._points[1][3] == side, side .. ": separate marks at " .. size .. ", the skull first")
        end
    end
    druid.creature = HUMANOID
    wow.fire("UNIT_MODEL_CHANGED", token)
    check(not skull.shown and lit(token), "leaving form keeps combat")
    check(markOn(token) == combat and combat.cross.shown and #marksOn(token) == 3, "the same three marks, reused")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(not skull:IsVisible() and not combat:IsVisible(), "every mark released")
    plate(token, { creature = HUMANOID })
    check(not skull.shown and lit(token), "no inherited warning")
    noErrors("changing forms")
end)

-- The buff is secret. The displayed form, independent of UnitCreatureType, changes on the same plate.
scenario("cant_sap_forms_in_combat", function()
    wow.instanceType = "pvp"
    boot(nil)
    wow.restrict("PvPMatch", true)
    wow.combat = true
    local reads = wow.auraReads
    local wolf = { player = true, class = "SHAMAN", creature = HUMANOID, display = 4613, auras = { [2645] = true } }
    plate("nameplate1", wolf)
    check(lit("nameplate1", SKULL) and not canLit("nameplate1"), "Ghost Wolf first seen in combat: skull alone")
    wolf.display, wolf.auras = 51, {}
    wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
    check(clear("nameplate1") and canLit("nameplate1"), "left Ghost Wolf during combat")
    wolf.display, wolf.auras = 4613, { [2645] = true }
    wow.fire("UNIT_FORM_CHANGED", "nameplate1")
    check(lit("nameplate1", SKULL) and not canLit("nameplate1"), "entered Ghost Wolf during combat")
    local cat = { player = true, class = "DRUID", creature = HUMANOID, display = 8571, auras = { [768] = true } }
    plate("nameplate2", cat)
    check(lit("nameplate2", SKULL) and not canLit("nameplate2"), "Cat first seen in combat")
    cat.display, cat.auras = 59, {}
    wow.fire("UNIT_MODEL_CHANGED", "nameplate2")
    check(clear("nameplate2") and canLit("nameplate2"), "left Cat during combat")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    plate("nameplate1", { player = true, class = "SHAMAN", creature = HUMANOID, display = 51 })
    check(clear("nameplate1") and canLit("nameplate1"), "no wolf left on the reused token")
    check(wow.auraReads == reads, "no Lua aura read")
    noErrors("forms in combat")
end)

scenario("cant_sap_form_displays_and_restrictions", function()
    boot(nil)
    wow.restrict("PvPMatch", true)
    local druid = { player = true, class = "DRUID", creature = HUMANOID, modelPending = true, display = 140644 }
    plate("nameplate1", druid)
    check(clear("nameplate1") and not canLit("nameplate1"), "no guess while the model loads")
    druid.modelPending = false
    wow.advance(0.3)
    check(lit("nameplate1", SKULL), "custom Cat ready after the plate")
    for _, id in ipairs({ 2281, 2289, 918, 2428, 15374, 145275 }) do
        druid.display = id
        wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
        check(lit("nameplate1", SKULL) and not canLit("nameplate1"), "druid display " .. id)
    end
    druid.display = wow.secret("display")
    wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
    check(clear("nameplate1") and not canLit("nameplate1"), "secret model: no stale skull or green Sap")
    druid.creature, druid.identityRestricted = wow.secret("type"), true
    for _, power in ipairs({ "ENERGY", "RAGE" }) do
        druid.power = power
        wow.fire("UNIT_DISPLAYPOWER", "nameplate1")
        check(lit("nameplate1", SKULL), "druid with hidden model and " .. power)
    end
    druid.power = "MANA"
    wow.fire("UNIT_DISPLAYPOWER", "nameplate1")
    check(clear("nameplate1") and not canLit("nameplate1"), "mana alone cannot identify the form")
    noErrors("form displays and restrictions")
end)

scenario("cant_sap_player_in_animal_form", function()
    local GHOST_WOLF, CAT_FORM = 2645, 768
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Cati Miny", player = true, creature = HUMANOID,
        class = "SHAMAN", display = 4613, auras = { [GHOST_WOLF] = true } })
    plate("nameplate2", { guid = "Player-2", name = "Druid", player = true, creature = BEAST })
    plate("nameplate3", { guid = "Player-3", name = "Bear", player = true, creature = 0, creatureName = "Beast" })
    plate("nameplate4", { guid = "Player-4", name = "Mage", player = true, creature = HUMANOID })
    plate("nameplate5", { guid = "Player-5", name = "Blank", player = true, creature = 0, creatureName = "" })
    plate("nameplate6", { guid = "Player-6", name = "Rogue", player = true, creature = 0, creatureName = "Humanoid" })
    check(lit("nameplate1", SKULL) and not lit("nameplate1"), "named Humanoid, in Ghost Wolf: never Sap")
    check(lit("nameplate2", SKULL), "named a Beast: never Sap")
    check(lit("nameplate3", SKULL), "a Beast by name alone: never Sap")
    check(clear("nameplate4"), "a Humanoid in no form: Sap works")
    check(clear("nameplate5"), "an empty answer says nothing")
    check(clear("nameplate6"), "Humanoid by name alone: Sap works")
    wow.combat = true
    wow.inCombat.nameplate1 = true
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(lit("nameplate1", SKULL) and lit("nameplate1"), "your combat: the wolf fights")
    plate("nameplate7", { guid = "Player-7", name = "Cat", player = true, creature = HUMANOID,
        class = "DRUID", display = 892, auras = { [CAT_FORM] = true } })
    check(lit("nameplate7", SKULL) and not canLit("nameplate7"), "a form first seen in your combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lit("nameplate7", SKULL), "out of combat the form reads")
    wow.units.nameplate1.auras, wow.units.nameplate1.display = {}, 51
    wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
    check(not lit("nameplate1", SKULL), "out of the form: Sap works again")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
    wow.combat = true
    plate("nameplate7", { guid = "Player-8", name = "Warrior", player = true, creature = HUMANOID })
    check(not lit("nameplate7", SKULL), "a new unit on the token inherits no form")
    wow.combat = false
    noErrors("animal forms")
end)

-- A player who takes an animal form while his plate is on screen turns to the skull as the aura comes, with no model
-- change heard: a shaman in Ghost Wolf kept no skull on the owner's screen (2026-12-20). Out of the form, Sap again.
scenario("cant_sap_form_taken_on_screen", function()
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Shaman", player = true, creature = HUMANOID })
    check(clear("nameplate1"), "a Humanoid in no form: Sap works")
    wow.units.nameplate1.auras = { [2645] = true }
    wow.fire("UNIT_AURA", "nameplate1", { isFullUpdate = false })
    check(lit("nameplate1", SKULL) and not canLit("nameplate1"), "Ghost Wolf taken: the skull, no green Sap")
    wow.units.nameplate1.auras = {}
    wow.fire("UNIT_AURA", "nameplate1", { isFullUpdate = false })
    check(clear("nameplate1") and not lit("nameplate1", SKULL), "out of the form: Sap works again")
    noErrors("a form taken on screen")
end)

-- /rui probe records what the client says of a player, so a form the code does not know shows in the saved results.
scenario("cant_sap_probe_records_player_forms", function()
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Cati Miny", player = true, creature = HUMANOID,
        class = "SHAMAN", display = 4613, auras = { [2645] = true } })
    wow.target, wow.units.target = "nameplate1", wow.units.nameplate1
    SlashCmdList.ROGUEUI("probe")
    local lines = table.concat(RogueUIDB.probe.rest, "\n")
    check(lines:find("target player form: creature type Humanoid, 7; can attack true;", 1, true)
        and lines:find("form auras 2645; native form display 4613, animal true; player or group unit false;", 1, true), "the target's type, attackability and form")
    check(lines:find("nameplates player forms: nameplate1: creature type Humanoid, 7;", 1, true), "each player plate")
    wow.combat = true
    SlashCmdList.ROGUEUI("probe")
    lines = table.concat(RogueUIDB.probe.combat, "\n")
    for _, label in ipairs({ "target player form", "nameplates player forms", "Sap Helper on target" }) do
        check(lines:match(label .. ":[^\n]*native form display 4613, animal true"), label .. " sees the wolf")
    end
    noErrors("the probe")
end)

-- In a battleground the probe records, with no command, what the next match must tell about the combat mark: for the
-- first enemy player plates, whether the combat flag and attackability read, which addon drew the plate and which bar
-- the anchor finds, whether a frame attaches, and whether UNIT_FLAGS comes when the flag turns.
scenario("cant_sap_battleground_probe_records_enemy_plates", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", player = false, creature = HUMANOID })
    check(not (RogueUIDB.probe and RogueUIDB.probe.battleground), "open world: nothing recorded")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    wow.instanceType, wow.zone = "pvp", "Warsong Gulch"
    wow.restrict("PvPMatch", true)
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    local lines = RogueUIDB.probe.battleground
    check(lines[1]:find("entered Warsong Gulch: restriction PvPMatch 2, Sap Helper on, only attackable true, side LEFT",
        1, true), "the match and Sap Helper's settings: " .. lines[1])
    wow.units.nameplate1 = { guid = wow.secret("guid"), name = "Warrior", player = true, creature = HUMANOID }
    wow.plates.nameplate1 = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    plate("nameplate2", { guid = "Creature-2", name = "Guard", creature = HUMANOID })
    wow.attackable.nameplate3 = false
    plate("nameplate3", { guid = "Player-3", name = "Ally", player = true, creature = HUMANOID })
    wow.inCombat.nameplate4, wow.attackable.nameplate4 = wow.secret("combat"), "throw"
    plate("nameplate4", { guid = "Player-4", name = "Mage", player = true, creature = HUMANOID })
    check(#lines == 3, "enemy players alone: " .. table.concat(lines, " | "))
    check(lines[2]:find("nameplate1 enemy player: combat false, can attack true, Plater plate, its frame shown, "
        .. "Plater's health bar, attach ok, Sap Helper on", 1, true), lines[2])
    check(lines[3]:find("nameplate4 enemy player: combat secret, can attack error: ", 1, true)
        and lines[3]:find("Blizzard plate, Blizzard's health bar, attach ok", 1, true), lines[3])
    wow.inCombat.nameplate1 = true
    wow.advance(0.3)
    check(lines[4]:find("nameplate1 combat false -> true with no UNIT_FLAGS (0 heard on this plate)", 1, true),
        "a turn no UNIT_FLAGS reported: " .. tostring(lines[4]))
    wow.inCombat.nameplate1 = false
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(lines[5]:find("nameplate1 combat true -> false with UNIT_FLAGS", 1, true), tostring(lines[5]))
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(lines[6]:find("nameplate1 gone after 0.3 s: UNIT_FLAGS heard 1 times, combat turned 2 times", 1, true),
        tostring(lines[6]))
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    check(lines[7]:find("after a login or /reload in Warsong Gulch", 1, true), "a /reload adds to the lines")
    -- Plates past the first five and lines past thirty are not recorded.
    for i = 5, 12 do plate("nameplate" .. i, { guid = "Player-" .. i, name = "P" .. i, player = true }) end
    local enemies = 0
    for _, line in ipairs(lines) do
        if line:find("enemy player:", 1, true) then enemies = enemies + 1 end
    end
    check(enemies == 2 + 5, "five plates after the /reload: " .. enemies)
    for _ = 1, 20 do
        for i = 5, 9 do wow.inCombat["nameplate" .. i] = not wow.inCombat["nameplate" .. i] end
        wow.advance(0.3)
    end
    check(#lines == 30, "thirty lines at most: " .. #lines)
    for i = 1, 12 do
        wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
        wow.units["nameplate" .. i], wow.plates["nameplate" .. i] = nil, nil
    end
    wow.instanceType = "none"
    wow.restrict("PvPMatch", false)
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.instanceType = "pvp"
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    check(RogueUIDB.probe.battleground ~= lines and #RogueUIDB.probe.battleground == 1, "the next match starts again: "
        .. table.concat(RogueUIDB.probe.battleground, " | "))
    noErrors("the battleground probe")
end)

scenario("cant_sap_slash_in_every_theme", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.inCombat.nameplate1 = true
    plate("nameplate1", { guid = "Creature-1", name = "Wolf", creature = BEAST })
    local wolf, skull = markOn("nameplate1"), markOn("nameplate1", SKULL)
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(wolf) == theme and ns.ui.Theme.Applied(skull) == theme, theme .. ": the mark wears it")
        local color = wolf.slash.color
        check(wolf.cross.shown and color[1] >= 0.9 and color[2] < 0.5 and color[3] < 0.5, theme .. ": a red slash")
        local from, to = lastCall(wolf.slash, "SetStartPoint"), lastCall(wolf.slash, "SetEndPoint")
        check(from[2] == "TOPLEFT" and to[2] == "BOTTOMRIGHT" and from[3] == wolf, theme .. ": corner to corner")
        local thin = lastCall(wolf.slash, "SetThickness")[2]
        p.SetOption("combat-indicator", "size", 40)
        local thick = lastCall(wolf.slash, "SetThickness")[2]
        check(thick > thin and lastCall(wolf.slashEdge, "SetThickness")[2] == thick + 2,
            theme .. ": the slash grows with the icon, its edge 2 pixels wider")
        p.SetOption("combat-indicator", "size", 16)
    end
    noErrors("the slash in every theme")
end)

-- On the stage, Sap Helper's marks, each with its short label while the section is lit: by the target, in one spot,
-- Sap crossed out while the Stealth frame shows the fight and Sap plain with a green edge while it shows you in Stealth,
-- out of the fight; a skull by the beast, which Sap never takes.
scenario("cant_sap_picture_shows_every_mark", function()
    local ns = boot(nil)
    local p = ns.platform
    SlashCmdList.ROGUEUI("")
    local tab, section
    local function walk(obj)
        for _, child in ipairs(obj.children) do
            if child.objType == "Button" and rawget(child, "label") and child.label.text == "CC" then tab = child end
            walk(child)
        end
    end
    walk(RogueUISettingsFrame)
    check(tab, "a tab titled CC")
    tab.scripts.OnClick(tab, "LeftButton")
    local page
    for _, child in ipairs(RogueUISettingsFrame.Inset.children) do
        if child.shown then page = child end
    end
    section = page.sections[1]
    local scene = page.picture.children[1]
    check(scene.fighting.cross.shown and scene.fighting.icon.texture == sapIcon(), "in combat: crossed-out Sap")
    check(scene.never.icon.texture == "Interface\\Icons\\INV_Misc_Bone_Skull_02" and not scene.never.cross.shown,
        "the beast: a skull")
    local function says(obj, text)
        if obj.objType == "FontString" and obj.text == text and obj:IsVisible() then return true end
        for _, child in ipairs(obj.children or {}) do
            if says(child, text) then return true end
        end
        return false
    end
    check(says(scene, "in combat") and says(scene, "never Sap"), "each mark has its label")
    check(scene.canSap and not scene.canSap:IsVisible() and not says(scene, "can Sap"), "in the fight: no green Sap")
    scene:ShowMoment(2)
    local can = scene.canSap
    check(can:IsVisible() and can.icon.texture == sapIcon() and not can.cross.shown and can.edge.tone == "good",
        "out of the fight: Sap plain, edged in the good tone")
    check(not scene.fighting:IsVisible() and says(scene, "can Sap") and not says(scene, "in combat"), "its own label")
    local l1, b1 = wow.rect(can)
    local l2, b2 = wow.rect(scene.fighting)
    check(l1 == l2 and b1 == b2, "in the crossed-out Sap's spot")
    scene:ShowMoment(1)
    check(not says(page, "Combat icon") and says(section.body, "Nameplate side"), "no choice of combat icon")
    p.SetOption("combat-indicator", "size", 40)
    check(scene.fighting.width == 40 and scene.never.width == 40 and scene.fighting.cross.shown, "both marks grow, Sap crossed")
    noErrors("the picture")
end)

-- Version 9 drops the choice of combat icon: crossed swords, or the crossed-out Sap. Every saved choice ends with the
-- crossed-out Sap, and the rest of the settings stay.
for _, mark in ipairs({ "swords", "sap" }) do
    scenario("cant_sap_migrates_the_" .. mark .. "_mark", function()
        boot({ version = 8, theme = "blizzard", locked = true, features = { ["combat-indicator"] = { enabled = true,
            mark = mark, side = "TOP", size = 24 } } })
        local db = RogueUIDB.features["combat-indicator"]
        check(RogueUIDB.version >= 9 and db.mark == nil, "the choice of icon gone")
        check(db.side == "TOP" and db.size == 24, "the rest kept")
        wow.inCombat.nameplate1 = true
        plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
        local combat = markOn("nameplate1")
        check(lit("nameplate1") and combat.cross.shown and combat.width == 24, "the crossed-out Sap, at the saved size")
        noErrors("migrating the mark")
    end)
end

-- A readable combat flag and a Plater health bar, as in the battleground log. Each optional step may fail alone.
for _, step in ipairs({ "GetHeight", "GetBottom", "GetFrameLevel", "SetFrameLevel", "SetPoint" }) do
    scenario("cant_sap_plater_" .. step, function()
        local plates = boot(nil).ui.anchors.Nameplates
        local token = "nameplate1"
        local enemy = wow.platerPlate({ refuse = step })
        wow.plates[token] = enemy
        wow.units[token] = { guid = "Player-1", player = true, creature = HUMANOID }
        wow.fire("NAME_PLATE_UNIT_ADDED", token)
        check(canLit(token), step .. ": green Sap visible on the player")
        local slot = canOn(token).parent
        local edge = step == "SetPoint" and enemy or enemy.unitFrame.healthBar
        check(slot._points[1][2] == edge and slot._points[1][5] == 0, "beside the closest allowed edge")
        wow.inCombat[token] = true
        wow.advance(0.3)
        check(lit(token) and not canLit(token), "crossed in the same slot")
        wow.fire("UNIT_FLAGS", token)
        local lines = RogueUIDB.probe.placement
        check(#lines == 1 and lines[1]:find(step, 1, true), "automatic first failure, once: " .. table.concat(lines))
        local test = CreateFrame("Frame")
        test:SetSize(16, 16)
        check(plates.Attach(test, token, "LEFT", 2) and test._points[1][2] == edge, "Attach survives too")
        if step == "SetFrameLevel" then check(plates.Below(test, token, 1, 2), "the stack survives too") end
        -- The client may allow the call by the time someone targets the unit and runs the probe.
        if step == "GetBottom" then enemy.unitFrame.healthBar.GetBottom = nil end
        wow.target, wow.units.target = token, wow.units[token]
        SlashCmdList.ROGUEUI("probe")
        local report = table.concat(RogueUIDB.probe.rest, "\n")
        check(report:find(lines[1], 1, true), "the target line includes the actual refusal")
        noErrors(step)
    end)
end

scenario("cant_sap_plater_npc_slot", function()
    boot(nil)
    local token = "nameplate1"
    wow.units[token] = { guid = "Creature-1", creature = HUMANOID }
    wow.plates[token] = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    check(canLit(token), "ordinary Plater NPC: green Sap")
    wow.inCombat[token] = true
    wow.fire("UNIT_FLAGS", token)
    check(lit(token), "ordinary Plater NPC: crossed Sap")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    wow.plates[token] = wow.platerPlate({ refuse = "GetBottom" })
    wow.units[token].creature = BEAST
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    check(lit(token) and lit(token, SKULL), "a refused bottom must not drop the NPC slot or skull")
    noErrors("NPC slot reused")
end)

scenario("cant_sap_plater_parent_refused", function()
    boot(nil)
    local token = "nameplate1"
    wow.units[token] = { guid = "Player-1", player = true, creature = HUMANOID }
    wow.plates[token] = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    local mark = canOn(token)
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    wow.plates[token] = wow.platerPlate({ refuse = "SetParent" })
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    check(mark:IsVisible() and mark.parent.parent == UIParent
        and mark.parent._points[1][2] == wow.plates[token].unitFrame.healthBar, "follows new bar without the old parent")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(not mark:IsVisible(), "detached slot hides on removal")
    noErrors("parent refused")
end)

scenario("cant_sap_plater_failure_log", function()
    wow.instanceType = "pvp"
    boot(nil)
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    local token = "nameplate1"
    wow.units[token] = { guid = "Player-1", player = true, creature = HUMANOID }
    for i = 1, 25 do
        local enemy = wow.platerPlate({ refuse = "SetPoint" })
        enemy.unitFrame.healthBar.GetBottom = function() error("geometry denied " .. i, 0) end
        wow.plates[token] = enemy
        wow.fire("NAME_PLATE_UNIT_ADDED", token)
        wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    end
    local log = RogueUIDB.probe
    check(table.concat(log.battleground, "\n"):find("bar:GetBottom: geometry denied 1", 1, true),
        "battleground names the first failing call even on fallback")
    -- Another watcher can attach a body icon before Sap's row and encounter SetPoint first.
    local saved = table.concat(log.placement, "\n")
    check(#log.placement == 20 and saved:find("bar:GetBottom: geometry denied 1\n", 1, true)
        and not saved:find("geometry denied 25", 1, true),
        "bounded, preserving the first refusal")
    noErrors("placement log")
end)
