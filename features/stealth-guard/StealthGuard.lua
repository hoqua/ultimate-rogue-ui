-- What stands between the rogue and stealth, and only that. Lua handles readable obstacles, the client owns all secret
-- timers.
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local StealthGuard = platform.Feature("stealth-guard", {
    title = "Stealth",
    tab = "stealth",
    icon = { spell = data.spells.stealth[1] },
    description = "Shows only what keeps you out of stealth, so you do not press Stealth in vain.",
    defaults = {
        enabled = true, sound = "bell", revealSound = false,
    },
    options = {
        { key = "sound", kind = "sound", label = "Stealth back after combat or a debuff" },
        { key = "revealSound", kind = "sound", label = "Mark applied or removed" },
    },
})

local FILTER, ICONS = "HARMFUL", 6
local SWORDS = "Interface\\Icons\\Ability_DualWield"
-- A reveal wears bad, as a block does: either way stealth will not hide you.
local TONES = { blocks = "bad", breaks = "warn", reveals = "bad" }
local RULES = {
    { "blocks", "cannot stealth" }, { "blocks", "can't stealth" }, { "blocks", "unable to stealth" },
    { "blocks", "prevents? .-stealth" }, { "blocks", "cannot .-invisib" }, { "blocks", "prevents? .-invisib" },
    { "reveals", "always .-seen.-stealth" }, { "reveals", "always .-see .-invisib" },
    { "reveals", "visible .-stealth" }, { "reveals", "seen .-invisib" }, { "reveals", "seen .-stealth" },
    { "breaks", "damage every" }, { "breaks", "damage per sec" }, { "breaks", "bleeding" },
    { "breaks", "%d+ .-damage over" }, { "breaks", "every %d+ sec.-damage" },
}
local faerieFire, huntersMark = data.Set(data.spells.faerieFire), data.Set(data.spells.huntersMark)
-- How long a player no NPC holds stays in combat after the last blow given or taken. Neither the client's UI source
-- nor an installed addon states it: warcraft.wiki.gg "In combat" says six seconds, TrinityCore's PVP_COMBAT_TIMEOUT
-- five. The longer one, so the count does not run out while the rule still keeps the player in combat. Assumed until
-- /rui probe measures it (RogueUIDB.probe.combatDrop).
local LINGER = 6
-- UNIT_COMBAT words on the player that are no attack (CombatFeedback.lua:68, 76).
local PEACEFUL = { HEAL = true, ENERGIZE = true }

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

-- Pure display decision. nil auras means unknown, distinct from a known empty list. view.chips is the top row, left to
-- right: why Stealth is out (combat or its own cooldown), then Vanish while it is the way out. view.icons are the
-- debuffs in the way.
local function assess(stealth, vanish, combat, auras, hidden)
    local view = { native = not auras, icons = {}, chips = {} }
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
    -- In stealth the mark is all that is left to watch, so it grows.
    view.emphasize = hidden and view.marked
    local stop = block or damage
    if not hidden then
        local cooling = stealth and stealth.cooling and not combat
        if combat then view.chips[1] = { part = "combat", tone = "bad" }
        elseif cooling then view.chips[1] = { part = "stealth", tone = "normal", cooldown = stealth.id } end
        -- A debuff that stops Stealth stops Vanish too. Out of combat a cooling Vanish is slower than Stealth.
        if vanish and not stop and (combat or (cooling and not vanish.cooling)) then
            view.chips[#view.chips + 1] = { part = "vanish", tone = vanish.cooling and "normal" or "good",
                cooldown = vanish.cooling and vanish.id or nil }
        end
    end
    if hidden or not stealth then view.alarm = "drop"
    elseif combat or stop then view.alarm = "raise"
    elseif not auras then view.alarm = "drop"
    elseif stealth.cooling then view.alarm = "keep"
    else view.alarm = "ring" end
    return view
end

local settings, events, gate, ticker, clock, swings
-- Whether the part shows test mode's sample, while the player places the frames; the subscription to test mode.
local testing, tests
local frame, row, list, count
local chips, slots = {}, {}
local fighting, problems, alarmed, marked
-- GetTime() of the player's last blow given or taken in this fight; nil out of combat.
local lastAt

