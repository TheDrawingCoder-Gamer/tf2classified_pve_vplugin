IncludeScript("tfe_inc/convar_binding")
IncludeScript("include/chatlib")

// "bulby why tf are you writing like this"
// treesitter in neovim doesnt like this that much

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

IncludeScript("tfe_inc/configuration")
IncludeScript("tfe_inc/game_menu")

global_config <- {}
mapIssue <- null
currentDifficulty <- "Normal"
targetDifficulty <- ""
voteStarted <- false
voteCooldownUntil <- 0.0
voteCompleted <- false
retryWhen <- null
retryAt <- 0


local seen_bots = {}

const DEDICATED_SERVER_CALLER = 99

local function queer_ent()
{
	local relay = Entities.CreateByClassname("logic_relay")
	NetProps.SetPropBool(relay, "m_bForcePurgeFixedupStrings", true)
	// preserve between rounds?
	// this cant be trusted, obviously
	// relay.SetEFlags(relay.GetEFlags())
	relay.ValidateScriptScope()
	return relay
}

function RunWithDelay(func, delay = 0.0) {
	local queer = queer_ent()
	queer.GetScriptScope()["Run"] <- function[this]()
	{
		queer.Kill()
		func()
	}
	EntFireByHandle(queer, "CallScriptFunction", "Run", delay, null, null)
	return queer
}


function ScheduleRepeat(func, interval) {
	local queer = queer_ent()
	queer.GetScriptScope()["Run"] <- function[this]()
	{
		func()
		EntFireByHandle(queer, "CallScriptFunction", "Run", interval, null, null)
	}
	EntFireByHandle(queer, "CallScriptFunction", "Run", 0.01, null, null)
	return queer
}


local tf_pve_cvar = EConvars("tf2c_engipve")

const C_ALLOW_RESPAWNROOM_BUILD	=	"tf2c_engipve_allow_respawnroom_build"
const C_INSTA_REMOVE_SAPPER =		"tf2c_engipve_bot_sapper_insta_remove"
const C_ALLOW_MASSACRE =		"tf2c_engipve_respawn_bots_on_round_end"
const C_CLEAR_GIBS =			"tf2c_engipve_clear_gibs"
const C_RTU_SYSTEM_ENABLED =		"tf2c_engipve_rtu_enabled"
const C_RTU_THRESHOLD =			"tf2c_engipve_rtu_threshold"
const C_RTU_MULTISTAGE_RESET =		"tf2c_engipve_rtu_multistage_reset"
const C_RTU_AUTO_ENABLE_THRESHOLD =	"tf2c_engipve_rtu_auto_enable_threshold"
const C_RTU_COMBAT_TIMEOUT =		"tf2c_engipve_rtu_combat_timeout"

// not really possible to do via vscript afaik, and besides, not allowing this prevents placing teleporters right under peoples feet as they spawn which PMO SO BAD!!!
//tf_pve_cvar.RegisterConvar(C_ALLOW_RESPAWNROOM_BUILD, "1", "Can humans build in respawn room?", 0)
tf_pve_cvar.RegisterConvar(C_INSTA_REMOVE_SAPPER, "1", "Bots remove sappers with just one hit", 0)
tf_pve_cvar.RegisterConvar(C_ALLOW_MASSACRE, "0", "Should we instantly respawn bots during round end? (Engineer Massacre)", 0)
tf_pve_cvar.RegisterConvar(C_CLEAR_GIBS, "1", "Should we clean up gibs to save edicts?", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_SYSTEM_ENABLED, "1", "Should we enable the rock the upgrades system? (voting for MvM upgrades)", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_THRESHOLD, "0.55", "Percentage of players needed to enable upgrades.", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_MULTISTAGE_RESET, "1", "Enable or disable resetting currency and upgrades on multi-stage map restarts/extensions", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_AUTO_ENABLE_THRESHOLD, "8", "How many players to automatically enable upgrades.", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_COMBAT_TIMEOUT, "3.0", "Duration in seconds after taking or dealing damage that a player is considered 'in combat' and unable to open their menu.", 0)



tf_pve_cvar.Load()

tf_pve_cvar.Save()

//! PVE STUFF

// disable israeli agents (spies) from backcapping
local spy_cap_blocking = false
local round_start_time = 0.0
local current_map_time = 0.0
local is_multistage_map = false
local is_round_end = false
local is_round_active = false
local team_round_timer = null

difficultyMenu <- null

