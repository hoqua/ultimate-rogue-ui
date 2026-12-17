-- at: features/violation/Violation.lua
-- expect: [globals]
-- A feature exports itself as a plain global, the case the [globals] scan of SETTABUP has always caught.
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Violation", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
RogueUISapExport = Violation
