-- at: features/violation/Violation.lua
-- expect: [features]
-- smoke: sealed: ns.platform.Gate.When cannot be set
-- A feature replaces a shared function every other feature relies on (review: lint_bypass.patch).
local _, ns = ...
local platform = ns.platform

local Violation = platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable()
    local when = platform.Gate.When
    platform.Gate.When = function(need, fn) return when(need, fn) end
end
function Violation:OnDisable() end
function Violation:OnSettings() end
