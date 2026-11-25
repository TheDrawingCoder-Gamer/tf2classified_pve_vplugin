#include <sourcemod>
#include <dhooks>

#define PLUGIN_VERSION "0.0.1"

public Plugin myinfo =
{
    name = "TF2C Clean Kill",
    author = "bulbyVR",
    description = "",
    version = PLUGIN_VERSION,
    url = ""
};

DynamicDetour g_DetourCreateRagdoll;
DynamicDetour g_DetourDropAmmoPack;
DynamicDetour g_DetourCreateObjectGibs;

public OnPluginStart()
{
    GameData conf = new GameData("tf2c.clean_kill");

    g_DetourCreateRagdoll = DynamicDetour.FromConf(conf, "CTFPlayer::CreateRagdollEntity");
    g_DetourCreateRagdoll.Enable(Hook_Pre, Detour_CreateRagdoll);

    g_DetourDropAmmoPack = DynamicDetour.FromConf(conf, "CTFPlayer::DropAmmoPack");
    g_DetourDropAmmoPack.Enable(Hook_Pre, Detour_DropAmmoPack);

    g_DetourCreateObjectGibs = DynamicDetour.FromConf(conf, "CBaseObject::CreateObjectGibs");
    g_DetourCreateObjectGibs.Enable(Hook_Pre, Detour_CreateObjectGibs);

}

MRESReturn Detour_CreateRagdoll(int pThis, Handle hParams)
{
    return MRES_Supercede;
}

MRESReturn Detour_DropAmmoPack(int pThis, Handle hParams)
{
    return MRES_Supercede;
}

MRESReturn Detour_CreateObjectGibs(int pThis)
{
    return MRES_Supercede;
}