-- The settings window: a list of tabs on the left, General first and then one tab per place on the screen, with the
-- reset of everything under them, and the chosen tab's page on the right. A page is a column of sections, one per
-- feature on the tab, in load order, every one open: each with its icon, its title, its own "Enabled", its own reset at
-- the head's right and the sentence of why the feature exists, then its option rows. Beside the column stands the
-- stage, one picture of every frame Ultimate Rogue UI draws, which Preview.lua lights for the section under the mouse, else for
-- every feature on the tab. An option with a shown condition shows only while its feature's settings meet it, and the
-- rows close up around it. General holds what belongs to Ultimate Rogue UI rather than to a feature: the theme, its animation,
-- moving the frames and the scale of every frame on the screen. The timer list's default sound heads the Timers tab.
-- It opens on the EventRegistry event "UltimateRogueUI.OpenSettings", which /uri, the game's AddOns page and the compartment
-- send. After every change it sends "UltimateRogueUI.SettingsPreview" with the page's picture frame and the lit features, a set
-- of feature ids, nil on General for every one.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local NAME = "UltimateRogueUISettingsFrame"
local RESET_ALL = "ULTIMATEROGUEUI_RESET_ALL"
local GENERAL = "general"
-- The window fits a 1366x768 screen at the default UI scale with room to spare; on a smaller screen, or at a bigger
-- UI scale, it shrinks to fit (open).
local WIDTH, HEIGHT, SCREEN_MARGIN = 1240, 720, 20
-- The tab list, left of the pages and below the portrait.
local LIST_X, LIST_TOP, LIST_WIDTH, TAB_HEIGHT, TAB_GAP = 10, -66, 180, 26, 8
-- The page area is the window's inset, moved right of the list: PAGE_WIDTH by PAGE_HEIGHT.
local PAGE_X, PAGE_TOP, PAGE_BOTTOM = LIST_X + LIST_WIDTH + 6, -28, 26
local PAGE_WIDTH, PAGE_HEIGHT = WIDTH - PAGE_X - 6, HEIGHT + PAGE_TOP - PAGE_BOTTOM
-- On a page: the column of sections from OPTIONS_X, OPTIONS_WIDTH wide, and the stage right of it, MARGIN in from
-- the page's edges.
local MARGIN, OPTIONS_X, OPTIONS_WIDTH = 8, 6, 400
local PICTURE_X = OPTIONS_X + OPTIONS_WIDTH + 14
local PICTURE_WIDTH, PICTURE_HEIGHT = PAGE_WIDTH - PICTURE_X - MARGIN, PAGE_HEIGHT - 2 * MARGIN
-- A section's head: the icon and the title on its first line, LINE tall, the sentence of why under them; HEAD in all.
-- Its reset, RESET square, at the first line's right. SECTION_GAP between sections, a faint rule across its middle.
local ICON, LINE, HEAD, RESET, SECTION_GAP = 24, 30, 66, 22, 20
-- What the button in General that moves the frames says, while they are locked and while they move.
local MOVE, LOCK = "Move frames", "Lock frames"
-- An option row: its caption from LABEL_X, its control from CONTROL_X.
local LABEL_X, CONTROL_X, ROW = 12, 190, 30
-- A feature's status line: two lines of text, and its button at the right, STATUS_BUTTON wide.
local STATUS_ROW, STATUS_BUTTON = 36, 90

