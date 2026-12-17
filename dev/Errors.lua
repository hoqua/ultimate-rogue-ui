-- Keeps RogueUI's own Lua errors and blocked actions in RogueUIDB.errors, so they can be read from the saved variables
-- file after a /reload or a logout, without anyone copying them from the screen. The client's handler still runs.
-- /rui errors prints how many there are; /rui errors clear empties the list.
local _, ns = ...

local Gate = ns.platform.Gate

local LIMIT = 50
local STACK_LINES = 12

local function say(text)
    print("|cffffd100RogueUI|r " .. text)
end

local function list()
    RogueUIDB.errors = RogueUIDB.errors or {}
    return RogueUIDB.errors
end

-- What the client was doing, from calls that never throw and never return secrets.
local function state()
    local secret = C_Secrets and C_Secrets.ShouldAurasBeSecret
    local ok, aurasSecret = pcall(function() return secret and secret() or false end)
    return ("combat=%s auraSecret=%s protected=%s auraFrames=%s"):format(
        tostring(InCombatLockdown()), ok and tostring(aurasSecret == true) or "unknown",
        tostring(Gate.Allows("protected")), tostring(Gate.Allows("auraFrames")))
end

-- The stack without this file's own frames, which sit on top of every error the handler sees: with them every other
-- addon's error would look like RogueUI's.
local function shorten(stack)
    local lines = {}
    for line in tostring(stack or ""):gmatch("[^\n]+") do
        if not line:find("dev[/\\]Errors%.lua") then
            lines[#lines + 1] = line
            if #lines == STACK_LINES then break end
        end
    end
    return table.concat(lines, "\n")
end

-- The same message counts up in place; a new one goes last and the oldest goes once there are LIMIT.
local function record(message, stack)
    local errors = list()
    local now = time()
    for _, entry in ipairs(errors) do
        if entry.message == message then
            entry.count = entry.count + 1
            entry.last = now
            entry.state = state()
            return
        end
    end
    errors[#errors + 1] = { message = message, stack = stack, count = 1, first = now, last = now,
        state = state() }
    while #errors > LIMIT do table.remove(errors, 1) end
end

local function ours(text)
    return type(text) == "string" and text:find("RogueUI", 1, true) ~= nil
end

local previous = geterrorhandler()
seterrorhandler(function(err, ...)
    -- A failure here must never hide the error from the client's own handler.
    pcall(function()
        local message = type(err) == "string" and err or "non-string error"
        local stack = shorten(debugstack and debugstack(2) or "")
        if ours(message) or ours(stack) then record(message, stack) end
    end)
    return previous(err, ...)
end)

-- A protected call the client refused because RogueUI tainted it.
local blocked = CreateFrame("Frame")
blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
blocked:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blocked:SetScript("OnEvent", function(_, event, addon, action)
    if addon == "RogueUI" then
        record(event .. ": " .. tostring(action), shorten(debugstack and debugstack(2) or ""))
    end
end)

EventRegistry:RegisterCallback("RogueUI.Errors", function(_, arg)
    if arg == "clear" then
        RogueUIDB.errors = {}
        say("ошибки очищены")
        return
    end
    local errors = list()
    if #errors == 0 then
        say("ошибок нет")
        return
    end
    say(#errors .. " разных ошибок. Сделай /reload, и они сохранятся в файл. Последняя:")
    print("  " .. errors[#errors].message)
end)
