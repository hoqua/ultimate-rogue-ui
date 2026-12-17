-- The settings window: a list of tabs on the left, General first and then one tab per feature with a tab of its own,
-- and the chosen tab's page on the right. A feature's page shows its icon, its title, an "Enabled" checkbox and the
-- description of why the feature exists, then a row per option and beside them a picture of what the options change;
-- Preview.lua draws it. A feature that names another's tab, as Sap names the Timers tab, stands on that page among the
-- tab's own options, in load order: its enabled checkbox is a row captioned with its title, then its options. An
-- option with a shown condition shows only while its feature's settings meet it, and the rows close up around it.
-- General holds what belongs to RogueUI rather than to a feature: the theme, its animation, the frame lock, the scale
-- of every frame on the screen, the width of the column under the character, the timer list's sound, and the reset of
-- everything. Every page puts its own settings back to their defaults.
-- It opens on the EventRegistry event "RogueUI.OpenSettings", which /rui, the game's AddOns page and the compartment
-- send. After every change it sends "RogueUI.SettingsPreview" with the page's picture frame and the tab's id.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local NAME = "RogueUISettingsFrame"
local RESET_ALL = "ROGUEUI_RESET_ALL"
local GENERAL = "general"
-- The window fits a 1366x768 screen at the default UI scale with room to spare; on a smaller screen, or at a bigger
-- UI scale, it shrinks to fit (open).
local WIDTH, HEIGHT, SCREEN_MARGIN = 1240, 720, 20
-- The tab list, left of the pages and below the portrait.
local LIST_X, LIST_TOP, LIST_WIDTH, TAB_HEIGHT, TAB_GAP = 10, -66, 180, 26, 8
-- The page area is the window's inset, moved right of the list: PAGE_WIDTH by PAGE_HEIGHT.
local PAGE_X, PAGE_TOP, PAGE_BOTTOM = LIST_X + LIST_WIDTH + 6, -28, 26
local PAGE_WIDTH, PAGE_HEIGHT = WIDTH - PAGE_X - 6, HEIGHT + PAGE_TOP - PAGE_BOTTOM
-- On a page: the header with icon, title and description down to BODY_TOP, then the options and the picture side by
-- side down to FOOT above the page's bottom, where the reset buttons sit.
local ICON, BODY_TOP, FOOT = 40, -130, 44
local BODY_HEIGHT = PAGE_HEIGHT + BODY_TOP - FOOT
local OPTIONS_X, OPTIONS_WIDTH = 6, 400
local PICTURE_X = OPTIONS_X + OPTIONS_WIDTH + 26
local PICTURE_WIDTH = PAGE_WIDTH - PICTURE_X - 10
-- An option row: its caption from LABEL_X, its control from CONTROL_X.
local LABEL_X, CONTROL_X, ROW = 12, 190, 30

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
    description = "What every RogueUI frame shares: the theme that draws them, whether they animate, whether you can"
        .. " drag them around the screen, their scale, the width of the column under your character, and the sound a"
        .. " timer rings when it runs out, unless the timer has a sound of its own.",
}

local window, list, footer
-- tabs: in list order; byId: tab id -> tab; tabOf: feature id -> the tab it stands on. A tab is { id, title, icon,
-- description, host, features, button, page }: host is the feature whose tab it is, features every feature on it in
-- load order, the host among them; both nil for General.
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
function build.select(row, feature, option)
    caption(row, captionOf(option))
    local choices = {}
    for i, entry in ipairs(option.values) do
        choices[i] = type(entry) == "table" and entry or { value = entry, label = tostring(entry) }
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
        itself)
end

-- A timer's own sound: "Same as all timers", nil, rings the timer list's sound, which the General tab picks; the
-- pick and the speaker play the one it rings.
local TIMER_SOUNDS = sounds({ { value = nil, label = "Same as all timers" }, NO_SOUND })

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

-- Tells Preview.lua to draw the tab's picture from what is saved now.
local function picture(tab)
    if tab.page then EventRegistry:TriggerEvent("RogueUI.SettingsPreview", tab.page.picture, tab.id) end
