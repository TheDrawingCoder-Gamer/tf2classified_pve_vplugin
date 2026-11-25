// NativeVotes, now Squirrel-flavored
//
// Copyright (C) 2026 Eminoma LLC - Rewrote NativeVotes in Squirrel for VScript
// Copyright NativeVotes (C)2014 Powerlord (Ross Bemrose) - Original author
// Original plug-in can be found at https://forums.alliedmods.net/showthread.php?p=1890642
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.
//
// AlliedModders LLC and Eminoma LLC both grant a linking exception.
// The specific wording of this exception vary depending on the original
// copyright holder of a given line of code. More information in
// scripts/vscripts/licenses/LICENSE_README.txt.

// MODIFIED VERSION OF BUILTIN TOOL
// Original didn't properly check for multistage maps


IncludeScript("include/chatlib")

Convars.RegisterConvar("tf2c_mapvote_enabled", "1", "Turn the end-of-map vote on or off.", 0)
Convars.RegisterConvar("tf2c_mapvote_start", "6", "Minutes left on the map timer before the vote pops up.", 0)
Convars.RegisterConvar("tf2c_mapvote_exclude", "5", "How many recently played maps to keep out of rotation.", 0)
Convars.RegisterConvar("tf2c_mapvote_dontchange", "1", "Add a map extension choice to the mapskip vote.", 0)
Convars.RegisterConvar("tf2c_mapvote_random", "0", "Add a random map choice to the mapskip vote.", 0)
Convars.RegisterConvar("tf2c_rtv_needed", "0.6", "Fraction of players who need to vote to skip before it triggers.", 0)

const NOMINATE_ADDED = 0
const NOMINATE_REPLACED = 1
const NOMINATE_ALREADYINVOTE = 2
const NOMINATE_INVALIDMAP = 3
const NOMINATE_VOTEFULL = 4
const DONTCHANGE = "Extend Level"
const RANDOMMAP = "Random Map"
const DEDICATED_SERVER_CALLER = 99
const MAPVOTE_INCLUDE = 5

mapIssue <- null

nominations <- []
oldMaps <- []
voteOptions <- []

voteStarted <- false
voteCompleted <- false
changeMode <- 0

pendingMap <- null
changeAt <- 0.0

retryWhen <- null
retryAt <- 0.0
voteCooldownUntil <- 0.0

totalRounds <- 0
winCounts <- {}

thinkEnt <- null

rtvVotes <- 0
rtvVoted <- {}

srand(Time().tointeger())

local hist = FileToString("mapchooser_history.txt")
if (hist != null)
{
	foreach (m in split(hist, "\n"))
	{
		if (m.len())
		{
			oldMaps.append(m)
		}
	}
}
oldMaps.append(GetMapName())

while (oldMaps.len() > Convars.GetInt("tf2c_mapvote_exclude"))
{
	oldMaps.remove(0)
}

hist = ""
foreach (m in oldMaps)
{
	hist += m + "\n"
}

StringToFile("mapchooser_history.txt", hist)

// currently no cleaner way to retain modified convars across level change
// a little hacky, but we're just going to call SaveOptions in the think func and read on plugin start
optionCvars <- ["tf2c_mapvote_enabled", "tf2c_mapvote_start", "tf2c_mapvote_exclude",
	"tf2c_mapvote_dontchange", "tf2c_mapvote_random", "tf2c_rtv_needed"]
lastOptions <- ""

local opts = FileToString("mapchooser_options.txt")
if (opts != null)
{
	foreach (line in split(opts, "\n"))
	{
		local kv = split(line, " ")
		if (kv.len() == 2 && optionCvars.find(kv[0]) != null)
		{
			Convars.SetValue(kv[0], kv[1])
		}
	}
}

function SaveOptions()
{
	local s = ""
	foreach (cv in optionCvars)
	{
		s += cv + " " + Convars.GetStr(cv) + "\n"
	}
	if (s != lastOptions)
	{
		StringToFile("mapchooser_options.txt", s)
		lastOptions = s
	}
}
SaveOptions()

