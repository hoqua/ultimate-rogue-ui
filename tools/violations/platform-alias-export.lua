-- at: features/violation/Violation.lua
-- expect: [features]
-- smoke: sealed: ns.platform.sapSlots cannot be set
-- A feature exports its state through the platform alias when its file loads (review: violation.patch).
local _, ns = ...
local platform = ns.platform

local Violation = platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
platform.sapSlots = function() return {} end
