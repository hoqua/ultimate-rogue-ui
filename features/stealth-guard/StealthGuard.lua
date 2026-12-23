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

local FILTER = "HARMFUL"
-- Where Lua cannot read the player's debuffs, the client paints the warn, over Vanish or as Stealth in its place,
-- while it shows one of those others put on the player that is no crowd control: a Recently Bandaged of his own or a
-- stun breaks no stealth. Nothing else the client offers tells periodic damage apart: it rejects spell IDs for harmful
-- auras on the player except NeverSecret spells (Blizzard_AuraContainerUtil.CanApplyIdentityCandidateFilters), and a
-- dispel type cannot, as a bleed may have none and Hamstring has none (DoesAuraPassCandidateFilters).
local CLIENT_FILTER = "HARMFUL|!PLAYER|!CROWD_CONTROL"
-- Debuffs that last five minutes at most: nothing permanent, no Resurrection Sickness.
local CANDIDATE = { maxDuration = 300 }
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
-- In combat Lua cannot read the player's debuffs, so it guesses a DoT from the beat of the hits on him: a periodic
-- aura ticks every TICK seconds on the server's own timer. A tick lands up to LATE off the beat: the server's world
-- update step, network jitter and the frame the event arrives on, each well under a tenth of a second (inferred, to be
-- measured in game); a swing timer of 2.6 or 3.4 s stays outside it. BEATS steps in a row make the guess, so it comes
-- with the third tick, and hits stay HISTORY seconds, so a swing named once spoils its beat for three beats.
local TICK, LATE, BEATS, HISTORY = 3.0, 0.2, 2, 10
-- What only a weapon swing gets, as UNIT_COMBAT words and WOUND flags (CombatFeedback.lua): a tick is never missed,
-- dodged, parried or blocked, nor crushing or glancing.
local SWING_WORDS = { MISS = true, DODGE = true, PARRY = true, BLOCK = true }
local SWING_FLAGS = { CRUSHING = true, GLANCING = true, BLOCK_REDUCED = true, BLOCK = true }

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

-- Pure display decision. nil auras means unknown, distinct from a known empty list; dot is the guess from the beat of
-- the hits. view.chips is the row, left to right: Stealth, then Vanish while it is the way out. Stealth stands while
-- combat, its own cooldown or a debuff keeps it out, in combat with the count to leaving it; in stealth only while a
-- debuff would undo it. Any debuff Lua reads in the way makes Stealth bad: a block, a reveal, or damage that breaks
-- stealth at its next tick. While a DoT ticks a ready Vanish stands in warn, as it hides the rogue only until that tick.
-- Where Lua cannot read the debuffs and no Stealth of its own stands, "unread" is Stealth as the client paints it in
-- warn, only while it shows a debuff: a guess, not a read.
local function assess(stealth, vanish, combat, auras, hidden, dot)
    local view = { native = not auras, chips = {}, marked = false }
    local blocked, bleeding
    for _, aura in ipairs(auras or {}) do
        if aura.kind == "reveals" then view.marked = true end
        if aura.kind == "blocks" then blocked = true end
        if aura.kind == "breaks" then bleeding = true end
    end
    local tone = auras and auras[1] and "bad"
    local stop = blocked or bleeding
    -- The client's warn: a ready Vanish would hide the rogue only until the next tick. In combat only while the hits
    -- keep a DoT's beat, so a Hamstring or a Dazed leaves it off.
    local guess = view.native and (dot or not combat)
    local fight = combat and not hidden
    local cooling = not hidden and stealth ~= nil and stealth.cooling
    if fight or cooling or tone then
        view.chips[1] = { part = "stealth", tone = fight and "bad" or tone or "normal",
            cooldown = cooling and stealth.id or nil, count = fight }
    elseif guess and stealth then
        view.chips[1] = { part = "unread" }
    end
    -- A block stops Vanish too. Out of combat a cooling Vanish is slower than Stealth, and shows only as the way out.
    local ready = not vanish or not vanish.cooling
    if not hidden and vanish and not blocked and (combat or ((cooling or bleeding) and ready)) then
        view.chips[#view.chips + 1] = { part = "vanish", tone = vanish.cooling and "normal" or bleeding and "warn" or "good",
            cooldown = vanish.cooling and vanish.id or nil, cover = guess and not vanish.cooling }
    end
    if hidden or not stealth then view.alarm = "drop"
    elseif combat or stop then view.alarm = "raise"
    elseif not auras then view.alarm = "drop"
    elseif stealth.cooling then view.alarm = "keep"
    else view.alarm = "ring" end
    return view
