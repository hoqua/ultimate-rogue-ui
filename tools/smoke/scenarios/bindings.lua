-- Scenarios for Bindings.xml and app/Bindings.lua: Options > Key Bindings > AddOns shows words for every Ultimate Rogue UI key,
-- and each key presses a button that exists.
local h = ...
local scenario, check, noErrors, boot = h.scenario, h.check, h.noErrors, h.boot

scenario("bindings_have_names", function()
    boot(nil)
    local file = assert(io.open(h.repo .. "/Bindings.xml"))
    local xml = file:read("a")
    file:close()
    local count = 0
    for command in xml:gmatch('<Binding name="([^"]+)"') do
        count = count + 1
        local name = _G["BINDING_NAME_" .. command]
        check(type(name) == "string" and not name:find("CLICK", 1, true), "Key Bindings shows words for " .. command)
        local button = command:match("^CLICK ([^:]+):")
        check(button and _G[button] and _G[button].objType == "Button", "the key presses a button: " .. command)
    end
    check(count > 0 and xml:find('header="ULTIMATEROGUEUI"', 1, true) and _G.BINDING_HEADER_ULTIMATEROGUEUI == "Ultimate Rogue UI",
        "the keys under a Ultimate Rogue UI header")
    noErrors("bindings")
end)