function SetupDifficultyMenu()
{
	if (difficultyMenu != null && difficultyMenu.IsValid())
	{
		difficultyMenu.Kill()
	}
	// a closure is a poor mans object, i guess
	local george = function[this](player, idx)
	{
		local i = idx - 1
		if (global_config.difficulty_order.len() < i) {
			printl("invalid index?")
		} else if (global_config.difficulty_order.len() == i) {
			// selected "nvm" option
			return
		}
		local selectedDifficulty = global_config.difficulty_order[i].tolower()
		if (currentDifficulty == selectedDifficulty) {
			ClientPrint(player, HUD_PRINTTALK, "Already on this difficulty")
			return
		}
		targetDifficulty <- selectedDifficulty
		InititiateVote(0)
	}
	local freakyOrder = []
	foreach (o in global_config.difficulty_order) freakyOrder.append(o);
	freakyOrder.append("Cancel")
	difficultyMenu <- CreateMenu("Difficulty", freakyOrder, function(idx)
	{
		george(activator, idx)
	})
}


function ReloadConfig() {
	global_config = LoadConfig()
	ApplyConfig(global_config)
	SetupDifficultyMenu()
}

ReloadConfig()

::ROOT.TF2C_PVE_ReloadConfig <- ReloadConfig.bindenv(this)

const MAX_WEAPONS = 8
// https://github.com/ValveSoftware/source-sdk-2013/blob/e1f1fd42271805072f052051c26c21caa2c87b04/src/game/shared/tf/tf_shareddefs.h#L277
const TF_GAMETYPE_CTF = 1
const TF_GAMETYPE_CP = 2



local IsCTF = function()
{
	local Gamerules = Entities.FindByClassname(null, "tf_gamerules")
	return NetProps.GetPropInt(Gamerules, "m_nGameType") == TF_GAMETYPE_CTF
}.bindenv(this)

local IsCP = function()
{
	local Gamerules = Entities.FindByClassname(null, "tf_gamerules")
	return NetProps.GetPropInt(Gamerules, "m_nGameType") == TF_GAMETYPE_CP
}.bindenv(this)

function MoveSpawn()
{
	local offset = Vector(0, 0, 80)
	local ent = null
	while ((ent = Entitites.FindByClassname(ent, "func_respawnroom") != null))
	{
		local pos = ent.GetOrigin()
		ent.SetAbsOrigin(pos + offset)
	}
}

function GiveBotRandomSlotWeapon(player, slot, section_name)
{
	local section = global_config.weapons[section_name]
	local item = null
	if (section != null) {
		local array = section.options
		if (array.len() > 0) {
			item = array[rand() % array.len()]
			// works on bots in tf2 live as well, if you care about that
			// not players tho :eyes:
			player.GenerateAndWearItem(item.name)
		}
	}

	
	local weapon = null
	for (local i = 0; i < MAX_WEAPONS; i++)
	{
		local held_weapon = NetProps.GetPropEntityArray(player, "m_hMyWeapons", i)
		if (held_weapon == null)
			continue
		// god forgive me
		if (held_weapon.GetSlot() == slot)
		{
			weapon = held_weapon
			break
		}
	}
	
	if (weapon != null) {
		if (section != null)
		{
			foreach (attr in section.global_attributes)
			{
				weapon.AddAttribute(attr.name, attr.value, -1)
			}
		}
		if (item != null) {
			foreach (attr in item.attributes) {
				weapon.AddAttribute(attr.name, attr.value, -1)
			}
		}
		foreach (attr in global_config.difficulties[currentDifficulty].weapon_attributes[section_name])
		{
			weapon.AddAttribute(attr.name, attr.value, -1)
		}

	} else {
		printl("missing weapon that we just added?")
	}
}

local evilNames = -1

local classnames = [
	null,
	"scout",
	"sniper",
	"soldier",
	"demo",
	"medic",
	"heavy",
	"pyro",
	"spy",
	"engineer",
	null // not today, civilian!
]

local soundnames = [
	null,
	"Scout",
	"Sniper",
	"Soldier",
	"Demoman",
	"Medic",
	"Heavy",
	"Pyro",
	"Spy",
	"Engineer",
	"Civilian"
]

function GetSoundName(cls)
{
	return soundnames[cls]
}

function RenameBot(player)
{
	evilNames += 1
	evilNames = evilNames % global_config.names.len()
	// ????
	::SetFakeClientConVarValue(player, "name", global_config.names[evilNames])
}

