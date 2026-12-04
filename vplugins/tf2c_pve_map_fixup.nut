// This is a substitute for stripper files in specific maps
// Specific maps have changes that are necessary

local map_fixes = {}

IncludeScript("tfe_map_fixes/tfe_map_fix.nut", map_fixes)

const MAP_FIXUP_LISTENER = "TF2C_PVE_MAP_FIXUP_LISTENER"

local cur_map = null

printl(GetMapName())
if (GetMapName() in map_fixes)
{
    cur_map = map_fixes[GetMapName()]
}

ListenToGameEvent("teamplay_round_start", function[this](params)
{
    if (cur_map != null && "OnRoundStart" in cur_map)
    {
        cur_map.OnRoundStart()
    }
}, MAP_FIXUP_LISTENER)