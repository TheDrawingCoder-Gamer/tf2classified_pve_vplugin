IncludeScript("include/chatlib")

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

local GameMenu = {}

IncludeScript("tfe_inc/configuration")
IncludeScript("tfe_inc/game_menu", GameMenu)


local TF2C_ENGIPVE = this

const YES_VOTE = "Yes"
const NO_VOTE = "No"
const DEDICATED_SERVER_CALLER = 99

class VoteController
{
	options = null
	menu = null
	vote_issue = null
	vote_kind = ""
	vote_id = ""
	title_template = ""
	response_template = ""
	current = "normal"
	target = ""
	retry_when = null
	retry_at = 0
	/** @type {@(current: string, target: string)} */
	on_success = null
	// vote cooldown is global
	// vote started is global

	constructor(kind, title_template, response_template, on_success, options)
	{
		this.title_template = title_template
		this.response_template = response_template
		this.vote_kind = kind
		this.vote_id = "TF2C_PVE_" + kind
		this.on_success = on_success
		this.options = options
		this.SetupMenu()
	}

	function StartVote(when)
	{
		if (TF2C_ENGIPVE.voteStarted || Time() < TF2C_ENGIPVE.voteCooldownUntil)
		{
			return
		}

		if (VoteIssues.StartVote(this.vote_id, "", DEDICATED_SERVER_CALLER))
		{
			TF2C_ENGIPVE.voteStarted = true
		}
		else {
			this.retry_when = when
			this.retry_at = Time() + 5.0
		}
	}

	function ReloadOptions(options)
	{
		this.options = options
		this.SetupMenu()
	}

	function SetupMenu()
	{
		if (this.options == null) {
			return
		}
		if (this.menu != null && this.menu.IsValid())
		{
			this.menu.Kill()
		}
		printl("setting up?")
		// a closure is a poor mans object, i guess
		local george = function(player, idx)
		{


			local i = idx - 1
			if (this.options.len() < i) {
				printl("invalid index?")
				return
			} else if (this.options.len() == i) {
				// selected "nvm" option
				return
			}
			if (!this.ValidateVote(player))
				return
			local selected = this.options[i]
			if (this.current == selected.tolower()) {
				ClientPrint(player, HUD_PRINTTALK, "Already on this setting!")
				return
			}
			this.target = selected
			this.StartVote(0)
		}.bindenv(this)
		local freakyOrder = []
		foreach (o in this.options) freakyOrder.append(o);
		freakyOrder.append("Cancel")
		this.menu = GameMenu.CreateMenu(this.vote_kind, freakyOrder, function(idx)
		{
			george(activator, idx)
		})
		//printl("cmoplet setup? " + (this.menu == null).tostring())
	}

	function ExecuteVote(details)
	{
		TF2C_ENGIPVE.voteStarted = false
		local tieBreak = VoteIssues.GetLastVoteTieBreak()
		// ???
		if (tieBreak == 1 || tieBreak == 2) {
			ClientPrint(null, HUD_PRINTTALK, "Tie! Vote failed.")
			details = NO_VOTE
		}

		if (details == YES_VOTE)
		{
			ClientPrint(null, HUD_PRINTTALK, format(this.response_template, this.target))
			this.on_success(this.current, this.target.tolower())
			this.current = this.target.tolower()
		} else {
			ClientPrint(null, HUD_PRINTTALK, "Vote failed!")
			TF2C_ENGIPVE.FailVote()
		}
	}

	function SetupMapIssue()
	{
		if (this.vote_issue != null)
			return

		this.vote_issue = VoteIssues.CreateIssue(this.vote_id, {
			Execute = this.ExecuteVote.bindenv(this),
			IsApprovalVote = false,
			GetVoteOptions = function () { return [YES_VOTE, NO_VOTE] },
			GetDisplayString = function() { return format(this.title_template, this.target) }.bindenv(this),
			GetVotePassedString = function() { return "The vote has spoken!"},
			CanCallVote = function(caller, d) { return caller == DEDICATED_SERVER_CALLER }
		})
		if (this.vote_issue == null) {
			return false
		}
		this.vote_issue.SetHiddenFromVoteMenu(true)
		return true
	}

	function ValidateVote(player)
	{
		if (IsInWaitingForPlayers())
		{
			ClientPrint(player, HUD_PRINTTALK, "Can't start vote while waiting for players")
			return false
		}
		if (Time() < TF2C_ENGIPVE.voteCooldownUntil)
		{
			ClientPrint(player, HUD_PRINTTALK, "Vote is on cooldown")
			return false
		}

		if (this.menu == null || !this.menu.IsValid()) {
			ClientPrint(player, HUD_PRINTTALK, "broken backend sorgy")
			printl("FUCK!")
			return false
		}

		return true
	}