local CHIP_GAP = 8

-- Whether an NPC holds the player now. Without a mob UnitThreatSituation gives the highest status on any threat list,
-- nil on none (warcraft.wiki.gg; UnitFrame.lua:1016 reads it so for the aggro glow). Only a status above 0 counts:
-- 0 is on a list behind someone else, and a client that answers 0 on no list would otherwise never count. A secret
-- status says nothing.
local function held()
    local status = UnitThreatSituation("player")
    return not platform.Secret.Is(status) and status ~= nil and status > 0
end

-- Whole seconds until the player should leave combat, or nil: no count, an NPC holds them, or the time ran out and
-- something still does.
local function secondsLeft()
    if not lastAt or held() then return nil end
    local left = lastAt + LINGER - GetTime()
    if left <= 0 then return nil end
    return math.ceil(left)
end

-- The count on the swords; the swords alone say the fight holds the player with no end in sight.
local function showCount()
    local left = chips.combat:IsShown() and secondsLeft()
    count:SetText(left and tostring(left) or "")
    count:SetShown(left and true or false)
end

local function blow()
    if not fighting then return end
    lastAt = GetTime()
    showCount()
end

local function onCast(_, _, spellID)
    if platform.Secret.Is(spellID) then return end
    local harmful = C_Spell.IsSpellHarmful(spellID)
    if not platform.Secret.Is(harmful) and harmful then blow() end
end

local function onHit(_, word)
    if not platform.Secret.Is(word) and not PEACEFUL[word] then blow() end
end

