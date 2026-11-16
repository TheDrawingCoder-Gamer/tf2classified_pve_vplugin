const TF_GAMETYPE_CTF = 1
const TF_GAMETYPE_CP = 2
const TF_GAMETYPE_ESCORT = 3
const TF_GAMETYPE_ARENA = 4
const TF_GAMETYPE_MVM = 5
::ROOT = getroottable()
if (!("GAMEMODE_TEST" in ::ROOT))
{
    ::ROOT.GAMEMODE_TEST <- true
    ::ROOT.IsGamemode <- function(gm)
    {
        local Gamerules = Entities.FindByClassname(null, "tf_gamerules")
        return NetProps.GetPropInt(Gamerules, "m_nGameType")
    }
}