local VoteCommon = this

function CountVoters()
{
    local n = 0
    for (local i = 1; i <= MaxClients(); i++)
    {
        local p = EntIndexToHScript(i)
        if (p && !IsPlayerABot(p))
        {
            n++
        }
    }
    return n
}

local function ClientPrintSafe(player, dest, message)
{
    if (player == null || !player.IsValid())
        return
    ClientPrint(player, dest, message)
}

class VoteLogic
{
    voted = null
    votes = 0
    already_passed = false

    constructor()
    {
        this.voted = {}
    }

    function GetNeededRatio()
    {
        return 0.5
    }
    function GetNeeded()
    {
        local voters = VoteCommon.CountVoters()
        return ceil(voters.tofloat() * this.GetNeededRatio()).tointeger()
    }

    function ValidVote(player)
    {
        if (IsInWaitingForPlayers())
        {
            ClientPrint(player, HUD_PRINTTALK, "Can't start vote while waiting for players")
            return false
        }
        if (player.GetUserID() in this.voted)
        {
            ClientPrint(player, HUD_PRINTTALK, format("Already voted (%d/%d)", this.votes, this.GetNeeded()))
            return false
        }

        return true
    }

    function OnVotePassed() {}

    function GetVoteMessage(player, have, needed)
    {
        return format("%s wants to run a vote (%d/%d).", player.GetPlayerName(), have, needed)
    }

    function TryVote(player)
    {
        if (this.already_passed)
            return
        if (player == null || !player.IsValid())
        {
            return
        }
        if (!this.ValidVote(player))
        {
            return
        }

        local uid = player.GetUserID(), needed = this.GetNeeded()
        this.voted[uid] <- true
        this.votes++
        ClientPrint(null, HUD_PRINTTALK, this.GetVoteMessage(player, this.votes, needed))
        if (this.votes >= needed)
        {
            this.already_passed = true
            OnVotePassed()
        }
    }
}