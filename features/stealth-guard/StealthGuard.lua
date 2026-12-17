-- Stealth guard: while auras are readable, sorts the player's debuffs by their tooltips into those that block stealth
-- and those that will break it, says when stealth is possible again and plays a sound when it is. While auras are
-- secret (combat, encounters, PvP matches) Lua reads nothing and the client's container shows every timed debuff.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local StealthGuard = platform.Feature("stealth-guard", {
    title = "Stealth Blockers",
    icon = { spell = data.spells.faerieFire[1] },
    description = "Some debuffs keep you out of stealth, as Faerie Fire does, and damage over time breaks it. This shows"
        .. " the ones on you, says when you can stealth again and rings when you can, so you do not press Stealth in vain.",
    defaults = {
        enabled = true,
        onlyProblems = true,
        label = true,
        sound = "bell",
        -- Right of the timer list's top, under Poisons & Stones.
        layout = { point = { "CENTER", "UIParent", "CENTER", 224, -160 } },
    },
    options = {
        { key = "onlyProblems", kind = "toggle", label = "Out of combat, show only stealth blockers" },
        { key = "label", kind = "toggle", label = "Text above the icons: \"No stealth\", \"Stealth in 35s\"" },
        { key = "sound", kind = "sound", label = "Sound when you can stealth again" },
    },
})

local FILTER = "HARMFUL"
local ICONS = 6
-- Hides permanent debuffs, and long ones such as resurrection sickness.
local MAX_DURATION = 300
local TICK = 0.25

-- Checked in order against every lower-cased tooltip line; the first rule that matches any line decides.
local RULES = {
    { kind = "blocks", pattern = "cannot stealth" },
    { kind = "blocks", pattern = "can't stealth" },
    { kind = "blocks", pattern = "unable to stealth" },
    { kind = "blocks", pattern = "prevents? .-stealth" },
    { kind = "blocks", pattern = "cannot .-invisib" },
    { kind = "blocks", pattern = "prevents? .-invisib" },
    { kind = "breaks", pattern = "damage every" },
    { kind = "breaks", pattern = "every %d+ sec" },
    { kind = "breaks", pattern = "damage per sec" },
    { kind = "breaks", pattern = "bleeding" },
    { kind = "breaks", pattern = "%d+ .-damage over" },
}

local faerieFire = data.Set(data.spells.faerieFire)

local settings, events, gate, ticker
local frame, row, list, label
local problems = {}

local function classify(aura)
    if faerieFire[aura.spellId] then return "blocks" end
    local tooltip = C_TooltipInfo.GetUnitDebuffByAuraInstanceID("player", aura.auraInstanceID, FILTER)
    if not tooltip then return nil end
    local lines = {}
    for _, line in ipairs(tooltip.lines) do
        if line.leftText then lines[#lines + 1] = line.leftText:lower() end
    end
    for _, rule in ipairs(RULES) do
        for _, text in ipairs(lines) do
            if text:find(rule.pattern) then return rule.kind end
        end
    end
end

-- Only while readable. A debuff the client keeps secret even then is skipped unread.
local function readProblems()
    local found = {}
    for i = 1, 40 do
        if not C_Secrets.ShouldUnitAuraIndexBeSecret("player", i, FILTER) then
            local aura = C_UnitAuras.GetAuraDataByIndex("player", i, FILTER)
            if not aura then break end
            aura.kind = classify(aura)
            if aura.kind then found[#found + 1] = aura end
        end
    end
    return found
end

-- The label's text and tone for the problems on the player; nil when there are none. A single problem's icon already
-- shows its time, so the label only says what it does; with several, it gives the longest wait.
local function describe(now)
    if #problems == 0 then return nil end
    local tone, ends = "warn", 0
    for _, aura in ipairs(problems) do
        if aura.kind == "blocks" then tone = "bad" end
        ends = math.max(ends, aura.expirationTime > 0 and aura.expirationTime or math.huge)
    end
    if #problems == 1 or ends == math.huge then
        return tone == "bad" and "No stealth" or "Damage breaks stealth", tone
    end
    local left = math.max(math.ceil(ends - now), 1)
    if left >= 60 then return string.format("Stealth in %dm", math.ceil(left / 60)), tone end
    return string.format("Stealth in %ds", left), tone
end

local function showLabel()
    local text, tone = describe(GetTime())
    label:SetShown(settings.label and text ~= nil)
    if text then
        label:SetText(text)
        label:SetTone(tone)
    end
end

local function stopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- Auras are secret now: the container shows every timed debuff, and nothing that needs a read stays on screen.
-- Problems that end while blind end unheard.
local function blind()
    stopTicker()
    problems = {}
    label:Hide()
    list:Hide()
    row:Show()
end

local function refresh()
    if not settings then return end
    if not platform.Gate.Allows("auraRead") then return blind() end
    local had = #problems > 0
    problems = readProblems()
    if had and #problems == 0 then platform.Sound.Play(settings.sound) end
    row:SetShown(not settings.onlyProblems)
    list:SetShown(settings.onlyProblems)
    list:SetAuras(settings.onlyProblems and problems or {})
    showLabel()
    if settings.label and #problems > 0 then
        ticker = ticker or C_Timer.NewTicker(TICK, showLabel)
    else
        stopTicker()
    end
end

-- The parts are kept only once all of them exist, so an OnEnable that failed here builds them again next time.
local function build()
    local box = CreateFrame("Frame", nil, UIParent)
    local icons = ui.AuraIcon(box, {
        unit = "player", filter = FILTER, candidate = { maxDuration = MAX_DURATION }, max = ICONS,
    })
    local lua = ui.AuraList(box, { max = ICONS })
    local text = ui.Label(box, { size = "big" })
    box:SetSize(icons:GetSize())
    icons:SetPoint("TOPLEFT")
    lua:SetPoint("TOPLEFT")
    text:SetPoint("BOTTOM", box, "TOP", 0, 14)
    frame, row, list, label = box, icons, lua, text
end

function StealthGuard:OnEnable(db)
    if not frame then build() end
    ui.anchors.Screen(frame, db.layout, self.title)
    frame:Show()
    -- Combat starts with PLAYER_REGEN_DISABLED; every other restriction change comes through the gate.
    events = platform.Events.Listen({
        UNIT_AURA = refresh,
        PLAYER_REGEN_DISABLED = blind,
    }, "player")
    gate = platform.Gate.OnChange(refresh)
    self:OnSettings(db)
end

function StealthGuard:OnSettings(db)
    settings = db
    refresh()
end

function StealthGuard:OnDisable()
    if events then events.Stop() end
    if gate then gate.Stop() end
    stopTicker()
    settings = nil
    problems = {}
    if frame then frame:Hide() end
end
