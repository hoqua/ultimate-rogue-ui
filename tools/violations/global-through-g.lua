-- at: features/violation/Violation.lua
-- expect: [escape]
-- A feature exports itself as a global through _G, which the SETTABUP scan of [globals] does not see
-- (review: violation-global.patch).
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
_G.UltimateRogueUISapExport = Violation
