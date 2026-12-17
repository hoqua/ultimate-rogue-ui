-- Sap Helper: independent combat and Sap warnings, immunity, secrets, themes and the settings picture.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local SWORDS, HUMANOID, BEAST = 132147, 7, 1
local SKULL, WATCH = 237274, 134376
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
    return not lit(token) and not lit(token, SKULL) and not lit(token, WATCH)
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
    -- Sap, Gouge, Sap on one player: the next Sap finds it immune. The other player and the mob stay Sappable.
    castOn("nameplate4", SAP)
    wow.advance(1)
    castOn("nameplate4", GOUGE)
    check(clear("nameplate4"), "after a Sap and a Gouge the next Sap still lands, a quarter long")
    wow.advance(1)
    castOn("nameplate4", SAP)
    check(lit("nameplate4", WATCH), "immune after three of the category")
    check(clear("nameplate5"), "another player is not immune")
    for _ = 1, 4 do castOn("nameplate1", SAP) end
    check(clear("nameplate1"), "a mob has no DR")
    -- The window closes 18 s after the last Sap, a quarter of 25 s long: 24.25 s from now.
    wow.advance(23)
    check(lit("nameplate4", WATCH), "still immune while the window is open")
    wow.advance(2)
    check(clear("nameplate4"), "the window closed: Sappable again")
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
    -- In a battleground the client hides a player's GUID but not the name: DR goes by the name, plate and target alike.
    plate("nameplate5", { guid = wow.secret("guid"), name = "Mage", realm = "Realm", player = true, creature = HUMANOID })
    for _ = 1, 3 do castOn("nameplate5", SAP) end
    check(lit("nameplate5", WATCH), "immune, known by name")
    plate("nameplate6", { guid = wow.secret("guid"), name = wow.secret("name"), player = true, creature = HUMANOID })
    for _ = 1, 3 do castOn("nameplate6", SAP) end
    check(clear("nameplate6"), "neither GUID nor name: not counted")
    castOn("nameplate1", wow.secret("spellID"))
    noErrors("with secrets")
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
            local a, b = combat._points[1], skull._points[1]
            local axis = side == "TOP" and 5 or 4
            check(a[2] == b[2] and a[3] == side and b[3] == side and math.abs(a[axis] - b[axis]) > size,
                side .. ": separate marks at " .. size)
        end
    end
    p.SetOption("combat-indicator", "mark", "swords")
    check(lit(token, SWORDS) and not combat.cross.shown and lit(token, SKULL), "swords keep the type warning")
    p.SetOption("combat-indicator", "mark", "sap")
    check(markOn(token) == combat and combat.cross.shown, "reused the combat mark")
    druid.creature = HUMANOID
    wow.fire("UNIT_MODEL_CHANGED", token)
    check(not skull.shown and lit(token), "leaving form keeps combat")
    for _ = 1, 3 do castOn(token, GOUGE) end
    check(lit(token, WATCH) and lit(token), "DR and combat together")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(not skull.shown and not combat.shown, "both marks released")
    plate(token, { creature = HUMANOID })
    check(not skull.shown and lit(token), "no inherited warning")
    noErrors("changing forms")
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

scenario("cant_sap_picture_follows_the_mark", function()
    local ns = boot(nil)
    local p = ns.platform
    SlashCmdList.ROGUEUI("")
    local tab
    local function walk(obj)
        for _, child in ipairs(obj.children) do
            if child.objType == "Button" and rawget(child, "label") and child.label.text == "Sap Helper" then tab = child end
            walk(child)
        end
    end
    walk(RogueUISettingsFrame)
    check(tab, "a tab titled Sap Helper")
    tab.scripts.OnClick(tab, "LeftButton")
    local page
    for _, child in ipairs(RogueUISettingsFrame.Inset.children) do
        if child.shown then page = child end
    end
    local scene = page.picture.children[1]
    local fighter, wolf, mystic = table.unpack(scene.plates)
    check(#scene.plates == 3 and not mystic.mark, "three plates, no mark on the eligible Humanoid")
    check(fighter.mark.cross.shown and fighter.mark.icon.texture == sapIcon(), "in combat: crossed-out Sap")
    check(wolf.mark.icon.texture == "Interface\\Icons\\INV_Misc_Bone_Skull_02" and not wolf.mark.cross.shown,
        "wrong type: skull")
    check(scene.legend.text:find("Distract") and scene.legend.text:find("in combat"), "Distract legend")
    p.SetOption("combat-indicator", "mark", "swords")
    check(fighter.mark.icon.texture == "Interface\\Icons\\Ability_DualWield" and not fighter.mark.cross.shown,
        "the swords, no slash")
    check(wolf.mark.shown and wolf.mark.icon.texture ~= fighter.mark.icon.texture, "type still distinct")
    noErrors("the picture")
end)
