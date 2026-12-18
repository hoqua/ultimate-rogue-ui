-- Blizzard theme: the client's bar texture, power colors, wood borders, cooldown swipes and number fonts; the
-- player frame's energy fill and the client's own rogue combo point art.
local _, ns = ...

local Theme = ns.ui.Theme

local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
-- The wood edge of the client's achievement frame (BACKDROP_ACHIEVEMENTS_0_64), shrunk to the widget.
local BORDER = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder"
-- The player frame's energy fill, by the name Blizzard_UnitFrame builds from PowerBarColor.ENERGY.
local ENERGY_FILL = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Energy"
local ENERGY, COMBO = PowerBarColor.ENERGY, PowerBarColor.COMBO_POINTS
-- One color per kind in Theme.lua: energy and combo are the client's own power colors.
local COLORS = {
    health = { 0.12, 0.85, 0.24 },
    energy = { ENERGY.r, ENERGY.g, ENERGY.b },
    combo = { COMBO.r, COMBO.g, COMBO.b },
    duration = { 1, 0.82, 0 },
}
local TONES = {
    normal = { 1, 1, 1 },
    good = { 0.1, 1, 0.1 },
    warn = { 1, 0.82, 0 },
    bad = { 1, 0.1, 0.1 },
}

-- Timer kinds by what the timer watches: buffs on you, your debuffs on the target, Sap. Each timer can still get its own color.
-- Ghostly Strike is green: it times the permit to Ambush or Garrote out of Stealth, not a buff to keep up.
local BUFF, DEBUFF = { 1, 0.62, 0.12 }, { 0.85, 0.15, 0.15 }
local TIMERS = {
    sliceAndDice = BUFF,
    adrenalineRush = BUFF,
    bladeFlurry = BUFF,
    ghostlyStrike = { 0.3, 0.8, 0.25 },
    rupture = DEBUFF,
    garrote = DEBUFF,
    exposeArmor = DEBUFF,
    deathMark = DEBUFF,
    sap = { 0.35, 0.6, 1 },
}
for kind, color in pairs(TIMERS) do COLORS[kind] = color end

-- The wood keeps its own color.
local EDGE = { 1, 1, 1, 1 }

local function woodBorder(frame, outset, edgeSize)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", -outset, outset)
    frame:SetPoint("BOTTOMRIGHT", outset, -outset)
    Theme.Backdrop(frame, { edgeFile = BORDER, edgeSize = edgeSize, tileEdge = true })
    frame:SetBackdropBorderColor(unpack(EDGE))
end

-- Other themes set fonts and colors outright; a font object alone would keep their color.
local function font(text, object)
    text:SetFontObject(object)
    text:SetTextColor(1, 1, 1)
end

local function inset(region, parent, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -px, px)
end

-- The slash of a crossed indicator, corner to corner px inside the icon, top left to bottom right as on a "no" sign,
-- with its edge under it; width is its thickness as a share of the side.
local function slash(indicator, px, width, color, edgeColor)
    for _, line in ipairs({ indicator.slash, indicator.slashEdge }) do
        line:SetStartPoint("TOPLEFT", indicator, px, -px)
        line:SetEndPoint("BOTTOMRIGHT", indicator, -px, px)
    end
    indicator.slash:SetColorTexture(color[1], color[2], color[3], color[4])
    indicator.slashEdge:SetColorTexture(edgeColor[1], edgeColor[2], edgeColor[3], edgeColor[4])
    indicator.slashWidth = width
end

local function iconButton(button, big)
    inset(button.icon, button, 0)
    button.icon:SetTexCoord(0, 1, 0, 1)
    button.cooldown:SetAllPoints(button)
    button.cooldown:SetDrawSwipe(true)
    button.cooldown:SetDrawEdge(true)
    button.cooldown:SetHideCountdownNumbers(true)
    woodBorder(button.border, 3, 12)
    font(button.count, big and "NumberFontNormalLarge" or "NumberFontNormal")
    button.count:ClearAllPoints()
    button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
end

