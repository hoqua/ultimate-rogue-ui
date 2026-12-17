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
local ENEMY = { 0.85, 0.1, 0.1 }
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

-- Resources: player on the left, enemy on the right only when a part follows the target.
local HEALTH = { screen = true, hidden = false }
local ENERGY = { screen = "screen", plate = "plate", hidden = "hidden" }
local COMBO = {
    ["with-energy"] = "above", ["below-energy"] = "below", separate = "apart",
    ["plate-top"] = "top", ["plate-bottom"] = "bottom", hidden = "hidden",
}
local COST_MARKS = { 25, 35, 40, 60 }
-- Edwin VanCleef, ForeverLevelingBiS/Data/Names_frFR.lua, creature 639.
local VAN_CLEEF = 639

pictures.resources = { scale = 1 }

function pictures.resources.build(scene)
    local world = scene.world
    scene.you = CreateFrame("PlayerModel", nil, world)
    scene.you:SetSize(260, 290)
    scene.you:SetUnit("player")
    scene.enemy = CreateFrame("PlayerModel", nil, world)
    scene.enemy:SetSize(220, 218)
    scene.enemy:SetCreature(VAN_CLEEF)
    for _, actor in ipairs({ scene.you, scene.enemy }) do
        actor:SetPortraitZoom(0)
        actor:SetCamDistanceScale(1)
    end
    scene.plate = newPlate(world, "Edwin VanCleef", ENEMY, true)
    scene.health = ui.Bar(world, { kind = "health", text = true, flow = true })
    scene.health:SetRange(0, 2500)
    scene.health:SetValue(2080)
    scene.bar = ui.Bar(world, { kind = "energy", text = true, flow = true })
    scene.bar:SetRange(0, 100)
    scene.bar:SetValue(65)
    scene.pips = ui.Pips(world, { count = 5 })
    local points, since = 3, 0
    scene.pips:SetValue(points, true)
    scene:SetScript("OnUpdate", function(_, elapsed)
        if not scene.pips:IsShown() then return end
        since = since + elapsed
        if since < 1 then return end
        since = 0
        points = points % 5 + 1
        scene.pips:SetValue(points)
    end)
end

