-- Pictures for the settings window: on each tab, where the feature's frames show in the game and how its options
-- change them. The parts RogueUI draws are the theme's own widgets, so the picture wears the theme in use and follows a
-- theme switch; around them stand mock-ups of the game's frames, from the game's own art: an enemy nameplate with its
-- cast bar, the target frame, your character, the backpack, the trade window. The window sends
-- "RogueUI.SettingsPreview" (the page's picture frame, the tab's id) after every change, and the picture is drawn again
-- from what is saved. A tab's picture shows every feature on the tab, as the Timers picture shows Sap's rows too.
-- A picture knows its features only through the options they declare, read here by key. A key a feature does not
-- declare, or a select value no picture knows, shows a note in the picture instead of an error, and the smoke
-- scenario that turns every value of every option fails on that note: a renamed option or a new value cannot slip by.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- The alpha of what a turned-off feature would show, and of the parts of other features a picture shows for context.
local DIM, CONTEXT = 0.3, 0.45
local PLATE_WIDTH, HEALTH_HEIGHT, CAST_HEIGHT, GAP = 110, 12, 10, 2
local ENEMY, FRIEND = { 0.85, 0.1, 0.1 }, { 0.1, 0.8, 0.1 }
local SWORDS = "Interface\\Icons\\Ability_DualWield"
-- The timer list's rows: 22 pixels tall at scale 1, with a gap of 2 below.
local ROW_HEIGHT, ROW = 22, 24

local function spellIcon(spells)
    return C_Spell.GetSpellTexture(spells[1])
end

local function poisonIcon(kind)
    for _, poison in ipairs(data.poisons) do
        if poison.kind == kind then return C_Spell.GetSpellTexture(poison.spellID) end
    end
end

local soundLabel = platform.Sound.Label

local function text(parent, font, value)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetText(value)
    return label
end

-- A caption in the picture's own scale, top left, with its width fixed so it wraps.
local function caption(scene, value, y)
    local label = text(scene, "GameFontNormalSmall", value)
    label:SetPoint("TOPLEFT", 10, y)
    label:SetWidth(scene.width - 20)
    label:SetJustifyH("LEFT")
    return label
end

-- Your character's round portrait, as the client draws it on the unit frames.
local function portrait(parent, size)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(size, size)
    frame.face = frame:CreateTexture(nil, "ARTWORK")
    frame.face:SetAllPoints()
    SetPortraitTexture(frame.face, "player")
    return frame
end

-- The game's enemy nameplate: the name over the health bar, and the cast bar under it when cast is true.
local function newPlate(parent, name, color, cast)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(PLATE_WIDTH, HEALTH_HEIGHT)
    local back = plate:CreateTexture(nil, "BACKGROUND")
    back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
    back:SetAllPoints()
    local health = plate:CreateTexture(nil, "ARTWORK")
    health:SetAtlas("UI-HUD-CoolDownManager-Bar")
    health:SetVertexColor(unpack(color))
    health:SetPoint("TOPLEFT")
    health:SetPoint("BOTTOMLEFT")
    health:SetWidth(PLATE_WIDTH * 0.8)
    plate.name = text(plate, "GameFontNormalSmall", name)
    plate.name:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    if cast then
        plate.cast = CreateFrame("Frame", nil, plate)
        plate.cast:SetSize(PLATE_WIDTH, CAST_HEIGHT)
        plate.cast:SetPoint("TOP", plate, "BOTTOM", 0, -GAP)
        local castBack = plate.cast:CreateTexture(nil, "BACKGROUND")
        castBack:SetAtlas("ui-castingbar-background")
        castBack:SetAllPoints()
        local fill = plate.cast:CreateTexture(nil, "ARTWORK")
        fill:SetAtlas("ui-castingbar-filling-standard")
        fill:SetPoint("TOPLEFT")
        fill:SetPoint("BOTTOMLEFT")
        fill:SetWidth(PLATE_WIDTH * 0.6)
    end
    return plate
end

-- You on the screen: your portrait with "You" under it.
local function newCharacter(parent)
    local you = portrait(parent, 40)
    local name = text(you, "GameFontHighlightSmall", "You")
    name:SetPoint("TOP", you, "BOTTOM", 0, -2)
    return you
end

-- The game's target frame: its art, the round portrait on the right, the health and mana bars on the left. Your own
-- portrait stands in for the target's.
local function newTargetFrame(parent, name)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(232, 100)
    frame.portrait = portrait(frame, 58)
    frame.portrait:SetPoint("TOPRIGHT", -26, -19)
    local health = frame:CreateTexture(nil, "BORDER")
    health:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health")
    health:SetSize(126, 20)
    health:SetPoint("TOPLEFT", 22, -28)
    local mana = frame:CreateTexture(nil, "BORDER")
    mana:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana")
    mana:SetSize(134, 10)
    mana:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 8, -1)
    local art = frame:CreateTexture(nil, "ARTWORK")
    art:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn")
    art:SetAllPoints()
    local label = text(frame, "GameFontNormalSmall", name)
    label:SetPoint("BOTTOMLEFT", health, "TOPLEFT", 4, 3)
    return frame