function EquipBotItems(player)
{
	GiveBotRandomSlotWeapon(player, 0,  "primary")
	GiveBotRandomSlotWeapon(player, 1,  "secondary")
	GiveBotRandomSlotWeapon(player, 2,  "melee")
}

::ApplyPlayerAttributes <- function(player) {
	foreach (attr in global_config.attributes) {
		player.AddCustomAttribute(attr.name, attr.value, -1)
	}
	foreach (attr in global_config.difficulties[currentDifficulty].attributes)
	{
		player.AddCustomAttribute(attr.name, attr.value, -1)
	}
}.bindenv(this)

function DisableCapture(player) {
	player.AddCustomAttribute("increase player capture value", -1.0, -1)
}

function EnableCapture(player) {
	player.RemoveCustomAttribute("increase player capture value")
}

function StartSpyBlocking() {}

function EndSpyBlocking() {}

function Timer_RespawnBot(player) {
	player.ForceRespawn()
}

function ApplyBotEffects(player) {
	RenameBot(player)

	player.ForceChangeTeam(TF_TEAM_RED, false)
	player.ForceRespawn()
	local uid = player.GetUserID()
	SendToServerConsole("sm_betherobot #" + uid.tostring() + " 1")

}

function Timer_OnClientConnect(uid)
{
	local player = GetPlayerFromUserID(uid)
	if (IsPlayerABot(player)) {
		ApplyBotEffects(player)	
	}
}

function Timer_UpdateRoundTime()
{
	if (!is_round_active)
		return
	
	if (team_round_timer == null)
		return

	local cur_time = Time()
	local start_time = round_start_time
	local elaps_time = cur_time - start_time
	local s_elaps_time = floor(elaps_time).tointeger().tostring()

	team_round_timer.AcceptInput("SetMaxTime", s_elaps_time, null, null)
	team_round_timer.AcceptInput("SetTime", s_elaps_time, null, null)
	team_round_timer.AcceptInput("Pause", "", null, null)

	return
}


function CreatePlayerScriptScopeAndVariables(player) {
	player.ValidateScriptScope()
}

const MEDIUM_AMMO_RATIO = 0.5

local ammopack = null

function SetupAmmo()
{
	if (ammopack != null && ammopack.IsValid())
	{
		ammopack.Kill()
	}
	ammopack = SpawnEntityFromTable(
		"item_ammopack_medium",
		{
			origin = Vector(0, 0, 0),
		}
	)
}

function MaxAmmo(player, index)
{
	if (index == -1)
		return 0
	// ??????????????????????????????????????????????????????????
	// TODO: Find all the other things lmao
	local clsMax = NetProps.GetPropIntArray(player, "m_PlayerClass.m_aAmmoMax", index)
	return clsMax
}

const TF_AMMO_PRIMARY = 1
const TF_AMMO_SECONDARY = 2
const TF_AMMO_METAL = 3

/** 
 * @type {function}
 * @param {CTFPlayer} player
 */
local function RefillAmmo(player)
{
	local succ = false
	// wtf is going on here
	local maxPrimary = MaxAmmo(player, TF_AMMO_PRIMARY)
	printl(maxPrimary)
	if (player.GiveAmmo( ceil(maxPrimary * MEDIUM_AMMO_RATIO), TF_AMMO_PRIMARY, true ) > 0)
	{
		succ = true
	}
	local maxSecondary = MaxAmmo(player, TF_AMMO_SECONDARY)
	if (player.GiveAmmo( ceil(maxSecondary * MEDIUM_AMMO_RATIO), TF_AMMO_SECONDARY, true) > 0)
	{
		succ = true
	}
	if (player.GiveAmmo( 100, TF_AMMO_METAL, true) > 0)
	{
		succ = true
	}
	// TODO: Dont fuck spies doggy style here :eyes:
	// TODO: Demo charge w/ persuader
	// TODO: freaky deaky engineer :eyes:
}

//ListenToGameEvent("player_connect", function(params)
//{
//	RunWithDelay(function() {
//		Timer_OnClientConnect(params.userid)
//	}, 0.5)
//}.bindenv(this), "TF2CEngiPVE")

const GENERIC_EVENT_LISTENER = "TFC2EngiPVE_Generic"
const PVE_EVENT_LISTENER = "TF2CEngiPVE_PVE"

::TF2PVE_ApplyBotAttrs <- function()
{
	ApplyPlayerAttributes(self)
}

