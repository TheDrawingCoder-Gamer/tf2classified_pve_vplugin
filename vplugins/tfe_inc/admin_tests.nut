SourcemodBridge <- {}

AdminBitFlags <- {
    reservation = 1 << 0,
    generic = 1 << 1,
    kick = 1 << 2,
    ban = 1 << 3,
    unban = 1 << 4,
    slay = 1 << 5,
    changemap = 1 << 6,
    convars = 1 << 7,
    config = 1 << 8,
    chat = 1 << 9,
    vote = 1 << 10,
    password = 1 << 11,
    rcon = 1 << 12,
    cheats = 1 << 13,
    root = 1 << 14,
    custom1 = 1 << 15,
    custom2 = 1 << 16,
    custom3 = 1 << 17,
    custom4 = 1 << 18,
    custom5 = 1 << 19,
    custom6 = 1 << 20
}

IncludeScript("tfe_inc/sm_tmp_bridge", SourcemodBridge)

function GetAdminFlags(player)
{
    if (SourcemodBridge.bridge_present)
    {
        local r = SourcemodBridge.GetAdminFlags(player)
        // if root then yes
        if ((r & AdminBitFlags.root) != 0)
            return (1 << 21) - 1
        return SourcemodBridge.GetAdminFlags(player)
    } else if (!IsDedicatedServer() && player.entindex() == 1) {
        // on listen server w/o sourcemod, apply all flags to host
        return (1 << 21) - 1
    } else {
        // otherwise, apply no flags
        return 0
    }
}