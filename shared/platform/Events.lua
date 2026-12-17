-- Event subscriptions: one frame per Listen call, so Stop ends exactly that subscription.
local _, ns = ...
ns.platform = ns.platform or {}

local Events = {}
ns.platform.Events = Events

-- handlers maps an event name to a function that gets the event's arguments.
-- With unit, UNIT_ events fire only for that unit; other events are not unit events and are not filtered.
function Events.Listen(handlers, unit)
    local frame = CreateFrame("Frame")
    for event in pairs(handlers) do
        if unit and event:sub(1, 5) == "UNIT_" then
            frame:RegisterUnitEvent(event, unit)
        else
            frame:RegisterEvent(event)
        end
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        handlers[event](...)
    end)
    return {
        Stop = function()
            frame:UnregisterAllEvents()
            frame:SetScript("OnEvent", nil)
        end,
    }
end