end

local settings, events, gate, ticker, clock, swings, update
-- Whether the part shows test mode's sample, while the player places the frames; the subscription to test mode.
local testing, tests
local frame, count, cover
-- The chips by part: stealth and vanish, and unread, a frame in Stealth's place whose Stealth the client paints.
local chips = {}
local fighting, problems, alarmed, marked
-- GetTime() of the player's last blow given or taken in this fight; nil out of combat.
local lastAt
-- The hits on the player this fight, by school, oldest first: { at = GetTime(), swing = whether the payload names a
-- weapon swing }. The guess they made when last drawn.
local hits, suspected = {}, false

-- The frame: one row of the chips, each CHIP square, from the left edge, GAP apart. Stealth carries every warning, the
-- count to leaving combat in the big font among them, so it keeps the size it had; Vanish grows to it.
local CHIP, GAP = 44, 8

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

-- The count on Stealth; Stealth in bad without one says the fight holds the player with no end in sight.
local function showCount()
    local left = chips.stealth:IsShown() and secondsLeft()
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

-- Whether b lies a whole number of beats, one or more, from a.
local function onBeat(a, b)
    local apart = math.abs(a - b)
    local beats = math.floor(apart / TICK + 0.5)
    return beats >= 1 and math.abs(apart - beats * TICK) <= LATE
end

-- Whether the hits keep a DoT's beat now: in one school, a hit within the last beat and BEATS hits before it, each a
-- beat before the next, none of them a swing, and no swing of that school on their beat.
local function dotSuspected()
    local now = GetTime()
    for _, list in pairs(hits) do
        for i = #list, 1, -1 do
            local last = list[i]
            if now - last.at > TICK + LATE then break end
            local steps, at = 0, last.at
            if not last.swing then
                for j = i - 1, 1, -1 do
                    local before = list[j]
                    if not before.swing and math.abs(at - before.at - TICK) <= LATE then
                        steps, at = steps + 1, before.at
                    end
                end
            end
            local swung = false
            for _, other in ipairs(list) do swung = swung or other.swing and onBeat(last.at, other.at) end
            if steps >= BEATS and not swung then return true end
        end
    end
    return false
end

-- Redraws only when the guess changed, so the swipes are not restarted on every hit.
local function recheck()
    if dotSuspected() ~= suspected then update() end
end

local function record(word, flag, school)
    if platform.Secret.Is(flag) or platform.Secret.Is(school) then return end
    local swing = SWING_WORDS[word] or (word == "WOUND" and SWING_FLAGS[flag])
    if word ~= "WOUND" and not swing then return end
    local list, now = hits[school] or {}, GetTime()
    hits[school] = list
    while list[1] and now - list[1].at > HISTORY do table.remove(list, 1) end
    list[#list + 1] = { at = now, swing = swing or false }
end

local function onHit(_, word, flag, _, school)
    if platform.Secret.Is(word) or PEACEFUL[word] then return end
    if fighting then record(word, flag, school) end
    blow()
    recheck()
end

local function draw(view)
    for _, chip in pairs(chips) do chip:Hide() end
    cover:Hide()
    for i, state in ipairs(view.chips) do
        local chip = chips[state.part]
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * (CHIP + GAP), 0)
        if state.tone then
            chip:Display(state.tone, state.cooldown and C_Spell.GetSpellCooldownDuration(state.cooldown, true))
            -- The combat count stands where the cooldown's own numbers would.
            chip.cooldown:SetHideCountdownNumbers(state.count == true)
        end
        chip:Show()
        if state.cover then cover:Show() end
    end
    showCount()