-- The sounds to pick from after the choices in first, read when the menu opens, so a sound another addon shares late
-- shows up: the presets, then the sounds of other addons in a submenu per source.
local NO_SOUND = { value = false, label = "No sound" }
local function sounds(first)
    return function()
        local list = {}
        for i, choice in ipairs(first) do list[i] = choice end
        for _, sound in ipairs(platform.Sound.List()) do
            list[#list + 1] = { value = sound.id, label = sound.label, group = sound.source }
        end
        return list
    end
end
local SOUNDS = sounds({ NO_SOUND })
local SHARED_SOUNDS = "From other addons"

local GENERAL_TAB = {
    id = GENERAL,
    title = "General",
    icon = { file = "Interface\\Icons\\Ability_Stealth" },
    description = "What every Ultimate Rogue UI frame shares, so one change restyles all of them at once.",
}
-- General's sentence on a character Ultimate Rogue UI starts nothing for.
local NOT_RUNNING = "Ultimate Rogue UI is for rogues, so it shows nothing on this character. These settings are shared."

-- The places on the screen, in the list's order: a feature names one as its tab. A feature that names none has a tab
-- of its own after them.
local PLACES = {
    { id = "resources", title = "Resources", icon = { atlas = "uf-roguecp-icon-red" } },
    -- list: the timer list whose default sound heads the tab's first section; trackers and Sap both put rows in it.
    { id = "timers", title = "Timers", icon = { spell = data.spells.sliceAndDice[1] }, list = "timers" },
    { id = "on-enemies", title = "CC", icon = { spell = data.spells.kidneyShot[1] } },
    { id = "stealth", title = "Stealth", icon = { spell = data.spells.stealth[1] } },
    { id = "bags", title = "Bags & Weapons", icon = { spell = data.poisons[1].spellID } },
}

-- The slot of the column under the character that each feature's part stands in (anchors.Column.Dock), by feature
-- id: a feature's reset puts its part back there. The timer list belongs to Timers, whose Width it takes.
local SLOT_OF = { resources = "resources", trackers = "timers", weapons = "weapons", ["stealth-guard"] = "stealth" }

local window, list, footer, stage
-- tabs: in list order; byId: tab id -> tab; tabOf: feature id -> the tab it stands on. A tab is { id, title, icon,
-- features, list, button, page }: features is every feature on it in load order, nil for General. A page is { column,
-- picture, sections, hovered }, a section { feature, box, head, line, enable, body, reset, list, parts, refreshers },
-- its feature nil on General; box spans its head and body, for the mouse.
local tabs, byId, tabOf = {}, {}, {}
local current = GENERAL

local function clickSound(checked)
    PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end

-- A feature's icon as Feature declares it: { spell = id }, { file = texture } or { atlas = name }.
local function setIcon(texture, icon)
    if icon.atlas then
        texture:SetAtlas(icon.atlas)
    elseif icon.spell then
        texture:SetTexture(C_Spell.GetSpellTexture(icon.spell))
    else
        texture:SetTexture(icon.file)
    end
end

local function checkbox(parent, text, font)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box.Text:SetFontObject(font)
    box.Text:SetText(text)
    return box
end

-- The caption in the row's label column; none with nil, for an option drawn beside a toggle, whose label column the
-- toggle's checkbox holds.
local function caption(row, text)
    if text == nil then return end
    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", LABEL_X, 0)
    label:SetWidth(CONTROL_X - LABEL_X - 10)
    label:SetJustifyH("LEFT")
    label:SetText(text)
end

-- The most a menu shows before it scrolls: twenty of the client's menu entries, 20 pixels each.
local MENU_HEIGHT = 400

-- choices is a list of { value, label, group }, or a function that returns one each time the menu opens. A choice with
-- a group goes in a submenu of that name, after the choices without one and under the title groupsTitle. The dropdown
-- shows the one read() returns; a pick goes to write(value). The menu and each submenu scroll past MENU_HEIGHT.
local function dropdown(parent, width, choices, read, write, groupsTitle)
    local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    menu:SetWidth(width)
    menu:SetDefaultText("-")
    menu:SetupMenu(function(_, root)
        root:SetScrollMode(MENU_HEIGHT)
        local groups = {}
        local list = type(choices) == "function" and choices() or choices
        for _, choice in ipairs(list) do
            local into = root
            if choice.group then
                if not groups[choice.group] then
                    if next(groups) == nil then
                        root:CreateDivider()
                        root:CreateTitle(groupsTitle)
                    end
                    groups[choice.group] = root:CreateButton(choice.group)
                    groups[choice.group]:SetScrollMode(MENU_HEIGHT)
                end
                into = groups[choice.group]
            end
            into:CreateRadio(choice.label, function() return read() == choice.value end, function() write(choice.value) end)
        end
    end)
    return menu
end

-- The tooltip a control drawn beside a toggle shows: the option's label, which has no caption there.
local function tip(control, text)
    control:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:Show()
    end)
    control:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A slider from low to high by step, captioned label, or with no caption and label as its tooltip when beside. It shows
-- what read() returns; a move to another step goes to write(value). Returns a function that shows the saved value again.
local function slider(row, label, low, high, step, read, write, beside, shortLabel)
    caption(row, not beside and label or nil)
    local decimals = #(tostring(step):match("%.(%d+)$") or "")
    local control = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    -- In a shared row, a short caption distinguishes a size slider from the neighbouring toggle.
    local inset = 0
    if beside and shortLabel then
        local name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        name:SetPoint("LEFT", CONTROL_X, 0)
        name:SetText(shortLabel)
        inset = 42
    end
    control:SetSize(150 - inset, 20)
    control:SetPoint("LEFT", CONTROL_X + inset, 0)
    control:Init(read(), low, high, (high - low) / step, {
        [MinimalSliderWithSteppersMixin.Label.Right] = function(value) return ("%." .. decimals .. "f"):format(value) end,
    })
    control:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        value = low + math.floor((value - low) / step + 0.5) * step
        if value ~= read() then write(value) end
    end, row)
    if beside then tip(control.Slider, label) end
    return function() control:SetValue(read()) end
end

-- One builder per option kind, build[kind](row, feature, option). Each draws its control in row, ROW pixels tall and
-- OPTIONS_WIDTH wide, and returns a function that shows the saved value, and the row's height when it needs more than
-- ROW. A control saves through platform.SetOption; the picture follows through platform.WatchSettings, whatever kind
-- of control saved. An option with beside draws in the row of that toggle, in the control column, without a caption:
-- its label shows as the control's tooltip.
local build = {}

local function captionOf(option)
    if option.beside then return nil end
    return option.label
end

function build.toggle(row, feature, option)
    local box = checkbox(row, option.label, "GameFontHighlightSmall")
    box:SetPoint("LEFT", LABEL_X - 4, 0)
    box:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetOption(feature.id, option.key, self:GetChecked())
    end)
    return function() box:SetChecked(feature.db[option.key]) end