end

-- A themed icon, shown.
local function icon(parent, texture, size)
    local indicator = ui.Indicator(parent, { icon = texture, size = size })
    indicator:SetActive(true)
    return indicator
end

-- No offset.
local STILL = { x = 0, y = 0 }

-- Puts items under anchor, the first one first pixels below it and the next ones GAP pixels apart, each moved by
-- moved[item], { x, y } or nil, from where it would stand unmoved; returns the last and how far it moved.
local function stack(items, anchor, first, moved)
    local above, gap, from = anchor, first, STILL
    for _, item in ipairs(items) do
        local by = moved and moved[item] or STILL
        item:ClearAllPoints()
        item:SetPoint("TOP", above, "BOTTOM", by.x - from.x, by.y - from.y - gap)
        above, gap, from = item, GAP, by
    end
    return above, from
end

-- picture.scale is the size of the game's pixels in the picture; build(scene) makes the parts once, draw(scene, read)
-- places them from the saved settings. read(key) is the saved value of a declared option; scene:Pick(key, map, value)
-- looks value up in map. Both note what they do not know.
local pictures = {}

-- The theme on its own: a bar, combo points, timer rows and an icon with its text, moving while the page shows, so
-- the animation and the row height show at once.
pictures.general = { scale = 1 }

function pictures.general.build(scene)
    local world = scene.world
    caption(scene, "How RogueUI frames look", -10)
    scene.pips = ui.Pips(world, { count = 5 })
    scene.pips:SetPipSize(16)
    scene.pips:SetPoint("TOP", 0, -40)
    scene.bar = ui.Bar(world, { kind = "energy", text = true, flow = true })
    scene.bar:SetSize(200, 16)
    scene.bar:SetPoint("TOP", scene.pips, "BOTTOM", 0, -4)
    scene.bar:SetRange(0, 100)
    scene.rows = CreateFrame("Frame", nil, world)
    scene.rows:SetSize(210, 2 * ROW)
    scene.rows:SetPoint("TOP", scene.bar, "BOTTOM", 0, -16)
    local samples = {
        { kind = "sliceAndDice", icon = spellIcon(data.spells.sliceAndDice), name = "Slice and Dice", time = "21", fill = 0.7 },
        { kind = "rupture", icon = spellIcon(data.spells.rupture), name = "Rupture", time = "9", fill = 0.4 },
    }
    for i, sample in ipairs(samples) do
        local row = ui.TimerRowSample(scene.rows, sample)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    end
    scene.mark = icon(world, spellIcon(data.spells.faerieFire), 28)
    scene.label = ui.Label(world, {})
    scene.label:SetText("Stealth in 35s")
    scene.label:SetTone("warn")
    scene.motion = caption(scene, "", -300)
    scene.lock = caption(scene, "", -336)
    -- While the page shows, the bar and the points change every second and a half, as in a fight.
    local points, since = 3, 0
    scene.pips:SetValue(points, true)
    scene.bar:SetValue(60)
    scene:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 1.5 then return end
        since = 0
        points = points % 5 + 1
        scene.pips:SetValue(points)
        scene.bar:SetValue(points * 20)
    end)
end

function pictures.general.draw(scene)
    local timers = ui.TimerList("timers")
    scene.rows:SetScale(timers:RowHeight() / ROW_HEIGHT)
    scene.mark:ClearAllPoints()
    scene.mark:SetPoint("TOP", scene.rows, "BOTTOM", 0, -36)
    scene.label:ClearAllPoints()
    scene.label:SetPoint("BOTTOM", scene.mark, "TOP", 0, 10)
    scene.motion:SetText(ui.Theme.Animated() and "Animation on: bars flow and combo points fill smoothly."
        or "Animation off: bars and combo points jump to each value.")
    scene.lock:SetText(ui.anchors.IsLocked() and "Frames are locked."
        or "Frames are unlocked: drag them on the screen by their titles, right-click one to put it back.")
end

-- Resources: where the energy bar and the combo points go, by energy and then combo placement. On the nameplate they
-- stack under the cast bar in list order; top puts the points over the plate, apart on the screen left of the energy;
-- held, the energy's frame holds the points.
local RESOURCES = {
    screen = {
        ["with-energy"] = { screen = { "combo", "energy" }, held = true },
        ["below-energy"] = { screen = { "energy", "combo" }, held = true },
        separate = { screen = { "energy" }, apart = true },
        ["plate-top"] = { screen = { "energy" }, top = true },
        ["plate-bottom"] = { screen = { "energy" }, plate = { "combo" } },
    },
    plate = {
        ["with-energy"] = { plate = { "combo", "energy" }, held = true },
        ["below-energy"] = { plate = { "energy", "combo" }, held = true },
        separate = { plate = { "energy" }, apart = true },
        ["plate-top"] = { plate = { "energy" }, top = true },
        ["plate-bottom"] = { plate = { "combo", "energy" } },
    },
}

