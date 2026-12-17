-- Sound presets a feature can play, in the order the settings list them. file is a FileDataID for PlaySoundFile.
-- The IDs and the files they name come from DBM-GUI (modules/options/alerts/Announcements.lua) and DBM-Core's defaults.
local _, ns = ...
ns.data = ns.data or {}

ns.data.sounds = {
    { id = "alarm3", label = "Будильник", file = 567458 }, -- Sound\interface\AlarmClockWarning3.ogg
    { id = "raidWarning", label = "Рейдовое предупреждение", file = 567397 }, -- Sound\interface\RaidWarning.ogg
    { id = "bell", label = "Колокол", file = 566558 }, -- Sound\Doodad\BellTollNightElf.ogg
    { id = "flagTaken", label = "Флаг захвачен", file = 569200 }, -- Sound\Spells\PVPFlagTaken.ogg
}