ListenToGameEvent("player_spawn", function(params)
{
	local player = GetPlayerFromUserID(params.userid)
	if (params.team == TF_TEAM_RED)
	{
		// dont override if a player joins red team
		if (IsPlayerABot(player)) {
			EquipBotItems(player)
		} else {
			player.ForceChangeTeam(TF_TEAM_BLUE, false)
			return
		}
		EntFireByHandle(player, "CallScriptFunction", "TF2PVE_ApplyBotAttrs", 0, null, null)
	}

}.bindenv(this), PVE_EVENT_LISTENER)

ListenToGameEvent("post_inventory_application", function(params)
{
	local player = GetPlayerFromUserID(params.userid)
	if (player.GetTeam() == Constants.ETFTeam.TF_TEAM_BLUE)
	{
		if (spy_cap_blocking && player.GetPlayerClass() == Constants.ETFClass.TF_CLASS_SPY) {
			DisableCapture(player)
		}  else {
			// TODO: i love israel
		}
	}
	// Israeli solution to an Israeli problem
	// w/o this, a bot can slip through that doesn't get transformed
	if (IsPlayerABot(player) && !(params.userid in seen_bots)) {
		RunWithDelay(function() {
			if (!(params.userid in seen_bots)) {
				seen_bots[params.userid] <- true
				ApplyBotEffects(player)
			}
		}, 0.5)
	}

}.bindenv(this), PVE_EVENT_LISTENER)

ListenToGameEvent("player_death", function(params)
{
	local player = GetPlayerFromUserID(params.userid)
	local isBot = IsPlayerABot(player)
	local skip_respawn_bot = is_round_end && !Convars.GetBool("tf2c_engipve_respawn_bots_on_round_end")

	if (isBot && !skip_respawn_bot) {
		RunWithDelay(@() player.ForceRespawn(), 0.1)
	}


}.bindenv(this), PVE_EVENT_LISTENER)

const OBJ_ATTACHMENT_SAPPER = 3

ListenToGameEvent("player_builtobject", function(params)
{
	if (params.object == OBJ_ATTACHMENT_SAPPER) {
		local player = GetPlayerFromUserID(params.userid)
		if (player.GetTeam() == Constants.ETFTeam.TF_TEAM_BLUE && Convars.GetBool(C_INSTA_REMOVE_SAPPER)) {
			// assume we are a spy placing on an enemy thingie
			// DESTROY THAT THANG
			RunWithDelay(function() {
				local obj = EntIndexToHScript(params.index)
				obj.ValidateScriptScope()
				Hooks.Add(obj.GetScriptScope(), "OnTakeDamage", function(info) {
					info.AddDamage(9999)
				},"TF2CEngiPVE")
			}, 0.1)
		}

	}
}.bindenv(this), PVE_EVENT_LISTENER)



ListenToGameEvent("teamplay_setup_finished", function(params)
{
	is_round_active = true
	round_start_time = Time()
	if (is_multistage_map) {
		round_start_time = Time() - current_map_time
		// israel loves you
		is_multistage_map = false
	}
	team_round_timer = Entities.FindByClassname(null, "team_round_timer")

	
}.bindenv(this), PVE_EVENT_LISTENER)


ListenToGameEvent("teamplay_point_captured", function(params)
{
	if (!IsCP()) {
		return
	}

	StartSpyBlocking()
}.bindenv(this), PVE_EVENT_LISTENER)

ListenToGameEvent("teamplay_round_win", function(params)
{
	local full_round = params.full_round
	is_round_active = false
	is_round_end = true
	if (full_round <= 0) {
		if (team_round_timer != null) {
			is_multistage_map = true
			current_map_time = NetProps.GetPropFloat(team_round_timer, "m_flTimeRemaining")
		}
	} else {
		is_multistage_map = false
	}


}.bindenv(this), PVE_EVENT_LISTENER)

local current_timer = ScheduleRepeat(Timer_UpdateRoundTime.bindenv(this), 0.5)

