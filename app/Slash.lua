-- /rui and its subcommands.
local _, ns = ...
local ui = ns.ui

local function say(text)
    print("|cffffd100RogueUI|r " .. text)
end

local commands = {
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
    probe = function(arg)
        if arg == "api" then ns.ProbeApi() else ns.Probe() end
    end,
}

local function help()
    say("команды:")
    print("  /rui theme <тема>: сменить вид, темы: " .. table.concat(ui.Theme.Names(), ", "))
    print("  /rui unlock: перетаскивать рамки мышью")
    print("  /rui lock: закрепить рамки")
    print("  /rui probe: показать, какие значения клиент скрывает")
    print("  /rui probe api: сохранить документацию клиента по аурам и диминишингу")
end

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function(msg)
    local command, arg = strtrim(msg):lower():match("^(%S*)%s*(.-)$")
    local run = commands[command]
    if run then run(arg) else help() end
end
