-- Sap Helper: one slot, green Sap or Sap crossed out, for every reason; secrets, themes, the settings picture and the
-- old settings.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local HUMANOID, BEAST = 7, 1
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
-- The token's crossed-out Sap in the slot.
local function markOn(token)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and under(f, token) and f.icon.texture == sapIcon() and f.cross.shown then return f end
    end
end
local function lit(token)
    local mark = markOn(token)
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
-- Every mark the addon made in the token's row, shown or not.
local function marksOn(token)
    local found = {}
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and under(f, token) then found[#found + 1] = f end
    end
    return found
end
-- The crossed-out Sap the client shows on the token's plate from a number Lua cannot read: one that hangs from the
-- plate in a frame that clips it, is visible and lit, and of which the clips above it let the client draw all but a
-- sliver. A clip the stub cannot work out draws none. Diminishing Returns' crossed-out Sap hangs from no clip.
local function crossedByClient(token)
    for _, f in ipairs(wow.all()) do
        local up, clipped = f.parent, false
        while up and up ~= wow.plates[token] do
            local clips = lastCall(up, "SetClipsChildren")
            clipped = clipped or clips ~= nil and clips[2] == true
            up = up.parent
        end
        if rawget(f, "slash") and up and clipped and f.icon.texture == sapIcon() and f.cross.shown
            and f:IsVisible() and f.alphaFrom[1] == true then
            local _, _, w, hgt = wow.drawnRect(f)
            local _, _, fw, fh = wow.rect(f)
            if w and fw and fw * fh > 0 and w * hgt / (fw * fh) > 0.99 then return f end
        end
    end
end
-- No crossed-out Sap, Lua's or the client's.
local function clear(token)
    return not lit(token) and not crossedByClient(token)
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
    check(lit("nameplate2") and not canLit("nameplate2") and #marksOn("nameplate2") == 2,
        "a Beast, out of combat: Sap crossed out in its slot, as Sap works on Humanoids alone, and no other mark")
    check(lit("nameplate3"), "in combat")
    wow.advance(0.3)
    check(lit("nameplate2") and not canLit("nameplate2"), "the read of the combat flag keeps the Beast crossed out")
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
-- he is out of combat, NPC or player alike. A Beast gets Sap crossed out in the same slot. An NPC whose type the client
-- keeps secret, as an Alterac Ram in Alterac Valley, gets no mark of Lua's, which cannot tell: the client shows the
-- crossed-out Sap from the secret type. When the Humanoid enters combat the crossed-out Sap shows in the mark's very
-- spot, read again within 0.25 s with no UNIT_FLAGS; the client flips the two, so a secret flag reaches both untested,
-- and a refused read lights neither.
scenario("cant_sap_can_mark_on_a_humanoid_out_of_combat", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    plate("nameplate2", { guid = "Player-2", name = "Mage", player = true, creature = HUMANOID })
    plate("nameplate3", { guid = "Creature-3", name = "Wolf", creature = BEAST })
    plate("nameplate4", { guid = "Creature-4", name = "Alterac Ram", creature = wow.secret("creature", BEAST) })
    for _, token in ipairs({ "nameplate1", "nameplate2" }) do
        local can = canOn(token)
        check(can and can.icon.texture == sapIcon() and not can.cross.shown, token .. ": Sap's icon, plain")
        check(can and can.edge and can.edge.tone == "good", token .. ": edged in the good tone")
        check(canLit(token) and not lit(token), token .. ": a Humanoid out of combat: Sap works now")
    end
    check(not canLit("nameplate3") and lit("nameplate3"), "a Beast: the crossed-out Sap alone")
    check(not canLit("nameplate4") and not lit("nameplate4"), "a secret type: no mark of Lua's says Sap works or not")
    check(crossedByClient("nameplate4"), "the client crosses Sap out from the secret type")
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

-- While the rogue himself fights, no plate wears the crossed-out Sap, Lua's or the client's; the green one may stay. After
-- the fight they return, and so does one for a plate that came during it.
scenario("cant_sap_crossed_hides_while_the_rogue_fights", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    plate("nameplate2", { guid = "Creature-2", name = "Wolf", creature = BEAST })
    plate("nameplate3", { guid = "Creature-3", name = "Alterac Ram", creature = wow.secret("creature", BEAST) })
    plate("nameplate4", { guid = "Creature-4", name = "Thug", creature = HUMANOID })
    wow.inCombat.nameplate1 = true
    wow.advance(0.3)
    local function crossed(when, want)
        check(lit("nameplate1") == want and lit("nameplate2") == want and (crossedByClient("nameplate3") ~= nil) == want, when)
    end
    crossed("out of combat: crossed on all three", true)
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    crossed("in combat: on none", false)
    check(canLit("nameplate4"), "the green Sap stays")
    wow.advance(0.6)
    wow.fire("UNIT_FLAGS", "nameplate3")
    crossed("read again in combat: on none", false)
    plate("nameplate5", { guid = "Creature-5", name = "Boar", creature = BEAST })
    check(not lit("nameplate5"), "a plate that comes in combat: none")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    crossed("after combat: back", true)
    check(lit("nameplate5"), "on the new plate too")
    noErrors("the rogue's own combat")
end)

-- /uri probe says, for the target, every step from Sap learned to the crossed-out Sap on the plate, so one probe on a
-- beast in the game shows where the mark is lost.
scenario("cant_sap_probe_explains_the_target", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Alterac Ram", creature = BEAST })
    wow.target = "nameplate1"
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ULTIMATEROGUEUI("probe")
    local lines = table.concat(UltimateRogueUIDB.probe.rest, "\n")
    check(lines:find("Sap Helper on target: nameplate1; knows Sap true; can attack true; wanted true; creature type "
        .. "Beast, 1; Sap takes the type false; verdict never; crossed by the client not asked, the type's ID is no "
        .. "secret; can Sap shown false; crossed Sap shown true, alpha 1, visible true;", 1, true),
        "a beast's steps: " .. lines)
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    plate("nameplate1", { guid = "Creature-1", name = "Alterac Ram", creature = wow.secret("creature") })
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ULTIMATEROGUEUI("probe")
    lines = table.concat(UltimateRogueUIDB.probe.rest, "\n")
    check(lines:find("creature type secret, secret; Sap takes the type unknown; verdict unknown; "
        .. "crossed by the client asked, shown true, alpha 1, visible true;", 1, true), "a secret type: " .. lines)
    wow.units.nameplate1.creature = wow.secret("creature", "none")
    wow.fire("UNIT_FLAGS", "nameplate1")
    SlashCmdList.ULTIMATEROGUEUI("probe")
    lines = table.concat(UltimateRogueUIDB.probe.rest, "\n")
    check(lines:find("crossed by the client refused: ", 1, true) and lines:find("SetValue: a number", 1, true),
        "an ID the client does not take: " .. lines)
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
    check(lit("nameplate2"), "a Beast: Sap crossed out whatever the secret combat flag")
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
    check(canLit(token) and clear(token), "humanoid out of combat")
    local combat = markOn(token)
    druid.creature = BEAST
    wow.fire("UNIT_MODEL_CHANGED", token)
    check(lit(token) and not canLit(token), "form alone blocks Sap: crossed out")
    wow.inCombat[token] = true
    wow.fire("UNIT_FLAGS", token)
    check(lit(token) and not canLit(token) and #marksOn(token) == 2, "in combat too: the one crossed-out Sap")
    for _, side in ipairs({ "LEFT", "RIGHT", "TOP" }) do
        p.SetOption("combat-indicator", "side", side)
        for _, size in ipairs({ 10, 16, 40 }) do
            p.SetOption("combat-indicator", "size", size)
            check(lit(token) and combat.width == size and combat.parent._points[1][3] == side,
                side .. ": the crossed-out Sap at " .. size .. ", next to the bar")
        end
    end
    druid.creature = HUMANOID
    wow.fire("UNIT_MODEL_CHANGED", token)
    check(lit(token), "leaving form keeps combat")
    wow.inCombat[token] = false
    wow.advance(0.3)
    check(canLit(token) and not lit(token), "out of form and out of combat: Sap works")
    check(markOn(token) == combat and #marksOn(token) == 2, "the same two marks, reused")
    wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    check(not combat:IsVisible(), "every mark released")
    druid.creature = BEAST
    wow.fire("UNIT_MODEL_CHANGED", token)
    plate(token, { creature = HUMANOID })
    check(canLit(token) and not lit(token), "no inherited never")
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
    check(lit("nameplate1") and not canLit("nameplate1"), "named Humanoid, in Ghost Wolf: Sap crossed out")
    check(lit("nameplate2") and not canLit("nameplate2"), "named a Beast: Sap crossed out")
    check(lit("nameplate3") and not canLit("nameplate3"), "a Beast by name alone: Sap crossed out")
    check(clear("nameplate4"), "a Humanoid in no form: Sap works")
    check(clear("nameplate5"), "an empty answer says nothing")
    check(clear("nameplate6"), "Humanoid by name alone: Sap works")
    wow.combat = true
    wow.inCombat.nameplate1 = true
    wow.fire("UNIT_FLAGS", "nameplate1")
    check(lit("nameplate1") and not canLit("nameplate1"), "your combat: the form last read stays, the enemy fights")
    plate("nameplate7", { guid = "Player-7", name = "Cat", player = true, creature = HUMANOID,
        auras = { [CAT_FORM] = true } })
    check(clear("nameplate7"), "a form first seen in your combat is not known yet")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lit("nameplate7") and not canLit("nameplate7"), "out of combat the form reads")
    wow.units.nameplate1.auras, wow.inCombat.nameplate1 = {}, false
    wow.fire("UNIT_MODEL_CHANGED", "nameplate1")
    check(canLit("nameplate1") and not lit("nameplate1"), "out of the form and the fight: Sap works again")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
    wow.combat = true
    plate("nameplate7", { guid = "Player-8", name = "Warrior", player = true, creature = HUMANOID })
    check(not lit("nameplate7"), "a new unit on the token inherits no form")
    wow.combat = false
    noErrors("animal forms")
end)

-- A player who takes an animal form while his plate is on screen turns to Sap crossed out as the aura comes, with no
-- model change heard: a shaman in Ghost Wolf kept no such mark on the owner's screen (2026-12-20). Out of the form, Sap
-- again.
scenario("cant_sap_form_taken_on_screen", function()
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Shaman", player = true, creature = HUMANOID })
    check(clear("nameplate1"), "a Humanoid in no form: Sap works")
    wow.units.nameplate1.auras = { [2645] = true }
    wow.fire("UNIT_AURA", "nameplate1", { isFullUpdate = false })
    check(lit("nameplate1") and not canLit("nameplate1"), "Ghost Wolf taken: Sap crossed out, no green Sap")
    wow.units.nameplate1.auras = {}
    wow.fire("UNIT_AURA", "nameplate1", { isFullUpdate = false })
    check(clear("nameplate1") and canLit("nameplate1"), "out of the form: Sap works again")
    noErrors("a form taken on screen")
end)

-- In a battleground the client keeps an enemy's creature type secret, a player's too, and his auras with it: Lua can
-- tell neither a Beast from a Humanoid nor a form from none. The client crosses Sap out itself there, in the Sap slot,
-- from the type's ID while it is any but Humanoid's: on a shaman in Ghost Wolf, on a druid in Cat Form whose plate
-- first appears in the rogue's own combat, on a creature. It shows the very crossed-out Sap Lua shows, through a clip
-- that spans a bar's fill. Out of the form it goes. A Humanoid keeps the slot, and no green Sap, as Lua still cannot
-- tell. The scenario types a player in an animal form as a Beast: an assumption, as no probe has read such a player in
-- the game yet.
scenario("cant_sap_client_crosses_sap_on_a_secret_type", function()
    local GHOST_WOLF, CAT_FORM = 2645, 768
    wow.instanceType = "pvp"
    boot(nil)
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    plate("nameplate1", { guid = wow.secret("guid"), name = "Shaman", player = true,
        creature = wow.secret("type", BEAST), auras = { [GHOST_WOLF] = true } })
    plate("nameplate2", { guid = wow.secret("guid"), name = "Mage", player = true,
        creature = wow.secret("type", HUMANOID) })
    plate("nameplate3", { guid = wow.secret("guid"), name = "Alterac Ram", creature = wow.secret("type", BEAST) })
    check(crossedByClient("nameplate1") and not canLit("nameplate1"),
        "a shaman in Ghost Wolf: Sap crossed out, no green Sap")
    check(not crossedByClient("nameplate2") and not canLit("nameplate2"),
        "a Humanoid: not crossed out, and Lua says nothing")
    check(crossedByClient("nameplate3"), "a creature whose type is secret: Sap crossed out")
    local l1, b1, w1, h1 = wow.rect(crossedByClient("nameplate1"))
    local l2, b2, w2, h2 = wow.rect(markOn("nameplate1"))
    check(l1 == l2 and b1 == b2 and w1 == w2 and h1 == h2, "the client's crossed-out Sap covers the Sap slot")
    check(crossedByClient("nameplate1").level > markOn("nameplate1").cross.level, "over the slot's slash too")
    check(not lit("nameplate1") and #marksOn("nameplate1") == 2, "out of combat Lua lights nothing of its own")
    local slot, bars = markOn("nameplate1").parent, 0
    for _, f in ipairs(wow.all()) do
        local up = f.parent
        while up and up ~= slot do up = up.parent end
        if up and f.objType == "StatusBar" then
            bars = bars + 1
            check(lastCall(f, "SetStatusBarColor")[5] == 0, "the client's bars fill with nothing an eye sees")
        end
    end
    check(bars == 2, "two bars in the slot")

    wow.combat = true
    wow.inCombat.nameplate4 = true
    plate("nameplate4", { guid = wow.secret("guid"), name = "Druid", player = true,
        creature = wow.secret("type", BEAST), auras = { [CAT_FORM] = true } })
    check(crossedByClient("nameplate4"), "a druid in Cat Form first seen in the rogue's combat: crossed out")
    wow.units.nameplate1.creature, wow.units.nameplate1.auras = wow.secret("type", HUMANOID), {}
    wow.fire("UNIT_AURA", "nameplate1", { isFullUpdate = false })
    check(not crossedByClient("nameplate1"), "out of Ghost Wolf in the rogue's combat: the client's cross goes")
    wow.units.nameplate2.creature, wow.units.nameplate2.auras = wow.secret("type", BEAST), { [GHOST_WOLF] = true }
    wow.fire("UNIT_MODEL_CHANGED", "nameplate2")
    check(crossedByClient("nameplate2"), "into a form in the rogue's combat: the client's cross comes")
    check(wow.auraReads == reads, "no aura read while auras are secret")

    -- Every other type is none of Sap's either: an Undead (6) stands one under Humanoid's ID, a Critter (8) and a
    -- Totem (11) above it.
    wow.units.nameplate3.creature = wow.secret("type", 6)
    wow.fire("UNIT_FLAGS", "nameplate3")
    check(crossedByClient("nameplate3"), "an Undead: crossed out")
    wow.units.nameplate3.creature = wow.secret("type", 8)
    wow.fire("UNIT_FLAGS", "nameplate3")
    check(crossedByClient("nameplate3"), "a Critter: crossed out")
    wow.units.nameplate3.creature = wow.secret("type", 11)
    wow.fire("UNIT_FLAGS", "nameplate3")
    check(crossedByClient("nameplate3"), "a Totem: crossed out")

    -- The token passes to a unit whose type reads: Lua's own marks again, and nothing left crossed by the client.
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate4")
    wow.inCombat.nameplate4 = false
    plate("nameplate4", { guid = "Creature-4", name = "Guard", creature = HUMANOID })
    check(not crossedByClient("nameplate4") and canLit("nameplate4"), "a readable Humanoid on the token: Sap works")
    -- An ID the client's bars do not take crosses nothing and breaks nothing: the slot still follows the fight.
    wow.inCombat.nameplate5 = true
    plate("nameplate5", { guid = wow.secret("guid"), name = "Odd", player = true,
        creature = wow.secret("type", "none") })
    check(not crossedByClient("nameplate5") and lit("nameplate5"),
        "a refused ID: the client crosses nothing, Lua's crossed-out Sap stays")
    wow.combat = false
    noErrors("the client's crossed-out Sap")
end)

-- The client shows no enemy's form by its spell: an AuraContainer tests a buff's spell ID only on the player, his pet,
-- his group and a unit he can assist, or for a spell that is never secret, and with includeSpellIDs it drops every
-- other aura (Blizzard_AuraContainerUtil.lua:52-111). So a cover over an enemy player's plate that asks for Ghost Wolf
-- stays undrawn with the form on him, which is why Sap Helper keeps no such cover.
scenario("cant_sap_no_container_shows_an_enemys_form", function()
    local GHOST_WOLF = 2645
    local ns = boot(nil)
    local function cover(unit)
        local over = CreateFrame("Frame", nil, UIParent)
        over:SetSize(16, 16)
        local container = ns.ui.AuraCover(over, { unit = unit, filter = "HELPFUL",
            candidate = { includeSpellIDs = { [GHOST_WOLF] = true } } }).parent
        wow.showAura(unit, GHOST_WOLF, "HELPFUL")
        return container.groups.UltimateRogueUI.buttons[1].shown
    end
    plate("nameplate1", { guid = "Player-1", name = "Shaman", player = true, creature = HUMANOID })
    check(not cover("nameplate1"), "an enemy's Ghost Wolf: the client tests no spell ID there")
    check(cover("player"), "the player's own buff: tested")
    wow.assistable.nameplate2 = true
    plate("nameplate2", { guid = "Player-2", name = "Friend", player = true, creature = HUMANOID })
    check(cover("nameplate2"), "a unit the player can assist: tested")
    wow.auraSecrecy[GHOST_WOLF] = Enum.SecrecyLevel.NeverSecret
    check(cover("nameplate1"), "a spell that is never secret: tested on an enemy too")
    noErrors("covers by spell ID")
end)

-- /uri probe records what the client says of a player, so a form the code does not know shows in the saved results.
scenario("cant_sap_probe_records_player_forms", function()
    boot(nil)
    plate("nameplate1", { guid = "Player-1", name = "Cati Miny", player = true, creature = HUMANOID,
        auras = { [2645] = true } })
    wow.units.target = wow.units.nameplate1
    SlashCmdList.ULTIMATEROGUEUI("probe")
    local lines = table.concat(UltimateRogueUIDB.probe.rest, "\n")
    check(lines:find("target player form: creature type Humanoid, 7; can attack true;", 1, true)
        and lines:find("form auras 2645;", 1, true), "the target's type, attackability and form")
    check(lines:find("nameplates player forms: nameplate1: creature type Humanoid, 7;", 1, true), "each player plate")
    -- Whether the client itself could show the form by its spell ID: not on an enemy, whose buffs it does not tell
    -- apart, unless the form's spell is never secret.
    check(lines:find("client tells a form by spell ID: own or group false, can assist false, secrecy 768=2 5487=2 "
        .. "9634=2 783=2 1066=2 24858=2 2645=2;", 1, true), "the client's own rule for a form on an enemy: " .. lines)
    noErrors("the probe")
end)

-- In a battleground the probe records, once /uri probe on asked for it, what the next match must tell about the combat mark: for the
-- first enemy player plates, whether the combat flag and attackability read, which addon drew the plate and which bar
-- the anchor finds, whether a frame attaches, and whether UNIT_FLAGS comes when the flag turns.
scenario("cant_sap_battleground_probe_records_enemy_plates", function()
    boot(nil)
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", player = false, creature = HUMANOID })
    check(not (UltimateRogueUIDB.probe and UltimateRogueUIDB.probe.battleground), "open world: nothing recorded")
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    wow.instanceType, wow.zone = "pvp", "Warsong Gulch"
    wow.restrict("PvPMatch", true)
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    check(not (UltimateRogueUIDB.probe and UltimateRogueUIDB.probe.battleground), "not asked for: nothing recorded")
    SlashCmdList.ULTIMATEROGUEUI("probe on")
    SlashCmdList.ULTIMATEROGUEUI("probe clear")
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    local lines = UltimateRogueUIDB.probe.battleground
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
        .. "Plater's health bar, attach ok, Sap Helper on, creature type Humanoid, 7, auras secret true", 1, true),
        lines[2])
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
    check(UltimateRogueUIDB.probe.battleground ~= lines and #UltimateRogueUIDB.probe.battleground == 1, "the next match starts again: "
        .. table.concat(UltimateRogueUIDB.probe.battleground, " | "))
    SlashCmdList.ULTIMATEROGUEUI("probe off")
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    check(#UltimateRogueUIDB.probe.battleground == 1, "off: nothing more")
    noErrors("the battleground probe")
end)

scenario("cant_sap_slash_in_every_theme", function()
    local ns = boot(nil)
    local p = ns.platform
    wow.inCombat.nameplate1 = true
    plate("nameplate1", { guid = "Creature-1", name = "Wolf", creature = BEAST })
    plate("nameplate2", { guid = "Creature-2", name = "Alterac Ram", creature = wow.secret("type", BEAST) })
    local wolf, drawn = markOn("nameplate1"), crossedByClient("nameplate2")
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(wolf) == theme and ns.ui.Theme.Applied(drawn) == theme,
            theme .. ": Lua's mark and the client's wear it")
        for _, mark in ipairs({ wolf, drawn }) do
            local color = mark.slash.color
            check(mark.cross.shown and color[1] >= 0.9 and color[2] < 0.5 and color[3] < 0.5, theme .. ": a red slash")
        end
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
-- out of the fight; Sap crossed out by the beast, which Sap never takes.
scenario("cant_sap_picture_shows_every_mark", function()
    local ns = boot(nil)
    local p = ns.platform
    SlashCmdList.ULTIMATEROGUEUI("")
    local tab, section
    local function walk(obj)
        for _, child in ipairs(obj.children) do
            if child.objType == "Button" and rawget(child, "label") and child.label.text == "CC" then tab = child end
            walk(child)
        end
    end
    walk(UltimateRogueUISettingsFrame)
    check(tab, "a tab titled CC")
    tab.scripts.OnClick(tab, "LeftButton")
    local page
    for _, child in ipairs(UltimateRogueUISettingsFrame.Inset.children) do
        if child.shown then page = child end
    end
    section = page.sections[1]
    local scene = page.picture.children[1]
    check(scene.fighting.cross.shown and scene.fighting.icon.texture == sapIcon(), "in combat: crossed-out Sap")
    check(scene.never.icon.texture == sapIcon() and scene.never.cross.shown, "the beast: Sap crossed out")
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
    check(scene.fighting.width == 40 and scene.never.width == 40 and scene.fighting.cross.shown
        and scene.never.cross.shown, "both marks grow, Sap crossed")
    noErrors("the picture")
end)

-- Version 9 drops the choice of combat icon: crossed swords, or the crossed-out Sap. Every saved choice ends with the
-- crossed-out Sap, and the rest of the settings stay.
for _, mark in ipairs({ "swords", "sap" }) do
    scenario("cant_sap_migrates_the_" .. mark .. "_mark", function()
        boot({ version = 8, theme = "blizzard", locked = true, features = { ["combat-indicator"] = { enabled = true,
            mark = mark, side = "TOP", size = 24 } } })
        local db = UltimateRogueUIDB.features["combat-indicator"]
        check(UltimateRogueUIDB.version >= 9 and db.mark == nil, "the choice of icon gone")
        check(db.side == "TOP" and db.size == 24, "the rest kept")
        wow.inCombat.nameplate1 = true
        plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
        local combat = markOn("nameplate1")
        check(lit("nameplate1") and combat.cross.shown and combat.width == 24, "the crossed-out Sap, at the saved size")
        noErrors("migrating the mark")
    end)
end

-- A readable combat flag and a Plater health bar, as in the battleground log. Each optional step may fail alone.
for _, step in ipairs({ "GetHeight", "GetFrameLevel", "SetFrameLevel", "SetPoint" }) do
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
        local lines = UltimateRogueUIDB.probe.placement
        check(#lines == 1 and lines[1]:find(step, 1, true), "automatic first failure, once: " .. table.concat(lines))
        local test = CreateFrame("Frame")
        test:SetSize(16, 16)
        check(plates.Attach(test, token, "LEFT", 2) and test._points[1][2] == edge, "Attach survives too")
        if step == "SetFrameLevel" then check(plates.Below(test, token, 1, 2), "the stack survives too") end
        wow.target, wow.units.target = token, wow.units[token]
        SlashCmdList.ULTIMATEROGUEUI("probe")
        local report = table.concat(UltimateRogueUIDB.probe.rest, "\n")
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
    wow.plates[token] = wow.platerPlate({ refuse = "GetHeight" })
    wow.units[token].creature = BEAST
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
    check(lit(token) and #marksOn(token) == 2, "a refused height must not drop the NPC slot")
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
    boot({ version = 1, probe = { auto = true } })
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    local token = "nameplate1"
    wow.units[token] = { guid = "Player-1", player = true, creature = HUMANOID }
    for i = 1, 25 do
        local enemy = wow.platerPlate({ refuse = "SetPoint" })
        enemy.unitFrame.healthBar.GetHeight = function() error("geometry denied " .. i, 0) end
        wow.plates[token] = enemy
        wow.fire("NAME_PLATE_UNIT_ADDED", token)
        wow.fire("NAME_PLATE_UNIT_REMOVED", token)
    end
    local log = UltimateRogueUIDB.probe
    check(table.concat(log.battleground, "\n"):find("bar:GetHeight: geometry denied 1", 1, true),
        "battleground names the first failing call even on fallback")
    -- Another watcher can attach a body icon before Sap's row and encounter SetPoint first.
    local saved = table.concat(log.placement, "\n")
    check(#log.placement == 20 and saved:find("bar:GetHeight: geometry denied 1\n", 1, true)
        and not saved:find("geometry denied 25", 1, true),
        "bounded, preserving the first refusal")
    noErrors("placement log")
end)

-- The client's refusal names the plate, NamePlate7PlaterUnitFrameHealthBar: one refusal on every plate is one line.
scenario("cant_sap_plater_failure_log_drops_the_plate", function()
    boot(nil)
    for i = 1, 3 do
        local token = "nameplate" .. i
        local enemy = wow.platerPlate()
        local name = "NamePlate" .. i * 5 .. "PlaterUnitFrameHealthBar:GetHeight()"
        enemy.unitFrame.healthBar.GetHeight = function()
            error(name .. ": Action[FrameMeasurement] failed: attempted from: " .. name, 0)
        end
        wow.units[token] = { guid = "Player-" .. i, player = true, creature = HUMANOID }
        wow.plates[token] = enemy
        wow.fire("NAME_PLATE_UNIT_ADDED", token)
    end
    local log = UltimateRogueUIDB.probe.placement
    check(#log == 1 and log[1]:find("GetHeight(): Action[FrameMeasurement] failed", 1, true), table.concat(log, "\n"))
    noErrors("placement log by plate")
end)