function ResolveMap(arg)
{
	local map = FindMapName(arg)
	if (map != "" && GetMapCycle().find(map) != null)
	{
		return map
	}

	local needle = arg.tolower(), matches = []
	foreach (m in GetMapCycle())
	{
		if (m.tolower().find(needle) != null)
		{
			matches.append(m)
		}
	}

	return matches.len() == 1 ? matches[0] : ""
}

function Nominate(map, owner)
{
	map = FindMapName(map)
	if (map == "" || GetMapCycle().find(map) == null)
	{
		return NOMINATE_INVALIDMAP
	}

	foreach (n in nominations)
	{
		if (n.map == map)
		{
			return NOMINATE_ALREADYINVOTE
		}
	}

	if (owner)
	{
		foreach (n in nominations)
		{
			if (n.owner == owner)
			{
				n.map = map
				return NOMINATE_REPLACED
			}
		}
	}

	if (nominations.len() >= MAPVOTE_INCLUDE)
	{
		return NOMINATE_VOTEFULL
	}

	nominations.append({ map = map, owner = owner })
	return NOMINATE_ADDED
}

function CanStartVote() { return !voteStarted && !voteCompleted }
function HasEndOfMapVoteFinished() { return voteCompleted }

function BuildVoteMaps(limit)
{
	local maps = []
	foreach (n in nominations)
	{
		maps.append(n.map)
	}
	while (maps.len() > limit)
	{
		maps.pop()
	}

	local pool = []
	foreach (m in GetMapCycle())
	{
		if (m != GetMapName() && maps.find(m) == null && oldMaps.find(m) == null)
		{
			pool.append(m)
		}
	}

	while (maps.len() < limit && pool.len())
	{
		maps.append(pool.remove(rand() % pool.len()))
	}

	return maps
}

function InitiateVote(when)
{
	if (voteStarted || voteCompleted || Time() < voteCooldownUntil || !Convars.GetBool("tf2c_mapvote_enabled"))
	{
		return
	}

	local specials = []
	if (Convars.GetBool("tf2c_mapvote_random"))
	{
		specials.append(RANDOMMAP)
	}
	if (when != 2 && Convars.GetBool("tf2c_mapvote_dontchange"))
	{
		specials.append(DONTCHANGE)
	}
	local maps = BuildVoteMaps(5 - specials.len())
	if (!maps.len())
	{
		return
	}
	maps.extend(specials)

	voteOptions = maps
	changeMode = when
	nominations.clear()

	if (VoteIssues.StartVote("MapVote", "", DEDICATED_SERVER_CALLER))
	{
		voteStarted = true
	}
	else
	{
		retryWhen = when
		retryAt = Time() + 5.0
	}
}

function VoteExecute(details)
{
	voteStarted = false

	local tieBreak = VoteIssues.GetLastVoteTieBreak()
	if (tieBreak == 1)
		ClientPrint(null, HUD_PRINTTALK, "Tie! Choosing the map with the highest voter competency...")
	else if (tieBreak == 2)
		ClientPrint(null, HUD_PRINTTALK, "Dead even tie! Flipping a coin...")

	if (details == RANDOMMAP)
	{
		local pool = []
		foreach (m in GetMapCycle())
		{
			if (m != GetMapName() && oldMaps.find(m) == null)
			{
				pool.append(m)
			}
		}
		// nothing valid to roll, just extend
		details = pool.len() ? pool[rand() % pool.len()] : DONTCHANGE
	}

	if (details == DONTCHANGE)
	{
		if (Convars.GetInt("mp_timelimit") > 0)
		{
			Convars.SetInt("mp_timelimit", Convars.GetInt("mp_timelimit") + 15)
			ClientPrint(null, HUD_PRINTTALK, "Current map continues for another 15 minutes!")
		}
		else
		{
			ClientPrint(null, HUD_PRINTTALK, "Current map continues!")
		}
		return
	}

	voteCompleted = true
	SetNextLevel(details)
	ClientPrint(null, HUD_PRINTTALK, format("Next map: %s", details))

	if (changeMode == 0)
	{
		pendingMap = details
		changeAt = Time() + 2.0
	}
}