function pictures.resources.draw(scene, read)
    local hp = scene:Pick("health", HEALTH, read("health"))
    local energy = scene:Pick("energy", ENERGY, read("energy"))
    local combo = scene:Pick("combo", COMBO, read("combo"))
    local width = read("width") or 120
    local bar, health, pips = scene.bar, scene.health, scene.pips
    health:SetSize(width, math.max(read("healthHeight") or 14, read("healthText") and 14 or 0))
    health:SetTextShown(read("healthText") == true)
    health:SetShown(hp == true)
    bar:SetSize(width, math.max(read("height") or 16, read("text") and 14 or 0))
    bar:SetTextShown(read("text") == true)
    bar:SetMarks(read("costMarks") and COST_MARKS or {})
    bar:SetShown(energy ~= "hidden")
    pips:SetPipSize(read("comboSize") or 14, width)
    pips:SetEffect(read("comboEffect") or "theme")
    pips:SetFullGlow(read("comboFullGlow") == true)
    pips:SetShown(combo ~= "hidden")

    local target = energy == "plate" or combo == "top" or combo == "bottom"
    local apart = combo == "apart"
    local e = energy ~= "hidden" and read("energyOffset") or STILL
    local c = read("comboOffset") or STILL
    -- Reserve a column for detached points and space for the widest gain/spend effects. Keep the models
    -- at a readable size when wide bars force the game pixels to scale down.
    local columns = 1 + (target and 1 or 0) + (apart and 1 or 0)
    local slot = scene.width / columns
    local shift = math.abs(e.x) + math.abs(c.x)
    local scale = math.min(1, slot / (width + 5 * pips.side + 48 + 2 * shift))
    -- Large vertical nudges can move two attached rows in the same direction. Leave their combined travel
    -- clear of the bottom margin and, above the name, leave space for the point effects.
    local down = math.max(0, -e.y) + math.max(0, -c.y)
    if down > 0 then scale = math.min(scale, 140 / (130 + down)) end
    if combo == "top" then scale = math.min(scale, 110 / (20 + 2.5 * pips.side + math.max(0, c.y))) end
    local world = scene.world
    world:SetScale(scale)
    world:SetSize(scene.width / scale, scene.height / scale)
    local step = slot / scale
    local x = ((apart and 1 or 0) - (target and 1 or 0)) * step / 2
    scene.you:ClearAllPoints()
    scene.you:SetSize(math.min(slot - 20, 260) / scale, 290 / scale)
    scene.you:SetPoint("TOP", world, "TOP", x, -48 / scale)
    scene.plate:SetShown(target)
    scene.enemy:SetShown(target)
    scene.plate:ClearAllPoints()
    scene.plate:SetPoint("TOP", world, "TOP", x + step, -120 / scale)
    scene.enemy:ClearAllPoints()
    scene.enemy:SetSize(math.min(slot - 20, 220) / scale, 218 / scale)
    scene.enemy:SetPoint("TOP", scene.plate, "TOP", 0, -120 / scale)

    local screen, plate, moved = {}, {}, {}
    local group = energy == "plate" and plate or screen
    moved[health] = energy == "screen" and e or STILL
    moved[bar] = e
    moved[pips] = { x = e.x + c.x, y = e.y + c.y }
    if combo == "bottom" then
        plate[1], moved[pips] = pips, c
        if energy == "plate" then moved[bar] = { x = e.x, y = e.y + c.y } end
    elseif combo == "above" then
        group[1] = pips
    elseif apart then
        pips:ClearAllPoints()
        local distance = math.max(168, width + 16)
        pips:SetPoint("TOP", scene.you, "BOTTOM", c.x - distance, c.y - 12)
    elseif combo == "top" then
        pips:ClearAllPoints()
        pips:SetPoint("BOTTOM", scene.plate, "TOP", c.x, c.y + 20)
    end
    if energy ~= "hidden" then group[#group + 1] = bar end
    if combo == "below" then group[#group + 1] = pips end
    if hp then screen[#screen + 1] = health end
    stack(screen, scene.you, 12, moved)
    stack(plate, scene.plate.cast, GAP, moved)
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

local MARK_GAP, MAX_MARK = 28, 112
pictures.trackers = { scale = 1.15 }

function pictures.trackers.build(scene)
    local world = scene.world
    world:ClearAllPoints()
    world:SetPoint("TOP")
    scene.you = newCharacter(world)
    scene.you:SetPoint("TOP", 0, -32)
    scene.energy = ui.Bar(world, { kind = "energy" })
    scene.energy:SetSize(180, 16)
    scene.energy:SetPoint("TOP", scene.you, "BOTTOM", 0, -32)
    scene.energy:SetRange(0, 100)
    scene.energy:SetValue(65)
    scene.energy:SetAlpha(CONTEXT)
    scene.rows = CreateFrame("Frame", nil, world)
    scene.rows:SetSize(210, (2 + #TIMERS) * ROW)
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
    scene.mark:SetPoint("TOPRIGHT", scene.rows, "TOPLEFT", -MARK_GAP, 0)
    scene.markCaption = text(scene, "GameFontNormalSmall", "Death Mark")
    scene.markCaption:SetPoint("TOP", scene.mark, "BOTTOM", 0, -4)
    scene.note = text(scene, "GameFontNormalSmall", "")
    scene.note:SetPoint("BOTTOM", 0, 42)
end

-- The rows stack in the timer list's order, each where it shows: Sap's while Sap is on, the client's exact row for
-- the Sap on your target with exactTarget, then each tracker on while the trackers are on.
function pictures.trackers.draw(scene, read)
    -- Zoom out together at large row heights so the biggest Death Mark still fits to the left.
    local scale = ui.TimerList("timers"):RowHeight() / ROW_HEIGHT
    local left = scene.rows:GetWidth() * scale / 2 + MARK_GAP + MAX_MARK
    scene.world:SetScale(math.min(pictures.trackers.scale, (scene.width / 2 - 16) / left))
    scene.rows:SetScale(scale)
    scene.rows:ClearAllPoints()
    scene.rows:SetPoint("TOP", scene.energy, "BOTTOM", 0, -22 / scale)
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
    scene.note:SetText(exact and "Sap shows exact time on your target and focus."
        or "Sap timers estimate duration from your casts.")
end

-- Sap Helper: one enemy for each decision. Leave room above every name for the largest combat icon.
local SIDES = {
    LEFT = { "RIGHT", "LEFT", -4, 0 },
    RIGHT = { "LEFT", "RIGHT", 4, 0 },
    TOP = { "BOTTOM", "TOP", 0, 22 },
}
local PLATES = {
    { name = "Defias Pillager", note = "In combat - wait to Sap" },
    { name = "Prowling Wolf", note = "Sap never works on Beasts" },
    { name = "Defias Mystic", note = "Out of combat - can be Sapped" },
}
local COMBAT_ICONS = { sap = { crossed = true }, swords = { file = SWORDS } }

pictures["combat-indicator"] = { scale = 1 }

pictures["combat-indicator"].build = function(scene)
    local world = scene.world
    scene.plates = {}
    for i, spec in ipairs(PLATES) do
        local plate = newPlate(world, spec.name, ENEMY, false)
        plate:SetPoint("TOP", 0, -84 - (i - 1) * 120)
        plate.note = text(world, "GameFontHighlight", spec.note)
        plate.note:SetPoint("TOP", plate, "BOTTOM", 0, -20)
        scene.plates[i] = plate
    end
    scene.plates[1].mark = icon(world, SWORDS, 16)
    scene.plates[2].mark = icon(world, "Interface\\Icons\\INV_Misc_Bone_Skull_02", 16)
    scene.legend = text(world, "GameFontNormal", "Distract also fails on enemies in combat.")
    local distract = icon(world, spellIcon(data.spells.distract), 20)
    distract:SetPoint("TOP", -scene.legend:GetStringWidth() / 2 - 4, -410)
    scene.legend:SetPoint("LEFT", distract, "RIGHT", 8, 0)
end

pictures["combat-indicator"].draw = function(scene, read)
    local mark = scene:Pick("mark", COMBAT_ICONS, read("mark"))
    local side = scene:Pick("side", SIDES, read("side"))
    local size = read("size") or 16
    local combat = scene.plates[1].mark
    if mark then
        combat:SetIcon(mark.file or spellIcon(data.spells.sap))
        combat:SetCrossed(mark.crossed == true)
    end
    for _, plate in ipairs(scene.plates) do
        local indicator = plate.mark
        if indicator and side then
            indicator:SetSize(size, size)
            indicator:ClearAllPoints()
            indicator:SetPoint(side[1], plate, side[2], side[3], side[4])
        end
    end
end

-- CC on Target. Keep the portrait at the client's size, independent of the two body icons.
local CC_BODY, CC_ICON = 100, 56
pictures["cc-portrait"] = { scale = 1 }

local function ccLabel(cc, time, caster)
    local timer = text(cc, "NumberFontNormalLarge", time)
    timer:SetPoint("CENTER")
    cc.caster = text(cc, "GameFontHighlightSmall", caster)
    cc.caster:SetPoint("TOP", cc, "BOTTOM", 0, -10)
end

-- TargetFrame.xml centres the native atlas. Stretching it to the 232x100 frame moves the ring off the portrait.
local function ccTarget(world)
    local frame = CreateFrame("Frame", nil, world)
    frame:SetSize(232, 100)
    frame:SetPoint("TOP", 0, -24)
    local art = frame:CreateTexture(nil, "ARTWORK")
    art:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn", true)
    art:SetPoint("CENTER")
    local health = frame:CreateTexture(nil, "BORDER")
    health:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health", true)
    health:SetPoint("TOPLEFT", 22, -28)
    local name = text(frame, "GameFontNormalSmall", "Target")
    name:SetPoint("TOPLEFT", 26, -12)
    frame.portrait = portrait(frame, 58)
    frame.portrait:SetPoint("TOPRIGHT", -26, -19)
    local cc = CreateFrame("Frame", nil, frame.portrait)
    cc:SetAllPoints(frame.portrait)
    cc.icon = cc:CreateTexture(nil, "ARTWORK")
    cc.icon:SetTexture(spellIcon(data.spells.cheapShot))
    cc.icon:SetAllPoints()
    local mask = cc:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints()
    cc.icon:AddMaskTexture(mask)
    ccLabel(cc, "3.2", "You")
    return frame, cc
end

local function ccEnemy(world, name, spell, time, caster)
    local plate = newPlate(world, name, ENEMY, false)
    local model = CreateFrame("PlayerModel", nil, world)
    model:SetSize(150, 2 * (CC_BODY - HEALTH_HEIGHT / 2 - 8))
    model:SetPoint("CENTER", plate, "CENTER", 0, -CC_BODY)
    model:SetUnit("player")
    model:SetPortraitZoom(0)
    model:SetCamDistanceScale(1)
    local cc = icon(world, spellIcon(spell), CC_ICON)
    cc:SetFrameLevel(model:GetFrameLevel() + 5)
    ccLabel(cc, time, caster)
    return plate, model, cc
end

pictures["cc-portrait"].build = function(scene)
    scene.target, scene.portraitCc = ccTarget(scene.world)
    scene.plate, scene.model, scene.cc = ccEnemy(scene.world, "Target", data.spells.cheapShot, "3.2", "You")
    scene.otherPlate, scene.otherModel, scene.otherCc = ccEnemy(scene.world, "Enemy", data.spells.blind, "7.5", "Vale")
    scene.otherModel:SetFacing(0.35)
end

pictures["cc-portrait"].draw = function(scene, read)
    local offset, size = read("offset") or STILL, read("size") or CC_ICON
    local both = read("body") and read("everyPlate")
    local caster = read("caster") == true
    scene.target:SetShown(read("portrait") == true)
    scene.portraitCc.caster:SetShown(caster)
    scene.otherCc.caster:SetText(read("onlyMine") and "You" or "Vale")
    scene.otherPlate:SetShown(both)
    scene.otherModel:SetShown(both)
    scene.otherCc:SetShown(both)
    scene.cc:SetAlpha(read("body") == true and 1 or DIM)
    -- Extreme in-game offsets can leave the mock enemy's column. Keep each sample clear of the other and its plate.
    local x = math.max(-76, math.min(76, offset.x))
    local y = math.max(-90, math.min(38, offset.y))
    local function place(plate, cc, column)
        plate:ClearAllPoints()
        plate:SetPoint("TOP", column, -184)
        local scale = size / CC_ICON
        cc:SetScale(scale)
        cc:ClearAllPoints()
        cc:SetPoint("CENTER", plate, "CENTER", x / scale, (y - CC_BODY) / scale)
        cc.caster:SetShown(caster)
    end
    place(scene.plate, scene.cc, both and -136 or 0)
    place(scene.otherPlate, scene.otherCc, 136)
end

-- Only used categories appear. Match the live row's icons, labels and column spacing.
local DR_PLACES = { screen = true, nameplate = true }
local CELL, LABEL_HEIGHT, COLUMN = 22, 14, 40
local CELLS = {
    { spells = data.drCategories.stun, text = "50%", tone = "good" },
    { spells = data.drCategories.kidneyShot, text = "25%", tone = "warn" },
    { spells = data.drCategories.incapacitate, text = "immune", tone = "bad" },
}

pictures.dr = { scale = 1.4 }

function pictures.dr.build(scene)
    local world = scene.world
    scene.target = newTargetFrame(world, "Enemy Rogue")
    scene.target:SetPoint("TOP", 0, -42)
    scene.plate = newPlate(world, "Enemy Rogue", ENEMY, true)
    scene.plate:SetPoint("TOP", -62, -250)
    scene.cells = CreateFrame("Frame", nil, world)
    scene.cells:SetSize(#CELLS * COLUMN, CELL + LABEL_HEIGHT)
    for i, spec in ipairs(CELLS) do
        local cell = icon(scene.cells, spellIcon(spec.spells), CELL)
        cell:SetPoint("TOP", scene.cells, "TOPLEFT", (i - 0.5) * COLUMN, 0)
        local label = ui.Label(scene.cells, {})
        label:SetPoint("CENTER", cell, "BOTTOM", 0, -LABEL_HEIGHT / 2)
        label:SetText(spec.text)
        label:SetTone(spec.tone)
    end
end

function pictures.dr.draw(scene, read)
    local anchor = read("anchor")
    scene.cells:ClearAllPoints()
    if scene:Pick("anchor", DR_PLACES, anchor) then
        if anchor == "screen" then
            scene.cells:SetPoint("TOP", scene.target, "BOTTOM", 0, -6)
        else
            scene.cells:SetPoint("BOTTOMLEFT", scene.plate, "BOTTOMRIGHT", 4, 0)
        end
    end
    scene.cells:SetShown(DR_PLACES[anchor] == true)
end

-- Stealth: the same chips as in play, with frozen example timers.
pictures["stealth-guard"] = { scale = 1.15 }

local function obstacle(parent, texture, color, timer, x)
    local sample = icon(parent, texture, 36)
    sample:SetPoint("CENTER", x, -44)
    local edge = ui.IconEdge(sample)
    edge:SetColor(color)
    if timer then text(edge, "NumberFontNormal", timer):SetPoint("CENTER") end
end

pictures["stealth-guard"].build = function(scene)
    local spells = data.spells
    local green, red = { 0.24, 0.95, 0.43 }, { 1, 0.15, 0.2 }
    local fire = spellIcon(spells.faerieFire)
    scene.examples = {}
    for i, title in ipairs({ "Vanish up", "Blocked", "Seen in stealth" }) do
        local group = CreateFrame("Frame", nil, scene.world)
        group:SetSize(150, 160)
        group:SetPoint("CENTER", scene.world, "CENTER", (i - 2) * 164, 0)
        group.title = text(group, "GameFontNormal", title)
        group.title:SetPoint("CENTER", 0, 68)
        group.stealth = ui.SpellChip(group, spellIcon(spells.stealth), 44)
        group.vanish = ui.SpellChip(group, spellIcon(spells.vanish), 36)
        local badge = i == 1 and SWORDS or i == 2 and fire or nil
        group.stealth:Display(badge and red or green, badge)
        group.vanish:Display(i == 2 and red or green, i == 2 and fire or nil)
        scene.examples[i] = group
    end
    local fight, blocked, marked = unpack(scene.examples)
    text(fight.stealth.edge, "NumberFontNormal", "7"):SetPoint("CENTER")
    obstacle(fight, SWORDS, red, nil, 0)
    obstacle(blocked, fire, red, "35", -22)
    obstacle(blocked, spellIcon(spells.rupture), { 1, 0.56, 0.08 }, "9", 22)
    obstacle(marked, spellIcon(spells.huntersMark), { 0.78, 0.36, 1 }, "2m", 0)
end

pictures["stealth-guard"].draw = function(scene, read)
    local stealth, vanish = read("showStealth"), read("showVanish")
    for _, group in ipairs(scene.examples) do
        group.stealth:SetShown(stealth)
        group.vanish:SetShown(vanish)
        group.stealth:ClearAllPoints()
        group.vanish:ClearAllPoints()
        group.stealth:SetPoint("CENTER", vanish and -24 or 0, 14)
        group.vanish:SetPoint("CENTER", stealth and 28 or 0, 14)
    end
    scene.examples[1].title:SetText(vanish and "Vanish up" or "In combat")
    scene.examples[3].title:SetShown(read("warnReveal"))
end

-- Two snapshots of the same four buttons. The strip shows one example of each family, independent of bag contents.
pictures.weapons = { scale = 1 }

local function weaponRow(world, label, y, textures, times)
    local row = CreateFrame("Frame", nil, world)
    row:SetPoint("CENTER", world, "TOP", 0, y)
    local title = text(world, "GameFontNormal", label)
    title:SetPoint("CENTER", world, "TOP", 0, y + 61)
    row.icons = {}
    for i, texture in ipairs(textures) do
        local part = icon(row, texture, 32)
        row.icons[i] = part
        if times then
            local left = text(part, "GameFontHighlightSmall", times[i])
            left:SetPoint("TOP", part, "BOTTOM", 0, -2)
            if i == 1 or i == 3 then
                local count = text(part.border, "NumberFontNormalSmall", i == 1 and "96" or "240")
                count:SetPoint("BOTTOMRIGHT", part, "BOTTOMRIGHT", -2, 2)
            end
        elseif i == 2 or i == 4 then
            part:SetAlpha(0.6)
        end
    end
    return row
end

function pictures.weapons.build(scene)
    local world = scene.world
    local families, seen = {}, {}
    for _, group in ipairs({ data.poisons, data.stones, data.oils }) do
        for _, item in ipairs(group) do
            if not seen[item.kind] then
                families[#families + 1] = item.kind
                seen[item.kind] = true
            end
            if not item.manual then
                seen[item.kind] = C_Item.GetItemIconByID(item.itemID)
                    or (item.spellID and C_Spell.GetSpellTexture(item.spellID)) or SWORDS
            end
        end
    end
    local stone, oil = seen.sharpening, seen.frost
    scene.bare = weaponRow(world, "Bare weapons", -96, {
        GetInventoryItemTexture("player", 16) or select(2, GetInventorySlotInfo("MAINHANDSLOT")), stone,
        GetInventoryItemTexture("player", 17) or select(2, GetInventorySlotInfo("SECONDARYHANDSLOT")), oil,
    })
    scene.buffed = weaponRow(world, "Poisons, stone and oil", -244,
        { seen.instant, stone, seen.deadly, oil }, { "28m", "15m", "4m", "9m" })
    local label = text(world, "GameFontNormal", "What you can pick")
    label:SetPoint("TOP", world, "TOP", 0, -337)
    for i, kind in ipairs(families) do
        local part = icon(world, seen[kind], 28)
        part:SetPoint("CENTER", world, "TOP", (i - (#families + 1) / 2) * 36, -386)
    end
    scene.warn = text(world, "GameFontHighlightSmall", "")
    scene.warn:SetPoint("TOP", world, "TOP", 0, -418)
    scene.warn:SetWidth(scene.width - 40)
end

function pictures.weapons.draw(scene, read)
    local size = read("size") or 36
    local small = math.floor(size * 0.75)
    for _, row in ipairs({ scene.bare, scene.buffed }) do
        row:SetSize(2 * (size + small) + 20, size)
        local x = 0
        for i, part in ipairs(row.icons) do
            local side = i % 2 == 1 and size or small
            part:SetSize(side, side)
            part:ClearAllPoints()
            part:SetPoint("LEFT", x, 0)
            x = x + side + (i == 2 and 12 or 4)
        end
    end
    local minutes = read("warnMinutes") or 0
    local sound = soundLabel(read("sound"))
    scene.warn:SetText(minutes == 0 and "Warnings off" or
        ("Warn %d min early%s"):format(minutes, sound and " - " .. sound or ""))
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

-- The box types as their items' icons, BOX_COLUMNS to a row, each row centred: a click queues new boxes of that type
-- for deletion or stops it, and a box dropped from the bags queues its type. A queued type shows in colour with a
-- check mark, the others grey. Returns the grid; grid.cells holds each type's cell by its option's key.
local BOX, BOX_STEP, BOX_COLUMNS = 40, 46, 7

local function boxGrid(scene, parent)
    local picture = scene:GetParent()
    local feature = scene.features.lockpick
    local types = {}
    for _, option in ipairs(feature.options) do
        if option.itemID then types[#types + 1] = option end
    end
    local grid = CreateFrame("Frame", nil, parent)
    grid:SetSize(BOX_COLUMNS * BOX_STEP - (BOX_STEP - BOX), math.ceil(#types / BOX_COLUMNS) * BOX_STEP - (BOX_STEP - BOX))
    grid.cells = {}
    -- An item on the cursor is a drop: a listed box queues its type and leaves the cursor, anything else stays there.
    local function drop()
        local kind, id = GetCursorInfo()
        if kind ~= "item" then return false end
        if platform.Secret.Is(id) then return true end
        for _, option in ipairs(types) do
            if option.itemID == id then
                ClearCursor()
                picture:SetOption(option.key, true)
            end
        end
        return true
    end
    local function tip(cell)
        GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
        GameTooltip:SetText(cell.option.label, 1, 1, 1)
        GameTooltip:AddLine(feature.db[cell.option.key] and "Queued for deletion. Click to keep."
            or "Click to queue for deletion.")
        GameTooltip:Show()
    end
    for i, option in ipairs(types) do
        local column, row = (i - 1) % BOX_COLUMNS, math.floor((i - 1) / BOX_COLUMNS)
        local inRow = math.min(BOX_COLUMNS, #types - row * BOX_COLUMNS)
        local cell = CreateFrame("Button", nil, grid)
        cell.option = option
        cell:SetSize(BOX, BOX)
        cell:SetPoint("TOPLEFT", (column + (BOX_COLUMNS - inRow) / 2) * BOX_STEP, -row * BOX_STEP)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetAllPoints()
        cell.icon:SetTexture(C_Item.GetItemIconByID(option.itemID) or "Interface\\Icons\\INV_Box_01")
        cell.check = cell:CreateTexture(nil, "OVERLAY")
        cell.check:SetAtlas("common-icon-checkmark")
        cell.check:SetSize(18, 18)
        cell.check:SetPoint("BOTTOMRIGHT", 3, -3)
        cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        cell:SetScript("OnClick", function(self)
            if not drop() then picture:SetOption(option.key, not feature.db[option.key]) end
            tip(self)
        end)
        cell:SetScript("OnReceiveDrag", drop)
        cell:SetScript("OnEnter", tip)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        grid.cells[option.key] = cell
    end
    return grid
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

    -- While queueing is on: the box types, then the Delete button they go to.
    local queue = CreateFrame("Frame", nil, world)
    scene.queue = queue
    queue:SetSize(460, 120)
    queue:SetPoint("BOTTOM", 0, 40)
    scene.boxes = boxGrid(scene, queue)
    scene.boxes:SetPoint("TOP", -80, 0)
    text(queue, "GameFontHighlightSmall", "Click or drop boxes to delete"):SetPoint("BOTTOM", -80, 0)
    lockpickAtlas(queue, "common-icon-forwardarrow", 16, 26, 122, 17)
    lockpickAtlas(queue, "common-icon-delete", 44, 44, 182, 17)
    text(queue, "GameFontNormal", "Delete queue"):SetPoint("BOTTOM", 182, 0)
end

function pictures.lockpick.draw(scene, read)
    local on = read("autoDelete")
    scene.panels:ClearAllPoints()
    scene.panels:SetPoint("CENTER", 0, on and 74 or 12)
    scene.queue:SetShown(on)
    for key, cell in pairs(scene.boxes.cells) do
        local queued = read(key) == true
        cell.icon:SetDesaturated(not queued)
        cell.icon:SetAlpha(queued and 1 or 0.4)
        cell.check:SetShown(queued)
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
