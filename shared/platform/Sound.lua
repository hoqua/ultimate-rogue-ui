-- Sounds by id, played now or by the client when an aura ends. An id is a preset from ns.data.sounds, or "lsm:" and
-- the name of a sound another addon shares through LibSharedMedia-3.0. Ultimate Rogue UI does not carry that library: it reads
-- it only while another addon has loaded it, and a shared sound is looked up each time it plays or registers, so a
-- sound registered late plays, and one whose addon is gone plays nothing.
local _, ns = ...
ns.platform = ns.platform or {}

local Gate = ns.platform.Gate

local Sound = {}
ns.platform.Sound = Sound

local SHARED = "lsm:"

local presets = {}
for _, preset in ipairs(ns.data.sounds) do presets[preset.id] = preset end

-- Every aura sound registered and not removed yet: { unit, spellID, preset, soundID }. soundID is nil when the
-- client refused the registration.
local live = {}

local function library()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

-- The name of the shared sound id names, or nil when id names none.
local function sharedName(id)
    if type(id) == "string" and id:sub(1, #SHARED) == SHARED then return id:sub(#SHARED + 1) end
end

-- What id plays now: a FileDataID or a file path, or nil for false, an unknown id, and a shared sound whose addon is
-- gone or that no addon shares now.
local function fileOf(id)
    local preset = presets[id]
    if preset then return preset.file end
    local name, lib = sharedName(id), library()
    if not (name and lib) then return nil end
    local file = lib:Fetch("sound", name, true)
    if type(file) == "number" or type(file) == "string" then return file end
end

-- The addon a shared sound comes from: the folder in its path under Interface\AddOns, or "Game" for the client's own
-- files, which an addon shares by FileDataID or by a path under Sound\.
local function sourceOf(file)
    return type(file) == "string" and file:match("[Aa][Dd][Dd][Oo][Nn][Ss][\\/]+([^\\/]+)") or "Game"
end

-- Every sound there is to pick now, in the order the settings list them: { id, label, source }. The presets come
-- first, with no source; then every sound another addon shares, by source and then by name. "None", the library's
-- silence, is left out: "No sound" says it.
function Sound.List()
    local list = {}
    for _, preset in ipairs(ns.data.sounds) do list[#list + 1] = { id = preset.id, label = preset.label } end
    local lib = library()
    if not lib then return list end
    local shared = {}
    for name, file in pairs(lib:HashTable("sound") or {}) do
        if name ~= "None" and type(name) == "string" then
            shared[#shared + 1] = { id = SHARED .. name, label = name, source = sourceOf(file) }
        end
    end
    table.sort(shared, function(a, b)
        if a.source ~= b.source then return a.source < b.source end
        return a.label < b.label
    end)
    for _, sound in ipairs(shared) do list[#list + 1] = sound end
    return list
end

-- What the settings call the sound id names, or nil when it plays nothing now.
function Sound.Label(id)
    if presets[id] then return presets[id].label end
    if fileOf(id) then return sharedName(id) end
end

-- An id that plays nothing now plays nothing: a saved choice can outlive its preset or its addon, and false means
-- "no sound".
function Sound.Play(id)
    local file = fileOf(id)
    if file then PlaySoundFile(file, "Master") end
end

-- The client plays the sound when any of spellIDs falls off unit, in combat too, with no Lua running then. The
-- client keys the sound by unit token and spell ID only (UnitAuraSoundInfo): it cannot tell whose aura it was. It takes
-- a FileDataID as soundFileID and a path as soundFileName. Registering is forbidden in combat, so it waits at the gate
-- for "protected", and the sound is looked up then. Stop removes the sounds the same way.
function Sound.OnAuraRemoved(unit, spellIDs, id)
    local registered = {}
    local stopped = false
    Gate.When("protected", function()
        local file = fileOf(id)
        if stopped or not file then return end
        for _, spellID in ipairs(spellIDs) do
            local entry = { unit = unit, spellID = spellID, preset = id }
            local info = { unitToken = unit, spellID = spellID, outputChannel = "Master" }
            if type(file) == "number" then info.soundFileID = file else info.soundFileName = file end
            entry.soundID = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Removed, info)
            registered[#registered + 1] = entry
            live[entry] = true
        end
    end)
    return {
        Stop = function()
            stopped = true
            Gate.When("protected", function()
                for i = #registered, 1, -1 do
                    local entry = registered[i]
                    if entry.soundID then C_UnitAuras.RemoveAuraSound(entry.soundID) end
                    live[entry] = nil
                    registered[i] = nil
                end
            end)
        end,
    }
end

-- The aura sounds registered now, by unit and spell ID, as copies: { unit, spellID, preset, soundID }. For dev/Probe.
function Sound.Registered()
    local list = {}
    for entry in pairs(live) do
        list[#list + 1] = { unit = entry.unit, spellID = entry.spellID, preset = entry.preset, soundID = entry.soundID }
    end
    table.sort(list, function(a, b)
        if a.unit ~= b.unit then return a.unit < b.unit end
        return a.spellID < b.spellID
    end)
    return list
end
