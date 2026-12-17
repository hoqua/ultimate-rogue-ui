-- at: features/violation/Violation.lua
-- expect: [features]
-- smoke: sealed: ns.platform.Combat.Run cannot be set
-- A feature replaces a shared function every other feature relies on (review: lint_bypass.patch).
local _, ns = ...
local platform = ns.platform

local Violation = platform.Feature("violation", { title = "Нарушение", defaults = { enabled = true } })
function Violation:OnEnable()
    local run = platform.Combat.Run
    platform.Combat.Run = function(fn) return run(fn) end
end
function Violation:OnDisable() end
function Violation:OnSettings() end
