-- Scenarios for the secure buttons features make: a button acts only while the feature that made it is active.
-- /click presses a hidden button too, so a stopped feature's button must carry no action at all, whatever it shows.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local BOX, DEADLY, INSTANT = 4632, 8985, 8928
local WHITE = { r = 1, g = 1, b = 1 }
local MOUSE = { "LeftButton", "RightButton", "MiddleButton", "Button4" }

-- A world where every secure button has something to do: Pick Lock known, a locked box in the bags and in trade slot 7,
-- and a poison chosen for each hand.
local function world()
    wow.known[1804] = true
    wow.itemNames[BOX] = "Ornate Bronze Lockbox"
    wow.lines[BOX] = { { leftText = "Locked", leftColor = WHITE } }
    wow.itemNames[DEADLY] = "Deadly Poison IV"
    wow.itemNames[INSTANT] = "Instant Poison VI"
    wow.bags[0] = { DEADLY, INSTANT, BOX }
    wow.trade[7] = BOX
    wow.weapons[16], wow.weapons[17] = Enum.ItemWeaponSubclass.Dagger, Enum.ItemWeaponSubclass.Dagger
    return boot({ version = 1, theme = "blizzard", locked = true,
        features = { weapons = { choice = { [16] = DEADLY, [17] = INSTANT } } } })
end

