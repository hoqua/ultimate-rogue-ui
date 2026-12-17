-- Two routes into stealth. Lua handles readable obstacles, the client owns all secret timers.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local StealthGuard = platform.Feature("stealth-guard", {
    title = "Stealth",
    icon = { spell = data.spells.stealth[1] },
    description = "Combat stops Stealth but leaves Vanish open. Red means blocked, orange means damage can break"
        .. " stealth, purple means you can still be seen. In combat, green means off cooldown. Check the debuffs below.",
    defaults = {
        enabled = true, showStealth = true, showVanish = true, warnReveal = true,
        sound = "bell", revealSound = false,
        layout = { point = { "CENTER", "UIParent", "CENTER", 240, -200 } },
    },
    options = {
        { key = "showStealth", kind = "toggle", label = "Show Stealth" },
        { key = "showVanish", kind = "toggle", label = "Show Vanish" },
        { key = "warnReveal", kind = "toggle", label = "Warn when visible in stealth" },
        { key = "sound", kind = "sound", label = "Stealth back after combat or a debuff" },
        { key = "revealSound", kind = "sound", label = "Mark applied or removed",
            shown = function(db) return db.warnReveal end },
    },
})

local FILTER, ICONS = "HARMFUL", 6
local SWORDS = "Interface\\Icons\\Ability_DualWield"
local COLORS = {
    ready = { 0.24, 0.95, 0.43 }, cooldown = { 0.56, 0.62, 0.7 },
    combat = { 1, 0.27, 0.18 }, blocks = { 1, 0.15, 0.2 },
    breaks = { 1, 0.56, 0.08 }, reveals = { 0.78, 0.36, 1 },
}
local RULES = {
    { "blocks", "cannot stealth" }, { "blocks", "can't stealth" }, { "blocks", "unable to stealth" },
    { "blocks", "prevents? .-stealth" }, { "blocks", "cannot .-invisib" }, { "blocks", "prevents? .-invisib" },
    { "reveals", "always .-seen.-stealth" }, { "reveals", "always .-see .-invisib" },
    { "reveals", "visible .-stealth" }, { "reveals", "seen .-invisib" }, { "reveals", "seen .-stealth" },
    { "breaks", "damage every" }, { "breaks", "damage per sec" }, { "breaks", "bleeding" },
    { "breaks", "%d+ .-damage over" }, { "breaks", "every %d+ sec.-damage" },
}
local faerieFire, huntersMark = data.Set(data.spells.faerieFire), data.Set(data.spells.huntersMark)

