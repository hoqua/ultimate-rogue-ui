-- Scenarios for features/cc-portrait, the AuraList widget and features/stealth-guard.
local h = ...
local wow, scenario, check, throws, noErrors, boot = h.wow, h.scenario, h.check, h.throws, h.noErrors, h.boot

-- cc-portrait ------------------------------------------------------------------------------------------------
-- The widget whose AuraContainer watches unit with a slot or group on filter.
local function auraWidget(unit, filter)
    local found = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == unit then
            local s = f.slots.RogueUI or f.groups.RogueUI
            if s and s.filter == filter then found[#found + 1] = f.parent end
        end
    end
    return found[1], #found
end
-- The big CC icons on the target: each a widget whose AuraContainer watches the target's crowd control.
local function ccIcons()
    local found = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "target" then
            local s = f.slots.RogueUI
            if s and s.filter:find("^HARMFUL|CROWD_CONTROL") then found[#found + 1] = f.parent end
        end
    end
    return found
end
-- The icon on the target's body.
local function bodyIcon()
    return ccIcons()[1]
end
-- Whatever the addon hung on the client's target frame.
local function onTargetFrame()
    local found = 0
    for _, f in ipairs(wow.all()) do
        if f.parent == TargetFrame and f ~= TargetFrame.TargetFrameContainer then found = found + 1 end
    end
    return found
end
-- Whether every CC icon keeps only the player's own control: the filter word PLAYER.
local function candidates(mine)
    local want = mine and "HARMFUL|CROWD_CONTROL|PLAYER" or "HARMFUL|CROWD_CONTROL"
    for _, icon in ipairs(ccIcons()) do
        if icon.container.slots.RogueUI.filter ~= want then return false end
    end
    return true
end

-- One icon for the target, on its body; nothing on the client's target frame, whose portrait the player often hides.
scenario("cc_portrait", function()
    local ns = boot(nil)
    local p = ns.platform
    check(#ccIcons() == 1, "one CC icon on the target, got " .. #ccIcons())
    local body = bodyIcon()
    check(body.size == "big" and #body.buttons == 1, "big, with one slot")
    check(not body.shown, "it waits for a target with a plate")
    check(onTargetFrame() == 0, "nothing on the target frame")
    check(candidates(nil), "CC from anyone")
    check(#wow.printed == 1, "no message")

    p.SetOption("cc-portrait", "onlyMine", true)
    check(candidates(true), "only my control, on both")
    p.SetOption("cc-portrait", "onlyMine", false)
    check(candidates(nil), "anyone's control again")

    p.SetEnabled("cc-portrait", false)
    check(not body.shown, "disabled: hidden")
    p.SetEnabled("cc-portrait", true)
    check(#ccIcons() == 1 and bodyIcon() == body, "re-enabled: the same icon")

    wow.combat = true
    p.SetOption("cc-portrait", "onlyMine", true)
    wow.fire("PLAYER_REGEN_DISABLED")
    check(candidates(nil), "candidate waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(candidates(true), "applied after combat")
    noErrors("cc-portrait")
end)

-- The icon on the body is a square button that wears each theme's border.
scenario("cc_icon_wears_the_theme", function()
    local ns = boot(nil)
    local body = bodyIcon()
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        check(ns.ui.Theme.Applied(body) == theme and next(body.buttons[1].icon.masks or {}) == nil
            and body.buttons[1].border.backdrop ~= nil, theme .. ": square, with the theme's border")
    end
    noErrors("the icon in every theme")
end)

-- The body toggle did what "Enabled" does once the portrait went: a save with the body off turns the feature off
-- (version 12), and no icon is made until it is turned on.
scenario("cc_portrait_icons_made_on_demand", function()
    local ns = boot({ version = 5, theme = "blizzard", locked = true,
        features = { ["cc-portrait"] = { enabled = true, body = false } } })
    local db = RogueUIDB.features["cc-portrait"]
    check(RogueUIDB.version >= 12 and db.body == nil and db.enabled == false, "body off became the feature off")
    check(#ccIcons() == 0, "off: no icon made")
    ns.platform.SetEnabled("cc-portrait", true)
    check(#ccIcons() == 1, "on: the icon")
    noErrors("made on demand")
end)

-- A unit frame addon can take the client's target frame away: the icon on the body never needed it, so nothing is
-- said in chat.
scenario("cc_without_a_target_frame", function()
    TargetFrame = nil
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(#ccIcons() == 1 and bodyIcon().shown and bodyIcon().parent == plate, "the body icon on the plate")
    ns.platform.SetEnabled("cc-portrait", false)
    ns.platform.SetEnabled("cc-portrait", true)
    for _, line in ipairs(wow.printed) do check(not line:find("target frame", 1, true), "nothing said: " .. line) end
    noErrors("no target frame")
end)

scenario("cc_portrait_toggled_in_pvp_match", function()
    local ns = boot({ version = 5, theme = "blizzard", locked = true,
        features = { ["cc-portrait"] = { enabled = false } } })
    local p = ns.platform
    wow.restrict("PvPMatch", true)
    p.SetEnabled("cc-portrait", true)
    p.SetOption("cc-portrait", "onlyMine", true)
    p.SetEnabled("cc-portrait", false)
    p.SetEnabled("cc-portrait", true)
    noErrors("toggling in a PvP match")
    check(#ccIcons() == 1, "one live slot, made while auras are secret")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    check(#ccIcons() == 1 and #bodyIcon().buttons == 1, "one icon with one slot after the match")
    check(candidates(true), "with the option set during the match")
    p.SetEnabled("cc-portrait", false)
    p.SetEnabled("cc-portrait", true)
    check(#ccIcons() == 1, "still one after more toggles")
end)

-- On the target's body: the icon's centre BODY pixels under the centre of the target's health bar, plus the offset,
-- in the plate's own scale.
local BODY = 100
local PLATE_KINDS = {
    { name = "blizzard", make = wow.blizzardPlate, bar = function(plate) return plate.UnitFrame.healthBar end },
    { name = "plater", make = wow.platerPlate, bar = function(plate) return plate.unitFrame.healthBar end },
}
local function target(token, plate)
    wow.plates[token] = plate
    if plate then wow.fire("NAME_PLATE_UNIT_ADDED", token) end
    wow.target = token
    wow.fire("PLAYER_TARGET_CHANGED")
end
local function centre(frame)
    local l, b, w, hgt = wow.rect(frame)
    return l + w / 2, b + hgt / 2
end
-- Whether the icon shows on plate, its centre x, y of the plate's pixels from the centre of bar.
local function onBody(icon, plate, bar, x, y)
    local p = icon._points[1]
    if not (icon.shown and icon.parent == plate and #icon._points == 1) then return false end
    if not (p[1] == "CENTER" and p[2] == bar and p[3] == "CENTER" and p[4] == x and p[5] == y) then return false end
    local scale = plate:GetScale()
    local ix, iy = centre(icon)
    local bx, by = centre(bar)
    return math.abs(ix - bx - x * scale) < 1e-6 and math.abs(iy - by - y * scale) < 1e-6
end

scenario("cc_every_plate", function()
    local ns = boot(nil)
    local p, filter = ns.platform, "HARMFUL|CROWD_CONTROL"
    local function add(unit, plate)
        wow.plates[unit] = plate
        wow.fire("NAME_PLATE_UNIT_ADDED", unit)
        return auraWidget(unit, filter)
    end
    local first, second = wow.platerPlate(), wow.blizzardPlate()
    target("nameplate1", first)
    local other = add("nameplate2", second)
    check(other and onBody(other, second, second.UnitFrame.healthBar, 0, -BODY), "another enemy without targeting")
    check(not auraWidget("nameplate1", filter).shown, "no duplicate on the target")
    wow.attackable.nameplate3 = false
    check(not add("nameplate3", wow.platerPlate()), "no slot for a friend")
    wow.attackable.nameplate3 = true
    wow.fire("UNIT_FACTION", "nameplate3")
    check(auraWidget("nameplate3", filter).shown, "the friend turned hostile")
    p.SetOption("cc-portrait", "size", 96)
    p.SetOption("cc-portrait", "offset", { x = 4, y = -3 })
    for _, icon in ipairs({ bodyIcon(), other }) do
        check(select(3, wow.rect(icon)) == 96 and icon.buttons[1].text:GetEffectiveScale() == 96 / 56,
            "icon and timer scale together")
        check(icon._points[1][4] == 4 and icon._points[1][5] == -103, "offset stays in plate pixels")
    end
    p.SetOption("cc-portrait", "onlyMine", true)
    check(other.container.slots.RogueUI.filter == "HARMFUL|CROWD_CONTROL|PLAYER", "filter follows the setting")
    filter = "HARMFUL|CROWD_CONTROL|PLAYER"
    wow.target = "nameplate2"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not other.shown and auraWidget("nameplate1", filter).shown, "target swap hands off both icons")
    p.SetOption("cc-portrait", "everyPlate", false)
    check(not auraWidget("nameplate1", filter).shown and bodyIcon().shown, "target only")
    check(not add("nameplate4", wow.platerPlate()), "off: no new slots")
    p.SetOption("cc-portrait", "everyPlate", true)
    check(auraWidget("nameplate4", filter).shown, "on: existing plates picked up")
    p.SetEnabled("cc-portrait", false)
    check(not auraWidget("nameplate4", filter).shown and not bodyIcon().shown, "the feature off hides every icon")
    noErrors("other enemies")
end)

scenario("cc_recycle_in_combat", function()
    local ns = boot(nil)
    local unit, filter = "nameplate7", "HARMFUL|CROWD_CONTROL"
    local sap = ns.data.spells.sap[1]
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.showAura(unit, sap, "HARMFUL")
    wow.plates[unit] = wow.platerPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", unit)
    local icon = auraWidget(unit, filter)
    check(icon and icon.shown and icon.buttons[1].shown and wow.denied(icon.buttons[1]), "first seen in combat")
    check(#icon.buttons[1].text._points == 1 and #icon.buttons[1].icon._points == 1, "usable before skinning")
    wow.plates[unit] = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", unit)
    check(not icon.shown, "removed")
    wow.shown[unit] = {}
    wow.plates[unit] = wow.blizzardPlate()
    wow.fire("NAME_PLATE_UNIT_ADDED", unit)
    local again, count = auraWidget(unit, filter)
    check(count == 1 and again == icon and icon.parent == wow.plates[unit], "same token on a different frame")
    check(not icon.buttons[1].shown, "old Sap gone without UNIT_AURA")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(icon.buttons[1].border.backdrop, "skin after combat")
    noErrors("recycling a plate")
end)

-- After a /reload in combat the target's own slot shows his control at once, as a plate's slot would: the slot on his
-- plate stays hidden for him, so a slot that waited for combat to end would leave the selected enemy without one.
scenario("cc_target_after_a_reload_in_combat", function()
    wow.combat = true
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    wow.showAura("target", ns.data.spells.sap[1], "HARMFUL")
    local icon = bodyIcon()
    local button = icon and icon.buttons[1]
    check(icon and icon.shown and button and button.shown, "the Sap on the target's body, in combat")
    check(#button.icon._points == 1 and #button.text._points == 1, "usable before skinning")
    check(not auraWidget("nameplate1", "HARMFUL|CROWD_CONTROL").shown, "and no second icon on his plate")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(button.border.backdrop, "skin after combat")
    noErrors("reload in combat")
end)

-- Under the icon, as wide as it, the name of whoever put the control on: another rogue's Sap names that rogue, your
-- own names you. The client writes the name; Lua reads no aura for it, in a match neither.
scenario("cc_caster", function()
    local ns = boot(nil)
    local icon, sap = bodyIcon(), ns.data.spells.sap[1]
    local button = icon.buttons[1]
    local label = button.parts.caster
    check(label and label.alpha == 1 and not button.casterOptions.showRealmName, "native name without realm")
    check(label.width * icon.container:GetScale() == icon.width, "the name as wide as the icon: " .. label.width)
    check(#icon.container.buttons == 1, "one button: no label of the addon's own over the client's")
    wow.casters.target = { [sap] = { name = "Vale", mine = false } }
    wow.showAura("target", sap, "HARMFUL")
    check(label.shown and label.text == "Vale", "another rogue's Sap: that rogue's name")
    wow.casters.target[sap] = { name = "Shadow", mine = true }
    wow.showAura("target", sap, "HARMFUL")
    check(label.shown and label.text == "Shadow", "your own Sap: your name")
    wow.casters.target[sap] = { mine = false }
    wow.showAura("target", sap, "HARMFUL")
    check(not label.shown, "no name when unknown")
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    wow.casters.target[sap] = { name = wow.secret("caster"), mine = false }
    wow.showAura("target", sap, "HARMFUL")
    check(wow.denied(label) and issecretvalue(label.text), "only the client handles secret text")
    wow.showAura("target", sap, nil)
    check(wow.auraReads == reads, "no Lua aura reads")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    ns.platform.SetOption("cc-portrait", "onlyMine", true)
    wow.casters.target[sap] = { name = "Vale", mine = false }
    wow.showAura("target", sap, "HARMFUL")
    check(not button.shown, "only mine: another rogue's Sap stays off")
    wow.casters.target[sap] = { name = "Shadow", mine = true }
    wow.showAura("target", sap, "HARMFUL")
    check(button.shown and label.text == "Shadow", "only mine: your own shows")
    ns.platform.SetOption("cc-portrait", "caster", false)
    check(label.alpha == 0, "the name off")
    noErrors("caster names")
end)

for _, kind in ipairs(PLATE_KINDS) do
    scenario("cc_target_on_the_body_" .. kind.name, function()
        local ns = boot(nil)
        local p = ns.platform
        local icon = bodyIcon()
        check(icon and icon.size == "big" and #icon.buttons == 1, "one big icon with the client's slot")
        local button = icon.buttons[1]
        check(button.parts.cooldown and button.parts.text, "the client's swipe and countdown on it")
        check(not icon.shown, "no target: hidden")
        local plate = kind.make()
        target("nameplate1", plate)
        local bar = kind.bar(plate)
        check(onBody(icon, plate, bar, 0, -BODY), "by default on the body, " .. BODY .. " under the plate's centre")
        check(icon.level > bar.level, "above the plate")
        p.SetOption("cc-portrait", "offset", { x = 7, y = 30 })
        check(onBody(icon, plate, bar, 7, 30 - BODY), "moved by the offset")
        p.SetOption("cc-portrait", "offset", { x = 0, y = 0 })
        -- With the combo points and the energy stacked under the plate the icon stays clear of them.
        p.SetOption("resources", "energy", "plate")
        p.SetOption("resources", "comboPlate", "below")
        local l, b, w, hgt = wow.rect(icon)
        for _, f in ipairs(wow.all()) do
            if f.parent == plate and f ~= icon and f.shown and (rawget(f, "pips") or h.overlayOf(f)) then
                local fl, fb, fw, fh = wow.rect(f)
                check(b + hgt <= fb or fb + fh <= b or l + w <= fl or fl + fw <= l, "clear of the stack under the plate")
            end
        end
        -- The client scales a plate down with distance: the icon is the plate's child, so it shrinks and moves up
        -- with it and stays on the body.
        plate:SetScale(0.6)
        local _, _, iw = wow.rect(icon)
        check(onBody(icon, plate, bar, 0, -BODY) and math.abs(iw - 56 * 0.6) < 1e-6, "a far plate: smaller and closer")
        plate:SetScale(1)
        p.SetEnabled("cc-portrait", false)
        check(not icon.shown, "off: hidden")
        target("nameplate1", plate)
        check(not icon.shown, "off: a target change does not bring it back")
        p.SetEnabled("cc-portrait", true)
        check(onBody(icon, plate, bar, 0, -BODY), "on: back on the body")
        noErrors("on the " .. kind.name .. " plate")
    end)
end

-- The icon's width on the screen, and how far its centre sits under the centre of bar, both in screen pixels.
local function drawn(icon, bar)
    local _, _, w = wow.rect(icon)
    local ix, iy = centre(icon)
    local bx, by = centre(bar)
    return w, by - iy, ix - bx
end

-- Plater keeps every plate at scale 1 however far the enemy stands (nameplateMinScale 1, Plater.lua:11363), so the
-- plate does not shrink the icon. The icon shrinks with the enemy's distance itself, the target's and every other
-- enemy's, and stays on his body, which shrinks the same: its centre comes up toward the plate as it shrinks.
scenario("cc_shrinks_with_distance", function()
    local ns = boot(nil)
    local near, far = wow.platerPlate(), wow.platerPlate({ x = 300 })
    wow.distance.nameplate1, wow.distance.nameplate2 = 5, 5
    target("nameplate1", near)
    wow.plates.nameplate2 = far
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    local body, other = bodyIcon(), auraWidget("nameplate2", "HARMFUL|CROWD_CONTROL")
    local nearBar, farBar = near.unitFrame.healthBar, far.unitFrame.healthBar
    wow.advance(0.5)
    local w, down, side = drawn(body, nearBar)
    check(w == 56 and down == BODY and side == 0, "in melee: full size, on the body, got " .. w .. " at " .. down)
    check(drawn(other, farBar) == 56, "another enemy in melee: full size")
    wow.distance.nameplate1, wow.distance.nameplate2 = 40, 20
    wow.advance(0.5)
    local w40, down40 = drawn(body, nearBar)
    local w20, down20 = drawn(other, farBar)
    check(w40 <= 56 * 0.4, "the target 40 yards away: at most 40% of the size, got " .. w40)
    check(w20 < 56 and w20 > w40, "another enemy 20 yards away: smaller than in melee, bigger than at 40, got " .. w20)
    check(math.abs(down40 / w40 - BODY / 56) < 1e-6 and math.abs(down20 / w20 - BODY / 56) < 1e-6,
        "the body's middle comes up with the size")
    ns.platform.SetOption("cc-portrait", "size", 96)
    check(drawn(other, farBar) == w20 * 96 / 56, "the size setting still scales a far icon")
    ns.platform.SetOption("cc-portrait", "size", 56)
    wow.distance.nameplate1 = 5
    wow.advance(0.5)
    check(drawn(body, nearBar) == 56, "walked back into melee: full size again")
    -- No answer, or a secret one, tells nothing: the icon keeps the full size, as before.
    wow.distance.nameplate1, wow.distance.nameplate2 = nil, "secret"
    wow.advance(0.5)
    check(drawn(body, nearBar) == 56 and drawn(other, farBar) == 56, "no answer: full size")
    noErrors("shrinking with distance")
end)

-- In combat the client answers range only for a unit you can attack, and blocks the check on any other. An enemy still
-- shrinks while his aura button is locked; a unit whose hostility is secret or false is never asked about.
scenario("cc_distance_in_combat", function()
    boot(nil)
    local enemy, unknown = wow.platerPlate(), wow.platerPlate({ x = 300 })
    wow.combat = true
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.distance.nameplate1, wow.distance.nameplate2 = 40, 40
    wow.attackable.nameplate2 = wow.secret("attackable")
    target("nameplate1", enemy)
    wow.plates.nameplate2 = unknown
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
    wow.advance(0.5)
    local body = bodyIcon()
    check(wow.denied(body.buttons[1]), "the aura button is locked")
    check(drawn(body, enemy.unitFrame.healthBar) <= 56 * 0.4, "the enemy 40 yards away shrinks in combat")
    local other = auraWidget("nameplate2", "HARMFUL|CROWD_CONTROL")
    check(drawn(other, unknown.unitFrame.healthBar) == 56, "secret hostility: not asked, full size")
    noErrors("range checks in combat")
end)

-- A plate with secret geometry, as in dungeons: the icon only sets points on it and reads nothing, so it stands
-- where it stands on any plate, and moves with the offset, without an error.
scenario("cc_target_on_a_plate_with_secret_geometry", function()
    local ns = boot(nil)
    local icon = bodyIcon()
    local plate = wow.platerPlate({ secret = true })
    target("nameplate1", plate)
    local bar = plate.unitFrame.healthBar
    local p = icon._points[1]
    check(icon.shown and icon.parent == plate and p[2] == bar and p[4] == 0 and p[5] == -BODY, "on the body")
    ns.platform.SetOption("cc-portrait", "offset", { x = -4, y = 12 })
    p = icon._points[1]
    check(icon.shown and p[4] == -4 and p[5] == 12 - BODY, "moved by the offset")
    noErrors("on a plate with secret geometry")
end)

-- The icon follows the target from plate to plate and hides while the target has no plate, in combat and in a match
-- too, while the client locks its aura button: only the icon's own frame moves.
scenario("cc_target_follows_the_target", function()
    local ns = boot(nil)
    local icon = bodyIcon()
    local button = icon.buttons[1]
    local one, two = wow.platerPlate(), wow.blizzardPlate({ x = 300 })
    target("nameplate1", one)
    check(onBody(icon, one, one.unitFrame.healthBar, 0, -BODY), "on the first target")
    target("nameplate2", two)
    check(onBody(icon, two, two.UnitFrame.healthBar, 0, -BODY), "on the second target")
    wow.target = nil
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not icon.shown, "no target: hidden")
    target("nameplate3", nil)
    check(not icon.shown, "a target with no plate on the screen: hidden")
    wow.plates.nameplate3 = wow.platerPlate({ x = -300 })
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    check(onBody(icon, wow.plates.nameplate3, wow.plates.nameplate3.unitFrame.healthBar, 0, -BODY),
        "its plate comes into view: on it")
    wow.plates.nameplate3 = nil
    wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    check(not icon.shown, "its plate goes: hidden")
    noErrors("out of combat")

    for _, how in ipairs({ "combat", "match" }) do
        if how == "combat" then
            wow.fire("PLAYER_REGEN_DISABLED")
            wow.combat = true
        else
            wow.restrict("PvPMatch", true)
        end
        check(wow.denied(button) and not wow.denied(icon), how .. ": the client locks the aura button, not the icon")
        check(button._points[1][2] == icon, how .. ": the button hangs from the icon")
        target("nameplate1", one)
        check(onBody(icon, one, one.unitFrame.healthBar, 0, -BODY), how .. ": follows to the first target")
        target("nameplate2", two)
        check(onBody(icon, two, two.UnitFrame.healthBar, 0, -BODY), how .. ": and to the second")
        target("nameplate4", nil)
        check(not icon.shown, how .. ": hidden with no plate")
        wow.plates.nameplate2 = nil
        wow.fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
        target("nameplate1", one)
        check(onBody(icon, one, one.unitFrame.healthBar, 0, -BODY), how .. ": back on the first")
        wow.plates.nameplate2 = two
        wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
        noErrors(how .. ", with the aura button locked")
        if how == "combat" then
            wow.combat = false
            wow.fire("PLAYER_REGEN_ENABLED")
        else
            wow.restrict("PvPMatch", false)
            wow.advance(0.05)
        end
    end
    -- A plate that refuses the anchor hides the icon without an error.
    target("nameplate5", wow.forbiddenPlate())
    check(not icon.shown, "a forbidden plate: hidden")
    noErrors("following the target")
end)

-- Turned off, the icon stays hidden whatever the target does; on again, it is back on the target's plate.
scenario("cc_target_off_stays_hidden", function()
    local ns = boot(nil)
    local p = ns.platform
    local icon = bodyIcon()
    local plate = wow.platerPlate()
    target("nameplate1", plate)
    p.SetEnabled("cc-portrait", false)
    check(not icon.shown, "off: hidden")
    target("nameplate1", plate)
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(not icon.shown, "off: a target change does not bring it back")
    p.SetEnabled("cc-portrait", true)
    check(onBody(icon, plate, plate.unitFrame.healthBar, 0, -BODY), "on again: on the target's body")
    noErrors("off and on")
end)

-- The one place of before version 5 became two toggles, and version 9 dropped the portrait's: whatever was saved,
-- plate, portrait or screen, from version 2 or 4, ends on the body. The offset and the rest stay; the screen's place
-- goes.
for _, from in ipairs({ { 2, "portrait" }, { 2, "screen" }, { 4, "plate" }, { 4, "portrait" }, { 4, "screen" } }) do
    scenario("cc_target_migrates_v" .. from[1] .. "_" .. from[2], function()
        boot({ version = from[1], theme = "blizzard", locked = true, features = { ["cc-portrait"] = { enabled = true,
            place = from[2], onlyMine = true, offset = { x = 3, y = -9 },
            layout = { point = { "CENTER", "UIParent", "CENTER", 40, 200 } } } } })
        local db = RogueUIDB.features["cc-portrait"]
        check(RogueUIDB.version >= 5, "the version moved on")
        check(db.enabled == true and db.body == nil and db.portrait == nil, "on, on the body, no toggles")
        check(db.place == nil and db.layout == nil, "the old place and the screen's point gone")
        check(db.onlyMine == true and db.offset.x == 3 and db.offset.y == -9, "the rest kept")
        check(#ccIcons() == 1 and onTargetFrame() == 0, "one icon, nothing on the target frame")
        noErrors("migrating")
    end)
end

-- Version 9 drops the portrait toggle, on or off; the icon on the body and the rest of the settings stay as saved.
for _, portrait in ipairs({ true, false }) do
    scenario("cc_target_migrates_v8_portrait_" .. tostring(portrait), function()
        boot({ version = 8, theme = "blizzard", locked = true, features = { ["cc-portrait"] = { enabled = true,
            body = true, portrait = portrait, size = 72, offset = { x = 5, y = 6 } } } })
        local db = RogueUIDB.features["cc-portrait"]
        check(RogueUIDB.version >= 9 and db.portrait == nil, "the portrait toggle gone")
        check(db.body == nil and db.enabled == true and db.size == 72 and db.offset.x == 5 and db.offset.y == 6, "the rest kept")
        check(#ccIcons() == 1 and onTargetFrame() == 0, "one icon, nothing on the target frame")
        noErrors("migrating the portrait")
    end)
end

-- AuraList ---------------------------------------------------------------------------------------------------
for _, theme in ipairs({ "blizzard", "minimal", "tech" }) do
    scenario("aura_list_" .. theme, function()
        local ns = boot({ version = 1, theme = theme, locked = true, features = {} })
        local list = ns.ui.AuraList(UIParent, { max = 6 })
        check(list.width == 6 * 32 + 5 * 2 and list.height == 32 and #list.buttons == 6, "sized like AuraIcon's row")
        check(list.buttons[2]._points[1][1] == "TOPLEFT" and list.buttons[2]._points[1][4] == 34, "grows right")
        for _, b in ipairs(list.buttons) do check(not b.shown, "buttons start hidden") end
        list:SetAuras({
            { icon = 136071, duration = 20, expirationTime = wow.now + 12.3, applications = 3 },
            { icon = 136006, duration = 0, expirationTime = 0, applications = 0 },
        })
        local timed, permanent = list.buttons[1], list.buttons[2]
        check(timed.shown and permanent.shown and not list.buttons[3].shown, "one button per aura")
        check(timed.icon.texture == 136071 and timed.count.text == 3 and permanent.count.text == "", "icon and stacks")
        check(timed.bar.max == 20 and timed.bar.shown and not permanent.bar.shown, "bar only for a timed aura")
        wow.advance(0.2)
        check(timed.text.text == "13" and permanent.text.text == "", "time left counts on the timed aura only")
        wow.advance(5)
        check(timed.text.text == "8" and math.abs(timed.bar.value - 7.1) < 0.11, "counts down")
        wow.advance(10)
        check(timed.text.text == "0" and timed.bar.value == 0, "stops at zero")
        list:SetAuras({ { icon = 1, duration = 120, expirationTime = wow.now + 90, applications = 0 } })
        wow.advance(0.1)
        check(timed.text.text == "2m" and not permanent.shown, "minutes past a minute; spare buttons hide")
        list:SetAuras({})
        check(list.scripts.OnUpdate == nil, "no auras, no OnUpdate")
        for _, name in ipairs({ "blizzard", "minimal", "tech" }) do ns.ui.Theme.Set(name) end
        wow.combat = true
        ns.ui.Theme.Set("tech")
        check(#wow.errors == 0, "restyles in combat too: " .. table.concat(wow.errors, "; "))
        check(throws(ns.ui.AuraList, UIParent, { max = 11 }) and throws(ns.ui.AuraList, UIParent, { grow = "NORTH" }), "bad opts")
    end)
end

-- stealth-guard ----------------------------------------------------------------------------------------------
-- The frame shows only what stands between the rogue and stealth, each thing once: a top row of chips (combat or the
-- Stealth cooldown, then Vanish while it is the way out) and the debuffs in the way, in the theme's tones.
local SWORDS = "Interface\\Icons\\Ability_DualWield"
local STEALTH, VANISH = 100000 + 1784, 100000 + 1856

-- Whether frame holds one of the feature's chips: a SpellChip, which has Display.
local function holdsChips(frame)
    for _, child in ipairs(frame.children) do
        if rawget(child, "Display") then return true end
    end
    return false
end
-- The containers on the player with a group of the addon's, in the stealth frame: the client's row and the cover
-- over Vanish.
local function guardContainers()
    local found = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "player" and f.groups.RogueUI then found[#found + 1] = f end
    end
    return found
end

-- The feature's parts: the client's row, the chips, the Lua list and the client's cover over Vanish, all in one
-- screen frame.
local function guard()
    local g = { chips = {} }
    for _, f in ipairs(guardContainers()) do
        if rawget(f.parent, "SetCandidate") and holdsChips(f.parent.parent) then g.row = f.parent end
    end
    g.frame = g.row.parent
    for _, child in ipairs(g.frame.children) do
        if rawget(child, "Display") then
            local texture = child.icon.texture
            g.chips[texture == STEALTH and "stealth" or "vanish"] = child
        end
        if rawget(child, "SetAuras") then g.list = child end
    end
    for _, f in ipairs(guardContainers()) do
        if f.parent == g.chips.vanish then g.cover = f end
    end
    return g
end

local function shownButtons(list)
    local n = 0
    for _, b in ipairs(list.buttons) do if b.shown then n = n + 1 end end
    return n
end

-- The chips on show, left to right, as "stealth vanish"; "" for none.
local function chipRow(g)
    local shown = {}
    for part, chip in pairs(g.chips) do
        if chip.shown then shown[#shown + 1] = { part = part, x = chip._points[1][4] } end
    end
    table.sort(shown, function(a, b) return a.x < b.x end)
    local names = {}
    for i, s in ipairs(shown) do names[i] = s.part end
    return table.concat(names, " ")
end

-- Whether o shows on the screen: it and every parent shown.
local function visible(o)
    while o do
        if not o.shown then return false end
        o = o.parent
    end
    return true
end
local function within(o, frame)
    while o do
        if o == frame then return true end
        o = o.parent
    end
    return false
end
-- The visible regions in the frame that draw texture or text.
local function drawn(g, kind, value)
    local n = 0
    for _, o in ipairs(wow.all()) do
        local paints = kind == "FontString" and (o.text or "") ~= "" or kind == "Texture" and (o.texture or o.color)
        if o.objType == kind and within(o, g.frame) and visible(o) and paints and (value == nil or o.texture == value) then
            n = n + 1
        end
    end
    return n
end

-- Nothing in the way: no chip, no debuff icon, no client row, and no texture or text anywhere in the frame.
local function nothing(g)
    return chipRow(g) == "" and shownButtons(g.list) == 0 and not g.row.shown and drawn(g, "FontString") == 0
        and drawn(g, "Texture") == 0
end

-- The tone an edge is painted in, by the theme's colors that a Label of the current theme holds.
local function toneOf(edge, label)
    local c = edge.children[1].color
    for name, t in pairs(label.palette) do
        if c[1] == t[1] and c[2] == t[2] and c[3] == t[3] then return name end
    end
end

local BELL = 566558
local function start(untrained)
    wow.known[1784], wow.known[1856] = not untrained, not untrained
    C_Spell.GetSpellCooldownDuration = function(id, ignoreGCD)
        check(ignoreGCD == true, "request only spell cooldown")
        return { spell = id, seconds = wow.secret("duration") }
    end
    local ns = boot(nil)
    return ns, ns.ui.Label(UIParent, {})
end
local function fight(on)
    wow.combat = on
    wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end
-- The spell whose cooldown chip sweeps now: the last swipe Lua gave it, or nil after a Clear.
local function swipe(chip)
    for i = #chip.cooldown.calls, 1, -1 do
        local call = chip.cooldown.calls[i]
        if call[1] == "SetCooldownFromDurationObject" then return call[2].spell end
        if call[1] == "Clear" then return nil end
    end
end
local function changed() wow.fire("UNIT_AURA", "player") end
-- The number on chip as it shows, or nil.
local function numberOn(chip)
    for _, o in ipairs(wow.all()) do
        if o.objType == "FontString" and within(o, chip) and visible(o) and (o.text or "") ~= "" then return o.text end
    end
end
-- The count on Stealth as it shows, or nil.
local function countOn(g) return numberOn(g.chips.stealth) end
-- A blow on the player as UNIT_COMBAT tells it: the word, the flag, a secret amount and the school.
local function hit(word, flag, school)
    wow.fire("UNIT_COMBAT", "player", word, flag or "", wow.secret("amount"), school or 1)
end

-- Sample English tooltips of debuffs a rogue meets, and how each should be sorted.
local SAMPLES = {
    { spellId = 99005, name = "Sight", tooltip = "Target can always be seen by the hunter, whether it stealths or turns invisible.", kind = "reveals" },
    { spellId = 14325, name = "Hunter's Mark", tooltip = "Ranged attack power increased.", kind = "reveals" },
    { spellId = 770, name = "Faerie Fire", tooltip = "Decreases armor by 175.\nCannot stealth or turn invisible.", kind = "blocks" },
    { spellId = 99001, name = "Faerie Fire (Feral)", tooltip = "Armor decreased by 505. Cannot stealth or turn invisible.", kind = "blocks" },
    { spellId = 99002, name = "Revealed", tooltip = "Prevents stealth and invisibility.", kind = "blocks" },
    { spellId = 9907, name = "Faerie Fire (rank 4)", tooltip = "Броня снижена на 285 ед.", kind = "blocks" },
    { spellId = 9080, name = "Hamstring", tooltip = "Movement speed reduced by 60%.", kind = nil },
    { spellId = 11574, name = "Rend", tooltip = "Bleeding for 21 damage every 3 seconds.", kind = "breaks" },
    { spellId = 11356, name = "Deadly Poison IV", tooltip = "9 Nature damage every 3 sec.", kind = "breaks" },
    { spellId = 11672, name = "Corruption", tooltip = "Inflicts 40 Shadow damage every 3 sec.", kind = "breaks" },
    { spellId = 12721, name = "Deep Wound", tooltip = "Bleeding.", kind = "breaks" },
    { spellId = 99003, name = "Searing Pain", tooltip = "Causes 45 Fire damage over 15 sec.", kind = "breaks" },
    { spellId = 99004, name = "Fire Nova Totem", tooltip = "Takes 5 Fire damage per second.", kind = "breaks" },
    { spellId = 11708, name = "Curse of Weakness", tooltip = "Melee attack power reduced by 21.", kind = nil },
    { spellId = 3409, name = "Crippling Poison", tooltip = "Movement slowed by 70%.", kind = nil },
    { spellId = 6788, name = "Weakened Soul", tooltip = "Cannot be affected by Power Word: Shield.", kind = nil },
    { spellId = 1715, name = "Dazed", tooltip = "Movement speed reduced by 50%.", kind = nil },
    { spellId = 15007, name = "Resurrection Sickness", tooltip = "Attributes and damage dealt reduced by 75%.", kind = nil },
}
-- The tone of each kind: bad blocks stealth or reveals you in it, warn is damage that will break it.
local TONE = { blocks = "bad", reveals = "bad", breaks = "warn" }

local function sample(name)
    for _, s in ipairs(SAMPLES) do if s.name == name then return s end end
end

local function debuff(name, seconds, extra)
    local s = assert(sample(name), name)
    local aura = { spellId = s.spellId, name = s.name, tooltip = s.tooltip, icon = 100000 + s.spellId,
        duration = seconds or 0, expirationTime = seconds and wow.now + seconds or 0 }
    for k, v in pairs(extra or {}) do aura[k] = v end
    return wow.addAura("player", aura)
end

-- Out of combat, with Stealth ready and nothing on the player, the frame draws nothing at all, where it always stood.
scenario("stealth_guard_draws_nothing_when_ready", function()
    local ns = start()
    local g = guard()
    local column = h.column()
    local left = wow.rect(g.frame)
    local cl, _, cw = wow.rect(column)
    check(g.frame.parent == column and left > cl + cw and not h.overlayOf(g.frame),
        "in the column under the character, on its right, moved by the column's mover")
    check(g.frame.shown and nothing(g), "Stealth ready, nothing in the way: nothing drawn, got " .. chipRow(g))
    check(g.row.max == 6 and g.row.container.groups.RogueUI.candidate.maxDuration == 300, "row of 6, no permanent debuffs")
    check(wow.liveTickers("stealth-guard") == 0 and #wow.sounds == 0, "no ticker, no sound")
    debuff("Hamstring", 20)
    changed()
    check(nothing(g), "a debuff that does not stop stealth: still nothing")
    local keys = {}
    for _, feature in ipairs(ns.platform.Features()) do
        if feature.id == "stealth-guard" then
            for _, option in ipairs(feature.options) do keys[#keys + 1] = option.key end
        end
    end
    check(table.concat(keys, ",") == "sound,revealSound", "only the two sounds are options, got " .. table.concat(keys, ","))
    noErrors("ready")
end)

-- Each obstacle shows once: its icon with its time, in its tone. Nothing else, no text.
scenario("stealth_guard_classify", function()
    local _, label = start()
    local g = guard()
    for _, s in ipairs(SAMPLES) do
        wow.auras.player = {}
        debuff(s.name, 10)
        changed()
        if s.kind then
            check(shownButtons(g.list) == 1 and g.list.buttons[1].icon.texture == 100000 + s.spellId, s.name .. ": one icon")
            check(toneOf(g.list.buttons[1].edge, label) == TONE[s.kind], s.name .. ": " .. TONE[s.kind] .. " for "
                .. s.kind .. ", got " .. tostring(toneOf(g.list.buttons[1].edge, label)))
            check(chipRow(g) == "", s.name .. ": no chip, Vanish is no way past it, got " .. chipRow(g))
        else
            check(nothing(g), s.name .. ": ignored")
        end
    end
    -- Mixed: only the obstacles, in aura order, each in its own tone.
    wow.auras.player = {}
    debuff("Hamstring", 20)
    debuff("Rend", 9)
    debuff("Faerie Fire", 40)
    debuff("Crippling Poison", 12)
    changed()
    local first, second = g.list.buttons[1], g.list.buttons[2]
    check(shownButtons(g.list) == 2 and first.icon.texture == 111574 and second.icon.texture == 100770,
        "only the obstacles, in aura order")
    check(toneOf(first.edge, label) == "warn" and toneOf(second.edge, label) == "bad", "the bleed warns, the block is bad")
    noErrors("classify")
end)

-- Every obstacle counts down on its own; the last one gone, the frame is empty again and rings once.
scenario("stealth_guard_countdown_and_sound", function()
    start()
    local g = guard()
    local rend = debuff("Rend", 12)
    local fire = debuff("Faerie Fire", 31)
    changed()
    wow.advance(5.2)
    local bleed, block = g.list.buttons[1], g.list.buttons[2]
    check(bleed.text.text == "7" and block.text.text == "26", "independent timers")
    wow.removeAura("player", fire)
    changed()
    check(shownButtons(g.list) == 1 and bleed.icon.texture == rend.icon and #wow.sounds == 0, "the bleed remains")
    wow.removeAura("player", rend)
    changed()
    check(nothing(g), "clear: nothing drawn")
    check(#wow.sounds == 1 and wow.sounds[1].file == BELL, "rings once")
    wow.advance(5)
    check(#wow.sounds == 1 and wow.liveTickers("stealth-guard") == 0, "no more sound, no ticker")
    debuff("Faerie Fire")
    changed()
    check(not bleed.expires and bleed.shown, "permanent has no countdown")
    noErrors("timers")
end)

-- In combat: Stealth in bad, Vanish beside it as the way out, the client's row of debuffs; nothing read. After
-- combat with nothing in the way the frame empties and rings.
scenario("stealth_guard_combat", function()
    local _, label = start()
    local g = guard()
    local rend = debuff("Rend", 20)
    changed()
    check(shownButtons(g.list) == 1 and chipRow(g) == "", "the bleed out of combat, no Vanish past it")
    fight(true)
    check(chipRow(g) == "stealth vanish", "Stealth, then Vanish, got " .. chipRow(g))
    check(drawn(g, "Texture", STEALTH) == 1 and drawn(g, "Texture", SWORDS) == 0,
        "Stealth's icon shows once, no swords, got " .. drawn(g, "Texture", STEALTH))
    check(drawn(g, "FontString") == 1 and countOn(g) == "6", "no text but the count on Stealth")
    check(toneOf(g.chips.stealth.edge, label) == "bad" and toneOf(g.chips.vanish.edge, label) == "good"
        and not swipe(g.chips.vanish), "Stealth in combat is bad, a ready Vanish good")
    check(g.row.shown and not g.list.shown, "in combat: the client's row, no list")
    check(wow.liveTickers("stealth-guard") == 1, "in combat only the count's ticker")
    local reads = wow.auraReads
    changed()
    wow.advance(1)
    check(wow.auraReads == reads, "nothing read in combat")
    wow.removeAura("player", rend)
    changed()
    check(#wow.sounds == 0, "no sound in combat")
    fight(false)
    check(nothing(g) and #wow.sounds == 1, "combat over, nothing in the way: empty, rings once")
    debuff("Deadly Poison IV", 12)
    fight(true)
    wow.advance(2)
    fight(false)
    check(shownButtons(g.list) == 1 and chipRow(g) == "" and #wow.sounds == 1, "the poison after combat, silent")
    wow.advance(10)
    wow.auras.player = {}
    changed()
    check(nothing(g) and #wow.sounds == 2, "poison over: rings")
    noErrors("combat")
end)

-- In combat Stealth counts down the seconds to leaving combat, from the player's last blow given or taken. A blow is a
-- swing, a harmful spell cast or an attack word on the player; heals, energize and secret words are not. When an NPC
-- holds the player, or the count ran out and combat goes on, Stealth stands alone: no number that would lie.
scenario("stealth_guard_counts_down_to_leaving_combat", function()
    start()
    local g = guard()
    local HARMFUL, HELPFUL = 1752, 2983
    wow.harmful[HARMFUL] = true
    fight(true)
    check(countOn(g) == "6", "the fight starts the count at 6, got " .. tostring(countOn(g)))
    wow.advance(2.5)
    check(countOn(g) == "4", "2.5 s on: 4, got " .. tostring(countOn(g)))
    wow.fire("PLAYER_SWING", 2.6, 0)
    check(countOn(g) == "6", "a swing restarts it")
    wow.advance(3)
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", HELPFUL)
    check(countOn(g) == "3", "a spell that is not harmful leaves it, got " .. tostring(countOn(g)))
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", wow.secret("spellID"))
    check(countOn(g) == "3", "a secret spell says nothing")
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", HARMFUL)
    check(countOn(g) == "6", "a harmful cast restarts it")
    wow.advance(2)
    wow.fire("UNIT_COMBAT", "player", "HEAL", "", wow.secret("amount"), 2)
    wow.fire("UNIT_COMBAT", "player", "ENERGIZE", "", wow.secret("amount"), 1)
    wow.fire("UNIT_COMBAT", "player", wow.secret("word"), "", wow.secret("amount"), 1)
    check(countOn(g) == "4", "heals, energize and a secret word are no blow, got " .. tostring(countOn(g)))
    wow.fire("UNIT_COMBAT", "player", "DODGE", "", wow.secret("amount"), 1)
    check(countOn(g) == "6", "an attack on the player restarts it, even one he dodged")
    wow.threat = 3
    wow.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
    check(countOn(g) == nil and g.chips.stealth.shown, "an NPC holds the player: Stealth alone at once")
    wow.threat = wow.secret("threat")
    wow.advance(0.2)
    check(countOn(g) == "6", "a secret threat says nothing: the count again")
    wow.threat = 0
    wow.advance(0.2)
    check(countOn(g) == "6", "on a list behind someone else: the count")
    wow.threat = nil
    wow.advance(6)
    check(countOn(g) == nil and chipRow(g) == "stealth vanish", "the count ran out, combat goes on: Stealth alone")
    wow.fire("PLAYER_SWING", 2.6, 0)
    check(countOn(g) == "6", "a blow after it counts again")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    check(countOn(g) == nil and chipRow(g) == "", "in stealth no chip, no count")
    wow.stealthed = false
    wow.fire("UPDATE_STEALTH")
    check(countOn(g) == "6", "out of stealth the count is back")
    fight(false)
    check(nothing(g) and wow.liveTickers("stealth-guard") == 0, "out of combat: nothing drawn, no ticker")
    wow.fire("PLAYER_SWING", 2.6, 0)
    check(nothing(g), "a swing out of combat counts nothing")
    noErrors("count")
end)

-- A client without PLAYER_SWING still counts: from the fight's start and each harmful cast.
scenario("stealth_guard_counts_without_swings", function()
    wow.missingEvents.PLAYER_SWING = true
    start()
    local g = guard()
    wow.harmful[1752] = true
    fight(true)
    wow.advance(2)
    check(countOn(g) == "4", "counted from the fight's start, got " .. tostring(countOn(g)))
    wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 1752)
    check(countOn(g) == "6", "a harmful cast restarts it")
    noErrors("no swings")
end)

-- Vanish shows only while it is the way out: in combat, ready or with its swipe; out of combat only while ready
-- during the Stealth cooldown. Stealth shows in combat, bad, and during its cooldown, with its swipe either way.
scenario("stealth_guard_routes", function()
    local _, label = start()
    local g = guard()
    for _, combat in ipairs({ false, true }) do
        fight(combat)
        for _, s in ipairs({ false, true }) do
            for _, v in ipairs({ false, true }) do
                wow.cooldowns[1784] = s and { start = wow.now, duration = 10 } or nil
                wow.cooldowns[1856] = v and { start = wow.now, duration = 300 } or nil
                wow.fire("SPELL_UPDATE_COOLDOWN")
                local case = ("combat %s, Stealth cooling %s, Vanish cooling %s"):format(tostring(combat), tostring(s),
                    tostring(v))
                local want = combat and "stealth vanish" or s and (v and "stealth" or "stealth vanish") or ""
                check(chipRow(g) == want, case .. ": " .. want .. ", got " .. chipRow(g))
                if g.chips.stealth.shown then
                    check(swipe(g.chips.stealth) == (s and 1784 or nil), case .. ": the Stealth swipe while cooling")
                    check(toneOf(g.chips.stealth.edge, label) == (combat and "bad" or "normal"),
                        case .. ": Stealth's tone")
                end
                if g.chips.vanish.shown then
                    check(swipe(g.chips.vanish) == (v and 1856 or nil), case .. ": Vanish's own swipe")
                    check(toneOf(g.chips.vanish.edge, label) == (v and "normal" or "good"), case .. ": Vanish's tone")
                end
                check(g.row.shown == combat, case .. ": the client's row in combat only")
            end
        end
    end
    fight(false)
    check(chipRow(g) == "stealth" and #wow.sounds == 0, "still cooling, quiet")
    local calls = #g.chips.stealth.cooldown.calls
    wow.advance(5)
    check(#g.chips.stealth.cooldown.calls == calls, "polling leaves the running swipe alone")
    wow.advance(5.3)
    check(nothing(g) and #wow.sounds == 1, "Stealth finishes without an event: empty, rings")
    noErrors("route matrix")
end)

scenario("stealth_guard_secret_cooldown", function()
    local _, label = start()
    local g = guard()
    wow.cooldownsSecret = true
    wow.known[1787], wow.known[1857] = true, true
    wow.cooldowns[1787] = { start = wow.now, duration = 10 }
    wow.cooldowns[1857] = { start = wow.now, duration = 1, gcd = true }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(chipRow(g) == "stealth vanish" and swipe(g.chips.stealth) == 1787 and not swipe(g.chips.vanish),
        "highest rank, ignore GCD")
    local fire = debuff("Faerie Fire", 30)
    changed()
    check(chipRow(g) == "stealth" and g.list.buttons[1].icon.texture == fire.icon
        and toneOf(g.list.buttons[1].edge, label) == "bad", "a block hides Vanish, the cooldown stays")
    fight(true)
    wow.restrict("PvPMatch", true)
    fight(false)
    wow.advance(10.5)
    check(g.row.shown and chipRow(g) == "" and #wow.sounds == 0, "PvP: the client's row, no all-clear")
    wow.restrict("PvPMatch", false)
    wow.advance(0.1)
    check(g.list.shown and g.list.buttons[1].icon.texture == fire.icon, "recheck on exit")
    noErrors("secret cooldown")
end)

scenario("stealth_guard_learned_spells", function()
    start(true)
    local g = guard()
    check(nothing(g), "unlearned spells: nothing")
    wow.known[1784] = true
    wow.fire("SPELLS_CHANGED")
    fight(true)
    check(chipRow(g) == "stealth", "learned only Stealth: Stealth in combat, no Vanish")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    check(chipRow(g) == "", "in stealth combat is no obstacle")
    fight(false)
    check(#wow.sounds == 0, "entered stealth, drop alarm")
    wow.known[1856] = true
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.stealthed = false
    wow.fire("UPDATE_STEALTH")
    check(chipRow(g) == "stealth vanish", "left stealth: its cooldown, and Vanish past it")
    wow.advance(10.5)
    check(nothing(g) and #wow.sounds == 0, "ordinary cooldown ends quietly")
    noErrors("learning")
end)

-- A reveal stays loud: its icon in bad, alone and larger in stealth, with its optional sound.
scenario("stealth_guard_reveal", function()
    local ns, label = start()
    local p = ns.platform
    local g = guard()
    p.SetOption("stealth-guard", "revealSound", "alarm3")
    for _, id in ipairs({ 1130, 14323, 14324, 14325 }) do
        wow.auras.player = {}
        debuff("Hunter's Mark", 120, { spellId = id, tooltip = "" })
        changed()
        check(shownButtons(g.list) == 1 and toneOf(g.list.buttons[1].edge, label) == "bad" and chipRow(g) == "",
            "rank " .. id .. ": the mark in bad, stealth itself open")
    end
    check(#wow.sounds == 1 and wow.sounds[1].file == 567458, "once on application")
    check(g.list:GetScale() == 1, "out of stealth at the usual size")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    check(g.list:GetScale() > 1, "the mark grows while stealthed")
    wow.advance(70.2)
    local first = g.list.buttons[1]
    check(chipRow(g) == "" and first.shown and first.text.text == "50", "in stealth: the mark alone, with its time")
    wow.auras.player = {}
    changed()
    check(nothing(g) and #wow.sounds == 2, "removal in stealth")
    for _ = 1, 7 do debuff("Rend", 10) end
    local mark = debuff("Sight", 110)
    changed()
    check(first.icon.texture == mark.icon, "the mark gets a slot even in a crowd")
    wow.restrict("PvPMatch", true)
    wow.advance(0.1)
    check(g.row.shown and #wow.sounds == 3, "secret is not removed")
    wow.restrict("PvPMatch", false)
    wow.advance(0.1)
    check(first.icon.texture == mark.icon and #wow.sounds == 3, "readable is not applied")
    p.SetOption("stealth-guard", "revealSound", false)
    wow.auras.player = {}
    changed()
    check(#wow.sounds == 3, "sound off: silent removal")
    noErrors("reveal")
end)

-- The tones are the theme's: a theme switch repaints every edge, of the chips and of the debuffs.
scenario("stealth_guard_follows_the_theme", function()
    local ns, label = start()
    local g = guard()
    debuff("Rend", 20)
    changed()
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        check(toneOf(g.list.buttons[1].edge, label) == "warn", theme .. ": the bleed in its warn")
        check(toneOf(g.chips.stealth.edge, label) == "normal", theme .. ": the cooldown in its normal")
    end
    noErrors("theme switch")
end)

scenario("stealth_guard_restricted", function()
    local _, label = start()
    local g = guard()
    debuff("Faerie Fire", 40)
    changed()
    check(shownButtons(g.list) == 1, "shown before the match")
    wow.restricted = true
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
    wow.advance(0.1)
    check(not g.list.shown and g.row.shown and wow.liveTickers("stealth-guard") == 0, "PvP match out of combat: the client's row")
    local reads = wow.auraReads
    changed()
    wow.fire("PLAYER_REGEN_ENABLED")
    check(wow.auraReads == reads, "nothing read while auras are secret")
    wow.restricted = false
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
    check(not g.list.shown, "the read waits for the event to finish")
    wow.advance(0.1)
    check(g.list.shown and toneOf(g.list.buttons[1].edge, label) == "bad", "match over: read again")

    wow.auras.player = {}
    debuff("Hamstring", 10, { alwaysSecret = true })
    debuff("Rend", 10)
    changed()
    check(shownButtons(g.list) == 1 and toneOf(g.list.buttons[1].edge, label) == "warn", "an always-secret debuff is skipped unread")
    noErrors("restricted")
end)

scenario("stealth_guard_settings", function()
    local ns = start()
    local p = ns.platform
    local g = guard()
    local rend = debuff("Rend", 20)
    changed()
    p.SetOption("stealth-guard", "sound", false)
    wow.removeAura("player", rend)
    changed()
    check(nothing(g) and #wow.sounds == 0, "sound off")
    p.SetOption("stealth-guard", "sound", "alarm3")

    debuff("Rend", 20)
    changed()
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 1)
    local built = #guardContainers()
    p.SetEnabled("stealth-guard", false)
    check(not g.frame.shown and wow.liveTickers("stealth-guard") == 0, "disabled: hidden, ticker stopped")
    local reads = wow.auraReads
    changed()
    wow.advance(0.5)
    check(wow.auraReads == reads, "disabled: no reads, even from a deferred refresh")
    p.SetEnabled("stealth-guard", true)
    local rows = #guardContainers()
    check(rows == built and guard().frame == g.frame and g.frame.shown, "re-enabled: same widgets, shown")
    check(shownButtons(g.list) == 1 and wow.auraReads > reads, "re-enabled: read at once")
    p.SetEnabled("stealth-guard", true)
    check(rows == #guardContainers(), "enable twice is a no-op")

    fight(true)
    reads = wow.auraReads
    p.SetOption("stealth-guard", "revealSound", "alarm3")
    check(wow.auraReads == reads and g.row.shown, "settings in combat wait")
    fight(false)
    check(g.list.shown and not g.row.shown and shownButtons(g.list) == 1, "applied after combat")
    noErrors("settings")
end)

-- Version 9 drops the toggles the frame no longer has and keeps the sounds.
scenario("stealth_guard_migrates_v8", function()
    boot({ version = 8, theme = "blizzard", locked = true, features = { ["stealth-guard"] = { enabled = true,
        showStealth = false, showVanish = false, warnReveal = false, sound = "alarm3", revealSound = "bell" } } })
    local db = RogueUIDB.features["stealth-guard"]
    check(RogueUIDB.version >= 10, "the version moved on")
    check(db.showStealth == nil and db.showVanish == nil and db.warnReveal == nil, "the old toggles gone")
    check(db.sound == "alarm3" and db.revealSound == "bell", "the sounds kept")
    noErrors("migrating")
end)

scenario("stealth_guard_native_exceptions", function()
    Enum.SecrecyLevel = { NeverSecret = 0 }
    C_Secrets.GetSpellAuraSecrecy = function(id) return (id == 1130 or id == 770) and 0 or 1 end
    start()
    fight(true)
    local slots = {}
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "player" then
            local slot = f.slots.RogueUI
            if slot and slot.filter == "HARMFUL" then slots[#slots + 1] = slot.candidate.includeSpellIDs end
        end
    end
    local group = guard().row.container.groups.RogueUI.candidate
    check(#slots == 2 and slots[1][1130] and not slots[1][14325] and slots[2][770], "only NeverSecret ranks")
    check(group.excludeSpellIDs[1130] and group.excludeSpellIDs[770] and group.maxDuration == 300, "no duplicates")
    noErrors("native exceptions")
end)

scenario("stealth_guard_reload_in_combat", function()
    wow.combat = true
    boot(nil)
    check(#guardContainers() == 0, "not built in combat")
    fight(false)
    local g = guard()
    check(g.frame.shown and nothing(g) and #wow.sounds == 0, "after combat: on, empty, quiet")
    noErrors("reload in combat")
end)

scenario("stealth_guard_tooltip_probe", function()
    wow.known[1857] = true
    C_TooltipInfo.GetSpellByID = function(id)
        return { lines = { { leftText = "Name", rightText = "Rank" }, { leftText = "Description" } } }
    end
    boot(nil)
    SlashCmdList.ROGUEUI("probe")
    local lines = table.concat(RogueUIDB.probe.rest, "\n")
    for _, row in ipairs({ "Stealth tooltip: 1784", "Vanish tooltip: 1857", "Hunter's Mark tooltip: 1130",
        "Faerie Fire tooltip: 770" }) do
        check(lines:find(row .. " / Name / Rank / Description", 1, true), row)
    end
    noErrors("spell tooltips")
end)

-- Layout and the warn on Vanish ---------------------------------------------------------------------------------
-- The in-combat filter of the client's row and of the cover over Vanish: debuffs others put on the player, no crowd
-- control.
local COMBAT = "HARMFUL|!PLAYER|!CROWD_CONTROL"

local function rectOf(o)
    local l, b, w, hh = wow.rect(o)
    return { left = l, bottom = b, right = l + w, top = b + hh, width = w, height = hh }
end
local function near(a, b) return math.abs(a - b) < 0.01 end
local function inside(r, frame)
    return r.left >= frame.left - 0.01 and r.right <= frame.right + 0.01 and r.bottom >= frame.bottom - 0.01
        and r.top <= frame.top + 0.01
end

-- Whether an aura container shows any aura button now.
local function showsAura(container)
    for _, b in ipairs(container.buttons) do
        if b.shown then return true end
    end
    return false
end
-- Whether o draws: shown up its parents, and not clipped away by an aura container that clips its children while the
-- client shows no aura in it, its size then a point.
local function painted(o)
    if not visible(o) then return false end
    local up = o.parent
    while up do
        if up.objType == "AuraContainer" then
            local clips = false
            for _, call in ipairs(up.calls) do
                if call[1] == "SetClipsChildren" then clips = call[2] == true end
            end
            if clips and not showsAura(up) then return false end
        end
        up = up.parent
    end
    return true
end
-- The tone the player sees on chip's edge: the topmost painted IconEdge over the chip.
local function seenTone(chip, label)
    local box, top = rectOf(chip), nil
    for _, o in ipairs(wow.all()) do
        if o.objType == "Frame" and rawget(o, "sides") and painted(o) then
            local r = rectOf(o)
            if r.left and near(r.left, box.left) and near(r.top, box.top) and near(r.right, box.right)
                and near(r.bottom, box.bottom) and (not top or o.level > top.level) then
                top = o
            end
        end
    end
    return top and toneOf(top, label)
end

-- The top row holds the chips from the frame's left edge, Stealth first, then Vanish. Every debuff icon
-- stands in one row under them, from the same left edge, growing right: the Lua list out of combat, the client's row in
-- combat. The frame is as wide as the six icons and as tall as both rows with the timers under the icons, and its
-- mover box takes that size.
scenario("stealth_guard_layout", function()
    start()
    local g = guard()
    local frame = rectOf(g.frame)
    check(near(frame.width, rectOf(g.row).width), ("as wide as the six icons, %.1f, got %.1f"):format(
        rectOf(g.row).width, frame.width))
    local box = rectOf(h.box("stealth"))
    check(near(box.width, frame.width) and near(box.height, frame.height), "the mover box is the frame's size")

    debuff("Rend", 20)
    debuff("Faerie Fire", 40)
    debuff("Deadly Poison IV", 12)
    changed()
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(chipRow(g) == "stealth" and shownButtons(g.list) == 3, "out of combat: the cooldown and three obstacles")
    local chip = rectOf(g.chips.stealth)
    check(near(chip.left, frame.left) and near(chip.top, frame.top), "Stealth at the frame's top left")
    local last
    for i = 1, 3 do
        local r = rectOf(g.list.buttons[i])
        check(r.top < chip.bottom, "icon " .. i .. " under the chips")
        check(inside(r, frame), "icon " .. i .. " inside the frame")
        if last then
            check(near(r.top, last.top) and r.left > last.right, "icon " .. i .. " right of the one before, in its row")
        else
            check(near(r.left, frame.left), "the first icon at the frame's left edge, got " .. r.left - frame.left)
        end
        last = r
    end
    local under = rectOf(g.list.buttons[1])

    fight(true)
    check(chipRow(g) == "stealth vanish", "in combat Stealth and Vanish")
    local first, vanish, row = rectOf(g.chips.stealth), rectOf(g.chips.vanish), rectOf(g.row)
    check(near(first.left, frame.left) and near(first.top, frame.top), "Stealth at the frame's top left")
    check(vanish.left > first.right and vanish.top <= frame.top and vanish.bottom >= first.bottom,
        "Vanish right of them, in their row")
    check(near(row.left, frame.left) and near(row.top, under.top) and row.top < first.bottom and inside(row, frame),
        "the client's row where the list stood, under the chips")
    check(row.bottom - frame.bottom > 0 and row.bottom - frame.bottom <= 24, "room under the icons for their timers")
    fight(false)

    wow.auras.player = {}
    wow.cooldowns[1784] = nil
    debuff("Hunter's Mark", 120)
    wow.stealthed = true
    changed()
    wow.fire("UPDATE_STEALTH")
    local mark = rectOf(g.list.buttons[1])
    check(chipRow(g) == "" and mark.width > under.width, "in stealth the mark alone, larger")
    check(near(mark.left, frame.left) and near(mark.top, frame.top) and inside(mark, frame),
        "in the chips' place, inside the frame")
    noErrors("layout")
end)

-- In combat a ready Vanish wears good while the client's row shows no debuff, and warn, painted by the client over it,
-- while the row shows one and the hits keep a DoT's beat: Vanish then hides the rogue only until the next tick. The
-- row and the warn take only debuffs others put on the player and no crowd control, so a Recently Bandaged of his own
-- leaves Vanish good. Vanish on cooldown wears normal, debuff or not.
scenario("stealth_guard_vanish_warns_of_a_dot", function()
    local _, label = start()
    local g = guard()
    fight(true)
    check(g.cover ~= nil, "the client's cover over Vanish")
    check(g.row.container.groups.RogueUI.filter == COMBAT and g.cover.groups.RogueUI.filter == COMBAT,
        "the row and the cover ask the client for others' debuffs and no crowd control")
    local BANDAGED, REND = 11196, 11574
    wow.casters.player = { [BANDAGED] = { mine = true }, [REND] = { mine = false } }
    wow.showAura("player", BANDAGED, "HARMFUL")
    check(not showsAura(g.row.container) and seenTone(g.chips.vanish, label) == "good",
        "his own Recently Bandaged: no icon, Vanish good, got " .. tostring(seenTone(g.chips.vanish, label)))
    wow.showAura("player", REND, "HARMFUL")
    for i = 1, 3 do
        if i > 1 then wow.advance(3) end
        hit("WOUND", "", 1)
    end
    check(showsAura(g.row.container) and seenTone(g.chips.vanish, label) == "warn",
        "an enemy's Rend ticking: its icon, Vanish warn, got " .. tostring(seenTone(g.chips.vanish, label)))
    check(seenTone(g.chips.stealth, label) == "bad", "Stealth keeps bad")
    wow.cooldowns[1856] = { start = wow.now, duration = 300 }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(seenTone(g.chips.vanish, label) == "normal", "Vanish cooling: normal, Rend or not")
    wow.cooldowns[1856] = nil
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(seenTone(g.chips.vanish, label) == "warn", "ready again: warn")
    wow.showAura("player", REND, nil)
    check(seenTone(g.chips.vanish, label) == "good", "the Rend gone: good")
    fight(false)
    wow.restrict("PvPMatch", true)
    wow.advance(0.1)
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    wow.showAura("player", REND, "HARMFUL")
    check(chipRow(g) == "stealth vanish" and g.row.shown and seenTone(g.chips.vanish, label) == "warn",
        "PvP match out of combat, the debuffs unread: the client's row and its warn on Vanish")
    wow.restrict("PvPMatch", false)
    wow.advance(0.1)
    debuff("Rend", 20)
    changed()
    check(chipRow(g) == "stealth" and seenTone(g.chips.stealth, label) == "normal",
        "the Rend read out of combat: no Vanish past it, as before")
    noErrors("vanish warn")
end)

-- Stealth in combat and the rhythm of a DoT ------------------------------------------------------------------------
-- Whether the client's cooldown on chip draws its own numbers: the last word Lua gave it.
local function ownNumbers(chip)
    for i = #chip.cooldown.calls, 1, -1 do
        local call = chip.cooldown.calls[i]
        if call[1] == "SetHideCountdownNumbers" then return not call[2] end
    end
end

-- In combat the first chip is Stealth itself, in bad, with the seconds until combat drops and Stealth works again; no
-- swords. A DoT's ticks are blows taken, so they hold the count up. An NPC that holds the player leaves Stealth bad
-- with no number. Stealth on its own cooldown shows its swipe under the combat count, its own numbers off.
scenario("stealth_guard_stealth_counts_in_combat", function()
    local _, label = start()
    local g = guard()
    fight(true)
    check(chipRow(g) == "stealth vanish", "Stealth first, then Vanish, got " .. chipRow(g))
    check(drawn(g, "Texture", SWORDS) == 0, "no swords")
    check(toneOf(g.chips.stealth.edge, label) == "bad" and not swipe(g.chips.stealth), "Stealth bad, no swipe while ready")
    check(numberOn(g.chips.stealth) == "6" and drawn(g, "FontString") == 1, "the count on Stealth, no other text")
    wow.advance(2)
    for i = 1, 5 do
        hit("WOUND", "", 1)
        check(numberOn(g.chips.stealth) == "6", "tick " .. i .. " is a blow taken")
        wow.advance(3)
        check(numberOn(g.chips.stealth) == "3", "3 s after tick " .. i .. ": 3, got " .. tostring(numberOn(g.chips.stealth)))
    end
    wow.threat = 3
    wow.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
    check(numberOn(g.chips.stealth) == nil and chipRow(g) == "stealth vanish"
        and toneOf(g.chips.stealth.edge, label) == "bad", "an NPC holds the player: Stealth bad, no number")
    wow.threat = nil
    wow.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
    hit("WOUND", "", 1)
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(swipe(g.chips.stealth) == 1784 and toneOf(g.chips.stealth.edge, label) == "bad",
        "Stealth cooling in combat: its swipe, still bad")
    check(numberOn(g.chips.stealth) == "6" and ownNumbers(g.chips.stealth) == false,
        "the number is the combat count, the cooldown's own numbers off")
    fight(false)
    check(chipRow(g) == "stealth vanish" and toneOf(g.chips.stealth.edge, label) == "normal"
        and numberOn(g.chips.stealth) == nil and ownNumbers(g.chips.stealth) == true,
        "out of combat: the cooldown with its own numbers, Vanish past it")
    noErrors("Stealth in combat")
end)

-- In combat Lua cannot read the player's debuffs, so a ready Vanish warns only when the client's row shows a debuff
-- and the hits on the player keep a DoT's beat: one school, every 3.0 s, three in a row. The warn goes when a beat is
-- missed, and a miss, dodge, parry or block on the beat, or a crushing or blocked hit, marks a swing timer, no DoT.
scenario("stealth_guard_vanish_warns_on_a_dot_rhythm", function()
    local _, label = start()
    local g = guard()
    local HAMSTRING = 9080
    wow.casters.player = { [HAMSTRING] = { mine = false } }
    fight(true)
    local function vanish() return seenTone(g.chips.vanish, label) end
    wow.showAura("player", HAMSTRING, "HARMFUL")
    check(showsAura(g.row.container) and vanish() == "good", "Hamstring in the row, no hits: Vanish good, got "
        .. tostring(vanish()))
    local reads = wow.auraReads
    -- A Shadow Word: Pain, with the client's jitter.
    hit("WOUND", "", 32)
    wow.advance(3.1)
    hit("WOUND", "", 32)
    check(vanish() == "good", "two ticks: not yet")
    wow.advance(2.9)
    hit("WOUND", "", 32)
    check(vanish() == "warn", "the third on the beat: Vanish warn, got " .. tostring(vanish()))
    wow.advance(3.15)
    check(vanish() == "warn", "the next tick a little late: still warn")
    hit("WOUND", "CRITICAL", 32)
    wow.advance(3.3)
    check(vanish() == "good", "a beat missed: good again, got " .. tostring(vanish()))
    check(wow.auraReads == reads, "no aura read in combat")

    -- A swing every 2.0 s never keeps the beat.
    for _ = 1, 7 do
        hit("WOUND", "", 1)
        wow.advance(2)
    end
    check(vanish() == "good", "a 2.0 s swing: good")
    wow.advance(4)

    -- A bleed under that swing: the physical hits mix, the bleed keeps its beat.
    for step = 0, 16 do
        local t = step * 0.5
        if t % 2 == 0 then hit("WOUND", "", 1) end
        if (t - 0.5) % 3 == 0 then hit("WOUND", "", 1) end
        wow.advance(0.5)
    end
    check(vanish() == "warn", "a bleed under a 2.0 s swing: warn, got " .. tostring(vanish()))
    hit("DODGE", "", 1)
    wow.advance(0.1)
    check(vanish() == "warn", "a dodge off the beat changes nothing")
    wow.advance(4)
    check(vanish() == "good", "the bleed ran out: good")

    -- A swing every 3.0 s keeps the beat until the payload names it: a crushing blow on the beat.
    for _ = 1, 3 do
        hit("WOUND", "", 1)
        wow.advance(3)
    end
    check(vanish() == "warn", "a 3.0 s swing, three hits: the known false warn")
    hit("DODGE", "", 1)
    check(vanish() == "good", "dodged on the beat: a swing, good at once")
    wow.advance(3)
    hit("WOUND", "", 1)
    wow.advance(3)
    hit("WOUND", "", 1)
    wow.advance(3)
    hit("WOUND", "", 1)
    check(vanish() == "good", "three more on the beat after the dodge: still a swing")
    wow.advance(12)
    for _, flag in ipairs({ "CRUSHING", "BLOCK_REDUCED", "GLANCING" }) do
        hit("WOUND", "", 1)
        wow.advance(3)
        hit("WOUND", flag, 1)
        wow.advance(3)
        hit("WOUND", "", 1)
        check(vanish() == "good", flag .. " on the beat: a swing, good")
        wow.advance(12)
    end

    -- No debuff in the row: no warn, beat or not.
    for _ = 1, 3 do
        hit("WOUND", "", 4)
        wow.advance(3)
    end
    hit("WOUND", "", 4)
    check(vanish() == "warn", "a Fire DoT's beat with Hamstring on: warn")
    wow.showAura("player", HAMSTRING, nil)
    check(vanish() == "good", "the row empty: good")
    wow.showAura("player", HAMSTRING, "HARMFUL")
    check(vanish() == "warn", "the row shows one again: warn")

    -- Secret words, flags or schools say nothing, and a new fight starts with no beat.
    hit(wow.secret("word"), "", 4)
    hit("WOUND", wow.secret("flag"), 4)
    hit("WOUND", "", wow.secret("school"))
    fight(false)
    fight(true)
    hit("WOUND", "", 4)
    check(vanish() == "good", "a new fight: no beat yet")
    noErrors("the rhythm of a DoT")
end)