end

-- A page's frame: the header, a scrolling column for the rows, the picture beside it and the reset button below.
-- Returns the page and its title.
local function newPage(tab)
    local page = CreateFrame("Frame", nil, window.Inset)
    page:SetAllPoints()
    page:Hide()
    page.refreshers = {}
    local icon = page:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("TOPLEFT", 14, -12)
    setIcon(icon, tab.icon)
    local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    title:SetText(tab.title)
    local about = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    about:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -10)
    about:SetWidth(PAGE_WIDTH - 30)
    about:SetJustifyH("LEFT")
    about:SetJustifyV("TOP")
    about:SetText(tab.description)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, BODY_TOP + 6)
    line:SetPoint("TOPRIGHT", -12, BODY_TOP + 6)

    local scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", OPTIONS_X, BODY_TOP)
    scroll:SetSize(OPTIONS_WIDTH, BODY_HEIGHT)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    page.rows = CreateFrame("Frame", nil, scroll)
    page.rows:SetSize(OPTIONS_WIDTH, 1)
    scroll:SetScrollChild(page.rows)
    -- Every control's frame on the page, top down: { frame, height, feature, shown }. A row of the column has its
    -- height; a control beside a toggle has none, its frame stands in the toggle's row. shown is the option's
    -- condition on feature.db, nil for always.
    page.parts = {}

    page.picture = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
    page.picture:SetPoint("TOPLEFT", PICTURE_X, BODY_TOP)
    page.picture:SetSize(PICTURE_WIDTH, BODY_HEIGHT)

    page.reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    page.reset:SetSize(160, 22)
    page.reset:SetPoint("BOTTOMLEFT", 12, 12)
    page.reset:SetText("Reset to defaults")
    return page, title
end

