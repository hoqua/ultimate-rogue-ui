-- Scenarios for moving the frames: the settings window steps aside for the bar at the top of the screen, whose Lock,
-- Escape or /rui lock brings it back; test mode fills every part with samples while the frames move; a feature's reset
-- puts its part back in the column.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local function descendants(obj, out)
    out = out or {}
    for _, child in ipairs(obj.children) do
        out[#out + 1] = child
        descendants(child, out)
    end
    return out
end
local function buttonIn(root, text)
    for _, obj in ipairs(descendants(root)) do
        if obj.objType == "Button" and obj.text == text then return obj end
    end
end
local function openWindow()
    wow.cursor = { 1, 1 }
    SlashCmdList.ROGUEUI("")
    return RogueUISettingsFrame
end
-- The client's Escape: it hides every special frame shown (UIParent.lua, CloseSpecialWindows).
local function escape()
    for _, name in ipairs(UISpecialFrames) do
        local frame = _G[name]
        if frame and frame.shown then frame:Hide() end
    end
end
local function enterCombat()
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
end
local function leaveCombat()
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
end
local function moverShown(slot) return h.overlayOf(h.box(slot)).shown end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function top(frame)
    local _, bottom, _, height = wow.rect(frame)
    return bottom + height
end
-- Drags a slot's mover by dx, dy in UIParent units.
local function drag(slot, dx, dy)
    local mover = h.overlayOf(h.box(slot))
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 683 + dx, 384 + dy }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
end

-- Move frames hides the window and shows the bar with the hint, Lock and Reset positions; Lock locks and brings the
-- window back. Escape does the same. Unlocked from /rui, a lock opens no window. Alt-Z hides the bar and locks nothing.
scenario("moving_window_steps_aside_for_the_bar", function()
    local ns = boot(nil)
    local anchors = ns.ui.anchors
    check(RogueUIUnlockedBar == nil or not RogueUIUnlockedBar.shown, "locked: no bar")
    local w = openWindow()
    buttonIn(w, "Move frames"):Click()
    local bar = RogueUIUnlockedBar
    check(not anchors.IsLocked() and not w.shown, "unlocked, the window out of the way")
    check(bar and bar.shown and bar.title.text == "RogueUI", "the bar shows, titled RogueUI")
    check(bar.parent == UIParent and bar._points[1][1] == "TOP" and bar._points[1][3] == "TOP", "at the screen's top")
    check(moverShown("timers") and moverShown("weapons"), "every mover shows")
    local hint
    for _, obj in ipairs(descendants(bar)) do
        if obj.objType == "FontString" and obj.text and obj.text:find("^Drag a frame") then hint = obj end
    end
    check(hint, "the bar says what to do")
    local lock, reset = buttonIn(bar, "Lock"), buttonIn(bar, "Reset positions")
    check(lock and reset, "Lock and Reset positions on the bar")
    lock:Click()
    check(anchors.IsLocked() and not bar.shown and w.shown, "Lock locks, hides the bar and brings the window back")
    check(not moverShown("timers"), "the movers hide")
    -- Escape locks too.
    local listed = false
    for _, name in ipairs(UISpecialFrames) do listed = listed or name == "RogueUIUnlockedBar" end
    check(listed, "the bar is a special frame, which Escape hides")
    buttonIn(w, "Move frames"):Click()
    escape()
    check(anchors.IsLocked() and w.shown, "Escape locks and brings the window back")
    -- Unlocked from /rui, the lock opens no window.
    w:Hide()
    SlashCmdList.ROGUEUI("unlock")
    check(bar.shown and not anchors.IsLocked(), "/rui unlock shows the bar")
    lock:Click()
    check(anchors.IsLocked() and not w.shown, "a lock after /rui unlock opens no window")
    -- The whole interface hidden is no Escape.
    SlashCmdList.ROGUEUI("unlock")
    UIParent.shown = false
    bar:Hide()
    check(not anchors.IsLocked(), "Alt-Z keeps the frames unlocked")
    UIParent.shown = true
    bar:Show()
    -- A reload while unlocked shows the bar at login.
    boot(RogueUIDB)
    check(RogueUIUnlockedBar.shown and not ns.ui.anchors.IsLocked(), "after a reload the bar is there")
    noErrors("the bar")
end)

