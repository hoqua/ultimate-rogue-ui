-- Tells a secret value from a plain one. Code that may receive either branches on Is before it compares, counts or prints.
-- Whether auras can be read at all is the gate's need "auraRead".
local _, ns = ...
ns.platform = ns.platform or {}

local Secret = {}
ns.platform.Secret = Secret

-- A value the client refuses to inspect counts as secret too.
function Secret.Is(value)
    if not issecretvalue then return false end
    local ok, secret = pcall(issecretvalue, value)
    return not ok or secret
end
