-- Pick Pocket marks: a picked mob wears Pick Pocket crossed out under its plate's cast bar, known from your cast, the
-- loot window and the client's error; the mark stays clear of every other mark on the plate and is forgotten in time.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local PICK_POCKET, SAP = 921, 6770
local ALREADY, NO_POCKETS, NO_ENERGY = 1, 2, 3
local FORGET = 600

local function texture() return C_Spell.GetSpellTexture(PICK_POCKET) end
-- The Pick Pocket mark on the token's plate, shown or not.
local function markOn(token)
    for _, f in ipairs(wow.all()) do
        if rawget(f, "slash") and f.parent == wow.plates[token] and f.icon.texture == texture() then return f end
    end
end
local function marked(token)
    local mark = markOn(token)
    return mark ~= nil and mark.shown and mark.alphaFrom[1] == true
end
local function plate(token, guid, make)
    wow.units[token] = { guid = guid, name = "Defias Pillager", creature = 7 }
    wow.plates[token] = (make or wow.platerPlate)({ x = (tonumber(token:match("%d+")) - 2) * 200 })
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
end
local function target(token)
    wow.units.target = token and wow.units[token]
    wow.target = token
    wow.fire("PLAYER_TARGET_CHANGED")
end
local function cast(spellID)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. wow.now, spellID)
end
-- left, bottom, right, top in UIParent units.
local function box(frame)
    local l, b, w, hgt = wow.rect(frame)
    check(l, "a frame with a place")
    return { l, b, l + w, b + hgt }