-- How far the offsets move each part from where it would stand with none, as in the game: points the energy's frame
-- holds move with the energy, and in the stack under the plate a part moved up or down takes the parts under it along,
-- while one moved sideways moves alone.
local function moves(place, energy, combo)
    if place.held then
        return { energy = energy, combo = { x = energy.x + combo.x, y = energy.y + combo.y } }
    end
    local own, moved, down = { energy = energy, combo = combo }, {}, 0
    for _, name in ipairs(place.plate or {}) do
        moved[name] = { x = own[name].x, y = own[name].y + down }
        down = moved[name].y
    end
    for name, by in pairs(own) do moved[name] = moved[name] or by end
    return moved
end
local COST_MARKS = { 25, 35, 40, 60 }

pictures.resources = { scale = 0.8 }

function pictures.resources.build(scene)
    local world = scene.world
    caption(scene, "Target nameplate", -10)
    scene.plate = newPlate(world, "Enemy", ENEMY, true)
    scene.plate:SetPoint("TOP", 0, -70)
    caption(scene, "Your character", -168)
    scene.you = newCharacter(world)
    scene.you:SetPoint("TOP", 0, -230)
    scene.bar = ui.Bar(world, { kind = "energy", text = true, flow = true })
    scene.bar:SetRange(0, 100)
    scene.bar:SetValue(65)
    scene.pips = ui.Pips(world, { count = 5 })
    scene.parts = { energy = scene.bar, combo = scene.pips }
    -- While the page shows, a point comes every second, up to the full row, and then the finisher spends them, so the
    -- chosen animation and the full glow show.
    local points, since = 3, 0
    scene.pips:SetValue(points, true)
    scene:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 1 then return end
        since = 0
        points = points % 5 + 1
        scene.pips:SetValue(points)
    end)
end

function pictures.resources.draw(scene, read)
    scene.bar:SetSize(read("width") or 180, read("height") or 16)
    scene.bar:SetTextShown(read("text") == true)
    scene.bar:SetMarks(read("costMarks") and COST_MARKS or {})
    scene.pips:SetPipSize(read("comboSize") or 14)
    scene.pips:SetEffect(read("comboEffect") or "theme")
    scene.pips:SetFullGlow(read("comboFullGlow") == true)
    local byEnergy = scene:Pick("energy", RESOURCES, read("energy"))
    local place = byEnergy and scene:Pick("combo", byEnergy, read("combo"))
    if not place then
        scene.bar:Hide()
        scene.pips:Hide()
        return
    end
    scene.bar:Show()
    scene.pips:Show()
    local moved = {}
    for name, by in pairs(moves(place, read("energyOffset") or STILL, read("comboOffset") or STILL)) do
        moved[scene.parts[name]] = by
    end
    local function parts(names)
        local list = {}
        for i, name in ipairs(names or {}) do list[i] = scene.parts[name] end
        return list
    end
    stack(parts(place.plate), scene.plate.cast, GAP, moved)
    -- Under the character, below its name.
    stack(parts(place.screen), scene.you, 18, moved)
    local combo = moved[scene.pips]
    if place.apart then
        -- On their own on the screen, left of where the energy stands there by default, whether it does or not.
        scene.pips:ClearAllPoints()
        scene.pips:SetPoint("CENTER", scene.you, "BOTTOM", combo.x - 168, combo.y - 18 - scene.bar:GetHeight() / 2)
    elseif place.top then
        scene.pips:ClearAllPoints()
        scene.pips:SetPoint("BOTTOM", scene.plate.name, "TOP", combo.x, combo.y + 4)
    end
end

-- Timers: the list centred under the character and its energy bar, Death Mark left of the list's top, with the rows
-- the options turn on: Sap's two at the top, on another enemy and on your target, then the trackers'.
local TIMERS = {
    { key = "sliceAndDice", spells = data.spells.sliceAndDice, time = "24", fill = 0.8 },
    { key = "rupture", spells = data.spells.rupture, time = "11", fill = 0.5 },
    { key = "garrote", spells = data.spells.garrote, time = "15", fill = 0.85 },
    { key = "exposeArmor", spells = data.spells.exposeArmor, time = "27", fill = 0.9 },
    { key = "adrenalineRush", spells = data.spells.adrenalineRush, time = "12", fill = 0.8 },
    { key = "bladeFlurry", spells = data.spells.bladeFlurry, time = "8", fill = 0.55 },
}

pictures.trackers = { scale = 0.75 }

