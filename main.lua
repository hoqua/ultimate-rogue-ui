-- RogueUI: loads, keeps its saved variables and answers /rui.
local ADDON, ns = ...

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    RogueUIDB = RogueUIDB or {}
    print("|cffffd100RogueUI|r загружен: набери /rui")
end)

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function(msg)
    if strtrim(msg) == "probe" then
        ns.Probe()
        return
    end
    print("|cffffd100RogueUI|r команды: /rui probe")
end
