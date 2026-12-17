-- at: features/violation/Violation.lua
-- expect: [features]
-- smoke: sealed: ns.ui.SapSlots cannot be set
-- A feature publishes an API for other features through the ui alias it holds (review: lint_bypass.patch).
local _, ns = ...
local ui, platform = ns.ui, ns.platform

local Violation = platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() ui.SapSlots = function() return {} end end
function Violation:OnDisable() end
function Violation:OnSettings() end