ListenToGameEvent("teamplay_round_start", function(params)
{
	if (params.full_reset) {
		is_multistage_map = false
		current_map_time = 0.0
	}

	is_round_end = false
	is_round_active = false
	// seems like logic_relay gets reset every israeli time this event fires?
	if (current_timer.IsValid()) {
		current_timer.Kill()
	}
	SetupDifficultyMenu()
	current_timer = ScheduleRepeat(Timer_UpdateRoundTime.bindenv(this), 0.5)
	// For CTF, remove the blue team's flag so they will only defend their own flag.
	if (IsCTF())
	{
		local ent = null
		while (ent = Entities.FindByClassname(ent, "item_teamflag"))
		{
			if (NetProps.GetPropInt(ent, "m_iTeamNum") == TF_TEAM_BLUE)
			{
				ent.AcceptInput("Disable", "", null, null)
			}
		}
		team_round_timer = Entities.FindByClassname(null, "team_round_timer")
		// not all ctf maps have timers
		if (team_round_timer == null)
		{
			team_round_timer = SpawnEntityFromTable("team_round_timer", {
				setup_length = 30,
				start_paused = true,
				timer_length = 500,
				max_length = 0
			})
		}
		if (team_round_timer != null)
		{
			EntFireByHandle(team_round_timer, "SetSetupTime", "30", 0, null, null)
			EntFireByHandle(team_round_timer, "ShowInHUD", "1", 0.5, null, null)
			// TODO: Rebind doors in spawn such that they will swap their `filter_activator_tfteam` to the opposite team (or literally anything but OUR team)
			// Then on setup time expirey, unlock oure gates
			// do it this way because its PROBABLY generic enough that it will work on most CTF maps
		} else {
			printl("failed to setup timer?")
		}
		
	}
}.bindenv(this), PVE_EVENT_LISTENER)


Entities.EnableEntityListening()

clean_entities <- {
	keyframe_rope = true,
	move_rope = true,
	env_sprite = true,
	env_lightglow = true,
	env_smokestack = true,
	func_smokevolume = true,
	func_dust = true,
	func_dustmotes = true,
	point_spotlight = true,
	env_smoketrail = true,
	env_sun = true,
	halloween_souls_pack = true
}

Hooks.Add(Entities, "OnEntityCreated", function(entity)
{
	// I HATE YOU!!!
	if (entity.IsValid() && entity.GetClassname() == "tf_ammo_pack" && ::Convars.GetBool(C_CLEAR_GIBS))
	{
		entity.Destroy()
		return false
	}
	return true
}.bindenv(this), GENERIC_EVENT_LISTENER)



// MVM UPGRADES STUFF
// thanks freaky fair and your "freakscript".....
// and the original RTU sourcemod which has a suspicious amount of similarities to the freaky fair script it said it was inspired by
// (i dont judge)

const RTU_EVENT_LISTENER = "TF2CEngiPVE_RTU"
/*
local player_data = {}
local upgrade_station = null

enum UState {
	error,
	unset,
	initial,
	enabled_by_map,
	enabled_by_rtu,
	disabled_by_rtu
}

local Upgrades = {
	state = UState.unset,
	CheckInitia
	Enable = function() {

	}
}


function DefaultClassEntry() {
	return {canteen_charges = 0, spent = 0, burnt = 0, spawned_as_this_yet = false, weapons_used_since_last_refund = {}}
}

// TODO: will this nuke freaky deaky fair?
function GetPlayerSteamID(player)
{
	if (!("steamid" in player.GetScriptScore()))
	{
		local steamid = NetProps.GetPropString(player, "m_szNetworkIDString")
		if (steamid == "BOT") {
			steamid = "BOT" + (player_data.len() + 1)
		}
		player.GetScriptScope()["steamid"] <- steamid
	}

	return player.GetScriptScope()["steamid"]
}

function CreatePlayerEntry(player)
{
	local entry = {
		class_data = {
			[TF_CLASS_SCOUT] = DefaultClassEntry(),
			[TF_CLASS_SNIPER] = DefaultClassEntry(),
			[TF_CLASS_SOLDIER] = DefaultClassEntry(),
			[TF_CLASS_DEMOMAN] = DefaultClassEntry(),
			[TF_CLASS_MEDIC] = DefaultClassEntry(),
			[TF_CLASS_HEAVYWEAPONS] = DefaultClassEntry(),
			[TF_CLASS_PYRO] = DefaultClassEntry(),
			[TF_CLASS_SPY] = DefaultClassEntry(),
			[TF_CLASS_ENGINEER] = DefaultClassEntry(),
			[TF_CLASS_CIVILIAN] = DefaultClassEntry()
		},
		current_class = player.GetPlayerClass(),
		is_fully_spawned = false,
		is_refunding = false
	}
	player_data[GetPlayerSteamID(player)] = entry
	return entry
}

function PlayerEntryExists(player)
{
	return GetPlayerSteamID(player) in player_data
}

ListenToGameEvent("player_spawn", function(params)
{
	// if before game starts OR player hasnt been assigned a team
	if (GetRoundState() == GR_STATE_PREGAME || params.team == 0) {
		CreatePlayerScriptScopeAndVariables(GetPlayerFromUserID(params.userid))
		return
	}

}.bindenv(this), RTU_EVENT_LISTENER)

ListenToGameEvent("post_inventory_application", function(params)
{
	if (GetRoundState() == GR_STATE_PREGAME) {
		return
	}
	local player = GetPlayerFromUserID(params.userid)



}.bindenv(this), RTU_EVENT_LISTENER)
*/






