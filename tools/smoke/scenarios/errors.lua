-- Scenarios for dev/Errors.lua: Ultimate Rogue UI's own errors land in UltimateRogueUIDB.errors, so they can be read from the saved
-- variables file; other addons' errors stay out, and the client's handler still sees every error.
local h = ...
local wow, scenario, check, boot, noErrors = h.wow, h.scenario, h.check, h.boot, h.noErrors

scenario("errors_kept_in_saved_variables", function()
    wow.echoErrors = false
    local ns = boot(nil)
    local handler = geterrorhandler()
    handler("Interface/AddOns/UltimateRogueUI/features/sap/Sap.lua:10: attempt to index a nil value")
    handler("Interface/AddOns/UltimateRogueUI/features/sap/Sap.lua:10: attempt to index a nil value")
    handler("Interface/AddOns/OtherAddon/Other.lua:1: not ours")
    handler("Interface/AddOns/NightmansRogueUI/Core.lua:7: another rogue addon's")
    handler("...ns/NightmansRogueUI/Core.lua:7: shortened by the client")
    check(#wow.errors == 5, "the client's handler still saw all five, got " .. #wow.errors)

    local saved = UltimateRogueUIDB.errors
    check(#saved == 1, "one Ultimate Rogue UI error kept, NightmansRogueUI's left out, got " .. #saved)
    handler("...UltimateRogueUI/features/combat-indicator/CombatIndicator.lua:3: a path the client shortened")
    check(#UltimateRogueUIDB.errors == 2, "a shortened path in Ultimate Rogue UI's folder is Ultimate Rogue UI's")
    table.remove(UltimateRogueUIDB.errors)
    check(saved[1].count == 2 and saved[1].message:find("Sap.lua:10", 1, true), "the repeat counted in place")
    check(saved[1].state:find("combat=false", 1, true) and saved[1].state:find("auraSecret=false", 1, true),
        "the client's state with it: " .. saved[1].state)

    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    handler("Interface/AddOns/UltimateRogueUI/shared/ui/Theme.lua:5: in combat")
    check(#UltimateRogueUIDB.errors == 2 and UltimateRogueUIDB.errors[2].state:find("combat=true", 1, true), "an error in combat")
    wow.fire("ADDON_ACTION_BLOCKED", "UltimateRogueUI", "Button:SetAttribute()")
    wow.fire("ADDON_ACTION_FORBIDDEN", "OtherAddon", "CastSpellByName()")
    check(#UltimateRogueUIDB.errors == 3 and UltimateRogueUIDB.errors[3].message == "ADDON_ACTION_BLOCKED: Button:SetAttribute()",
        "a blocked action of Ultimate Rogue UI kept, another addon's left out")

    for i = 1, 60 do handler("Interface/AddOns/UltimateRogueUI/x.lua:" .. i .. ": flood") end
    check(#UltimateRogueUIDB.errors == 50 and UltimateRogueUIDB.errors[50].message:find("x.lua:60", 1, true), "only the last 50 kept")

    -- An error without a path, raised under Ultimate Rogue UI's code, is Ultimate Rogue UI's by its stack.
    UltimateRogueUIDB.errors = {}
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    ns.platform.Gate.When("protected", function() error("boom without a path", 0) end)
    check(#UltimateRogueUIDB.errors == 1 and UltimateRogueUIDB.errors[1].message == "boom without a path"
        and UltimateRogueUIDB.errors[1].stack:find("Interface/AddOns/UltimateRogueUI/shared/platform/Gate.lua", 1, true)
        and not UltimateRogueUIDB.errors[1].stack:find("Errors.lua", 1, true), "kept by its stack, without the handler's own lines")
    for i = 1, 60 do handler("Interface/AddOns/UltimateRogueUI/x.lua:" .. i .. ": flood") end

    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("errors")
    check(table.concat(wow.printed, "\n"):find("50 distinct errors", 1, true), "/uri errors counts them")
    SlashCmdList.ULTIMATEROGUEUI("errors clear")
    check(#UltimateRogueUIDB.errors == 0, "/uri errors clear empties the list")
    wow.errors = {}
end)

-- An error before UltimateRogueUIDB is loaded, as from app/ while the files load, joins the saved list at login.
scenario("errors_before_the_saved_variables_load", function()
    wow.echoErrors = false
    h.bootWith(function()
        check(UltimateRogueUIDB == nil, "the saved variables are not loaded yet")
        geterrorhandler()("Interface/AddOns/UltimateRogueUI/app/Slash.lua:4: raised while the files load")
        return {}
    end)
    local saved = UltimateRogueUIDB.errors
    check(#saved == 1 and saved[1].message:find("Slash.lua:4", 1, true), "kept once the saved variables load")
    wow.errors = {}
end)

scenario("probe_clear_forgets_results", function()
    boot(nil)
    UltimateRogueUIDB.probe = { rest = { "old" }, combat = { "old" } }
    wow.printed = {}
    SlashCmdList.ULTIMATEROGUEUI("probe clear")
    check(UltimateRogueUIDB.probe == nil, "/uri probe clear forgets the saved results")
    check(table.concat(wow.printed, "\n"):find("probe results cleared", 1, true), "and says so")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(3)
    check(UltimateRogueUIDB.probe == nil, "no armed combat snapshot comes back after it")
end)

-- /uri probe keeps what fight events bring: UNIT_COMBAT's word readable and its amount secret, once per shape.
scenario("probe_records_fight_events", function()
    boot(nil)
    SlashCmdList.ULTIMATEROGUEUI("probe")
    wow.fire("UNIT_COMBAT", "target", "DODGE", "", wow.secret("amount"), 1)
    wow.fire("UNIT_COMBAT", "target", "DODGE", "", wow.secret("amount"), 1)
    wow.fire("UNIT_COMBAT", "target", "WOUND", "", 12, 1)
    local events = UltimateRogueUIDB.probe.events
    check(#events == 2, "one line per shape: " .. #events)
    check(events[1] == "UNIT_COMBAT(target, DODGE, , secret, n)", "the word and a secret amount: " .. tostring(events[1]))
    check(events[2] == "UNIT_COMBAT(target, WOUND, , n, n)", "a readable amount as n: " .. tostring(events[2]))
    -- The Kick cue's reads: a target's cast as Lua sees it, with the event that started it.
    wow.casts.target = { locked = "secret" }
    wow.fire("UNIT_SPELLCAST_START", "target", wow.secret("castGUID"), wow.secret("spellID"))
    check(events[3] == "UNIT_SPELLCAST_START(target, secret, secret) info(true, secret, secret, n, secret, secret, "
        .. "false, secret, secret, secret, nil)", "a cast: the payload and the info: " .. tostring(events[3]))
    SlashCmdList.ULTIMATEROGUEUI("probe clear")
    wow.fire("UNIT_COMBAT", "target", "MISS", "", 0, 1)
    check(UltimateRogueUIDB.probe == nil, "cleared: nothing heard after")
    noErrors("probe events")
end)

-- /uri probe logs each fight's end: how long after the player's last blow, given or taken, and after the last NPC let go
-- the client ended combat, so the count Stealth Blockers assumes (6 s) can be checked against the game.
scenario("probe_records_combat_drop", function()
    boot(nil)
    SlashCmdList.ULTIMATEROGUEUI("probe")
    wow.harmful[1752] = true
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.threat = 3
    wow.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
    wow.advance(1)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 1752)
    wow.advance(1)
    wow.fire("UNIT_COMBAT", "player", "WOUND", "", wow.secret("amount"), 1)
    wow.fire("UNIT_COMBAT", "player", "HEAL", "", wow.secret("amount"), 2)
    wow.advance(0.5)
    wow.threat = nil
    wow.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
    wow.advance(5)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    local lines = UltimateRogueUIDB.probe.combatDrop
    check(#lines == 1 and lines[1] == "fight of 7.5 s: out 5.50 s after the last blow (hit WOUND), 5.00 s after the last "
        .. "NPC let go; threat at the end nil", "one line for the fight: " .. tostring(lines[1]))
    check(table.concat(UltimateRogueUIDB.probe.rest, "\n"):find("player UnitThreatSituation: nil", 1, true),
        "the snapshot reads the player's threat")
    noErrors("combat drop")
end)

-- /uri probe says which of Ghostly Strike's two buffs is on the player, its dodge 14278 or the permit 1329326, when it
-- runs and a moment after each Ghostly Strike cast out of combat once it ran.
scenario("probe_records_ghostly_strike_buffs", function()
    boot(nil)
    wow.units.player = { guid = "Player-1-00000002", name = "Rogue", auras = {} }
    SlashCmdList.ULTIMATEROGUEUI("probe")
    local line
    for _, text in ipairs(UltimateRogueUIDB.probe.rest) do
        if text:find("^Ghostly Strike buffs on player: ") then line = text end
    end
    check(line == "Ghostly Strike buffs on player: 14278 dodge not on; 1329326 permit not on", tostring(line))
    wow.units.player.auras[1329326] = { duration = 7 }
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 14278)
    wow.advance(0.5)
    check(UltimateRogueUIDB.probe.ghostly == "after Ghostly Strike: 14278 dodge not on; 1329326 permit on, duration 7",
        tostring(UltimateRogueUIDB.probe.ghostly))
    noErrors("probing Ghostly Strike")
end)

-- The settings button and /uri report open a window with a link to the GitHub form: the version, the client and the
-- latest errors stand in it, in plain characters and short enough for GitHub; a typed key puts the link back.
scenario("report_link", function()
    wow.echoErrors = false
    boot(nil)
    wow.version, wow.addons = "0.2.0", { Plater = true }
    local function decode(link, field)
        local value = link:match("[?&]" .. field .. "=([^&]*)")
        return value and value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
    end
    local function parts()
        local frame, box, buttons = UltimateRogueUIReportFrame, nil, {}
        for _, child in ipairs(frame.children) do
            if child.objType == "EditBox" then box = child end
            if child.objType == "Button" and child.text then buttons[child.text] = child end
        end
        return frame, box, buttons
    end
    SlashCmdList.ULTIMATEROGUEUI("report")
    local frame, box, buttons = parts()
    check(frame.shown and box.text:find("https://github.com/hoqua/ultimate-rogue-ui/issues/new?template=bug.yml&", 1, true) == 1,
        "it opens on the bug form: " .. tostring(box.text))
    local setup = decode(box.text, "setup")
    for _, part in ipairs({ "Ultimate Rogue UI: 0.2.0", "Game: 1.60.1 (65001), enUS", "Theme: ", "open world",
        "Nameplate addons: Plater" }) do
        check(setup:find(part, 1, true), part .. " in the setup: " .. setup)
    end
    check(decode(box.text, "errors") == "No saved errors.", "no errors yet")
    buttons["I have an idea"]:Click()
    check(box.text == "https://github.com/hoqua/ultimate-rogue-ui/issues/new?template=idea.yml&version=0.2.0", box.text)
    frame:Hide()

    wow.units.player = { name = "Alice" }
    for i = 1, 5 do
        wow.advance(1)
        geterrorhandler()("Interface/AddOns/UltimateRogueUI/x.lua:" .. i .. ": bad & 100% \208\150 " .. UnitName("player") .. " " .. ("long "):rep(400))
    end
    SlashCmdList.ULTIMATEROGUEUI("")
    local opened = 0
    for _, child in ipairs(UltimateRogueUISettingsFrame.children) do
        if child.text == "Report or suggest..." then opened = opened + 1; child:Click() end
    end
    check(opened == 1, "one button in the settings window: " .. opened)
    local link = box.text
    check(frame.shown and #link < 7000, "short enough for GitHub: " .. #link)
    check(not link:find("[^%w%-_.~:/?&=%%]"), "only characters an address may hold")
    local errors = decode(link, "errors")
    check(errors:find("1x Interface/AddOns/UltimateRogueUI/x.lua:5: bad & 100% ?? <player> long", 1, true) == 1,
        "the newest error first: " .. errors:sub(1, 90))
    box.text = "x"
    box.scripts.OnTextChanged(box, true)
    check(box.text == link, "a typed key puts the link back")
    box.scripts.OnEscapePressed(box)
    check(not frame.shown, "Escape closes it")
    wow.errors = {}
end)
