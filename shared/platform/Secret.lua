-- Tells a secret value from a plain one. Code that may receive either branches on Is before it compares, counts or prints.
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

-- Lua may read auras only out of combat and outside encounters and PvP matches, where the client hides them too.
-- Reading them anyway throws and taints the addon, so every aura read checks this first.
function Secret.AurasReadable()
    return not InCombatLockdown() and not C_Secrets.ShouldAurasBeSecret()
end