	function AskToStartVote(player)
	{
		if (!this.ValidateVote(player))
			return
		// printl(difficultyMenu)
		GameMenu.ShowMenu(player, this.menu)
	}

	function OnThink()
	{
		if (this.menu == null || !this.menu.IsValid())
			this.SetupMenu()
		if (!this.SetupMapIssue())
			return

		if (this.retry_when != null && Time() >= this.retry_at)
		{
			local w = this.retry_when
			this.retry_when = null
			this.StartVote(w)
		}
	}
}

global_config <- {}
mapIssue <- null
difficulty_controller <- VoteController(
	"Difficulty",
	"Swap to %s difficulty?",
	"Swapping to %s difficulty",
	function[this](current, target) { SwapDifficulty(current, target) },
	null
)
bots_controller <- VoteController(
	"Bots",
	"Swap to %s bots?",
	"Swapping to %s bots",
	// TODO
	function(current, target) {},
	null
)
vote_controllers <- [difficulty_controller]
currentBots <- "normal"
targetBots <- ""
voteStarted <- false
voteCooldownUntil <- 0.0
voteCompleted <- false
retryWhen <- null
retryAt <- 0

// Volvo ceils their ints, i guess
::CTFPlayer.CallAttributeHookInt <- function(attribute_class, value)
{
	return ceil(this.CallAttributeHook(attribute_class, value)).tointeger()
}


local seen_bots = {}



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


const C_ALLOW_RESPAWNROOM_BUILD	=	"tf2c_engipve_allow_respawnroom_build"
const C_INSTA_REMOVE_SAPPER =		"tf2c_engipve_bot_sapper_insta_remove"
const C_ALLOW_MASSACRE =		"tf2c_engipve_respawn_bots_on_round_end"
const C_CLEAR_GIBS =			"tf2c_engipve_clear_gibs"

// not really possible to do via vscript afaik, and besides, not allowing this prevents placing teleporters right under peoples feet as they spawn which PMO SO BAD!!!
//tf_pve_cvar.RegisterConvar(C_ALLOW_RESPAWNROOM_BUILD, "1", "Can humans build in respawn room?", 0)
Convars.RegisterConvar(C_INSTA_REMOVE_SAPPER, "0", "Bots remove sappers with just one hit", 0)
Convars.RegisterConvar(C_ALLOW_MASSACRE, "0", "Should we instantly respawn bots during round end? (Engineer Massacre)", 0)
Convars.RegisterConvar(C_CLEAR_GIBS, "1", "Should we clean up gibs to save edicts?", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_SYSTEM_ENABLED, "1", "Should we enable the rock the upgrades system? (voting for MvM upgrades)", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_THRESHOLD, "0.55", "Percentage of players needed to enable upgrades.", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_MULTISTAGE_RESET, "1", "Enable or disable resetting currency and upgrades on multi-stage map restarts/extensions", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_AUTO_ENABLE_THRESHOLD, "8", "How many players to automatically enable upgrades.", 0)
//tf_pve_cvar.RegisterConvar(C_RTU_COMBAT_TIMEOUT, "3.0", "Duration in seconds after taking or dealing damage that a player is considered 'in combat' and unable to open their menu.", 0)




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
botsMenu <- null

//srand(Tim)

available_names <- []

function ReloadNames() {
	available_names.clear()
	local mapper = array(global_config.names.len(), 0)
	for (local i = 0; i < mapper.len(); i++)
	{
		mapper[i] = i
	}
	for (local i = 0; i < mapper.len(); i++)
	{
		local j = RandomInt(0, mapper.len() - 1)
		local t = mapper[j]
		mapper[j] = mapper[i]
		mapper[i] = t
	}
	for (local i = 0; i < mapper.len(); i++)
	{
		available_names.append(global_config.names[mapper[i]])
	}
}

function ReloadConfig() {
	global_config = LoadConfig()
	// delay til we rename the bot in the hopes that maybe RNG is a bit more random later?
	//ReloadNames()
	ApplyConfig(global_config)
	difficulty_controller.ReloadOptions(global_config.difficulty_order)
}

ReloadConfig()

::ROOT.TF2C_PVE_EngiPVE <- this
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

