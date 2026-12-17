-- /rui and its subcommands.
local _, ns = ...
local ui = ns.ui

local OPEN_SETTINGS = "RogueUI.OpenSettings"
-- dev/Probe.lua listens on it: ns is sealed before dev loads, so the probe cannot put itself into ns.
local PROBE = "RogueUI.Probe"
-- dev/Errors.lua listens on it the same way.
local ERRORS = "RogueUI.Errors"

local function say(text)
    print("|cffffd100RogueUI|r " .. text)
end

local function help()
    say("команды:")
    print("  /rui или /rui config: окно настроек")
    print("  /rui theme <тема>: сменить вид, темы: " .. table.concat(ui.Theme.Names(), ", "))
    print("  /rui unlock: перетаскивать рамки мышью")
    print("  /rui lock: закрепить рамки")
    print("  /rui probe: проверить клиент вне боя и сразу в следующем бою")
    print("  /rui errors: сколько ошибок RogueUI записано, /rui errors clear: очистить")
    print("  /rui help: этот список")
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
            say("тема: " .. name)
        else
            say("нет темы «" .. name .. "». Есть: " .. table.concat(ui.Theme.Names(), ", "))
        end
    end,
    unlock = function()
        ui.anchors.SetLocked(false)
        say("рамки можно перетаскивать мышью. Закрепить: /rui lock")
    end,
    lock = function()
        ui.anchors.SetLocked(true)
        say("рамки закреплены")
    end,
    probe = function()
        EventRegistry:TriggerEvent(PROBE)
    end,
    errors = function(arg)
        EventRegistry:TriggerEvent(ERRORS, arg)
    end,
}

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function(msg)
    local command, arg = strtrim(msg):lower():match("^(%S*)%s*(.-)$")
    local run = commands[command]
    if run then run(arg) else help() end
end
