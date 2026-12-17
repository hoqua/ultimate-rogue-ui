-- check.sh's [ns] rule: a file reaches ns only as ns.<part>, for the parts its layer may use. ns as a whole (an
-- alias such as `local up = ns`, ns[...], rawset(ns, ...), setmetatable(ns, ...)) would hide what the file reaches,
-- so it counts as a wrong use. Comments and strings are skipped, so they never count.
-- Usage: lua ns-uses.lua <prefix>=<part>,<part>... ... -- <file> ...
-- The longest prefix that starts a file's path picks its parts; "*" allows any use. Prints each wrong use as
-- file:line: source, and exits 1 if there is one.
local rules, files = {}, {}
local i = 1
while arg[i] and arg[i] ~= "--" do
    local prefix, parts = arg[i]:match("^(.-)=(.*)$")
    local allowed = {}
    for part in parts:gmatch("[^,]+") do allowed[part] = true end
    rules[#rules + 1] = { prefix = prefix, parts = parts, allowed = allowed }
    i = i + 1
end
for j = i + 1, #arg do files[#files + 1] = arg[j] end

local function ruleFor(path)
    local best = { prefix = "", parts = "", allowed = {} }
    for _, rule in ipairs(rules) do
        if path:sub(1, #rule.prefix) == rule.prefix and #rule.prefix > #best.prefix then best = rule end
    end
    return best
end

-- Names and punctuation of a Lua 5.1 source with their lines; comments, strings and numbers are left out.
local function tokens(src)
    local list, pos, line = {}, 1, 1
    -- A long bracket [==[ ... ]==] starting at pos, or nil. Returns the position after it.
    local function long(at)
        local eq = src:match("^%[(=*)%[", at)
        if not eq then return nil end
        local _, stop = src:find("]" .. eq .. "]", at, true)
        stop = stop or #src
        local _, newlines = src:sub(at, stop):gsub("\n", "")
        line = line + newlines
        return stop + 1
    end
    while pos <= #src do
        local c = src:sub(pos, pos)
        if c == "\n" then
            line = line + 1
            pos = pos + 1
        elseif c:match("%s") then
            pos = pos + 1
        elseif src:sub(pos, pos + 1) == "--" then
            pos = long(pos + 2) or src:find("\n", pos, true) or #src + 1
        elseif c == "[" and src:match("^%[=*%[", pos) then
            pos = long(pos)
        elseif c == '"' or c == "'" then
            pos = pos + 1
            while pos <= #src do
                local d = src:sub(pos, pos)
                if d == "\\" then
                    if src:sub(pos + 1, pos + 1) == "\n" then line = line + 1 end
                    pos = pos + 2
                elseif d == c or d == "\n" then
                    break
                else
                    pos = pos + 1
                end
            end
            pos = pos + 1
        elseif c:match("[%a_]") then
            local name = src:match("^[%w_]+", pos)
            list[#list + 1] = { text = name, line = line }
            pos = pos + #name
        elseif c:match("%d") then
            pos = pos + #src:match("^%d[%w.]*", pos)
        else
            local dots = src:match("^%.%.?%.?", pos)
            local text = dots ~= "" and dots or c
            list[#list + 1] = { text = text, line = line }
            pos = pos + #text
        end
    end
    return list
end

local function isName(token) return token and token.text:match("^[%a_][%w_]*$") end

-- `local a, ns = ...` declares ns; every other ns that is not a field of something is a use.
local function declared(list, k)
    local m = k - 1
    while list[m] and list[m].text == "," and isName(list[m - 1]) do m = m - 2 end
    return list[m] and list[m].text == "local"
end

local wrong = 0
for _, path in ipairs(files) do
    local rule = ruleFor(path)
    if rule.parts ~= "*" then
        local src = assert(io.open(path)):read("a")
        local lines = {}
        for text in (src .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = text end
        local list = tokens(src)
        for k, token in ipairs(list) do
            local prev = list[k - 1] and list[k - 1].text
            if token.text == "ns" and prev ~= "." and prev ~= ":" and not declared(list, k) then
                local dot, field = list[k + 1], list[k + 2]
                if not (dot and dot.text == "." and isName(field) and rule.allowed[field.text]) then
                    wrong = wrong + 1
                    local source = lines[token.line]:gsub("^%s+", "")
                    io.write(path, ":", token.line, ": ", source, "\n")
                end
            end
        end
    end
end
os.exit(wrong == 0 and 0 or 1)
