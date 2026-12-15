// This is a substitute for stripper files in specific maps
// Specific maps have changes that are necessary

local map_fixes = {}
local sm_bridge = {}

IncludeScript("tfe_map_fixes/tfe_map_fix.nut", map_fixes)
IncludeScript("tfe_inc/sm_tmp_bridge", sm_bridge)

const MAP_FIXUP_LISTENER = "TF2C_PVE_MAP_FIXUP_LISTENER"

local cur_map = null

if (GetMapName() in map_fixes)
{
    cur_map = map_fixes[GetMapName()]
}

local global_strip = {
    keyframe_rope = true,
    move_rope = true,
    env_sprite = true,
    env_lightglow = true,
    env_smokestack = true,
    func_smokevolume = true,
    func_dust = true,
    func_dustmotes = true,
    point_spotlight = true,
    env_smoketrail = true,
    env_sun = true,
    halloween_souls_pack = true
}

ListenToGameEvent("teamplay_round_start", function[this](params)
{
    if (cur_map != null && "OnRoundStart" in cur_map)
    {
        cur_map.OnRoundStart()
    }
    if (!sm_bridge.bridge_present)
    {
        for (local entity = Entities.First(); entity != null; entity = Entities.Next(entity))
        {
            if (entity.GetClassname() in global_strip)
            {
                entity.Kill()
            }
        }
    }

}, MAP_FIXUP_LISTENER)