function CountVoters()
{
	local n = 0
	for (local i = 1; i <= MaxClients(); i++)
	{
		local p = PlayerInstanceFromIndex(i)
		if (p && !IsPlayerABot(p))
		{
			n++
		}
	}
	return n
}

function StartRTV()
{
	if (!HasEndOfMapVoteFinished() || !Convars.GetBool("tf2c_mapvote_enabled"))
	{
		InitiateVote(0)
		rtvVotes = 0
		rtvVoted.clear()
		return
	}

	local map = GetNextLevel()
	ClientPrint(null, HUD_PRINTTALK, format("Map skipped! Changing to %s...", map))
	pendingMap = map
	changeAt = Time() + 5.0
	rtvVotes = 0
	rtvVoted.clear()
}

function AttemptRTV(player)
{
	if (IsInWaitingForPlayers())
	{
		ClientPrint(player, HUD_PRINTTALK, "Can't vote to skip while waiting for players.")
		return
	}
	if (!HasEndOfMapVoteFinished() && !CanStartVote())
	{
		ClientPrint(player, HUD_PRINTTALK, "A vote is already in progress.")
		return
	}
	if (HasEndOfMapVoteFinished())
	{
		// Vote already decided; don't let repeated calls keep pushing the changeover back
		if (pendingMap == null)
		{
			StartRTV()
		}
		else
		{
			ClientPrint(player, HUD_PRINTTALK, "Map is already changing.")
		}
		return
	}

	local voters = CountVoters()
	local uid = player.GetUserID(), needed = ceil(voters.tofloat() * Convars.GetFloat("tf2c_rtv_needed")).tointeger()
	if (uid in rtvVoted)
	{
		ClientPrint(player, HUD_PRINTTALK, format("Already voted (%d/%d).", rtvVotes, needed))
		return
	}

	rtvVoted[uid] <- true
	rtvVotes++
	ClientPrint(null, HUD_PRINTTALK, format("%s wants to skip the map (%d/%d). Type /mapskip to vote.", player.GetPlayerName(), rtvVotes, needed))
	if (rtvVotes >= needed)
	{
		StartRTV()
	}
}

function AttemptNominate(player, arg)
{
	local map = ResolveMap(arg)
	if (map == "")
	{
		ClientPrint(player, HUD_PRINTTALK, format("No map in the cycle matching \"%s\".", arg))
		return
	}
	if (map == GetMapName())
	{
		ClientPrint(player, HUD_PRINTTALK, "Can't nominate the current map.")
		return
	}
	if (HasEndOfMapVoteFinished() && Convars.GetBool("tf2c_mapvote_enabled"))
	{
		ClientPrint(player, HUD_PRINTTALK, "Vote already completed.")
		return
	}
	if (oldMaps.find(map) != null)
	{
		ClientPrint(player, HUD_PRINTTALK, format("%s was played recently.", map))
		return
	}

	local result = Nominate(map, player ? player.GetUserID() : 0)
	if (result == NOMINATE_ALREADYINVOTE)
	{
		ClientPrint(player, HUD_PRINTTALK, format("%s is already in the vote.", map))
	}
	else if (result == NOMINATE_VOTEFULL)
	{
		ClientPrint(player, HUD_PRINTTALK, "Nomination list full.")
	}
	else if (result == NOMINATE_INVALIDMAP)
	{
		ClientPrint(player, HUD_PRINTTALK, format("%s is not valid.", map))
	}
	else
	{
		ClientPrint(null, HUD_PRINTTALK, format("%s nominated %s.", player ? player.GetPlayerName() : "Console", map))
	}
}

