-- Scenarios for dev/Errors.lua: RogueUI's own errors land in RogueUIDB.errors, so they can be read from the saved
-- variables file; other addons' errors stay out, and the client's handler still sees every error.
local h = ...
local wow, scenario, check, boot = h.wow, h.scenario, h.check, h.boot

scenario("errors_kept_in_saved_variables", function()
    wow.echoErrors = false
    local ns = boot(nil)
    local handler = geterrorhandler()
    handler("Interface/AddOns/RogueUI/features/sap/Sap.lua:10: attempt to index a nil value")
    handler("Interface/AddOns/RogueUI/features/sap/Sap.lua:10: attempt to index a nil value")
    handler("Interface/AddOns/OtherAddon/Other.lua:1: not ours")
    check(#wow.errors == 3, "the client's handler still saw all three, got " .. #wow.errors)

    local saved = RogueUIDB.errors
    check(#saved == 1, "one RogueUI error kept, got " .. #saved)
    check(saved[1].count == 2 and saved[1].message:find("Sap.lua:10", 1, true), "the repeat counted in place")
    check(saved[1].state:find("combat=false", 1, true) and saved[1].state:find("auraSecret=false", 1, true),
        "the client's state with it: " .. saved[1].state)

    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    handler("Interface/AddOns/RogueUI/shared/ui/Theme.lua:5: in combat")
    check(#RogueUIDB.errors == 2 and RogueUIDB.errors[2].state:find("combat=true", 1, true), "an error in combat")
    wow.fire("ADDON_ACTION_BLOCKED", "RogueUI", "Button:SetAttribute()")
    wow.fire("ADDON_ACTION_FORBIDDEN", "OtherAddon", "CastSpellByName()")
    check(#RogueUIDB.errors == 3 and RogueUIDB.errors[3].message == "ADDON_ACTION_BLOCKED: Button:SetAttribute()",
        "a blocked action of RogueUI kept, another addon's left out")

    for i = 1, 60 do handler("Interface/AddOns/RogueUI/x.lua:" .. i .. ": flood") end
    check(#RogueUIDB.errors == 50 and RogueUIDB.errors[50].message:find("x.lua:60", 1, true), "only the last 50 kept")

    -- An error without a path, raised under RogueUI's code, is RogueUI's by its stack.
    RogueUIDB.errors = {}
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    ns.platform.Gate.When("protected", function() error("boom without a path", 0) end)
    check(#RogueUIDB.errors == 1 and RogueUIDB.errors[1].message == "boom without a path"
        and RogueUIDB.errors[1].stack:find("Interface/AddOns/RogueUI/shared/platform/Gate.lua", 1, true)
        and not RogueUIDB.errors[1].stack:find("Errors.lua", 1, true), "kept by its stack, without the handler's own lines")
    for i = 1, 60 do handler("Interface/AddOns/RogueUI/x.lua:" .. i .. ": flood") end

    wow.printed = {}
    SlashCmdList.ROGUEUI("errors")
    check(table.concat(wow.printed, "\n"):find("50 distinct errors", 1, true), "/rui errors counts them")
    SlashCmdList.ROGUEUI("errors clear")
    check(#RogueUIDB.errors == 0, "/rui errors clear empties the list")
    wow.errors = {}
end)

scenario("probe_clear_forgets_results", function()
    boot(nil)
    RogueUIDB.probe = { rest = { "old" }, combat = { "old" } }
    wow.printed = {}
    SlashCmdList.ROGUEUI("probe clear")
    check(RogueUIDB.probe == nil, "/rui probe clear forgets the saved results")
    check(table.concat(wow.printed, "\n"):find("probe results cleared", 1, true), "and says so")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(3)
    check(RogueUIDB.probe == nil, "no armed combat snapshot comes back after it")
end)
