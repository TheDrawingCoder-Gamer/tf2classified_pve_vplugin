#include <sourcemod>
#include <vscript>

#define PLUGIN_VERSION "0.0.1"

public Plugin myinfo =
{
    name = "TF2C Bridge EXT",
    author = "bulbyVR",
    description = "",
    version = PLUGIN_VERSION,
    url = ""
};

public OnPluginStart()
{
    
    VScript_RegisterFunction("SM_AdminGetFlags", OnAdminGetFlags, "Get a player's admin flags.", ScriptField_Int, ScriptField_HScript, ScriptField_Bool);
    VScript_RegisterFunction("SM_AdminHasFlag", OnAdminHasFlag, "Does a player have this admin flag?", ScriptField_Bool, ScriptField_HScript, ScriptField_Int, ScriptField_Bool);
    VScript_RegisterFunction("SM_AdminMayTarget", OnAdminMayTarget, "Can the first admin target the second admin?", ScriptField_Bool, ScriptField_HScript, ScriptField_HScript);
}

// use either my or bradasparky's fork of vscript-ext (built for mapbase2025, mine for khook, brady's for sm v9 ext)

// int SM_AdminGetFlags(hscript player, bool include_groups = true)
void OnAdminGetFlags(ScriptContext context)
{
    int client = context.GetArgEntity(0);
    if (client == -1 || !IsValidEntity(client) || !IsClientInGame(client))
    {
        context.RaiseException("invalid player");
        return;
    }
    bool bIncludeGroups = true;
    if (context.ArgCount > 1)
    {
        bIncludeGroups = context.GetArgBool(1);
    }
    AdmAccessMode mode = Access_Real;
    if (bIncludeGroups)
    {
        mode = Access_Effective;
    }


    AdminId hAdminId = GetUserAdmin(client);
    if (hAdminId == INVALID_ADMIN_ID)
    {
        context.SetReturnInt(0);
        return;
    }

    int flags = hAdminId.GetFlags(mode);
    context.SetReturnInt(flags);
}

// bool SM_AdminHasFlag(hscript player, int flag, bool include_groups = true)
void OnAdminHasFlag(ScriptContext context)
{
    int client = context.GetArgEntity(0);
    if (client == -1 || !IsValidEntity(client) || !IsClientInGame(client))
    {
        context.RaiseException("invalid player");
        return;
    }
    int iFlag = context.GetArgInt(1);
    if (iFlag < 0 || iFlag > view_as<int>(Admin_Custom6))
    {
        context.RaiseException("Invalid flag");
        return;
    }
    AdminFlag hFlag = view_as<AdminFlag>(iFlag);

    bool bIncludeGroups = true;
    if (context.ArgCount > 2)
    {
        bIncludeGroups = context.GetArgBool(2);
    }
    AdmAccessMode mode = Access_Real;
    if (bIncludeGroups)
    {
        mode = Access_Effective;
    }


    AdminId hAdminId = GetUserAdmin(client);
    if (hAdminId == INVALID_ADMIN_ID)
    {
        context.SetReturnInt(0);
        return;
    }

    bool hasFlag = hAdminId.HasFlag(hFlag, mode);
    context.SetReturnBool(hasFlag);
}

// bool SM_AdminMayTarget(hscript executor, hscript target)
void OnAdminMayTarget(ScriptContext context)
{
    int executor = context.GetArgEntity(0);
    if (executor == -1 || !IsValidEntity(executor) || !IsClientInGame(executor))
    {
        context.RaiseException("invalid executor");
        return;
    }

    int target = context.GetArgEntity(1);
    if (target == -1 || !IsValidEntity(target) || !IsClientInGame(target))
    {
        context.RaiseException("invalid target");
        return;
    }

    AdminId executorId = GetUserAdmin(executor);
    AdminId targetId = GetUserAdmin(target);

    bool result = CanAdminTarget(executorId, targetId);

    context.SetReturnBool(result);
}