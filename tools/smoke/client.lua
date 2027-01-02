-- A stub of the WoW Forever client: enough API to load all of Ultimate Rogue UI from its TOC and drive every feature.
-- tools/smoke/smoke.lua loads it once per scenario process. It enforces the client rules the addon must respect:
--   * secret values throw on arithmetic, comparison (with nil too, see wow.load), concatenation, length, indexing and
--     tostring;
--   * protected frames refuse layout, attributes and visibility changes in combat: a frame made from a secure template,
--     and the parent of one at any depth, as the client protects it implicitly (Frame:IsProtected);
--   * auras are secret in combat, and out of combat with wow.restricted (an encounter, a key, a PvP match);
--   * aura buttons and their regions deny access whenever auras are secret (DenyTaintedAccessWhenAurasAreSecret),
--     from their creation once PLAYER_LOGIN began, and from PLAYER_ENTERING_WORLD for buttons made before it; anchoring
--     to one is refused then too;
--   * aura buttons, and containers with an aura group, forbid untrusted layout scripts: a frame may anchor to them, or
--     to anything inside them, only if it forbids them too (DisableUntrustedLayoutScriptsTemplate, or a parent that does);
--   * AuraContainer and AuraButton calls validate their arguments the way Blizzard_CustomAuraContainer.lua does;
--   * C_UnitAuras.AddAuraSound refuses calls in combat and checks the UnitAuraSoundInfo shape;
--   * aura reads from Lua throw while auras are secret;
--   * secure snippets (SecureHandlerWrapScript) run without addon globals, and an OnClick pre-body that returns false
--     stops wow.resolve.
-- Stub state lives in fields the scenarios read: shown, text, value, width, height, _points, attributes, calls.
local wow = { everything = {}, combat = false, restricted = false, loggedIn = false, errors = {}, printed = {},
    sounds = {}, auraSounds = {}, menus = {}, plates = {}, bags = {} }

-- C_Secrets.ShouldAurasBeSecret: in combat, and out of combat while an encounter, a key or a match restricts addons.
local function aurasSecret() return wow.combat or wow.restricted end

-- Secret values ------------------------------------------------------------------------------------------
-- Lua 5.2+ never calls __eq between a table and a number or string, so `secret == 5` is false here instead of an
-- error; every other use throws.
local function deny() error("attempt to use a secret value", 2) end
wow.secretMeta = {
    __add = deny, __sub = deny, __mul = deny, __div = deny, __mod = deny, __pow = deny, __unm = deny, __idiv = deny,
    __band = deny, __bor = deny, __bxor = deny, __shl = deny, __shr = deny, __bnot = deny,
    __lt = deny, __le = deny, __eq = deny, __concat = deny, __len = deny, __call = deny,
    __index = function() deny() end,
    __tostring = function() deny() end,
}
-- value, when given, is what the secret hides: the client reads through its own secrets, as a StatusBar does to draw
-- its fill, so the stub keeps the value where no addon code reaches it (wow.fill reads it).
local hidden = setmetatable({}, { __mode = "k" })
function wow.secret(label, value)
    local secret = setmetatable({ label = label }, wow.secretMeta)
    hidden[secret] = value
    return secret
end
issecretvalue = function(v) return getmetatable(v) == wow.secretMeta end
local function isSecret(v) return issecretvalue(v) end
-- A value as the client sees it: what a secret hides, or the value itself.
local function behind(v)
    if isSecret(v) then return hidden[v] end
    return v
end
-- tostring for the stub's own messages, safe on secrets.
function wow.describe(v)
    if isSecret(v) then return "<secret " .. tostring(rawget(v, "label")) .. ">" end
    return tostring(v)
end

