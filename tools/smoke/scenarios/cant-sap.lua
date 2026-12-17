-- Scenarios for features/combat-indicator with its crossed-out Sap: each reason Sap cannot land, read only where the
-- client tells it plainly, secrets, the switch to the crossed swords and back, and the slash in every theme.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local SWORDS, HUMANOID, BEAST = 132147, 7, 1
local SAP, GOUGE = 6770, 1776

local function sapIcon() return C_Spell.GetSpellTexture(SAP) end
local function lastCall(frame, name)
    for i = #frame.calls, 1, -1 do
        if frame.calls[i][1] == name then return frame.calls[i] end
    end
end
-- The indicator on the plate of token: the one Indicator widget hanging from it.
local function markOn(token)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and f.parent == wow.plates[token] then return f end
    end
end
-- Whether the mark shows: on the plate, and lit by a plain true.
local function lit(token)
    local mark = markOn(token)
    return mark ~= nil and mark.shown and mark.alphaFrom[1] == true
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
    check(lit("nameplate2"), "a Beast: Sap works on Humanoids alone")
    check(lit("nameplate3"), "in combat")
    -- Sap, Gouge, Sap on one player: the next Sap finds it immune. The other player and the mob stay Sappable.
    castOn("nameplate4", SAP)
    wow.advance(1)
    castOn("nameplate4", GOUGE)
    check(not lit("nameplate4"), "after a Sap and a Gouge the next Sap still lands, a quarter long")
    wow.advance(1)
    castOn("nameplate4", SAP)
    check(lit("nameplate4"), "immune after three of the category")
    check(not lit("nameplate5"), "another player is not immune")
    for _ = 1, 4 do castOn("nameplate1", SAP) end
    check(not lit("nameplate1"), "a mob has no DR")
    -- The window closes 18 s after the last Sap, a quarter of 25 s long: 24.25 s from now.
    wow.advance(23)
    check(lit("nameplate4"), "still immune while the window is open")
    wow.advance(2)
    check(not lit("nameplate4"), "the window closed: Sappable again")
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
    check(lit("nameplate2"), "a plain reason decides over a secret flag")
    check(not lit("nameplate3") and not lit("nameplate4"), "a secret or refused creature type says nothing")
    wow.inCombat.nameplate7 = "throw"
    plate("nameplate7", { guid = "Creature-7", name = "Guard", creature = HUMANOID })
    check(markOn("nameplate7").shown and not lit("nameplate7"), "a refused combat flag says nothing")
    -- In a battleground the client hides a player's GUID but not the name: DR goes by the name, plate and target alike.
    plate("nameplate5", { guid = wow.secret("guid"), name = "Mage", realm = "Realm", player = true, creature = HUMANOID })
    for _ = 1, 3 do castOn("nameplate5", SAP) end
    check(lit("nameplate5"), "immune, known by name")
    plate("nameplate6", { guid = wow.secret("guid"), name = wow.secret("name"), player = true, creature = HUMANOID })
    for _ = 1, 3 do castOn("nameplate6", SAP) end
    check(not lit("nameplate6"), "neither GUID nor name: not counted")
    castOn("nameplate1", wow.secret("spellID"))
    noErrors("with secrets")
end)

scenario("cant_sap_switch_to_swords_and_back", function()
    local ns = boot(nil)
    local p = ns.platform
    plate("nameplate1", { guid = "Creature-1", name = "Wolf", creature = BEAST })
    wow.inCombat.nameplate2 = true
    plate("nameplate2", { guid = "Creature-2", name = "Brawler", creature = HUMANOID })
    check(lit("nameplate1") and lit("nameplate2"), "crossed-out Sap: the Beast and the fighter")
    p.SetOption("combat-indicator", "mark", "swords")
    local wolf = markOn("nameplate1")
    check(wolf.icon.texture == SWORDS and not wolf.cross.shown, "the swords, no slash")
    check(not lit("nameplate1") and lit("nameplate2"), "the swords mark combat alone, as before")
    p.SetOption("combat-indicator", "mark", "sap")
    check(wolf.icon.texture == sapIcon() and wolf.cross.shown and lit("nameplate1"), "back to the crossed-out Sap")
    check(markOn("nameplate1") == wolf, "the same indicator, reused")
    noErrors("switching marks")
end)

scenario("cant_sap_slash_in_every_theme", function()
    local ns = boot(nil)
    local p = ns.platform
    plate("nameplate1", { guid = "Creature-1", name = "Wolf", creature = BEAST })
    local wolf = markOn("nameplate1")
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(wolf) == theme, theme .. ": the mark wears it")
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

-- The tab's picture: every plate inside the picture, the crossed-out Sap on the fighter, the Beast and the immune
-- player, the swords on the fighter alone, and a line under the plates that says what the mark means.
scenario("cant_sap_picture_follows_the_mark", function()
    local ns = boot(nil)
    local p = ns.platform
    SlashCmdList.ROGUEUI("")
    local tab
    local function walk(obj)
        for _, child in ipairs(obj.children) do
            if child.objType == "Button" and rawget(child, "label") and child.label.text == "Sap Check" then tab = child end
            walk(child)
        end
    end
    walk(RogueUISettingsFrame)
    check(tab, "a tab titled Sap Check")
    tab.scripts.OnClick(tab, "LeftButton")
    local page
    for _, child in ipairs(RogueUISettingsFrame.Inset.children) do
        if child.shown then page = child end
    end
    local scene = page.picture.children[1]
    local function box(obj)
        local l, b, w, hgt = wow.rect(obj)
        return { left = l, bottom = b, right = l + w, top = b + hgt }
    end
    local frame = box(page.picture)
    local marked = {}
    local function draw()
        marked = {}
        for _, plate in ipairs(scene.plates) do
            local r = box(plate)
            check(r.left >= frame.left and r.right <= frame.right and r.bottom >= frame.bottom and r.top <= frame.top,
                plate.spec.name .. " inside the picture")
            if plate.mark.shown then marked[#marked + 1] = plate.spec.name end
        end
        check(scene.missing.text == "", "the picture knows the mark: " .. tostring(scene.missing.text))
        return table.concat(marked, ", ")
    end
    local got = draw()
    check(got == "Defias Pillager, Prowling Wolf, Enemy Mage", "crossed-out Sap: " .. got)
    check(scene.plates[3].mark.cross.shown and scene.plates[3].mark.icon.texture == sapIcon(), "the Sap icon, crossed")
    check(scene.legend.text:find("cannot Sap", 1, true), "the legend says what the slash means")
    p.SetOption("combat-indicator", "mark", "swords")
    got = draw()
    check(got == "Defias Pillager", "swords: " .. got)
    check(scene.plates[1].mark.icon.texture == "Interface\\Icons\\Ability_DualWield" and not scene.plates[1].mark.cross.shown,
        "the swords, no slash")
    check(scene.legend.text:find("in combat", 1, true), "the legend says the swords mean combat")
    noErrors("the picture")
end)