end
local function overlaps(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
local function same(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] end

scenario("pick_pocket_marks_the_mob_you_picked", function()
    local ns = boot(nil)
    plate("nameplate1", "Creature-0-1-1-1-116-0000000001")
    plate("nameplate2", "Creature-0-1-1-1-116-0000000002")
    target("nameplate1")
    cast(SAP)
    check(not marked("nameplate1"), "another spell marks nothing")
    cast(PICK_POCKET)
    local mark = markOn("nameplate1")
    check(marked("nameplate1") and mark.cross.shown, "the target, picked: Pick Pocket crossed out")
    check(mark.width == 16 and mark.height == 16, "16 pixels, as the Sap Helper marks")
    ns.platform.SetOption("pick-pocket", "size", 30)
    check(mark.width == 30 and mark.height == 30 and marked("nameplate1"), "Icon size")
    local cast = wow.plates.nameplate1.unitFrame.castBar
    local p = mark._points[1]
    check(p[1] == "TOP" and p[2] == cast and p[3] == "BOTTOM" and p[5] == -4, "in the stack, 4 under the cast bar")
    check(not marked("nameplate2"), "the other mob: no mark")
    -- The plate goes and the mob comes back on another token: still picked. A new mob on the token: no mark.
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    check(not mark.shown, "the plate gone: the mark hides")
    plate("nameplate3", "Creature-0-1-1-1-116-0000000001")
    check(marked("nameplate3"), "the same mob on another token: still picked")
    plate("nameplate1", "Creature-0-1-1-1-116-0000000009")
    check(not marked("nameplate1"), "a new mob on the old token: no mark")
    check(wow.liveTickers("pick-pocket") == 0, "nothing ticks")
    noErrors("marking a pick")
end)

-- After a /reload the addon knows nothing: the client's error for an emptied pocket marks the target, by the error's
-- name and, should the client not name it, by its text. Other errors mark nothing.
scenario("pick_pocket_error_marks_the_target", function()
    boot(nil)
    plate("nameplate1", "Creature-1")
    plate("nameplate2", "Creature-2")
    plate("nameplate3", "Creature-3")
    plate("nameplate4", "Creature-4")
    target("nameplate1")
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    check(not marked("nameplate1"), "not enough energy says nothing")
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    check(marked("nameplate1"), "already picked")
    target("nameplate2")
    wow.fire("UI_ERROR_MESSAGE", NO_POCKETS, SPELL_FAILED_TARGET_NO_POCKETS)
    check(marked("nameplate2"), "no pockets")
    target("nameplate3")
    wow.fire("UI_ERROR_MESSAGE", 99, ERR_ALREADY_PICKPOCKETED)
    check(marked("nameplate3"), "an error the client does not name, known by its text")
    target("nameplate4")
    wow.fire("UI_ERROR_MESSAGE", ALREADY, "the same error in another language")
    check(marked("nameplate4"), "the client's name for the error, whatever the text")
    plate("nameplate5", "Creature-5")
    target(nil)
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    check(not marked("nameplate5"), "no target: no mark")
    noErrors("errors")
end)

-- The loot window after a Pick Pocket names the mob picked: a cast that went to another mob than the target, as by a
-- mouseover macro, moves the mark there; a mob the target was picked before keeps its own mark. A loot window long
-- after the cast is no pocket.
scenario("pick_pocket_loot_names_the_mob", function()
    boot(nil)
    plate("nameplate1", "Creature-1")
    plate("nameplate2", "Creature-2")
    plate("nameplate3", "Creature-3")
    target("nameplate1")
    wow.lootSources = { "Creature-2", "Creature-2" }
    cast(PICK_POCKET)
    wow.fire("LOOT_READY", false)
    check(marked("nameplate2") and not marked("nameplate1"), "the mark moves to the pocket's mob")
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    check(marked("nameplate1"), "the target picked after all")
    wow.advance(5)
    wow.lootSources = { "Creature-3" }
    cast(PICK_POCKET)
    wow.fire("LOOT_READY", true)
    check(marked("nameplate1") and marked("nameplate3"), "the target picked before keeps its mark")
    plate("nameplate5", "Creature-5")
    target("nameplate5")
    wow.lootSources = {}
    cast(PICK_POCKET)
    wow.fire("LOOT_READY", false)
    check(marked("nameplate5"), "an empty window: the target stays picked")
    wow.advance(3)
    wow.lootSources = { "Creature-9" }
    plate("nameplate4", "Creature-9")
    wow.fire("LOOT_READY", false)
    check(not marked("nameplate4") and marked("nameplate5"), "a window 3 s after the cast is a corpse")
    noErrors("loot")
end)

scenario("pick_pocket_forgets_in_ten_minutes", function()
    boot(nil)
    plate("nameplate1", "Creature-1")
    target("nameplate1")
    cast(PICK_POCKET)
    wow.advance(FORGET - 1)
    check(marked("nameplate1"), "still picked after 9 minutes and more")
    wow.advance(1)
    check(not marked("nameplate1"), "forgotten after ten")
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    check(marked("nameplate1"), "the next try's error marks it again")
    wow.advance(FORGET / 2)
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    wow.advance(FORGET / 2 + 1)
    check(marked("nameplate1"), "a second error starts the time again")
    noErrors("forgetting")
end)

-- On the target's plate under both kinds of plate: the combo points and the energy under the cast bar, Sap Helper's
-- marks beside the health bar at any side and size, the CC icon on the body. The mark hangs last in the stack, so it
-- coming and going moves nothing, and it touches none of them.
for _, make in ipairs({ wow.platerPlate, wow.blizzardPlate }) do
    local kind = make == wow.platerPlate and "plater" or "blizzard"
    scenario("pick_pocket_mark_clear_of_every_other_mark_" .. kind, function()
        local ns = boot(nil)
        local p = ns.platform
        wow.inCombat.nameplate2 = true
        plate("nameplate2", "Creature-2", make)
        target("nameplate2")
        p.SetOption("resources", "energy", "plate")
        p.SetOption("resources", "combo", "hidden")
        p.SetOption("resources", "comboPlate", "below")
        local holder, pips
        for _, f in ipairs(wow.all()) do
            if rawget(f, "kind") == "energy" then holder = f.parent end
            if rawget(f, "pips") and rawget(f, "spacing") and f.shown then pips = f end
        end
        local before = { box(pips), box(holder) }
        cast(PICK_POCKET)
        local mark = markOn("nameplate2")
        local q = mark._points[1]
        check(q[1] == "TOP" and q[2] == holder and q[5] == -4, kind .. ": under the energy, last in the stack")
        check(same(box(pips), before[1]) and same(box(holder), before[2]), kind .. ": the resources do not move")
        local others = {}
        for _, f in ipairs(wow.all()) do
            if f ~= mark and f.parent == wow.plates.nameplate2 and f.shown and rawget(f, "slash") then
                others[#others + 1] = f
            end
        end
        check(#others >= 1, kind .. ": Sap Helper's combat mark on the plate")
        for _, side in ipairs({ "LEFT", "RIGHT", "TOP" }) do
            p.SetOption("combat-indicator", "side", side)
            for _, size in ipairs({ 10, 40 }) do
                p.SetOption("combat-indicator", "size", size)
                for _, other in ipairs(others) do
                    check(not overlaps(box(mark), box(other)), ("%s: clear of Sap Helper at %s %d"):format(kind, side, size))
                end
            end
        end
        p.SetOption("resources", "energy", "screen")
        p.SetOption("resources", "comboPlate", "none")
        check(mark._points[1][2] ~= holder and marked("nameplate2"), kind .. ": the resources gone, the mark moves up")
        noErrors("beside the other marks")
    end)
end

-- Secret or refused answers say nothing and break nothing: a secret GUID, a secret spell, a secret error name.
scenario("pick_pocket_secrets_never_error", function()
    boot(nil)
    plate("nameplate1", wow.secret("guid"))
    plate("nameplate2", "Creature-2")
    target("nameplate1")
    cast(PICK_POCKET)
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    check(not marked("nameplate1"), "a secret GUID: no mark")
    target("nameplate2")
    cast(wow.secret("spellID"))
    check(not marked("nameplate2"), "a secret spell: no mark")
    wow.gameErrors[7] = wow.secret("error name")
    wow.fire("UI_ERROR_MESSAGE", 7, ERR_OUT_OF_ENERGY)
    check(not marked("nameplate2"), "a secret error name and another text: no mark")
    wow.lootSources = { wow.secret("source") }
    cast(PICK_POCKET)
    wow.fire("LOOT_READY", false)
    check(marked("nameplate2"), "a secret loot source leaves the target picked")
    noErrors("with secrets")
end)

-- Turned off, no mark shows and nothing marks; turned on, the picks made before show again.
scenario("pick_pocket_off_and_on", function()
    local ns = boot(nil)
    plate("nameplate1", "Creature-1")
    plate("nameplate2", "Creature-2")
    target("nameplate1")
    cast(PICK_POCKET)
    ns.platform.SetEnabled("pick-pocket", false)
    check(not marked("nameplate1"), "off: the mark hides")
    target("nameplate2")
    cast(PICK_POCKET)
    check(not marked("nameplate2"), "off: nothing marks")
    ns.platform.SetEnabled("pick-pocket", true)
    check(marked("nameplate1") and not marked("nameplate2"), "on again: the pick made before")
    noErrors("off and on")
end)

-- /rui probe records what the marks lean on: the two error texts, GetGameMessageInfo and GetLootSourceInfo; and, once
-- it ran, each error about pockets with its name, and the loot's source after a Pick Pocket beside the target then.
scenario("pick_pocket_probe_records_errors_and_loot", function()
    boot(nil)
    plate("nameplate1", "Creature-1")
    target("nameplate1")
    SlashCmdList.ROGUEUI("probe")
    local rest = table.concat(RogueUIDB.probe.rest, "\n")
    check(rest:find("ERR_ALREADY_PICKPOCKETED: " .. ERR_ALREADY_PICKPOCKETED, 1, true)
        and rest:find("SPELL_FAILED_TARGET_NO_POCKETS: " .. SPELL_FAILED_TARGET_NO_POCKETS, 1, true)
        and rest:find("GetGameMessageInfo: present", 1, true) and rest:find("GetLootSourceInfo: present", 1, true),
        "the four reads")
    wow.fire("UI_ERROR_MESSAGE", NO_ENERGY, ERR_OUT_OF_ENERGY)
    wow.fire("UI_ERROR_MESSAGE", ALREADY, ERR_ALREADY_PICKPOCKETED)
    wow.lootSources = { "Creature-2" }
    cast(PICK_POCKET)
    wow.fire("LOOT_READY", false)
    local lines = RogueUIDB.probe.pickPocket
    check(#lines == 2 and lines[1] == "error ERR_ALREADY_PICKPOCKETED: " .. ERR_ALREADY_PICKPOCKETED, tostring(lines[1]))
    check(lines[2] == "loot after Pick Pocket: source Creature-2, target at the cast Creature-1", tostring(lines[2]))
    noErrors("the probe")
end)
