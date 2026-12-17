-- /rui and its subcommands.
local _, ns = ...

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function(msg)
    if strtrim(msg) == "probe" then
        ns.Probe()
        return
    end
    print("|cffffd100RogueUI|r команды: /rui probe")
end