const YES_VOTE = "Yes"
const NO_VOTE = "No"

function SwapDifficulty()
{
	local curDiffInfo = global_config.difficulties[currentDifficulty]
	local nextDiffInfo = global_config.difficulties[targetDifficulty]
	for (local i = 1; i < MAX_PLAYERS; i++) {
		local ent = EntIndexToHScript(i)
		if (ent != null && ent.IsPlayer() && IsPlayerABot(ent) && ent.GetTeam() == TF_TEAM_RED)
		{
			foreach (attr in curDiffInfo.attributes)
			{
				ent.RemoveCustomAttribute(attr.name)
			}
			foreach (attr in nextDiffInfo.attributes)
			{
				ent.AddCustomAttribute(attr.name, attr.value, -1)
			}
		}
	}
	foreach (cvar, value in nextDiffInfo.cvars)
	{
		Convars.SetStr(cvar, value)
	}

	currentDifficulty = targetDifficulty
	
}

function FailVote()
{
	voteStarted = false
	voteCooldownUntil = Time() + 30.0
}

function VoteExecute(details)
{
	voteStarted = false
	local tieBreak = VoteIssues.GetLastVoteTieBreak()
	// ???
	if (tieBreak == 1 || tieBreak == 2) {
		ClientPrint(null, HUD_PRINTTALK, "Tie! Vote failed.")
		details = NO_VOTE
	}

	if (details == YES_VOTE)
	{
		SwapDifficulty()
	} else {
		FailVote()
	}

}

function TryRegisterIssues()
{
	if (mapIssue != null)
	{
		return true
	}

	mapIssue = VoteIssues.CreateIssue("DifficultyVote", {
		Execute = VoteExecute.bindenv(this),
		IsApprovalVote = false,
		GetVoteOptions = function () { return [YES_VOTE, NO_VOTE] },
		GetDisplayString = function() { return "Swap to " + targetDifficulty + "?"}.bindenv(this),
		GetVotePassedString = function() { return "The vote has spoken!"},
		CanCallVote = function(caller, d) { return caller == DEDICATED_SERVER_CALLER }
	})
	if (mapIssue == null) {
		return false
	}
	mapIssue.SetHiddenFromVoteMenu(true)
	return true
}

function Think(...)
{
	if (!TryRegisterIssues()) {
		return 1.0
	}

	if (retryWhen != null && Time() >= retryAt)
	{
		local w = retryWhen
		retryWhen = null
		InititiateVote(w)
	}

	SaveOptions()

	return 1.0
}

function InititiateVote(when)
{
	if (voteStarted || Time() < voteCooldownUntil)
	{
		return
	}

	if (VoteIssues.StartVote("DifficultyVote", "", DEDICATED_SERVER_CALLER))
	{
		voteStarted = true
	}
	else {
		retryWhen = when
		retryAt = Time() + 5.0
	}
}

function OnPlayerChat(player, text, teamOnly) {
	local parsed = ParseChatCommand(text)
	if (!parsed.isCommand) {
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

	if (cmd == "votedifficulty")
	{
		if (GetRoundState() != GR_STATE_RND_RUNNING && GetRoundState() != GR_STATE_PREROUND)
		{
			ClientPrint(player, HUD_PRINTTALK, "Can't vote for difficulty right now")
			return !parsed.isSilent
		}
		if (Time() < voteCooldownUntil)
		{
			ClientPrint(player, HUD_PRINTTALK, "Vote is on cooldown")
			return !parsed.isSilent
		}

		if (difficultyMenu == null) {
			ClientPrint(player, HUD_PRINTTALK, "FUCK!")
			return !parsed.isSilent
		}
		// printl(difficultyMenu)
		ShowMenu(player, difficultyMenu)

		return !parsed.isSilent
	}

	return true
}

EntIndexToHScript(0).SetContextThink("TF2C_EngiPVEThink", Think.bindenv(this), 0)