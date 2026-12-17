-- at: features/violation/Violation.lua
-- expect: [features]
-- smoke: sealed: ns.platform.Store.Set is for the shared layers only
-- A feature calls Store, which only app, the registry, the theme and the anchors use (review: lint_bypass.patch).
local _, ns = ...
local platform = ns.platform

local Violation = platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable() platform.Store.Set("locked", platform.Store.Get("locked")) end
function Violation:OnDisable() end
function Violation:OnSettings() end
