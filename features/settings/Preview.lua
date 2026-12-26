-- The stage of the settings window: one picture of every frame Ultimate Rogue UI draws, where it stands in the game, drawn from
-- what is saved. You stand in the middle with the column under your feet: health, energy and combo points, the timer
-- list, the Stealth frame right of the column's top and the weapon buttons under it.
-- Two enemies stand above with their nameplates: your target, in combat and stunned by you, and a beast a teammate
-- blinded. The bag bar and a trade slot stand bottom right, what Restock keeps left of them. The parts Ultimate Rogue UI draws are the theme's own widgets, so the
-- stage wears the theme in use; around them stand the game's frames from the game's own art. The resources and the
-- timer list each take their own width, centred on the column as in the game.
-- The window sends "UltimateRogueUI.SettingsPreview" (the page's picture frame, the lit features or nil) after every change,
-- and the stage is drawn again in that frame. The lit features are a set of feature ids: the section under the mouse,
-- else every feature on the tab. Their parts show in full with their short labels, every other feature's parts dimmed;
-- with nil, on General, every part shows in full and no label.
-- The stage knows the features only through the options they declare, read here by key. A key a feature does not
-- declare, or a select value the stage does not know, shows a note on the stage instead of an error, and the smoke
-- scenario that turns every value of every option fails on that note: a renamed option or a new value cannot slip by.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

-- The alpha of the parts of the features not lit.
local OTHER = 0.25
local ENEMY = { 0.85, 0.1, 0.1 }
local SWORDS = "Interface\\Icons\\Ability_DualWield"
-- Creature display IDs, as SetDisplayInfo takes them: it draws a creature the client has never seen, where SetCreature
-- draws nothing until the creature is in the client's cache (Leatrix_Plus.lua, its model viewer). Both from
-- Leatrix_Maps.lua's boss pins, whose seventh field is the display ID it gives SetPortraitTextureFromCreatureDisplayID:
-- Edwin VanCleef (creature 639) and Ghamoo-ra (creature 4887), a turtle, a beast Sap never works on.
local VAN_CLEEF, GHAMOORA = 2029, 5027

-- Where things stand, in the stage's pixels from its top left: both nameplates' health bars at PLATE_Y, the target's
-- centred at TARGET_X, the beast's at BEAST_X; a body's middle BODY under its plate's; you at YOU_X, your model's top at
-- YOU_Y.
local PLATE_Y, TARGET_X, BEAST_X, BODY, ENEMY_HEIGHT = -100, 420, 110, 100, 150
local YOU_X, YOU_Y, YOU_WIDTH, YOU_HEIGHT = 265, -150, 150, 170
local PLATE_WIDTH, HEALTH_HEIGHT, CAST_HEIGHT, GAP = 110, 12, 10, 2
-- The timer list's rows: 22 pixels tall at scale 1, with a gap of 2 below, as wide as the timers' width. The stage
-- shows at most ROWS of them.
local ROW, ROWS = 24, 6
-- How far under the part above it the timer list stands, as in the column.
local ROWS_GAP = 8
-- How far a timer row's icon reaches left of the row, as in the game: 22 pixels, its gap of 4 and the Blizzard frame.
local ICON_ROOM = 30
-- The room left of the column: Sap's label left of the list's icons, and as far out the combo points on their own.
local APART = 98
-- The most a part on the target's nameplate spans: from your model's right to the target's middle, twice.
local PLATE_ROOM = 2 * (TARGET_X - YOU_X - YOU_WIDTH / 2 - 4)
-- The weapon buttons right of the column, under the Stealth frame: the poison's and, smaller, the stone's or oil's.
local WEAPON, BUFF, WEAPONS_WIDTH, SIDE_GAP = 36, 27, 2 * (36 + 27) + 20, 8

local function spellIcon(spells)
    return C_Spell.GetSpellTexture(spells[1])
end

local soundLabel = platform.Sound.Label

local function text(parent, font, value)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetText(value)
    return label
end

-- A themed icon, shown.
local function icon(parent, texture, size)
    local indicator = ui.Indicator(parent, { icon = texture, size = size })
    indicator:SetActive(true)
    return indicator
end

local function atlas(parent, name, w, h)
    local art = parent:CreateTexture(nil, "ARTWORK")
    art:SetAtlas(name)
    art:SetSize(w, h)
    return art
end

-- The game's enemy nameplate: the name over the health bar, and the cast bar under it when cast is true.
local function newPlate(parent, name, cast)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(PLATE_WIDTH, HEALTH_HEIGHT)
    local back = plate:CreateTexture(nil, "BACKGROUND")
    back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
    back:SetAllPoints()
    local health = plate:CreateTexture(nil, "ARTWORK")
    health:SetAtlas("UI-HUD-CoolDownManager-Bar")
    health:SetVertexColor(unpack(ENEMY))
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

local function model(parent, w, h)
    local actor = CreateFrame("PlayerModel", nil, parent)
    actor:SetSize(w, h)
    actor:SetPortraitZoom(0)
    actor:SetCamDistanceScale(1)
    return actor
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

local Scene = {}

function Scene:Gap(what)
    self.gaps[#self.gaps + 1] = what
end

-- The entry of map for value, or nil with the gap noted under key; nil for no value.
function Scene:Pick(key, map, value)
    if value == nil then return nil end
    local entry = map[value]
    if entry == nil then self:Gap(key .. " = " .. tostring(value)) end
    return entry
end

-- Marks frame as a part of feature id: it shows in full while id is lit or nothing is, dimmed otherwise.
function Scene:Own(id, frame)
    self.parts[id] = self.parts[id] or {}
    table.insert(self.parts[id], frame)
    return frame
end

-- A short label of feature id, in parent or the world, shown only while id is lit.
function Scene:Note(id, value, parent)
    local label = text(parent or self.world, "GameFontHighlightSmall", value)
    self.labels[id] = self.labels[id] or {}
    table.insert(self.labels[id], label)
    return label
end

-- read(id, key): the saved value of an option, or of "enabled", of the feature id. A key the feature does not declare
-- reads nil and is noted; a feature that is not there reads nil, so none of its parts show.
local function reader(scene, features)
    return function(id, key)
        local feature = features[id]
        if not feature then return nil end
        local declared = key == "enabled"
        for _, option in ipairs(feature.options) do
            if option.key == key then declared = true end
        end
        if not declared then
            scene:Gap(id .. "." .. key)
            return nil
        end
        return feature.db[key]
    end
end

-- The parts, built once ------------------------------------------------------------------------------------------

local function buildEnemies(scene)
    local world = scene.world
    scene.plate = newPlate(world, "Edwin VanCleef", true)
    scene.plate:SetPoint("TOP", world, "TOPLEFT", TARGET_X, PLATE_Y)
    scene.enemy = model(world, 140, ENEMY_HEIGHT)
    scene.enemy:SetDisplayInfo(VAN_CLEEF)
    scene.beastPlate = newPlate(world, "Ghamoo-ra", false)
    scene.beastPlate:SetPoint("TOP", world, "TOPLEFT", BEAST_X, PLATE_Y)
    scene.beast = model(world, 120, 110)
    scene.beast:SetDisplayInfo(GHAMOORA)
    scene.beast:SetPoint("CENTER", scene.beastPlate, "CENTER", 0, -BODY)
end

-- Sap Helper: by your target, in one slot, Sap crossed out while he fights and Sap plain with a green edge while he
-- does not, as the Stealth frame's moments go; Sap crossed out by the beast, which Sap never takes.
local function buildHelper(scene)
    local world = scene.world
    scene.sapSlot = CreateFrame("Frame", nil, world)
    scene.fighting = scene:Own("combat-indicator", icon(scene.sapSlot, spellIcon(data.spells.sap), 16))
    scene.fighting:SetCrossed(true)
    scene.canSap = scene:Own("combat-indicator", icon(scene.sapSlot, spellIcon(data.spells.sap), 16))
    scene.canSap.edge = ui.IconEdge(scene.canSap)
    scene.canSap.edge:SetTone("good")
    scene.fighting:SetAllPoints(scene.sapSlot)
    scene.canSap:SetAllPoints(scene.sapSlot)
    scene.never = scene:Own("combat-indicator", icon(world, spellIcon(data.spells.sap), 16))
    scene.never:SetCrossed(true)
    scene.fighting.note = scene:Note("combat-indicator", "in combat")
    scene.canSap.note = scene:Note("combat-indicator", "can Sap")
    scene.never.note = scene:Note("combat-indicator", "never Sap")
end

-- Pick Pocket: Pick Pocket crossed out beside your target's health bar: you picked him before you opened on him.
local function buildPicked(scene)
    scene.picked = scene:Own("pick-pocket", icon(scene.world, spellIcon(data.spells.pickPocket), 16))
    scene.picked:SetCrossed(true)
    -- The label stands over the row, past the mark's own width: in a holder of its own, so it shows with the mark but
    -- is no part of it.
    scene.pickedLabel = CreateFrame("Frame", nil, scene.world)
    scene.picked.note = scene:Note("pick-pocket", "picked", scene.pickedLabel)
end

-- Crowd control on enemies: the icon big on the middle of a body, its time on it and the caster under it.
local CC_ICON = 56
local function ccIcon(scene, spell, time, caster)
    local cc = scene:Own("cc-portrait", icon(scene.world, spellIcon(spell), CC_ICON))
    -- Over the bodies: a model drawn at the same level covers the icon, as the 3D world never covers a nameplate.
    cc:SetFrameLevel(math.max(scene.enemy:GetFrameLevel(), scene.beast:GetFrameLevel()) + 10)
    text(cc, "NumberFontNormalLarge", time):SetPoint("CENTER")
    cc.caster = text(cc, "GameFontHighlightSmall", caster)
    cc.caster:SetWordWrap(false)
    cc.caster:SetWidth(CC_ICON)
    cc.caster:SetPoint("TOP", cc, "BOTTOM", 0, -6)
    return cc
end

-- Diminishing Returns: the categories you use, each icon edged in the tone of what the next one of them does, the
-- seconds to its reset on it and the level under it; the immune one crossed out.
local CELL, LABEL_HEIGHT, COLUMN = 22, 12, 28
local CELLS = {
    { spells = data.drCategories.stun, text = "50%", tone = "normal", time = "12" },
    { spells = data.drCategories.kidneyShot, text = "25%", tone = "warn", time = "7" },
    { spells = data.drCategories.incapacitate, text = "0%", tone = "bad", time = "15", immune = true },
}

local function buildDR(scene)
    scene.cells = scene:Own("dr", CreateFrame("Frame", nil, scene.world))
    scene.cells:SetSize(#CELLS * COLUMN, CELL + LABEL_HEIGHT)
    for i, spec in ipairs(CELLS) do
        local cell = icon(scene.cells, spellIcon(spec.spells), CELL)
        cell:SetPoint("TOP", scene.cells, "TOPLEFT", (i - 0.5) * COLUMN, 0)
        cell:SetCrossed(spec.immune == true)
        ui.IconEdge(cell):SetTone(spec.tone)
        local time = ui.Label(cell, {})
        time:SetPoint("CENTER")
        time:SetFrameLevel(cell:GetFrameLevel() + 7)
        time:SetText(spec.time)
        local label = ui.Label(scene.cells, {})
        label:SetPoint("CENTER", cell, "BOTTOM", 0, -LABEL_HEIGHT / 2)
        label:SetText(spec.text)
        label:SetTone(spec.tone)
    end
end

-- The timer list in the game's order: Sap's row first, then the trackers'.
local TIMERS = {
    { key = "rupture", spells = data.spells.rupture, time = "11", fill = 0.5 },
    { key = "garrote", spells = data.spells.garrote, time = "15", fill = 0.85 },
    { key = "deathMark", spells = data.spells.deathMark, time = "6", fill = 0.3 },
    { key = "sliceAndDice", spells = data.spells.sliceAndDice, time = "24", fill = 0.8 },
    { key = "exposeArmor", spells = data.spells.exposeArmor, time = "27", fill = 0.9 },
    { key = "adrenalineRush", spells = data.spells.adrenalineRush, time = "12", fill = 0.8 },
    { key = "bladeFlurry", spells = data.spells.bladeFlurry, time = "8", fill = 0.55 },
    { key = "ghostlyStrike", spells = data.spells.ghostlyStrike, time = "5", fill = 0.7 },
}

-- The caption feature id gives the option key, the key itself if it has none.
local function labelOf(features, id, key)
    for _, option in ipairs(features[id] and features[id].options or {}) do
        if option.key == key then return option.label end
    end
    return key
end

local function buildTimers(scene, features)
    local column = scene.column
    scene.rows = CreateFrame("Frame", nil, column)
    scene.sap = scene:Own("sap", ui.TimerRowSample(scene.rows, { kind = "sap", icon = spellIcon(data.spells.sap),
        name = "Defias Mystic", time = "31", fill = 0.7 }))
    scene.timers = {}
    for _, timer in ipairs(TIMERS) do
        scene.timers[timer.key] = scene:Own("trackers", ui.TimerRowSample(scene.rows, { kind = timer.key,
            icon = spellIcon(timer.spells), name = labelOf(features, "trackers", timer.key), time = timer.time,
            fill = timer.fill }))
    end
end

local function buildResources(scene)
    local column = scene.column
    scene.health = scene:Own("resources", ui.Bar(column, { kind = "health", text = true, flow = true }))
    scene.health:SetRange(0, 1)
    scene.bar = scene:Own("resources", ui.Bar(column, { kind = "energy", text = true, flow = true }))
    scene.bar:SetRange(0, 100)
    scene.pips = scene:Own("resources", ui.Pips(column, { count = 5 }))
    scene.platePips = scene:Own("resources", ui.Pips(column, { count = 5 }))
    -- A swing two thirds through, the Riposte cue as after a parry and the Kick cue as while the target casts.
    scene.swing = scene:Own("resources", ui.Bar(column, { kind = "duration" }))
    scene.swing:SetRange(0, 3)
    scene.swing:SetValue(2)
    scene.cue = scene:Own("resources", ui.Icon(column, { icon = spellIcon(data.spells.riposte) }))
    scene.kick = scene:Own("resources", ui.Icon(column, { icon = spellIcon(data.spells.kick) }))
end

-- Poisons & Buffs: the four buttons with a poison and a stone or oil on, the time left under each, and the charges.
-- A time or a charge count within the warning shows in the warn tone.
local function buildWeapons(scene)
    local group = scene:Own("weapons", CreateFrame("Frame", nil, scene.column))
    scene.weapons = group
    group:SetSize(WEAPONS_WIDTH, WEAPON + 18)
    local seen = {}
    for _, list in ipairs({ data.poisons, data.stones, data.oils }) do
        for _, item in ipairs(list) do
            if not seen[item.kind] and not item.manual then
                seen[item.kind] = C_Item.GetItemIconByID(item.itemID)
                    or (item.spellID and C_Spell.GetSpellTexture(item.spellID)) or SWORDS
            end
        end
    end
    -- What is on each button and how long it has left, in minutes.
    group.buttons = {}
    local x = 0
    for i, on in ipairs({ { seen.instant, 28, "96" }, { seen.sharpening, 15 }, { seen.deadly, 2, "240" },
        { seen.frost, 9 } }) do
        local side = i % 2 == 1 and WEAPON or BUFF
        local part = icon(group, on[1], side)
        part:SetPoint("TOPLEFT", x, 0)
        x = x + side + (i == 2 and 12 or 4)
        part.minutes = on[2]
        part.left = ui.Label(group, {})
        part.left:SetPoint("CENTER", part, "BOTTOM", 0, -9)
        part.left:SetText(on[2] .. "m")
        if on[3] then
            part.charges = tonumber(on[3])
            part.count = ui.Label(part.border, {})
            part.count:SetPoint("CENTER", part, "BOTTOMRIGHT", -11, 8)
            part.count:SetText(on[3])
        end
        group.buttons[i] = part
    end
    scene.apply = scene:Note("weapons", "click to apply", scene.column)
    scene.apply:SetPoint("TOPLEFT", group, "BOTTOMLEFT", 0, -4)
    scene.warn = scene:Note("weapons", "", scene.column)
    scene.warn:SetPoint("TOPLEFT", group, "BOTTOMLEFT", 0, -19)
end

-- Stealth: the frame at three moments, one at a time, in the theme's tones: in combat, with the seconds left to
-- leaving it frozen on Stealth and Vanish warn for a DoT; blocked or marked, Stealth bad; bleeding, Stealth bad and
-- Vanish warn, as Vanish hides the rogue only until the next tick. As in the game, Stealth and Vanish are one size in
-- one row from the left edge, and no debuff shows as an icon. With nothing in the way the frame shows nothing, so that
-- moment has no example.
local STEALTH_CHIP, STEALTH_GAP = 44, 8

local function buildStealth(scene)
    local spells = data.spells
    local frame = scene:Own("stealth-guard", CreateFrame("Frame", nil, scene.column))
    scene.stealth = frame
    -- The chips and the notes under them.
    frame:SetSize(WEAPONS_WIDTH, STEALTH_CHIP + 20)
    scene.moments = {}
    -- samples: { texture, tone, timer, key, note } each, left to right.
    local function moment(samples)
        local group = CreateFrame("Frame", nil, frame)
        group:SetAllPoints()
        for i, spec in ipairs(samples) do
            local sample = ui.SpellChip(group, spec[1], STEALTH_CHIP)
            sample:Display(spec[2])
            if spec[3] then text(sample.edge, "NumberFontNormal", spec[3]):SetPoint("CENTER") end
            sample:SetPoint("TOPLEFT", (i - 1) * (STEALTH_CHIP + STEALTH_GAP), 0)
            group[spec[4]] = sample
            local note = scene:Note("stealth-guard", spec[5], group)
            note:SetPoint("TOP", sample, "BOTTOM", 0, -6)
            note.moment = group
        end
        scene.moments[#scene.moments + 1] = group
        return group
    end
    local stealth = spellIcon(spells.stealth)
    scene.fight = moment({ { stealth, "bad", "4", "stealth", "back in" },
        { spellIcon(spells.vanish), "warn", nil, "vanish", "brief" } })
    moment({ { stealth, "bad", nil, "stealth", "blocked" } })
    moment({ { stealth, "bad", nil, "stealth", "bleed" }, { spellIcon(spells.vanish), "warn", nil, "vanish", "brief" } })
    scene.moment = 1
end

-- Lockpicking: a pick over the backpack, one beside the trade slot for items that are not traded, and, while new boxes
-- queue, the Delete button and the box types. The box types are their items' icons, BOX_COLUMNS to a row, each row
-- centred; a type chosen in the section's rows shows in colour with a check mark, the others grey. The rows choose, the
-- picture only shows. grid.cells holds each type's cell by its option's key.
local BOX, BOX_STEP, BOX_COLUMNS = 22, 26, 7
-- The queue's bottom and its height, from the stage's top.
local QUEUE_Y, QUEUE_HEIGHT = -606, 70

local function boxGrid(feature, parent)
    local types = {}
    for _, option in ipairs(feature and feature.options or {}) do
        if option.itemID then types[#types + 1] = option end
    end
    local grid = CreateFrame("Frame", nil, parent)
    grid:SetSize(BOX_COLUMNS * BOX_STEP - (BOX_STEP - BOX), math.ceil(#types / BOX_COLUMNS) * BOX_STEP - (BOX_STEP - BOX))
    grid.cells = {}
    for i, option in ipairs(types) do
        local column, row = (i - 1) % BOX_COLUMNS, math.floor((i - 1) / BOX_COLUMNS)
        local inRow = math.min(BOX_COLUMNS, #types - row * BOX_COLUMNS)
        local cell = CreateFrame("Frame", nil, grid)
        cell.option = option
        cell:SetSize(BOX, BOX)
        cell:SetPoint("TOPLEFT", (column + (BOX_COLUMNS - inRow) / 2) * BOX_STEP, -row * BOX_STEP)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetAllPoints()
        cell.icon:SetTexture(C_Item.GetItemIconByID(option.itemID) or "Interface\\Icons\\INV_Box_01")
        cell.check = cell:CreateTexture(nil, "OVERLAY")
        cell.check:SetAtlas("common-icon-checkmark")
        cell.check:SetSize(14, 14)
        cell.check:SetPoint("BOTTOMRIGHT", 3, -3)
        grid.cells[option.key] = cell
    end
    return grid
end

-- Bottom right: the trade slot with its pick over it, the backpack with its pick over it. Bottom left, while boxes
-- queue, the box types and the Delete button.
local function buildBags(scene, features)
    local world = scene.world
    local pick = spellIcon(data.spells.pickLock)
    scene.bag = atlas(world, "bag-main", 44, 44)
    scene.bag:SetPoint("BOTTOMRIGHT", world, "TOPLEFT", 600, -640)
    scene.bagPick = scene:Own("lockpick", icon(world, pick, 32))
    scene.bagPick:SetPoint("BOTTOM", scene.bag, "TOP", 0, 6)
    scene.slot = world:CreateTexture(nil, "ARTWORK")
    scene.slot:SetTexture("Interface\\Buttons\\UI-EmptySlot")
    scene.slot:SetSize(44, 44)
    scene.slot:SetPoint("RIGHT", scene.bag, "LEFT", -12, 0)
    scene.box = icon(world, C_Item.GetItemIconByID(16885) or "Interface\\Icons\\INV_Box_01", 28)
    scene.box:SetPoint("CENTER", scene.slot, "CENTER")
    scene.tradePick = scene:Own("lockpick", icon(world, pick, 32))
    scene.tradePick:SetPoint("BOTTOM", scene.slot, "TOP", 0, 6)
    scene:Note("lockpick", "in trades"):SetPoint("BOTTOM", scene.tradePick, "TOP", 0, 4)
    -- While boxes queue: the box types, then the Delete button they go to.
    scene.queue = scene:Own("lockpick", CreateFrame("Frame", nil, world))
    scene.queue:SetSize(BOX_COLUMNS * BOX_STEP - (BOX_STEP - BOX), QUEUE_HEIGHT)
    scene.queue:SetPoint("BOTTOMLEFT", world, "TOPLEFT", 8, QUEUE_Y)
    scene.boxes = boxGrid(features.lockpick, scene.queue)
    scene.boxes:SetPoint("BOTTOMLEFT")
    scene.delete = atlas(scene.queue, "common-icon-delete", 18, 18)
    scene.delete:SetPoint("TOPRIGHT")
    scene:Note("lockpick", "to delete", scene.queue):SetPoint("TOPLEFT", 0, -2)
end

-- Restock: what it keeps, each item's icon with its count, in a row left of the trade slot; the gold limit in its note.
local STOCK, STOCK_STEP = 18, 21
local function buildRestock(scene, features)
    local group = scene:Own("restock", CreateFrame("Frame", nil, scene.world))
    scene.restock = group
    group:SetPoint("BOTTOMRIGHT", scene.slot, "BOTTOMLEFT", -16, 0)
    group.cells = {}
    for _, option in ipairs(features.restock and features.restock.options or {}) do
        if option.itemID then
            local cell = icon(group, C_Item.GetItemIconByID(option.itemID) or 134400, STOCK)
            cell.key = option.key
            cell.count = text(cell, "NumberFontNormalSmall", "")
            cell.count:SetPoint("BOTTOMRIGHT", 2, -2)
            group.cells[#group.cells + 1] = cell
        end
    end
    scene.stockNote = scene:Note("restock", "", group)
    scene.stockNote:SetPoint("BOTTOMRIGHT", group, "TOPRIGHT", 0, 4)
end

-- General: whether the theme animates and whether the frames are locked, top right.
local function buildGeneral(scene)
    scene.motion = text(scene.world, "GameFontNormalSmall", "")
    scene.motion:SetPoint("TOPRIGHT", -10, -10)
    scene.lock = text(scene.world, "GameFontNormalSmall", "")
    scene.lock:SetPoint("TOPRIGHT", -10, -26)
end

-- The stage's frame: the parts in a world of the game's pixels, and two lines at the bottom, one that says the lit
-- feature is off and one that names what the stage does not know.
local function newScene(panel, features)
    local scene = Mixin(CreateFrame("Frame", nil, panel), Scene)
    scene:SetAllPoints()
    scene:SetClipsChildren(true)
    scene.width, scene.height = panel:GetSize()
    scene.parts, scene.labels, scene.gaps = {}, {}, {}
    scene.world = CreateFrame("Frame", nil, scene)
    scene.world:SetPoint("TOPLEFT")
    scene.world:SetSize(scene.width, scene.height)
    local world = scene.world
    buildEnemies(scene)
    scene.you = model(world, YOU_WIDTH, YOU_HEIGHT)
    scene.you:SetUnit("player")
    scene.you:SetPoint("TOP", world, "TOPLEFT", YOU_X, YOU_Y)
    -- The column under your feet: its own scale, the screen's, as small as it must be to stay on the stage.
    scene.column = CreateFrame("Frame", nil, world)
    buildResources(scene)
    buildTimers(scene, features)
    buildWeapons(scene)
    buildStealth(scene)
    buildHelper(scene)
    buildPicked(scene)
    scene.cc = ccIcon(scene, data.spells.cheapShot, "3.2", UnitName("player") or "You")
    scene.beastCc = ccIcon(scene, data.spells.blind, "7.5", "Vale")
    buildDR(scene)
    buildBags(scene, features)
    buildRestock(scene, features)
    buildGeneral(scene)
    scene.off = text(scene, "GameFontRedSmall", "Turned off: none of this shows in the game.")
    scene.off:SetPoint("BOTTOMLEFT", 10, 26)
    scene.missing = text(scene, "GameFontRedSmall", "")
    scene.missing:SetPoint("BOTTOMLEFT", 10, 10)
    -- While the stage shows, the combo points and the energy change every second, as in a fight, and the Stealth frame
    -- goes from one moment to the next every three.
    local points, since, moment = 3, 0, 0
    scene.pips:SetValue(points, true)
    scene.platePips:SetValue(points, true)
    scene.bar:SetValue(60)
    scene:SetScript("OnUpdate", function(_, elapsed)
        since, moment = since + elapsed, moment + elapsed
        if since >= 1 then
            since = 0
            points = points % 5 + 1
            scene.pips:SetValue(points)
            scene.platePips:SetValue(points)
            scene.bar:SetValue(points * 20)
        end
        if moment >= 3 then
            moment = 0
            scene:ShowMoment(scene.moment % #scene.moments + 1)
        end
    end)
    return scene
end

function Scene:ShowMoment(i)
    self.moment = i
    for n, group in ipairs(self.moments) do group:SetShown(n == i) end
    local fight, lit = self.moments[i] == self.fight, self.lit ~= nil and self.lit["combat-indicator"] == true
    self.fighting:SetShown(fight)
    self.canSap:SetShown(not fight)
    self.fighting.note:SetShown(lit and fight)
    self.canSap.note:SetShown(lit and not fight)
    for _, note in ipairs(self.labels["stealth-guard"]) do
        note:SetShown(self.lit ~= nil and self.lit["stealth-guard"] == true and note.moment == self.moments[i])
    end
end

-- The parts, placed from the saved settings ----------------------------------------------------------------------

local _, _, _, WIDTH = ui.anchors.Column.Widths()

-- The column's width on the stage: its widest middle part's, the resources' or the timer list's, as in the game.
local function columnWidth(read)
    return math.max(read("resources", "width") or WIDTH, read("trackers", "width") or WIDTH)
end

local HEALTH = { screen = true, hidden = false }
local ENERGY = { screen = "screen", plate = "plate", hidden = "hidden" }
local COMBO = { ["with-energy"] = "above", ["below-energy"] = "below", separate = "apart", hidden = "hidden" }
local PLATE_COMBO = { none = "none", above = "top", below = "bottom" }
local COST_MARKS = { 25, 35, 40, 60 }
-- The cost the energy lights at: the stage's sample costs, not the player's; any other ability lights at READY_ANY.
local READY = { sinisterStrike = 40, backstab = 60, eviscerate = 35, sliceAndDice = 25 }
local READY_ANY = 40
-- Health on the stage: most of it, or with the pulse on a little under where it pulses.
local HEALTHY, SWING_HEIGHT = 0.83, 8
-- Health, energy and combo points under you, or under or over the target's nameplate. Returns the last part under
-- you, for the timer list to hang under, and the height of what hangs under the target's cast bar.
local function placeResources(scene, read)
    local on = read("resources", "enabled") == true
    local hp = scene:Pick("health", HEALTH, read("resources", "health"))
    local energy = scene:Pick("energy", ENERGY, read("resources", "energy"))
    local combo = scene:Pick("combo", COMBO, read("resources", "combo"))
    local onPlate = scene:Pick("comboPlate", PLATE_COMBO, read("resources", "comboPlate"))
    local width = read("resources", "width") or WIDTH
    local bar, health, pips, swing, cue, kick = scene.bar, scene.health, scene.pips, scene.swing, scene.cue, scene.kick
    local platePips = scene.platePips
    health:SetSize(width, math.max(read("resources", "healthHeight") or 22, read("resources", "healthText") and 14 or 0))
    health:SetTextShown(read("resources", "healthText") == true)
    health:SetShown(on and hp == true)
    local low = (read("resources", "lowHealth") or 0) / 100
    local share = low > 0 and math.max(0.05, low - 0.1) or HEALTHY
    health:SetShare(function(curve) return curve:Evaluate(share) end)
    health:SetLow(low > 0 and low or nil)
    health:SetValue(share)
    bar:SetSize(width, math.max(read("resources", "height") or 22, read("resources", "text") and 14 or 0))
    bar:SetTextShown(read("resources", "text") == true)
    bar:SetMarks(read("resources", "costMarks") and COST_MARKS or {})
    local ready = read("resources", "readyGlow")
    bar:SetReady(ready ~= "off" and (READY[ready] or READY_ANY) or nil)
    bar:SetShown(on and energy ~= nil and energy ~= "hidden")
    swing:SetSize(width, SWING_HEIGHT)
    swing:SetShown(on and read("resources", "swing") == true)
    -- The cues left of the bars, placed as in the game (Column.Cue): Riposte's next to the bars, Kick's left of it or in
    -- its place. cues is how far they reach.
    local host = bar:IsShown() and bar or health:IsShown() and health or nil
    cue:SetShown(host ~= nil and read("resources", "riposte") == true)
    kick:SetShown(host ~= nil and read("resources", "kick") == true)
    local cues, tight = 0, host == bar and energy == "plate"
    if host then
        local above = host == bar and not tight and health:IsShown() and health:GetHeight() or 0
        for icon, n in pairs({ [cue] = 1, [kick] = cue:IsShown() and 2 or 1 }) do
            local side, x, y = ui.anchors.Column.Cue(n, host:GetHeight(), above, GAP, tight)
            icon:SetSize(side, side)
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT", host, "LEFT", x, y)
            if icon:IsShown() then cues = math.max(cues, side - x) end
        end
    end
    for _, row in ipairs({ pips, platePips }) do
        row:SetPipSize(read("resources", "comboSize") or 22, width)
        row:SetEffect(read("resources", "comboEffect") or "theme")
        row:SetFullGlow(read("resources", "comboFullGlow") == true)
    end
    pips:SetShown(on and combo ~= nil and combo ~= "hidden")
    platePips:SetShown(on and onPlate ~= nil and onPlate ~= "none")

    local e = energy ~= "hidden" and read("resources", "energyOffset") or STILL
    local c = read("resources", "comboOffset") or STILL
    -- A part on the target's nameplate takes a scale of its own, as small as it must be to stay between you and the
    -- stage's edge; offsets and gaps scale with it.
    local plateScale = math.min(scene.columnScale, PLATE_ROOM / (width + (tight and 2 * cues or 0)))
    local screen, plate, moved = {}, {}, {}
    local group = energy == "plate" and plate or screen
    moved[health] = energy == "screen" and e or STILL
    moved[bar] = e
    -- The points' offset moves only their row on the plate; the points the energy holds go with the energy.
    moved[platePips] = c
    if onPlate == "bottom" then
        plate[1] = platePips
        if energy == "plate" then moved[bar] = { x = e.x, y = e.y + c.y } end
    elseif onPlate == "top" then
        platePips:ClearAllPoints()
        platePips:SetPoint("BOTTOM", scene.plate, "TOP", c.x, c.y + 24 / plateScale)
    end
    moved[pips] = moved[bar]
    if combo == "above" then
        -- Under the plate's own row of points, which stands first under the cast bar.
        group[#group + 1] = pips
    elseif combo == "apart" then
        -- Beside the energy, which stands under the health.
        local drop = hp and energy == "screen" and health:GetHeight() + GAP or 0
        pips:ClearAllPoints()
        pips:SetPoint("TOPRIGHT", scene.column, "TOP", -width / 2 - APART, -drop)
    end
    if energy == "screen" or energy == "plate" then group[#group + 1] = bar end
    if combo == "below" then group[#group + 1] = pips end
    -- Health on top of the screen stack, under the combo points that stand above the bars, as in the game.
    if hp then table.insert(screen, combo == "above" and group == screen and 2 or 1, health) end
    screen[#screen + 1] = swing
    for _, item in ipairs({ health, bar, pips, swing }) do item:SetScale(1) end
    for _, item in ipairs(plate) do item:SetScale(plateScale / scene.columnScale) end
    platePips:SetScale(plateScale / scene.columnScale)
    -- The cues take their bar's scale, on the plate too, so they keep to the bar's band.
    if host then
        cue:SetScale(host:GetScale())
        kick:SetScale(host:GetScale())
    end
    local shown, under = {}, 0
    for _, item in ipairs(screen) do if item:IsShown() then shown[#shown + 1] = item end end
    local last = stack(shown, scene.column, 0, moved)
    shown = {}
    for _, item in ipairs(plate) do
        if item:IsShown() then
            shown[#shown + 1] = item
            under = under + (GAP + item:GetHeight()) * plateScale
        end
    end
    stack(shown, scene.plate.cast, GAP, moved)
    return last, under
end

-- The rows the stage shows, in the timer list's order and at most ROWS of them: Sap's named row while Sap is on, then
-- each tracker on while the trackers are on.
local function timerRows(scene, read)
    local shown = {}
    local most = ROWS
    if read("trackers", "icons") then most = math.floor((read("trackers", "width") or WIDTH) / ui.TIMER_CELL) end
    if read("sap", "enabled") == true then shown[1] = scene.sap end
    for _, timer in ipairs(TIMERS) do
        local on = read("trackers", "enabled") == true and read("trackers", timer.key) == true
        if on and #shown < most then shown[#shown + 1] = scene.timers[timer.key] end
    end
    return shown
end

local function placeTimers(scene, read, above)
    local width = read("trackers", "width") or WIDTH
    scene.sap:SetColor(read("sap", "color"))
    local icons = read("trackers", "icons") == true
    scene.sap:SetShape(icons, width)
    scene.sap:Hide()
    for _, timer in ipairs(TIMERS) do
        local row = scene.timers[timer.key]
        row:SetColor(read("trackers", timer.key .. "Color"))
        row:SetShape(icons, width)
        row:Hide()
    end
    local shown = timerRows(scene, read)
    for i, row in ipairs(shown) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", icons and (i - 1) * ui.TIMER_CELL or 0, icons and 0 or -(i - 1) * ROW)
        row:Show()
    end
    scene.rows:SetSize(width, icons and ui.TIMER_CELL or math.max(1, #shown) * ROW)
    scene.rows:ClearAllPoints()
    scene.rows:SetPoint("TOP", above, above == scene.column and "TOP" or "BOTTOM", 0, -ROWS_GAP)
end

-- The column's scale: the screen's, as small as it must be for the column and what stands beside it to stay inside the
-- stage, left of the target and above the bags and the note that says a feature is off, and above the box queue while
-- it shows: the timer rows' icons reach over its right end, their frames a little under the rows.
local function columnScale(scene, read)
    local width, bars = columnWidth(read), read("resources", "width") or WIDTH
    local rows = #timerRows(scene, read)
    local side = read("resources", "comboSize") or 22
    local apart = read("resources", "combo") == "separate"
    local left = math.max(width / 2 + ICON_ROOM + APART, bars / 2 + APART + (apart and bars + side or 0))
    local right = width / 2 + SIDE_GAP + WEAPONS_WIDTH
    -- What hangs under you: the parts of Resources there and the timer list under them.
    local tall = ROWS_GAP + (read("trackers", "icons") and ui.TIMER_CELL or math.max(rows, 1) * ROW)
    local under = { health = read("resources", "health") == "screen", energy = read("resources", "energy") == "screen",
        combo = read("resources", "combo") == "with-energy" or read("resources", "combo") == "below-energy" }
    if under.health then tall = tall + GAP + math.max(read("resources", "healthHeight") or 22, 14) end
    if under.energy then tall = tall + GAP + math.max(read("resources", "height") or 22, 14) end
    if under.combo and under.energy then tall = tall + GAP + side end
    if read("resources", "swing") then tall = tall + GAP + SWING_HEIGHT end
    local room = scene.height + YOU_Y - YOU_HEIGHT - 44
    if read("lockpick", "enabled") == true and read("lockpick", "autoDelete") == true then
        room = math.min(room, -QUEUE_Y - QUEUE_HEIGHT + YOU_Y - YOU_HEIGHT - 8)
    end
    return math.min(ui.anchors.Scale(), (YOU_X - 8) / left, (scene.width - 8 - YOU_X) / right, room / tall)
end

-- The row of marks beside a plate: the marks' point, the plate's point, the direction the row grows in, and how far the
-- first mark stands off the plate, on top clear of the name; each next mark stands MARK_GAP past the one before it, so
-- the borders, 3 pixels out of each icon in the Blizzard theme, stay apart.
local SIDES = {
    LEFT = { "RIGHT", "LEFT", -1, 0, 4 },
    RIGHT = { "LEFT", "RIGHT", 1, 0, 4 },
    TOP = { "BOTTOM", "TOP", 0, 1, 22 },
}
local MARK_GAP = 6

-- Puts the shown marks, in order, in the row on side beside plate, as the game does.
local function row(plate, side, marks)
    local before
    for _, mark in ipairs(marks) do
        if mark:IsShown() then
            local gap = before and MARK_GAP or side[5]
            mark:ClearAllPoints()
            mark:SetPoint(side[1], before or plate, side[2], side[3] * gap, side[4] * gap)
            before = mark
        end
    end
end

-- Sap Helper's marks and Pick Pocket's beside the plates, on Sap Helper's side, or on the left while Sap Helper is off:
-- Pick Pocket next to the target's bar and Sap Helper's slot past it, Sap crossed out by the beast's. Beside the bars
-- Sap Helper's labels stand over the names and "picked" over the row, flush with its mark's edge by the plate so it
-- stays off the plate; on top, where the row climbs, each label beside its mark.
local function placeMarks(scene, read)
    local on = read("combat-indicator", "enabled") == true
    local side = scene:Pick("side", SIDES, read("combat-indicator", "side"))
    local size, own = read("combat-indicator", "size") or 16, read("pick-pocket", "size") or 16
    local picked = scene.picked
    picked:SetShown(read("pick-pocket", "enabled") == true)
    picked:SetSize(own, own)
    scene.pickedLabel:SetShown(picked:IsShown())
    for _, mark in ipairs({ scene.sapSlot, scene.never }) do
        mark:SetShown(on and side ~= nil)
        mark:SetSize(size, size)
    end
    scene.fighting:SetSize(size, size)
    scene.canSap:SetSize(size, size)
    local where = on and side or SIDES.LEFT
    scene.markSide = where
    row(scene.plate, where, { picked, scene.sapSlot })
    row(scene.beastPlate, where, { scene.never })
    local plates = { [scene.fighting] = scene.plate, [scene.canSap] = scene.plate, [scene.never] = scene.beastPlate }
    for mark, plate in pairs(plates) do
        mark.note:ClearAllPoints()
        if where == SIDES.TOP then
            mark.note:SetPoint("LEFT", mark, "RIGHT", 4, 0)
        else
            mark.note:SetPoint("BOTTOM", plate, "TOP", 0, 18)
        end
    end
end

-- "picked" over the row, over whatever stands past its mark: call it after placeDR.
local function placePicked(scene)
    local picked, tallest = scene.picked, scene.picked:GetHeight()
    picked.note:ClearAllPoints()
    if scene.markSide == SIDES.TOP then
        picked.note:SetPoint("LEFT", picked, "RIGHT", 4, 0)
        return
    end
    for _, mark in ipairs({ scene.sapSlot, scene.cells }) do
        if mark:IsShown() and (mark ~= scene.cells or scene.cells.beside == picked) then
            tallest = math.max(tallest, mark:GetHeight())
        end
    end
    local edge = scene.markSide[1] == "RIGHT" and "RIGHT" or "LEFT"
    picked.note:SetPoint("BOTTOM" .. edge, picked, "TOP" .. edge, 0, 4 + (tallest - picked:GetHeight()) / 2)
end

-- The target's body under its plate, lower while parts of Resources hang under the cast bar; the beast's too while
-- they would reach it. The icon in the middle of each body, moved by the offset as far as the body allows.
local function placeCC(scene, read, under)
    local on = read("cc-portrait", "enabled") == true
    local offset, size = read("cc-portrait", "offset") or STILL, read("cc-portrait", "size") or CC_ICON
    local drop = under > 0 and under + 2 or 0
    -- The body shrinks from its top down to 70 pixels, then stands lower by what is left.
    local lower = math.max(0, drop - (ENEMY_HEIGHT - 70))
    scene.enemy:ClearAllPoints()
    scene.enemy:SetHeight(math.max(70, ENEMY_HEIGHT - drop))
    scene.enemy:SetPoint("BOTTOM", scene.plate, "CENTER", 0, -BODY - ENEMY_HEIGHT / 2 - lower)
    scene.beastCc.caster:SetText(read("cc-portrait", "onlyMine") and scene.cc.caster:GetText() or "Vale")
    local x = math.max(-60, math.min(60, offset.x))
    local y = math.max(-40, math.min(30, offset.y))
    local caster = read("cc-portrait", "caster") == true
    for cc, body in pairs({ [scene.cc] = scene.enemy, [scene.beastCc] = scene.beast }) do
        local scale = size / CC_ICON
        cc:SetScale(scale)
        cc:ClearAllPoints()
        cc:SetPoint("CENTER", body, "CENTER", x / scale, y / scale)
        cc.caster:SetShown(caster)
    end
    scene.cc:SetShown(on)
    scene.beastCc:SetShown(on and read("cc-portrait", "everyPlate") == true)
end

local DR_PLACES = { plates = true, nameplate = true, screen = true }
-- On a plate the cells stand left of the target's plate, as in the game: past Pick Pocket's mark and before Sap Helper's
-- slot when those stand on the left, alone next to the plate when they stand elsewhere. Call it after
-- placeMarks.
local function placeDR(scene, read)
    local anchor = read("dr", "anchor")
    local cells = scene.cells
    cells:ClearAllPoints()
    cells.beside = nil
    cells:SetShown(read("dr", "enabled") == true and scene:Pick("anchor", DR_PLACES, anchor) == true)
    if not cells:IsShown() then return end
    if anchor == "screen" then
        cells:SetPoint("TOP", scene.world, "TOPLEFT", YOU_X, -10)
        return
    end
    local left = scene.markSide == SIDES.LEFT
    row(scene.plate, SIDES.LEFT, left and { scene.picked, cells, scene.sapSlot } or { cells })
    cells.beside = left and scene.picked or nil
end

-- The Stealth frame right of the column's top, the weapon buttons under it. A button whose time is within the
-- warning shows it in the warn tone.
local function placeWeaponsAndStealth(scene, read)
    local width = columnWidth(read)
    scene.stealth:ClearAllPoints()
    scene.stealth:SetPoint("TOPLEFT", scene.column, "TOP", width / 2 + SIDE_GAP, 0)
    scene.stealth:SetShown(read("stealth-guard", "enabled") == true)
    -- Only the sounds are options, and they draw nothing.
    read("stealth-guard", "sound")
    read("stealth-guard", "revealSound")
    scene.weapons:ClearAllPoints()
    scene.weapons:SetPoint("TOPLEFT", scene.stealth, "BOTTOMLEFT", 0, -SIDE_GAP)
    scene.weapons:SetShown(read("weapons", "enabled") == true)
    local minutes, charges = read("weapons", "warnMinutes") or 0, read("weapons", "warnCharges") or 0
    for _, part in ipairs(scene.weapons.buttons) do
        part.left:SetTone(part.minutes <= minutes and "warn" or "normal")
        if part.count then part.count:SetTone(part.charges <= charges and "warn" or "normal") end
    end
    local sound = soundLabel(read("weapons", "sound"))
    local when = {}
    if minutes > 0 then when[#when + 1] = minutes .. "m" end
    if charges > 0 then when[#when + 1] = charges .. " charges" end
    scene.warn:SetText(#when == 0 and "no warning"
        or ("warns at %s%s"):format(table.concat(when, " or "), sound and ", " .. sound or ""))
end

local function placeLockpick(scene, read)
    local on = read("lockpick", "enabled") == true
    scene.bagPick:SetShown(on)
    scene.tradePick:SetShown(on)
    scene.queue:SetShown(on and read("lockpick", "autoDelete") == true)
    for key, cell in pairs(scene.boxes.cells) do
        local queued = read("lockpick", key) == true
        cell.icon:SetDesaturated(not queued)
        cell.icon:SetAlpha(queued and 1 or 0.4)
        cell.check:SetShown(queued)
    end
end

-- Only the counts above 0 show, right-aligned to the trade slot.
local function placeRestock(scene, read)
    local on = read("restock", "enabled") == true
    local shown = {}
    for _, cell in ipairs(scene.restock.cells) do
        local count = read("restock", cell.key) or 0
        cell:SetShown(on and count > 0)
        if on and count > 0 then
            cell.count:SetText(count)
            shown[#shown + 1] = cell
        end
    end
    for i, cell in ipairs(shown) do
        cell:ClearAllPoints()
        cell:SetPoint("BOTTOMLEFT", (i - 1) * STOCK_STEP, 0)
    end
    scene.restock:SetSize(math.max(1, #shown * STOCK_STEP - (STOCK_STEP - STOCK)), STOCK)
    scene.stockNote:SetText(("bought at vendors, up to %dg"):format(read("restock", "goldLimit") or 0))
end

-- The lit features' parts in full, the rest dimmed; the lit features' labels; on General, every part in full and the
-- theme's two states instead of labels.
local function light(scene, lit)
    for id, frames in pairs(scene.parts) do
        for _, frame in ipairs(frames) do frame:SetAlpha((lit == nil or lit[id]) and 1 or OTHER) end
    end
    for id, labels in pairs(scene.labels) do
        for _, label in ipairs(labels) do label:SetShown(lit ~= nil and lit[id] == true) end
    end
    scene.motion:SetShown(lit == nil)
    scene.lock:SetShown(lit == nil)
    scene.motion:SetText(ui.Theme.Animated() and "Animation on" or "Animation off")
    scene.lock:SetText(ui.anchors.IsLocked() and "Frames locked" or "Frames unlocked: drag them")
end

local function draw(scene, read, lit)
    scene.lit = lit
    scene.columnScale = columnScale(scene, read)
    scene.column:SetScale(scene.columnScale)
    scene.column:SetSize(columnWidth(read), 1)
    scene.column:ClearAllPoints()
    scene.column:SetPoint("TOP", scene.you, "BOTTOM", 0, -4 / scene.columnScale)
    local last, under = placeResources(scene, read)
    placeTimers(scene, read, last)
    placeMarks(scene, read)
    placeDR(scene, read)
    placeCC(scene, read, under)
    placePicked(scene)
    placeWeaponsAndStealth(scene, read)
    placeLockpick(scene, read)
    placeRestock(scene, read)
    light(scene, lit)
    scene:ShowMoment(scene.moment)
end

local scene

-- Whether every lit feature is off: then nothing lit shows in the game.
local function allOff(features, lit)
    if lit == nil then return false end
    for id in pairs(lit) do
        if features[id] and features[id].db.enabled then return false end
    end
    return true
end

-- The stage is drawn in the window's picture frame, and the lit features' parts show in full. It says they are off
-- while every one of them is.
EventRegistry:RegisterCallback("UltimateRogueUI.SettingsPreview", function(_, panel, lit)
    local features = {}
    for _, entry in ipairs(platform.Features()) do features[entry.id] = entry end
    scene = scene or newScene(panel, features)
    scene.gaps = {}
    local read = reader(scene, features)
    draw(scene, read, lit)
    scene.off:SetShown(allOff(features, lit))
    scene.missing:SetText(#scene.gaps > 0 and "No picture for: " .. table.concat(scene.gaps, ", ") or "")
end)
