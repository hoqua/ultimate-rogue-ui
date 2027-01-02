-- The window that helps a player report a bug or suggest a change: it makes a link to a form on the addon's GitHub, with
-- the version, the client, the theme and the latest saved errors of dev/Errors.lua filled in. An addon can open no
-- browser, so the player copies the link and pastes it there. The guide on how to write a good report stands in the
-- forms, .github/ISSUE_TEMPLATE/bug.yml and idea.yml; the link names their fields, so rename the two together.
-- The button under the settings window's tabs and /uri report open it by the event UltimateRogueUI.Report.
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local NAME = "UltimateRogueUIReportFrame"
local NEW_ISSUE = "https://github.com/hoqua/ultimate-rogue-ui/issues/new?template="
local WIDTH, HEIGHT, PAD = 480, 250, 18
local ERRORS, STACK_LINES = 3, 5
-- GitHub refuses an address above about 8,000 characters. This many of the link go to the errors.
local ERROR_ROOM = 4500
-- Addons that draw on the same nameplates, so a report about marks there says who else did.
local NEIGHBOURS = { "Plater", "Platynator", "ElvUI", "Kui_Nameplates", "TidyPlates_ThreatPlates", "NameplateSCT" }

local BUG = "1. Press Ctrl+C (Cmd+C on a Mac).\n2. Paste the link in your browser.\n3. Say what you did, what you saw"
    .. " and what you expected.\n\nThe link holds your version and the latest errors. Nothing is public until you submit the form."
local IDEA = "1. Press Ctrl+C (Cmd+C on a Mac).\n2. Paste the link in your browser.\n3. Say when in a fight you need it"
    .. " and what it should show.\n\nOne idea per form, please. Nothing is public until you submit the form."

-- text as a part of a web address, cut where it would grow past room. What is not plain ASCII, as a name in another
-- alphabet, becomes a question mark: a character cut in half would break the address.
local function encode(text, room)
    local out, size = {}, 0
    for char in text:gsub("[^\n -~]", "?"):gmatch(".") do
        local part = char:find("[%w%-_.]") and char or ("%%%02X"):format(char:byte())
        size = size + #part
        if room and size > room then break end
        out[#out + 1] = part
    end
    return table.concat(out)
end

local function version()
    local text = C_AddOns.GetAddOnMetadata("UltimateRogueUI", "Version")
    -- The packager writes the version into the TOC; a copy from the repository still has the placeholder.
    if not text or text:find("@", 1, true) then return "development copy" end
    return text
end

local function setup()
    local client, build = GetBuildInfo()
    local _, place = IsInInstance()
    local others = {}
    for _, addon in ipairs(NEIGHBOURS) do
        if C_AddOns.IsAddOnLoaded(addon) then others[#others + 1] = addon end
    end
    return table.concat({
        "Ultimate Rogue UI: " .. version(),
        ("Game: %s (%s), %s"):format(client, build, GetLocale()),
        ("Theme: %s, scale %s"):format(ui.Theme.Current(), tostring(ui.anchors.Scale())),
        "Reported from: " .. (place == "none" and "open world" or tostring(place)),
        "Nameplate addons: " .. (#others > 0 and table.concat(others, ", ") or "none of the known ones"),
    }, "\n")
end

-- text without the names of the characters an error is likely to hold: the player, the target and the focus.
local function nameless(text)
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local name = UnitName(unit)
        if not platform.Secret.Is(name) and type(name) == "string" and name ~= "" then
            text = text:gsub(name:gsub("%p", "%%%0"), "<" .. unit .. ">")
        end
    end
    return text
end

-- The errors seen last, newest first, or that there are none.
local function errors()
    local saved = {}
    for i, entry in ipairs(UltimateRogueUIDB.errors or {}) do saved[i] = entry end
    table.sort(saved, function(a, b) return a.last > b.last end)
    local out = {}
    for i = 1, math.min(#saved, ERRORS) do
        local entry = saved[i]
        local message = platform.Secret.Is(entry.message) and "a message the game hides" or entry.message
        local stack, lines = platform.Secret.Is(entry.stack) and "" or entry.stack or "", {}
        for line in stack:gmatch("[^\n]+") do
            if #lines < STACK_LINES then lines[#lines + 1] = "  " .. line end
        end
        out[i] = ("%dx %s\n%s\n%s"):format(entry.count, message, entry.state, table.concat(lines, "\n"))
    end
    return #out > 0 and nameless(table.concat(out, "\n\n")) or "No saved errors."
end

local function bugLink()
    return NEW_ISSUE .. "bug.yml&setup=" .. encode(setup()) .. "&errors=" .. encode(errors(), ERROR_ROOM)
end

local function ideaLink()
    return NEW_ISSUE .. "idea.yml&version=" .. encode(version())
end

local window

local function create()
    window = CreateFrame("Frame", NAME, UIParent, "BasicFrameTemplateWithInset")
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    -- Above the settings window, which is on DIALOG.
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:EnableMouse(true)
    window.TitleText:SetText("Report or suggest")
    tinsert(UISpecialFrames, NAME)

    local guide = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    guide:SetPoint("TOPLEFT", PAD, -72)
    guide:SetWidth(WIDTH - 2 * PAD)
    guide:SetJustifyH("LEFT")

    local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    box:SetPoint("BOTTOMLEFT", PAD + 6, 20)
    box:SetSize(WIDTH - 2 * PAD - 6, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    local link = ""
    local function restore()
        box:SetText(link)
        box:SetCursorPosition(0)
        box:HighlightText()
    end
    -- The link is there to copy: a key that would change it puts it back, selected.
    box:SetScript("OnTextChanged", function(_, byPlayer) if byPlayer then restore() end end)
    box:SetScript("OnEditFocusGained", function() box:HighlightText() end)
    box:SetScript("OnEscapePressed", function() window:Hide() end)

    local kinds = {}
    local function choose(kind)
        for _, button in ipairs(kinds) do button:SetEnabled(button ~= kind) end
        guide:SetText(kind.guide)
        link = kind.link()
        restore()
        box:SetFocus()
    end
    local function kind(text, says, makeLink)
        local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        button:SetSize((WIDTH - 2 * PAD - 8) / 2, 24)
        button:SetPoint("TOPLEFT", PAD + #kinds * ((WIDTH - 2 * PAD + 8) / 2), -36)
        button:SetText(text)
        button.guide, button.link = says, makeLink
        button:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            choose(button)
        end)
        kinds[#kinds + 1] = button
        return button
    end
    local bug = kind("Something is broken", BUG, bugLink)
    kind("I have an idea", IDEA, ideaLink)
    window.Begin = function() choose(bug) end
end

EventRegistry:RegisterCallback("UltimateRogueUI.Report", function()
    if not window then create() end
    window:Show()
    -- Each opening makes the link again, with the errors since the last one.
    window.Begin()
end)