function OnPlayerChat(player, text, teamOnly)
{
	local parsed = ParseChatCommand(text)
	if (!parsed.isCommand)
	{
		return true
	}

	local words = []
	foreach (w in split(parsed.command, " "))
	{
		if (w.len())
		{
			words.append(w)
		}
	}
	local cmd = words.len() ? words[0].tolower() : ""

	if (cmd == "rtv" || cmd == "mapskip")
	{
		AttemptRTV(player)
		return !parsed.isSilent
	}
	if (cmd == "nominate")
	{
		if (words.len() < 2)
		{
			ClientPrint(player, HUD_PRINTTALK, "Usage: nominate <map>")
			return !parsed.isSilent
		}
		AttemptNominate(player, words[1])
		return !parsed.isSilent
	}
	return true
}

function TryRegisterIssues()
{
	if (mapIssue != null)
	{
		return true
	}

	mapIssue = VoteIssues.CreateIssue("MapVote", {
		Execute = VoteExecute.bindenv(this),
		IsApprovalVote = true,
		GetVoteOptions = function() { return voteOptions }.bindenv(this),
		GetDisplayString = function() { return "Vote for the next level (choose multiple)" },
		GetVotePassedString = function() { return "The Vote has spoken!" },
		CanCallVote = function(caller, d) { return caller == DEDICATED_SERVER_CALLER },
		OnVoteFailed = function(d, caller) {
			voteStarted = false
			voteCooldownUntil = Time() + 30.0
		}.bindenv(this)
	})
	if (mapIssue == null)
	{
		return false
	}

	mapIssue.SetHiddenFromVoteMenu(true)
	return true
}

function Think(...)
{
	if (!TryRegisterIssues())
	{
		return 1.0
	}

	if (pendingMap != null)
	{
		if (Time() >= changeAt)
		{
			local m = pendingMap
			pendingMap = null
			ChangeLevel(m)
		}
		return 0.1
	}

	if (retryWhen != null && Time() >= retryAt)
	{
		local w = retryWhen
		retryWhen = null
		InitiateVote(w)
	}

	local left = GetMapTimeLeft()
	if (left > 0 && left <= Convars.GetFloat("tf2c_mapvote_start") * 60)
	{
		InitiateVote(1)
	}

	SaveOptions()

	return 1.0
}

function OnRoundEnd(params)
{
	if ("round_complete" in params && params.round_complete == 1) {
		totalRounds++
		if (Convars.GetInt("mp_maxrounds") > 0 && totalRounds >= Convars.GetInt("mp_maxrounds") - 2)
		{
			InitiateVote(2)
		}
		else if (Convars.GetInt("mp_winlimit") > 0 && "winning_team" in params)
		{
			local team = params.winning_team
			winCounts[team] <- (team in winCounts ? winCounts[team] : 0) + 1
			if (winCounts[team] >= Convars.GetInt("mp_winlimit") - 2)
			{
				InitiateVote(2)
			}
		}
	}

}

EntIndexToHScript(0).SetContextThink("VotingThink", Think.bindenv(this), 0)
ListenToGameEvent("teamplay_win_panel", OnRoundEnd.bindenv(this), "voting")
ListenToGameEvent("arena_win_panel", OnRoundEnd.bindenv(this), "voting")
ListenToGameEvent("teamplay_restart_round", function(p) {
	totalRounds = 0
	winCounts.clear()
}.bindenv(this), "voting")
ListenToGameEvent("player_death", function(params) {
	if (Convars.GetInt("mp_fraglimit") <= 0)
	{
		return
	}
	local a = GetPlayerFromUserID(params.attacker)
	if (a && a.FragCount() >= Convars.GetInt("mp_fraglimit") - 5)
	{
		InitiateVote(2)
	}
}.bindenv(this), "voting")
