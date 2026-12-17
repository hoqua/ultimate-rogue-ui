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
            if s and s.filter == "HARMFUL|CROWD_CONTROL" then found[#found + 1] = f.parent end
        end
    end
    return found
end
-- The icon over the target frame's portrait, and the other one, on the enemy's body.
local function portraitIcon()
    for _, icon in ipairs(ccIcons()) do if icon.parent == TargetFrame then return icon end end
end
local function bodyIcon()
    for _, icon in ipairs(ccIcons()) do if icon.parent ~= TargetFrame then return icon end end
end
local function onPortrait(icon)
    local portrait = TargetFrame.TargetFrameContainer.Portrait
    return icon and icon.shown and icon.parent == TargetFrame and icon._points[1][1] == "ALL"
        and icon._points[1][2] == portrait
end
local function candidates(value)
    for _, icon in ipairs(ccIcons()) do
        if icon.container.slots.RogueUI.candidate.isFromPlayerOrPlayerPet ~= value then return false end
    end
    return true
end

-- By default both icons: one over the portrait, one on the enemy's body. Each toggle moves only its own icon.
scenario("cc_portrait", function()
    local ns = boot(nil)
    local p = ns.platform
    check(#ccIcons() == 2, "two CC icons on the target, got " .. #ccIcons())
    local portrait, body = portraitIcon(), bodyIcon()
    check(portrait.size == "big" and #portrait.buttons == 1 and body.size == "big" and #body.buttons == 1,
        "each big, with one slot")
    check(onPortrait(portrait), "one covers the portrait")
    check(not body.shown, "the other waits for a target with a plate")
    check(candidates(nil), "CC from anyone")
    check(#wow.printed == 1, "no message when the portrait is there")

    p.SetOption("cc-portrait", "onlyMine", true)
    check(candidates(true), "only my control, on both")
    p.SetOption("cc-portrait", "onlyMine", false)
    check(candidates(nil), "anyone's control again")

    p.SetOption("cc-portrait", "portrait", false)
    check(not portrait.shown, "portrait off: its icon hidden")
    p.SetOption("cc-portrait", "portrait", true)
    check(onPortrait(portrait), "portrait on: back over it")

    p.SetEnabled("cc-portrait", false)
    check(not portrait.shown and not body.shown, "disabled: both hidden")
    p.SetEnabled("cc-portrait", true)
    check(#ccIcons() == 2 and portraitIcon() == portrait and onPortrait(portrait), "re-enabled: the same icons")

    wow.combat = true
    p.SetOption("cc-portrait", "onlyMine", true)
    wow.fire("PLAYER_REGEN_DISABLED")
    check(candidates(nil), "candidate waits for combat to end")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(candidates(true), "applied after combat")
    noErrors("cc-portrait")
end)

-- The icon over the portrait is round, as the portrait is: in every theme its icon wears a round mask the size of the
-- button, which fills the portrait; the swipe sweeps round; no square border, no bar under it, the time on the middle.
-- The icon on the body stays a square button.
local function lastCall(obj, name)
    for i = #obj.calls, 1, -1 do
        if obj.calls[i][1] == name then return obj.calls[i] end
    end
end
scenario("cc_portrait_icon_is_round", function()
    local ns = boot(nil)
    local portrait, body = portraitIcon(), bodyIcon()
    check(portrait.shape == "round" and body.shape == "square", "round over the portrait, square on the body")
    local function round(icon, theme)
        local button = icon.buttons[1]
        local mask = next(button.icon.masks or {})
        check(mask and mask.texture == "Interface\\CharacterFrame\\TempPortraitAlphaMask"
            and mask._points[1][1] == "ALL" and (mask._points[1][2] or mask.parent) == button,
            theme .. ": the icon masked to the circle the button holds")
        check(button.icon._points[1][1] == "ALL" and button.icon._points[1][2] == button, theme .. ": the icon fills it")
        local swipe = lastCall(button.cooldown, "SetSwipeTexture")
        check(swipe and swipe[2] == mask.texture and lastCall(button.cooldown, "SetUseCircularEdge")[2] == true,
            theme .. ": a round swipe")
        check(button.border.backdrop == nil, theme .. ": no square border")
        check(button.bar.alpha == 0, theme .. ": no bar under it")
        local text = button.text._points[1]
        check(#button.text._points == 1 and text[1] == "CENTER" and text[2] == button and text[3] == "CENTER"
            and (text[4] or 0) == 0 and (text[5] or 0) == 0, theme .. ": the time on the middle")
        for _, child in ipairs(button.children) do
            check(not (child.objType == "Frame" and child.shown and child ~= button.border and child.backdrop),
                theme .. ": no frame of the theme around it")
        end
    end
    for _, theme in ipairs(ns.ui.Theme.Names()) do
        ns.ui.Theme.Set(theme)
        round(portrait, theme)
        check(next(body.buttons[1].icon.masks or {}) == nil and body.buttons[1].border.backdrop ~= nil,
            theme .. ": the body icon square, with the theme's border")
    end
    check(onPortrait(portrait), "over the portrait, at its size")
    noErrors("the round portrait icon")
end)

-- A toggle that starts off makes no icon until it is turned on.
scenario("cc_portrait_icons_made_on_demand", function()
    local ns = boot({ version = 5, theme = "blizzard", locked = true,
        features = { ["cc-portrait"] = { enabled = true, body = false, portrait = false } } })
    check(#ccIcons() == 0, "both off: no icon made")
    ns.platform.SetOption("cc-portrait", "portrait", true)
    check(#ccIcons() == 1 and onPortrait(portraitIcon()), "portrait on: its icon only")
    ns.platform.SetOption("cc-portrait", "body", true)
    check(#ccIcons() == 2, "body on: the second icon")
    noErrors("made on demand")
end)

-- Without the client's target frame the portrait icon has nowhere to stand: it hides, said once, and the body icon
-- stays on the enemy's body.
scenario("cc_portrait_no_target_frame", function()
    TargetFrame = nil
    local ns = boot(nil)
    local plate = wow.platerPlate()
    wow.plates.nameplate1 = plate
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    wow.target = "nameplate1"
    wow.fire("PLAYER_TARGET_CHANGED")
    local shown = {}
    for _, icon in ipairs(ccIcons()) do if icon.shown then shown[#shown + 1] = icon end end
    check(#ccIcons() == 2 and #shown == 1 and shown[1].parent == plate, "only the body icon shows, on the plate")
    local said = 0
    for _, line in ipairs(wow.printed) do if line:find("no target frame", 1, true) then said = said + 1 end end
    check(said == 1, "said once in chat")
    ns.platform.SetOption("cc-portrait", "onlyMine", true)
    ns.platform.SetEnabled("cc-portrait", false)
    ns.platform.SetEnabled("cc-portrait", true)
    said = 0
    for _, line in ipairs(wow.printed) do if line:find("no target frame", 1, true) then said = said + 1 end end
    check(said == 1, "still said only once after settings and re-enable")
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
    check(#ccIcons() == 0, "no slot while auras are secret")
    local widgets = 0
    for _, f in ipairs(wow.all()) do if f.objType == "AuraContainer" and f.parent.parent == TargetFrame then widgets = widgets + 1 end end
    check(widgets == 1, "one widget on the portrait, got " .. widgets)
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    noErrors("after the match")
    check(#ccIcons() == 2, "two icons after the match")
    for _, icon in ipairs(ccIcons()) do
        check(#icon.buttons == 1, "one slot each after the match")
    end
    check(onPortrait(portraitIcon()), "the portrait icon shows")
    check(candidates(true), "with the option set during the match")
    p.SetEnabled("cc-portrait", false)
    p.SetEnabled("cc-portrait", true)
    check(#ccIcons() == 2, "still two after more toggles")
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
    check(onPortrait(portraitIcon()) and portraitIcon().container:GetScale() == 1, "portrait still fits its ring")
    p.SetOption("cc-portrait", "onlyMine", true)
    check(other.container.slots.RogueUI.candidate.isFromPlayerOrPlayerPet, "filter follows the setting")
    wow.target = "nameplate2"
    wow.fire("PLAYER_TARGET_CHANGED")
    check(not other.shown and auraWidget("nameplate1", filter).shown, "target swap hands off both icons")
    p.SetOption("cc-portrait", "everyPlate", false)
    check(not auraWidget("nameplate1", filter).shown and bodyIcon().shown, "target only")
    check(not add("nameplate4", wow.platerPlate()), "off: no new slots")
    p.SetOption("cc-portrait", "everyPlate", true)
    check(auraWidget("nameplate4", filter).shown, "on: existing plates picked up")
    p.SetOption("cc-portrait", "body", false)
    check(not auraWidget("nameplate4", filter).shown and not bodyIcon().shown, "body master switch")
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

scenario("cc_caster", function()
    local ns = boot(nil)
    local icon, sap = portraitIcon(), ns.data.spells.sap[1]
    local button, own = icon.buttons[1], icon.container.slots.RogueUIPlayerCaster
    local label = button.parts.caster
    check(label and label.alpha == 1 and not button.casterOptions.showRealmName, "native name without realm")
    wow.casters.target = { [sap] = { name = "Vale", mine = false } }
    wow.showAura("target", sap, "HARMFUL")
    check(label.shown and label.text == "Vale" and not own.button.shown, "known caster")
    wow.casters.target[sap] = { mine = false }
    wow.showAura("target", sap, "HARMFUL")
    check(not label.shown and not own.button.shown, "no name when unknown")
    wow.restrict("PvPMatch", true)
    local reads = wow.auraReads
    wow.casters.target[sap] = { name = wow.secret("caster"), mine = false }
    wow.showAura("target", sap, "HARMFUL")
    check(wow.denied(label) and issecretvalue(label.text) and not own.button.shown, "only the client handles secret text")
    wow.casters.target[sap] = { mine = true }
    wow.showAura("target", sap, "HARMFUL")
    check(own.button.shown and own.button.children[1].text == "You", "own Sap even without a name")
    wow.showAura("target", sap, nil)
    check(not own.button.shown and wow.auraReads == reads, "early break leaves no guessed name or Lua aura reads")
    wow.restrict("PvPMatch", false)
    wow.advance(0.05)
    ns.platform.SetOption("cc-portrait", "caster", false)
    check(label.alpha == 0 and not own.enabled, "both labels off")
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
        check(onPortrait(portraitIcon()), "and the portrait icon at the same time")
        p.SetOption("cc-portrait", "offset", { x = 7, y = 30 })
        check(onBody(icon, plate, bar, 7, 30 - BODY), "moved by the offset")
        p.SetOption("cc-portrait", "offset", { x = 0, y = 0 })
        -- With the combo points and the energy stacked under the plate the icon stays clear of them.
        p.SetOption("resources", "energy", "plate")
        p.SetOption("resources", "combo", "plate-bottom")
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
        -- Each toggle moves only its own icon.
        p.SetOption("cc-portrait", "portrait", false)
        check(onBody(icon, plate, bar, 0, -BODY) and not portraitIcon().shown, "portrait off: the body icon stays")
        p.SetOption("cc-portrait", "body", false)
        check(not icon.shown, "body off: hidden")
        target("nameplate1", plate)
        check(not icon.shown, "body off: a target change does not bring it back")
        p.SetOption("cc-portrait", "portrait", true)
        check(not icon.shown and onPortrait(portraitIcon()), "portrait only")
        p.SetOption("cc-portrait", "body", true)
        check(onBody(icon, plate, bar, 0, -BODY), "body on: back on the body")
        noErrors("on the " .. kind.name .. " plate")
    end)
end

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
    check(not icon.shown and not portraitIcon().shown, "off: hidden")
    target("nameplate1", plate)
    wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(not icon.shown, "off: a target change does not bring it back")
    p.SetEnabled("cc-portrait", true)
    check(onBody(icon, plate, plate.unitFrame.healthBar, 0, -BODY), "on again: on the target's body")
    noErrors("off and on")
end)

-- The one place of before version 5 becomes the two toggles: whatever was saved, plate, portrait or screen, from
-- version 2 or 4, ends with both on. The offset and the rest stay; the screen's place goes.
for _, from in ipairs({ { 2, "portrait" }, { 2, "screen" }, { 4, "plate" }, { 4, "portrait" }, { 4, "screen" } }) do
    scenario("cc_target_migrates_v" .. from[1] .. "_" .. from[2], function()
        boot({ version = from[1], theme = "blizzard", locked = true, features = { ["cc-portrait"] = { enabled = true,
            place = from[2], onlyMine = true, offset = { x = 3, y = -9 },
            layout = { point = { "CENTER", "UIParent", "CENTER", 40, 200 } } } } })
        local db = RogueUIDB.features["cc-portrait"]
        check(RogueUIDB.version >= 5, "the version moved on")
        check(db.body == true and db.portrait == true, "both toggles on")
        check(db.place == nil and db.layout == nil, "the old place and the screen's point gone")
        check(db.onlyMine == true and db.offset.x == 3 and db.offset.y == -9, "the rest kept")
        check(#ccIcons() == 2 and onPortrait(portraitIcon()) and bodyIcon(), "both icons in place")
        noErrors("migrating")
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
-- The feature's parts: the container row, the Lua list and the label, all children of one screen frame.
local function guard()
    local row = auraWidget("player", "HARMFUL")
    local g = { row = row, frame = row.parent }
    for _, child in ipairs(g.frame.children) do
        if child.badge then
            if child.icon.texture == 101784 then g.stealth = child else g.vanish = child end
        elseif child.icon then g.swords = child end
        if rawget(child, "SetAuras") then g.list = child end
        if rawget(child, "palette") then g.label = child end
    end
    return g
end

local function shownButtons(list)
    local n = 0
    for _, b in ipairs(list.buttons) do if b.shown then n = n + 1 end end
    return n
end

local BELL = 566558
local SWORDS = "Interface\\Icons\\Ability_DualWield"
local function start(untrained)
    wow.known[1784], wow.known[1856] = not untrained, not untrained
    C_Spell.GetSpellCooldownDuration = function(id, ignoreGCD)
        check(ignoreGCD == true, "request only spell cooldown")
        return { spell = id, seconds = wow.secret("duration") }
    end
    return boot(nil)
end
local function fight(on)
    wow.combat = on
    wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end
local function said(g) return g.label.shown and g.label.text.text or nil end
local function badge(chip)
    if chip.badge.shown then return chip.badge.icon.texture end
end
local function swipe(chip)
    local call = chip.cooldown.calls[#chip.cooldown.calls]
    if call[1] == "SetCooldownFromDurationObject" then return call[2].spell end
end
local function changed() wow.fire("UNIT_AURA", "player") end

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

scenario("stealth_guard_lifecycle", function()
    local ns = start()
    local g = guard()
    local column = h.column()
    local left = wow.rect(g.frame)
    local cl, _, cw = wow.rect(column)
    check(g.frame.parent == column and left > cl + cw and not h.overlayOf(g.frame),
        "in the column under the character, on its right, moved by the column's mover")
    check(g.row.max == 6 and g.row.container.groups.RogueUI.candidate.maxDuration == 300, "row of 6, no permanent debuffs")
    check(g.list and g.label and g.label.size == "big", "list and big label")
    check(not g.label.shown and g.list.shown and not g.row.shown, "nothing on the player: no label, Lua list out of combat")
    check(wow.liveTickers("stealth-guard") == 0 and #wow.sounds == 0, "no ticker, no sound")
    check(g.stealth.shown and g.vanish.shown and not badge(g.stealth) and not badge(g.vanish), "both ready")
    check(not g.swords.shown and g.stealth.width > g.vanish.width, "Stealth larger, no combat")
    noErrors("lifecycle")
end)

scenario("stealth_guard_classify", function()
    start()
    local g = guard()
    for _, s in ipairs(SAMPLES) do
        wow.auras.player = {}
        debuff(s.name, 10)
        wow.fire("UNIT_AURA", "player")
        if s.kind then
            check(g.label.shown, s.name .. ": label shown")
            check(g.label.tone == (s.kind == "breaks" and "warn" or "bad"), s.name .. ": tone for " .. s.kind .. ", got " .. g.label.tone)
            -- One problem: its icon shows the time, so the label only says what it does.
            local said = s.kind == "blocks" and "Stealth blocked" or s.kind == "reveals" and "Marked: seen in stealth" or "Damage breaks stealth"
            check(g.label.text.text == said, s.name .. ": " .. said .. ", got " .. tostring(g.label.text.text))
            check(shownButtons(g.list) == 1, s.name .. ": one icon")
        else
            -- The problem before it just ended, so the label may still say Stealth is back.
            check((not g.label.shown or g.label.text.text == "Stealth ready") and shownButtons(g.list) == 0, s.name .. ": ignored")
        end
    end
    -- Mixed: only the two problems show; something blocks, so the tone is bad; stealth waits for the last of them.
    wow.auras.player = {}
    debuff("Hamstring", 20)
    debuff("Rend", 9)
    debuff("Faerie Fire", 40)
    debuff("Crippling Poison", 12)
    wow.fire("UNIT_AURA", "player")
    check(shownButtons(g.list) == 2 and g.list.buttons[1].icon.texture == 111574, "only the problems, in aura order")
    check(g.label.tone == "bad" and said(g) == "Stealth blocked" and badge(g.vanish) == 100770, "hard block wins over bleed")
    noErrors("classify")
end)

scenario("stealth_guard_countdown_and_sound", function()
    start()
    local g = guard()
    local rend = debuff("Rend", 12)
    local fire = debuff("Faerie Fire", 31)
    changed()
    wow.advance(5.2)
    local bleed, block = g.list.buttons[1], g.list.buttons[2]
    check(bleed.text.text == "7" and block.text.text == "26", "independent timers")
    check(bleed.edge.children[1].color[2] > block.edge.children[1].color[2], "orange and red")
    wow.removeAura("player", fire)
    changed()
    check(said(g) == "Damage breaks stealth" and #wow.sounds == 0, "bleed remains")
    check(badge(g.stealth) == rend.icon and badge(g.vanish) == rend.icon, "both at risk")
    wow.removeAura("player", rend)
    changed()
    check(said(g) == "Stealth ready" and g.label.tone == "good", "clear")
    check(#wow.sounds == 1 and wow.sounds[1].file == BELL, "rings once")
    wow.advance(3.3)
    check(not said(g) and wow.liveTickers("stealth-guard") == 0, "ready fades")
    debuff("Faerie Fire")
    changed()
    check(not bleed.expires and said(g) == "Stealth blocked", "permanent has no countdown")
    noErrors("timers")
end)

scenario("stealth_guard_combat", function()
    start()
    local g = guard()
    local rend = debuff("Rend", 20)
    wow.fire("UNIT_AURA", "player")
    check(g.label.shown, "problem shown out of combat")
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    check(g.row.shown and not g.list.shown, "in combat: container row, no list")
    check(said(g) == "Vanish off cooldown" and g.swords.shown and not badge(g.vanish)
        and badge(g.stealth) == SWORDS, "combat stops Stealth only")
    check(wow.liveTickers("stealth-guard") == 0, "ticker stopped in combat")
    local reads = wow.auraReads
    wow.fire("UNIT_AURA", "player")
    wow.advance(1)
    check(wow.auraReads == reads, "nothing read in combat")
    check(g.row.shown and not g.list.shown and said(g) == "Vanish off cooldown",
        "an aura change in combat keeps the container row and the label")
    wow.removeAura("player", rend)
    wow.fire("UNIT_AURA", "player")
    check(#wow.sounds == 0, "no sound in combat")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(g.label.text.text == "Stealth ready" and #wow.sounds == 1, "combat over, nothing in the way: rings once")
    check(g.list.shown and not g.row.shown, "out of combat: Lua list again")
    wow.advance(3)
    debuff("Deadly Poison IV", 12)
    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    wow.advance(2)
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(g.label.shown and g.label.text.text == "Damage breaks stealth", "still on after combat: label back, got " .. tostring(g.label.shown) .. " " .. tostring(g.label.text.text))
    check(#wow.sounds == 1, "no sound while the poison is on")
    wow.advance(10)
    wow.auras.player = {}
    wow.fire("UNIT_AURA", "player")
    check(#wow.sounds == 2 and g.label.text.text == "Stealth ready", "poison over: rings")
    noErrors("combat")
end)

scenario("stealth_guard_restricted", function()
    start()
    local g = guard()
    debuff("Faerie Fire", 40)
    wow.fire("UNIT_AURA", "player")
    check(g.label.shown, "shown before the match")
    wow.restricted = true
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
    wow.advance(0.1)
    check(not g.label.shown and g.row.shown and wow.liveTickers("stealth-guard") == 0, "PvP match out of combat: blind")
    local reads = wow.auraReads
    wow.fire("UNIT_AURA", "player")
    wow.fire("PLAYER_REGEN_ENABLED")
    check(wow.auraReads == reads, "nothing read while auras are secret")
    wow.restricted = false
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
    check(not g.label.shown, "the read waits for the event to finish")
    wow.advance(0.1)
    check(g.label.shown and g.label.tone == "bad", "match over: read again")

    wow.auras.player = {}
    debuff("Hamstring", 10, { alwaysSecret = true })
    debuff("Rend", 10)
    wow.fire("UNIT_AURA", "player")
    check(shownButtons(g.list) == 1 and g.label.tone == "warn", "an always-secret debuff is skipped unread")
    noErrors("restricted")
end)

scenario("stealth_guard_settings", function()
    local ns = start()
    local p = ns.platform
    local g = guard()
    local rend = debuff("Rend", 20)
    wow.fire("UNIT_AURA", "player")
    p.SetOption("stealth-guard", "showStealth", false)
    check(not g.stealth.shown and g.vanish.shown, "Vanish alone")
    p.SetOption("stealth-guard", "showVanish", false)
    check(not g.stealth.shown and not g.vanish.shown and shownButtons(g.list) == 1, "obstacles only")
    p.SetOption("stealth-guard", "showStealth", true)
    check(g.stealth.shown and not g.vanish.shown, "Stealth alone")
    p.SetOption("stealth-guard", "sound", false)
    wow.removeAura("player", rend)
    wow.fire("UNIT_AURA", "player")
    check(#wow.sounds == 0, "sound off")
    p.SetOption("stealth-guard", "sound", "alarm3")

    debuff("Rend", 20)
    wow.fire("UNIT_AURA", "player")
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 1)
    p.SetEnabled("stealth-guard", false)
    check(not g.frame.shown and wow.liveTickers("stealth-guard") == 0, "disabled: hidden, ticker stopped")
    local reads = wow.auraReads
    wow.fire("UNIT_AURA", "player")
    wow.advance(0.5)
    check(wow.auraReads == reads, "disabled: no reads, even from a deferred refresh")
    p.SetEnabled("stealth-guard", true)
    local _, rows = auraWidget("player", "HARMFUL")
    check(rows == 1 and guard().frame == g.frame and g.frame.shown, "re-enabled: same widgets, shown")
    check(g.label.shown and wow.auraReads > reads, "re-enabled: read at once")
    p.SetEnabled("stealth-guard", true)
    check(rows == select(2, auraWidget("player", "HARMFUL")), "enable twice is a no-op")

    wow.fire("PLAYER_REGEN_DISABLED")
    wow.combat = true
    reads = wow.auraReads
    p.SetOption("stealth-guard", "showVanish", true)
    check(wow.auraReads == reads and g.row.shown, "settings in combat wait")
    wow.combat = false
    wow.fire("PLAYER_REGEN_ENABLED")
    check(g.list.shown and not g.row.shown and shownButtons(g.list) == 1, "applied after combat")
    noErrors("settings")
end)

scenario("stealth_guard_routes", function()
    start()
    local g = guard()
    for _, combat in ipairs({ false, true }) do
        fight(combat)
        for _, s in ipairs({ false, true }) do
            for _, v in ipairs({ false, true }) do
                wow.cooldowns[1784] = s and { start = wow.now, duration = 10 } or nil
                wow.cooldowns[1856] = v and { start = wow.now, duration = 300 } or nil
                wow.fire("SPELL_UPDATE_COOLDOWN")
                check(swipe(g.stealth) == (s and 1784 or nil) and swipe(g.vanish) == (v and 1856 or nil), "each swipe")
                check(badge(g.stealth) == (combat and SWORDS or nil) and not badge(g.vanish), "combat badge survives swipe")
                check(g.swords.shown == combat and g.row.shown == combat, "combat and native row")
                check(said(g) == ((combat or s) and not v and (combat and "Vanish off cooldown" or "Vanish ready") or nil), "way out")
            end
        end
    end
    fight(false)
    check(not said(g) and #wow.sounds == 0, "still cooling")
    local calls = #g.vanish.cooldown.calls
    wow.advance(5)
    check(#g.vanish.cooldown.calls == calls, "polling leaves the running swipe alone")
    wow.advance(5.3)
    check(said(g) == "Stealth ready" and #wow.sounds == 1 and swipe(g.vanish), "Stealth finishes first without an event")
    wow.advance(3.3)
    check(not said(g), "ready fades even with Vanish cooling")
    noErrors("route matrix")
end)

scenario("stealth_guard_secret_cooldown", function()
    start()
    local g = guard()
    wow.cooldownsSecret = true
    wow.known[1787], wow.known[1857] = true, true
    wow.cooldowns[1787] = { start = wow.now, duration = 10 }
    wow.cooldowns[1857] = { start = wow.now, duration = 1, gcd = true }
    wow.fire("SPELL_UPDATE_COOLDOWN")
    check(swipe(g.stealth) == 1787 and not swipe(g.vanish) and said(g) == "Vanish ready", "highest rank, ignore GCD")
    local fire = debuff("Faerie Fire", 30)
    changed()
    check(badge(g.stealth) == fire.icon and badge(g.vanish) == fire.icon and swipe(g.stealth), "block and cooldown")
    fight(true)
    wow.restrict("PvPMatch", true)
    fight(false)
    wow.advance(10.5)
    check(g.row.shown and not said(g) and not swipe(g.stealth) and #wow.sounds == 0, "PvP: no all-clear")
    wow.restrict("PvPMatch", false)
    wow.advance(0.1)
    check(badge(g.stealth) == fire.icon, "recheck on exit")
    noErrors("secret cooldown")
end)

scenario("stealth_guard_learned_spells", function()
    start(true)
    local g = guard()
    check(not g.stealth.shown and not g.vanish.shown, "unlearned spells hidden")
    wow.known[1784] = true
    wow.fire("SPELLS_CHANGED")
    check(g.stealth.shown and not g.vanish.shown, "learned only Stealth")
    fight(true)
    check(not said(g) and g.swords.shown, "no advice to Vanish")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    fight(false)
    check(not g.stealth.shown and #wow.sounds == 0, "entered stealth, drop alarm")
    wow.known[1856] = true
    wow.cooldowns[1784] = { start = wow.now, duration = 10 }
    wow.stealthed = false
    wow.fire("UPDATE_STEALTH")
    wow.advance(10.5)
    check(not said(g) and not swipe(g.stealth) and #wow.sounds == 0, "ordinary cooldown ends quietly")
    noErrors("learning")
end)

scenario("stealth_guard_reveal", function()
    local p = start().platform
    local g = guard()
    p.SetOption("stealth-guard", "revealSound", "alarm3")
    for _, id in ipairs({ 1130, 14323, 14324, 14325 }) do
        wow.auras.player = {}
        debuff("Hunter's Mark", 120, { spellId = id, tooltip = "" })
        changed()
        check(said(g) == "Marked: seen in stealth" and not badge(g.stealth) and not badge(g.vanish), "rank " .. id)
    end
    check(#wow.sounds == 1 and wow.sounds[1].file == 567458, "once on application")
    wow.stealthed = true
    wow.fire("UPDATE_STEALTH")
    check(g.list:GetScale() > 1, "the mark grows while stealthed")
    wow.advance(70.2)
    check(not g.stealth.shown and not g.vanish.shown and said(g) == "Marked: seen in stealth", "persistent in stealth")
    local first = g.list.buttons[1]
    check(first.text.text == "50" and first.edge.children[1].color[3] == 1, "purple timer")
    wow.auras.player = {}
    changed()
    check(not said(g) and #wow.sounds == 2, "removal in stealth")
    for _ = 1, 7 do debuff("Rend", 10) end
    local mark = debuff("Sight", 110)
    changed()
    check(first.icon.texture == mark.icon and said(g) == "Marked: seen in stealth", "mark gets a slot even in a crowd")
    wow.restrict("PvPMatch", true)
    wow.advance(0.1)
    check(not said(g) and g.row.shown and #wow.sounds == 3, "secret is not removed")
    wow.restrict("PvPMatch", false)
    wow.advance(0.1)
    check(said(g) and #wow.sounds == 3, "readable is not applied")
    p.SetOption("stealth-guard", "warnReveal", false)
    check(not said(g) and first.shown, "warning off, timer stays")
    wow.auras.player = {}
    changed()
    check(#wow.sounds == 3, "silent removal")
    noErrors("reveal")
end)

scenario("stealth_guard_native_exceptions", function()
    Enum.SecrecyLevel = { NeverSecret = 0 }
    C_Secrets.GetSpellAuraSecrecy = function(id) return (id == 1130 or id == 770) and 0 or 1 end
    start()
    fight(true)
    local slots, group = {}, nil
    for _, f in ipairs(wow.all()) do
        if f.objType == "AuraContainer" and f.unit == "player" then
            local slot = f.slots.RogueUI
            if slot and slot.filter == "HARMFUL" then slots[#slots + 1] = slot.candidate.includeSpellIDs end
            if f.groups.RogueUI then group = f.groups.RogueUI.candidate end
        end
    end
    check(#slots == 2 and slots[1][1130] and not slots[1][14325] and slots[2][770], "only NeverSecret ranks")
    check(group.excludeSpellIDs[1130] and group.excludeSpellIDs[770] and group.maxDuration == 300, "no duplicates")
    noErrors("native exceptions")
end)

scenario("stealth_guard_reload_in_combat", function()
    wow.combat = true
    boot(nil)
    check(select(2, auraWidget("player", "HARMFUL")) == 0, "not built in combat")
    fight(false)
    local g = guard()
    check(g.frame.shown and not g.label.shown and #wow.sounds == 0, "after combat: on, quiet")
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
