-- PvP Coach, a trial the owner tries in the game before any of it joins another feature. Three parts, each its own
-- toggle:
-- Failed press: when the client refuses a press, the reason in a word or two, "No energy", "Not ready", "Get behind",
-- for a second over the column under the character, in combat too. The reason is the client's own error, named by
-- GetGameMessageInfo, else its text compared with the client's string; UI_ERROR_MESSAGE's payload carries no secret
-- flag in SystemDocumentation.lua, and a secret text goes to the label as it is, with no compare.
-- Matchup tips: a target that is an enemy player whose class Lua reads, as in the open world or a duel, gets how a
-- rogue beats that class, out of combat only. In a battleground the class is secret and the box shows nothing.
-- Gate check: in a battleground's waiting room, and with "Check now" in the settings, what is missing: the PvP trinket
-- not worn or on cooldown, Vanish, Blind, Sprint, Evasion or Kick on no bound key or on cooldown, no healing potion or
-- healthstone, no bandage. Ideas and tips taken from PvPBootcamp (CooldownRow.lua, Cards.lua, PvPBootcamp.lua).
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data
local Secret = platform.Secret

-- Seconds the reason of a failed press shows.
local FLASH = 1
-- Seconds after entering a battleground before the gate check: bags and bars are read by then.
local GATE_DELAY = 5
-- Seconds the gate check stays on the screen.
local GATE_SHOWN = 20
-- The box's lines: a heading, then up to LINES lines, LINE pixels apart.
-- The box hugs its longest line, PAD pixels in from its dark background.
local LINES, LINE, BOX_WIDTH, PAD = 5, 16, 440, 10

-- The client's errors for a refused press, by the name GetGameMessageInfo gives each (the GlobalStrings key), with the
-- client's text when the global exists, and the reason shown.
local REASONS = {
    { "ERR_OUT_OF_ENERGY", ERR_OUT_OF_ENERGY, "No energy" },
    { "SPELL_FAILED_NOT_READY", SPELL_FAILED_NOT_READY, "Not ready" },
    { "ERR_ABILITY_COOLDOWN", ERR_ABILITY_COOLDOWN, "Not ready" },
    { "ERR_SPELL_COOLDOWN", ERR_SPELL_COOLDOWN, "Not ready" },
    { "ERR_ITEM_COOLDOWN", ERR_ITEM_COOLDOWN, "Not ready" },
    { "SPELL_FAILED_NO_COMBO_POINTS", SPELL_FAILED_NO_COMBO_POINTS, "No combo points" },
    { "ERR_OUT_OF_RANGE", ERR_OUT_OF_RANGE, "Out of range" },
    { "SPELL_FAILED_OUT_OF_RANGE", SPELL_FAILED_OUT_OF_RANGE, "Out of range" },
    { "ERR_SPELL_OUT_OF_RANGE", ERR_SPELL_OUT_OF_RANGE, "Out of range" },
    { "ERR_BADATTACKPOS", ERR_BADATTACKPOS, "Too far" },
    { "SPELL_FAILED_TOO_CLOSE", SPELL_FAILED_TOO_CLOSE, "Too close" },
    { "SPELL_FAILED_NOT_BEHIND", SPELL_FAILED_NOT_BEHIND, "Get behind" },
    { "SPELL_FAILED_UNIT_NOT_INFRONT", SPELL_FAILED_UNIT_NOT_INFRONT, "Face the target" },
    { "ERR_BADATTACKFACING", ERR_BADATTACKFACING, "Face the target" },
    { "SPELL_FAILED_ONLY_STEALTHED", SPELL_FAILED_ONLY_STEALTHED, "Needs Stealth" },
    { "SPELL_FAILED_TARGET_AFFECTING_COMBAT", SPELL_FAILED_TARGET_AFFECTING_COMBAT, "Target in combat" },
    { "SPELL_FAILED_LINE_OF_SIGHT", SPELL_FAILED_LINE_OF_SIGHT, "Not in sight" },
    { "SPELL_FAILED_SPELL_IN_PROGRESS", SPELL_FAILED_SPELL_IN_PROGRESS, "Busy" },
    { "SPELL_FAILED_STUNNED", SPELL_FAILED_STUNNED, "Stunned" },
    { "SPELL_FAILED_REAGENTS", SPELL_FAILED_REAGENTS, "No reagent" },
    { "SPELL_FAILED_BAD_TARGETS", SPELL_FAILED_BAD_TARGETS, "Wrong target" },
    { "ERR_GENERIC_NO_TARGET", ERR_GENERIC_NO_TARGET, "No target" },
    { "SPELL_FAILED_EQUIPPED_ITEM_CLASS", SPELL_FAILED_EQUIPPED_ITEM_CLASS, "Wrong weapon" },
}
-- A text with a name filled in, "Missing reagent: %s", is known by what comes before it.
local reasonByName, reasonByText, reasonByStart = {}, {}, {}
for _, reason in ipairs(REASONS) do
    reasonByName[reason[1]] = reason[3]
    if type(reason[2]) == "string" then
        local start = reason[2]:match("^(.-)%%[%d$]*s")
        if not start then
            reasonByText[reason[2]] = reason[3]
        elseif start ~= "" then
            reasonByStart[start] = reason[3]
        end
    end
