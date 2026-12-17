-- RogueUI: a near-empty addon. It loads, keeps its saved variables and answers /rui.
local ADDON = ...

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    RogueUIDB = RogueUIDB or {}
    print("|cffffd100RogueUI|r загружен: набери /rui")
end)

SLASH_ROGUEUI1 = "/rui"
SlashCmdList["ROGUEUI"] = function()
    print("|cffffd100RogueUI|r работает")
end
