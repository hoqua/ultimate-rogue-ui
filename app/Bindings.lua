-- The words Options > Key Bindings > AddOns shows for the keys in Bindings.xml. The client names a binding by the
-- global BINDING_NAME_ and its command, and a click's command holds a space and a colon, so only _G can write it.
local names = {
    ["CLICK RogueUIWeaponsCoat:LeftButton"] = "Coat weapons",
    ["CLICK RogueUILockpick:LeftButton"] = "Pick the next locked box",
    ["CLICK RogueUILockpickDelete:LeftButton"] = "Delete queued boxes",
}
_G.BINDING_HEADER_ROGUEUI = "RogueUI"
for command, name in pairs(names) do _G["BINDING_NAME_" .. command] = name end
