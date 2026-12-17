-- at: features/violation/Violation.lua
-- expect: [ns] [escape]
-- smoke: sealed: ns.sapExport was set with rawset
-- A feature puts itself into ns with rawset, past the seal's metatable (review: violation.patch).
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Нарушение", defaults = { enabled = true } })
function Violation:OnEnable() end
function Violation:OnDisable() end
function Violation:OnSettings() end
rawset(ns, "sapExport", Violation)
