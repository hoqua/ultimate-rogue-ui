-- at: features/violation/Violation.lua
-- expect: [globals]
-- A feature exports itself as a plain global, the case the [globals] scan of SETTABUP has always caught.
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
UltimateRogueUISapExport = Violation