local function draw(view)
    for _, chip in pairs(chips) do chip:Hide() end
    local width = -CHIP_GAP
    for _, state in ipairs(view.chips) do width = width + chips[state.part]:GetWidth() + CHIP_GAP end
    local x = -width / 2
    for _, state in ipairs(view.chips) do
        local chip = chips[state.part]
        local side = chip:GetWidth()
        chip:ClearAllPoints()
        chip:SetPoint("CENTER", frame, "TOP", x + side / 2, -46)
        chip:Display(state.tone, state.cooldown and C_Spell.GetSpellCooldownDuration(state.cooldown, true))
        chip:Show()
        x = x + side + CHIP_GAP
    end
    showCount()
    row:SetShown(view.native)
    for _, slot in ipairs(slots) do slot:SetShown(view.native) end
    list:SetShown(not view.native)
    list:SetAuras(view.icons)
    list:ClearAllPoints()
    local count = math.min(#view.icons, ICONS)
    -- In stealth the mark takes the place of the chips, with a larger icon and timer.
    local scale = view.emphasize and math.min(1.75, 7 / count) or 1
    list:SetScale(scale)
    list:SetPoint("LEFT", frame, "TOP", 1 - 17 * count, (view.emphasize and -60 or -96) / scale)
    for i, button in ipairs(list.buttons) do
        if view.icons[i] then button.edge:SetTone(TONES[view.icons[i].kind]) end
    end
end

local function stopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

local function stopClock()
    if clock then clock:Cancel() end
    clock = nil
end

-- A long Vanish cooldown should not reset both swipes and every aura timer four times a second.
-- Poll only for a missing end event. Ordinary cooldown updates also catch a changed duration.
local waitingStealth, waitingVanish
local function finished(id)
    if not id then return false end
    local info = C_Spell.GetSpellCooldown(id)
    return not info or not info.isActive or info.isOnGCD
end

-- Test mode's sample: the swords and Vanish in the top row, and a mark and a block among the debuffs, so the part shows
-- at the size it takes in a fight. Permanent auras, so nothing counts down.
local function sampleView()
    local function aura(ranks, kind)
        return { icon = C_Spell.GetSpellTexture(ranks[1]), expirationTime = 0, duration = 0, applications = 1, kind = kind }
    end
    return { native = false, marked = true, chips = { { part = "combat", tone = "bad" }, { part = "vanish", tone = "good" } },
        icons = { aura(data.spells.huntersMark, "reveals"), aura(data.spells.faerieFire, "blocks") } }
end

local function update()
    if not settings then return end
    if testing then
        draw(sampleView())
        return
    end
    local stealth, vanish = route(data.spells.stealth), route(data.spells.vanish)
    local view = assess(stealth, vanish, fighting, problems, IsStealthed())
    if view.alarm == "ring" and alarmed then platform.Sound.Play(settings.sound) end
    if view.alarm ~= "keep" then alarmed = view.alarm == "raise" end
    -- Losing access is not a removal, and regaining it is not an application.
    if not view.native and marked ~= nil and marked ~= view.marked then platform.Sound.Play(settings.revealSound) end
    if view.native then marked = nil else marked = view.marked end
    draw(view)
    waitingStealth = stealth and stealth.cooling and stealth.id
    waitingVanish = nil
    for _, state in ipairs(view.chips) do
        if state.part == "vanish" then waitingVanish = state.cooldown end
    end
    if waitingStealth or waitingVanish then
        ticker = ticker or C_Timer.NewTicker(0.25, function()
            if finished(waitingStealth) or finished(waitingVanish) then update() end
        end)
    else stopTicker() end
    if fighting then clock = clock or C_Timer.NewTicker(0.1, showCount) else stopClock() end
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
            slot:SetPoint("BOTTOMLEFT", 17 + 34 * #slots, 4)
            slots[#slots + 1] = slot
        end
    end
    local icons = ui.AuraIcon(box, {
        unit = "player", filter = FILTER, max = ICONS - #slots,
        candidate = { maxDuration = 300, excludeSpellIDs = next(excluded) and excluded or nil },
    })
    icons:SetPoint("BOTTOMLEFT", 17 + 34 * #slots, 4)
    return icons
end

local function build()
    local box = CreateFrame("Frame", nil, UIParent)
    box:SetSize(236, 116)
    chips.combat = ui.SpellChip(box, SWORDS, 44)
    chips.stealth = ui.SpellChip(box, C_Spell.GetSpellTexture(data.spells.stealth[1]), 44)
    chips.vanish = ui.SpellChip(box, C_Spell.GetSpellTexture(data.spells.vanish[1]), 36)
    count = ui.Label(chips.combat.edge, { size = "big" })
    count:SetPoint("CENTER", chips.combat)
    count:Hide()
    row = nativeRow(box)
    list = ui.AuraList(box, { max = ICONS })
    for _, button in ipairs(list.buttons) do button.edge = ui.IconEdge(button) end
    frame = box
end

function StealthGuard:OnEnable(db)
    if not frame then build() end
    -- Right of the column under the character, under the weapon buttons.
    ui.anchors.Column.Dock(frame, "stealth")
    frame:Show()
    fighting = InCombatLockdown() or UnitAffectingCombat("player")
    -- A fight already on when RogueUI loads counts from now.
    lastAt = fighting and GetTime() or nil
    alarmed, marked = false, nil
    events = platform.Events.Listen({
        UNIT_AURA = refresh,
        -- Whatever started the fight was a blow.
        PLAYER_REGEN_DISABLED = function() fighting, lastAt = true, GetTime() refresh() end,
        PLAYER_REGEN_ENABLED = function() fighting, lastAt = false, nil refresh() end,
        UNIT_SPELLCAST_SUCCEEDED = onCast,
        UNIT_COMBAT = onHit,
        UNIT_THREAT_SITUATION_UPDATE = showCount,
        UPDATE_STEALTH = update,
        SPELL_UPDATE_COOLDOWN = update,
        SPELLS_CHANGED = update,
    }, "player")
    -- A client without PLAYER_SWING refuses it, as Resources' swing timer finds: then casts and hits alone count.
    swings = swings or CreateFrame("Frame")
    swings:SetScript("OnEvent", blow)
    pcall(swings.RegisterEvent, swings, "PLAYER_SWING")
    gate = platform.Gate.OnChange(refresh)
    self:OnSettings(db)
    tests = ui.anchors.OnTest(function(on)
        testing = on
        refresh()
    end)
end

function StealthGuard:OnSettings(db)
    settings = db
    refresh()
end

function StealthGuard:OnDisable()
    if events then events.Stop() end
    if gate then gate.Stop() end
    if tests then tests.Stop() end
    testing = false
    if swings then swings:UnregisterAllEvents() end
    stopTicker()
    stopClock()
    settings, problems, lastAt = nil, nil, nil
    if frame then frame:Hide() end
end
