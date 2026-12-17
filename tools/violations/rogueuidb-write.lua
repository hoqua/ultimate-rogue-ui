-- at: features/violation/Violation.lua
-- expect: [RogueUIDB]
-- A feature writes parts of RogueUIDB that are not its db: the frame lock and the probe results (both reviews).
local _, ns = ...

local Violation = ns.platform.Feature("violation", { title = "Violation", icon = { file = "Interface\\Icons\\Ability_Stealth" }, description = "Test.", defaults = { enabled = true } })
function Violation:OnEnable()
    RogueUIDB.locked = false
    RogueUIDB.probe = RogueUIDB.probe
end
function Violation:OnDisable() end
function Violation:OnSettings() end
