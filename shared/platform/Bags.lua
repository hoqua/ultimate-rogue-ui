-- What the player carries: one BAG_UPDATE_DELAYED listener for every feature that watches the bags.
local _, ns = ...
ns.platform = ns.platform or {}

local Bags = {}
ns.platform.Bags = Bags

local listeners = {}

ns.platform.Events.Listen({
    BAG_UPDATE_DELAYED = function()
        for _, fn in pairs(listeners) do fn() end
    end,
})

-- Every filled slot of the backpack and the bags, as { bag, slot, itemID, link }.
function Bags.Items()
    local items = {}
    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                items[#items + 1] = { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink }
            end
        end
    end
    return items
end

-- fn() runs after the bags change, once per burst of changes. Stop ends this subscription only.
function Bags.OnChange(fn)
    local key = {}
    listeners[key] = fn
    return {
        Stop = function() listeners[key] = nil end,
    }
end
