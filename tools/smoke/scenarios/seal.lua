-- Scenarios for shared/Seal.lua: after the shared layers load, ns and the shared API under it are read-only.
local h = ...
local wow, scenario, check, throws, noErrors, boot, bootWith = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot, h.bootWith

-- The error fn raises, or nil if it raises none.
local function errorOf(fn)
    local ok, err = pcall(fn)
    return not ok and tostring(err) or nil
end
local function refused(fn, needle, what)
    local err = errorOf(fn)
    check(err and err:find("sealed: ", 1, true) and err:find(needle, 1, true), what .. ": " .. tostring(err))
end

-- tools/violations/run.sh runs this one against each violation: a clean boot with every default feature started.
scenario("seal_reads", function()
    local ns = boot(nil)
    check(type(ns.ui.Bar) == "function" and type(ns.platform.Feature) == "function" and type(ns.data.Set) == "function",
        "the shared API reads as before")
    check(ns.ui == ns.ui and ns.platform.Combat == ns.platform.Combat, "a table reads as the same view every time")
    local spells = 0
    for _, ranks in pairs(ns.data.spells) do spells = spells + #ranks end
    check(spells > 20, "pairs walks a data table")
    check(#ns.data.sounds > 0 and ns.data.sounds[1].id == "alarm3", "# and indexing reach a data list")
    local poisons = 0
    for _ in ipairs(ns.data.poisons) do poisons = poisons + 1 end
    check(poisons == #ns.data.poisons and poisons > 0, "ipairs walks a data list")
    check(getmetatable(ns) == false and getmetatable(ns.ui) == false, "the seal's metatable is hidden")
    check(EventRegistry:HasRegistrantsForEvent("RogueUI.Probe"), "dev/Probe.lua listens for /rui probe")
    noErrors("on a sealed boot")
end)

scenario("seal_refuses_writes", function()
    local ns = boot(nil)
    local ui, platform, data = ns.ui, ns.platform, ns.data
    local when = platform.Gate.When
    refused(function() ns.sapExport = {} end, "ns.sapExport", "a new key in ns")
    refused(function() ns.platform = {} end, "ns.platform", "replacing a layer")
    refused(function() ui.SapSlots = function() end end, "ns.ui.SapSlots", "an export through the ui alias")
    refused(function() platform.sapSlots = function() end end, "ns.platform.sapSlots", "an export through the platform alias")
    refused(function() platform.Gate.When = function(need, fn) return when(need, fn) end end, "ns.platform.Gate.When",
        "a wrapper over a shared function")
    refused(function() ui.anchors.Nameplates.Attach = function() end end, "ns.ui.anchors.Nameplates.Attach", "a nested module")
    refused(function() ui.Theme.Check = function(_, value) return value end end, "ns.ui.Theme.Check",
        "a way around the theme's closed lists")
    refused(function() data.Set = function() end end, "ns.data.Set", "a data function")
    refused(function() data.spells.sapExport = {} end, "ns.data.spells.sapExport", "a new key in a data table")
    refused(function() data.sounds[#data.sounds + 1] = {} end, "ns.data.sounds", "a new entry in a data list")
    check(throws(setmetatable, ns, nil) and throws(setmetatable, ui, nil), "the seal cannot be taken off")
    check(platform.Gate.When == when, "Gate.When is still the shared one")
    local ran = false
    platform.Gate.When("protected", function() ran = true end)
    check(ran, "the shared API still works")
    noErrors("after refused writes")
end)

scenario("seal_hides_store", function()
    local ns = boot(nil)
    local Store = ns.platform.Store
    check(type(Store.Init) == "function", "app/Init.lua still finds Store.Init")
    for _, name in ipairs({ "Get", "Set", "Reset", "Feature", "Default" }) do
        refused(function() return Store[name] end, "ns.platform.Store." .. name, "Store." .. name .. " above the shared layers")
    end
    ns.ui.Theme.Set("tech")
    ns.ui.Theme.SetAnimated(false)
    ns.ui.anchors.SetLocked(false)
    check(RogueUIDB.theme == "tech" and RogueUIDB.locked == false, "the theme and the anchors still write through Store")
    check(RogueUIDB.animations.tech == false, "so do the theme's animations")
    -- The anchors still read the defaults: a right click puts a frame back.
    local frame = h.screenFrame("Resources")
    local mover = h.overlayOf(frame)
    frame._points = {}
    RogueUIDB.features.resources.layout.point = { "CENTER", "UIParent", "CENTER", 8, 8 }
    mover.scripts.OnMouseUp(mover, "RightButton")
    check(RogueUIDB.features.resources.layout.point[5] == -184 and frame._points[1][5] == -184, "the anchors still find defaults")
    noErrors("with Store hidden")
end)

-- Own hands widget parts to the registry. ActionButton took it before the seal; a feature has no use for it.
scenario("seal_hides_own", function()
    local ns = boot(nil)
    refused(function() return ns.platform.Own end, "ns.platform.Own", "Own above the shared layers")
    check(type(ns.platform.Feature) == "function" and type(ns.ui.ActionButton) == "function", "the rest of the API reads as before")
    noErrors("with Own hidden")
end)

-- rawset goes around the seal, so the seal looks for keys rawset left after the files load and after the features start.
scenario("seal_rawset_on_load", function()
    local err = errorOf(function()
        bootWith(function(ns) rawset(ns, "sapExport", {}) end)
    end)
    check(err and err:find("sealed: ns.sapExport was set with rawset", 1, true), "rawset into ns found: " .. tostring(err))
end)

scenario("seal_rawset_on_enable", function()
    local err = errorOf(function()
        bootWith(function(ns)
            local platform = ns.platform
            local f = platform.Feature("rawsetter", { title = "Test", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
            function f:OnEnable() rawset(platform, "sapSlots", function() end) end
            function f:OnDisable() end
            function f:OnSettings() end
        end)
    end)
    check(err and err:find("sealed: ns.platform.sapSlots was set with rawset", 1, true),
        "rawset into a view found after the features start: " .. tostring(err))
end)

-- A refused write inside OnEnable reaches the error handler, so smoke.lua fails any scenario where it happens.
scenario("seal_refuses_in_on_enable", function()
    wow.echoErrors = false
    bootWith(function(ns)
        local ui = ns.ui
        local f = ns.platform.Feature("exporter", { title = "Test", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
        function f:OnEnable() ui.SapSlots = function() end end
        function f:OnDisable() end
        function f:OnSettings() end
    end)
    -- The registry retries a failed OnEnable at the next gate transition, so the refusal may repeat; every error is it.
    local refusedOnly = #wow.errors >= 1
    for _, e in ipairs(wow.errors) do
        refusedOnly = refusedOnly and e:find("sealed: ns.ui.SapSlots cannot be set", 1, true) ~= nil
    end
    check(refusedOnly, "the write in OnEnable was refused: " .. table.concat(wow.errors, "; "))
    wow.errors = {}
end)