-- Globals the addon expects ------------------------------------------------------------------------------
unpack = table.unpack
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
-- The client's handler records the error; seterrorhandler replaces it, as in the client, so an addon can chain to it.
local errorHandler = function(err)
    wow.errors[#wow.errors + 1] = wow.describe(err)
    if wow.echoErrors ~= false then io.stderr:write("  error handler: " .. wow.describe(err) .. "\n") end
end
geterrorhandler = function() return errorHandler end
seterrorhandler = function(fn)
    assert(type(fn) == "function", "seterrorhandler: a function")
    errorHandler = fn
end
-- The client's debugstack names files as Interface/AddOns/<addon>/<path>; so does the stub's for the addon's own files
-- (shared, features, dev, app), so a stack through the addon reads as Ultimate Rogue UI's. Files under tools/ keep their path.
debugstack = function()
    local stack = debug.traceback("", 2)
    for _, top in ipairs({ "shared", "features", "dev", "app" }) do
        stack = stack:gsub("[^%s]*/(" .. top .. "/[%w%-/]+%.lua)", "Interface/AddOns/UltimateRogueUI/%1")
    end
    return stack
end
time = function() return math.floor(wow.now) end
InCombatLockdown = function() return wow.combat end
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = wow.describe((select(i, ...))) end
    wow.printed[#wow.printed + 1] = table.concat(parts, " ")
end
SlashCmdList = {}
Mixin = function(obj, ...)
    for i = 1, select("#", ...) do
        for k, v in pairs((select(i, ...))) do obj[k] = v end
    end
    return obj
end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
NUM_BAG_SLOTS = 4
PowerBarColor = { ENERGY = { r = 1, g = 1, b = 0 }, COMBO_POINTS = { r = 1, g = 0.96, b = 0.41 } }
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
Enum = {
    PowerType = { Energy = 3 },
    UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 },
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
    StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    DurationTextBindingProperty = { RemainingDuration = 0, RemainingPercent = 1, ElapsedDuration = 2,
        ElapsedPercent = 3, TotalDuration = 4, StartTime = 5, EndTime = 6 },
}
AnchorUtil = {
    FlowLayoutAxis = { Horizontal = 0, Vertical = 1 },
    FlowDirection = { Left = -1, Right = 1, Up = 1, Down = -1 },
}
for _, name in ipairs({ "GameFontHighlightSmall", "GameFontHighlight", "GameFontNormal", "GameFontNormalSmall",
    "NumberFontNormal", "NumberFontNormalSmall", "NumberFontNormalLarge", "GameFontHighlightOutline",
    "TextStatusBarText" }) do
    _G[name] = { fontObject = name }
end
UnitPower = function() return wow.secret("energy") end
UnitHealth = function(unit) assert(unit == "player"); return wow.secret("health") end
UnitHealthMax = function(unit) assert(unit == "player"); return wow.secret("maxHealth") end
UnitPowerMax = function() return wow.secret("maxEnergy") end

-- Curves the client evaluates (C_CurveUtil): a secret input gives a secret number, or a color whose parts are
-- secret. wow.curves holds every curve made as a key, so SetDurationText can tell the client's curves from others.
Enum.LuaCurveType = { Linear = 0, Step = 1, Cosine = 2, Cubic = 3 }
wow.curves = {}
local Curve = {}
Curve.__index = Curve
function Curve:SetType(kind) assert(type(kind) == "number", "SetType: a LuaCurveType"); self.kind = kind end
function Curve:ClearPoints() self.points = {} end
function Curve:AddPoint(x, y)
    assert(type(x) == "number", "AddPoint: a plain x")
    if self.color then
        assert(type(y) == "table" and type(y.r) == "number" and type(y.g) == "number" and type(y.b) == "number",
            "AddPoint: a color")
    end
    table.insert(self.points, { x = x, y = y })
    table.sort(self.points, function(a, b) return a.x < b.x end)
end
local function mixColor(a, b, t)
    local function mix(k) return a[k] and b[k] and a[k] + (b[k] - a[k]) * t end
    return { r = mix("r"), g = mix("g"), b = mix("b"), a = mix("a") }
end
local function asColor(c)
    return { r = c.r, g = c.g, b = c.b, a = c.a, GetRGB = function(self) return self.r, self.g, self.b end }
end
function Curve:Evaluate(x)
    if isSecret(x) then
        if self.color then return asColor({ r = wow.secret("r"), g = wow.secret("g"), b = wow.secret("b") }) end
        return wow.secret("curve")
    end
    local points = self.points
    if #points == 0 then return self.color and asColor({ r = 0, g = 0, b = 0 }) or 0 end
    local value
    if x <= points[1].x then
        value = points[1].y
    elseif x >= points[#points].x then
        value = points[#points].y
    else
        for i = 2, #points do
            local a, b = points[i - 1], points[i]
            if x < b.x then
                if self.kind == Enum.LuaCurveType.Step then
                    value = a.y
                else
                    local t = (x - a.x) / (b.x - a.x)
                    value = self.color and mixColor(a.y, b.y, t) or a.y + (b.y - a.y) * t
                end
                break
            end
        end
    end
    return self.color and asColor(value) or value
end
local function newCurve(color)
    local curve = setmetatable({ color = color, kind = Enum.LuaCurveType.Linear, points = {} }, Curve)
    wow.curves[curve] = true
    return curve
end
C_CurveUtil = {
    CreateCurve = function() return newCurve(false) end,
    CreateColorCurve = function() return newCurve(true) end,
}
-- The player's share of health, 0 to 1, read plainly out of combat; nil, the default, reads secret like UnitHealth.
wow.healthShare = nil
UnitHealthPercent = function(unit, usePredicted, curve)
    assert(unit == "player", "UnitHealthPercent: the player")
    local share = wow.healthShare
    if share == nil or wow.combat then share = wow.secret("healthShare") end
    if curve == nil then return share end
    return curve:Evaluate(share)
end
PlaySoundFile = function(file, channel)
    assert(type(file) == "number" or type(file) == "string", "PlaySoundFile: bad file")
    wow.sounds[#wow.sounds + 1] = { file = file, channel = channel }
    return true
end

-- Frames -------------------------------------------------------------------------------------------------
local Object = {}
local KINDS = {
    Frame = { Frame = true, Region = true },
    Button = { Button = true, Frame = true, Region = true },
    EditBox = { EditBox = true, Frame = true, Region = true },
    StatusBar = { StatusBar = true, Frame = true, Region = true },
    Cooldown = { Cooldown = true, Frame = true, Region = true },
    AuraContainer = { AuraContainer = true, Frame = true, Region = true },
    PlayerModel = { PlayerModel = true, Model = true, Frame = true, Region = true },
    Texture = { Texture = true, Region = true },
    MaskTexture = { MaskTexture = true, Texture = true, Region = true },
    Line = { Line = true, Texture = true, Region = true },
    FontString = { FontString = true, Region = true },
    AnimationGroup = { AnimationGroup = true },
    Animation = { Animation = true },
}
-- Whether obj is protected: explicitly, as a frame made from a secure template, or implicitly, as the parent or the
-- anchor of a protected frame, at any depth. Returns isProtected, isProtectedExplicitly, as Frame:IsProtected does.
local function protection(obj)
    if rawget(obj, "protected") then return true, true end
    local seen = {}
    local function leadsTo(other)
        if type(other) ~= "table" or seen[other] then return false end
        seen[other] = true
        if other == obj or leadsTo(rawget(other, "parent")) then return true end
        for _, p in ipairs(rawget(other, "_points") or {}) do
            if leadsTo(p[2]) then return true end
        end
        return false
    end
    for _, other in ipairs(wow.everything) do
        if rawget(other, "protected") and leadsTo(other) then return true, false end
    end
    return false, false
end
-- Calls the client refuses on a protected frame in combat.
local PROTECTED_IN_COMBAT = { SetPoint = true, ClearAllPoints = true, SetAllPoints = true, SetSize = true, SetWidth = true,
    SetHeight = true, Show = true, Hide = true, SetShown = true, SetParent = true, SetAttribute = true, EnableMouse = true,
    SetMovable = true, RegisterForClicks = true, SetScale = true, SetCollapsesLayout = true }

-- Whether the client denies Lua an object while auras are secret: an aura button, anything inside one, and anything
-- anchored to one of those, directly or through other frames. In the game an addon's own frame hanging below an aura
-- button turned forbidden in combat ("calling 'SetValue' on bad self (Attempt to access forbidden object from code
-- tainted by an AddOn)"), so the access restriction travels down the anchor family as well as to children.
local function restricted(obj, seen)
    seen = seen or {}
    while obj and not seen[obj] do
        seen[obj] = true
        if rawget(obj, "auraRestricted") then return true end
        for _, p in ipairs(rawget(obj, "_points") or {}) do
            if type(p[2]) == "table" and restricted(p[2], seen) then return true end
        end
        obj = rawget(obj, "parent")
    end
    return false
end
-- Whether a region's geometry reads secret (SecretWhenAnchoringSecret on GetWidth, GetHeight, GetSize and the rest):
-- a plate with secret geometry, an aura button while auras are secret, and every region anchored to one of them,
-- a region placed relative to its parent included. A region placed by its size alone keeps it readable.
local function anchoringSecret(obj, seen)
    seen = seen or {}
    if type(obj) ~= "table" or seen[obj] then return false end
    seen[obj] = true
    if rawget(obj, "secretGeometry") then return true end
    if rawget(obj, "auraButton") and aurasSecret() then return true end
    for _, p in ipairs(rawget(obj, "_points") or {}) do
        if anchoringSecret(p[2] or rawget(obj, "parent"), seen) then return true end
    end
    return false
end
wow.anchoringSecret = anchoringSecret
-- Whether the client denies Lua the object right now.
function wow.denied(obj) return aurasSecret() and restricted(obj) end
-- UntrustedLayoutScriptExecution: on the frame, or on a parent it inherits it from.
local function layoutForbidden(obj)
    while obj do
        if rawget(obj, "layoutForbidden") then return true end
        obj = rawget(obj, "parent")
    end
    return false
end
-- What the client checks when self anchors to rel.
local function anchorable(self, rel)
    if not rel or type(rel) ~= "table" then return end
    if aurasSecret() and restricted(rel) then error("access denied: anchoring to an aura frame while auras are secret", 3) end
    if KINDS[self.objType].Frame and layoutForbidden(rel) and not layoutForbidden(self) then
        error("a frame without UntrustedLayoutScriptExecution anchored to one with it; inherit "
            .. "DisableUntrustedLayoutScriptsTemplate", 3)
    end
end

local meta = {}
meta.__index = function(self, key)
    local method = Object[key]
    if type(key) ~= "string" or not key:match("^%u") then return method end
    if aurasSecret() and restricted(self) then
        return function() error("access denied: aura frame '" .. key .. "' while auras are secret", 2) end
    end
    if wow.combat and PROTECTED_IN_COMBAT[key] and protection(self) then
        return function() error("ADDON_ACTION_BLOCKED: " .. key .. " on a protected frame in combat", 2) end
    end
    if method then return method end
    return function(obj, ...)
        obj.calls[#obj.calls + 1] = { key, ... }
    end
end

local function new(objType, parent, name)
    assert(KINDS[objType], "stub has no object type " .. tostring(objType))
    local obj = setmetatable({ objType = objType, parent = parent, children = {}, calls = {}, events = {}, scripts = {},
        _points = {}, attributes = {}, shown = true, alpha = 1, level = parent and (parent.level or 0) + 1 or 0 }, meta)
    if parent then parent.children[#parent.children + 1] = obj end
    if name then _G[name] = obj; obj.name = name end
    wow.everything[#wow.everything + 1] = obj
    return obj
end
wow.new = new

function Object:IsObjectType(t) return KINDS[self.objType][t] == true end
function Object:GetObjectType() return self.objType end
function Object:GetParent() return self.parent end
function Object:SetParent(p)
    if p and p.refuse == "SetParent" then error("parent change denied", 0) end
    self.parent = p
end
function Object:CreateTexture() return new("Texture", self) end
function Object:CreateMaskTexture() return new("MaskTexture", self) end
-- A line runs between two points; SetStartPoint, SetEndPoint and SetThickness are recorded as calls.
function Object:CreateLine() return new("Line", self) end
-- A font string wears the font object it inherits until SetFont or SetFontObject sets another.
function Object:CreateFontString(_, _, font)
    local text = new("FontString", self)
    text.fontObject = font
    return text
end
function Object:CreateAnimationGroup() return new("AnimationGroup", self) end
-- An animation group plays its animations; the stub counts the plays and keeps whether it plays now.
function Object:CreateAnimation(kind)
    assert(self.objType == "AnimationGroup", "CreateAnimation on an animation group")
    local anim = new("Animation", self)
    anim.animType = kind
    return anim
end
function Object:Play() self.playing = true; self.plays = (self.plays or 0) + 1 end
Object.Restart = Object.Play
function Object:Stop() self.playing = false end
function Object:IsPlaying() return self.playing == true end
-- A texture's masks, by mask object.
function Object:AddMaskTexture(mask)
    assert(mask and mask.objType == "MaskTexture", "AddMaskTexture: a mask texture")
    self.masks = self.masks or {}
    self.masks[mask] = true
end
function Object:RemoveMaskTexture(mask)
    if self.masks then self.masks[mask] = nil end
end
-- The client refuses an event it does not have; wow.missingEvents[name] makes the stub refuse it too.
wow.missingEvents = {}
function Object:RegisterEvent(e)
    if wow.missingEvents[e] then error("Attempt to register unknown event \"" .. e .. "\"", 2) end
    self.events[e] = true
end
function Object:RegisterUnitEvent(e, unit) self.events[e] = unit end
function Object:UnregisterEvent(e) self.events[e] = nil end
function Object:UnregisterAllEvents() self.events = {} end
function Object:SetScript(name, fn) self.scripts[name] = fn end
function Object:GetScript(name) return self.scripts[name] end
function Object:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
-- The client takes no secret size from an addon, and no secret offset.
local function plain(v, what) assert(not isSecret(v), what .. " does not accept secret values from addons") end
function Object:SetPoint(point, rel, relPoint, x, y)
    assert(type(point) == "string", "SetPoint: point must be a string")
    if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
    if type(rel) == "string" then rel = _G[rel] end
    if rel and rel.secretGeometry then error("anchoring to a frame with secret geometry", 2) end
    plain(x, "SetPoint")
    plain(y, "SetPoint")
    anchorable(self, rel)
    self._points[#self._points + 1] = { point, rel, relPoint, x, y }
end
function Object:ClearAllPoints() self._points = {} end
function Object:SetAllPoints(rel)
    if type(rel) == "string" then rel = _G[rel] end
    anchorable(self, rel)
    self._points = { { "ALL", rel or self.parent } }
end
-- A hidden frame that collapses lends its own anchor to the frames anchored to it (SimpleScriptRegionAPI).
function Object:SetCollapsesLayout(v)
    assert(type(v) == "boolean", "SetCollapsesLayout: a boolean")
    self.collapses = v
end
function Object:GetPoint(i)
    local p = self._points[i or 1]
    return p[1], p[2], p[3], p[4], p[5]
end
function Object:SetSize(w, h) plain(w, "SetSize"); plain(h, "SetSize"); self.width, self.height = w, h; self:fireSize() end
function Object:SetWidth(w) plain(w, "SetWidth"); self.width = w; self:fireSize() end
function Object:SetHeight(h) plain(h, "SetHeight"); self.height = h; self:fireSize() end
function Object:SetOffset(x, y) plain(x, "SetOffset"); plain(y, "SetOffset"); self.calls[#self.calls + 1] = { "SetOffset", x, y } end
function Object:fireSize()
    local onSize = self.scripts.OnSizeChanged
    if onSize and self.width and self.height then onSize(self, self.width, self.height) end
end
function Object:GetSize()
    if anchoringSecret(self) then return wow.secret("width"), wow.secret("height") end
    return self.width or 0, self.height or 0
end
function Object:GetWidth() return (self:GetSize()) end
function Object:GetHeight() return select(2, self:GetSize()) end
-- Scale: SetScale keeps the frame's own scale, and records the call as before. A region's effective scale is the product
-- of its own and its parents' up to UIParent, as in the client.
function Object:SetScale(s)
    assert(type(s) == "number" and s > 0, "SetScale: a positive number")
    self.calls[#self.calls + 1] = { "SetScale", s }
    self.scale = s
end
function Object:GetScale() return rawget(self, "scale") or 1 end
local function effectiveScale(obj)
    local s = 1
    while obj and obj ~= UIParent do
        s = s * (rawget(obj, "scale") or 1)
        obj = rawget(obj, "parent")
    end
    return s
end
-- Geometry: wow.rect resolves a frame's points into left, bottom, width and height in UIParent units, through the
-- frames it is anchored to. A frame's offsets and size count in its own effective scale, as in the client. Returns nil
-- for a frame with no points or one it cannot resolve.
local FRACTIONS = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }
-- A StatusBar's fill texture, placed by no addon, spans the share of its bar the client fills, from the left or, on a
-- vertical bar, from the bottom: Blizzard anchors sparks and a mask to the fill's edge to follow the value
-- (Blizzard_UIWidgets/Blizzard_UIWidgetTemplateFillUpFrames.lua:205-206, Blizzard_UIWidgetTemplateStatusBar.lua:101).
-- nil where wow.fill cannot say.
local function fillRect(fill)
    local bar = rawget(fill, "parent")
    local share = wow.fill(bar)
    local l, b, w, h = wow.rect(bar)
    if not share or not l then return nil end
    for i = #bar.calls, 1, -1 do
        local call = bar.calls[i]
        if call[1] == "SetOrientation" then
            if call[2] == "VERTICAL" then return l, b, w, h * share end
            break
        end
    end
    return l, b, w * share, h
end
function wow.rect(obj)
    if obj == UIParent then return 0, 0, UIParent.width, UIParent.height end
    local points = obj._points
    local bar = rawget(obj, "parent")
    if #points == 0 and bar and bar.objType == "StatusBar" and rawget(bar, "fill") == obj then return fillRect(obj) end
    if #points == 0 then return nil end
    if points[1][1] == "ALL" then return wow.rect(points[1][2] or obj.parent) end
    local scale = effectiveScale(obj)
    local xs, ys = {}, {}
    for _, p in ipairs(points) do
        local rel, relPoint, dx, dy = p[2] or obj.parent, p[3] or p[1], p[4] or 0, p[5] or 0
        if not rel then return nil end
        -- A hidden frame that collapses lends its own anchor, one level deep, as in the client.
        local lent = rel ~= UIParent and rawget(rel, "collapses") and not rel.shown and rel._points[1]
        if lent and lent[1] ~= "ALL" then
            rel, relPoint, dx, dy = lent[2] or rel.parent, lent[3] or lent[1], lent[4] or 0, lent[5] or 0
        end
        local rl, rb, rw, rh = wow.rect(rel)
        if not rl then return nil end
        local own, at = FRACTIONS[p[1]], FRACTIONS[relPoint]
        xs[own[1]] = rl + at[1] * rw + dx * scale
        ys[own[2]] = rb + at[2] * rh + dy * scale
    end
    local w, h = (obj.width or 0) * scale, (obj.height or 0) * scale
    local function span(at, size)
        if at[0] and at[1] then return at[0], at[1] - at[0] end
        if at[0] then return at[0], size end
        if at[1] then return at[1] - size, size end
        return at[0.5] - size / 2, size
    end
    local left, width = span(xs, w)
    local bottom, height = span(ys, h)
    return left, bottom, width, height
end
-- What of a region the client draws, as wow.rect gives it: its rect cut to the rect of every frame above it that clips
-- its children (SetClipsChildren(true)), as a clip frame shows its children only within its own rect. A width or
-- height of 0 draws nothing; nil where a rect does not resolve.
function wow.drawnRect(obj)
    local l, b, w, h = wow.rect(obj)
    if not l then return nil end
    local r, t = l + w, b + h
    local up = rawget(obj, "parent")
    while up and up ~= UIParent do
        local clips
        for _, call in ipairs(up.calls) do
            if call[1] == "SetClipsChildren" then clips = call[2] == true end
        end
        if clips then
            local cl, cb, cw, ch = wow.rect(up)
            if not cl then return nil end
            l, b, r, t = math.max(l, cl), math.max(b, cb), math.min(r, cl + cw), math.min(t, cb + ch)
        end
        up = rawget(up, "parent")
    end
    return l, b, math.max(0, r - l), math.max(0, t - b)
end
-- GetCenter, GetLeft and GetBottom count in the region's own effective scale, as in the client: times
-- GetEffectiveScale they are UIParent units again (UIParent's own scale is 1 here).
function Object:GetCenter()
    if anchoringSecret(self) then return wow.secret("x"), wow.secret("y") end
    local l, b, w, h = wow.rect(self)
    local s = effectiveScale(self)
    if l then return (l + w / 2) / s, (b + h / 2) / s end
end
function Object:GetLeft()
    if anchoringSecret(self) then return wow.secret("left") end
    local l = wow.rect(self)
    return l and l / effectiveScale(self)
end
function Object:GetBottom()
    if anchoringSecret(self) then return wow.secret("bottom") end
    local _, b = wow.rect(self)
    return b and b / effectiveScale(self)
end
function Object:GetRight()
    if anchoringSecret(self) then return wow.secret("right") end
    local l, _, w = wow.rect(self)
    return l and (l + w) / effectiveScale(self)
end
-- BackdropTemplateMixin (Blizzard_SharedXML/Backdrop.lua): SetBackdrop with an edge or a background lays the pieces
-- out from the frame's width and height, arithmetic on them at Backdrop.lua:226, so a frame whose size reads secret
-- throws there. nil clears the backdrop without reading the size.
function Object:SetBackdrop(info)
    assert(type(rawget(self, "template")) == "string" and self.template:find("BackdropTemplate", 1, true),
        "SetBackdrop on a frame without BackdropTemplate")
    self.calls[#self.calls + 1] = { "SetBackdrop", info }
    -- The same table again changes nothing and reads nothing (BackdropTemplateMixin:SetBackdrop).
    if info and info == rawget(self, "backdrop") then return end
    if info and (info.edgeFile or info.bgFile) then
        local width, height = self:GetWidth(), self:GetHeight()
        local edgeSize = info.edgeSize or 39
        local _ = math.max(0, width / edgeSize - 2) + math.max(0, height / edgeSize - 2)
    end
    self.backdrop = info
end
function Object:GetEffectiveScale() return effectiveScale(self) end
-- Hiding a shown frame runs its OnHide, as in the client; only the frame's own, not its children's.
function Object:Show() self.shown = true end
function Object:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Object:SetShown(v)
    assert(not isSecret(v), "SetShown does not accept secret values from addons")
    if v then self:Show() else self:Hide() end
end
function Object:IsShown() return self.shown end
function Object:IsProtected() return protection(self) end
-- A button's click from Lua, as Button:Click() in the client: its OnClick with the left button.
function Object:Click()
    assert(KINDS[self.objType].Button, self.objType .. " has no Click")
    if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end
end
-- Whether wow.cursor stands within the frame's rect, edges included, whatever frame takes the mouse there.
function Object:IsMouseOver()
    local l, b, w, hgt = wow.rect(self)
    if not l then return false end
    local x, y = wow.cursor[1], wow.cursor[2]
    return x >= l and x <= l + w and y >= b and y <= b + hgt
end
function Object:IsVisible()
    local obj = self
    while obj do
        if not obj.shown then return false end
        obj = obj.parent
    end
    return true
end
function Object:SetAlpha(a) self.alpha, self.alphaBy = a, "number" end
function Object:SetAlphaFromBoolean(v, ifTrue, ifFalse)
    if not isSecret(v) then assert(type(v) == "boolean", "SetAlphaFromBoolean: value must be a boolean") end
    self.alphaFrom, self.alphaBy = { v, ifTrue, ifFalse }, "boolean"
end
-- The alpha set last, by SetAlpha or SetAlphaFromBoolean; from a secret flag it reads secret, as the Alpha aspect
-- makes it.
function Object:GetAlpha()
    if self.alphaBy == "boolean" then
        local from = self.alphaFrom
        if isSecret(from[1]) then return wow.secret("alpha") end
        return from[1] and from[2] or from[3]
    end
    return self.alpha or 1
end
function Object:GetFrameLevel() return self.level end
function Object:SetFrameLevel(l)
    if self.parent and self.parent.refuse == "SetFrameLevel" then error("level change denied", 0) end
    self.level = l
end
function Object:SetAttribute(k, v) self.attributes[k] = v end
function Object:GetAttribute(k) return self.attributes[k] end
function Object:SetText(v) self.text = v end
function Object:GetText() return self.text end
-- The client formats the text itself, so secret arguments are taken; the text then reads secret.
function Object:SetFormattedText(format, ...)
    for i = 1, select("#", ...) do
        if isSecret((select(i, ...))) then
            self.text = wow.secret("formatted " .. format)
            return
        end
    end
    self.text = format:format(...)
end
-- A texture shows a file, an atlas or a solid color, whichever was set last.
function Object:SetTexture(t) self.texture, self.color = t, nil end
function Object:SetAtlas(name, useAtlasSize)
    assert(type(name) == "string" and name ~= "", "SetAtlas: an atlas name")
    self.texture, self.color = "atlas:" .. name, nil
end
function Object:SetColorTexture(r, g, b, a) self.texture, self.color = nil, { r, g, b, a } end
-- SetMinMaxValues and SetValue take numbers, secret ones too from an addon (SecretArguments = "AllowedWhenTainted",
-- SimpleStatusBarAPIDocumentation.lua:229-240 and 355-365), and nothing else: a secret that hides another kind of
-- value is refused like a plain one.
local function barNumber(v, what)
    if isSecret(v) and hidden[v] == nil then return end
    assert(type(behind(v)) == "number", what .. ": a number, got " .. type(behind(v)))
end
function Object:SetMinMaxValues(lo, hi)
    barNumber(lo, "SetMinMaxValues"); barNumber(hi, "SetMinMaxValues")
    self.min, self.max = lo, hi
end
-- interpolation is an Enum.StatusBarInterpolation value or nil; the client never takes it secret. The bar draws
-- drawn (GetInterpolatedValue): an ease (1) sets out for a new value and reaches it after EASE_SECONDS of frames the
-- bar is visible in. Immediate draws a new value at once, but one the bar already heads for stops the ease where it
-- stands: two combo pips stayed three quarters full with no target on the owner's screen after an eased spend and the
-- Immediate 0 of the target change (2026-12-18; inferred from that screenshot, /uri probe "StatusBar Immediate to its
-- own target" tells). An eased value the bar already heads for stops the ease the same way: four combo pips stayed
-- seven tenths full on the owner's screen (2026-12-20; inferred, the combo event comes again with the count unchanged).
-- SetToTargetValue finishes any ease.
local EASE_SECONDS = 0.3
function Object:SetValue(v, interpolation)
    assert(interpolation == nil or interpolation == 0 or interpolation == 1, "SetValue: interpolation")
    if self.objType == "StatusBar" then barNumber(v, "SetValue") end
    local same = rawequal(v, self.value)
    self.value, self.interpolation = v, interpolation
    if interpolation == 1 and not same then
        self.easeLeft = EASE_SECONDS
    elseif same then
        self.easeLeft = nil
    else
        self.drawn, self.easeLeft = v, nil
    end
end
function Object:SetToTargetValue() self.drawn, self.easeLeft = self.value, nil end
-- The share of a StatusBar the client fills, 0 to 1: (value - min) / (max - min), as the client's own Lua works it out
-- (Blizzard_FrameXMLBase/AnimatedStatusBar.lua:143), held to the range. The client reads through a secret value or
-- end of the range; the stub reads what the scenario gave wow.secret. nil where the stub cannot say: no value, a
-- secret without one, or a range whose top is not above its bottom, which no source describes.
function wow.fill(bar)
    assert(bar.objType == "StatusBar", "wow.fill: a StatusBar")
    local value, low, high = behind(bar.value), behind(bar.min), behind(bar.max)
    if type(value) ~= "number" or type(low) ~= "number" or type(high) ~= "number" or high <= low then return nil end
    return math.max(0, math.min(1, (value - low) / (high - low)))
end
-- A StatusBar the client runs from a duration object (SimpleStatusBarAPIDocumentation.lua): the stub keeps the object.
function Object:SetTimerDuration(duration, interpolation, direction)
    assert(self.objType == "StatusBar", "SetTimerDuration: a StatusBar")
    assert(type(duration) == "table", "SetTimerDuration: a duration object")
    assert(direction == nil or direction == 0 or direction == 1, "SetTimerDuration: a StatusBarTimerDirection")
    self.timer = { duration = duration, interpolation = interpolation, direction = direction }
end
function Object:GetInterpolatedValue() return self.drawn end
function Object:IsInterpolating() return self.easeLeft ~= nil end
-- A font string's width: six pixels a character, close enough for layout checks.
function Object:GetStringWidth()
    if isSecret(self.text) then return wow.secret("width") end
    return utf8.len(tostring(self.text or "")) * 6
end
function Object:GetStatusBarTexture()
    if not self.fill then self.fill = new("Texture", self) end
    return self.fill
end
-- A button's state textures: each Set makes the texture once and shows the file in it; Get returns it.
for _, state in ipairs({ "Normal", "Pushed", "Highlight", "Disabled" }) do
    local key = state:lower() .. "Texture"
    Object["Set" .. state .. "Texture"] = function(self, file, blend)
        if not rawget(self, key) then self[key] = new("Texture", self) end
        self[key]:SetTexture(file)
        self[key].blend = blend
    end
    Object["Get" .. state .. "Texture"] = function(self) return rawget(self, key) end
end
-- Radians, counterclockwise.
function Object:SetRotation(radians) self.rotation = radians end
function Object:StartMoving() self.moving = true end
function Object:StopMovingOrSizing() self.moving = false end
-- A font string shows the font set last, its own through SetFont or a font object's through SetFontObject.
function Object:SetFont(path, size, flags)
    assert(type(path) == "string" and type(size) == "number", "SetFont: path and size")
    self.font, self.fontObject = { path, size, flags }, nil
    return true
end
function Object:SetFontObject(object)
    assert(type(object) == "string" or type(object) == "table", "SetFontObject: a font object or its name")
    self.font, self.fontObject = nil, object
end

CreateFrame = function(kind, name, parent, template)
    local frame = new(kind, parent, name)
    frame.template = template
    if template and (template:find("SecureActionButtonTemplate", 1, true) or template:find("SecureHandler", 1, true)) then
        frame.protected = true
    end
    if template and template:find("DisableUntrustedLayoutScriptsTemplate", 1, true) then frame.layoutForbidden = true end
    if kind == "AuraContainer" then
        assert(template == "CustomAuraContainerTemplate", "AuraContainer needs CustomAuraContainerTemplate")
        wow.setupContainer(frame)
    end
    return frame
end
UIParent = new("Frame", nil, "UIParent")
-- The default UI scale on a 16:9 screen; wow.cursor is where GetCursorPosition puts the mouse, in the same units.
UIParent.width, UIParent.height = 1366, 768
wow.cursor = { 683, 384 }
GetCursorPosition = function() return wow.cursor[1], wow.cursor[2] end
GameTooltip = new("Frame", UIParent, "GameTooltip")
GameTooltip.shown = false
-- The line in the middle of the screen where the game says "Not enough energy": wow.screen holds each one added,
-- { text, r, g, b }.
wow.screen = {}
UIErrorsFrame = new("Frame", UIParent, "UIErrorsFrame")
function UIErrorsFrame:AddMessage(text, r, g, b)
    assert(type(text) == "string", "AddMessage: text")
    wow.screen[#wow.screen + 1] = { text = text, r = r, g = g, b = b }
end
-- The cursor holds nothing; a scenario that drags an item replaces these.
GetCursorInfo = function() end
ClearCursor = function() end
-- Blizzard_SharedXML/NineSlice.lua: one texture per piece the layout names, its atlas from the layout and the kit.
NineSliceUtil = {
    ApplyLayout = function(container, layout, kit)
        for piece, info in pairs(layout) do
            local texture = rawget(container, piece) or container:CreateTexture()
            rawset(container, piece, texture)
            texture:SetAtlas(info.atlas:format(kit))
        end
    end,
}

-- AuraContainer ------------------------------------------------------------------------------------------
local Button = {}
local function descendant(obj, owner)
    obj = obj and obj.parent
    while obj do
        if obj == owner then return true end
        obj = obj.parent
    end
end
local function inbound(button, obj, objType)
    assert(obj and obj.IsObjectType and obj:IsObjectType(objType), "expected object type " .. objType)
    assert(descendant(obj, button), "bad object (must be a descendant of the aura button)")
end
function Button:SetIcon(t) inbound(self, t, "Texture"); self.parts.icon = t end
function Button:SetDurationBar(sb, options)
    inbound(self, sb, "StatusBar")
    assert(options == nil or type(options) == "table", "options must be a table")
    if options and options.direction ~= nil then
        assert(options.direction == 0 or options.direction == 1, "direction must be a StatusBarTimerDirection")
    end
    self.parts.bar = sb
end
function Button:SetDurationText(fs, options)
    inbound(self, fs, "FontString")
    assert(options == nil or type(options) == "table", "options must be a table")
    if options and options.textFormatter ~= nil then
        assert(wow.formatters[options.textFormatter], "textFormatter must be a NumericRuleFormatter")
    end
    if options and options.textColor ~= nil then
        local color = options.textColor
        assert(type(color) == "table" and wow.curves[color.curve] and type(color.property) == "number"
            and color.property >= 0 and color.property <= 6,
            "textColor must be { curve = a LuaColorCurveObject, property = a DurationTextBindingProperty }")
    end
    self.parts.text = fs
    self.textOptions = options
end
function Button:SetCasterName(fs, options)
    inbound(self, fs, "FontString")
    self.parts.caster, self.casterOptions = fs, options
end
function Button:SetSpellName(fs) inbound(self, fs, "FontString"); self.parts.name = fs end
function Button:SetApplicationCount(fs, options)
    inbound(self, fs, "FontString")
    self.parts.count = fs
end
function Button:SetDurationCooldown(cd) inbound(self, cd, "Cooldown"); self.parts.cooldown = cd end

local function validCandidate(c)
    assert(c == nil or type(c) == "table", "candidateFilters must be a table or nil")
    if not c then return end
    for _, key in ipairs({ "includeSpellIDs", "excludeSpellIDs", "includeDispelTypes", "excludeDispelTypes" }) do
        assert(c[key] == nil or type(c[key]) == "table", key .. " must be a table or nil")
    end
    if c.includeSpellIDs then
        for id, v in pairs(c.includeSpellIDs) do assert(type(id) == "number" and v == true, "includeSpellIDs is a set") end
    end
    assert(c.maxDuration == nil or (type(c.maxDuration) == "number" and c.maxDuration >= 0), "maxDuration")
end
local function validFilter(f)
    assert(type(f) == "string" and f ~= "", "filter must be a non-empty string")
    for word in f:gmatch("[^|]+") do
        assert(word:gsub("^!", ""):match("^[A-Z_]+$"), "bad filter word " .. word)
    end
end

-- Blizzard_AuraContainerUtil.lua:403-419: the restriction lands on a button at once if PLAYER_LOGIN began, else at
-- PLAYER_ENTERING_WORLD. The client does not order that against the addon's own PLAYER_ENTERING_WORLD handlers;
-- the stub locks first, the stricter order.
local unlocked = {}
IsLoggedIn = function() return wow.loggedIn end
local function lockDeferred()
    for _, b in ipairs(unlocked) do b.auraRestricted = true end
    unlocked = {}
end

local function makeButton(container, options)
    local b = new("Button", container)
    b.template = "CustomAuraButtonTemplate"
    b.layoutForbidden = true
    b.auraButton = true
    b.parts = {}
    for k, v in pairs(Button) do rawset(b, k, v) end
    -- The callback runs before the restriction (Blizzard_AuraContainerFrameProviders.lua:76-86).
    if options.initializeFrame then options.initializeFrame(b) end
    if wow.loggedIn then b.auraRestricted = true else unlocked[#unlocked + 1] = b end
    container.buttons[#container.buttons + 1] = b
    return b
end

local Container = {}
function Container:SetUnit(unit) assert(type(unit) == "string"); self.unit = unit; wow.display(self) end
-- The client refreshes a container on UNIT_AURA of its unit only; a new target or focus shows once the addon calls
-- UpdateAllAuras (Blizzard_AuraContainer.lua:50-54: "exposed to allow external events to trigger refreshes").
function Container:UpdateAllAuras() wow.display(self) end
function Container:GetUnit() return self.unit end
function Container:AddAuraSlot(key, filter, options)
    assert(type(key) == "string" and key ~= "", "slotKey must be a non-empty string")
    validFilter(filter)
    assert(not self.slots[key], "aura slot already exists")
    options = options or {}
    validCandidate(options.candidateFilters)
    local b = makeButton(self, options)
    self.slots[key] = { filter = filter, candidate = options.candidateFilters, button = b, enabled = true }
    wow.display(self)
    return b
end
function Container:AddAuraGroup(key, filter, options)
    assert(type(key) == "string" and key ~= "", "groupKey must be a non-empty string")
    validFilter(filter)
    assert(not self.groups[key], "aura group already exists")
    options = options or {}
    validCandidate(options.candidateFilters)
    local max = options.maxFrameCount
    assert(max == nil or (type(max) == "number" and max >= 0 and max == math.floor(max)), "maxFrameCount")
    assert(options.layout == nil or type(options.layout) == "table", "layout must be a table or nil")
    local group = { filter = filter, candidate = options.candidateFilters, buttons = {} }
    for _ = 1, 10 do group.buttons[#group.buttons + 1] = makeButton(self, options) end
    group.enabled = true
    self.groups[key] = group
    self.layoutForbidden = true
    wow.display(self)
end
function Container:SetAuraSlotFilterString(key, filter)
    assert(self.slots[key], "aura slot not found"); validFilter(filter); self.slots[key].filter = filter
    wow.display(self)
end
function Container:SetAuraSlotCandidateFilters(key, c)
    assert(self.slots[key], "aura slot not found"); validCandidate(c); self.slots[key].candidate = c
    wow.display(self)
end
function Container:SetAuraSlotEnabled(key, enabled)
    assert(type(enabled) == "boolean", "enabled must be a boolean.")
    assert(self.slots[key], "aura slot not found")
    self.slots[key].enabled = enabled
    wow.display(self)
end
function Container:IsAuraSlotEnabled(key) return assert(self.slots[key], "aura slot not found").enabled end
function Container:SetAuraGroupEnabled(key, enabled)
    assert(type(enabled) == "boolean", "enabled must be a boolean.")
    assert(self.groups[key], "aura group not found")
    self.groups[key].enabled = enabled
    wow.display(self)
end
function Container:SetAuraGroupCandidateFilters(key, c)
    assert(self.groups[key], "aura group not found"); validCandidate(c); self.groups[key].candidate = c
end
function Container:SetFlowLayoutAxis(axis) assert(axis == 0 or axis == 1, "layoutAxis must be valid"); self.axis = axis end
function Container:SetFlowLayoutAnchorPoint(p) assert(type(p) == "string"); self.anchorPoint = p end
function Container:SetFlowLayoutGrowthDirection(h, v)
    assert(h == 1 or h == -1, "horizontalDirection must be valid")
    assert(v == 1 or v == -1, "verticalDirection must be valid")
    self.growth = { h, v }
end
function wow.setupContainer(c)
    c.slots, c.groups, c.buttons = {}, {}, {}
    c.auraRestricted = false
    for k, v in pairs(Container) do rawset(c, k, v) end
end

-- What the client shows. Off until a scenario calls wow.showAura: until then every aura button stays as it was made.
-- Once on, wow.shown[unit][spellID] is "HELPFUL" or "HARMFUL" for each aura on the unit, and a slot's button, or a
-- group's first, shows while its unit has an aura its filter and spell IDs admit and it is enabled.
wow.shown = nil
-- Optional caster information for an aura shown by the client, inaccessible to addon code.
wow.casters = {}
-- Whether the client tests an aura's spell ID against a candidate's lists at all
-- (AuraContainerUtil.CanApplyIdentityCandidateFilters, Blizzard_AuraContainerUtil.lua:52-87): always for a spell that
-- is never secret; a buff on the player, his pet and his group; else a buff only on a unit the player can assist and
-- a debuff only on one he cannot. So an enemy's buff, such as a shapeshift form, is never told apart by its spell.
local function identityFilters(unit, spellID, side)
    if C_Secrets.GetSpellAuraSecrecy(spellID) == Enum.SecrecyLevel.NeverSecret then return true end
    if side == "HELPFUL" and UnitIsPlayerControlledOrGroupMember(unit) then return true end
    return UnitCanAssist("player", unit, true, true) == (side == "HELPFUL")
end
local function admits(filter, candidate, unit)
    local words = {}
    for word in filter:gmatch("[^|]+") do words[word] = true end
    for spellID, side in pairs(wow.shown[unit] or {}) do
        -- With includeSpellIDs, an aura whose spell the client will not test is dropped (lines 94-111).
        local ids = candidate and candidate.includeSpellIDs
        if ids and not identityFilters(unit, spellID, side) then ids = {} end
        local caster = wow.casters[unit] and wow.casters[unit][spellID]
        -- The filter word PLAYER admits only the player's own auras, !PLAYER only others'; a caster the stub knows says
        -- whose it is.
        local mine = caster and caster.mine
        local whose = not caster or (not words.PLAYER or mine) and (not words["!PLAYER"] or not mine)
        if words[side] and (not ids or ids[spellID]) and whose then
            return true, caster
        end
    end
    return false
end
function wow.display(container)
    if not wow.shown then return end
    for _, slot in pairs(container.slots) do
        local match, caster = admits(slot.filter, slot.candidate, container.unit)
        slot.button.shown = slot.enabled and container.unit ~= nil and match
        local label = slot.button.parts.caster
        if label then
            label.shown = slot.button.shown and caster and caster.name ~= nil
            if label.shown then label.text = caster.name end
        end
    end
    for _, group in pairs(container.groups) do
        local on = group.enabled and container.unit ~= nil and admits(group.filter, group.candidate, container.unit)
        for i, b in ipairs(group.buttons) do b.shown = on and i == 1 end
    end
end
local function displayAll()
    for _, f in ipairs(wow.everything) do
        if f.objType == "AuraContainer" then wow.display(f) end
    end
end
-- Puts an aura on unit, or takes it off with side nil, and shows what the client would.
function wow.showAura(unit, spellID, side)
    assert(side == nil or side == "HELPFUL" or side == "HARMFUL", "side is HELPFUL, HARMFUL or nil")
    wow.shown = wow.shown or {}
    wow.shown[unit] = wow.shown[unit] or {}
    wow.shown[unit][spellID] = side
    displayAll()
end

-- The player's target or focus becomes another unit, whose auras are auras (spellID -> side), and the client fires
-- PLAYER_TARGET_CHANGED or PLAYER_FOCUS_CHANGED. No UNIT_AURA comes with it, so containers keep showing the old unit's
-- auras until something calls their UpdateAllAuras.
function wow.changeUnit(unit, auras)
    assert(unit == "target" or unit == "focus", "changeUnit: target or focus")
    wow.shown = wow.shown or {}
    wow.shown[unit] = auras or {}
    wow.fire(unit == "target" and "PLAYER_TARGET_CHANGED" or "PLAYER_FOCUS_CHANGED")
end

-- C_StringUtil.CreateNumericRuleFormatter, checked the way Plater and DBM call it on this client.
wow.formatters = setmetatable({}, { __mode = "k" })
C_StringUtil = {
    CreateNumericRuleFormatter = function()
        local formatter = { breakpoints = {} }
        function formatter:AddBreakpoint(rule)
            assert(type(rule) == "table" and type(rule.threshold) == "number" and type(rule.format) == "string",
                "AddBreakpoint({ threshold, format, step?, components? })")
            assert(rule.step == nil or type(rule.step) == "number", "step must be a number")
            assert(rule.components == nil or type(rule.components) == "table", "components must be a table")
            self.breakpoints[#self.breakpoints + 1] = rule
        end
        wow.formatters[formatter] = true
        return formatter
    end,
}

-- C_ namespaces --------------------------------------------------------------------------------------------
local nextSound = 0
C_UnitAuras = {
    AddAuraSound = function(trigger, sound)
        if wow.combat then error("AddAuraSound is restricted in combat", 2) end
        assert(trigger == 0 or trigger == 1 or trigger == 2, "trigger must be a UnitAuraSoundTrigger")
        assert(type(sound) == "table", "sound must be a UnitAuraSoundInfo")
        assert(type(sound.unitToken) == "string", "sound.unitToken")
        assert(type(sound.spellID) == "number", "sound.spellID")
        assert(sound.soundFileID == nil or type(sound.soundFileID) == "number", "sound.soundFileID")
        assert(sound.soundFileName == nil or type(sound.soundFileName) == "string", "sound.soundFileName")
        assert((sound.soundFileID == nil) ~= (sound.soundFileName == nil), "one of soundFileID and soundFileName")
        assert(sound.outputChannel == nil or type(sound.outputChannel) == "string", "sound.outputChannel")
        nextSound = nextSound + 1
        wow.auraSounds[nextSound] = { trigger = trigger, sound = sound }
        return nextSound
    end,
    RemoveAuraSound = function(id)
        assert(wow.auraSounds[id], "RemoveAuraSound: unknown id " .. wow.describe(id))
        wow.auraSounds[id] = nil
    end,
}
C_Container = {
    GetContainerNumSlots = function(bag) return wow.bags[bag] and #wow.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local item = wow.bags[bag] and wow.bags[bag][slot]
        if item then return { itemID = item, hyperlink = "|Hitem:" .. item .. "|h[item]|h" } end
    end,
    -- A false slot is a free one; every bag takes anything (family 0).
    GetContainerNumFreeSlots = function(bag)
        local free = 0
        for _, item in ipairs(wow.bags[bag] or {}) do if item == false then free = free + 1 end end
        return free, 0
    end,
}

-- Units ------------------------------------------------------------------------------------------------------
-- wow.target is the nameplate token of the player's target, or nil; C_NamePlate resolves "target" through it.
C_NamePlate = { GetNamePlateForUnit = function(unit)
    if unit == "target" then unit = wow.target end
    return unit and wow.plates[unit]
end }
-- wow.units[token] = { guid, name, realm, player, auras = { [spellID] = aura } }; any field may be a wow.secret. An
-- aura is true, the player's own with no end the stub knows, or { expirationTime, duration, mine }, mine true unless
-- it is false.
-- wow.combo is the combo points (plain or secret); wow.inCombat (a flag, plain or secret, or "throw" to make
-- UnitAffectingCombat refuse) and wow.attackable are by token, and
-- wow.attackable[token] = "throw" makes UnitCanAttack refuse.
wow.units, wow.combo, wow.inCombat, wow.attackable = {}, 0, {}, {}
UnitGUID = function(unit) local u = wow.units[unit]; return u and u.guid end
UnitName = function(unit) local u = wow.units[unit]; if u then return u.name, u.realm end end
UnitIsPlayer = function(unit) local u = wow.units[unit]; if u then return u.player or false end return false end
UnitExists = function(unit) return wow.units[unit] ~= nil end
-- wow.units[token].creature is the creature type's ID, 7 for Humanoid, plain or secret, or "throw" to make
-- UnitCreatureType refuse; a unit without one returns nothing. wow.units[token].creatureName, when set, is the name
-- returned with it, for a client that names a type with no ID.
local function creatureTypeName(id) return id == 7 and "Humanoid" or id == 1 and "Beast" or "Creature " .. id end
UnitCreatureType = function(unit)
    assert(type(unit) == "string", "UnitCreatureType: unit")
    local u = wow.units[unit]
    local id = u and u.creature
    if id == "throw" then error("UnitCreatureType: restricted", 2) end
    if id == nil then return nil end
    if issecretvalue(id) then return wow.secret("creature name"), id end
    if u.creatureName ~= nil then return u.creatureName, id end
    return creatureTypeName(id), id
end
C_CreatureInfo = { GetCreatureTypeInfo = function(id) return { name = creatureTypeName(id) } end }
GetComboPoints = function(unit, target)
    assert(unit == "player" and target == "target", "GetComboPoints(player, target)")
    return wow.combo
end
UnitAffectingCombat = function(unit)
    assert(type(unit) == "string", "UnitAffectingCombat: unit")
    local v = wow.inCombat[unit]
    if v == "throw" then error("UnitAffectingCombat: restricted", 2) end
    if v == nil then return false end
    return v
end
-- wow.threat is what UnitThreatSituation answers without a mob: nil on no threat list, a status 0 to 3, or a
-- wow.secret, as SecretWhenUnitThreatStateRestricted makes it.
UnitThreatSituation = function(unit, mob)
    assert(type(unit) == "string" and (mob == nil or type(mob) == "string"), "UnitThreatSituation: units")
    if mob == nil then return wow.threat end
end
-- Two tokens name one unit when they point at the same wow.units table; wow.unitComparisonSecret makes the answer
-- secret, as SecretWhenUnitComparisonRestricted does on restricted maps.
UnitIsUnit = function(a, b)
    assert(type(a) == "string" and type(b) == "string", "UnitIsUnit: units")
    if wow.unitComparisonSecret then return wow.secret("UnitIsUnit") end
    local u = wow.units[a]
    return u ~= nil and u == wow.units[b]
end
-- wow.instanceType is the zone's kind as IsInInstance names it: "none" in the open world, "pvp" in a battleground,
-- "party", "raid" or "scenario". WoW Forever has no arena.
wow.instanceType = "none"
IsInInstance = function() return wow.instanceType ~= "none", wow.instanceType end
-- wow.zone is the zone's name, the first of GetInstanceInfo's answers, then the kind as IsInInstance names it.
wow.zone = "Elwynn Forest"
GetInstanceInfo = function() return wow.zone, wow.instanceType end
-- wow.shift: whether Shift is held, as for a Shift-click.
wow.shift = false
IsShiftKeyDown = function() return wow.shift end
UnitCanAttack = function(a, b)
    assert(type(a) == "string" and type(b) == "string", "UnitCanAttack: units")
    local v = wow.attackable[b]
    if v == "throw" then error("UnitCanAttack: restricted", 2) end
    if v == nil then return true end
    return v
end
-- "Returns true for 'player', 'pet', 'vehicle', or any of 'partyn', 'partypetn', 'raidn', 'raidpetn'"
-- (UnitDocumentation.lua:2287-2290): an enemy player's token is none of them.
UnitIsPlayerControlledOrGroupMember = function(unit)
    assert(type(unit) == "string", "UnitIsPlayerControlledOrGroupMember: unit")
    return unit == "player" or unit == "pet" or unit == "vehicle" or unit:find("^party") ~= nil
        or unit:find("^raid") ~= nil
end
-- wow.assistable[token]: whether the player can help the unit; himself and his pet always, any other unit only when
-- a scenario says so.
wow.assistable = {}
UnitCanAssist = function(a, b)
    assert(type(a) == "string" and type(b) == "string", "UnitCanAssist: units")
    if b == "player" or b == "pet" then return true end
    return wow.assistable[b] == true
end
-- wow.units[token].dead: the unit is a corpse or a ghost.
UnitIsDeadOrGhost = function(unit)
    assert(type(unit) == "string", "UnitIsDeadOrGhost: unit")
    local u = wow.units[unit]
    return u ~= nil and u.dead == true
end
-- wow.casts[token] = { channel, locked }: the unit casts, or channels with channel true. locked is notInterruptible:
-- true, false, nil or "secret". id is the cast's castBarID, never secret, or nil. The payload reads secret for every unit but the player
-- (SecretWhenUnitSpellCastRestricted), except isTradeskill, which never does; with no cast both return nothing.
wow.casts = {}
local function castInfo(unit, channel)
    assert(type(unit) == "string", "UnitCastingInfo: unit")
    local cast = wow.casts[unit]
    if not cast or (cast.channel == true) ~= channel then return end
    local function hidden(v, label)
        if unit == "player" then return v end
        return wow.secret(label)
    end
    local locked = cast.locked
    if locked == "secret" then locked = wow.secret("notInterruptible") end
    local name, start, stop = hidden("Shadow Bolt", "name"), hidden(1000, "start"), hidden(4000, "end")
    if channel then return name, name, 136197, start, stop, false, locked, hidden(686, "spellID"), false, 0, cast.id end
    return name, name, 136197, start, stop, false, hidden("Cast-1", "castID"), locked, hidden(686, "spellID"),
        cast.id
end
UnitCastingInfo = function(unit) return castInfo(unit, false) end
UnitChannelInfo = function(unit) return castInfo(unit, true) end

-- Game errors and loot. UI_ERROR_MESSAGE carries an index that GetGameMessageInfo names (GameErrorDocumentation.lua):
-- wow.gameErrors[index] is that name, and a name in the list below is also a global with the error's text, as in
-- GlobalStrings. wow.lootSources is the source GUID of each slot of the open loot window, in slot order; with none,
-- the window is empty.
wow.gameErrors = { [1] = "ERR_ALREADY_PICKPOCKETED", [2] = "SPELL_FAILED_TARGET_NO_POCKETS", [3] = "ERR_OUT_OF_ENERGY" }
ERR_ALREADY_PICKPOCKETED = "Your target has already had its pockets picked"
SPELL_FAILED_TARGET_NO_POCKETS = "No pockets to pick"
ERR_OUT_OF_ENERGY = "Not enough energy"
SPELL_FAILED_REAGENTS = "Missing reagent: %s"
SPELL_FAILED_EQUIPPED_ITEM_CLASS = "Must have a %s equipped"
GetGameMessageInfo = function(index) return wow.gameErrors[index] end
wow.lootSources = {}
GetNumLootItems = function() return #wow.lootSources end
GetLootSourceInfo = function(slot) return wow.lootSources[slot], 1 end

-- Aura reads ---------------------------------------------------------------------------------------------------
-- While auras are secret any Lua read throws, as the client does for a tainted caller. wow.auraReads counts every
-- read the addon attempts.
-- Two shapes of aura state, one per API: wow.units[token].auras answers GetUnitAuraBySpellID, and wow.auras[unit],
-- a list of { spellId, name, icon, duration, expirationTime, applications, tooltip, alwaysSecret }, answers the
-- index and tooltip reads.
wow.auras = { player = {} }
wow.auraReads = 0
local function denyAura() error("Auras cannot be accessed when secret while tainted by 'UltimateRogueUI'", 3) end

local nextInstance = 0
function wow.addAura(unit, aura)
    nextInstance = nextInstance + 1
    aura.auraInstanceID = nextInstance
    aura.applications = aura.applications or 0
    aura.duration = aura.duration or 0
    aura.expirationTime = aura.expirationTime or 0
    table.insert(wow.auras[unit], aura)
    return aura
end
function wow.removeAura(unit, aura)
    for i, a in ipairs(wow.auras[unit]) do
        if a == aura then table.remove(wow.auras[unit], i) return end
    end
end

-- wow.auraSecrecy[spellID] is the spell's Enum.SecrecyLevel as an aura; ContextuallySecret without one, as the
-- owner's client answers for every rogue spell probed (UltimateRogueUIDB.probe, "aura secret Sap: false, secrecy 2").
Enum.SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 }
wow.auraSecrecy = {}
C_Secrets = {
    GetSpellAuraSecrecy = function(spellID)
        assert(type(spellID) == "number", "GetSpellAuraSecrecy: a spell ID")
        return wow.auraSecrecy[spellID] or Enum.SecrecyLevel.ContextuallySecret
    end,
    ShouldAurasBeSecret = function() return aurasSecret() end,
    ShouldUnitAuraIndexBeSecret = function(unit, index, filter)
        local aura = (wow.auras[unit] or {})[index]
        return aurasSecret() or (aura ~= nil and aura.alwaysSecret == true)
    end,
}
-- AuraData as the client gives it: an aura with no end has expirationTime and duration 0.
C_UnitAuras.GetUnitAuraBySpellID = function(unit, spellID)
    wow.auraReads = wow.auraReads + 1
    if aurasSecret() then denyAura() end
    local u = wow.units[unit]
    local aura = u and u.auras and u.auras[spellID]
    if not aura then return nil end
    if aura == true then aura = {} end
    return { spellId = spellID, expirationTime = aura.expirationTime or 0, duration = aura.duration or 0,
        sourceUnit = aura.mine ~= false and "player" or "party1", isFromPlayerOrPlayerPet = true, isHarmful = true,
        isHelpful = false }
end
-- The stub keeps only harmful auras, so any HARMFUL filter reads them all.
C_UnitAuras.GetAuraDataByIndex = function(unit, index, filter)
    wow.auraReads = wow.auraReads + 1
    if aurasSecret() then denyAura() end
    assert(type(filter) == "string" and filter:find("^HARMFUL"), "stub serves only HARMFUL, got " .. wow.describe(filter))
    local aura = (wow.auras[unit] or {})[index]
    if not aura then return nil end
    if aura.alwaysSecret then denyAura() end
    return {
        auraInstanceID = aura.auraInstanceID, spellId = aura.spellId, name = aura.name, icon = aura.icon,
        duration = aura.duration, expirationTime = aura.expirationTime, applications = aura.applications,
        isHarmful = true, isHelpful = false,
    }
end

-- Returns the continuation token and the slots; the stub has no slots to list.
C_UnitAuras.GetAuraSlots = function(unit, filter)
    wow.auraReads = wow.auraReads + 1
    if aurasSecret() then denyAura() end
    assert(type(unit) == "string" and type(filter) == "string", "GetAuraSlots(unit, filter)")
    return nil
end

-- Restrictions -------------------------------------------------------------------------------------------------
-- RestrictedActionsConstantsDocumentation.lua and RestrictedActionsDocumentation.lua.
Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 }
wow.restrictions = {}
local announcing = false
C_RestrictedActions = {
    GetAddOnRestrictionState = function(kind) return wow.restrictions[kind] or 0 end,
    IsAddOnRestrictionActive = function(kind) return not announcing and wow.restrictions[kind] == 2 end,
}
-- Starts or ends a restriction by its Enum.AddOnRestrictionType name, such as "PvPMatch", in the documented order:
-- ADDON_RESTRICTION_STATE_CHANGED comes with Activating before the restriction holds, and with Inactive after it
-- ended. wow.restricted follows the restrictions that make auras secret out of combat.
function wow.restrict(kind, on)
    local id = assert(Enum.AddOnRestrictionType[kind], "no restriction kind " .. tostring(kind))
    local function settle()
        wow.restricted = false
        for k = 1, 4 do wow.restricted = wow.restricted or wow.restrictions[k] == 2 end
    end
    if on then
        wow.restrictions[id] = 1
        announcing = true
        wow.fire("ADDON_RESTRICTION_STATE_CHANGED", id, 1)
        announcing = false
        wow.restrictions[id] = 2
        settle()
    else
        wow.restrictions[id] = 0
        settle()
        announcing = true
        wow.fire("ADDON_RESTRICTION_STATE_CHANGED", id, 0)
        announcing = false
    end
end

-- Time and timers ----------------------------------------------------------------------------------------------
-- GetTime reads wow.now. wow.advance(seconds) runs 50 ms frames, as the client does: GetTime holds the frame's
-- time in whole milliseconds, timers that came due fire in due order, then OnUpdate runs on every visible frame.
-- Whole milliseconds keep 0.05 s steps from drifting, so ten seconds on is exactly ten seconds on. A timer made
-- during a frame, C_Timer.After(0) included, fires on the next frame at the earliest. Each timer remembers the
-- feature folder that made it, say "features/sap", so a scenario counts only its own feature's timers.
wow.now = 1000
wow.timers = {}
GetTime = function() return wow.now end
local function maker()
    for level = 2, 20 do
        local info = debug.getinfo(level, "S")
        if not info then break end
        local folder = info.source:match("/(features/[^/]+)/")
        if folder then return folder end
    end
end
local function newTimer(delay, fn, interval, iterations)
    local t = { at = wow.now + delay, fn = fn, interval = interval, left = iterations, owner = maker() }
    function t:Cancel() self.cancelled = true end
    function t:IsCancelled() return self.cancelled == true end
    wow.timers[#wow.timers + 1] = t
    return t
end
C_Timer = {
    After = function(delay, fn)
        assert(type(delay) == "number" and delay >= 0 and type(fn) == "function", "C_Timer.After(seconds, callback)")
        newTimer(delay, function() fn() end)
    end,
    NewTimer = function(delay, fn)
        assert(type(delay) == "number" and delay >= 0 and type(fn) == "function", "C_Timer.NewTimer(seconds, callback)")
        return newTimer(delay, fn)
    end,
    NewTicker = function(interval, fn, iterations)
        assert(type(interval) == "number" and interval > 0 and type(fn) == "function", "C_Timer.NewTicker(seconds, callback)")
        assert(iterations == nil or (type(iterations) == "number" and iterations > 0), "C_Timer.NewTicker: iterations")
        return newTimer(interval, fn, interval, iterations)
    end,
}
local function fireDue()
    local due = {}
    for _, t in ipairs(wow.timers) do
        if not t.cancelled and t.at <= wow.now + 1e-9 then due[#due + 1] = t end
    end
    table.sort(due, function(a, b) return a.at < b.at end)
    for _, t in ipairs(due) do
        if not t.cancelled then
            if t.interval then
                t.at = t.at + t.interval
                if t.left then
                    t.left = t.left - 1
                    if t.left == 0 then t.cancelled = true end
                end
            else
                t.cancelled = true
            end
            t.fn(t)
        end
    end
end
local function ms(t) return math.floor(t * 1000 + 0.5) / 1000 end
-- The client's own look at a frame: shown with every parent, read past any access restriction.
local function visible(f)
    while f do
        if not rawget(f, "shown") then return false end
        f = rawget(f, "parent")
    end
    return true
end
function wow.advance(seconds)
    local stop = ms(wow.now + seconds)
    while wow.now < stop - 1e-9 do
        local before = wow.now
        wow.now = stop - wow.now <= 0.05 + 1e-9 and stop or ms(wow.now + 0.05)
        fireDue()
        for _, f in ipairs(wow.everything) do
            local onUpdate = f.scripts.OnUpdate
            if onUpdate and visible(f) then onUpdate(f, wow.now - before) end
            local left = rawget(f, "easeLeft")
            if left and visible(f) then
                f.easeLeft = left - (wow.now - before)
                if f.easeLeft <= 1e-9 then f:SetToTargetValue() end
            end
        end
    end
end
-- Fires every live ticker the feature with this id made once, whatever its interval, without moving time.
function wow.tick(feature)
    for _, t in ipairs(wow.timers) do
        if t.interval and not t.cancelled and t.owner == "features/" .. feature then t.fn(t) end
    end
end
-- Live timers, or live tickers, that the feature with this id made; every live one without an id.
function wow.liveTimers(feature)
    local n = 0
    for _, t in ipairs(wow.timers) do
        if not t.cancelled and (not feature or t.owner == "features/" .. feature) then n = n + 1 end
    end
    return n
end
function wow.liveTickers(feature)
    local n = 0
    for _, t in ipairs(wow.timers) do
        if t.interval and not t.cancelled and (not feature or t.owner == "features/" .. feature) then n = n + 1 end
    end
    return n
end

-- Items, spells, weapon enchantments, tooltips and trade --------------------------------------------------------
Enum.WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
Enum.ItemEnchantType = { None = 0, Permanent = 1, Temporary = 2, Imbue = 3 }
-- wow.itemNames[itemID], wow.itemSpells[itemID] (the item's use spell), wow.known[spellID], wow.lines[itemID] (tooltip
-- lines after the name), wow.trade[slot] (the other side's items). The player knows Sap's first rank, as a rogue from
-- level 10 does; a scenario of a younger rogue clears it.
wow.itemNames, wow.itemSpells, wow.known, wow.lines, wow.trade = {}, {}, { [6770] = true }, {}, {}
-- wow.enchants[16 or 17] = { ms = number, source = "item" or "paperdoll" }, or with rows = { { kind, id, icon, ms,
-- charges }, ... } for several coats; fails = true makes GetWeaponEnchantInfo throw for that weapon, while PaperDoll
-- still answers with one coat, the imbue first. wow.enchantSecret: "combat" makes every value secret in combat, true
-- always, false never; a set of fields, such as { timeLeft = true, charges = true }, makes just those secret always.
wow.enchants, wow.enchantSecret = {}, "combat"
-- How often the addon said yes to the game's "Replace?".
wow.replaced = 0
Enum.ItemClass = { Weapon = 2 }
Enum.ItemWeaponSubclass = { Axe1H = 0, Mace1H = 4, Sword1H = 7, Unarmed = 13, Dagger = 15 }
wow.weapons = {}
-- wow.equipped[slot] is the item ID worn in a slot other than the weapons', such as a trinket's 13 and 14, and
-- wow.itemCooldowns[slot] = { start, duration } its cooldown, secret in combat and while addons are restricted.
wow.equipped, wow.itemCooldowns = {}, {}
GetInventoryItemID = function(_, slot) return wow.equipped[slot] or wow.weapons[slot] and slot end
GetInventoryItemCooldown = function(_, slot)
    local cd = wow.itemCooldowns[slot] or { 0, 0 }
    if wow.combat or wow.restricted then return wow.secret("start"), wow.secret("duration"), 1 end
    return cd[1], cd[2], 1
end
GetInventoryItemTexture = function(_, slot) return wow.weapons[slot] and 2000000 + slot end
local function itemCount(itemID)
    local n = 0
    for bag = 0, NUM_BAG_SLOTS do
        for _, id in pairs(wow.bags[bag] or {}) do if id == itemID then n = n + 1 end end
    end
    return n
end
local function enchantValue(v, field)
    local secret = wow.enchantSecret
    if secret == true or secret == "combat" and wow.combat or type(secret) == "table" and secret[field] then
        return wow.secret(field)
    end
    return v
end
C_Item = {
    GetItemInfoInstant = function(id)
        return id, nil, nil, nil, 2000000 + id, Enum.ItemClass.Weapon, wow.weapons[id]
    end,
    GetItemCount = function(id) assert(type(id) == "number", "GetItemCount: id"); return itemCount(id) end,
    GetItemNameByID = function(id) return wow.itemNames[id] end,
    GetItemIconByID = function(id) return 1000000 + id end,
    GetItemMaxStackSizeByID = function(id) return wow.stackSizes[id] or 20 end,
    -- One instance per slot; a scenario that moves items gives them their own GUIDs.
    GetItemGUID = function(loc) return "guid:" .. loc.bag .. ":" .. loc.slot end,
    GetItemSpell = function(id)
        assert(type(id) == "number", "GetItemSpell: id")
        if wow.itemSpells[id] then return "Spell " .. id, wow.itemSpells[id] end
    end,
    GetWeaponEnchantInfo = function(weaponSlot)
        assert(weaponSlot == 0 or weaponSlot == 1 or weaponSlot == 2, "GetWeaponEnchantInfo: weaponSlot")
        local e = wow.enchants[16 + weaponSlot]
        if e and e.fails then error("GetWeaponEnchantInfo failed") end
        if not e or e.source ~= "item" then return {} end
        local list = {}
        for _, row in ipairs(e.rows or { e }) do
            list[#list + 1] = { hasEnchant = enchantValue(true, "hasEnchant"),
                enchantType = enchantValue(row.kind or 3, "enchantType"), timeLeft = enchantValue(row.ms, "timeLeft"),
                charges = enchantValue(row.charges or 0, "charges"), enchantID = enchantValue(row.id or 627, "enchantID"),
                enchantIconID = enchantValue(row.icon or 1, "enchantIconID") }
        end
        return list
    end,
    ReplaceEnchant = function() wow.replaced = wow.replaced + 1 end,
}
wow.stackSizes = {}

-- Item range checks (C_Item.IsItemInRange in ItemDocumentation.lua). wow.distance[token] is how far the unit stands,
-- in yards, or "secret"; nil gives no answer. "target" stands where its token does. The client knows each item's
-- reach; these are the items LibRangeCheck-3.0 lists for Era and Forever, an unknown item answers nil. In combat the
-- client blocks the check on a unit you cannot attack (LibRangeCheck's InCombatLockdownRestriction), and a pcall
-- does not hide that: the stub hands it to the error handler.
wow.distance = {}
local itemReach = { [8149] = 5, [15826] = 5, [17626] = 10, [17689] = 10, [4559] = 15, [1191] = 20, [13892] = 20,
    [13289] = 25, [835] = 30, [4941] = 30, [18904] = 35, [1399] = 35, [4945] = 40, [8348] = 40 }
C_Item.RequestLoadItemDataByID = function(id) assert(type(id) == "number", "RequestLoadItemDataByID: id") end
C_Item.IsItemInRange = function(id, unit)
    assert(type(id) == "number" and type(unit) == "string", "IsItemInRange: an item and a unit")
    if wow.combat and UnitCanAttack("player", unit) ~= true then
        geterrorhandler()("ADDON_ACTION_BLOCKED: C_Item.IsItemInRange in combat on a unit you cannot attack")
        return nil
    end
    local yards = wow.distance[unit]
    if yards == nil and unit == "target" and wow.target then yards = wow.distance[wow.target] end
    if yards == "secret" then return wow.secret("inRange") end
    if id == 11905 and wow.boomerang and yards then return yards >= 8 and yards <= 30 end
    if yards == nil or not itemReach[id] then return nil end
    return yards <= itemReach[id]
end

-- Vendors and money (MerchantFrameDocumentation.lua; GetMerchantNumItems, GetMerchantItemID, GetMerchantItemMaxStack
-- and BuyMerchantItem as Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua calls them). wow.merchant is the open
-- vendor's list, { { itemID, name, price, stackCount, numAvailable, isUsable, ... } } with the documented defaults
-- filled in; wow.bought records each BuyMerchantItem as { index, quantity }. wow.money is in copper.
wow.merchant, wow.bought, wow.money = {}, {}, 0
GetMoney = function() return wow.money end
GetMerchantNumItems = function() return #wow.merchant end
GetMerchantItemID = function(index) return wow.merchant[index] and wow.merchant[index].itemID end
GetMerchantItemMaxStack = function(index) return wow.merchant[index].maxStack or 20 end
BuyMerchantItem = function(index, quantity)
    assert(wow.merchant[index], "BuyMerchantItem: no item " .. tostring(index))
    wow.bought[#wow.bought + 1] = { index = index, quantity = quantity or 1 }
end
C_MerchantFrame = {
    GetItemInfo = function(index)
        local item = assert(wow.merchant[index], "C_MerchantFrame.GetItemInfo: no item " .. tostring(index))
        return { name = item.name, texture = 1000000 + item.itemID, price = item.price or 0, stackCount = item.stackCount or 1,
            numAvailable = item.numAvailable or -1, isPurchasable = item.isPurchasable ~= false,
            isUsable = item.isUsable ~= false, hasExtendedCost = item.hasExtendedCost or false, currencyID = item.currencyID }
    end,
}

-- Professions (TradeSkillUIDocumentation.lua). wow.profession is the skill line the open window shows, 0 for none;
-- wow.recipes[recipeID] = { learned, craftable }; wow.crafted records each CraftRecipe as { recipe, count }.
-- wow.tradeSkillLinked: the window shows another player's linked list; wow.tradeSkillReady false: its list is still
-- loading. The undocumented calls are the ones Blizzard_Professions.lua and Blizzard_ProfessionsFrame.lua make.
wow.profession, wow.recipes, wow.crafted, wow.tradeSkillLinked, wow.tradeSkillReady = 0, {}, {}, false, true
C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = wow.profession, professionName = "", skillLevel = 1 } end,
    IsTradeSkillReady = function() return wow.tradeSkillReady end,
    IsDataSourceChanging = function() return not wow.tradeSkillReady end,
    IsNPCCrafting = function() return false end,
    IsTradeSkillGuild = function() return false end,
    IsTradeSkillGuildMember = function() return false end,
    IsTradeSkillLinked = function() return wow.tradeSkillLinked end,
    GetRecipeInfo = function(recipe)
        local r = wow.recipes[recipe]
        if r then return { recipeID = recipe, name = "Recipe " .. recipe, learned = r.learned ~= false } end
    end,
    GetCraftableCount = function(recipe) return wow.recipes[recipe] and wow.recipes[recipe].craftable or 0 end,
    CraftRecipe = function(recipe, count)
        assert(type(recipe) == "number" and type(count) == "number", "CraftRecipe(recipeSpellID, numCasts)")
        wow.crafted[#wow.crafted + 1] = { recipe = recipe, count = count }
    end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
-- wow.skills[skillLineID] = { rank, maxRank }, plain or secret; wow.level and wow.maxLevel are the player's level and
-- the highest one.
wow.skills, wow.level, wow.maxLevel = {}, 60, 60
C_SkillInfo = {
    GetSkillLineInfoByID = function(id)
        local s = wow.skills[id]
        if s then return { skillID = id, name = "Skill " .. id, rank = s[1], maxRank = s[2], modifier = 0, tempPoints = 0 } end
    end,
}
UnitLevel = function(unit) assert(unit == "player", "UnitLevel: the stub knows the player only"); return wow.level end
GetMaxPlayerLevel = function() return wow.maxLevel end
-- The character window's slots: inventory slot and the empty-slot picture.
GetInventorySlotInfo = function(name)
    local slots = { MAINHANDSLOT = { 16, 136518 }, SECONDARYHANDSLOT = { 17, 136524 } }
    local slot = assert(slots[name], "GetInventorySlotInfo: no slot " .. tostring(name))
    return slot[1], slot[2], false
end
C_PaperDollInfo = {
    GetTemporaryEnchantmentInfo = function(slot)
        assert(slot == 16 or slot == 17 or slot == 18, "GetTemporaryEnchantmentInfo: slot")
        local e = wow.enchants[slot]
        if e and e.fails then
            local rows = e.rows or { e }
            local row = rows[1]
            for _, r in ipairs(rows) do
                if (r.kind or 3) == Enum.ItemEnchantType.Imbue then row = r; break end
            end
            if not row then return nil end
            return { enchantID = row.id or 627, remainingTimeMs = enchantValue(row.ms, "timeLeft"),
                chargesRemaining = enchantValue(row.charges or 0, "charges"), hasExpirationTime = true }
        end
        if e and e.source == "paperdoll" then
            return { enchantID = e.id or 625, remainingTimeMs = enchantValue(e.ms, "timeLeft"),
                chargesRemaining = enchantValue(e.charges or 0, "charges"), hasExpirationTime = true }
        end
    end,
}
-- Every spell has its own icon: wow.spellTextures, or 100000 + id.
wow.spellNames = { [1804] = "Pick Lock" }
wow.spellTextures = { [1804] = 136058 }
C_Spell = {
    GetSpellName = function(id) return wow.spellNames[id] end,
    GetSpellTexture = function(id) return wow.spellTextures[id] or 100000 + id end,
}
C_SpellBook = { IsSpellKnown = function(id) return wow.known[id] == true end }
-- wow.talents: { { spellID, rank }, ... }, the nodes of the one talent tree; nil while the client has no talents to tell.
C_ClassTalents = { GetActiveConfigID = function() return wow.talents and 1 end }
C_Traits = {
    GetConfigInfo = function(config) return config and { treeIDs = { 7 } } end,
    GetTreeNodes = function()
        local nodes = {}
        for i in ipairs(wow.talents) do nodes[i] = i end
        return nodes
    end,
    GetNodeInfo = function(_, node) return { entryIDs = { node }, activeRank = wow.talents[node][2] } end,
    GetEntryInfo = function(_, entry) return { definitionID = entry } end,
    GetDefinitionInfo = function(definition) return { spellID = wow.talents[definition][1] } end,
}
-- wow.costs[spellID]: the energy the spell costs, a number, or "secret" for a cost the client hides; no entry, no cost.
wow.costs = {}
C_Spell.GetSpellPowerCost = function(id)
    local cost = wow.costs[id]
    if cost == nil then return {} end
    if cost == "secret" then cost = wow.secret("cost") end
    return { { type = Enum.PowerType.Energy, name = "ENERGY", cost = cost, minCost = cost, costPercent = 0, costPerSec = 0 } }
end
-- wow.usable[spellID]: true, "noPower" (usable but for power), "secret" (both answers secret) or nil (not usable).
wow.usable = {}
C_Spell.IsSpellUsable = function(id)
    local u = wow.usable[id]
    if u == "secret" then return wow.secret("usable"), wow.secret("noPower") end
    return u == true, u == "noPower"
end
-- The main hand's speed in seconds, or "secret".
wow.attackSpeed = 2
UnitAttackSpeed = function(unit)
    assert(unit == "player", "UnitAttackSpeed: the player")
    if wow.attackSpeed == "secret" then return wow.secret("speed"), nil end
    return wow.attackSpeed, nil
end
-- wow.cooldowns[spellID] = { start, duration, gcd, onHold }: a cooldown that runs from start for duration seconds,
-- the global cooldown if gcd, held and not started yet if onHold. startTime and duration read secret while cooldowns
-- are restricted (SecretWhenCooldownsRestricted: combat, an encounter, a key, a PvP match) or with
-- wow.cooldownsSecret; isEnabled, isActive and isOnGCD never do (SpellSharedDocumentation.lua).
wow.cooldowns = {}
C_Spell.GetSpellCooldown = function(id)
    assert(type(id) == "number", "GetSpellCooldown: a spell ID")
    local cd = wow.cooldowns[id]
    local active = cd ~= nil and not cd.onHold and wow.now < cd.start + cd.duration
    local start, duration = active and cd.start or 0, active and cd.duration or 0
    if wow.combat or wow.restricted or wow.cooldownsSecret then
        start, duration = wow.secret("startTime"), wow.secret("duration")
    end
    return { startTime = start, duration = duration, isEnabled = not (cd and cd.onHold), isActive = active,
        modRate = 1, isOnGCD = active and cd.gcd == true }
end
-- wow.inRange: whether the target stands in range of any spell, true, false, nil (no answer) or "secret".
-- Ranged attacks (wow.reachFrom8) answer by wow.distance: 8 to 30 yards.
wow.reachFrom8 = { [2764] = true }
C_Spell.IsSpellInRange = function(id, unit)
    assert(type(id) == "number" and (unit == nil or type(unit) == "string"), "IsSpellInRange: a spell ID and a unit")
    if wow.reachFrom8[id] then
        local yards = wow.distance[unit]
        if type(yards) ~= "number" then return nil end
        return yards >= 8 and yards <= 30
    end
    if wow.inRange == "secret" then return wow.secret("inRange") end
    return wow.inRange
end
-- wow.harmful[spellID]: true for a spell that can be cast on hostile targets, or "secret".
wow.harmful = {}
C_Spell.IsSpellHarmful = function(id)
    assert(id ~= nil, "IsSpellHarmful: a spell")
    if wow.harmful[id] == "secret" then return wow.secret("harmful") end
    return wow.harmful[id] == true
end
-- The client's duration object for a spell's cooldown, opaque to Lua: the stub records which spell it describes.
C_Spell.GetSpellCooldownDuration = function(id, ignoreGCD)
    assert(type(id) == "number", "GetSpellCooldownDuration: a spell ID")
    return { spell = id, ignoreGCD = ignoreGCD }
end
wow.stealthed = false
IsStealthed = function() return wow.stealthed end
-- wow.class is the player's class file name, as UnitClass gives it second; wow.vehicle and wow.taxi: the player is in a
-- vehicle with its own bar, on a flight path.
wow.class, wow.vehicle, wow.taxi = "ROGUE", false, false
-- Another unit's class is wow.units[token].class, its file name, plain or a wow.secret; a unit without one has none.
UnitClass = function(unit)
    if unit ~= "player" then
        local u = wow.units[unit]
        local class = u and u.class
        if class == nil then return nil end
        if issecretvalue(class) then return wow.secret("class name"), class, 0 end
        return class:sub(1, 1) .. class:sub(2):lower(), class, 0
    end
    return wow.class:sub(1, 1) .. wow.class:sub(2):lower(), wow.class, 0
end
-- wow.units[token].power is the token of the unit's power, MANA without one.
UnitPowerType = function(unit) return 0, wow.units[unit] and wow.units[unit].power or "MANA" end
-- Action bars and key bindings. wow.actions[slot] = { kind, id }, as GetActionInfo gives them; wow.bindings[command]
-- is the key bound to a binding command such as ACTIONBUTTON1; wow.macroSpells[index] is the spell a macro casts.
wow.actions, wow.bindings, wow.macroSpells = {}, {}, {}
GetActionInfo = function(slot)
    assert(type(slot) == "number", "GetActionInfo: a slot")
    local action = wow.actions[slot]
    if action then return action[1], action[2] end
end
GetBindingKey = function(command)
    assert(type(command) == "string", "GetBindingKey: a command")
    return wow.bindings[command]
end
GetMacroSpell = function(index) return wow.macroSpells[index] end
UnitHasVehicleUI = function(unit) assert(unit == "player", "UnitHasVehicleUI: player"); return wow.vehicle end
UnitOnTaxi = function(unit) assert(unit == "player", "UnitOnTaxi: player"); return wow.taxi end
local function itemTooltip(itemID)
    local lines = { { leftText = wow.itemNames[itemID] or "Item", leftColor = { r = 1, g = 1, b = 1 } } }
    for _, line in ipairs(wow.lines[itemID] or {}) do lines[#lines + 1] = line end
    return { type = 0, id = itemID, lines = lines }
end
C_TooltipInfo = {
    GetBagItem = function(bag, slot)
        if wow.combat then error("stub: the addon reads bag tooltips only out of combat", 2) end
        local id = wow.bags[bag] and wow.bags[bag][slot]
        if id then return itemTooltip(id) end
    end,
    GetTradeTargetItem = function(slot)
        local id = wow.trade[slot]
        if id then return itemTooltip(id) end
    end,
    GetUnitDebuffByAuraInstanceID = function(unit, auraInstanceID, filter)
        if aurasSecret() then denyAura() end
        for _, aura in ipairs(wow.auras[unit] or {}) do
            if aura.auraInstanceID == auraInstanceID then
                if aura.alwaysSecret then denyAura() end
                wow.tooltipReads = (wow.tooltipReads or 0) + 1
                local lines = { { leftText = aura.name, type = 13 } }
                for line in (aura.tooltip or ""):gmatch("[^\n]+") do lines[#lines + 1] = { leftText = line, type = 0 } end
                if aura.expirationTime > 0 then
                    lines[#lines + 1] = { leftText = string.format("%d seconds remaining", math.ceil(aura.expirationTime - wow.now)), type = 0 }
                end
                return { type = 7, lines = lines }
            end
        end
    end,
}
-- Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua: post-calls run with (tooltip, tooltipData) after the client
-- drew a tooltip from its data. wow.itemTooltip(itemID) draws an item's tooltip on GameTooltip, as hovering a link or a
-- bag slot does, and returns the lines added after the client's own, as { text, r, g, b }.
Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }
local postCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn)
        assert(type(fn) == "function", "AddTooltipPostCall: a function")
        postCalls[kind] = postCalls[kind] or {}
        table.insert(postCalls[kind], fn)
    end,
}
function wow.itemTooltip(itemID, data)
    GameTooltip.calls = {}
    data = data or itemTooltip(itemID)
    for _, fn in ipairs(postCalls[data.type] or {}) do fn(GameTooltip, data) end
    local added = {}
    for _, call in ipairs(GameTooltip.calls) do
        if call[1] == "AddLine" then added[#added + 1] = { call[2], call[3], call[4], call[5] } end
    end
    return added
end
-- The player's side, zone map and waypoint. wow.faction, wow.mapID; wow.waypoint is the last point set, or nil.
wow.faction, wow.mapID = "Alliance", nil
UnitFactionGroup = function(unit) assert(unit == "player", "UnitFactionGroup: the player"); return wow.faction, wow.faction end
UiMapPoint = { CreateFromCoordinates = function(mapID, x, y) return { uiMapID = mapID, position = { x = x, y = y } } end }
C_Map = {
    GetBestMapForUnit = function(unit) assert(unit == "player", "GetBestMapForUnit: the player"); return wow.mapID end,
    CanSetUserWaypointOnMap = function(mapID) assert(type(mapID) == "number", "CanSetUserWaypointOnMap: a map"); return true end,
    SetUserWaypoint = function(point)
        assert(type(point) == "table" and type(point.uiMapID) == "number", "SetUserWaypoint: a UiMapPoint")
        wow.waypoint = point
        return true
    end,
}
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) wow.superTracked = on end }
-- Macro conditionals (SecureCmdOptionParse): "[cond,cond] value; [cond] value; value", the first clause whose
-- conditions all hold. The stub knows combat and nocombat (UnitAffectingCombat, wow.combat here) and refuses others.
local CONDITIONS = { combat = function() return wow.combat end, nocombat = function() return not wow.combat end }
function SecureCmdOptionParse(options)
    for clause in (options .. ";"):gmatch("([^;]*);") do
        local holds = true
        for conds in clause:gmatch("%[([^%]]*)%]") do
            for cond in conds:gmatch("[^,%s]+") do
                local test = assert(CONDITIONS[cond], "stub: SecureCmdOptionParse knows no condition " .. cond)
                holds = holds and test()
            end
        end
        local rest = clause:gsub("%[[^%]]*%]", ""):match("^%s*(.-)%s*$")
        if holds then return rest ~= "" and rest or nil end
    end
end
-- SecureHandlers.lua: SecureHandlerWrapScript runs preBody, a snippet, before the frame's own script. The header must
-- be explicitly protected (a SecureHandler template). A snippet runs in the restricted environment: no addon
-- globals, only the client's (SecureCmdOptionParse here), and self is a handle to the frame. For OnClick a pre-body
-- that returns false stops the click (Wrapped_Click).
function SecureHandlerWrapScript(frame, script, header, preBody, postBody)
    assert(frame and frame.objType, "Invalid frame")
    assert(type(script) == "string", "Invalid script id")
    assert(header and rawget(header, "protected"), "Header frame must be explicitly protected")
    assert(type(preBody) == "string", "Invalid pre-handler body")
    assert(postBody == nil or type(postBody) == "string", "Invalid post-handler body")
    if wow.combat then error("ADDON_ACTION_BLOCKED: SecureHandlerWrapScript in combat", 2) end
    frame.wraps = frame.wraps or {}
    frame.wraps[script] = frame.wraps[script] or {}
    table.insert(frame.wraps[script], 1, assert(load("local self, button, down = ...\n" .. preBody, "=snippet", "t",
        { SecureCmdOptionParse = SecureCmdOptionParse })))
end
-- A snippet sets attributes of its own frame in combat too.
local function handle(frame)
    return { GetAttribute = function(_, k) return frame.attributes[k] end,
        SetAttribute = function(_, k, v) frame.attributes[k] = v end }
end
-- What a secure button does on a click: its OnClick wraps first, then SecureButton_GetModifiedAttribute with no
-- modifier, then the template's target-slot or target-bag step. Returns the action type and the resolved attributes
-- it would use, or nothing when a wrap stops the click.
function wow.resolve(button, mouse)
    for _, wrap in ipairs(rawget(button, "wraps") and button.wraps.OnClick or {}) do
        if wrap(handle(button), mouse, false) == false then return end
    end
    local suffix = ({ LeftButton = "1", RightButton = "2", MiddleButton = "3" })[mouse] or ""
    local function get(name)
        local a = button.attributes
        local v = a[name .. suffix]
        if v == nil then v = a["*" .. name .. suffix] end
        if v == nil then v = a[name .. "*"] end
        if v == nil then v = a["*" .. name .. "*"] end
        if v == nil then v = a[name] end
        if v == false then v = nil end
        return v
    end
    return get("type"), { item = get("item"), spell = get("spell"), macrotext = get("macrotext"),
        targetBag = get("target-bag"), targetSlot = get("target-slot") }
end
-- A click: PreClick, the template's OnClick and PostClick run on down and on up, as RegisterForClicks("AnyUp",
-- "AnyDown") makes it. The template acts on one of the two (SecureActionButton_OnClick): on up, or on down with
-- wow.keyDown (a key bound with ActionButtonUseKeyDown). action, if given, is what the game does inside that
-- OnClick, such as firing the synchronous REPLACE_ENCHANT.
function wow.click(button, mouse, action)
    for _, down in ipairs({ true, false }) do
        local pre, post = button.scripts.PreClick, button.scripts.PostClick
        if pre then pre(button, mouse, down) end
        if action and down == (wow.keyDown == true) then action() end
        if post then post(button, mouse, down) end
    end
end

-- Plates are laid out as their sources lay them out with default options, so wow.rect places what hangs on them. A
-- plate is 154 by 60, its centre opts.x, opts.y from the screen's (0, 150 by default). opts.castBar = false leaves
-- out the cast bar, as on a plate whose cast bar the addon cannot find; opts.secret gives the plate secret geometry
-- once it is built, so every frame hanging on it reads its size secret, as plates in dungeons may.
-- A Blizzard plate (Blizzard_NamePlates.xml, Blizzard_NamePlateUnitFrame.lua and Blizzard_NamePlateCastingBar.lua):
-- plate.UnitFrame over the plate; at its bottom, 12 in from each side, CastBarsContainer, 22 high: castBar (10 high,
-- hidden while no cast) over the spell's icon and name; 2 above that HealthBarsContainer and its healthBar, 20 high,
-- with the healthBar alias.
function wow.blizzardPlate(opts)
    opts = opts or {}
    local plate = new("Frame", UIParent)
    plate:SetPoint("CENTER", UIParent, "CENTER", opts.x or 0, opts.y or 150)
    plate:SetSize(154, 60)
    local unitFrame = new("Button", plate)
    unitFrame:SetAllPoints(plate)
    plate.UnitFrame = unitFrame
    local health = new("Frame", unitFrame)
    health:SetHeight(20)
    if opts.castBar == false then
        health:SetPoint("BOTTOMLEFT", unitFrame, "BOTTOMLEFT", 12, 24)
        health:SetPoint("BOTTOMRIGHT", unitFrame, "BOTTOMRIGHT", -12, 24)
    else
        local cast = new("Frame", unitFrame)
        cast:SetPoint("BOTTOMLEFT", unitFrame, "BOTTOMLEFT", 12, 0)
        cast:SetPoint("BOTTOMRIGHT", unitFrame, "BOTTOMRIGHT", -12, 0)
        cast:SetHeight(22)
        cast.castBar = new("StatusBar", cast)
        cast.castBar:SetPoint("TOPLEFT", cast, "TOPLEFT")
        cast.castBar:SetPoint("TOPRIGHT", cast, "TOPRIGHT")
        cast.castBar:SetHeight(10)
        cast.castBar:Hide()
        unitFrame.CastBarsContainer = cast
        health:SetPoint("BOTTOMLEFT", cast, "TOPLEFT", 0, 2)
        health:SetPoint("BOTTOMRIGHT", cast, "TOPRIGHT", 0, 2)
    end
    unitFrame.HealthBarsContainer = health
    health.healthBar = new("StatusBar", health)
    health.healthBar:SetAllPoints(health)
    unitFrame.healthBar = health.healthBar
    plate.secretGeometry = opts.secret
    return plate
end
-- hooksecurefunc (FrameXML): runs hook after table[name], or after the global name, with the same arguments.
function hooksecurefunc(t, name, hook)
    if type(t) == "string" then t, name, hook = _G, t, name end
    local original = assert(t[name], "hooksecurefunc: no function " .. tostring(name))
    t[name] = function(...)
        local results = table.pack(original(...))
        hook(...)
        return table.unpack(results, 1, results.n)
    end
end

-- Plater (Plater.lua) as far as it places its icons beside the health bar, with its default profile: the indicators
-- (Plater.UpdateIndicators, AddIndicator) in a line from the bar's left edge outwards, the first 2 off it and each next
-- 1 past the one before, and the raid mark (Plater.UpdatePlateRaidMarker), 22 by 22, 1 off the left edge of the unit
-- frame. Plater.SetAnchor's side 2 puts one on its parent's left, 6 on its right. A scenario sets plate.platerIcons,
-- the size of each indicator Plater shows (12 for elite, rare and faction, 10 for pet and quest), and
-- plate.platerRaidMark, whether the unit wears a raid mark, then makes the call Plater makes.
local function platerAnchor(widget, config)
    widget:ClearAllPoints()
    if config.side == 2 then
        widget:SetPoint("RIGHT", widget.parent, "LEFT", config.x, config.y)
    else
        assert(config.side == 6, "the stub's Plater anchors on side 2 or 6")
        widget:SetPoint("LEFT", widget.parent, "RIGHT", config.x, config.y)
    end
end
-- The client lets no addon measure where a region of a nameplate stands (FrameMeasurement, "Can't measure restricted
-- regions" in the owner's log for GetBottom; GetLeft and GetRight assumed the same).
local function unmeasured(region)
    for _, method in ipairs({ "GetLeft", "GetRight", "GetBottom" }) do
        region[method] = function() error(method .. "(): Can't measure restricted regions", 0) end
    end
end
local function platerAddon()
    if Plater then return end
    Plater = { db = { profile = {
        indicator_anchor = { side = 2, x = -2, y = 0 }, indicator_scale = 1,
        indicator_raidmark_anchor = { side = 2, x = -1, y = 0 }, indicator_raidmark_scale = 1,
    } } }
    function Plater.UpdateIndicators(plateFrame)
        local icons, profile = plateFrame.IconIndicators, Plater.db.profile
        for _, icon in ipairs(icons) do
            icon:Hide()
            icon:ClearAllPoints()
        end
        icons.Next = 1
        for _, size in ipairs(plateFrame.platerIcons or {}) do
            local icon = icons[icons.Next]
            if not icon then
                icon = plateFrame.unitFrame.healthBar:CreateTexture()
                unmeasured(icon)
                icons[#icons + 1] = icon
            end
            icon:Show()
            icon:SetSize(size, size)
            icon:SetScale(profile.indicator_scale)
            if icons.Next == 1 then
                platerAnchor(icon, profile.indicator_anchor)
            elseif profile.indicator_anchor.side < 4 then
                icon:SetPoint("RIGHT", icons[icons.Next - 1], "LEFT", -1, 0)
            else
                icon:SetPoint("LEFT", icons[icons.Next - 1], "RIGHT", 1, 0)
            end
            icons.Next = icons.Next + 1
        end
    end
    function Plater.UpdatePlateRaidMarker(plateFrame)
        local mark, profile = plateFrame.unitFrame.PlaterRaidTargetFrame, Plater.db.profile
        mark.RaidTargetIcon:SetShown(plateFrame.platerRaidMark == true)
        if plateFrame.platerRaidMark then
            mark:SetScale(profile.indicator_raidmark_scale)
            platerAnchor(mark, profile.indicator_raidmark_anchor)
        end
    end
end

-- A Plater plate (Plater.lua, the plate's layout): the client's unit frame hidden under Plater's own, plate.unitFrame,
-- its health bar 112 by 12 in the middle and the cast bar 10 high under it, hidden while no cast; Plater's indicators,
-- none shown yet, and its raid mark, hidden, where Plater first puts it. Plater itself is loaded with the first.
function wow.platerPlate(opts)
    opts = opts or {}
    platerAddon()
    local plate = wow.blizzardPlate({ x = opts.x, y = opts.y })
    plate.UnitFrame:Hide()
    local unitFrame = new("Button", plate)
    unitFrame:SetAllPoints(plate)
    plate.unitFrame = unitFrame
    unitFrame.healthBar = new("StatusBar", unitFrame)
    unitFrame.healthBar:SetPoint("CENTER", unitFrame, "CENTER", 0, 0)
    unitFrame.healthBar:SetSize(112, 12)
    unmeasured(unitFrame.healthBar)
    if opts.castBar ~= false then
        unitFrame.castBar = new("StatusBar", unitFrame)
        unitFrame.castBar:SetPoint("TOPLEFT", unitFrame.healthBar, "BOTTOMLEFT", 0, 0)
        unitFrame.castBar:SetPoint("TOPRIGHT", unitFrame.healthBar, "BOTTOMRIGHT", 0, 0)
        unitFrame.castBar:SetHeight(10)
        unitFrame.castBar:Hide()
        unmeasured(unitFrame.castBar)
    end
    plate.IconIndicators = { Next = 1 }
    local mark = new("Frame", unitFrame)
    mark:SetSize(22, 22)
    mark:SetPoint("RIGHT", unitFrame.healthBar, "LEFT", -15, 0)
    mark.RaidTargetIcon = mark:CreateTexture()
    mark.RaidTargetIcon:SetAllPoints()
    mark.RaidTargetIcon:Hide()
    unitFrame.PlaterRaidTargetFrame = mark
    unmeasured(mark)
    -- Exercise the restrictions independently. SetPoint checks forbidden layout inheritance in anchorable;
    -- GetFrameLevel can return a secret even when the bar's size is readable (SecretAspect.FrameLevel).
    plate.refuse = opts.refuse
    local bar = unitFrame.healthBar
    if opts.refuse == "SetPoint" then bar.layoutForbidden = true end
    if opts.refuse == "GetFrameLevel" then bar.level = wow.secret("level") end
    if opts.refuse == "GetHeight" then bar.GetHeight = function() error("geometry denied", 0) end end
    plate.secretGeometry = opts.secret
    return plate
end
-- A plate whose fields throw on access, as forbidden plates do.
function wow.forbiddenPlate()
    local plate = new("Frame", UIParent)
    plate.secretGeometry = true
    return setmetatable(plate, { __index = function(_, k)
        if k == "UnitFrame" or k == "unitFrame" then error("forbidden", 2) end
        return meta.__index(plate, k)
    end })
end

-- SetPortraitTexture (UnitDocumentation.lua): draws unit's portrait into a texture, round unless disableMasking.
function SetPortraitTexture(texture, unit, disableMasking)
    assert(texture and texture.objType == "Texture", "SetPortraitTexture: a texture")
    assert(type(unit) == "string", "SetPortraitTexture: a unit token")
    texture.texture, texture.color = "portrait:" .. unit, nil
    texture.masked = not disableMasking
end
-- A PlayerModel shows the unit it was set to (FrameAPICharacterModelBaseDocumentation.lua).
function Object:SetUnit(unit)
    assert(self.objType == "PlayerModel", "SetUnit on " .. self.objType)
    assert(type(unit) == "string", "SetUnit: a unit token")
    self.unit = unit
    return true
end

-- Blizzard frames: the anchors use the backpack and the trade window, the probe reads the target frame's portrait.
TargetFrame = new("Button", UIParent, "TargetFrame")
TargetFrame.protected = true
TargetFrame.TargetFrameContainer = new("Frame", TargetFrame)
TargetFrame.TargetFrameContainer.Portrait = TargetFrame.TargetFrameContainer:CreateTexture()
TargetFrame.TargetFrameContainer.Portrait:SetSize(58, 58)
new("Button", UIParent, "MainMenuBarBackpackButton")
new("Frame", UIParent, "TradeFrame").shown = false
new("Frame", TradeFrame, "TradeRecipientItem7")
-- Blizzard_Professions loads on demand; the stub has it loaded, hidden.
new("Frame", UIParent, "ProfessionsFrame").shown = false

-- Blizzard_Menu: MenuUtil.CreateContextMenu(owner, generator) calls generator(owner, rootDescription).
local function element(kind, text, ...)
    local e = { kind = kind, text = text, args = { ... }, initializers = {} }
    function e:AddInitializer(fn) self.initializers[#self.initializers + 1] = fn end
    return e
end
MenuUtil = {
    CreateContextMenu = function(owner, generator)
        local root = { elements = {} }
        function root:CreateButton(text, cb) local e = element("button", text, cb); self.elements[#self.elements + 1] = e; return e end
        function root:CreateRadio(text, isSelected, setSelected)
            local e = element("radio", text, isSelected, setSelected); self.elements[#self.elements + 1] = e; return e
        end
        generator(owner, root)
        for _, e in ipairs(root.elements) do
            local button = new("Button", UIParent)
            button.fontString = button:CreateFontString()
            function button:AttachTexture() return self:CreateTexture() end
            for _, init in ipairs(e.initializers) do init(button, e) end
        end
        wow.menus[#wow.menus + 1] = { owner = owner, root = root }
        return root
    end,
}

-- Settings window support ------------------------------------------------------------------------------------
-- Templates and globals the settings window uses, shaped after Blizzard_SharedXML, Blizzard_Menu,
-- Blizzard_Settings_Shared and Blizzard_Minimap in the 1.60.1 source.
for _, kind in ipairs({ "CheckButton", "ScrollFrame", "DropdownButton", "Slider", "EventFrame" }) do
    KINDS[kind] = { [kind] = true, Frame = true, Region = true }
end
KINDS.CheckButton.Button = true
tinsert = table.insert
-- The client runs Lua 5.1, whose math has atan2.
math.atan2 = math.atan2 or math.atan
Minimap = new("Frame", UIParent, "Minimap")
Minimap:SetSize(140, 140)
Minimap:SetPoint("CENTER", UIParent, "CENTER", 300, 200)
UISpecialFrames = {}
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 }
wow.uiSounds = {}
-- Screenshot() keeps the time of each call in wow.screenshots.
wow.screenshots = {}
Screenshot = function() wow.screenshots[#wow.screenshots + 1] = wow.now end
PlaySound = function(id) assert(type(id) == "number", "PlaySound: kit id"); wow.uiSounds[#wow.uiSounds + 1] = id end
for _, name in ipairs({ "GameFontRedSmall", "GameFontHighlightHuge" }) do _G[name] = { fontObject = name } end

-- StaticPopup (Blizzard_StaticPopup): a dialog by name from StaticPopupDialogs. wow.popups lists the dialogs shown;
-- wow.acceptPopup(which) presses the first button of the last one shown, as the client calls OnAccept(dialog, data).
StaticPopupDialogs = {}
wow.popups = {}
StaticPopup_Show = function(which, textArg1, textArg2, data)
    local info = StaticPopupDialogs[which]
    assert(info, "StaticPopup_Show: no dialog " .. tostring(which))
    assert(type(info.text) == "string" and type(info.button1) == "string", "a dialog needs text and button1")
    local dialog = new("Frame", UIParent)
    dialog.which, dialog.data = which, data
    wow.popups[#wow.popups + 1] = dialog
    return dialog
end
function wow.acceptPopup(which)
    for i = #wow.popups, 1, -1 do
        local dialog = wow.popups[i]
        if dialog.which == which and dialog.shown then
            dialog.shown = false
            local accept = StaticPopupDialogs[which].OnAccept
            if accept then accept(dialog, dialog.data) end
            return true
        end
    end
    return false
end

-- ColorPickerFrame (Blizzard_ColorPickerFrame/Mainline/ColorPickerFrame.lua): SetupColorPickerAndShow keeps the
-- callbacks and the previous values, then sets the wheel to the given color, which runs OnColorSelect and so swatchFunc
-- before the frame shows, as the client does. wow.pickColor(r, g, b) turns the wheel, wow.colorOkay() and
-- wow.colorCancel() press the buttons; a click elsewhere cancels in the client as well.
ColorPickerFrame = new("Frame", UIParent, "ColorPickerFrame")
ColorPickerFrame.shown = false
local wheel = { 1, 1, 1 }
local function colorSelect(r, g, b)
    wheel = { r, g, b }
    if ColorPickerFrame.swatchFunc then ColorPickerFrame.swatchFunc() end
end
function ColorPickerFrame:SetupColorPickerAndShow(info)
    for _, k in ipairs({ "r", "g", "b" }) do assert(type(info[k]) == "number", "SetupColorPickerAndShow: info." .. k) end
    self.swatchFunc, self.cancelFunc = info.swatchFunc, info.cancelFunc
    self.previousValues = { r = info.r, g = info.g, b = info.b, a = info.opacity }
    colorSelect(info.r, info.g, info.b)
    self:Show()
end
function ColorPickerFrame:GetColorRGB() return wheel[1], wheel[2], wheel[3] end
function ColorPickerFrame:GetPreviousValues()
    local p = self.previousValues
    return p.r, p.g, p.b, p.a
end
function wow.pickColor(r, g, b)
    assert(ColorPickerFrame.shown, "the color picker is not open")
    colorSelect(r, g, b)
end
function wow.colorOkay()
    assert(ColorPickerFrame.shown, "the color picker is not open")
    ColorPickerFrame.swatchFunc()
    ColorPickerFrame:Hide()
end
function wow.colorCancel()
    assert(ColorPickerFrame.shown, "the color picker is not open")
    if ColorPickerFrame.cancelFunc then ColorPickerFrame.cancelFunc(ColorPickerFrame.previousValues) end
    ColorPickerFrame:Hide()
end

-- CallbackRegistryMixin: func(owner, ...) per owner; owners are generated when nil.
local function registry(target)
    target.callbacks = {}
    local nextOwner = 0
    function target:RegisterCallback(event, func, owner)
        assert(type(event) == "string" and type(func) == "function", "RegisterCallback(event, func)")
        if owner == nil then nextOwner = nextOwner + 1; owner = nextOwner end
        self.callbacks[event] = self.callbacks[event] or {}
        self.callbacks[event][owner] = func
        return owner
    end
    function target:HasRegistrantsForEvent(event) return next(self.callbacks[event] or {}) ~= nil end
    function target:TriggerEvent(event, ...)
        for owner, func in pairs(self.callbacks[event] or {}) do
            local ok, err = pcall(func, owner, ...)
            if not ok then geterrorhandler()(err) end
        end
    end
    return target
end
EventRegistry = registry({})

local Templates = {}
function Templates.ButtonFrameTemplate(f)
    f.Inset = new("Frame", f)
    f.Inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -60)
    f.Inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    f.CloseButton = new("Button", f)
    f.CloseButton.scripts.OnClick = function() f:Hide() end
    f.TitleText = new("FontString", f)
    function f:SetTitle(t) self.TitleText.text = t end
    function f:SetPortraitToAsset(t) self.portrait = t end
end
function Templates.BasicFrameTemplateWithInset(f)
    f.TitleText = new("FontString", f)
    f.CloseButton = new("Button", f)
    f.CloseButton.scripts.OnClick = function() f:Hide() end
end
function Templates.UICheckButtonTemplate(f)
    f.Text = new("FontString", f)
    f.checked = false
    function f:SetChecked(v) self.checked = not not v end
    function f:GetChecked() return self.checked end
    -- A click flips the state before OnClick runs, as the client does.
    function f:Click() self.checked = not self.checked; if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
end
function Templates.UIPanelButtonTemplate(f)
    function f:Click() if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
end
-- ScrollFrame_OnLoad puts a MinimalScrollBar, 8 wide, right of the frame (ScrollDefine.lua: 6, 2 and 5).
function Templates.ScrollFrameTemplate(f)
    f.ScrollBar = new("EventFrame", f)
    f.ScrollBar:SetWidth(8)
    f.ScrollBar:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 2)
    f.ScrollBar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 6, 5)
    function f:SetScrollChild(c) self.child = c end
end
function Templates.MinimalSliderWithSteppersTemplate(f)
    registry(f)
    f.Slider = new("Slider", f)
    f.Labels = { new("FontString", f), new("FontString", f), new("FontString", f), new("FontString", f), new("FontString", f) }
    local slider = f.Slider
    function slider:SetMinMaxValues(lo, hi) self.min, self.max = lo, hi end
    function slider:SetValueStep(s) self.step = s end
    function slider:GetValue() return self.value end
    function slider:SetValue(v)
        v = math.max(self.min, math.min(self.max, v))
        if v == self.value then return end
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
    function f:Init(value, lo, hi, steps, formatters)
        slider:SetMinMaxValues(lo, hi)
        slider:SetValueStep((hi - lo) / steps)
        slider:SetValue(value)
        self.formatters = formatters
        local function format(v) for id, fmt in pairs(formatters or {}) do self.Labels[id].text = fmt(v) end end
        format(value)
        slider.scripts.OnValueChanged = function(_, v)
            format(v)
            self:TriggerEvent("OnValueChanged", v)
        end
    end
    function f:SetValue(v) slider:SetValue(v) end
end
MinimalSliderWithSteppersMixin = { Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 }, Event = { OnValueChanged = "OnValueChanged" } }

-- ColorSwatchTemplate (Blizzard_SharedXMLBase/ColorSwatch.xml): a white edge, a black ring and the color square, which
-- SetColorRGB tints (ColorSwatchMixin).
function Templates.ColorSwatchTemplate(f)
    f.SwatchBg, f.InnerBorder, f.Color = new("Texture", f), new("Texture", f), new("Texture", f)
    f.Color:SetColorTexture(1, 1, 1)
    function f:SetColorRGB(r, g, b) self.Color.vertex = { r, g, b } end
end

-- WowStyle1DropdownTemplate: the generator runs on GenerateMenu and on opening; the text joins the selected radios,
-- those in submenus too (MenuUtil.TraverseMenu). A description holds its entries in order: radios, dividers, titles
-- and buttons, a button with entries of its own being a submenu. radios lists every radio, submenus' included, in
-- menu order, each with the submenu it is in as group.
local function menuDescription(radios, group)
    local d = { entries = {} }
    local function add(e) d.entries[#d.entries + 1] = e; return e end
    function d:CreateRadio(text, isSelected, setSelected, data)
        assert(type(text) == "string", "radio text must be a string, got " .. type(text))
        local r = add({ kind = "radio", text = text, isSelected = isSelected, setSelected = setSelected, data = data,
            group = group })
        radios[#radios + 1] = r
        return r
    end
    function d:CreateDivider() return add({ kind = "divider" }) end
    function d:CreateTitle(text)
        assert(type(text) == "string", "title text must be a string")
        return add({ kind = "title", text = text })
    end
    function d:CreateButton(text)
        assert(type(text) == "string", "button text must be a string")
        local sub = menuDescription(radios, text)
        sub.kind, sub.text = "button", text
        return add(sub)
    end
    function d:SetScrollMode(extent) assert(type(extent) == "number"); self.scrollExtent = extent end
    return d
end
function Templates.WowStyle1DropdownTemplate(f)
    function f:SetDefaultText(t) self.defaultText = t end
    function f:SetupMenu(gen) assert(type(gen) == "function"); self.generator = gen; self:GenerateMenu() end
    function f:GenerateMenu()
        local radios = {}
        local root = menuDescription(radios)
        root.radios = radios
        self.generator(self, root)
        self.root = root
        local selected = {}
        for _, r in ipairs(radios) do if r.isSelected(r.data) then selected[#selected + 1] = r.text end end
        self.text = #selected > 0 and table.concat(selected, ", ") or self.defaultText
    end
    -- text names a radio by its text, or one in a submenu as "submenu > text".
    function f:Pick(text)
        self:GenerateMenu()
        for _, r in ipairs(self.root.radios) do
            if r.text == text or (r.group and r.group .. " > " .. r.text == text) then
                r.setSelected(r.data); self:GenerateMenu(); return
            end
        end
        error("no choice " .. text .. " in dropdown")
    end
    -- Every radio's text in menu order; one in a submenu as "submenu > text".
    function f:Choices()
        self:GenerateMenu()
        local out = {}
        for i, r in ipairs(self.root.radios) do out[i] = r.group and r.group .. " > " .. r.text or r.text end
        return out
    end
end

-- LibSharedMedia-3.0 as another addon loads it, through LibStub; Ultimate Rogue UI carries neither. The scenario that wants it
-- calls wow.sharedMedia(), which returns the library with its "None" sound, as the library registers it.
-- Register(kind, name, file), HashTable(kind) and Fetch(kind, name, noDefault) behave as in LibSharedMedia-3.0.
function wow.sharedMedia()
    local media = { sound = { None = "Interface\\Quiet.ogg" } }
    local lib = {}
    function lib:Register(kind, name, file)
        media[kind] = media[kind] or {}
        media[kind][name] = file
        return true
    end
    function lib:HashTable(kind) return media[kind] end
    function lib:Fetch(kind, name, noDefault)
        local file = media[kind] and media[kind][name]
        if file == nil and not noDefault then file = media[kind] and media[kind].None end
        return file
    end
    LibStub = function(major, silent)
        if major == "LibSharedMedia-3.0" then return lib end
        if not silent then error("Cannot find a library instance of " .. tostring(major), 2) end
    end
    return lib
end

Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        assert(frame and type(name) == "string", "RegisterCanvasLayoutCategory(frame, name)")
        local category = { frame = frame, name = name }
        function category:GetID() return self.name end
        return category, {}
    end,
    RegisterAddOnCategory = function(category)
        assert(category and category.frame, "RegisterAddOnCategory(category)")
        wow.addonCategories = wow.addonCategories or {}
        wow.addonCategories[#wow.addonCategories + 1] = category
    end,
}
AddonCompartmentFrame = new("Frame", UIParent, "AddonCompartmentFrame")
AddonCompartmentFrame.registeredAddons = {}
function AddonCompartmentFrame:RegisterAddon(d)
    assert(type(d.text) == "string" and type(d.func) == "function", "addonData needs text and func")
    table.insert(self.registeredAddons, d)
end

local createFrame = CreateFrame
CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if template and Templates[template] then Templates[template](frame) end
    return frame
end

GetBuildInfo = function() return "1.60.1", "65001", "Dec 1 2026", 16001 end
GetLocale = function() return wow.locale or "enUS" end
C_AddOns = {
    LoadAddOn = function(name)
        assert(type(name) == "string", "LoadAddOn(name)")
        return false, "MISSING"
    end,
    IsAddOnLoaded = function(name) return wow.addons ~= nil and wow.addons[name] == true end,
    GetAddOnMetadata = function(_, field) return field == "Version" and (wow.version or "@project-version@") or nil end,
}

-- Driving the stub ------------------------------------------------------------------------------------------
function wow.fire(event, ...)
    if event == "PLAYER_LOGIN" then wow.loggedIn = true end
    if event == "PLAYER_ENTERING_WORLD" then lockDeferred() end
    for _, f in ipairs(wow.all()) do
        local reg = f.events[event]
        if reg and (reg == true or reg == (...)) and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
function wow.all() return wow.everything end
-- What follows ADDON_LOADED on a login or a /reload.
function wow.login()
    wow.fire("PLAYER_LOGIN")
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
end

-- The client throws when Lua compares a secret with nil. Lua never calls a metamethod for that, so wow.load rewrites
-- each `name ~= nil` and `name == nil`, name a plain chain such as slot.left, into `wow_secretNil(name) ~= nil`. A
-- call is a primary expression, as the chain is, so precedence stays; the line numbers stay too.
function wow_secretNil(v)
    if isSecret(v) then error("attempt to compare a secret value with nil", 2) end
    return v
end
local function guardNilComparisons(text)
    local rewritten = ("\n" .. text):gsub("([^%w_%.:%)%]])([%a_][%w_%.]*)(%s*[~=]=%s*nil)%f[^%w_]", "%1wow_secretNil(%2)%3")
    return rewritten:sub(2)
end

-- Loads every file in UltimateRogueUI.toc order. edit(file, text), if given, returns the text to load in place of each file's
-- own; file is its path in UltimateRogueUI.toc with forward slashes, such as "shared/ui/themes/Minimal.lua".
function wow.load(repo, edit)
    local ns = {}
    wow.ns = ns
    for raw in io.lines(repo .. "/UltimateRogueUI.toc") do
        local line = raw:gsub("\r", "")
        if not line:match("^#") and line:match("%S") then
            local file = line:gsub("\\", "/")
            local path = repo .. "/" .. file
            local handle = assert(io.open(path))
            local text = handle:read("a")
            handle:close()
            if edit then text = edit(file, text) end
            assert(load(guardNilComparisons(text), "@" .. path))("UltimateRogueUI", ns)
        end
    end
    return ns
end

return wow
