-- /uri and its subcommands.
local _, ns = ...
local ui = ns.ui

local OPEN_SETTINGS = "UltimateRogueUI.OpenSettings"
-- dev/Probe.lua listens on it: ns is sealed before dev loads, so the probe cannot put itself into ns.
local PROBE = "UltimateRogueUI.Probe"
-- dev/Errors.lua listens on it the same way.
local ERRORS = "UltimateRogueUI.Errors"
-- dev/Report.lua listens on it, and the settings window sends it too.
local REPORT = "UltimateRogueUI.Report"
-- The settings window listens on it: a screenshot of every tab.
local SHOTS = "UltimateRogueUI.Shots"

local function say(text)
    print("|cffffd100Ultimate Rogue UI|r " .. text)
end

local function help()
    say("commands:")
    print("  /uri or /uri config: the settings window")
    print("  /uri theme <name>: change the look; themes: " .. table.concat(ui.Theme.Names(), ", "))
    print("  /uri unlock: drag frames with the mouse")
    print("  /uri lock: lock frames")
    print("  /uri probe: probe the client now, out of combat, and early in the next fight")
    print("  /uri probe on, /uri probe off: record battlegrounds by itself, or stop")
    print("  /uri probe clear: forget the saved probe results")
    print("  /uri errors: how many Ultimate Rogue UI errors are saved; /uri errors clear: clear them")
    print("  /uri report: report a bug or suggest a change on GitHub")
    print("  /uri shots: a screenshot of every tab of the settings window")
    print("  /uri help: this list")
end

-- The window lives in features/settings and listens on EventRegistry; without it /uri lists the commands.
local function settings()
    if EventRegistry:HasRegistrantsForEvent(OPEN_SETTINGS) then
        EventRegistry:TriggerEvent(OPEN_SETTINGS)
    else
        help()
    end
end

local commands = {
    [""] = settings,
    config = settings,
    help = help,
    theme = function(name)
        if ui.Theme.Set(name) then
            say("theme: " .. name)
        else
            say("no theme \"" .. name .. "\". Themes: " .. table.concat(ui.Theme.Names(), ", "))
        end
    end,
    unlock = function()
        if not ns.platform.Running() then
            say("Ultimate Rogue UI is for rogues: on this character it shows no frames to unlock")
        elseif ui.anchors.SetLocked(false) then
            say("frames unlocked: drag them with the mouse. To lock: Lock on the bar at the top, Escape or /uri lock")
        else
            say("in combat frames do not move: unlock after combat")
        end
    end,
    lock = function()
        ui.anchors.SetLocked(true)
        say("frames locked")
    end,
    probe = function(arg)
        EventRegistry:TriggerEvent(PROBE, arg)
    end,
    errors = function(arg)
        EventRegistry:TriggerEvent(ERRORS, arg)
    end,
    report = function()
        EventRegistry:TriggerEvent(REPORT)
    end,
    shots = function()
        EventRegistry:TriggerEvent(SHOTS)
    end,
}

SLASH_ULTIMATEROGUEUI1 = "/uri"
-- The command of the addon's first name, RogueUI.
SLASH_ULTIMATEROGUEUI2 = "/rui"
SlashCmdList["ULTIMATEROGUEUI"] = function(msg)
    local command, arg = strtrim(msg):lower():match("^(%S*)%s*(.-)$")
    local run = commands[command]
    if run then run(arg) else help() end
end