end

function build.range(row, feature, option)
    return slider(row, option.label, option.min, option.max, option.step,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end,
        option.beside ~= nil, option.shortLabel)
end

-- values entries are { value = ..., label = "..." } as docs/ARCHITECTURE.md says; a bare string or number is its own label.
-- values may be a function of the feature's db, asked each time the menu opens.
function build.select(row, feature, option)
    caption(row, captionOf(option))
    local function choices()
        local values = type(option.values) == "function" and option.values(feature.db) or option.values
        local list = {}
        for i, entry in ipairs(values) do
            list[i] = type(entry) == "table" and entry or { value = entry, label = tostring(entry) }
        end
        return list
    end
    local menu = dropdown(row, 180, choices,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end)
    menu:SetPoint("LEFT", CONTROL_X, 0)
    return function() menu:GenerateMenu() end
end

-- A sound's dropdown and speaker in row, captioned label: a pick saves through write(value) and plays at once, and the
-- speaker plays the saved one again. heard(value) is the preset a value rings, for a value that defers to another
-- sound. "No sound" is false, which Sound.Play plays as nothing. Returns the row's refresher.
local function soundControl(row, label, choices, read, write, heard, tooltip)
    caption(row, label)
    local menu = dropdown(row, 150, choices, read, function(value)
        write(value)
        platform.Sound.Play(heard(value))
    end, SHARED_SOUNDS)
    if tooltip then tip(menu, tooltip) end
    menu:SetPoint("LEFT", CONTROL_X, 0)
    local play = CreateFrame("Button", nil, row)
    play:SetSize(22, 22)
    play:SetPoint("LEFT", menu, "RIGHT", 6, 0)
    play:SetNormalAtlas("voicechat-icon-speaker")
    play:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    play:SetScript("OnClick", function() platform.Sound.Play(heard(read())) end)
    play:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Play the sound", 1, 1, 1)
        GameTooltip:Show()
    end)
    play:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return function() menu:GenerateMenu() end
end

local function itself(value) return value end

function build.sound(row, feature, option)
    return soundControl(row, captionOf(option), SOUNDS,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end,
        itself, option.beside and option.label)
end

-- A timer's own sound: "Default", nil, rings the timer list's sound, the "Default sound" at the top of the Timers tab;
-- the pick and the speaker play the one it rings.
local TIMER_SOUNDS = sounds({ { value = nil, label = "Default" }, NO_SOUND })

function build.timerSound(row, feature, option)
    local timers = ui.TimerList("timers")
    return soundControl(row, captionOf(option), TIMER_SOUNDS,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end,
        function(value) return timers:SoundOf(value) end, option.beside and option.label)
end

-- A bar color: the swatch shows the color the bar wears, the player's or, while the value is nil, the theme's of
-- option.themeKind. A click opens the game's color picker; every turn of its wheel saves and shows at once, and Cancel,
-- Escape or a click outside it brings back the value it opened with. Picking the color it opened with keeps that value,
-- so opening and closing the picker leaves the theme's color the theme's. Right-click restores the theme's color.
local SAME = 1 / 512

local function sameColor(a, b)
    for i = 1, 3 do
        if math.abs(a[i] - b[i]) > SAME then return false end
    end
    return true
end

function build.color(row, feature, option)
    caption(row, captionOf(option))
    local function shown() return feature.db[option.key] or ui.Theme.Color(option.themeKind) end
    local swatch = CreateFrame("Button", nil, row, "ColorSwatchTemplate")
    -- Leave the control column free for the timer's sound and speaker.
    swatch:SetPoint("LEFT", option.beside and CONTROL_X - 30 or CONTROL_X, 0)
    swatch:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function refresh()
        swatch:SetColorRGB(unpack(shown()))
    end
    local function set(color)
        platform.SetOption(feature.id, option.key, color)
        refresh()
    end
    swatch:SetScript("OnClick", function(_, button)
        if button == "RightButton" then set(nil); return end
        local start, opened = feature.db[option.key], shown()
        ColorPickerFrame:SetupColorPickerAndShow({
            r = opened[1], g = opened[2], b = opened[3],
            swatchFunc = function()
                local picked = { ColorPickerFrame:GetColorRGB() }
                if sameColor(picked, opened) then set(start) else set(picked) end
            end,
            cancelFunc = function() set(start) end,
        })
    end)
    swatch:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(option.label, 1, 1, 1)
        GameTooltip:AddLine("Left-click to choose a color.")
        GameTooltip:AddLine("Right-click to restore the theme color.")
        GameTooltip:Show()
    end)
    swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return refresh
end

-- An offset: four arrows that move the value a pixel a click, ten with Shift, the value as "x, y", and a button that
-- puts it back to 0, 0. The value stays within the option's min and max. Each arrow is the game's page arrow, turned
-- to point its way.
local ARROW, NUDGE, SHIFT_NUDGE = 22, 1, 10
local NUDGE_HINT = "One pixel a click, ten with Shift."
local ARROWS = {
    { texture = "PrevPage", rotation = 0, x = -1, y = 0 },
    { texture = "NextPage", rotation = 0, x = 1, y = 0 },
    { texture = "NextPage", rotation = math.pi / 2, x = 0, y = 1 },
    { texture = "NextPage", rotation = -math.pi / 2, x = 0, y = -1 },
}

