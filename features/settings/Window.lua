-- The settings window: theme, its animations and frame lock on top, then the shared timer list's row height, then one
-- section per feature drawn from its options.
-- It opens on the EventRegistry event "RogueUI.OpenSettings", which /rui, the game's AddOns page and the compartment send.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local NAME = "RogueUISettingsFrame"
local WIDTH, HEIGHT = 540, 600
local CONTENT_WIDTH = WIDTH - 46
local LABEL_X, CONTROL_X = 30, 214
local ROW = 34

local SOUNDS = { { value = false, label = "No sound" } }
for _, preset in ipairs(data.sounds) do SOUNDS[#SOUNDS + 1] = { value = preset.id, label = preset.label } end

local window, content, footer, refreshHeader, listSection
local sections = {}

local function clickSound(checked)
    PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end

local function checkbox(parent, text, font)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box.Text:SetFontObject(font)
    box.Text:SetText(text)
    return box
end

local function caption(row, text)
    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", LABEL_X, 0)
    label:SetWidth(CONTROL_X - LABEL_X - 10)
    label:SetJustifyH("LEFT")
    label:SetText(text)
end

-- choices is a list of { value, label }. The dropdown shows the one read() returns; a pick goes to write(value).
local function dropdown(parent, width, choices, read, write)
    local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    menu:SetWidth(width)
    menu:SetDefaultText("-")
    menu:SetupMenu(function(_, root)
        for _, choice in ipairs(choices) do
            root:CreateRadio(choice.label, function() return read() == choice.value end, function() write(choice.value) end)
        end
    end)
    return menu
end

-- One builder per option kind. Each draws its control in row and returns a function that shows the saved value.
local build = {}

function build.toggle(row, feature, option)
    local box = checkbox(row, option.label, "GameFontHighlightSmall")
    box:SetPoint("LEFT", LABEL_X - 4, 0)
    box:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetOption(feature.id, option.key, self:GetChecked())
    end)
    return function() box:SetChecked(feature.db[option.key]) end
end

-- A slider from low to high by step, captioned label. It shows what read() returns; a move to another step goes to
-- write(value). Returns a function that shows the saved value again.
local function slider(row, label, low, high, step, read, write)
    caption(row, label)
    local decimals = #(tostring(step):match("%.(%d+)$") or "")
    local control = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    control:SetSize(150, 20)
    control:SetPoint("LEFT", CONTROL_X, 0)
    control:Init(read(), low, high, (high - low) / step, {
        [MinimalSliderWithSteppersMixin.Label.Right] = function(value) return ("%." .. decimals .. "f"):format(value) end,
    })
    control:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        value = low + math.floor((value - low) / step + 0.5) * step
        if value ~= read() then write(value) end
    end, row)
    return function() control:SetValue(read()) end
end

function build.range(row, feature, option)
    return slider(row, option.label, option.min, option.max, option.step,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end)
end

-- values entries are { value = ..., label = "..." } as docs/ARCHITECTURE.md says; a bare string or number is its own label.
function build.select(row, feature, option)
    caption(row, option.label)
    local choices = {}
    for i, entry in ipairs(option.values) do
        choices[i] = type(entry) == "table" and entry or { value = entry, label = tostring(entry) }
    end
    local menu = dropdown(row, 170, choices,
        function() return feature.db[option.key] end,
        function(value) platform.SetOption(feature.id, option.key, value) end)
    menu:SetPoint("LEFT", CONTROL_X, 0)
    return function() menu:GenerateMenu() end
end

function build.sound(row, feature, option)
    caption(row, option.label)
    local function read() return feature.db[option.key] end
    local menu = dropdown(row, 140, SOUNDS, read, function(value)
        platform.SetOption(feature.id, option.key, value)
        platform.Sound.Play(value)
    end)
    menu:SetPoint("LEFT", CONTROL_X, 0)
    -- The game's own right-pointing arrow: the default font may lack the ▶ glyph.
    local play = CreateFrame("Button", nil, row)
    play:SetSize(26, 26)
    play:SetPoint("LEFT", menu, "RIGHT", 4, 0)
    play:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    play:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    play:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    play:SetScript("OnClick", function() platform.Sound.Play(read()) end)
    return function() menu:GenerateMenu() end
end

-- Builders drawn elsewhere: features/settings/Entries.lua hands over the one for offsets through this event.
EventRegistry:RegisterCallback("RogueUI.SettingsKind", function(_, kind, builder) build[kind] = builder end)

