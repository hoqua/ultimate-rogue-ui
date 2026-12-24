-- TimerList: a column of timer bars on the screen that several features fill. A list is known by its name: every
-- feature that asks for "timers" gets the same list and adds its rows with an order. The list keeps the rows in that
-- order, shows a row only while its timer runs, and the rows below move up to close the gap.
-- Two kinds of row wear one look, the theme's TimerBar skin. An aura row is a slot of the client's AuraContainer: the
-- client shows it while the aura is up and fills its icon, spell name, countdown and draining bar itself, secret or
-- not. A Lua row is a frame the feature sets from a timer of its own, as Sap does from its cast.
-- No row's place or height reaches Lua while auras are secret, so the rows stack the way Plater stacks aura slots on
-- this client: each row hangs from a foot, a 1x1 frame that never hides, and the next foot hangs from the row's
-- bottom. A hidden row collapses (SetCollapsesLayout): the foot below it takes the row's own anchor, the foot above,
-- and the next row moves up into its place. Aura buttons forbid untrusted layout scripts
-- (UntrustedLayoutScriptExecution, Blizzard_AuraButton.xml), and the client lets only frames with that aspect anchor to
-- them, so the feet and the Lua rows inherit DisableUntrustedLayoutScriptsTemplate.
-- The access an aura button denies the addon while auras are secret travels down its anchor family: a Lua row that
-- hung below an aura button turned forbidden in combat, so its timer stopped and it could not hide, and its target's
-- Sap showed twice. So the Lua rows lead the list, whatever their order: they and their feet hang only from the list's
-- top and from each other, and the aura rows hang below them. An aura button may hang from the addon's frame; no frame
-- the addon touches hangs from an aura button.
-- The list stands in the column under the character (anchors.Column), centred on it, as wide as the width the timers
-- feature sets (List:SetWidth), and takes the screen's scale from it: icon, text and bar grow together in every skin. Its frame keeps room for one row: which rows show is
-- the client's to know while auras are secret, and room for every row would grow the column past the screen's bottom,
-- where the client would push the whole column up. The rows below the first hang under the frame.
-- In test mode (anchors.OnTest) the list shows sample rows over its own, one per kind of the rows it has on, up to
-- SAMPLES, in its order with the spell's icon and name, and its frame takes their height, so its mover shows the room
-- the timers of a fight take. They go at once when test mode ends; the frame shrinks back after combat.
-- Parts for skins, on every row: size (the height the skin may draw in; the row is GAP taller, the gap below), kind,
-- icon, bar (a StatusBar that drains from the right towards the icon), back (the bar's background), name and time.
-- Every skin draws the bar across the row's whole width and the icon left of the row, outside it, as the Riposte and
-- Kick cues stand left of the energy bar: at the resources' width a timer's bar lines up with theirs.
-- As icons (List:SetIcons) the rows are square icons in a line from the list's left edge, each with its time in the
-- middle, without name or bar: the next foot hangs from the row's right side, and a hidden icon collapses the same way.
local _, ns = ...

local Store, Gate = ns.platform.Store, ns.platform.Gate
local Theme = ns.ui.Theme

-- The width a list and a sample row start at: the default of a part of the column, which loads after this file.
local function defaultWidth()
    return select(4, ns.ui.anchors.Column.Widths())
end

-- The lists there are, by name: their slot in the column, and the sound their timers ring until the player picks
-- another.
local LISTS = {
    timers = { slot = "timers", sound = "alarm3" },
}
local HEIGHT, GAP = 22, 2
local ROW = HEIGHT + GAP
-- An icon's side, the space it takes with the gap to the next one, and the size of its time.
local ICON, ICON_TEXT = 34, 16
local CELL = ICON + 4
-- The most sample rows a list shows in test mode, and the time and fill each shows, top down.
local SAMPLES = 4
local SAMPLE_TIMES = { { "18", 0.9 }, { "11", 0.6 }, { "6", 0.35 }, { "2.4", 0.12 } }
local LAYOUT = "DisableUntrustedLayoutScriptsTemplate"

-- The countdown: tenths under 5 s, whole seconds under a minute, then m:ss, in the theme's countdown colors (warn,
-- then bad, in the last seconds). Aura rows get it as the client's numeric rule formatter, which Plater builds the
-- same way on this client, and the theme's countdown curve; Lua rows format and color their own time alike.
local formatter
local function durationText()
    if formatter == nil then
        formatter = false
        if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
            local ok, made = pcall(function()
                local f = C_StringUtil.CreateNumericRuleFormatter()
                f:AddBreakpoint({ threshold = 0, step = 0.1, format = "%.1f" })
                f:AddBreakpoint({ threshold = 5, step = 1, format = "%d" })
                f:AddBreakpoint({ threshold = 60, format = "%d:%02d", components = { { div = 60 }, { mod = 60 } } })
                return f
            end)
            formatter = ok and made or false
        end
    end
    -- Without the formatter the client counts down in its own default format.
    return formatter and { textFormatter = formatter } or {}