function GiveBotRandomSlotWeapon(player, slot, section_name)
{
	local section = global_config.weapons[section_name]
	local item = null
	// TODO: this can be weird if there is no weapon by that name available. Test?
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
		foreach (attr in global_config.difficulties[difficulty_controller.current].weapon_attributes[section_name])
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
	// do not the name
	if (global_config.names == null)
	{
		return
	}
	if (available_names.len() == 0)
	{
		ReloadNames()
	}

	// ????
	::SetFakeClientConVarValue(player, "name", available_names.remove(0))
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
	foreach (attr in global_config.difficulties[difficulty_controller.current].attributes)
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

const TF_AMMO_PRIMARY = 1
const TF_AMMO_SECONDARY = 2
const TF_AMMO_METAL = 3
const TF_AMMO_GRENADES1 = 4
const TF_AMMO_GRENADES2 = 5
const TF_AMMO_GRENADES3 = 6



function MaxAmmo(player, index)
{
	if (index == -1)
		return 0
	// ??????????????????????????????????????????????????????????
	// TODO: Find all the other things lmao
	local clsMax = NetProps.GetPropIntArray(player, "m_PlayerClass.m_aAmmoMax", index)
	switch (index)
	{
		case TF_AMMO_PRIMARY:
			clsMax = player.CallAttributeHookInt("mult_maxammo_primary", clsMax)
			break
		case TF_AMMO_SECONDARY:
			clsMax = player.CallAttributeHookInt("mult_maxammo_secondary", clsMax)
			break
		case TF_AMMO_METAL:
			clsMax = player.CallAttributeHookInt("mult_maxammo_metal", clsMax)
			break
		case TF_AMMO_GRENADES1:
			clsMax = player.CallAttributeHookInt("mult_maxammo_grenades1", clsMax)
			break
		case TF_AMMO_GRENADES3:
			clsMax = 1
			break
	}
	return clsMax
}

local function AddToSpyCloakMeter(player, value)
{
	local wpn = null
	for (local i = 0; i < MAX_WEAPONS; i++)
	{
		local held_weapon = NetProps.GetPropEntityArray(ent, "m_hMyWeapons", i)
		if (held_weapon == null || !held_weapon.IsValid())
			continue
		if (held_weapon.GetClassname() == "tf_weapon_invis")
		{
			wpn = held_weapon
			break
		}
	}
	if (wpn == null)
	{
		return false
	}
	local no_item_regen = wpn.CallAttributeHook("mod_cloak_no_regen_from_items", 0).tointeger()
	if (no_item_regen != 0)
	{
		return false
	}

	local no_cloaked_pickup = wpn.CallAttributeHook("NoCloakWhenCloaked", 0).tointeger()
	if (no_cloaked_pickup != 0 && player.InCond(TF_COND_STEALTHED))
	{
		return false
	}
	else
	{
		value = wpn.CallAttributeHook("ReducedCloakFromAmmo", value)
	}

	local result = (value > 0 && player.GetSpyCloakMeter() < 100.0)

	player.SetSpyCloakMeter(clamp(player.GetSpyCloakMeter() + value, 0.0, 100.0))

	return result
}

local function AddToSpyKnife(player, value)
{
	local wpn = null
	for (local i = 0; i < MAX_WEAPONS; i++)
	{
		local held_weapon = NetProps.GetPropEntityArray(ent, "m_hMyWeapons", i)
		if (held_weapon == null || !held_weapon.IsValid())
			continue
		if (held_weapon.GetClassname() == "tf_weapon_knife")
		{
			wpn = held_weapon
			break
		}
	}
	if (wpn == null || NetProps.GetPropBool(wpn, "m_bKnifeExists"))
	{
		return false
	}
	local regen_duration = NetProps.GetPropFloat(wpn, "m_flKnifeRegenerateDuration")
	local time = value * 0.005 * regen_duration
	local melt_timestamp = NetProps.GetPropFloat(wpn, "m_flKnifeMeltTimestamp")
	NetProps.SetPropFloat(wpn, "m_flKnifeMeltTimestamp", melt_timestamp - time)
	return true
}

/**
 * @type {function}
 * @param {CTFPlayer} player
 * @param {float} ratio
 */
local function RefillAmmo(player, ratio)
{
	local succ = false
	// wtf is going on here
	local maxPrimary = TF2C_ENGIPVE.MaxAmmo(player, TF_AMMO_PRIMARY)
	if (player.GiveAmmo( ceil(maxPrimary * ratio), TF_AMMO_PRIMARY, true ) > 0)
	{
		succ = true
	}
	local maxSecondary = MaxAmmo(player, TF_AMMO_SECONDARY)
	if (player.GiveAmmo( ceil(maxSecondary * ratio), TF_AMMO_SECONDARY, true) > 0)
	{
		succ = true
	}
	if (player.GiveAmmo( 200 * ratio, TF_AMMO_METAL, true) > 0)
	{
		succ = true
	}
	succ = succ || AddToSpyCloakMeter(player, 100.0 * ratio)
	succ = succ || AddToSpyKnife(player, 100.0 * ratio)
	local ammo_is_charge = player.CallAttributeHook("ammo_gives_charge", 0).tointeger()
	if (ammo_is_charge != 0)
	{
		local currentCharge = NetProps.GetPropFloat(player, "m_Shared.m_flChargeMeter")
		if (currentCharge < 100.0)
		{
			NetProps.SetPropFloat(player, "m_Shared.m_flChargeMeter", clamp(currentCharge + ratio * 100.0, 0, 100))
			succ = true
		}
	}
	// Engineer specifically gets grenades1 back????????????????????????????????????/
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
	if (params.team == TF_TEAM_BLUE)
	{
		//RunWithDelay(@() ApplyPlayerAttributes(player), 0.5)
		EntFireByHandle(player, "CallScriptFunction", "TF2C_PVE_ApplyPlayerUpgrades", 0, null, null)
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
	// NOTE: We ignore bots that aren't quota managed so that for testing, we can spawn friendly bots by appending "noquota" to the add command.
	if ((player instanceof CTFBot) && !(params.userid in seen_bots) && player.HasBotAttribute(QUOTA_MANANGED)) {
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

local function LockSpawnDoors()
{
	// PEAK!
	for (local entity; entity = Entities.FindByClassname(entity, "filter_activator_tfteam");)
	{
		if (entity == null)
			continue
		// will this crash? Joe
		if (entity.GetTeam() == TF_TEAM_BLUE)
			entity.SetTeam(4)
	}
}

const SETUP_TIME = 30

local function StartFakeSetupTime(time)
{
	ClientPrint(null, HUD_PRINTCENTER, "SETUP TIME STARTING!")
	LockSpawnDoors()
	for (local player; player = Entities.FindByClassname(player, "player");)
	{
		if (IsPlayerABot(player) && player.GetTeam() == TF_TEAM_RED && (player instanceof CTFBot))
		{
			player.SetShouldQuickBuild(true)
		}
		// SINCE THESE ARE ON THE PLAYER THESE SHOULD:tm: NOT CONFLICT WITH ANYTHING
		// ignore overheal penalty, like normal setup time
		player.AddCustomAttribute("ubercharge overheal rate penalty", 2.0, time)
		// Add charge rate bonus matching that : )
		player.AddCustomAttribute("ubercharge rate bonus", 3.0, time)
	}
}

local function UnlockSpawnDoors()
{
	for (local entity; entity = Entities.FindByClassname(entity, "filter_activator_tfteam");)
	{
		if (entity == null)
			continue
		if (entity.GetTeam() == 4)
			entity.SetTeam(TF_TEAM_BLUE)
	}
}

local function EndFakeSetupTime()
{
	ClientPrint(null, HUD_PRINTCENTER, "SETUP OVER! GO GET EM!")
	UnlockSpawnDoors()
	for (local player; player = Entities.FindByClassname(player, "player");)
	{
		if (IsPlayerABot(player) && player.GetTeam() == TF_TEAM_RED && (player instanceof CTFBot))
		{
			player.SetShouldQuickBuild(false)
		}
	}
}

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
	foreach (controller in vote_controllers)
	{
		controller.SetupMenu()
	}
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
		if (!IsInWaitingForPlayers()) {
			local timer = SpawnEntityFromTable("team_round_timer", {
				timer_length = SETUP_TIME,
				max_timer_length = SETUP_TIME,
				auto_countdown = false,
			})
			if (timer != null)
			{
				EntFireByHandle(timer, "ShowInHUD", "1", 0, null, null)
				EntFireByHandle(timer, "Enable", "", 0, null, null)
				EntFireByHandle(timer, "AutoCountdown", "0", 0, null, null)
				timer.ValidateScriptScope()
				timer.GetScriptScope()["Timer_Complete"] <- function()
				{
					EndFakeSetupTime()
					self.Kill()

				}

				timer.ConnectOutput("OnFinished", "Timer_Complete")
				StartFakeSetupTime(SETUP_TIME)
			} else {
				printl("failed to setup timer?")
			}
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

function ApplyPlayerUpgrades(player)
{
	foreach (attr in global_config.difficulties[difficulty_controller.current].player_attributes)
	{
		player.RemoveCustomAttribute(attr.name)
		player.AddCustomAttribute(attr.name, attr.value, -1)
	}
}

::TF2C_PVE_ApplyPlayerUpgrades <- function()
{
	TF2C_ENGIPVE.ApplyPlayerUpgrades(self)
}

function SwapAttributesOnWeapon(weapon, old, new)
{
	foreach (attr in old)
	{
		weapon.RemoveAttribute(attr.name)
	}
	foreach (attr in new)
	{
		weapon.AddAttribute(attr.name, attr.value)
	}
}

function SwapDifficulty(current, target)
{
	local curDiffInfo = global_config.difficulties[current]
	local nextDiffInfo = global_config.difficulties[target]
	for (local i = 1; i < MAX_PLAYERS; i++) {
		local ent = EntIndexToHScript(i)
		if (ent != null && ent.IsPlayer())
		{
			if (IsPlayerABot(ent) && ent.GetTeam() == TF_TEAM_RED)
			{
				foreach (attr in curDiffInfo.attributes)
				{
					ent.RemoveCustomAttribute(attr.name)
				}
				foreach (attr in nextDiffInfo.attributes)
				{
					ent.AddCustomAttribute(attr.name, attr.value, -1)
				}
				local primary = null
				local secondary = null
				local melee = null
				for (local i = 0; i < MAX_WEAPONS; i++)
				{
					local held_weapon = NetProps.GetPropEntityArray(ent, "m_hMyWeapons", i)
					if (held_weapon == null || !held_weapon.IsValid())
						continue
					// god forgive me
					switch (held_weapon.GetSlot())
					{
						case 0:
							primary = held_weapon
							break
						case 1:
							secondary = held_weapon
							break
						case 2:
							melee = held_weapon
							break
					}
				}
				if (primary != null)
				{
					SwapAttributesOnWeapon(primary, curDiffInfo.weapon_attributes.primary, nextDiffInfo.weapon_attributes.primary)
				}
				if (secondary != null)
				{
					SwapAttributesOnWeapon(secondary, curDiffInfo.weapon_attributes.secondary, nextDiffInfo.weapon_attributes.secondary)
				}
				if (melee != null)
				{
					SwapAttributesOnWeapon(melee, curDiffInfo.weapon_attributes.melee, nextDiffInfo.weapon_attributes.melee)
				}
				// refills their health but thats lowk funny so i won't mitigate that
				ent.Regenerate(false)
			}
			else if (ent.GetTeam() == TF_TEAM_BLUE)
			{
				foreach (attr in curDiffInfo.player_attributes)
				{
					ent.RemoveCustomAttribute(attr.name)
				}
				foreach (attr in nextDiffInfo.player_attributes)
				{
					ent.AddCustomAttribute(attr.name, attr.value, -1)
				}
				if (ent.IsAlive())
				{
					// i WILL mitigate it here tho, no fun allowed!
					local curHealth = ent.GetHealth()
					local oldMaxHealth = ent.GetMaxHealth()
					ent.Regenerate(false)
					local newMaxHealth = ent.GetMaxHealth()
					if (curHealth > ent.GetMaxHealth())
						ent.SetHealth(ent.GetMaxHealth())
					else if (oldMaxHealth < newMaxHealth)
					{
						// if we increased health, then give the added health
						ent.SetHealth(curHealth + (newMaxHealth - oldMaxHealth))
					} else {
						ent.SetHealth(curHealth)
					}
				}
			}

		}
	}
	foreach (cvar, value in nextDiffInfo.cvars)
	{
		Convars.SetStr(cvar, value)
	}


}

function FailVote()
{
	voteStarted = false
	voteCooldownUntil = Time() + 30.0
}


function Think[this](...)
{
	foreach (controller in TF2C_ENGIPVE.vote_controllers)
	{
		controller.OnThink()
	}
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

function Command_VoteDifficulty(player)
{
	difficulty_controller.AskToStartVote(player)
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

	switch (cmd)
	{
		case "votedifficulty":
			Command_VoteDifficulty(player)

			return !parsed.isSilent
	}
	return true
}

EntIndexToHScript(0).SetContextThink("TF2C_EngiPVEThink", Think, 0)