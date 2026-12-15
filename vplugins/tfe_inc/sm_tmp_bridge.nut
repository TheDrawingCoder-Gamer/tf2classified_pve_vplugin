const DUMMY_EVENT = "tf_map_time_remaining"

const ADMIN_FLAGS_EVENT = "sm_get_admin_flags"

const KEY_CUSTOM_EVENT = "custom_event"

const KEY_ENT_INDEX = "entindex"
const KEY_RESULT = "result"
const KEY_ERROR = "error"

local cur_event = null

// ok
//sourcemod_present <- Convars.GetStr("sm_version") != "0"
bridge_present <- Convars.GetInt("tf2c_tmp_bridge_present") != 0


/** 
 * @type {function}
 * @param {CTFPlayer} player
 * @returns {integer}
 */
GetAdminFlags <- function (player)
{
    local entindex = player.entindex()
    cur_event = {
        [KEY_CUSTOM_EVENT] = ADMIN_FLAGS_EVENT,
        [KEY_ENT_INDEX] = entindex,
        [KEY_RESULT] = 0,
        [KEY_ERROR] = "",
    }
    SendGlobalGameEvent(DUMMY_EVENT, cur_event)
    return cur_event[KEY_RESULT]
}

function OnGameEvent_tf_map_time_remaining(params)
{
    if (!(KEY_CUSTOM_EVENT in params))
    {
        return
    }
    local event_type = params[KEY_CUSTOM_EVENT]
    switch (event_type)
    {
        case ADMIN_FLAGS_EVENT:
            cur_event = params
            break
        default:
    }
}

__CollectGameEventCallbacks(this)