end

local function stopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

local function stopClock()
    if clock then clock:Cancel() end
    clock = nil
end

-- A long Vanish cooldown should not reset both swipes four times a second.
-- Poll only for a missing end event. Ordinary cooldown updates also catch a changed duration.
local waitingStealth, waitingVanish
local function finished(id)
    if not id then return false end
    local info = C_Spell.GetSpellCooldown(id)
    return not info or not info.isActive or info.isOnGCD
end

-- Test mode's sample: Stealth in combat and Vanish warn for a DoT, both chips the frame holds.
local function sampleView()
    return { chips = { { part = "stealth", tone = "bad" }, { part = "vanish", tone = "warn" } } }
end

function update()
    if not settings then return end
    if testing then
        draw(sampleView())
        return
    end
    local stealth, vanish = route(data.spells.stealth), route(data.spells.vanish)
    suspected = dotSuspected()
    local view = assess(stealth, vanish, fighting, problems, IsStealthed(), suspected)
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
    -- In combat the count runs down and a missed beat ends the guess without an event.
    if fighting then clock = clock or C_Timer.NewTicker(0.1, function() showCount() recheck() end) else stopClock() end
end

local function refresh()
    if not settings then return end
    problems = not fighting and platform.Gate.Allows("auraRead") and readProblems() or nil
    update()
end

local function build()
    local box = CreateFrame("Frame", nil, UIParent)
    box:SetSize(2 * CHIP + GAP, CHIP)
    local texture = C_Spell.GetSpellTexture(data.spells.stealth[1])
    chips.stealth = ui.SpellChip(box, texture, CHIP)
    chips.vanish = ui.SpellChip(box, C_Spell.GetSpellTexture(data.spells.vanish[1]), CHIP)
    local client = { unit = "player", filter = CLIENT_FILTER, candidate = CANDIDATE }
    cover = ui.AuraCover(chips.vanish, client)
    ui.IconEdge(cover):SetTone("warn")
    chips.unread = CreateFrame("Frame", nil, box)
    chips.unread:SetSize(CHIP, CHIP)
    local unread = ui.SpellChip(ui.AuraCover(chips.unread, client), texture, CHIP)
    unread:SetAllPoints()
    unread:Display("warn")
    count = ui.Label(chips.stealth.edge, { size = "big" })
    count:SetPoint("CENTER", chips.stealth)
    count:Hide()
    frame = box
end

-- Shows or hides the part. The weapons' secure buttons hang under it in the column, so the client protects the frame too
-- and in combat it shows or hides only after the fight, by the last wish; its alpha answers at once.
local wanted
local function showPart(on)
    wanted = on
    frame:SetAlpha(on and 1 or 0)
    local function follow() frame:SetShown(wanted) end
    if ui.anchors.Movable(frame) then follow() else platform.Gate.When("protected", follow) end
end

function StealthGuard:OnEnable(db)
    if not frame then build() end
    -- Right of the column under the character, beside the resources, over the weapon buttons.
    ui.anchors.Column.Dock(frame, "stealth")
    showPart(true)
    fighting = InCombatLockdown() or UnitAffectingCombat("player")
    -- A fight already on when RogueUI loads counts from now.
    lastAt = fighting and GetTime() or nil
    hits = {}
    alarmed, marked = false, nil
    events = platform.Events.Listen({
        UNIT_AURA = refresh,
        -- Whatever started the fight was a blow.
        PLAYER_REGEN_DISABLED = function() fighting, lastAt, hits = true, GetTime(), {} refresh() end,
        PLAYER_REGEN_ENABLED = function() fighting, lastAt, hits = false, nil, {} refresh() end,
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
    if frame then showPart(false) end
end