end

local function reasonOf(message)
    if reasonByText[message] then return reasonByText[message] end
    for start, reason in pairs(reasonByStart) do
        if message:sub(1, #start) == start then return reason end
    end
end

-- How a rogue beats each class, by the class's file name; adapted from PvPBootcamp's Cards.lua.
local TIPS = {
    WARRIOR = { "Warrior", {
        "Open with Cheap Shot; he trinkets it, so keep Gouge next",
        "Berserker Rage breaks Sap and Gouge: wait out its 10 s",
        "Hit his back during Retaliation: it counters the front only",
        "Save your trinket for Intimidating Shout, his only fear",
        "Keep Crippling Poison up: in combat only Intercept catches you",
    } },
    PALADIN = { "Paladin", {
        "Pool Energy through Divine Shield, no Kidney Shot into it",
        "Evasion against Retribution, not against Holy",
        "Kick Holy Light or Flash of Light: 5 s without Holy",
        "Keep your poisons on: every Cleanse costs him mana",
        "No slow, no interrupt: Vanish, Sap, open again",
    } },
    HUNTER = { "Hunter", {
        "Stay inside 8 yards, where his shots do not work",
        "Hunter's Mark sees you through Vanish for 2 min",
        "Scatter Shot brings a trap: keep off the spot he stood on",
        "Deterrence: stop swinging, pool Energy, stun as it ends",
        "Wing Clipped? Improved Sprint gets you back inside 8 yards",
    } },
    ROGUE = { "Rogue", {
        "Open first: the first stun usually wins",
        "A Distract on you means a Rogue is near: turn and look",
        "Unless he is Human, his trinket cannot break Kidney Shot",
        "Out of stuns? Blind him and restealth for a second opener",
        "Death Mark on you: Gouge or Blind him so less is stored",
    } },
    PRIEST = { "Priest", {
        "He cannot cure poisons: keep Mind-numbing and Wound on him",
        "Your trinket breaks Psychic Scream and Mind Control",
        "Kick the heal he leaves Shadowform for",
        "Push him low: a failed Shadow Word: Death costs him 30%",
    } },
    SHAMAN = { "Shaman", {
        "Evasion through his Windfury burst: it is all melee",
        "Kill Poison Cleansing Totem or your poisons fall off",
        "Kick Healing Wave or Lightning Bolt: 5 s without Nature",
        "Frost Shock or Earthbind slows you: Improved Sprint clears it",
        "He has no fear, charm or Polymorph: do not hold your trinket",
    } },
    MAGE = { "Mage", {
        "Sap him first, then open at full Energy",
        "Kick Polymorph: its school is locked for 5 s",
        "Polymorphed? Trinket at once",
        "Frost Nova roots you: Improved Sprint or Vanish frees you",
        "Ice Block: stay on him, pool Energy, stun as it breaks",
    } },
    WARLOCK = { "Warlock", {
        "Kick Fear and Howl of Terror; Death Coil has no cast",
        "Trinket Fear or Seduction, not Death Coil",
        "Burst inside Cheap Shot and Kidney Shot, before his first Fear",
        "A Felhunter helps him spot you in Stealth",
        "His DoTs pull you out of Vanish: plan no reset",
    } },
    DRUID = { "Druid", {
        "Open first: Faerie Fire stops your Stealth",
        "Kick Regrowth, Healing Touch and Entangling Roots",
        "Crippling Poison makes him shift, and every shift costs mana",
        "Do not trade hits with a Bear: Gouge or Blind it and wait",
        "Wound Poison cuts his HoTs and Regrowth",
    } },
}

-- The spells that save a fight, checked at the gates: each by its ranks in data.spells.
local SAVERS = {
    { "Vanish", data.spells.vanish },
    { "Blind", data.spells.blind },
    { "Sprint", data.spells.sprint },
    { "Evasion", data.spells.evasion },
    { "Kick", data.spells.kick },
}
-- The PvP trinkets a rogue wears, by item ID, as ThousandKnives/Cooldowns.lua lists them on this client: Forever's
-- Greater Insignia of the Alliance and of the Horde, and the old rogue Insignia of each.
local TRINKETS = { [274445] = true, [274444] = true, [18857] = true, [18849] = true }
local TRINKET_SLOTS = { 13, 14 }

-- The gate check's lines and its showing in the box, defined below the reads they need; the settings section's status
-- line calls both.
local lack, showGate

local PvpCoach = platform.Feature("pvp-coach", {
    title = "PvP Coach",
    icon = { spell = data.spells.kick[1] },
    description = "Says why a press failed, how to beat a class and what you lack, so you fix it in time.",
    defaults = {
        enabled = false,
        flash = true,
        tips = true,
        gate = true,
        flashLayout = { point = { "BOTTOM", "UIParent", "CENTER", 0, -64 } },
        boxLayout = { point = { "TOPLEFT", "UIParent", "TOPLEFT", 16, -210 } },
    },
    options = {
        { key = "flash", kind = "toggle", label = "Say why a press failed" },
        { key = "tips", kind = "toggle", label = "Tips on enemy players, out of combat" },
        { key = "gate", kind = "toggle", label = "Gate check in battlegrounds" },
    },
    status = function()
        local missing = lack()
        return {
            text = #missing == 0 and "Gate check: nothing missing" or "Gate check: " .. table.concat(missing, "; "),
            button = "Check now",
            click = function() showGate() end,
        }
    end,
})

-- flash: the failed press's holder and label; box: the holder of the tips and the gate check, its heading and lines;
-- shows: what the box shows, "tips", "gate", "example" or nil.
local flash, box, shows
local settings, events, test
-- Each flash, box content and battleground entry takes a new number, so a timer of an older one does nothing.
local flashCount, boxCount, zoneCount = 0, 0, 0
-- The instance kind last seen, so the gate check runs once each time the player enters a battleground.
local lastKind

-- Reading the client ----------------------------------------------------------------------------------------------

-- value if it is plain, else nil; a refused call gives nil too.
local function plain(ok, value)
    if ok and not Secret.Is(value) then return value end
end

local function knownRank(ranks)
    for i = #ranks, 1, -1 do
        if C_SpellBook.IsSpellKnown(ranks[i]) then return ranks[i] end
    end
end

-- The key binding command of an action slot on the client's bars, or nil for a slot no key presses directly: page 2,
-- the bonus bars past the stealth bar. Slots 73 to 120 are the stance bars, Stealth's among them, on the main bar's keys.
local BARS = {
    { 1, 12, "ACTIONBUTTON" }, { 25, 36, "MULTIACTIONBAR3BUTTON" }, { 37, 48, "MULTIACTIONBAR4BUTTON" },
    { 49, 60, "MULTIACTIONBAR2BUTTON" }, { 61, 72, "MULTIACTIONBAR1BUTTON" }, { 73, 120, "ACTIONBUTTON" },
    { 145, 156, "MULTIACTIONBAR5BUTTON" }, { 157, 168, "MULTIACTIONBAR6BUTTON" }, { 169, 180, "MULTIACTIONBAR7BUTTON" },
}
local function commandOf(slot)
    for _, bar in ipairs(BARS) do
        if slot >= bar[1] and slot <= bar[2] then return bar[3] .. ((slot - bar[1]) % 12 + 1) end
    end
end

local function bound(command)
    local key = command and plain(pcall(GetBindingKey, command))
    return type(key) == "string" and key ~= ""
end

-- spellID -> true for every spell on an action slot that a bound key presses: a spell, or a macro that casts it. A
-- macro slot may give the macro's index or, on this client, the spell it shows (PvPBootcamp.lua), so both count.
local function onKeys()
    local keyed = {}
    for _, bar in ipairs(BARS) do
        for slot = bar[1], bar[2] do
            local ok, kind, id = pcall(GetActionInfo, slot)
            if ok and not Secret.Is(kind) and not Secret.Is(id) and type(id) == "number" and bound(commandOf(slot)) then
                if kind == "spell" or kind == "macro" then keyed[id] = true end
                if kind == "macro" then
                    local spell = plain(pcall(GetMacroSpell, id))
                    if type(spell) == "number" then keyed[spell] = true end
                end
            end
        end
    end
    return keyed
end

local function anyOf(ranks, set)
    for _, id in ipairs(ranks) do
        if set[id] then return true end
    end
    return false
end

-- Whether a spell's cooldown runs now, past the global one: isActive and isOnGCD never turn secret
-- (SpellSharedDocumentation.lua), so this reads in a battleground too.
local function cooling(spellID)
    local ok, cd = pcall(C_Spell.GetSpellCooldown, spellID)
    if not ok or type(cd) ~= "table" then return false end
    return cd.isActive == true and cd.isOnGCD ~= true
end

-- "worn", "cooling", "missing" for the PvP trinket, or nil when the slots do not read.
local function trinket()
    for _, slot in ipairs(TRINKET_SLOTS) do
        local id = plain(pcall(GetInventoryItemID, "player", slot))
        if id and TRINKETS[id] then
            local ok, start, duration = pcall(GetInventoryItemCooldown, "player", slot)
            if ok and not Secret.Is(start) and not Secret.Is(duration) and type(start) == "number" and start > 0
                and type(duration) == "number" and duration > 1.5 and start + duration > GetTime() then
                return "cooling"
            end
            return "worn"
        end
    end
    return "missing"
end

-- What the bags hold that heals: "potion" for a healing potion or a healthstone, "bandage". By the item's English name,
-- as the client's fonts are English (docs/ARCHITECTURE.md); the link's name stands in for one not cached yet.
local function heals()
    local found = {}
    for _, item in ipairs(platform.Bags.Items()) do
        local name = C_Item.GetItemNameByID(item.itemID)
        if type(name) ~= "string" and type(item.link) == "string" then name = item.link:match("%[(.-)%]") end
        if type(name) == "string" then
            if name:find("Healing Potion$") or name:find("Healthstone$") then found.potion = true end
            if name:find("Bandage$") then found.bandage = true end
        end
    end
    return found
end

-- The gate check: a list of lines, one per thing missing, empty when nothing is.
lack = function()
    local lines = {}
    local worn = trinket()
    if worn == "missing" then lines[#lines + 1] = "PvP trinket not worn" end
    if worn == "cooling" then lines[#lines + 1] = "PvP trinket on cooldown" end
    local keyed = onKeys()
    local unkeyed, cooldown = {}, {}
    for _, saver in ipairs(SAVERS) do
        local known = knownRank(saver[2])
        if known then
            if not anyOf(saver[2], keyed) then unkeyed[#unkeyed + 1] = saver[1] end
            if cooling(known) then cooldown[#cooldown + 1] = saver[1] end
        end
    end
    if #unkeyed > 0 then lines[#lines + 1] = "Not on a key: " .. table.concat(unkeyed, ", ") end
    if #cooldown > 0 then lines[#lines + 1] = "On cooldown: " .. table.concat(cooldown, ", ") end
    local held = heals()
    if not held.potion then lines[#lines + 1] = "No healing potion or healthstone" end
    if not held.bandage then lines[#lines + 1] = "No bandage" end
    return lines
end

-- The frames ------------------------------------------------------------------------------------------------------

local function newFlash()
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(240, 28)
    holder.label = ui.Label(holder, { size = "big" })
    holder.label:SetPoint("CENTER")
    holder.label:SetTone("bad")
    holder:Hide()
    return holder
end

local function newBox()
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(BOX_WIDTH, (LINES + 1) * LINE + 2 * PAD)
    holder.back = holder:CreateTexture(nil, "BACKGROUND")
    holder.back:SetAllPoints()
    holder.back:SetColorTexture(0, 0, 0, 0.7)
    -- Each line starts at the box's left edge: the text hangs from the label's point, left-justified.
    local function row(i)
        local label = ui.Label(holder, { size = "normal" })
        label:SetPoint("TOPLEFT", PAD, -PAD - LINE / 2 - i * LINE)
        label.text:ClearAllPoints()
        label.text:SetPoint("LEFT")
        return label
    end
    holder.heading = row(0)
    holder.heading:SetTone("warn")
    holder.lines = {}
    for i = 1, LINES do holder.lines[i] = row(i) end
    holder:Hide()
    return holder
end

-- Shows heading and lines in the box, as what, for seconds or until something else takes it.
local function fill(what, heading, lines, tone, seconds)
    boxCount = boxCount + 1
    shows = what
    local mine = boxCount
    box.heading:SetText(heading)
    for i, line in ipairs(box.lines) do
        line:SetText(lines[i] or "")
        line:SetTone(tone)
    end
    local width, rows = box.heading.text:GetStringWidth(), 1
    for i, line in ipairs(box.lines) do
        if lines[i] then
            width, rows = math.max(width, line.text:GetStringWidth()), i + 1
        end
    end
    box:SetSize(math.max(width, 120) + 2 * PAD, rows * LINE + 2 * PAD)
    box:Show()
    if seconds then
        C_Timer.After(seconds, function()
            if boxCount == mine then box:Hide() end
        end)
    end
end

local function clearBox()
    boxCount = boxCount + 1
    shows = nil
    if box then box:Hide() end
end

-- Failed press ----------------------------------------------------------------------------------------------------

-- reason, a plain word or the client's secret text, shows for FLASH seconds.
local function showFlash(reason)
    flashCount = flashCount + 1
    local mine = flashCount
    flash.label:SetText(reason)
    flash:Show()
    C_Timer.After(FLASH, function()
        if flashCount == mine and not ui.anchors.Testing() then flash:Hide() end
    end)
end

local function onError(errorType, message)
    if not settings.flash then return end
    local name = plain(pcall(GetGameMessageInfo, errorType))
    local reason = name and reasonByName[name]
    if not reason and Secret.Is(message) then return showFlash(message) end
    if not reason and type(message) == "string" then reason = reasonOf(message) end
    if reason then showFlash(reason) end
end

-- Matchup tips ----------------------------------------------------------------------------------------------------

-- The class file name of the target if it is an enemy player whose class reads, else nil.
local function enemyClass()
    if not UnitExists("target") then return nil end
    if plain(pcall(UnitIsPlayer, "target")) ~= true then return nil end
    if plain(pcall(UnitCanAttack, "player", "target")) ~= true then return nil end
    local ok, _, token = pcall(UnitClass, "target")
    return plain(ok, token)
end

local function showTips()
    if not settings.tips or InCombatLockdown() then return end
    local tips = TIPS[enemyClass() or ""]
    if tips then
        fill("tips", "How to beat a " .. tips[1], tips[2], "normal")
    elseif shows == "tips" then
        clearBox()
    end
end

-- Gate check ------------------------------------------------------------------------------------------------------

showGate = function()
    local lines = lack()
    if #lines == 0 then
        fill("gate", "Gate check", { "Nothing missing" }, "good", GATE_SHOWN)
    else
        fill("gate", "Gate check", lines, "bad", GATE_SHOWN)
    end
end

local function onZone()
    local _, kind = IsInInstance()
    local entered = kind == "pvp" and lastKind ~= "pvp"
    lastKind = kind
    zoneCount = zoneCount + 1
    if not entered or not settings.gate then return end
    local mine = zoneCount
    C_Timer.After(GATE_DELAY, function()
        local _, now = IsInInstance()
        if zoneCount == mine and settings.gate and now == "pvp" and not InCombatLockdown() then
            showGate()
        end
    end)
end

-- Unlocked, both frames show an example, so their movers show and can be dragged.
local function onTest(on)
    if on then
        flash.label:SetText("Not ready")
        flash:Show()
        fill("example", "How to beat a Mage", TIPS.MAGE[2], "normal")
    else
        flash:Hide()
        if shows == "example" then clearBox() end
    end
end

function PvpCoach:OnEnable(db)
    flash = flash or newFlash()
    box = box or newBox()
    self:OnSettings(db)
    ui.anchors.Screen(flash, db.flashLayout, "Failed Press")
    ui.anchors.Screen(box, db.boxLayout, "PvP Coach")
    lastKind = nil
    events = platform.Events.Listen({
        UI_ERROR_MESSAGE = onError,
        PLAYER_TARGET_CHANGED = showTips,
        PLAYER_REGEN_ENABLED = showTips,
        PLAYER_REGEN_DISABLED = clearBox,
        UNIT_FACTION = function(unit) if unit == "target" then showTips() end end,
        PLAYER_ENTERING_WORLD = onZone,
        ZONE_CHANGED_NEW_AREA = onZone,
    })
    test = ui.anchors.OnTest(onTest)
    onZone()
end

function PvpCoach:OnSettings(db)
    settings = db
    if not db.flash and flash then flash:Hide() end
    if not db.tips and shows == "tips" then clearBox() end
end

function PvpCoach:OnDisable()
    if events then events.Stop() end
    if test then test.Stop() end
    events, test = nil, nil
    flashCount, zoneCount = flashCount + 1, zoneCount + 1
    if flash then flash:Hide() end
    clearBox()
end
