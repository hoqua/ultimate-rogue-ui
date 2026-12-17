-- at: features/violation/Violation.lua
-- expect: [ascii]
-- A feature titles itself and labels an option in Russian. Themes set font files such as Fonts\ARIALN.TTF, which on
-- an English client have no Cyrillic glyphs, so the text draws as boxes (seen in game: "Стелс через 35 с" on the
-- stealth guard's label). A Cyrillic comment like this one is fine; only string constants count.
local _, ns = ...

local Violation = ns.platform.Feature("violation", {
    title = "Нарушение",
    icon = { file = "Interface\\Icons\\Ability_Stealth" },
    description = "Test.",
    defaults = { enabled = true, sound = false },
    options = { { key = "sound", kind = "sound", label = "Звук, когда Sap спал" } },
})
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
