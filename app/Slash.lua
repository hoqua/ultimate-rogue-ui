-- /rui and its subcommands.
local _, ns = ...
local ui = ns.ui

local OPEN_SETTINGS = "RogueUI.OpenSettings"
-- dev/Probe.lua listens on it: ns is sealed before dev loads, so the probe cannot put itself into ns.
local PROBE = "RogueUI.Probe"
-- dev/Errors.lua listens on it the same way.
local ERRORS = "RogueUI.Errors"
-- The settings window listens on it: a screenshot of every tab.
local SHOTS = "RogueUI.Shots"

local function say(text)
    print("|cffffd100RogueUI|r " .. text)
end

local function help()
    say("commands:")
    print("  /rui or /rui config: the settings window")
    print("  /rui theme <name>: change the look; themes: " .. table.concat(ui.Theme.Names(), ", "))
    print("  /rui unlock: drag frames with the mouse")
    print("  /rui lock: lock frames")
    print("  /rui probe: probe the client now, out of combat, and early in the next fight")
    print("  /rui probe on, /rui probe off: record battlegrounds by itself, or stop")
    print("  /rui probe clear: forget the saved probe results")
    print("  /rui errors: how many RogueUI errors are saved; /rui errors clear: clear them")
    print("  /rui shots: a screenshot of every tab of the settings window")
    print("  /rui help: this list")
end

-- The window lives in features/settings and listens on EventRegistry; without it /rui lists the commands.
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
            say("RogueUI is for rogues: on this character it shows no frames to unlock")
        elseif ui.anchors.SetLocked(false) then
            say("frames unlocked: drag them with the mouse. To lock: Lock on the bar at the top, Escape or /rui lock")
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
    shots = function()
        EventRegistry:TriggerEvent(SHOTS)
    end,
}

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function(msg)
    local command, arg = strtrim(msg):lower():match("^(%S*)%s*(.-)$")
    local run = commands[command]
    if run then run(arg) else help() end
end
