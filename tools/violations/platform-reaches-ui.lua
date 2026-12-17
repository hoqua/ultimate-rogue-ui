-- at: shared/platform/Violation.lua
-- expect: [ns]
-- shared/platform reaches up into shared/ui through an alias of ns (review: violation.patch).
local _, ns = ...
local Secret = ns.platform.Secret

local up = ns
function Secret.CurrentTheme() return up.ui.Theme.Current() end
