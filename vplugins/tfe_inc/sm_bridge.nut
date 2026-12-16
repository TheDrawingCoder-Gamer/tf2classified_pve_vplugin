::AdminBitFlags <- {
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

::AdminFlag <- {
    reservation = 0,
    generic = 1,
    kick = 2,
    ban = 3,
    unban = 4,
    slay = 5,
    changemap = 6,
    convars = 7,
    config = 8,
    chat = 9,
    vote = 10,
    password = 11,
    rcon = 12,
    cheats = 13,
    root = 14,
    custom1 = 15,
    custom2 = 16,
    custom3 = 17,
    custom4 = 18,
    custom5 = 19,
    custom6 = 20
}

::AdminFlag_TOTAL <- 21

if (!("SM_IsPresent" in getroottable())) {
    if (!("SM_AdminGetFlags" in getroottable()))
    {
        printl("WORSE THAN 9/11!")
        // presumably, the SM plugin isn't loaded, so we dummy out all the functions
        ::SM_IsPresent <- false
        ::SM_AdminGetFlags <- function(player, include_groups = true)
        {
            if (GetListenServerHost() != null && player.entindex() == GetListenServerHost().entindex())
            {
                return (1 << AdminFlag_TOTAL) - 1
            } else {
                return 0
            }
        }
        ::SM_AdminHasFlag <- function(player, flag, include_groups = true)
        {
            return (GetListenServerHost() != null && player.entindex() == GetListenServerHost().entindex())
        }
        ::SM_AdminMayTarget <- function(executor, target)
        {
            return true
        }
    } else {
        ::SM_IsPresent <- true
    }
}