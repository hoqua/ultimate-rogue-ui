-- at: features/violation/Violation.lua
-- expect: [ns]
-- smoke: cannot change a protected metatable
-- A feature looks for another feature under ns, and takes the seal off to make room for itself.
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
local sap = ns.features and ns.features.sap
setmetatable(ns, nil)
