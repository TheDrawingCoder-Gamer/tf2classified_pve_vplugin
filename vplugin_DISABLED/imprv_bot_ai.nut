// TF2C ONLY !!
// Probably a way to get sourcemod to call into here but lowk who gaf

::ROOT <- getroottable()
if (!("ConstantNamingConvention" in ::ROOT)) {
	::ROOT.ConstantNamingConvention <- true
	foreach (a,b in Constants)
	{
		foreach (k1, v1 in b)
		{
			if (v1 != null) {
				::ROOT[k1] <- v1
			} else {
				::ROOT[k1] <- 0
			}
		}
	}
}

IncludeScript("tfe_inc/trace_filter.nut")
IncludeScript("tfe_inc/gamemode_test.nut")

const TF_STUN_LOSER_STATE = 64

local function DebugPrint(value)
{
    if (Convars.GetBool("developer"))
    {
        printl(value)
    }
}

/** 
 * @type {function}
 * @param {[any]} ls
 */
local function ToSet(ls)
{
    local x = {}
    foreach (item in ls)
    {
        x[item] <- true
    }
    return x
}

::MAX_CLIENTS <- MaxClients().tointeger()

::ImprvBotAi <- {
    SetupBotData = function(player)
    {
        local tbl = {}
        tbl.improve_ai <- false
        tbl.medkit_near <- false
        tbl.respond_to_spy <- false
        tbl.current_ammo_target <- null
        tbl.current_health_target <- null
        tbl.next_check_time <- 0.0
        tbl.next_spy_check <- 0.0
        player.GetScriptScope().imprv_bot_info <- tbl
        player.SetContextThink("ImprvAI_CheckAiLevel", function()
        {
            local botClass = player.GetPlayerClass()
            for (local i = 1, other; i <= MAX_CLIENTS; i++)
            {
                if (i == player.GetEntityIndex()) {
                    continue
                }
                if (other = PlayerInstanceFromIndex(i))
                {
                    if (IsPlayerABot(other)) {
                        continue
                    }
                    local clientpos = player.GetOrigin()
                    local searchpos = other.GetOrigin()
                    local chaindistance = (clientpos - searchpos).Length()
                    if (chaindistance < 650 || (chaindistance < 1200 && (other.GetTeam() != player.GetTeam() || botClass == TF_CLASS_MEDIC || botClass == TF_CLASS_SPY || botClass == TF_CLASS_ENGINEER) && IsPointVisible(searchpos, clientpos)))
                    {
                        DebugPrint("IMPROVE AI!")
                        player.GetScriptScope().imprv_bot_info.improve_ai = true
                    } else {
                        DebugPrint("BASIC AI!")
                        player.GetScriptScope().imprv_bot_info.improve_ai = false
                    }
                }

                
            }
        }.bindenv(this), 1.0)
        
    },

    IsPointVisible = function(start, end)
    {
        local res = {
            start = start,
            end = end,
            mask = MASK_PLAYERSOLID,
            filter = ImprvBotAi.FilterTracer
        }
        TraceLineFilter(res)
        return res.fraction >= 0.9
    },

    FilterTracer = function(entity)
    {
        if (entity.IsPlayer())
        {
            return TRACE_CONTINUE
        }
        return TRACE_STOP
    },

    FindNearest = function(player, ls)
    {
        local distance = pow(2, 256)
        local nearestEntity = null

        for (local entity = Entities.First(); entity != null; entity = Entities.Next(entity))
        {
            if (entity.IsValid())
            {
                foreach (name in ls)
                {
                    if (entity.GetClassname().find(name) != -1) {
                        local epos = entity.GetOrigin()
                        local cpos = player.EyePosition()
                        local edict_dist = (cpos - epos).Length()
                        if (edict_dist < distance)
                        {
                            distance = edict_dist
                            nearestEntity = entity
                        }
                        break
                    }
                }
            }
        }

        return nearestEntity
    },

    FindNearestHealth = @(player) FindNearest(player, ["item_healthkit", "obj_dispenser", "func_regenerate"])
    FindNearestAmmo = @(player) FindNearest(player, ["item_ammopack", "obj_dispenser", "func_regenerate"]),

    OnPlayerRunCmd = function(cmd)
    {
        local player = self
        if (IsPlayerABot(player) && player.IsAlive())
        {
            // YAY!
            player.ValidateScriptScope()
            local scope = player.GetScriptScope()
            if (!("imprv_bot_info" in scope))
            {
                // Setup our data
                ::ImprvBotAi.SetupBotData(player)
            }
            local info = scope.imprv_bot_info

            if (info.improve_ai && !player.InCond(TF_COND_CRITBOOSTED_BONUS_TIME) && (NetProps.GetPropInt(player, "m_iStunFlags") & TF_STUN_LOSER_STATE) == 0)
            {
                // TODO: the rest of this shit lmao
                /*
                if (player.GetHealth() < (player.GetMaxHealth() / 1.25) && info.current_health_target != null)
                {
                    
                }
                */

                // expert difficulty
                if (Convars.GetInt("tf_bot_difficulty") == 3 && GetRoundState() == GR_STATE_RND_RUNNING)
                {
                    if (info.next_spy_check < Time())
                }
            }
        }
    }
}