-- A timer row as the client's own tracked-buff bar (CooldownViewerBuffBarItemTemplate in Blizzard_CooldownViewer),
-- fitted to the row: the icon in its frame, the bar art with its shadowed backdrop, small number fonts.
local function timerBar(row)
    local h = row.size
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.icon:SetSize(h, h)
    row.icon:SetTexCoord(0, 1, 0, 1)
    ns.ui.Theme.Extra(row, "iconFrame", function()
        local frame = row:CreateTexture(nil, "OVERLAY")
        frame:SetAtlas("UI-HUD-CoolDownManager-IconOverlay")
        frame:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -4, 4)
        frame:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 4, -4)
        return frame
    end)
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 3, -3)
    row.bar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -3, -3)
    row.bar:SetHeight(h - 6)
    row.bar:SetStatusBarTexture("UI-HUD-CoolDownManager-Bar")
    row.bar:SetStatusBarColor(unpack(row.color or COLORS[row.kind]))
    row.back:ClearAllPoints()
    row.back:SetPoint("TOPLEFT", row.bar, "TOPLEFT", -2, 2)
    row.back:SetPoint("BOTTOMRIGHT", row.bar, "BOTTOMRIGHT", 3, -6)
    row.back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
    font(row.name, "NumberFontNormalSmall")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.bar, "LEFT", 5, 0)
    row.name:SetPoint("RIGHT", row.bar, "RIGHT", -38, 0)
    font(row.time, "NumberFontNormalSmall")
    row.time:ClearAllPoints()
    row.time:SetPoint("RIGHT", row.bar, "RIGHT", -5, 0)
end

-- Combo point effects -------------------------------------------------------------------------------------------
-- The animations of Blizzard_UnitFrame/Mainline/RogueComboPoint.xml, over the gem: unchargedEmptyToUnchargedFull when
-- a point comes, unchargedFullToUnchargedEmpty when one goes. Pip -> its art, so the effects find it.
local arts = setmetatable({}, { __mode = "k" })
-- The slash flipbook is 43 pixels on a 20 pixel point.
local SLASH = 43 / 20

local function fade(group, target, from, to, seconds, delay)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetTarget(target)
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetDuration(seconds)
    alpha:SetStartDelay(delay or 0)
    return alpha
end

local function artTexture(art, layer, atlas)
    local texture = art:CreateTexture(nil, layer)
    texture:SetAtlas(atlas)
    texture:SetPoint("CENTER")
    texture:SetAlpha(0)
    return texture
end

local function rogueArt(pip)
    local art = CreateFrame("Frame", nil, pip)
    art:SetAllPoints()
    art:SetFrameLevel(pip.bar:GetFrameLevel() + 2)
    art.glow = artTexture(art, "ARTWORK", "uf-roguecp-bg")
    art.glow:SetAllPoints()
    art.glow:SetBlendMode("ADD")
    art.fx = artTexture(art, "ARTWORK", "uf-roguecp-fx-red")
    art.fx:SetAllPoints()
    art.frameGlow = artTexture(art, "OVERLAY", "uf-roguecp-frame-glow")
    art.frameGlow:SetAllPoints()
    art.slash = artTexture(art, "OVERLAY", "uf-roguecp-slash-red")
    art.gain = art:CreateAnimationGroup()
    art.gain:SetToFinalAlpha(true)
    fade(art.gain, art.slash, 0, 1, 0)
    local flip = art.gain:CreateAnimation("FlipBook")
    flip:SetTarget(art.slash)
    flip:SetDuration(0.57)
    flip:SetFlipBookRows(3)
    flip:SetFlipBookColumns(6)
    flip:SetFlipBookFrames(17)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)
    fade(art.gain, art.slash, 1, 0, 0.05, 0.57)
    fade(art.gain, art.glow, 0, 0.9, 0.17)
    fade(art.gain, art.glow, 0.9, 0, 0.4, 0.17)
    art.spend = art:CreateAnimationGroup()
    art.spend:SetToFinalAlpha(true)
    fade(art.spend, art.frameGlow, 1, 0, 0.5)
    fade(art.spend, art.fx, 1, 0, 0.4)
    return art
end

local function rogueGain(pips, pip)
    local art = arts[pip]
    if not (art and art:IsShown()) then return end
    -- The slash outgrows the point by the client's own ratio, from the side the row laid out: a pip on a nameplate may
    -- not tell its size.
    art.slash:SetSize(pips.side * SLASH, pips.side * SLASH)
    art.spend:Stop()
    art.gain:Restart()
end

local function rogueSpend(pips, pip)
    local art = arts[pip]
    if not (art and art:IsShown()) then return end
    art.gain:Stop()
    art.spend:Restart()
end

-- Movers -----------------------------------------------------------------------------------------------------
-- Edit Mode's own selection: its highlight nine-slice at rest, the selected one under the mouse. The layout is
-- EditModeSystemTemplates.lua's, a local there. The pieces stand 8 pixels outside the frame; the tab sits on the
-- top edge, so it stays as close to the frame as in the other themes.
local EDIT_MODE = {
    TopRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
    TopLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
    BottomLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
    BottomRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
    TopEdge = { atlas = "_%s-NineSlice-EdgeTop" },
    BottomEdge = { atlas = "_%s-NineSlice-EdgeBottom" },
    LeftEdge = { atlas = "!%s-NineSlice-EdgeLeft" },
    RightEdge = { atlas = "!%s-NineSlice-EdgeRight" },
    Center = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}
