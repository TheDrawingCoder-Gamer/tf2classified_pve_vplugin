// when you need a bridge but your bum ass is NOT writing all that :joy: :v:

#pragma semicolon 1
#pragma newdecls required

#include <sdktools>
#include <string>
#include <admin>

#define ARG_NAME_LENGTH 6
#define ARG_NAME_TEMPLATE "arg%i"

#define ADMIN_FLAGS_EVENT "sm_get_admin_flags"

#define KEY_CUSTOM_EVENT "custom_event"

#define KEY_ENT_INDEX "entindex"
#define KEY_RESULT "result"
#define KEY_SCOPE "scope"
#define KEY_RETURN_TYPE "return_type"
#define KEY_FUNC "func"
#define KEY_PARAM_COUNT "param_count"
#define KEY_ERROR "error"

// unused in tf2, but still registered by the game
#define DUMMY_EVENT "tf_map_time_remaining"

public Plugin myinfo =
{
    name = "TF2C EngiPVE Temp Bridge",
    author = "BulbyVR",
    description = "Expose select functions to VScript",
    version = "1.0",
};

public void OnPluginStart()
{
    CreateConVar("tf2c_tmp_bridge_present", "1", "tf2c tmp bridge cvar", 0, false, 0, false, 0);
    HookEvent(DUMMY_EVENT, OnCustomEventFired, EventHookMode_Pre);
}


void RespondWithError(Event hEvent, const char[] reason)
{
    hEvent.SetString(KEY_ERROR, reason);
}

void HandleAdminCall(Event hEvent)
{
    int client = hEvent.GetInt(KEY_ENT_INDEX, -1);
    if (client == -1 || !IsValidEntity(client) || !IsClientInGame(client))
    {
        RespondWithError(hEvent, "invalid client");
        return;
    }
    AdminId hAdminId = GetUserAdmin(client);
    if (hAdminId == INVALID_ADMIN_ID)
    {
        hEvent.SetInt(KEY_RESULT, 0);
        return;
    }
    int flags = hAdminId.GetFlags(Access_Effective);
    hEvent.SetInt(KEY_RESULT, flags);
}



Action OnCustomEventFired(Event hEvent, const char[] szName, bool bDontBroadcast)
{
    char szEventKind[64];
    hEvent.GetString(KEY_CUSTOM_EVENT, szEventKind, sizeof(szEventKind), "\0");
    if (StrEqual(ADMIN_FLAGS_EVENT, szEventKind))
    {
        HandleAdminCall(hEvent);
        return Plugin_Changed;
    }
    return Plugin_Continue;
}

