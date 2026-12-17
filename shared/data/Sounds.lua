-- Sound presets a feature can play, in the order the settings list them. file is a FileDataID for PlaySoundFile.
-- Saved settings name a preset by id, so an id never changes; a label may. The first four IDs and the files they name
-- come from DBM-GUI (modules/options/alerts/Announcements.lua) and DBM-Core's defaults, the others from addons for
-- this client that name each file beside its ID.
local _, ns = ...
ns.data = ns.data or {}

ns.data.sounds = {
    { id = "alarm3", label = "Alarm clock", file = 567458 }, -- Sound\interface\AlarmClockWarning3.ogg
    { id = "raidWarning", label = "Raid warning", file = 567397 }, -- Sound\interface\RaidWarning.ogg
    { id = "bell", label = "Bell", file = 566558 }, -- Sound\Doodad\BellTollNightElf.ogg
    { id = "flagTaken", label = "Flag taken", file = 569200 }, -- Sound\Spells\PVPFlagTaken.ogg
    { id = "mapPing", label = "Map ping", file = 567416 }, -- Sound\Interface\MapPing.ogg
    { id = "questComplete", label = "Quest complete", file = 567439 }, -- Sound\Interface\iquestcomplete.ogg
    { id = "questUpdate", label = "Quest update", file = 567516 }, -- Sound\Interface\iquestupdate.ogg
    { id = "bellHorde", label = "Horde bell", file = 565853 }, -- Sound\Doodad\BellTollHorde.ogg
    { id = "bellAlliance", label = "Alliance bell", file = 566564 }, -- Sound\Doodad\BellTollAlliance.ogg
    { id = "boatDocked", label = "Boat docked", file = 566652 }, -- Sound\Doodad\BoatDockedWarning.ogg
    { id = "warDrum", label = "War drum", file = 567275 }, -- Sound\Event Sounds\Event_wardrum_ogre.ogg
    { id = "simonTone", label = "Simon tone", file = 566076 }, -- Sound\Doodad\SimonGame_LargeBlueTree.ogg
    { id = "simonStart", label = "Simon start", file = 569518 }, -- Sound\Spells\SimonGame_Visual_GameStart.ogg
    { id = "simonMiss", label = "Simon miss", file = 568975 }, -- Sound\Spells\SimonGame_Visual_BadPress.ogg
    { id = "workComplete", label = "Work complete", file = 558132 }, -- Sound\Creature\Peon\PeonBuildingComplete1.ogg
    { id = "portcullis", label = "Portcullis", file = 566240 }, -- Sound\Doodad\PortcullisActive_Closed.ogg
    { id = "explosion", label = "Explosion", file = 566982 }, -- Sound\Doodad\Hellfire_Raid_FX_Explosion05.ogg
}