-- Adds a row to the page's column and returns it. fill(row) draws it and returns its refresher and, if taller than
-- ROW, its height. The row shows while shown(feature.db) holds, always without shown; layout places it.
local function addRow(page, fill, feature, shown)
    local row = CreateFrame("Frame", nil, page.rows)
    row:SetSize(OPTIONS_WIDTH, ROW)
    local refresh, height = fill(row)
    row:SetHeight(height or ROW)
    page.parts[#page.parts + 1] = { frame = row, height = height or ROW, feature = feature, shown = shown }
    page.refreshers[#page.refreshers + 1] = refresh
    return row
end

-- Shows the controls whose condition holds and stacks the rows shown from the top, with no gap for a hidden one.
local function layout(page)
    local y = 0
    for _, part in ipairs(page.parts) do
        local shown = part.shown == nil or part.shown(part.feature.db) and true or false
        part.frame:SetShown(shown)
        if shown and part.height then
            part.frame:ClearAllPoints()
            part.frame:SetPoint("TOPLEFT", 0, y)
            y = y - part.height
        end
    end
    page.rows:SetHeight(math.max(1, -y))
end

local function refreshPage(tab)
    layout(tab.page)
    for _, refresh in ipairs(tab.page.refreshers) do refresh() end
end

-- Back to the feature's defaults: every place it keeps on the screen, then enabled and every option. The screen
-- anchor resets the layouts among the feature's settings and leaves every other table, such as the chosen poisons.
local function resetFeature(feature)
    for _, value in pairs(feature.db) do
        if type(value) == "table" then ui.anchors.Reset(value) end
    end
    platform.Reset(feature.id)
end

local function resetGeneral()
    ui.Theme.Reset()
    ui.anchors.ResetLock()
    ui.anchors.ResetScale()
    ui.anchors.Column.Reset()
    ui.TimerList("timers"):Reset()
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
        for _, feature in ipairs(tab.features or {}) do resetFeature(feature) end
    end
    refreshAll()
end

-- The enabled checkbox of a feature that stands on another feature's tab: a row captioned with its title, and its
-- description as the tooltip.
local function enabledRow(row, feature)
    local box = checkbox(row, feature.title, "GameFontHighlightSmall")
    box:SetPoint("LEFT", LABEL_X - 4, 0)
    box:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetEnabled(feature.id, self:GetChecked())
    end)
    box:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(feature.title, 1, 1, 1)
        GameTooltip:AddLine(feature.description, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    box:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return function() box:SetChecked(feature.db.enabled) end
end

-- A feature's rows on the page: its options, after its enabled checkbox when the tab is another feature's. An option
-- beside a toggle draws in a frame of its own over the toggle's row, so it can hide on its own condition. An option on
-- the picture has no row.
local function addFeature(page, feature, host)
    -- option key -> its row, for the options drawn beside a toggle; "enabled" for the enabled checkbox's row.
    local rowOf = {}
    if feature ~= host then rowOf.enabled = addRow(page, function(row) return enabledRow(row, feature) end) end
    for _, option in ipairs(feature.options) do
        local builder = build[option.kind]
        assert(builder, "the settings window has no control for option kind " .. tostring(option.kind))
        if option.beside then
            local control = CreateFrame("Frame", nil, rowOf[option.beside])
            control:SetAllPoints()
            page.refreshers[#page.refreshers + 1] = builder(control, feature, option)
            page.parts[#page.parts + 1] = { frame = control, feature = feature, shown = option.shown }
        elseif not option.onPicture then
            rowOf[option.key] = addRow(page, function(row) return builder(row, feature, option) end, feature, option.shown)
        end
    end
end

-- The header's "Enabled" is the host's; each other feature on the tab has its own checkbox among the rows. The reset
-- puts every feature on the tab back to its defaults.
local function newFeaturePage(tab)
    local host = tab.host
    local page, title = newPage(tab)
    -- A drop on the picture can change a setting without clicking its control.
    function page.picture:SetOption(key, value)
        platform.SetOption(host.id, key, value)
        refreshPage(tab)
    end
    local enable = checkbox(page, "Enabled", "GameFontHighlightSmall")
    enable:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -4, -2)
    enable:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetEnabled(host.id, self:GetChecked())
    end)
    page.refreshers[1] = function() enable:SetChecked(host.db.enabled) end
    for _, feature in ipairs(tab.features) do addFeature(page, feature, host) end
    page.reset:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        for _, feature in ipairs(tab.features) do resetFeature(feature) end
        refreshPage(tab)
        picture(tab)
    end)
    return page
end

-- The general page's controls call the ui layer, which tells no watcher, so each redraws the picture itself.
local function newGeneralPage(tab)
    local page = newPage(tab)
    local themes = {}
    for i, name in ipairs(ui.Theme.Names()) do themes[i] = { value = name, label = name } end
    local animate
    addRow(page, function(row)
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
    addRow(page, function(row)
        animate = checkbox(row, "Animation", "GameFontHighlightSmall")
        animate:SetPoint("LEFT", LABEL_X - 4, 0)
        animate:SetScript("OnClick", function(self)
            clickSound(self:GetChecked())
            ui.Theme.SetAnimated(self:GetChecked())
            picture(tab)
        end)
        return function() animate:SetChecked(ui.Theme.Animated()) end
    end)
    addRow(page, function(row)
        local lock = checkbox(row, "Lock frames", "GameFontHighlightSmall")
        lock:SetPoint("LEFT", LABEL_X - 4, 0)
        lock:SetScript("OnClick", function(self)
            clickSound(self:GetChecked())
            ui.anchors.SetLocked(self:GetChecked())
            picture(tab)
        end)
        return function() lock:SetChecked(ui.anchors.IsLocked()) end
    end)
    -- The scale and the column's width belong to the screen and the column, not to a feature: the column holds the
    -- parts of several features.
    local low, high, step = ui.anchors.Scales()
    addRow(page, function(row)
        return slider(row, "Scale", low, high, step, ui.anchors.Scale, function(value)
            ui.anchors.SetScale(value)
            picture(tab)
        end)
    end)
    local Column = ui.anchors.Column
    low, high, step = Column.Widths()
    addRow(page, function(row)
        return slider(row, "Column width", low, high, step, Column.Width, function(value)
            Column.SetWidth(value)
            picture(tab)
        end)
    end)
    -- The timer list's sound is the list's own: trackers and Sap both put rows in it. A timer whose own sound is
    -- "Same as all timers" rings the list's.
    local timers = ui.TimerList("timers")
    addRow(page, function(row)
        return soundControl(row, "Timer sound", SOUNDS,
            function() return timers:Sound() end,
            function(value)
                timers:SetSound(value)
                picture(tab)
            end,
            itself)
    end)
    page.reset:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        resetGeneral()
        refreshAll()
    end)
    local everything = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    everything:SetSize(160, 22)
    everything:SetPoint("LEFT", page.reset, "RIGHT", 8, 0)
    everything:SetText("Reset everything...")
    everything:SetScript("OnClick", function() StaticPopup_Show(RESET_ALL) end)
    return page
end

local function choose(id)
    current = id
    for _, tab in ipairs(tabs) do
        if tab.id == id and not tab.page then
            tab.page = tab.host and newFeaturePage(tab) or newGeneralPage(tab)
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
    -- General stands apart from the features below it.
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
    footer:SetText(inCombat and "In combat: changes apply after combat" or "")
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
    window:SetTitle("RogueUI")
    window:SetPortraitToAsset("Interface\\Icons\\Ability_Stealth")
    tinsert(UISpecialFrames, NAME)
    window.Inset:ClearAllPoints()
    window.Inset:SetPoint("TOPLEFT", PAGE_X, PAGE_TOP)
    window.Inset:SetPoint("BOTTOMRIGHT", -6, PAGE_BOTTOM)

    list = CreateFrame("Frame", nil, window)
    list:SetPoint("TOPLEFT", LIST_X, LIST_TOP)
    list:SetSize(LIST_WIDTH, 1)
    newTab(GENERAL_TAB)

    footer = window:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    footer:SetPoint("BOTTOMLEFT", 14, 8)

    StaticPopupDialogs[RESET_ALL] = {
        text = "Reset every RogueUI setting to its default?\nThe theme, the frame positions and the options of every"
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
    -- features on it are on, and the rows and the picture follow.
    platform.WatchSettings(function(id)
        local tab = tabOf[id]
        if not (tab and window:IsShown()) then return end
        paintTab(tab)
        if tab.id == current then
            layout(tab.page)
            picture(tab)
        end
    end)
end

-- Features registered later than the last opening get their places now: a tab stands in the list where the first
-- feature on it loads. The page shown rereads every saved value.
local function open()
    if not window then create() end
    local features = platform.Features()
    local hosts = {}
    for _, feature in ipairs(features) do hosts[feature.id] = feature end
    for _, feature in ipairs(features) do
        if not tabOf[feature.id] then
            local tab = byId[feature.tab]
            if not tab then
                local host = hosts[feature.tab]
                tab = { id = host.id, title = host.title, icon = host.icon, description = host.description, host = host,
                    features = {} }
                newTab(tab)
            end
            tab.features[#tab.features + 1] = feature
            tabOf[feature.id] = tab
        end
    end
    list:SetHeight(#tabs * TAB_HEIGHT + TAB_GAP)
    window:SetScale(math.min(1, (UIParent:GetWidth() - SCREEN_MARGIN) / WIDTH, (UIParent:GetHeight() - SCREEN_MARGIN) / HEIGHT))
    showCombat(not platform.Gate.Allows("protected"))
    window:Show()
    choose(current)
end

EventRegistry:RegisterCallback("RogueUI.OpenSettings", open)

-- PLAYER_REGEN_DISABLED fires before InCombatLockdown turns true, so the event itself says which way combat went.
platform.Events.Listen({
    PLAYER_REGEN_DISABLED = function() if footer then showCombat(true) end end,
    PLAYER_REGEN_ENABLED = function() if footer then showCombat(false) end end,
})