function build.offset(row, feature, option)
    caption(row, captionOf(option))
    local value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    value:SetPoint("LEFT", CONTROL_X + #ARROWS * ARROW + 6, 0)
    value:SetWidth(60)
    value:SetJustifyH("CENTER")
    local function refresh()
        local offset = feature.db[option.key]
        value:SetText(("%g, %g"):format(offset.x, offset.y))
    end
    local function within(n)
        return math.max(option.min, math.min(option.max, n))
    end
    local function set(x, y)
        platform.SetOption(feature.id, option.key, { x = within(x), y = within(y) })
        refresh()
    end
    for i, arrow in ipairs(ARROWS) do
        local button = CreateFrame("Button", nil, row)
        button:SetSize(ARROW, ARROW)
        button:SetPoint("LEFT", CONTROL_X + (i - 1) * ARROW, 0)
        local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. arrow.texture
        button:SetNormalTexture(path .. "-Up")
        button:SetPushedTexture(path .. "-Down")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:GetNormalTexture():SetRotation(arrow.rotation)
        button:GetPushedTexture():SetRotation(arrow.rotation)
        button:SetScript("OnClick", function()
            local step = IsShiftKeyDown() and SHIFT_NUDGE or NUDGE
            local offset = feature.db[option.key]
            set(offset.x + arrow.x * step, offset.y + arrow.y * step)
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(option.beside and option.label or NUDGE_HINT, 1, 1, 1)
            if option.beside then GameTooltip:AddLine(NUDGE_HINT, 1, 1, 1) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local zero = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    zero:SetSize(28, 22)
    zero:SetPoint("LEFT", value, "RIGHT", 4, 0)
    zero:SetText("0")
    zero:SetScript("OnClick", function() set(0, 0) end)
    return refresh
end

-- A tab's look, as the game's own settings list draws its categories: lit when chosen, a softer light under the
-- mouse; grey text and icon while every feature on it is off.
local function paintTab(tab)
    local button = tab.button
    local chosen = tab.id == current
    if chosen then
        button.back:SetAtlas("Options_List_Active")
        button.back:Show()
    elseif button.over then
        button.back:SetAtlas("Options_List_Hover")
        button.back:Show()
    else
        button.back:Hide()
    end
    local off = tab.features ~= nil
    for _, feature in ipairs(tab.features or {}) do
        if feature.db.enabled then off = false end
    end
    button.label:SetFontObject(chosen and "GameFontHighlight" or off and "GameFontDisable" or "GameFontNormal")
    button.icon:SetDesaturated(off)
end

-- The running /uri shots tour, or nil (see tour below).
local touring
-- Tells Preview.lua to draw the stage from what is saved now, lit for the section under the mouse, else for every
-- feature on the tab; on General, whose section is no feature's, for every feature. A tour lights the whole tab: the
-- mouse resting where a section lands must not light that section on its screenshot.
local function picture(tab)
    local page = tab.page
    if not page then return end
    local lit
    if tab.features then
        lit = {}
        local hovered = not touring and page.hovered
        for _, feature in ipairs(hovered and { hovered.feature } or tab.features) do lit[feature.id] = true end
    end
    EventRegistry:TriggerEvent("UltimateRogueUI.SettingsPreview", page.picture, lit)
end

-- Adds a row to the section's body and returns it. fill(row) draws it and returns its refresher and, if taller than
-- ROW, its height. The row shows while shown(feature.db) holds, always without shown; layout places it.
local function addRow(section, fill, feature, shown, half)
    local row = CreateFrame("Frame", nil, section.body)
    row:SetSize(half and OPTIONS_WIDTH / 2 or OPTIONS_WIDTH, ROW)
    local refresh, height = fill(row)
    row:SetHeight(height or ROW)
    section.parts[#section.parts + 1] = { frame = row, height = height or ROW, feature = feature, shown = shown,
        half = half }
    section.refreshers[#section.refreshers + 1] = refresh
    return row
end

-- Stacks the page's sections from the top: each head, then its rows shown, with no gap for a hidden row. Two half rows
-- shown one after the other share a row, the second on the right.
local function layout(page)
    local y = 0
    for i, section in ipairs(page.sections) do
        local top = y
        section.head:ClearAllPoints()
        section.head:SetPoint("TOPLEFT", 0, y)
        y = y - HEAD
        local rows, left = 0, nil
        for _, part in ipairs(section.parts) do
            local shown = part.shown == nil or part.shown(part.feature.db) and true or false
            part.frame:SetShown(shown)
            -- A part with no height stands in the head, beside a toggle there.
            if shown and part.height then
                part.frame:ClearAllPoints()
                if part.half and left then
                    part.frame:SetPoint("TOPLEFT", OPTIONS_WIDTH / 2, left)
                    left = nil
                else
                    part.frame:SetPoint("TOPLEFT", 0, rows)
                    left = part.half and rows or nil
                    rows = rows - part.height
                end
            end
        end
        section.body:ClearAllPoints()
        section.body:SetPoint("TOPLEFT", 0, y)
        section.body:SetHeight(-rows)
        y = y + rows - SECTION_GAP
        section.rule:ClearAllPoints()
        section.rule:SetPoint("TOPLEFT", 6, y + SECTION_GAP / 2)
        section.rule:SetShown(i < #page.sections)
        -- The gap under the section counts as the section's, so the light does not flicker to the whole tab between two.
        section.box:ClearAllPoints()
        section.box:SetPoint("TOPLEFT", 0, top)
        section.box:SetHeight(top - y)
    end
    page.column:SetHeight(-y)
end

local function refreshPage(tab)
    layout(tab.page)
    for _, section in ipairs(tab.page.sections) do
        for _, refresh in ipairs(section.refreshers) do refresh() end
    end
end

-- Back to the feature's defaults: every place it keeps on the screen, then enabled and every option, then its part's
-- place in the column, from the sizes the options give now. The screen anchor resets the layouts among the feature's
-- settings and leaves every other table, such as the chosen poisons.
local function resetFeature(feature)
    for _, value in pairs(feature.db) do
        if type(value) == "table" then ui.anchors.Reset(value) end
    end
    platform.Reset(feature.id)
    if SLOT_OF[feature.id] then ui.anchors.Column.ResetSlot(SLOT_OF[feature.id]) end
end

local function resetGeneral()
    ui.Theme.Reset()
    ui.anchors.ResetLock()
    ui.anchors.ResetScale()
    ui.anchors.Column.Reset()
    ui.anchors.MinimapButton.Reset()
    ui.anchors.Column.ResetVisibility()
end

-- Redraws every tab and the page shown, after a change that no control on the page made itself.
local function refreshAll()
    for _, tab in ipairs(tabs) do paintTab(tab) end
    local tab = byId[current]
    if tab.page then
        refreshPage(tab)
        picture(tab)
    end
end

local function resetAll()
    resetGeneral()
    for _, tab in ipairs(tabs) do
        if tab.list then ui.TimerList(tab.list):Reset() end
        for _, feature in ipairs(tab.features or {}) do resetFeature(feature) end
    end
    refreshAll()
end

-- The section's reset: the game's undo icon at the right of the head's first line, as the game's own revert buttons
-- wear it (Blizzard_CooldownViewer/CooldownViewerSettings.lua, Blizzard_Transmog.xml), with a tooltip that names what
-- it resets.
local function resetButton(head, title, onClick)
    local reset = CreateFrame("Button", nil, head)
    reset:SetSize(RESET, RESET)
    reset:SetPoint("TOPRIGHT", -6, -(LINE - RESET) / 2)
    reset:SetNormalAtlas("common-icon-undo")
    reset:SetHighlightAtlas("common-icon-undo", "ADD")
    reset:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        onClick()
    end)
    tip(reset, "Reset " .. title .. " to defaults")
    return reset
end

-- A section of a page: the head with the icon, the title, its reset and the sentence of why, then the body under it.
-- A feature's head holds its "Enabled". The first section of a tab with a timer list starts with the list's default
-- sound, and its reset resets that sound too. what is the tab for General, else the feature.
local function newSection(tab, what)
    local page = tab.page
    local feature = tab.features and what
    local section = { feature = feature, parts = {}, refreshers = {} }
    section.box = CreateFrame("Frame", nil, page.column)
    section.box:SetWidth(OPTIONS_WIDTH)
    local head = CreateFrame("Frame", nil, page.column)
    head:SetSize(OPTIONS_WIDTH, HEAD)
    section.head = head
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("TOPLEFT", 6, -3)
    setIcon(icon, what.icon)
    local title = head:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(what.title)
    local about = head:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    about:SetPoint("TOPLEFT", 6, -LINE - 2)
    about:SetSize(OPTIONS_WIDTH - 12, HEAD - LINE - 8)
    about:SetJustifyH("LEFT")
    about:SetJustifyV("TOP")
    about:SetText(what.description)
    section.body = CreateFrame("Frame", nil, page.column)
    section.body:SetWidth(OPTIONS_WIDTH)
    section.rule = page.column:CreateTexture(nil, "ARTWORK")
    section.rule:SetSize(OPTIONS_WIDTH - 12, 1)
    section.rule:SetColorTexture(1, 0.82, 0, 0.25)
    page.sections[#page.sections + 1] = section
    if not feature then
        section.reset = resetButton(head, what.title, function()
            resetGeneral()
            refreshAll()
        end)
        return section
    end

    if tab.list and #page.sections == 1 then section.list = tab.list end
    section.reset = resetButton(head, what.title, function()
        resetFeature(feature)
        if section.list then ui.TimerList(section.list):Reset() end
        refreshPage(tab)
        picture(tab)
    end)
    -- The head's first line is the row of the feature's own checkbox: an option beside "enabled" stands in it.
    section.line = CreateFrame("Frame", nil, head)
    section.line:SetPoint("TOPLEFT")
    section.line:SetSize(OPTIONS_WIDTH, LINE)
    section.enable = checkbox(section.line, "Enabled", "GameFontHighlightSmall")
    section.enable:SetPoint("LEFT", title, "RIGHT", 10, 0)
    section.enable:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetEnabled(feature.id, self:GetChecked())
    end)
    section.refreshers[1] = function() section.enable:SetChecked(feature.db.enabled) end

    -- The list's own sound, which every timer set to "Default" rings. It tells no watcher, so it redraws the picture.
    if section.list then
        local timers = ui.TimerList(section.list)
        addRow(section, function(row)
            return soundControl(row, "Default sound", SOUNDS,
                function() return timers:Sound() end,
                function(value)
                    timers:SetSound(value)
                    picture(tab)
                end,
                itself)
        end)
    end

    -- The feature's status, while it has one: a line of what is true now, read again each time the page is drawn.
    if feature.status then
        addRow(section, function(row)
            local text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            text:SetPoint("LEFT", LABEL_X, 0)
            text:SetWidth(OPTIONS_WIDTH - LABEL_X - STATUS_BUTTON - 16)
            text:SetJustifyH("LEFT")
            local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            button:SetSize(STATUS_BUTTON, 22)
            button:SetPoint("RIGHT", -6, 0)
            local now
            button:SetScript("OnClick", function()
                if now and now.click then now.click() end
            end)
            return function()
                now = feature.status(feature.db)
                text:SetText(now and now.text or "")
                button:SetText(now and now.button or "")
                button:SetShown(now ~= nil and now.button ~= nil and now.click ~= nil)
            end, STATUS_ROW
        end, feature, function(db) return feature.status(db) ~= nil end)
    end

    -- option key -> its row, for the options drawn beside a toggle. An option beside a toggle draws in a frame of its
    -- own over the toggle's row, so it can hide on its own condition.
    local rowOf = { enabled = section.line }
    for _, option in ipairs(feature.options) do
        local builder = build[option.kind]
        assert(builder, "the settings window has no control for option kind " .. tostring(option.kind))
        if option.beside then
            local control = CreateFrame("Frame", nil, rowOf[option.beside])
            control:SetAllPoints()
            section.refreshers[#section.refreshers + 1] = builder(control, feature, option)
            section.parts[#section.parts + 1] = { frame = control, feature = feature, shown = option.shown }
        else
            rowOf[option.key] = addRow(section, function(row) return builder(row, feature, option) end, feature,
                option.shown, option.half)
        end
    end
    return section
end

-- The section whose head or rows hold the mouse, whichever of its controls has it, or nil. Asked every frame, as
-- IsMouseOver answers for a frame under a control that takes the mouse, where OnEnter and OnLeave would not.
local function sectionUnderMouse(page)
    for _, section in ipairs(page.sections) do
        if section.box:IsMouseOver() then return section end
    end
end

-- A page: the column of sections, beside the stage that Preview.lua draws, the same on every page. A feature's tab has
-- a section per feature on it, in load order. While the page shows, the stage follows the section under the mouse.
local function newPage(tab)
    local page = CreateFrame("Frame", nil, window.Inset)
    page:SetAllPoints()
    page:Hide()
    page.sections = {}
    page.column = CreateFrame("Frame", nil, page)
    page.column:SetPoint("TOPLEFT", OPTIONS_X, -MARGIN)
    page.column:SetWidth(OPTIONS_WIDTH)
    page.picture = stage
    tab.page = page
    for _, feature in ipairs(tab.features or {}) do newSection(tab, feature) end
    page:SetScript("OnUpdate", function()
        local over = sectionUnderMouse(page)
        if over == page.hovered then return end
        page.hovered = over
        picture(tab)
    end)
    return page
end

-- General: one section for what belongs to Ultimate Rogue UI rather than to a feature. Its controls call the ui layer, which
-- tells no watcher, so each redraws the picture itself.
local function newGeneralPage(tab)
    local page = newPage(tab)
    if not platform.Running() then tab.description = NOT_RUNNING end
    local section = newSection(tab, tab)
    local themes = {}
    for i, name in ipairs(ui.Theme.Names()) do themes[i] = { value = name, label = (name:gsub("^%l", string.upper)) } end
    local animate
    addRow(section, function(row)
        caption(row, "Theme")
        -- Animations are on or off per theme, so a theme pick rereads the animation checkbox.
        local menu = dropdown(row, 150, themes, ui.Theme.Current, function(name)
            ui.Theme.Set(name)
            animate:SetChecked(ui.Theme.Animated())
            picture(tab)
        end)
        menu:SetPoint("LEFT", CONTROL_X, 0)
        return function() menu:GenerateMenu() end
    end)
    addRow(section, function(row)
        animate = checkbox(row, "Animation", "GameFontHighlightSmall")
        animate:SetPoint("LEFT", LABEL_X - 4, 0)
        animate:SetScript("OnClick", function(self)
            clickSound(self:GetChecked())
            ui.Theme.SetAnimated(self:GetChecked())
            picture(tab)
        end)
        return function() animate:SetChecked(ui.Theme.Animated()) end
    end)
    -- Moving frames needs the screen: the window steps aside and the bar at the top of the screen takes over; its Lock,
    -- or Escape, brings the window back. Combat refuses it, and the footer says so.
    addRow(section, function(row)
        local move = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        move:SetSize(150, 22)
        move:SetPoint("LEFT", LABEL_X, 0)
        local function refresh() move:SetText(ui.anchors.IsLocked() and MOVE or LOCK) end
        move:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            if not ui.anchors.IsLocked() then
                ui.anchors.SetLocked(true)
            elseif ui.anchors.SetLocked(false, function() EventRegistry:TriggerEvent("UltimateRogueUI.OpenSettings") end) then
                window:Hide()
            else
                footer:SetText("In combat: frames move only out of combat")
            end
            refresh()
            picture(tab)
        end)
        tip(move, "Hides this window so you can drag the frames; Lock on the bar at the top brings it back.")
        return refresh
    end)
    -- The scale belongs to the screen, not to a feature: it sizes the frames of every feature.
    local low, high, step = ui.anchors.Scales()
    addRow(section, function(row)
        return slider(row, "Scale", low, high, step, ui.anchors.Scale, function(value)
            ui.anchors.SetScale(value)
            picture(tab)
        end)
    end)
    -- The column under the character: how it looks out of combat, and whether it hides while something else drives.
    local column = ui.anchors.Column
    addRow(section, function(row)
        return slider(row, "Out of combat opacity (%)", 0, 100, 5, column.Fade, column.SetFade)
    end)
    addRow(section, function(row)
        local away = checkbox(row, "Hide on flight paths and in vehicles", "GameFontHighlightSmall")
        away:SetPoint("LEFT", LABEL_X - 4, 0)
        away:SetScript("OnClick", function(self)
            clickSound(self:GetChecked())
            column.SetHidesAway(self:GetChecked())
        end)
        return function() away:SetChecked(column.HidesAway()) end
    end)
    local minimap = ui.anchors.MinimapButton
    addRow(section, function(row)
        local shown = checkbox(row, "Minimap button", "GameFontHighlightSmall")
        shown:SetPoint("LEFT", LABEL_X - 4, 0)
        shown:SetScript("OnClick", function(self)
            clickSound(self:GetChecked())
            minimap.SetShown(self:GetChecked())
        end)
        return function() shown:SetChecked(minimap.IsShown()) end
    end)
    return page
end

local function choose(id)
    current = id
    for _, tab in ipairs(tabs) do
        if tab.id == id and not tab.page then
            if tab.features then newPage(tab) else newGeneralPage(tab) end
        end
        if tab.page then tab.page:SetShown(tab.id == id) end
        paintTab(tab)
    end
    local tab = byId[id]
    refreshPage(tab)
    picture(tab)
end

local function newTab(tab)
    local index = #tabs + 1
    -- General stands apart from the places below it.
    local y = -(index - 1) * TAB_HEIGHT - (index > 1 and TAB_GAP or 0)
    local button = CreateFrame("Button", nil, list)
    button:SetSize(LIST_WIDTH, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", 0, y)
    button.back = button:CreateTexture(nil, "BACKGROUND")
    button.back:SetAllPoints()
    button.back:Hide()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("LEFT", 6, 0)
    setIcon(button.icon, tab.icon)
    button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    button.label:SetPoint("LEFT", button.icon, "RIGHT", 8, 0)
    button.label:SetPoint("RIGHT", -4, 0)
    button.label:SetJustifyH("LEFT")
    button.label:SetWordWrap(false)
    button.label:SetText(tab.title)
    button:SetScript("OnEnter", function(self)
        self.over = true
        paintTab(tab)
    end)
    button:SetScript("OnLeave", function(self)
        self.over = false
        paintTab(tab)
    end)
    button:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        choose(tab.id)
    end)
    tab.button = button
    tabs[index] = tab
    byId[tab.id] = tab
    paintTab(tab)
end

local function showCombat(inCombat)
    footer:SetText(inCombat and "In combat: some changes wait for combat to end" or "")
end

local function create()
    window = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    window:SetTitle("Ultimate Rogue UI")
    window:SetPortraitToAsset("Interface\\Icons\\Ability_Stealth")
    tinsert(UISpecialFrames, NAME)
    window.Inset:ClearAllPoints()
    window.Inset:SetPoint("TOPLEFT", PAGE_X, PAGE_TOP)
    window.Inset:SetPoint("BOTTOMRIGHT", -6, PAGE_BOTTOM)

    stage = CreateFrame("Frame", nil, window, "InsetFrameTemplate")
    stage:SetPoint("TOPLEFT", window.Inset, "TOPLEFT", PICTURE_X, -MARGIN)
    stage:SetSize(PICTURE_WIDTH, PICTURE_HEIGHT)

    list = CreateFrame("Frame", nil, window)
    list:SetPoint("TOPLEFT", LIST_X, LIST_TOP)
    list:SetSize(LIST_WIDTH, 1)
    newTab(GENERAL_TAB)

    footer = window:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    footer:SetPoint("BOTTOMLEFT", 14, 8)

    -- The reset of everything belongs to the whole window, not to a tab: under the tab list, level with the pages'
    -- bottom, and it asks first.
    local everything = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    everything:SetSize(LIST_WIDTH, 22)
    everything:SetPoint("BOTTOMLEFT", LIST_X, PAGE_BOTTOM)
    everything:SetNormalFontObject("GameFontNormalSmall")
    everything:SetHighlightFontObject("GameFontHighlightSmall")
    everything:SetText("Reset all settings...")
    everything:SetScript("OnClick", function() StaticPopup_Show(RESET_ALL) end)

    -- dev/Report.lua answers with its own window. It stands above the reset, far enough that neither is hit for the other.
    local report = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    report:SetSize(LIST_WIDTH, 22)
    report:SetPoint("BOTTOMLEFT", everything, "TOPLEFT", 0, 8)
    report:SetNormalFontObject("GameFontNormalSmall")
    report:SetHighlightFontObject("GameFontHighlightSmall")
    report:SetText("Report or suggest...")
    report:SetScript("OnClick", function() EventRegistry:TriggerEvent("UltimateRogueUI.Report") end)

    StaticPopupDialogs[RESET_ALL] = {
        text = "Reset every Ultimate Rogue UI setting to its default?\nThe theme, the frame positions and the options of every"
            .. " module go back to how they were at install.",
        button1 = "Reset everything",
        button2 = "Cancel",
        OnAccept = resetAll,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        showAlert = 1,
    }

    -- Every saved change of a feature, from a control of any kind or from elsewhere: the tab shows whether the
    -- features on it are on, and the rows and the stage follow.
    platform.WatchSettings(function(id)
        local tab = tabOf[id]
        if not (tab and window:IsShown()) then return end
        paintTab(tab)
        local shown = byId[current]
        layout(shown.page)
        picture(shown)
    end)
end

-- Features registered later than the last opening get their places now; a tab of its own stands where its feature
-- loads. The page shown rereads every saved value.
local function open()
    if not window then
        create()
        for _, place in ipairs(PLACES) do
            newTab({ id = place.id, title = place.title, icon = place.icon, list = place.list, features = {} })
        end
    end
    for _, feature in ipairs(platform.Features()) do
        if not tabOf[feature.id] then
            local tab = byId[feature.tab]
            if not tab then
                assert(feature.tab == feature.id, "feature " .. feature.id .. ": no place " .. feature.tab)
                tab = { id = feature.id, title = feature.title, icon = feature.icon, features = {} }
                newTab(tab)
            end
            tab.features[#tab.features + 1] = feature
            tabOf[feature.id] = tab
            if tab.page then newSection(tab, feature) end
        end
    end
    list:SetHeight(#tabs * TAB_HEIGHT + TAB_GAP)
    window:SetScale(math.min(1, (UIParent:GetWidth() - SCREEN_MARGIN) / WIDTH, (UIParent:GetHeight() - SCREEN_MARGIN) / HEIGHT))
    showCombat(not platform.Gate.Allows("protected"))
    window:Show()
    choose(current)
end

EventRegistry:RegisterCallback("UltimateRogueUI.OpenSettings", open)

-- /uri shots: every tab in turn, each on a screenshot of its own with the whole tab lit, so the whole window can be
-- looked over from the client's Screenshots folder. Each shot waits SHOT_WAIT seconds for the stage and its 3D models to
-- draw. Screenshot() carries no restriction in ClientDocumentation.lua. Closing the window ends the tour.
local SHOT_WAIT, SHOT_GAP = 1.5, 0.5
-- Closing the window ends the running tour: a tour's callbacks run on only while it is the one running.
local function say(text) print("|cffffd100Ultimate Rogue UI|r shots: " .. text) end
local function tour()
    if touring then return end
    open()
    local this = { taken = 0 }
    touring = this
    if not window.toursEnd then
        window.toursEnd = true
        window:HookScript("OnHide", function()
            if touring then say(touring.taken .. " taken, the window closed") end
            touring = nil
        end)
    end
    say(("%d screenshots, one every %g s, into the Screenshots folder"):format(#tabs, SHOT_WAIT + SHOT_GAP))
    local i = 0
    local function step()
        if touring ~= this then return end
        i = i + 1
        local tab = tabs[i]
        if not tab then
            touring = nil
            say(this.taken .. " taken")
            return
        end
        choose(tab.id)
        C_Timer.After(SHOT_WAIT, function()
            if touring ~= this then return end
            Screenshot()
            this.taken = this.taken + 1
            C_Timer.After(SHOT_GAP, step)
        end)
    end
    step()
end
EventRegistry:RegisterCallback("UltimateRogueUI.Shots", tour)

-- PLAYER_REGEN_DISABLED fires before InCombatLockdown turns true, so the event itself says which way combat went.
platform.Events.Listen({
    PLAYER_REGEN_DISABLED = function() if footer then showCombat(true) end end,
    PLAYER_REGEN_ENABLED = function() if footer then showCombat(false) end end,
})
