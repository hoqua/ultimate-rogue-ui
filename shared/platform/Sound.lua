-- Sound presets from ns.data.sounds, played now or by the client when an aura ends.
local _, ns = ...
ns.platform = ns.platform or {}

local Combat = ns.platform.Combat

local Sound = {}
ns.platform.Sound = Sound

local presets = {}
for _, preset in ipairs(ns.data.sounds) do presets[preset.id] = preset end

-- An unknown id plays nothing: a saved choice can outlive its preset, and false means "no sound".
function Sound.Play(id)
    local preset = presets[id]
    if preset then PlaySoundFile(preset.file, "Master") end
end

-- The client plays the preset when any of spellIDs falls off unit, in combat too, with no Lua running then.
-- Registering is forbidden in combat, so it happens now or after combat. Stop removes the sounds the same way.
function Sound.OnAuraRemoved(unit, spellIDs, id)
    local preset = presets[id]
    local registered = {}
    local stopped = false
    Combat.Run(function()
        if stopped or not preset then return end
        for _, spellID in ipairs(spellIDs) do
            registered[#registered + 1] = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Removed, {
                unitToken = unit,
                spellID = spellID,
                soundFileID = preset.file,
                outputChannel = "Master",
            })
        end
    end)
    return {
        Stop = function()
            stopped = true
            Combat.Run(function()
                for i = #registered, 1, -1 do
                    C_UnitAuras.RemoveAuraSound(registered[i])
                    registered[i] = nil
                end
            end)
        end,
    }
end