function pictures.trackers.build(scene)
    local world = scene.world
    caption(scene, "Under your character and its energy bar", -10)
    scene.you = newCharacter(world)
    scene.you:SetPoint("CENTER", world, "TOPLEFT", 260, -90)
    scene.energy = ui.Bar(world, { kind = "energy" })
    scene.energy:SetSize(180, 16)
    scene.energy:SetPoint("CENTER", scene.you, "CENTER", 0, -88)
    scene.energy:SetRange(0, 100)
    scene.energy:SetValue(65)
    scene.energy:SetAlpha(CONTEXT)
    scene.rows = CreateFrame("Frame", nil, world)
    scene.rows:SetSize(210, (2 + #TIMERS) * ROW)
    scene.rows:SetPoint("TOP", scene.you, "CENTER", 0, -128)
    local sap = spellIcon(data.spells.sap)
    local function sapRow(name, time, fill)
        return ui.TimerRowSample(scene.rows, { kind = "sap", icon = sap, name = name, time = time, fill = fill })
    end
    scene.saps = {
        first = sapRow("Defias Pillager", "18", 0.4),
        slot = sapRow("Defias Mystic", "31", 0.7),
        client = sapRow("Sap", "31", 0.7),
    }
    scene.timers = {}
    for _, timer in ipairs(TIMERS) do
        scene.timers[timer.key] = ui.TimerRowSample(scene.rows, { kind = timer.key, icon = spellIcon(timer.spells),
            name = scene:Label(timer.key), time = timer.time, fill = timer.fill })
    end
    scene.mark = icon(world, spellIcon(data.spells.deathMark), 56)
    scene.mark:SetPoint("CENTER", scene.you, "CENTER", -168, -160)
    scene.markCaption = text(scene, "GameFontNormalSmall", "Death Mark")
    scene.markCaption:SetPoint("TOP", scene.mark, "BOTTOM", 0, -4)
    scene.note = caption(scene, "", 0)
    scene.note:ClearAllPoints()
    scene.note:SetPoint("BOTTOMLEFT", 10, 44)
end

-- What a timer's own sound rings, for the notes: its own preset, or the timer list's while it follows the list.
local function timerSoundText(own)
    local heard = soundLabel(ui.TimerList("timers"):SoundOf(own))
    local said = heard and "rings " .. heard or "rings nothing"
    if own == nil then said = said .. ", the sound of all timers" end
    return said
end

-- The rows stack in the timer list's order, each where it shows: Sap's while Sap is on, the client's exact row for
-- the Sap on your target with exactTarget, then each tracker on while the trackers are on.
function pictures.trackers.draw(scene, read)
    scene.rows:SetScale(ui.TimerList("timers"):RowHeight() / ROW_HEIGHT)
    local sapOn, trackersOn = read("enabled", "sap") == true, read("enabled") == true
    local exact = read("exactTarget", "sap") == true
    local color = read("color", "sap")
    local saps = scene.saps
    local shown = {}
    for _, row in pairs(saps) do
        row:SetColor(color)
        row:Hide()
    end
    if sapOn then
        shown[1] = saps.first
        shown[2] = exact and saps.client or saps.slot
    end
    for _, timer in ipairs(TIMERS) do
        local row = scene.timers[timer.key]
        row:SetColor(read(timer.key .. "Color"))
        row:Hide()
        if trackersOn and read(timer.key) == true then shown[#shown + 1] = row end
    end
    for i, row in ipairs(shown) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        row:Show()
    end
    local size = read("deathMarkSize") or 56
    scene.mark:SetShown(trackersOn and read("deathMark") == true)
    scene.mark:SetSize(size, size)
    scene.markCaption:SetShown(scene.mark:IsShown())
    scene.note:SetShown(sapOn)
    scene.note:SetText((exact and "Sap: the first row times a Sap on another enemy from your cast. The Sap on your target"
        .. " or focus shows the client's exact time, named Sap."
        or "Sap: each row times a Sap from your cast, named after its target, the one on your target too.")
        .. " A Sap that fades " .. timerSoundText(read("sound", "sap")) .. ".")
end

-- Combat Indicator: an enemy in combat, one out of combat, and a friend in combat. TOP puts the swords over the name.
local SIDES = {
    LEFT = { "RIGHT", "LEFT", -4, 0 },
    RIGHT = { "LEFT", "RIGHT", 4, 0 },
    TOP = { "BOTTOM", "TOP", 0, 2, name = true },
}
local PLATES = {
    { name = "Defias Pillager", color = ENEMY, combat = true, note = "In combat" },
    { name = "Defias Mystic", color = ENEMY, combat = false, note = "Out of combat: you can still Sap it" },
    { name = "Your party member", color = FRIEND, combat = true, friend = true, note = "A friend in combat" },
}

-- The skills that fail on a target in combat, which the swords warn of, then the ones that fail while you are in
-- combat. A row with several spells shows their icons side by side and names them in its note.
local NEEDS_CALM = {
    { title = "Need the target out of combat: the swords say no", rows = {
        { spells = { data.spells.sap }, name = "Sap", note = "Fails on a target in combat" },
        { spells = { data.spells.distract }, name = "Distract", note = "Does not turn a target in combat" },
    } },
    { title = "Need you out of combat", rows = {
        { spells = { data.spells.stealth }, name = "Stealth", note = "Not while you are in combat" },
        { spells = { data.spells.ambush, data.spells.garrote, data.spells.cheapShot },
            note = "Ambush, Garrote, Cheap Shot: from Stealth only" },
    } },
}
local PLATE_TOP, PLATE_STEP = -44, 58
local SKILL_ICON, SKILL_ROW, SKILL_NOTE = 20, 24, 110

pictures["combat-indicator"] = { scale = 1 }

pictures["combat-indicator"].build = function(scene)
    local world = scene.world
    caption(scene, "Nameplates around you", -10)
    scene.plates = {}
    for i, spec in ipairs(PLATES) do
        local plate = newPlate(world, spec.name, spec.color, false)
        plate:SetPoint("TOP", 0, PLATE_TOP - (i - 1) * PLATE_STEP)
        plate.spec = spec
        local note = text(plate, "GameFontHighlightSmall", spec.note)
        note:SetPoint("TOP", plate, "BOTTOM", 0, -6)
        plate.swords = icon(world, SWORDS, 16)
        scene.plates[i] = plate
    end
    local y = PLATE_TOP - #PLATES * PLATE_STEP - 4
    for _, group in ipairs(NEEDS_CALM) do
        caption(scene, group.title, y)
        y = y - 18
        for _, row in ipairs(group.rows) do
            for i, spells in ipairs(row.spells) do
                local face = world:CreateTexture(nil, "ARTWORK")
                face:SetTexture(spellIcon(spells))
                face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                face:SetSize(SKILL_ICON, SKILL_ICON)
                face:SetPoint("TOPLEFT", 14 + (i - 1) * (SKILL_ICON + 4), y)
            end
            local at = 14 + SKILL_ICON + 8
            if row.name then
                local name = text(world, "GameFontHighlightSmall", row.name)
                name:SetPoint("LEFT", world, "TOPLEFT", at, y - SKILL_ICON / 2)
                at = SKILL_NOTE
            else
                at = 14 + #row.spells * (SKILL_ICON + 4) + 4
            end
            local note = text(world, "GameFontDisableSmall", row.note)
            note:SetPoint("LEFT", world, "TOPLEFT", at, y - SKILL_ICON / 2)
            y = y - SKILL_ROW
        end
        y = y - 6
    end
end

pictures["combat-indicator"].draw = function(scene, read)
    local side = scene:Pick("side", SIDES, read("side"))
    local size = read("size") or 16
    local attackableOnly = read("attackableOnly") == true
    for _, plate in ipairs(scene.plates) do
        local swords = plate.swords
        swords:SetSize(size, size)
        swords:ClearAllPoints()
        if side then
            swords:SetPoint(side[1], side.name and plate.name or plate, side[2], side[3], side[4])
        end
        swords:SetShown(side ~= nil and plate.spec.combat and not (plate.spec.friend and attackableOnly))
    end
end

-- CC on Target: an enemy standing in the game world, its nameplate over its head and the icon big on the middle of
-- its body, and the target frame with the icon on its portrait while that toggle is on. Your own character stands in
-- for the enemy. The icon's centre stands CC_BODY under the centre of the plate's health bar, moved by the offset, as
-- cc-portrait puts it, and the model's middle stands there too, so the picture shows the place the icon aims at.
local CC_BODY = 100
local CC_ICON, CC_TIME = 56, "3.2"
local MODEL_WIDTH = 150

pictures["cc-portrait"] = { scale = 1 }

-- The icon the client shows for a crowd control: Cheap Shot with its time left.
local function ccIcon(parent)
    local cc = icon(parent, spellIcon(data.spells.cheapShot), CC_ICON)
    local time = text(cc, "NumberFontNormalLarge", CC_TIME)
    time:SetPoint("CENTER")
    return cc
end

pictures["cc-portrait"].build = function(scene)
    local world = scene.world
    scene.target = newTargetFrame(world, "Enemy")
    scene.target:SetPoint("TOP", 0, -6)
    scene.portraitCc = ccIcon(scene.target)
    scene.portraitCc:SetPoint("CENTER", scene.target.portrait, "CENTER")
    scene.plate = newPlate(world, "Enemy", ENEMY, false)
    scene.plate:SetPoint("TOP", 0, -136)
    -- The model from just under the plate down, its middle CC_BODY under the plate's centre.
    local top = HEALTH_HEIGHT / 2 + 8
    scene.model = CreateFrame("PlayerModel", nil, world)
    scene.model:SetSize(MODEL_WIDTH, 2 * (CC_BODY - top))
    scene.model:SetPoint("CENTER", scene.plate, "CENTER", 0, -CC_BODY)
    scene.model:SetUnit("player")
    scene.model:SetPortraitZoom(0)
    scene.model:SetCamDistanceScale(1)
    scene.cc = ccIcon(world)
    scene.cc:SetFrameLevel(scene.model:GetFrameLevel() + 5)
    scene.whose = caption(scene, "", -346)
end

pictures["cc-portrait"].draw = function(scene, read)
    local offset = read("offset") or STILL
    scene.cc:ClearAllPoints()
    scene.cc:SetPoint("CENTER", scene.plate, "CENTER", offset.x, offset.y - CC_BODY)
    scene.cc:SetAlpha(read("body") == true and 1 or DIM)
    scene.target:SetShown(read("portrait") == true)
    scene.whose:SetText(read("onlyMine") and "Shows only your own crowd control." or "Shows crowd control from anyone.")
end

-- Diminishing Returns: a cell per kind of control, under the target frame or beside the target's nameplate.
local DR_PLACES = { screen = true, nameplate = true }
local CELL, LABEL_HEIGHT = 22, 14
local CELLS = {
    { spells = data.spells.cheapShot, text = "50%", tone = "good" },
    { spells = data.spells.kidneyShot, text = "25%", tone = "warn" },
    { spells = data.spells.gouge, text = "immune", tone = "bad" },
    { spells = data.spells.blind },
}

pictures.dr = { scale = 0.8 }

function pictures.dr.build(scene)
    local world = scene.world
    caption(scene, "Target frame and nameplate", -10)
    scene.target = newTargetFrame(world, "Enemy Rogue")
    scene.target:SetPoint("TOP", 0, -30)
    scene.plate = newPlate(world, "Enemy Rogue", ENEMY, true)
    scene.plate:SetPoint("TOP", -60, -300)
    scene.cells = CreateFrame("Frame", nil, world)
    scene.cells:SetSize(#CELLS * (CELL + 4) - 4, CELL + LABEL_HEIGHT)
    for i, spec in ipairs(CELLS) do
        local cell = icon(scene.cells, spellIcon(spec.spells), CELL)
        cell:SetPoint("TOPLEFT", (i - 1) * (CELL + 4), 0)
        if spec.text then
            local label = ui.Label(scene.cells, {})
            label:SetPoint("CENTER", cell, "BOTTOM", 0, -LABEL_HEIGHT / 2)
            label:SetText(spec.text)
            label:SetTone(spec.tone)
        end
    end
    scene.who = caption(scene, "", -372)
end

function pictures.dr.draw(scene, read)
    local anchor = read("anchor")
    scene.cells:ClearAllPoints()
    if scene:Pick("anchor", DR_PLACES, anchor) then
        if anchor == "screen" then
            scene.cells:SetPoint("TOPLEFT", scene.target, "BOTTOMLEFT", 20, -6)
        else
            scene.cells:SetPoint("LEFT", scene.plate, "RIGHT", 4, 0)
        end
    end
    scene.cells:SetShown(DR_PLACES[anchor] == true)
    scene.who:SetText(read("npcs") and "Counts on mobs too, though mobs have no diminishing returns."
        or "Counts on players only: mobs have no diminishing returns.")
end

-- Stealth Blockers: the debuffs on you right of the timer list's top, with the text over them.
pictures["stealth-guard"] = { scale = 0.8 }

pictures["stealth-guard"].build = function(scene)
    local world = scene.world
    caption(scene, "Under your character, right of the timer list", -10)
    scene.you = newCharacter(world)
    scene.you:SetPoint("CENTER", world, "TOPLEFT", 110, -80)
    scene.box = CreateFrame("Frame", nil, world)
    scene.box:SetSize(3 * 36 - 4, 32)
    scene.box:SetPoint("CENTER", scene.you, "CENTER", 224, -160)
    scene.blocks = icon(scene.box, spellIcon(data.spells.faerieFire), 32)
    scene.blocks:SetPoint("TOPLEFT")
    scene.breaks = icon(scene.box, spellIcon(data.spells.rupture), 32)
    scene.breaks:SetPoint("TOPLEFT", 36, 0)
    scene.other = icon(scene.box, poisonIcon("crippling"), 32)
    scene.other:SetPoint("TOPLEFT", 72, 0)
    scene.label = ui.Label(world, { size = "big" })
    scene.label:SetPoint("BOTTOM", scene.box, "TOP", 0, 14)
    scene.label:SetText("Stealth in 35s")
    scene.label:SetTone("bad")
    scene.which = caption(scene, "", -250)
    scene.combat = caption(scene, "", -290)
end

pictures["stealth-guard"].draw = function(scene, read)
    local onlyProblems = read("onlyProblems") == true
    scene.other:SetShown(not onlyProblems)
    scene.label:SetShown(read("label") == true)
    scene.which:SetText(onlyProblems and "Faerie Fire keeps you out of stealth, a bleed would break it. Out of combat"
        .. " other debuffs stay hidden." or "Faerie Fire keeps you out of stealth, a bleed would break it, and every"
        .. " other debuff on you shows too, such as a slow.")
    scene.combat:SetText((read("combat") and "In combat the text says \"No stealth: in combat\". " or "")
        .. "When Stealth is back after combat or a debuff, it says \"Stealth ready\" and rings.")
end

-- Poisons & Stones: right of the energy bar, a button per hand between the icons with the time left.
pictures.weapons = { scale = 0.7 }

function pictures.weapons.build(scene)
    local world = scene.world
    caption(scene, "Right of your energy bar", -10)
    scene.you = newCharacter(world)
    scene.you:SetPoint("CENTER", world, "TOP", -150, -90)
    scene.energy = ui.Bar(world, { kind = "energy" })
    scene.energy:SetSize(180, 16)
    scene.energy:SetPoint("CENTER", scene.you, "CENTER", 0, -88)
    scene.energy:SetRange(0, 100)
    scene.energy:SetValue(65)
    scene.energy:SetAlpha(CONTEXT)
    scene.row = CreateFrame("Frame", nil, world)
    scene.row:SetPoint("LEFT", scene.energy, "RIGHT", 37, 0)
    local mainHand, offHand = poisonIcon("instant"), poisonIcon("deadly")
    scene.icons = { icon(scene.row, mainHand, 32), icon(scene.row, mainHand, 32), icon(scene.row, offHand, 32),
        icon(scene.row, offHand, 32) }
    local times = { "28m", "", "", "4m" }
    for i, part in ipairs(scene.icons) do
        if times[i] ~= "" then
            local left = text(part, "NumberFontNormalSmall", times[i])
            left:SetPoint("TOP", part, "BOTTOM", 0, -2)
        end
    end
    scene.warn = caption(scene, "", -200)
end

function pictures.weapons.draw(scene, read)
    local size = read("size") or 36
    for i, part in ipairs(scene.icons) do
        part:SetSize(size, size)
        part:ClearAllPoints()
        part:SetPoint("LEFT", (i - 1) * (size + 6), 0)
    end
    scene.row:SetSize(4 * (size + 6) - 6, size)
    local minutes = read("warnMinutes") or 0
    local sound = soundLabel(read("sound"))
    if minutes == 0 then
        scene.warn:SetText("No warning before a poison or stone wears off.")
    else
        scene.warn:SetText(("Out of combat, a warning %d min before a poison or stone wears off%s."):format(minutes,
            sound and ", with the sound " .. sound or ""))
    end
end

-- The bag bar and the recipient's half of a trade. The two gold headings line up even though the buttons
-- attach to different parts of the game's frames.
pictures.lockpick = { scale = 1 }

local function lockpickAtlas(parent, atlas, w, h, x, y)
    local art = parent:CreateTexture(nil, "ARTWORK")
    art:SetAtlas(atlas)
    art:SetSize(w, h)
    art:SetPoint("CENTER", x, y)
    return art
end

function pictures.lockpick.build(scene)
    local world = scene.world
    local pick = spellIcon(data.spells.pickLock)
    local panels = CreateFrame("Frame", nil, world)
    panels:SetSize(520, 230)
    scene.panels = panels
    text(panels, "GameFontNormalLarge", "Backpack"):SetPoint("TOP", -132, 0)
    text(panels, "GameFontNormalLarge", "Trade"):SetPoint("TOP", 132, 0)

    local bag = lockpickAtlas(panels, "bag-main", 76, 76, -132, -60)
    icon(panels, pick, 54):SetPoint("BOTTOM", bag, "TOP", 0, 10)

    local trade = CreateFrame("Frame", nil, panels, "InsetFrameTemplate")
    trade:SetSize(166, 170)
    trade:SetPoint("CENTER", 98, -12)
    for i = -1, 1 do
        local slot = trade:CreateTexture(nil, "ARTWORK")
        slot:SetTexture("Interface\\Buttons\\UI-EmptySlot")
        slot:SetSize(44, 44)
        slot:SetPoint("TOP", i * 46, -12)
    end
    text(trade, "GameFontNormalSmall", "Will not be traded"):SetPoint("TOP", 0, -68)
    local sample = C_Item.GetItemIconByID(16885) or "Interface\\Icons\\INV_Box_01"
    local box = icon(trade, sample, 52)
    box:SetPoint("BOTTOM", 0, 16)
    icon(panels, pick, 48):SetPoint("LEFT", trade, "RIGHT", 12, -43)

    local queue = CreateFrame("Frame", nil, world)
    scene.queue = queue
    queue:SetSize(320, 100)
    queue:SetPoint("BOTTOM", 0, 62)
    lockpickAtlas(queue, "common-icon-checkmark", 28, 28, -125, 10)
    scene.sample = icon(queue, sample, 48)
    scene.sample:SetPoint("CENTER", -76, 10)
    lockpickAtlas(queue, "common-icon-forwardarrow", 16, 26, 0, 10)
    lockpickAtlas(queue, "common-icon-delete", 44, 44, 76, 10)
    text(queue, "GameFontNormal", "Click to delete"):SetPoint("BOTTOM", 76, 0)
    local drop = CreateFrame("Button", nil, queue)
    drop:SetSize(120, 90)
    drop:SetPoint("CENTER", -80, 0)
    text(drop, "GameFontHighlightSmall", "Drop box to tick"):SetPoint("BOTTOM")
    local function selectBox()
        local kind, id = GetCursorInfo()
        if kind ~= "item" or platform.Secret.Is(id) then return end
        for _, option in ipairs(scene.features.lockpick.options) do
            if option.itemID and option.itemID == id then
                ClearCursor()
                platform.SetOption("lockpick", option.key, true)
                return
            end
        end
    end
    drop:SetScript("OnReceiveDrag", selectBox)
    drop:SetScript("OnClick", selectBox)
end

function pictures.lockpick.draw(scene, read)
    local on = read("autoDelete")
    scene.panels:ClearAllPoints()
    scene.panels:SetPoint("CENTER", 0, on and 74 or 12)
    scene.queue:SetShown(on)
    if on then
        local id = 16885
        for _, option in ipairs(scene.features.lockpick.options) do
            if option.itemID and read(option.key) then id = option.itemID; break end
        end
        scene.sample.icon:SetTexture(C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Box_01")
    end
end

local Scene = {}

function Scene:Gap(what)
    self.gaps[#self.gaps + 1] = what
end

-- The entry of map for value, or nil with the gap noted under key.
function Scene:Pick(key, map, value)
    local entry = map[value]
    if entry == nil then self:Gap(key .. " = " .. tostring(value)) end
    return entry
end

-- The caption a feature on the tab gives the option, the tab's own feature without id, for names in the picture; the
-- key itself if it has none.
function Scene:Label(key, id)
    local feature = self.features and self.features[id or self.tab]
    for _, option in ipairs(feature and feature.options or {}) do
        if option.key == key then return option.label end
    end
    return key
end

-- read(key, id): the saved value of an option, or of "enabled", of the feature id on the tab, the tab's own feature
-- without id. A feature not on the tab, or a key it does not declare, reads nil and is noted.
local function reader(scene)
    return function(key, id)
        local feature = scene.features[id or scene.tab]
        local declared = key == "enabled"
        for _, option in ipairs(feature and feature.options or {}) do
            if option.key == key then declared = true end
        end
        if not declared then
            scene:Gap((id and id .. "." or "") .. key)
            return nil
        end
        return feature.db[key]
    end
end

-- A picture's frame: the parts in a world of the game's pixels at the picture's scale, and two lines at the bottom,
-- one that says the tab's features are off and one that names what the picture does not know. features is the tab's
-- features by id, nil for General.
local function newScene(panel, picture, tab, features)
    local scene = Mixin(CreateFrame("Frame", nil, panel), Scene)
    scene:SetAllPoints()
    scene:SetClipsChildren(true)
    scene.width, scene.height = panel:GetSize()
    scene.tab, scene.features = tab, features
    scene.gaps = {}
    scene.world = CreateFrame("Frame", nil, scene)
    scene.world:SetScale(picture.scale)
    scene.world:SetPoint("TOPLEFT")
    scene.world:SetSize(scene.width / picture.scale, scene.height / picture.scale)
    scene.off = text(scene, "GameFontRedSmall", "Turned off: none of this shows in the game.")
    scene.off:SetPoint("BOTTOMLEFT", 10, 26)
    scene.missing = text(scene, "GameFontRedSmall", "")
    scene.missing:SetPoint("BOTTOMLEFT", 10, 10)
    picture.build(scene)
    return scene
end

-- A tab with no picture of its own gets a scene that says so.
local NONE = { scale = 1, build = function() end, draw = function(scene) scene:Gap("this tab") end }

local scenes = setmetatable({}, { __mode = "k" })

-- The picture of tab id shows as off only while every feature on the tab is off.
EventRegistry:RegisterCallback("RogueUI.SettingsPreview", function(_, panel, id)
    local features, on
    for _, entry in ipairs(platform.Features()) do
        if entry.tab == id then
            features = features or {}
            features[entry.id] = entry
            on = on or entry.db.enabled == true
        end
    end
    local picture = pictures[id] or NONE
    if id ~= "general" and not features then return end
    local scene = scenes[panel] or newScene(panel, picture, id, features)
    scenes[panel] = scene
    scene.gaps = {}
    picture.draw(scene, features and reader(scene))
    on = not features or on
    scene.world:SetAlpha(on and 1 or DIM)
    scene.off:SetShown(not on)
    scene.missing:SetText(#scene.gaps > 0 and "No picture for: " .. table.concat(scene.gaps, ", ") or "")
end)
