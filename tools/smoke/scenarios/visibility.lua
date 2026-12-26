-- When Ultimate Rogue UI shows itself: nothing on a class it is not for, the column under the character faded out of combat
-- and unseen while something else drives the character, and Sap Helper's marks only once Sap is learned.
local h = ...
local wow, scenario, check, noErrors, boot = h.wow, h.scenario, h.check, h.noErrors, h.boot

local SAP, HUMANOID, BEAST = 6770, 7, 1

local function descendants(obj, out)
    out = out or {}
    for _, child in ipairs(obj.children) do
        out[#out + 1] = child
        descendants(child, out)
    end
    return out
end
local function findIn(root, pred)
    for _, obj in ipairs(descendants(root)) do if pred(obj) then return obj end end
end
local function textIn(root, text)
    return findIn(root, function(o) return o.objType == "FontString" and o.text == text end)
end
local function open()
    wow.cursor = { 1, 1 }
    SlashCmdList.ULTIMATEROGUEUI("")
    return UltimateRogueUISettingsFrame
end
-- The alpha a frame shows at: its own times every parent's.
local function seen(frame)
    local alpha = 1
    while frame do
        alpha = alpha * frame.alpha
        frame = frame.parent
    end
    return alpha
end
local function near(a, b) return math.abs(a - b) < 1e-6 end
-- Every part under the character, by slot, at the alpha it shows at.
local function looks()
    local out = {}
    for slot, part in pairs(h.ns.ui.anchors.Column.Parts()) do out[slot] = seen(part) end
    return out
end
local function allAt(alpha, what)
    local count = 0
    for slot, shown in pairs(looks()) do
        check(near(shown, alpha), what .. ": " .. slot .. " at " .. alpha .. ", got " .. shown)
        count = count + 1
    end
    check(count == 4, what .. ": the four parts under the character, got " .. count)
end
local function plate(token, unit)
    wow.units[token] = unit
    wow.plates[token] = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", token)
end
-- Sap Helper's marks shown on the token's plate.
-- The marks that show on the token's plate: hung from it, straight or through Sap Helper's slot, with alpha above 0.
local function marksShown(token)
    local n = 0
    for _, f in ipairs(wow.all()) do
        local plate = wow.plates[token]
        local on = f.parent == plate or f.parent ~= nil and f.parent.parent == plate
        if rawget(f, "slash") ~= nil and on and f:IsVisible() and f:GetAlpha() > 0 then n = n + 1 end
    end
    return n
end
local function fight(on)
    wow.combat = on
    wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

-- A mage logs in: no column, no marks on plates, no chat line; /uri opens the settings, whose General says Ultimate Rogue UI is
-- for rogues, and a feature turned on there stays off.
scenario("visibility_nothing_on_another_class", function()
    wow.class = "MAGE"
    local ns = boot(nil)
    check(h.column() == nil and next(ns.ui.anchors.Column.Parts()) == nil, "no column under the character")
    plate("nameplate1", { guid = "Creature-1", name = "Wolf", creature = BEAST })
    check(marksShown("nameplate1") == 0, "no Sap Helper mark on a plate")
    check(#wow.printed == 0, "no chat line at login: " .. table.concat(wow.printed, "; "))
    local w = open()
    check(w.shown, "/uri opens the settings")
    check(textIn(w, "Ultimate Rogue UI is for rogues, so it shows nothing on this character. These settings are shared."),
        "General says Ultimate Rogue UI is for rogues")
    ns.platform.SetEnabled("resources", false)
    ns.platform.SetEnabled("resources", true)
    SlashCmdList.ULTIMATEROGUEUI("unlock")
    check(ns.ui.anchors.IsLocked() and wow.printed[#wow.printed]:find("Ultimate Rogue UI is for rogues", 1, true),
        "/uri unlock refused, and why")
    check(h.column() == nil, "a feature turned on still starts nothing")
    check(UltimateRogueUIDB.features.resources.enabled == true, "the wish is saved for the rogues")
    noErrors("on a mage")
end)

-- A rogue logged out with the frames unlocked; his mage logs in on the same account settings: no mover bar.
scenario("visibility_no_mover_bar_on_another_class", function()
    wow.class = "MAGE"
    boot({ version = 2, theme = "blizzard", locked = false })
    check(not (UltimateRogueUIUnlockedBar and UltimateRogueUIUnlockedBar.shown), "no Lock bar on a mage")
    noErrors("unlocked on a mage")
end)

scenario("visibility_a_rogue_says_nothing_of_it", function()
    boot(nil)
    check(h.column() ~= nil, "a rogue gets his column")
    check(#wow.printed == 1 and wow.printed[1]:find("loaded", 1, true), "and the login line")
    check(not textIn(open(), "Ultimate Rogue UI is for rogues, so it shows nothing on this character. These settings are shared."),
        "General keeps its own sentence")
    noErrors("on a rogue")
end)

-- By default nothing fades. At 40% out of combat the column fades in either layout, comes back in full in combat,
-- in Stealth and with a living enemy targeted, and stands in full while unlocked.
scenario("visibility_column_fades_out_of_combat", function()
    local ns = boot(nil)
    local column = ns.ui.anchors.Column
    allAt(1, "by default")
    local w = open()
    local row = textIn(w, "Out of combat opacity (%)").parent
    local slider = findIn(row, function(o) return rawget(o, "Slider") ~= nil end)
    slider:SetValue(40)
    check(column.Fade() == 40 and UltimateRogueUIDB.fade == 40, "the General slider saves 40")
    allAt(0.4, "out of combat")
    fight(true)
    allAt(1, "in combat")
    fight(false)
    allAt(0.4, "combat over")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    allAt(1, "in Stealth")
    wow.stealthed = false
    wow.fire("UPDATE_STEALTH")
    allAt(0.4, "out of Stealth")
    wow.units.target = { guid = "Creature-1", name = "Defias Pillager" }
    wow.fire("PLAYER_TARGET_CHANGED")
    allAt(1, "an enemy targeted")
    wow.attackable.target = false
    wow.fire("PLAYER_TARGET_CHANGED")
    allAt(0.4, "a friend targeted")
    wow.attackable.target = nil
    wow.units.target.dead = true
    wow.fire("PLAYER_TARGET_CHANGED")
    allAt(0.4, "a corpse targeted")
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    ns.ui.anchors.SetLocked(false)
    allAt(1, "unlocked")
    -- A dragged part stands in its own box, which fades with the column.
    local mover = h.overlayOf(h.box("weapons"))
    wow.cursor = { 683, 384 }
    mover.scripts.OnDragStart(mover)
    wow.cursor = { 783, 384 }
    wow.advance(0.05)
    mover.scripts.OnDragStop(mover)
    ns.ui.anchors.SetLocked(true)
    check(type(UltimateRogueUIDB.column.free) == "table", "the layout is Free")
    allAt(0.4, "locked again, Free")
    column.Reset()
    column.ResetVisibility()
    allAt(1, "General's reset: full again")
    check(UltimateRogueUIDB.fade == 100, "and saved")
    noErrors("fading")
end)

-- The range dim and the fade multiply: each sits on a frame of its own, the dim on the part and the fade on the
-- column, so neither writes over the other.
scenario("visibility_fade_and_range_dim_multiply", function()
    local ns = boot(nil)
    ns.ui.anchors.Column.SetFade(40)
    local part = ns.ui.anchors.Column.Parts().resources
    local energy
    for _, f in ipairs(wow.all()) do
        if rawget(f, "kind") == "energy" and f.parent == part then energy = f end
    end
    wow.known[1752], wow.inRange = true, false
    wow.units.target = { guid = "Creature-1", name = "Kobold" }
    wow.fire("PLAYER_TARGET_CHANGED")
    check(energy.alpha == 0.4 and part.alpha == 1 and near(looks().resources, 1), "an enemy out of reach: the fade lifts, the energy dims")
    wow.inRange = true
    wow.tick("resources")
    check(near(looks().resources, 1), "in reach: in full")
    wow.units.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(part.alpha == 1 and near(looks().resources, 0.4), "no target: the fade alone")
    part:SetAlpha(0.5)
    check(near(looks().resources, 0.2), "a part's own alpha under the fade: 0.4 x 0.5, " .. looks().resources)
    noErrors("both alphas")
end)

-- In a vehicle, on a flight path and in a pet battle the column is unseen, in combat too, through alpha alone; with
-- the General toggle off it stays.
scenario("visibility_column_hides_when_away", function()
    local ns = boot(nil)
    local column = ns.ui.anchors.Column
    check(column.HidesAway() == true, "on by default")
    wow.vehicle = true
    wow.fire("UNIT_ENTERED_VEHICLE", "player")
    allAt(0, "in a vehicle")
    fight(true)
    allAt(0, "in a vehicle, in combat")
    wow.vehicle = false
    wow.fire("UNIT_EXITED_VEHICLE", "player")
    allAt(1, "out of the vehicle, in combat")
    fight(false)
    for _, part in pairs(column.Parts()) do check(part.shown, "no part hid for it") end
    wow.fire("PLAYER_CONTROL_LOST")
    wow.taxi = true
    allAt(1, "control lost, not on the flight path yet")
    wow.advance(0.6)
    allAt(0, "on a flight path, a moment later")
    wow.taxi = false
    wow.fire("PLAYER_CONTROL_GAINED")
    allAt(1, "landed")
    wow.fire("PET_BATTLE_OPENING_START")
    allAt(0, "in a pet battle")
    local w = open()
    local away = findIn(w, function(o) return o.objType == "CheckButton" and o.Text.text == "Hide on flight paths and in vehicles" end)
    check(away and away:GetChecked(), "General shows the toggle on")
    away:Click()
    check(column.HidesAway() == false and UltimateRogueUIDB.hideAway == false, "off, and saved")
    allAt(1, "the toggle off: shown in a pet battle")
    away:Click()
    wow.fire("PET_BATTLE_CLOSE")
    allAt(1, "the pet battle over")
    noErrors("away")
end)

-- A rogue under level 10 does not know Sap: Sap Helper marks nothing, neither in combat nor never. Learning it shows
-- the marks at once.
scenario("visibility_sap_marks_wait_for_sap", function()
    wow.known[SAP] = nil
    boot(nil)
    wow.inCombat.nameplate1 = true
    plate("nameplate1", { guid = "Creature-1", name = "Bandit", creature = HUMANOID })
    plate("nameplate2", { guid = "Creature-2", name = "Wolf", creature = BEAST })
    check(marksShown("nameplate1") == 0 and marksShown("nameplate2") == 0, "no Sap yet: no mark")
    wow.known[SAP] = true
    wow.fire("SPELLS_CHANGED")
    check(marksShown("nameplate1") == 1, "Sap learned: the crossed-out Sap on the fighter")
    check(marksShown("nameplate2") == 1, "and the crossed-out Sap on the beast, out of combat")
    noErrors("Sap learned")
end)