end

local function clock(left)
    if left >= 60 then return ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)) end
    if left >= 5 then return ("%d"):format(math.floor(left)) end
    return ("%.1f"):format(left)
end

-- A row's own bar color: { r, g, b }, each from 0 to 1, or nil for the theme's color of its kind.
local function colorOf(color, who)
    if color == nil then return nil end
    local ok = type(color) == "table"
    for i = 1, 3 do ok = ok and type(color[i]) == "number" and color[i] >= 0 and color[i] <= 1 end
    if not ok then error(who .. ": a color is { r, g, b }, each from 0 to 1, or nil for the theme's", 3) end
    return { color[1], color[2], color[3] }
end

-- Paints a built row's bar in color, a checked copy, or in its kind's color with nil: the TimerBar skin of every theme
-- reads row.color, so the theme draws it again now, and the color stays through every theme switch.
local function paint(frame, color)
    frame.color = color
    Theme.Refresh(frame)
end

local function setShape(row, icons, width)
    row.icons = icons
    row:SetSize(icons and CELL or width, icons and CELL or ROW)
end

-- Runs after every skin: turns the row the theme drew into an icon with its time in the middle, or shows the bar's
-- parts again. The time is the bar's child, so the bar stays, clear, over the icon.
local function shapeParts(row)
    local alpha = row.icons and 0 or 1
    row.name:SetAlpha(alpha)
    row.back:SetAlpha(alpha)
    if not row.icons then return end
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT")
    row.icon:SetSize(ICON, ICON)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPLEFT")
    row.bar:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT")
    row.bar:SetStatusBarColor(0, 0, 0, 0)
    row.time:ClearAllPoints()
    row.time:SetPoint("CENTER", row.icon, "CENTER")
    row.time:SetFont(STANDARD_TEXT_FONT, ICON_TEXT, "THICKOUTLINE")
end

local function addParts(row, kind, width, icons)
    row.kind, row.size = kind, HEIGHT
    setShape(row, icons, width)
    row:SetCollapsesLayout(true)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.bar = CreateFrame("StatusBar", nil, row, LAYOUT)
    row.back = row.bar:CreateTexture(nil, "BACKGROUND")
    -- On the bar, so the text draws above its fill.
    row.name = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.time = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.time:SetJustifyH("RIGHT")
end