-- Combat refuses an unlock: the frames stay locked, no bar, and /rui says why. A lock in combat works.
scenario("moving_unlock_refused_in_combat", function()
    local ns = boot(nil)
    enterCombat()
    wow.printed = {}
    SlashCmdList.ROGUEUI("unlock")
    check(ns.ui.anchors.IsLocked() and not (RogueUIUnlockedBar and RogueUIUnlockedBar.shown), "still locked, no bar")
    check(table.concat(wow.printed, "\n"):find("in combat", 1, true), "/rui says why")
    leaveCombat()
    SlashCmdList.ROGUEUI("unlock")
    enterCombat()
    check(RogueUIUnlockedBar.shown, "unlocked before the fight: the bar stays, to lock")
    buttonIn(RogueUIUnlockedBar, "Lock"):Click()
    check(ns.ui.anchors.IsLocked() and not RogueUIUnlockedBar.shown, "Lock works in combat")
    leaveCombat()
    noErrors("combat")
end)

-- Reset positions asks first, then puts the column's parts and every other frame on the screen back.
scenario("moving_reset_positions_asks_first", function()
    local ns = boot(nil)
    local db = RogueUIDB.features.resources
    ns.platform.SetOption("resources", "combo", "separate")
    SlashCmdList.ROGUEUI("unlock")
    drag("weapons", 96, 64)
    db.comboLayout.point = { "CENTER", "UIParent", "CENTER", 64, 64 }
    ns.ui.anchors.Column.SetFade(40)
    ns.ui.anchors.Column.SetHidesAway(false)
    check(type(RogueUIDB.column.free) == "table", "the parts free")
    buttonIn(RogueUIUnlockedBar, "Reset positions"):Click()
    local popup = wow.popups[#wow.popups]
    check(popup and popup.which == "ROGUEUI_RESET_POSITIONS" and popup.shown, "it asks first")
    check(type(RogueUIDB.column.free) == "table", "nothing reset before the answer")
    check(wow.acceptPopup("ROGUEUI_RESET_POSITIONS"), "accepted")
    check(RogueUIDB.column.free == nil, "the column's parts back in the column")
    check(db.comboLayout.point[4] == -168 and h.screenFrame("Combo Points")._points[1][4] == -168,
        "the combo points back at their default")
    check(not ns.ui.anchors.IsLocked(), "still unlocked, to go on placing")
    check(ns.ui.anchors.Column.Fade() == 40 and ns.ui.anchors.Column.HidesAway() == false,
        "positions only: the opacity and the hiding away stay as the player set them")
    noErrors("reset positions")
end)

-- Unlocked out of combat, every part shows samples at its real size: points, energy and health filled, the timer list
-- four sample rows tall with the spells' names, Stealth's swords, Vanish and three debuffs. Combat takes the samples away
-- at once, with no protected call, and the player's values come back; after combat they return while unlocked. Locked,
-- the list is one row tall again.
scenario("moving_test_mode_fills_every_part", function()
    local ns = boot(nil)
    wow.spellNames[ns.data.spells.rupture[1]] = "Rupture"
    local parts = ns.ui.anchors.Column.Parts()
    local list = ns.ui.TimerList("timers")
    local energy, health, pips
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") == "energy" and f.parent == parts.resources then energy = f end
        if rawget(f, "kind") == "health" and f.parent == parts.resources then health = f end
        if rawget(f, "pips") and rawget(f, "spacing") and f.parent == parts.resources and not pips then pips = f end
    end
    check(energy and health and pips, "the resources' widgets")
    local row = list.root.height
    check(not ns.ui.anchors.Testing(), "locked: no test mode")
    local function sampling()
        check(ns.ui.anchors.Testing(), "test mode on")
        check(pips.pips[3].bar.value == 3 and pips.pips[4].bar.value == 3, "three sample points")
        check(energy.status.value == 60 and energy.status.max == 100, "energy at 60 of 100")
        check(health.status.value == 0.7 and health.text.text == "70%", "health at 70%")
        local shown = {}
        for _, sample in ipairs(list.samples) do
            if sample.shown then shown[#shown + 1] = sample end
        end
        check(#shown == 4 and near(list.root.height, 4 * row), "four sample rows, the list as tall: " .. list.root.height)
        local named = false
        for i, sample in ipairs(shown) do
            check(near(top(sample), top(list.root) - (i - 1) * row), "sample " .. i .. " under the one above")
            named = named or sample.name.text == "Rupture"
        end
        check(named, "a sample row names its spell")
        local _, _, _, tall = wow.rect(h.box("timers"))
        check(near(tall, 4 * row), "the timers' mover as tall as the samples: " .. tall)
        local chips = 0
        for _, child in ipairs(parts.stealth.children) do
            if rawget(child, "edge") and rawget(child, "cooldown") and child.shown then chips = chips + 1 end
        end
        local icons = 0
        for _, obj in ipairs(descendants(parts.stealth)) do
            if rawget(obj, "buttons") and rawget(obj, "SetAuras") then
                for _, button in ipairs(obj.buttons) do if button.shown then icons = icons + 1 end end
            end
        end
        check(chips == 2 and icons == 3, "Stealth shows two chips and three debuffs, got " .. chips .. ", " .. icons)
    end
    SlashCmdList.ROGUEUI("unlock")
    sampling()
    enterCombat()
    check(not ns.ui.anchors.Testing(), "combat: no test mode")
    -- In combat the client's values read secret: Lua only checks they are not the samples.
    check(not rawequal(pips.pips[3].bar.value, 3) and not rawequal(energy.status.value, 60)
        and not rawequal(health.status.value, 0.7), "the player's values")
    for _, sample in ipairs(list.samples) do check(not sample.shown, "the samples hide at once") end
    noErrors("test mode ending in combat")
    leaveCombat()
    sampling()
    SlashCmdList.ROGUEUI("lock")
    check(not ns.ui.anchors.Testing() and near(list.root.height, row), "locked: one row again")
    check(pips.pips[1].bar.value == 0 and health.text.text ~= "70%", "the player's values")
    noErrors("test mode")
end)

-- A section's reset puts its feature's part back where the column puts it; once no part stands elsewhere, the layout
-- is the column again, so a hidden part leaves no hole.
scenario("moving_section_reset_puts_the_part_back", function()
    local ns = boot(nil)
    SlashCmdList.ROGUEUI("unlock")
    local home = { weapons = { wow.rect(h.box("weapons")) }, stealth = { wow.rect(h.box("stealth")) } }
    drag("weapons", 96, 64)
    drag("stealth", -200, 0)
    local w = openWindow()
    local function sectionOf(id)
        for _, child in ipairs(w.Inset.children) do
            for _, section in ipairs(rawget(child, "sections") or {}) do
                if section.feature and section.feature.id == id then return section end
            end
        end
    end
    for _, tab in ipairs(descendants(w)) do
        if tab.objType == "Button" and tab.label and tab.label.text == "Bags & Weapons" then tab:Click() end
        if tab.objType == "Button" and tab.label and tab.label.text == "Stealth" then tab:Click() end
    end
    sectionOf("weapons").reset:Click()
    local l, b = wow.rect(h.box("weapons"))
    check(near(l, home.weapons[1]) and near(b, home.weapons[2]), "the poisons back where the column puts them")
    check(type(RogueUIDB.column.free) == "table", "Stealth still elsewhere: Free")
    sectionOf("stealth-guard").reset:Click()
    l, b = wow.rect(h.box("stealth"))
    check(near(l, home.stealth[1]) and near(b, home.stealth[2]), "Stealth back too")
    check(RogueUIDB.column.free == nil, "no part elsewhere: the column again")
    SlashCmdList.ROGUEUI("lock")
    ns.platform.SetEnabled("weapons", false)
    local parts = ns.ui.anchors.Column.Parts()
    check(near(top(parts.stealth), top(parts.resources)), "a hidden part leaves no hole")
    noErrors("section reset")
end)
