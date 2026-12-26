-- Loads Ultimate Rogue UI into the stub client and runs one scenario. Usage: lua smoke.lua <repo> [scenario]
-- With no scenario it prints every scenario name, one per line; run.sh runs each in its own process, so every
-- scenario starts from a fresh client and a fresh UltimateRogueUIDB.
local repo, only = arg[1], arg[2]
local here = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path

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

-- Loads the addon with saved as UltimateRogueUIDB, fires ADDON_LOADED and logs in. Scenarios that need client state before
-- the addon loads (bags, a missing TargetFrame, combat or a restriction) set it on wow first.
function h.boot(saved)
    UltimateRogueUIDB = saved
    local ns = wow.load(repo)
    h.ns = ns
    wow.fire("ADDON_LOADED", "UltimateRogueUI")
    wow.login()
    return ns
end
-- Like boot(nil), but register(ns) runs between loading the files and ADDON_LOADED, where a feature file would.
function h.bootWith(register)
    UltimateRogueUIDB = nil
    local ns = wow.load(repo)
    h.ns = ns
    local result = register(ns)
    wow.fire("ADDON_LOADED", "UltimateRogueUI")
    wow.login()
    return ns, result
end
-- A test feature that records its lifecycle. Register it through bootWith. protected, true, declares it protected.
function h.recorder(ns, id, defaults, options, protected)
    local log = {}
    local f = ns.platform.Feature(id, { title = "Test " .. id, icon = { file = "Interface\\Icons\\Ability_Stealth" },
        description = "Test.", defaults = defaults, options = options, protected = protected })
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
-- The defaults the checks hold the features to, in one place: the width of the resources and of the timers, the
-- health and energy bars' heights, a combo point's side, and the x of the centre of the combo points on their own,
-- 96 pixels left of the column.
h.defaults = { width = 160, healthHeight = 22, height = 22, comboSize = 22, soloX = -(160 + 96) }
-- The column under the character (anchors.Column): its frame on the screen, which shows no mover.
function h.column() return (h.ns.ui.anchors.Column.Frames()) end
-- The box of a slot of the column, which carries the slot's mover.
function h.box(slot) return select(2, h.ns.ui.anchors.Column.Frames())[slot] end
-- The frame a feature put on the screen under title, found by the title on its overlay, so the feature's other
-- frames and other features' frames of the same kind do not get in the way.
function h.screenFrame(title)
    local found
    for _, f in ipairs(wow.all()) do
        local overlay = h.overlayOf(f)
        if overlay and overlay.title.text == title then
            h.check(not found, "one frame on the screen titled " .. title)
            found = f
        end
    end
    return found
end

-- Every file in scenarios/, in name order, so a new file runs without being listed anywhere. run.sh lists them once
-- in SMOKE_FILES, one per line, which spares each scenario process a shell; without it the files are listed here.
local function scenarioFiles()
    local files = {}
    local listed = os.getenv("SMOKE_FILES")
    if listed then
        for file in listed:gmatch("[^\n]+") do files[#files + 1] = file end
    else
        local dir = here .. "/scenarios"
        local list = assert(io.popen("ls '" .. dir:gsub("'", "'\\''") .. "'"))
        for name in list:lines() do
            if name:match("%.lua$") then files[#files + 1] = dir .. "/" .. name end
        end
        assert(list:close(), "cannot list " .. dir)
    end
    table.sort(files)
    return files
end
for _, file in ipairs(scenarioFiles()) do
    assert(loadfile(file))(h)
end

if not only then
    for _, name in ipairs(order) do io.write(name, "\n") end
    return
end
assert(S[only], "no scenario named " .. only)()
-- A write the seal refused inside a handler goes to the error handler, not to the scenario: it fails the scenario here.
for _, err in ipairs(wow.errors) do
    h.check(not err:find("sealed: ", 1, true), "the seal refused a write: " .. err)
end
io.write("ok " .. only .. "\n")
