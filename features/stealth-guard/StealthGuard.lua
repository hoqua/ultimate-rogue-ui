-- Stealth guard: says whether Stealth can be cast, what is in the way and when it will not be, and rings when Stealth
-- comes back after combat or a debuff kept the player from it.
-- What Lua can read, from the client's API documentation (Blizzard_APIDocumentationGenerated):
--   combat     PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED; InCombatLockdown and UnitAffectingCombat return plain
--              booleans (RestrictedActionsDocumentation.lua, UnitDocumentation.lua);
--   stealthed  IsStealthed, a plain boolean, and UPDATE_STEALTH (PlayerScriptDocumentation.lua, UnitDocumentation.lua);
--   cooldown   C_Spell.GetSpellCooldown: isActive and isOnGCD are never secret, startTime and duration are secret while
--              cooldowns are restricted, in combat, encounters, keys and PvP matches (SpellDocumentation.lua,
--              SpellSharedDocumentation.lua). Then the label says the cooldown runs, without its time;
--   debuffs    read with their tooltips only while auras are not secret; in combat, encounters, keys and PvP matches
--              the client's container shows every timed debuff, and the feature knows none of them.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local StealthGuard = platform.Feature("stealth-guard", {
    title = "Stealth Blockers",
    icon = { spell = data.spells.faerieFire[1] },
    description = "You cannot stealth in combat or while Stealth is on cooldown, some debuffs keep you out of stealth,"
        .. " as Faerie Fire does, and damage over time breaks it. This says what is in the way and when you can stealth"
        .. " again, and rings when you can, so you do not press Stealth in vain.",
    defaults = {
        enabled = true,
        onlyProblems = true,
        label = true,
        combat = true,
        sound = "bell",
        -- Right of the timer list's top, under Poisons & Stones.
        layout = { point = { "CENTER", "UIParent", "CENTER", 224, -160 } },
    },
    options = {
        { key = "onlyProblems", kind = "toggle", label = "Out of combat, show only stealth blockers" },
        { key = "label", kind = "toggle", label = "Text above the icons: \"No stealth\", \"Stealth in 35s\"" },
        { key = "combat", kind = "toggle", label = "In combat, say \"No stealth: in combat\"" },
        { key = "sound", kind = "sound", label = "Sound when you can stealth again after combat or a debuff" },
    },
})

local FILTER = "HARMFUL"
local ICONS = 6
-- Hides permanent debuffs, and long ones such as resurrection sickness.
local MAX_DURATION = 300
local TICK = 0.25
-- How long "Stealth ready" stays after the sound.
local READY_SHOWN = 3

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

-- What Stealth's availability is, one state at a time, and what each does to the alarm: combat and debuffs raise
-- it, Stealth's own cooldown keeps it, being stealthed or blind to debuffs drops it, and ready rings it if raised.
-- A state that ticks counts its wait down and notices a cooldown end that comes with no event.
--   stealthed  the player is stealthed already;
--   combat     in combat, where Stealth cannot be cast;
--   blocked    out of combat, debuffs in the way, and Stealth's cooldown with them if it runs;
--   cooldown   out of combat, only Stealth's cooldown in the way;
--   unknown    out of combat, cooldown done, debuffs secret: whether Stealth can be cast is not known;
--   ready      out of combat, nothing in the way.
local STATES = {
    stealthed = { alarm = "drop" },
    combat = { alarm = "raise" },
    blocked = { alarm = "raise", ticks = true },
    cooldown = { alarm = "keep", ticks = true },
    unknown = { alarm = "drop" },
    ready = { alarm = "ring" },
}

local faerieFire = data.Set(data.spells.faerieFire)

local settings, events, gate, ticker
local frame, row, list, label
-- The debuffs in the way while auras are readable; nil while they are secret.
local problems
-- Combat runs from PLAYER_REGEN_DISABLED to PLAYER_REGEN_ENABLED; the lockdown starts only after the first of them.
local fighting = false
-- Whether combat or a debuff kept the player from Stealth since it was last ready or dropped.
local alarmed = false
-- Until when the label says "Stealth ready", after the sound.
local readyUntil = 0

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

-- The highest rank the player knows; all ranks share one cooldown.
local function stealthSpell()
    local ranks = data.spells.stealth
    for i = #ranks, 1, -1 do
        if C_SpellBook.IsSpellKnown(ranks[i]) then return ranks[i] end
    end
    return ranks[1]
end

