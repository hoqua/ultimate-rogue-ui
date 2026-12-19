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
local function markOn(token, texture)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and f.parent == wow.plates[token] and f.icon.texture == (texture or sapIcon()) then
            return f
        end
    end
end
local function lit(token, texture)
    local mark = markOn(token, texture)
    return mark ~= nil and mark.shown and mark.alphaFrom[1] == true
end
local function clear(token)
    return not lit(token) and not lit(token, SKULL)
end
-- Every mark the addon made on the token's plate, shown or not.
local function marksOn(token)
    local found = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and f.parent == wow.plates[token] then found[#found + 1] = f end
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
    check(clear("nameplate4") and #marksOn("nameplate4") == 1, "three of the category: still no mark")
    check(clear("nameplate5") and #marksOn("nameplate5") == 1, "the other player: no mark")
    check(wow.liveTimers("combat-indicator") == 1, "the casts start no timer")
    noErrors("each reason")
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
    check(markOn(token) == combat and combat.cross.shown and #marksOn(token) == 2, "the same two marks, reused")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(not skull.shown and not combat.shown, "both marks released")
    plate(token, { creature = HUMANOID })
    check(not skull.shown and lit(token), "no inherited warning")
    noErrors("changing forms")
end)

-- A player in an animal form is no Humanoid, whatever the client answers for him: a Beast's ID, a type by name alone,
-- or Humanoid still with the form's aura on him. Ghost Wolf (2645) and Cat Form (768) are such forms. In your combat
-- auras do not read, and the form last read stays; a plate first seen then waits for the end of combat.
scenario("cant_sap_player_in_animal_form", function()
    local GHOST_WOLF, CAT_FORM = 2645, 768
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Cati Miny", player = true, creature = HUMANOID,
        auras = { [GHOST_WOLF] = true } })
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
    check(lit("nameplate1", SKULL) and lit("nameplate1"), "your combat: the form last read stays, the enemy fights")
    plate("nameplate7", { guid = "Player-7", name = "Cat", player = true, creature = HUMANOID,
        auras = { [CAT_FORM] = true } })
    check(clear("nameplate7"), "a form first seen in your combat is not known yet")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lit("nameplate7", SKULL), "out of combat the form reads")
    wow.units.nameplate1.auras = {}
    wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
    check(not lit("nameplate1", SKULL), "out of the form: Sap works again")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
    wow.combat = true
    plate("nameplate7", { guid = "Player-8", name = "Warrior", player = true, creature = HUMANOID })
    check(not lit("nameplate7", SKULL), "a new unit on the token inherits no form")
    wow.combat = false
    noErrors("animal forms")
end)

-- /rui probe records what the client says of a player, so a form the code does not know shows in the saved results.
scenario("cant_sap_probe_records_player_forms", function()
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Cati Miny", player = true, creature = HUMANOID,
        auras = { [2645] = true } })
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ROGUEUI("probe")
    local lines = table.concat(RogueUIDB.probe.rest, "\n")
    check(lines:find("target player form: creature type Humanoid, 7; can attack true;", 1, true)
        and lines:find("form auras 2645;", 1, true), "the target's type, attackability and form")
    check(lines:find("nameplates player forms: nameplate1: creature type Humanoid, 7;", 1, true), "each player plate")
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

-- On the stage, Sap Helper's two marks: Sap crossed out by the target, which is in combat, and a skull by the beast,
-- which Sap never takes, each with its short label while the section is lit.
scenario("cant_sap_picture_shows_two_marks", function()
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