-- A list's rows in order: every Lua row before every aura row, and within each the smaller order first, then by key.
-- Rows without a frame yet stay out of the chain.
local function sorted(list)
    table.sort(list.rows, function(a, b)
        if a.rowKind ~= b.rowKind then return a.rowKind == "Lua" end
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
end

-- Hangs every built row's foot from the row before it, the first from the list's top edge. A foot that hangs from an
-- aura button, or must, is the button's to the client while auras are secret, so it moves only once the gate allows
-- auraFrames; feet that hang from the list's top or a Lua row move at once. With the Lua rows first, only an aura
-- row's foot ever waits, and aura rows are built only when the gate allows it anyway.
local function relink(list)
    local top = list.root
    local function own(frame) return frame == top or list.lua[frame] == true end
    local above, blocked = top, false
    local open = Gate.Allows("auraFrames")
    for _, row in ipairs(list.rows) do
        if row.frame and row.hangsFrom ~= above then
            if open or (own(above) and (row.hangsFrom == nil or own(row.hangsFrom))) then
                row.foot:ClearAllPoints()
                row.foot:SetPoint("TOPLEFT", above, above == top and "TOPLEFT" or list.icons and "TOPRIGHT" or "BOTTOMLEFT")
                row.hangsFrom = above
            else
                blocked = true
            end
        end
        if row.frame then above = row.frame end
    end
    if blocked and not list.waiting then
        list.waiting = true
        Gate.When("auraFrames", function()
            list.waiting = false
            relink(list)
        end)
    end
end

-- The rows the samples stand for in test mode: for each kind among the enabled rows, in the list's order, its first
-- row, or its first aura row, which names a spell; at most SAMPLES. None outside test mode.
local function sampled(list)
    if not ns.ui.anchors.Testing() then return {} end
    local picks, kinds = {}, {}
    for _, row in ipairs(list.rows) do
        if row.enabled then
            local at = kinds[row.kind]
            if not at then
                picks[#picks + 1] = row
                kinds[row.kind] = #picks
            elseif not picks[at].spellIDs and row.spellIDs then
                picks[at] = row
            end
        end
    end
    for i = #picks, SAMPLES + 1, -1 do picks[i] = nil end
    return picks
end

-- Shows a sample row for each row sampled stands for, under each other from the list's top over the list's own rows,
-- and hides the others. Returns how many show.
local function showSamples(list)
    local picks = sampled(list)
    for i = 1, math.max(#picks, #list.samples) do
        local row, sample = picks[i], list.samples[i]
        if row then
            if not sample then
                sample = ns.ui.TimerRowSample(list.root, { kind = row.kind })
                sample:SetFrameLevel(list.root:GetFrameLevel() + 20)
                sample.time:SetText(SAMPLE_TIMES[i][1])
                sample.bar:SetValue(SAMPLE_TIMES[i][2])
                list.samples[i] = sample
            end
            local spell = row.spellIDs and row.spellIDs[1]
            sample.icon:SetTexture(spell and C_Spell.GetSpellTexture(spell) or row.iconFile)
            sample.name:SetText(spell and C_Spell.GetSpellName(spell) or "")
            sample:SetShape(list.icons, list.width)
            sample:ClearAllPoints()
            sample:SetPoint("TOPLEFT", list.root, "TOPLEFT", list.icons and (i - 1) * CELL or 0,
                list.icons and 0 or -(i - 1) * ROW)
            sample.kind = row.kind
            paint(sample, row.color)
            sample:Show()
        elseif sample then
            sample:Hide()
        end
    end
    return #picks
end

-- The list is one row tall, for the column and its mover, or as tall as its samples in test mode; hidden with no row
-- enabled.
local function resize(list)
    local any = false
    for _, row in ipairs(list.rows) do
        any = any or row.enabled
    end
    local samples = showSamples(list)
    list.root:SetSize(list.width, list.icons and CELL or math.max(samples, 1) * ROW)
    list.root:SetShown(any)
end

-- Every built row at the list's width, or as an icon, with aura buttons open to the addon, since both reach them.
local function reshape(list)
    for _, row in ipairs(list.rows) do
        if row.frame then setShape(row.frame, list.icons, list.width) end
    end
    resize(list)
end

local function newFoot(list)
    local foot = CreateFrame("Frame", nil, list.root, LAYOUT)
    foot:SetSize(1, 1)
    return foot
end

local function add(list, row)
    assert(type(row.key) == "string" and row.key ~= "", "a row needs a key")
    assert(type(row.order) == "number", "a row needs an order")
    row.enabled = false
    row.foot = newFoot(list)
    list.byKey[row.key] = row
    list.rows[#list.rows + 1] = row
    sorted(list)
end

-- Aura rows -----------------------------------------------------------------------------------------------------
local AuraRow = {}

local function containerFor(list, unit)
    local container = list.containers[unit]
    if not container then
        container = CreateFrame("AuraContainer", nil, list.root, "CustomAuraContainerTemplate")
        container:SetAllPoints()
        container:SetUnit(unit)
        ns.ui.WatchAuraContainer(container)
        list.containers[unit] = container
    end
    return container
end

-- The slot and its button, out of combat with auras open to the addon. Everything the button needs happens in
-- initializeFrame, before the client locks it (Blizzard_AuraContainerFrameProviders.lua:76-86).
local function build(row)
    if row.frame then return end
    local container = row.container
    container:AddAuraSlot(row.key, row.filter, {
        candidateFilters = { includeSpellIDs = ns.data.Set(row.spellIDs) },
        initializeFrame = function(button)
            addParts(button, row.kind, row.list.width, row.list.icons)
            button.color = row.color
            -- Click-through, as Plater's slots: the list sits beside the character, where the mouse turns the camera.
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(false)
            button:SetPoint("TOPLEFT", row.foot, "TOPLEFT")
            button:SetIcon(button.icon)
            button:SetSpellName(button.name)
            ns.ui.SetCountdownText(button, button.time, durationText())
            button:SetDurationBar(button.bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
            row.frame = button
        end,
    })
    local on = row.enabled
    if not on then container:SetAuraSlotEnabled(row.key, false) end
    Theme.Track(row.frame, "TimerBar", "auraFrames", shapeParts)
end

-- The client's slot is on while the row is enabled; it follows now, or after combat.
local function sync(row)
    Gate.When("protected", function()
        if row.frame then
            local on = row.enabled
            row.container:SetAuraSlotEnabled(row.key, on)
        end
    end)
end

-- Shows or hides the row in the list; the client's slot follows now, or after combat.
function AuraRow:SetEnabled(on)
    self.enabled = on and true or false
    resize(self.list)
    sync(self)
end

-- Paints the row's bar in color, { r, g, b } from 0 to 1, in place of its kind's color in every theme; nil goes back
-- to the theme's color. The client's button takes it now, or once aura buttons are open to the addon again.
function AuraRow:SetColor(color)
    self.color = colorOf(color, "AuraRow:SetColor")
    Gate.When("auraFrames", function()
        if self.frame then paint(self.frame, self.color) end
    end)
end

-- Lua rows --------------------------------------------------------------------------------------------------------
local LuaRow = {}

-- The time's text and color change only when they differ from what the row shows; a theme's skin sets the color
-- anew, so each restyle forgets the shown one.
local function tick(row)
    local left = math.max(row.expires - GetTime(), 0)
    row.bar:SetValue(left)
    local text = clock(left)
    if text ~= row.shownTime then
        row.time:SetText(text)
        row.shownTime = text
    end
    local r, g, b = Theme.CountdownColor(left)
    local shown = row.shownColor
    if not shown or shown[1] ~= r or shown[2] ~= g or shown[3] ~= b then
        row.time:SetTextColor(r, g, b)
        row.shownColor = { r, g, b }
    end
end

-- Shows the row counting down from expires, a GetTime() second, over a bar of duration seconds, named name.
function LuaRow:SetTimer(name, expires, duration)
    self.expires = expires
    self.name:SetText(name)
    self.bar:SetMinMaxValues(0, duration)
    tick(self)
    self:SetShown(self.enabled)
end

function LuaRow:Clear()
    self.expires = nil
    self:Hide()
end

function LuaRow:SetEnabled(on)
    self.enabled = on and true or false
    self:SetShown(self.enabled and self.expires ~= nil)
    resize(self.list)
end

-- As AuraRow:SetColor, at once: a Lua row never hangs from an aura button.
function LuaRow:SetColor(color)
    paint(self, colorOf(color, "LuaRow:SetColor"))
end

-- Lists -------------------------------------------------------------------------------------------------------------
local List = {}

local function existing(list, key, kind)
    local row = list.byKey[key]
    if row and row.rowKind ~= kind then error(("TimerList: row %q is no %s row"):format(key, kind), 3) end
    return row
end

-- A row that shows the aura while the client sees it. opts: order (smaller first), unit, filter (such as
-- "HELPFUL|PLAYER"), spellIDs (every rank) and kind (its bar color, from the theme's kinds). The same key returns the
-- same row. It starts disabled: SetEnabled(true) puts it in the list. Its slot comes now, or once auras stop being
-- secret.
function List:AuraRow(key, opts)
    local row = existing(self, key, "aura")
    if row then return row end
    row = Mixin({ list = self, rowKind = "aura", key = key, order = opts.order, unit = opts.unit, filter = opts.filter,
        spellIDs = opts.spellIDs, kind = Theme.Check("kind", opts.kind, "TimerList:AuraRow") }, AuraRow)
    assert(type(opts.unit) == "string" and type(opts.filter) == "string" and type(opts.spellIDs) == "table",
        "an aura row needs unit, filter and spellIDs")
    row.container = containerFor(self, opts.unit)
    add(self, row)
    Gate.When("auraFrames", function()
        build(row)
        relink(self)
    end)
    return row
end

-- A row the feature sets itself through SetTimer and Clear. opts: order, kind and icon (a texture). The same key
-- returns the same row; it starts disabled.
function List:Row(key, opts)
    local row = existing(self, key, "Lua")
    if row then return row end
    local kind = Theme.Check("kind", opts.kind, "TimerList:Row")
    row = CreateFrame("Frame", nil, self.root, LAYOUT)
    Mixin(row, LuaRow)
    row.list, row.rowKind, row.key, row.order = self, "Lua", key, opts.order
    addParts(row, kind, self.width, self.icons)
    row.icon:SetTexture(opts.icon)
    row.iconFile = opts.icon
    row:Hide()
    row:SetScript("OnUpdate", tick)
    add(self, row)
    row.frame = row
    self.lua[row] = true
    row:SetPoint("TOPLEFT", row.foot, "TOPLEFT")
    relink(self)
    Theme.Track(row, "TimerBar", nil, function()
        shapeParts(row)
        row.shownColor = nil
    end)
    return row
end

-- The row with that key, of either kind, or nil: for checks and the probe. Features keep the rows they made.
function List:Get(key)
    return self.byKey[key]
end

-- The sound the list's timers ring when they end: a preset id from ns.data.sounds, or false for none. A timer whose
-- own sound is nil, "same as all timers", rings this one.
function List:Sound()
    local saved = Store.Get("listSounds")[self.name]
    if saved == nil then return LISTS[self.name].sound end
    return saved
end

-- What a timer whose own sound is own rings: own itself, a preset id or false for none, or with nil the list's sound.
function List:SoundOf(own)
    if own == nil then return self:Sound() end
    return own
end

local function soundChanged(list)
    local id = list:Sound()
    for _, fn in pairs(list.soundWatchers) do fn(id) end
end

-- Saves id, a preset id or false, as the list's sound, and tells every watcher, whose timers ring it from now on. The
-- settings window sets it; the features with rows in the list only read it.
function List:SetSound(id)
    assert(id == false or type(id) == "string", "TimerList:SetSound: a preset id, or false for no sound")
    Store.Get("listSounds")[self.name] = id
    soundChanged(self)
end

-- fn(id) runs after every SetSound: for a feature that registers its timers' sounds with the client, so the timers
-- that ring the list's sound follow it. Returns an object with Stop().
function List:OnSoundChange(fn)
    local handle = {}
    self.soundWatchers[handle] = fn
    function handle.Stop() self.soundWatchers[handle] = nil end
    return handle
end

-- Sets the width of the list and every row, in pixels at scale 1: now, or once aura buttons are open to the addon,
-- since it reaches them. The feature whose option it is sets it; the other features' rows take it too.
function List:SetWidth(width)
    assert(type(width) == "number" and width > 0, "TimerList:SetWidth: a width in pixels")
    self.wanted = width
    Gate.When("auraFrames", function()
        if self.width == self.wanted then return end
        self.width = self.wanted
        reshape(self)
    end)
end

-- Draws every row as an icon in a line, or as a bar under the last: now, or once aura buttons are open to the addon.
function List:SetIcons(on)
    self.wantedIcons = on == true
    Gate.When("auraFrames", function()
        if self.icons == self.wantedIcons then return end
        self.icons = self.wantedIcons
        reshape(self)
        for _, row in ipairs(self.rows) do
            row.hangsFrom = nil
            if row.frame then Theme.Refresh(row.frame) end
        end
        relink(self)
    end)
end

-- Whether the player chose icons: for options that only a bar shows.
function List:Icons()
    return self.wantedIcons
end

-- Back to the default sound. The list's place is the column's, its width the timers feature's.
function List:Reset()
    Store.Get("listSounds")[self.name] = nil
    soundChanged(self)
end

-- A row standing alone, in no list: the parts and the TimerBar look of the list's rows, with a fixed name, time and
-- fill. For pictures of the list, such as the settings window's preview; it never counts down. opts: kind (its bar
-- color, from the theme's kinds), icon (a texture), name, time (text) and fill (0 to 1). The frame is a row of the
-- default width and its gap; SetWidth gives it another, SetScale grows it as the screen's scale grows the list's rows.
-- row:SetColor(color) paints it as a list's row.
local Sample = {}

function Sample:SetColor(color)
    paint(self, colorOf(color, "TimerRowSample:SetColor"))
end

-- An icon in place of a bar with icons true, or a bar of that width.
function Sample:SetShape(icons, width)
    setShape(self, icons, width)
    Theme.Refresh(self)
end

-- The space one icon takes in the line, gap and all.
ns.ui.TIMER_CELL = CELL

function ns.ui.TimerRowSample(parent, opts)
    local kind = Theme.Check("kind", opts.kind, "TimerRowSample")
    local row = Mixin(CreateFrame("Frame", nil, parent), Sample)
    addParts(row, kind, defaultWidth(), false)
    row.icon:SetTexture(opts.icon)
    row.name:SetText(opts.name)
    row.time:SetText(opts.time)
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(opts.fill or 1)
    Theme.Track(row, "TimerBar", nil, shapeParts)
    return row
end

local lists = {}

-- The list of that name, made and put in its slot of the column at the first call.
function ns.ui.TimerList(name)
    local list = lists[name]
    if list then return list end
    local spec = LISTS[name]
    if not spec then
        local names = {}
        for known in pairs(LISTS) do names[#names + 1] = known end
        table.sort(names)
        error(("TimerList: unknown list %s; the lists are %s"):format(tostring(name), table.concat(names, ", ")), 2)
    end
    -- rows in order; byKey: key -> row; containers: unit -> AuraContainer; lua: the Lua rows' frames.
    -- width: the list's and its rows' now; wanted: the last SetWidth's, which waits for auraFrames.
    -- samples: the sample rows made so far, top down.
    list = Mixin({ name = name, rows = {}, byKey = {}, containers = {}, lua = {}, soundWatchers = {}, samples = {},
        width = defaultWidth(), wanted = defaultWidth(), icons = false, wantedIcons = false }, List)
    list.root = CreateFrame("Frame", nil, UIParent)
    list.root:Hide()
    resize(list)
    ns.ui.anchors.Column.Dock(list.root, spec.slot)
    -- The samples go at once; the frame's size waits for no combat, as the column's parts do.
    ns.ui.anchors.OnTest(function(on)
        if not on then showSamples(list) end
        Gate.When("protected", function() resize(list) end)
    end)
    lists[name] = list
    return list
end