-- Stealth's cooldown as a wait, { kind = "cooldown", ends }, or nil when it is not running. ends is nil while the
-- client keeps the time secret. The global cooldown is not Stealth's own.
local function readCooldown()
    local info = C_Spell.GetSpellCooldown(stealthSpell())
    if not info or not info.isActive or info.isOnGCD then return nil end
    if platform.Secret.Is(info.startTime) or platform.Secret.Is(info.duration) then return { kind = "cooldown" } end
    return { kind = "cooldown", ends = info.startTime + info.duration }
end

-- The state from what the client says now: { kind, waits }, waits being { kind, ends } with kind blocks, breaks or
-- cooldown and ends nil for a wait with no end Lua can read.
local function assess()
    if IsStealthed() then return { kind = "stealthed" } end
    if fighting then return { kind = "combat" } end
    local waits = {}
    for _, aura in ipairs(problems or {}) do
        waits[#waits + 1] = { kind = aura.kind, ends = aura.expirationTime > 0 and aura.expirationTime or nil }
    end
    local debuffs = #waits > 0
    local cooldown = readCooldown()
    if cooldown then waits[#waits + 1] = cooldown end
    if debuffs then return { kind = "blocked", waits = waits } end
    if #waits > 0 then return { kind = "cooldown", waits = waits } end
    if not problems then return { kind = "unknown" } end
    return { kind = "ready" }
end

-- The label's text and tone for the waits. A single debuff's icon already shows its time, so the label only says
-- what it does; otherwise it gives the longest wait, or names the worst when one of them has no end Lua can read.
local function describe(waits, now)
    local tone, ends = "warn", 0
    for _, wait in ipairs(waits) do
        if wait.kind ~= "breaks" then tone = "bad" end
        ends = math.max(ends, wait.ends or math.huge)
    end
    local only = #waits == 1 and waits[1]
    if only and only.kind == "cooldown" and not only.ends then return "Stealth on cooldown", tone end
    if (only and only.kind ~= "cooldown") or ends == math.huge then
        return tone == "bad" and "No stealth" or "Damage breaks stealth", tone
    end
    local left = math.max(math.ceil(ends - now), 1)
    if left >= 60 then return string.format("Stealth in %dm", math.ceil(left / 60)), tone end
    return string.format("Stealth in %ds", left), tone
end

-- The label's text and tone in a state; nil when it has nothing to say.
local function say(state, now)
    if state.kind == "combat" and settings.combat then return "No stealth: in combat", "bad" end
    if state.waits then return describe(state.waits, now) end
    if state.kind == "ready" and now < readyUntil then return "Stealth ready", "good" end
end

local function stopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- Moves to the state the client gives now: the alarm, the sound, the label, and the ticker while a state needs it.
local function update()
    local now = GetTime()
    local state = assess()
    local alarm = STATES[state.kind].alarm
    if alarm == "raise" then
        alarmed = true
    elseif alarm == "drop" then
        alarmed = false
    elseif alarm == "ring" and alarmed then
        alarmed = false
        readyUntil = now + READY_SHOWN
        platform.Sound.Play(settings.sound)
    end
    local text, tone = say(state, now)
    label:SetShown(settings.label and text ~= nil)
    if text then
        label:SetText(text)
        label:SetTone(tone)
    end
    if STATES[state.kind].ticks or (state.kind == "ready" and now < readyUntil) then
        ticker = ticker or C_Timer.NewTicker(TICK, update)
    else
        stopTicker()
    end
end

-- Auras readable: the debuffs in the way, in the Lua list or among all of them in the container row. Secret: the
-- container shows every timed debuff, and the feature knows none of them; debuffs that end then end unheard.
local function showIcons()
    local readable = problems ~= nil
    row:SetShown(not readable or not settings.onlyProblems)
    list:SetShown(readable and settings.onlyProblems)
    list:SetAuras(readable and settings.onlyProblems and problems or {})
end

local function refresh()
    if not settings then return end
    problems = platform.Gate.Allows("auraRead") and readProblems() or nil
    showIcons()
    update()
end

-- The lockdown has not started yet, so the gate would still allow reads: auras go secret now.
local function enterCombat()
    fighting = true
    problems = nil
    showIcons()
    update()
end

local function leaveCombat()
    fighting = false
    refresh()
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
    fighting = InCombatLockdown() or UnitAffectingCombat("player")
    alarmed, readyUntil = false, 0
    -- Every other restriction change comes through the gate.
    events = platform.Events.Listen({
        UNIT_AURA = refresh,
        PLAYER_REGEN_DISABLED = enterCombat,
        PLAYER_REGEN_ENABLED = leaveCombat,
        UPDATE_STEALTH = update,
        SPELL_UPDATE_COOLDOWN = update,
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
    problems = nil
    if frame then frame:Hide() end
end