local CLEAR = { shade = { 0, 0, 0, 0 } }

-- Its own frame: the backdrop on the border uses the same piece names.
local function editModeBox(mover, kit)
    local box = CreateFrame("Frame", nil, mover)
    box:SetAllPoints()
    box:SetFrameLevel(mover:GetFrameLevel() + 1)
    NineSliceUtil.ApplyLayout(box, EDIT_MODE, kit)
    return box
end

local function mover(m)
    Theme.Backdrop(m.border, nil)
    m.idle, m.lit, m.lift = CLEAR, CLEAR, 2
    Theme.Extra(m, "editModeHighlight", function() return editModeBox(m, "editmode-actionbar-highlight") end)
    m.glow = Theme.Extra(m, "editModeSelected", function() return editModeBox(m, "editmode-actionbar-selected") end)
    m.title:SetFontObject("GameFontNormal")
    m.title:SetTextColor(1, 0.82, 0)
    m.tab:SetColorTexture(0, 0, 0, 0.6)
end

ns.ui.Theme.Register("blizzard", {
    colors = COLORS,
    tones = TONES,
    Mover = mover,

    Bar = function(bar)
        inset(bar.status, bar, 3)
        -- The energy fill is drawn in its color already; other kinds tint the plain bar texture.
        if bar.kind == "energy" then
            bar.status:SetStatusBarTexture(ENERGY_FILL)
            bar.status:SetStatusBarColor(1, 1, 1)
        else
            bar.status:SetStatusBarTexture(BAR)
            bar.status:SetStatusBarColor(unpack(COLORS[bar.kind]))
        end
        bar.background:SetColorTexture(0, 0, 0, 0.55)
        woodBorder(bar.border, 0, 12)
        if bar.text then font(bar.text, "TextStatusBarText") end
        for _, mark in ipairs(bar.marks) do
            mark:SetColorTexture(1, 1, 1, 0.9)
            mark:SetSize(1, 4)
        end
        bar.glint = { 1, 1, 1, 0.35, width = 36, seconds = 1.4, pause = 2.2 }
    end,

    -- The client's rogue combo points: a dark socket, a red gem that pours in from the bottom, and the client's slash
    -- and glow when a point comes, its sparks and frame glow when one goes.
    Pips = function(pips)
        pips.spacing, pips.shape, pips.inset, pips.flow, pips.cascade = 4, "round", 0.1, true, 0.08
        pips.gain, pips.spend = rogueGain, rogueSpend
        -- The red-orange of the gem's own light, for the widget's effects and the full glow.
        pips.tint = { 1, 0.4, 0.15 }
        for i, pip in ipairs(pips.pips) do
            pip.background:SetAtlas("uf-roguecp-bg-dis")
            pip.bar:SetStatusBarTexture("uf-roguecp-icon-red")
            pip.bar:SetStatusBarColor(unpack(COLORS.combo))
            pip.border:ClearAllPoints()
            pip.border:SetAllPoints(pip)
            Theme.Backdrop(pip.border, nil)
            pip.border:SetBackdropBorderColor(0, 0, 0, 0)
            arts[pip] = Theme.Extra(pips, "rogue" .. i, function() return rogueArt(pip) end)
        end
    end,

    AuraIcon = function(icon)
        local big = icon.size == "big"
        for _, button in ipairs(icon.buttons) do
            iconButton(button, big)
            font(button.text, big and "GameFontHighlight" or "GameFontHighlightSmall")
            button.text:ClearAllPoints()
            button.text:SetPoint("TOP", button, "BOTTOM", 0, -8)
            button.bar:ClearAllPoints()
            button.bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -3)
            button.bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -3)
            button.bar:SetHeight(big and 5 or 4)
            button.bar:SetStatusBarTexture(BAR)
            button.bar:SetStatusBarColor(unpack(COLORS.duration))
            button.barBackground:SetColorTexture(0, 0, 0, 0.6)
        end
    end,

    Label = function(label)
        font(label.text, label.size == "big" and "GameFontNormalLarge" or "GameFontHighlight")
    end,

    Indicator = function(indicator)
        inset(indicator.icon, indicator, 0)
        indicator.icon:SetTexCoord(0, 1, 0, 1)
        woodBorder(indicator.border, 3, 12)
        slash(indicator, 1, 0.14, { 0.95, 0.08, 0.05, 1 }, { 0, 0, 0, 0.85 })
    end,

    ActionButton = function(button)
        iconButton(button, false)
        button.highlight:SetAllPoints()
        button.highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        button.highlight:SetBlendMode("ADD")
    end,

    TimerBar = timerBar,
})
