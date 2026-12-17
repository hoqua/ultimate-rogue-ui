-- Loads RogueUI into the stub client and runs one scenario. Usage: lua smoke.lua <repo> [scenario]
-- With no scenario it prints every scenario name, one per line; run.sh runs each in its own process, so every
-- scenario starts from a fresh client and a fresh RogueUIDB.
local repo, only = arg[1], arg[2]
local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path

-- One file per feature group, in RogueUI.toc order of the features they cover.
local GROUPS = { "foundation", "resources", "settings", "weapons", "cc-stealth", "trackers" }

local wow = require("client")
local S, order = {}, {}
local h = { wow = wow, repo = repo }

function h.scenario(name, fn)
    assert(not S[name], "two scenarios named " .. name)
    S[name] = fn
    order[#order + 1] = name
end
function h.check(cond, msg) if not cond then error("FAILED: " .. msg, 2) end end
function h.throws(fn, ...) return not pcall(fn, ...) end
function h.noErrors(where)
    h.check(#wow.errors == 0, "no errors " .. where .. ": " .. table.concat(wow.errors, "; "))
end

-- Loads the addon with saved as RogueUIDB, fires ADDON_LOADED and logs in. Scenarios that need client state before
-- the addon loads (bags, a missing TargetFrame, combat or a restriction) set it on wow first.
function h.boot(saved)
    RogueUIDB = saved
    local ns = wow.load(repo)
    wow.fire("ADDON_LOADED", "RogueUI")
    wow.login()
    return ns
end
-- Like boot(nil), but register(ns) runs between loading the files and ADDON_LOADED, where a feature file would.
function h.bootWith(register)
    RogueUIDB = nil
    local ns = wow.load(repo)
    local result = register(ns)
    wow.fire("ADDON_LOADED", "RogueUI")
    wow.login()
    return ns, result
end
-- A test feature that records its lifecycle. Register it through bootWith.
function h.recorder(ns, id, defaults, options)
    local log = {}
    local f = ns.platform.Feature(id, { title = "Тест " .. id, defaults = defaults, options = options })
    function f:OnEnable(db) log[#log + 1] = "enable" end
    function f:OnDisable() log[#log + 1] = "disable" end
    function f:OnSettings(db) log[#log + 1] = "settings" end
    return log
end
-- The titled overlay Screen puts over an unlocked frame.
function h.overlayOf(frame)
    for _, child in ipairs(frame.children) do
        if child.title and child.scripts.OnDragStart then return child end
    end
end

for _, group in ipairs(GROUPS) do
    assert(loadfile(here .. "/scenarios/" .. group .. ".lua"))(h)
end

if not only then
    for _, name in ipairs(order) do io.write(name, "\n") end
    return
end
assert(S[only], "no scenario named " .. only)()
io.write("ok " .. only .. "\n")