-- A feature's section: its title as the enable checkbox, one row per option, a line under it.
local function newSection(feature)
    local section = CreateFrame("Frame", nil, content)
    local enable = checkbox(section, feature.title, "GameFontNormal")
    enable:SetPoint("TOPLEFT", 6, -6)
    enable:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        platform.SetEnabled(feature.id, self:GetChecked())
    end)
    local refreshers = { function() enable:SetChecked(feature.db.enabled) end }
    local y = -36
    for _, option in ipairs(feature.options) do
        local row = CreateFrame("Frame", nil, section)
        row:SetPoint("TOPLEFT", 0, y)
        row:SetSize(CONTENT_WIDTH, ROW)
        refreshers[#refreshers + 1] = build[option.kind](row, feature, option)
        y = y - ROW
    end
    section:SetSize(CONTENT_WIDTH, 8 - y)
    local line = section:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 6, 0)
    line:SetPoint("BOTTOMRIGHT", -6, 0)
    function section.Refresh()
        for _, refresh in ipairs(refreshers) do refresh() end
    end
    return section
end

-- The shared timer list, above the features: trackers and Sap both put rows in it, so the height of its rows is the
-- list's own setting, and the list keeps it.
local function newListSection()
    local section = CreateFrame("Frame", nil, content)
    local title = section:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetText("Timer list")
    local row = CreateFrame("Frame", nil, section)
    row:SetPoint("TOPLEFT", 0, -36)
    row:SetSize(CONTENT_WIDTH, ROW)
    local list = ui.TimerList("timers")
    local low, high, step = list:RowHeights()
    section.Refresh = slider(row, "Row height", low, high, step,
        function() return list:RowHeight() end,
        function(value) list:SetRowHeight(value) end)
    section:SetSize(CONTENT_WIDTH, 44 + ROW)
    local line = section:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 6, 0)
    line:SetPoint("BOTTOMRIGHT", -6, 0)
    return section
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

    local themeLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    themeLabel:SetPoint("TOPLEFT", 66, -36)
    themeLabel:SetText("Theme")
    local themes = {}
    for i, name in ipairs(ui.Theme.Names()) do themes[i] = { value = name, label = name } end
    -- Animations are on or off per theme, so a theme pick rereads the checkbox.
    local theme = dropdown(window, 120, themes, ui.Theme.Current, function(name)
        ui.Theme.Set(name)
        refreshHeader()
    end)
    theme:SetPoint("LEFT", themeLabel, "RIGHT", 10, 0)
    local animate = checkbox(window, "Animation", "GameFontNormal")
    animate:SetPoint("LEFT", theme, "RIGHT", 12, 0)
    animate:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        ui.Theme.SetAnimated(self:GetChecked())
    end)
    local lock = checkbox(window, "Lock frames", "GameFontNormal")
    lock:SetPoint("LEFT", animate.Text, "RIGHT", 14, 0)
    lock:SetScript("OnClick", function(self)
        clickSound(self:GetChecked())
        ui.anchors.SetLocked(self:GetChecked())
    end)
    refreshHeader = function()
        theme:GenerateMenu()
        animate:SetChecked(ui.Theme.Animated())
        lock:SetChecked(ui.anchors.IsLocked())
    end

    local scroll = CreateFrame("ScrollFrame", nil, window.Inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -22, 6)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CONTENT_WIDTH, 1)
    scroll:SetScrollChild(content)

    footer = window:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    footer:SetPoint("BOTTOMLEFT", 14, 8)
end

-- Features registered later than the last opening get their sections now; every control rereads its saved value.
local function open()
    if not window then create() end
    listSection = listSection or newListSection()
    listSection:SetPoint("TOPLEFT", 0, 0)
    listSection.Refresh()
    local y = -listSection:GetHeight()
    for _, feature in ipairs(platform.Features()) do
        local section = sections[feature.id] or newSection(feature)
        sections[feature.id] = section
        section:SetPoint("TOPLEFT", 0, y)
        section.Refresh()
        y = y - section:GetHeight()
    end
    content:SetHeight(math.max(1, -y))
    refreshHeader()
    showCombat(not platform.Gate.Allows("protected"))
    window:Show()
end

EventRegistry:RegisterCallback("RogueUI.OpenSettings", open)

-- PLAYER_REGEN_DISABLED fires before InCombatLockdown turns true, so the event itself says which way combat went.
platform.Events.Listen({
    PLAYER_REGEN_DISABLED = function() if footer then showCombat(true) end end,
    PLAYER_REGEN_ENABLED = function() if footer then showCombat(false) end end,
})