local function classify(aura)
    local tooltip = C_TooltipInfo.GetUnitDebuffByAuraInstanceID("player", aura.auraInstanceID, FILTER)
    local lines = {}
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if not platform.Secret.Is(line.leftText) and line.leftText then lines[#lines + 1] = line.leftText end
    end
    local text = table.concat(lines, " "):lower()
    for _, rule in ipairs(RULES) do
        if text:find(rule[2]) then return rule[1] end
    end
    -- Short aura text, another language or no tooltip. See Spells.lua for rank sources.
    if huntersMark[aura.spellId] then return "reveals" end
    if faerieFire[aura.spellId] then return "blocks" end
end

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

-- SpellSharedDocumentation: isActive and isOnGCD are never secret. Never inspect the duration.
local function route(ranks)
    for i = #ranks, 1, -1 do
        local id = ranks[i]
        if C_SpellBook.IsSpellKnown(id) then
            local info = C_Spell.GetSpellCooldown(id)
            if info then return { id = id, cooling = info.isActive and not info.isOnGCD } end
        end
    end
end

-- Keep the badge even when the spell also has a countdown. A bleed threatens the next tick,
-- unlike a hard block. A mark never prevents entering stealth.
local function chip(spell, obstacle)
    if not spell then return end
    return {
        color = obstacle and obstacle.kind or (spell.cooling and "cooldown" or "ready"),
        badge = obstacle and obstacle.icon,
        cooldown = spell.cooling and spell.id or nil,
    }
end

-- Pure display decision. nil auras means unknown, distinct from a known empty list.
local function assess(stealth, vanish, combat, auras, hidden, db, announce)
    local view = { native = not auras, combat = combat, icons = {} }
    local block, damage, mark
    for _, aura in ipairs(auras or {}) do
        if aura.kind == "blocks" then block = block or aura
        elseif aura.kind == "breaks" then damage = damage or aura
        elseif aura.kind == "reveals" then mark = mark or aura end
    end
    -- Keep each kind represented even in a crowd. Preserve aura order within the remaining slots.
    if mark then view.icons[1] = mark end
    if block and #auras > ICONS then view.icons[#view.icons + 1] = block end
    if damage and #auras > ICONS then view.icons[#view.icons + 1] = damage end
    for _, aura in ipairs(auras or {}) do
        if aura ~= mark and (#auras <= ICONS or (aura ~= block and aura ~= damage)) then
            view.icons[#view.icons + 1] = aura
        end
    end
    view.marked = mark ~= nil
    view.emphasize = hidden and view.marked and db.warnReveal
    local stop = block or damage
    if not hidden then
        if db.showStealth then
            view.stealth = chip(stealth, combat and { kind = "combat", icon = SWORDS } or stop)
        end
        if db.showVanish then view.vanish = chip(vanish, stop) end
    end
    if hidden or not stealth then view.alarm = "drop"
    elseif combat or stop then view.alarm = "raise"
    elseif not auras then view.alarm = "drop"
    elseif stealth.cooling then view.alarm = "keep"
    else view.alarm = "ring" end

    if mark and db.warnReveal then
        view.text, view.tone = "Marked: seen in stealth", "bad"
    elseif not hidden then
        if block then view.text, view.tone = "Stealth blocked", "bad"
        elseif damage then view.text, view.tone = "Damage breaks stealth", "warn"
        elseif view.vanish and view.vanish.color == "ready" and (combat or (stealth and stealth.cooling)) then
            view.text, view.tone = auras and "Vanish ready" or "Vanish off cooldown", auras and "good" or "normal"
        elseif view.alarm == "ring" and announce then view.text, view.tone = "Stealth ready", "good" end
    end
    return view
end

local settings, events, gate, ticker
local frame, row, list, label, swords, stealthChip, vanishChip
local slots = {}
local fighting, problems, alarmed, marked, readyUntil

local function drawChip(widget, state, x)
    widget:SetShown(state ~= nil)
    if not state then return end
    widget:ClearAllPoints()
    widget:SetPoint("CENTER", frame, "TOP", x, -46)
    local duration = state.cooldown and C_Spell.GetSpellCooldownDuration(state.cooldown, true)
    widget:Display(COLORS[state.color], state.badge, duration)
end

local function draw(view)
    drawChip(stealthChip, view.stealth, view.vanish and -24 or 0)
    drawChip(vanishChip, view.vanish, view.stealth and 28 or 0)
    label:SetShown(view.text ~= nil)
    if view.text then
        label:SetText(view.text)
        label:SetTone(view.tone)
    end
    swords:SetShown(view.combat)
    row:SetShown(view.native)
    for _, slot in ipairs(slots) do slot:SetShown(view.native) end
    list:SetShown(not view.native)
    list:SetAuras(view.icons)
    list:ClearAllPoints()
    local count = math.min(#view.icons, ICONS)
    -- In stealth the warning takes the place of the route chips, with a larger icon and timer.
    local scale = view.emphasize and math.min(1.75, 7 / count) or 1
    list:SetScale(scale)
    list:SetPoint("LEFT", frame, "TOP", 1 - 17 * count, (view.emphasize and -60 or -96) / scale)
    for i, button in ipairs(list.buttons) do
        if view.icons[i] then button.edge:SetColor(COLORS[view.icons[i].kind]) end
    end
end

local function stopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- A long Vanish cooldown should not reset both swipes and every aura timer four times a second.
-- Poll only for a missing end event. Ordinary cooldown updates also catch a changed duration.
local waitingStealth, waitingVanish
local function finished(id)
    if not id then return false end
    local info = C_Spell.GetSpellCooldown(id)
    return not info or not info.isActive or info.isOnGCD
end

local function update()
    if not settings then return end
    local now = GetTime()
    local stealth, vanish = route(data.spells.stealth), route(data.spells.vanish)
    local view = assess(stealth, vanish, fighting, problems, IsStealthed(), settings, alarmed or now < readyUntil)
    if view.alarm == "ring" and alarmed then
        platform.Sound.Play(settings.sound)
        readyUntil = now + 3
    elseif view.alarm ~= "ring" then readyUntil = 0 end
    if view.alarm ~= "keep" then alarmed = view.alarm == "raise" end
    -- Losing access is not a removal, and regaining it is not an application.
    if not view.native and marked ~= nil and marked ~= view.marked and settings.warnReveal then
        platform.Sound.Play(settings.revealSound)
    end
    marked = view.marked
    if view.native then marked = nil end
    if readyUntil <= now then readyUntil = 0 end
    draw(view)
    waitingStealth = stealth and stealth.cooling and stealth.id
    waitingVanish = view.vanish and view.vanish.cooldown
    if waitingStealth or waitingVanish or now < readyUntil then
        ticker = ticker or C_Timer.NewTicker(0.25, function()
            if (readyUntil > 0 and GetTime() >= readyUntil) or finished(waitingStealth) or finished(waitingVanish) then
                update()
            end
        end)
    else stopTicker() end
end

local function refresh()
    if not settings then return end
    problems = not fighting and platform.Gate.Allows("auraRead") and readProblems() or nil
    update()
end

-- Blizzard_AuraContainerUtil.CanApplyIdentityCandidateFilters rejects harmful player auras
-- except NeverSecret spells. A dispel type alone cannot identify either effect.
local function nativeRow(box)
    local excluded = {}
    slots = {}
    for _, ranks in ipairs({ data.spells.huntersMark, data.spells.faerieFire }) do
        local ids = {}
        for _, id in ipairs(ranks) do
            if C_Secrets.GetSpellAuraSecrecy and C_Secrets.GetSpellAuraSecrecy(id) == Enum.SecrecyLevel.NeverSecret then
                ids[#ids + 1], excluded[id] = id, true
            end
        end
        if #ids > 0 then
            local slot = ui.AuraIcon(box, { unit = "player", filter = FILTER, spellIDs = ids })
            slot:SetPoint("BOTTOMLEFT", 34 * (#slots + 1), 4)
            slots[#slots + 1] = slot
        end
    end
    local icons = ui.AuraIcon(box, {
        unit = "player", filter = FILTER, max = ICONS - #slots,
        candidate = { maxDuration = 300, excludeSpellIDs = next(excluded) and excluded or nil },
    })
    icons:SetPoint("BOTTOMLEFT", 34 * (#slots + 1), 4)
    return icons
end

local function build()
    local box = CreateFrame("Frame", nil, UIParent)
    box:SetSize(236, 116)
    label = ui.Label(box, { size = "big" })
    label:SetPoint("TOP", 0, -10)
    stealthChip = ui.SpellChip(box, C_Spell.GetSpellTexture(data.spells.stealth[1]), 44)
    vanishChip = ui.SpellChip(box, C_Spell.GetSpellTexture(data.spells.vanish[1]), 36)
    swords = ui.Icon(box, { icon = SWORDS, size = 32 })
    swords:SetPoint("BOTTOMLEFT", 0, 4)
    ui.IconEdge(swords):SetColor(COLORS.combat)
    row = nativeRow(box)
    list = ui.AuraList(box, { max = ICONS })
    for _, button in ipairs(list.buttons) do button.edge = ui.IconEdge(button) end
    frame = box
end

function StealthGuard:OnEnable(db)
    if not frame then build() end
    ui.anchors.Screen(frame, db.layout, self.title)
    frame:Show()
    fighting = InCombatLockdown() or UnitAffectingCombat("player")
    alarmed, readyUntil, marked = false, 0, nil
    events = platform.Events.Listen({
        UNIT_AURA = refresh,
        PLAYER_REGEN_DISABLED = function() fighting = true refresh() end,
        PLAYER_REGEN_ENABLED = function() fighting = false refresh() end,
        UPDATE_STEALTH = update,
        SPELL_UPDATE_COOLDOWN = update,
        SPELLS_CHANGED = update,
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
    settings, problems = nil, nil
    if frame then frame:Hide() end
end
