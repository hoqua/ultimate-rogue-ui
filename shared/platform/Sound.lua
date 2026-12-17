-- Sound presets from ns.data.sounds, played now or by the client when an aura ends.
local _, ns = ...
ns.platform = ns.platform or {}

local Gate = ns.platform.Gate

local Sound = {}
ns.platform.Sound = Sound

local presets = {}
for _, preset in ipairs(ns.data.sounds) do presets[preset.id] = preset end

-- Every aura sound registered and not removed yet: { unit, spellID, preset, soundID }. soundID is nil when the
-- client refused the registration.
local live = {}

-- An unknown id plays nothing: a saved choice can outlive its preset, and false means "no sound".
function Sound.Play(id)
    local preset = presets[id]
    if preset then PlaySoundFile(preset.file, "Master") end
end

-- The client plays the preset when any of spellIDs falls off unit, in combat too, with no Lua running then. The
-- client keys the sound by unit token and spell ID only (UnitAuraSoundInfo): it cannot tell whose aura it was.
-- Registering is forbidden in combat, so it waits at the gate for "protected". Stop removes the sounds the same way.
function Sound.OnAuraRemoved(unit, spellIDs, id)
    local preset = presets[id]
    local registered = {}
    local stopped = false
    Gate.When("protected", function()
        if stopped or not preset then return end
        for _, spellID in ipairs(spellIDs) do
            local entry = { unit = unit, spellID = spellID, preset = id }
            entry.soundID = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Removed, {
                unitToken = unit,
                spellID = spellID,
                soundFileID = preset.file,
                outputChannel = "Master",
            })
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