-- Every secure button made so far, whoever made it.
local function secureButtons()
    local list = {}
    for _, f in ipairs(wow.all()) do
        if f.template == "SecureActionButtonTemplate" then list[#list + 1] = f end
    end
    return list
end

-- A button carries nothing when no mouse button resolves to an action and no attribute is left on it.
local function dead(button)
    for _, mouse in ipairs(MOUSE) do
        if wow.resolve(button, mouse) ~= nil then return false end
    end
    return next(button.attributes) == nil
end

-- What /click does with each named button now, by the feature that made it.
local function lockpickLive()
    local kind, a = wow.resolve(UltimateRogueUILockpick, "LeftButton")
    local tradeKind, t = wow.resolve(UltimateRogueUILockpickTrade, "LeftButton")
    return kind == "spell" and a.spell == 1804 and a.targetBag == 0 and a.targetSlot == 3
        and tradeKind == "macro" and t.macrotext == "/cast Pick Lock\n/click TradeRecipientItem7ItemButton"
end
local function weaponsLive()
    local mhKind, mh = wow.resolve(UltimateRogueUIWeaponsMainHand, "LeftButton")
    local ohKind, oh = wow.resolve(UltimateRogueUIWeaponsOffHand, "LeftButton")
    return mhKind == "item" and mh.item == "item:" .. DEADLY and mh.targetSlot == 16
        and ohKind == "item" and oh.item == "item:" .. INSTANT and oh.targetSlot == 17
end
-- What fn finds out of combat: in combat the bag button refuses every click, whatever it carries.
local function outOfCombat(fn)
    local was = wow.combat
    wow.combat = false
    local result = fn()
    wow.combat = was
    return result
end
local function lockpickDead() return dead(UltimateRogueUILockpick) and dead(UltimateRogueUILockpickTrade) end
local function weaponsDead() return dead(UltimateRogueUIWeaponsMainHand) and dead(UltimateRogueUIWeaponsOffHand)
    and dead(UltimateRogueUIWeaponsMainHandBuff) and dead(UltimateRogueUIWeaponsOffHandBuff) and dead(UltimateRogueUIWeaponsCoat) end

scenario("buttons_disabled_carry_nothing", function()
    local ns = world()
    local p = ns.platform
    check(#secureButtons() == 7, "two lockpick and four weapons buttons and the coat key, got " .. #secureButtons())
    check(lockpickLive() and weaponsLive(), "enabled: every button acts")
    p.SetEnabled("lockpick", false)
    check(lockpickDead(), "lockpick disabled: /click UltimateRogueUILockpick and UltimateRogueUILockpickTrade do nothing")
    check(weaponsLive(), "the other feature's buttons are left alone")
    p.SetEnabled("weapons", false)
    check(weaponsDead(), "weapons disabled: /click UltimateRogueUIWeaponsMainHand and UltimateRogueUIWeaponsOffHand do nothing")
    wow.fire("BAG_UPDATE_DELAYED")
    wow.fire("TRADE_SHOW")
    check(lockpickDead() and weaponsDead(), "events while disabled arm nothing")
    p.SetEnabled("lockpick", true)
    p.SetEnabled("weapons", true)
    check(lockpickLive() and weaponsLive(), "enabled again: the same actions as before")
    -- Every feature off: no secure button anyone made does anything.
    for _, feature in ipairs(p.Features()) do p.SetEnabled(feature.id, false) end
    for _, button in ipairs(secureButtons()) do check(dead(button), tostring(button.name) .. " carries nothing") end
    for _, feature in ipairs(p.Features()) do p.SetEnabled(feature.id, true) end
    check(lockpickLive() and weaponsLive(), "every feature back: every button acts")
    noErrors("toggling the features with secure buttons")
end)

scenario("buttons_disabled_in_combat", function()
    local ns = world()
    local p = ns.platform
    wow.combat = true
    p.SetEnabled("lockpick", false)
    p.SetEnabled("weapons", false)
    check(outOfCombat(lockpickLive) and weaponsLive(), "in combat the client keeps the attributes as they are")
    check(wow.resolve(UltimateRogueUILockpick, "LeftButton") == nil, "and the bag button does nothing in combat")
    noErrors("disabling in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lockpickDead() and weaponsDead(), "after combat: disarmed")
    wow.combat = true
    p.SetEnabled("lockpick", true)
    p.SetEnabled("weapons", true)
    check(lockpickDead() and weaponsDead(), "enabled in combat: still nothing until it ends")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lockpickLive() and weaponsLive(), "after combat: armed with what the features set")
    wow.combat = true
    p.SetEnabled("weapons", false)
    p.SetEnabled("weapons", true)
    p.SetEnabled("lockpick", false)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(weaponsLive() and lockpickDead(), "the last wish of the fight wins")
    noErrors("after combat")
end)

scenario("buttons_failed_start_disarmed", function()
    wow.echoErrors = false
    -- Each feature fails at the end of OnEnable, after its buttons are built and given their attributes:
    -- weapons when it starts its ticker, lockpick when it reads the trade slot.
    local failing = true
    local newTicker, tradeItem = C_Timer.NewTicker, C_TooltipInfo.GetTradeTargetItem
    C_Timer.NewTicker = function(...)
        if failing and debug.getinfo(2, "S").source:find("/features/weapons/", 1, true) then error("stub: no ticker now") end
        return newTicker(...)
    end
    C_TooltipInfo.GetTradeTargetItem = function(...)
        if failing then error("stub: the trade slot cannot be read now") end
        return tradeItem(...)
    end
    local ns = world()
    -- The login's PLAYER_ENTERING_WORLD is a gate event, so each start may have failed more than once by now.
    local weapons, lockpick, other = 0, 0, 0
    for _, err in ipairs(wow.errors) do
        if err:find("stub: no ticker now", 1, true) then
            weapons = weapons + 1
        elseif err:find("stub: the trade slot", 1, true) then
            lockpick = lockpick + 1
        else
            other = other + 1
        end
    end
    check(weapons > 0 and lockpick > 0 and other == 0, "both starts failed, nothing else: " .. table.concat(wow.errors, "; "))
    check(UltimateRogueUILockpick and UltimateRogueUILockpickTrade and UltimateRogueUIWeaponsMainHand and UltimateRogueUIWeaponsOffHand,
        "the buttons were built before the failure")
    check(lockpickDead() and weaponsDead(), "a failed start leaves its buttons disarmed")
    wow.errors = {}
    failing = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(lockpickLive() and weaponsLive(), "the retry after the gate's next event arms them")
    check(#secureButtons() == 7, "the retry builds no second button")
    ns.platform.SetEnabled("weapons", false)
    check(weaponsDead(), "and they disarm again on disable")
    noErrors("after the retry")
end)
