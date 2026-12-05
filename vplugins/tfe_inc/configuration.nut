// This file is for conveinience for any future programmer attempting to port this back to live TF2
// All config loading is done here, so you can replace all this loading code (which won't work on non-mapbase mods & live tf2)
// with just a hardcoded config.


function LoadWeaponSectionFromKV(weapons_kv) {
	local arr = []
	for (local kv = weapons_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey()) {
		if (kv.GetName() != "Weapon") {
			continue
		}
		local item = {}
		item.attributes <- []
		item.weight <- 1.0
		if (kv.GetString().len() > 0) {
			item.name <- kv.GetString()
		} else {
			item.name <- kv.GetKeyString("Name")
			item.index <- kv.GetKeyInt("Index")
			item.classname <- kv.GetKeyString("Classname")
			local weight = kv.FindKey("Weight")
			if (weight != null)
			{
				item.weight <- weight.GetFloat()
			}
			local attrs = kv.FindKey("Attributes")
			if (attrs != null) {
				for (local attr = attrs.GetFirstSubKey(); attr != null; attr = attr.GetNextKey()) {
					local attr_obj = {}
					attr_obj.name <- attr.GetName()
					attr_obj.value <- attr.GetFloat()
					item.attributes.append(attr_obj)
				}
			}
		}
		

		arr.append(item)
	}

	local section = {
		options = arr,
		global_attributes = []
	}

	local attr_kv = weapons_kv.FindKey("SharedAttributes")
	if (attr_kv != null) {
		for (local attr = attr_kv.GetFirstSubKey(); attr != null; attr = attr.GetNextKey())
		{
			local attr_obj = {}
			attr_obj.name <- attr.GetName()
			attr_obj.value <- attr.GetFloat()
			section.global_attributes.append(attr_obj)
		}
	}

	return section
}

function LoadWeaponsFromKV(kv) {
	local weapons = {}

	local primary = kv.FindKey("Primary")

	if (primary != null) {
		weapons.primary <- LoadWeaponSectionFromKV(primary)
	} else {
		weapons.primary <- null
	}

	local secondary = kv.FindKey("Secondary")
	if (secondary != null) {
		weapons.secondary <- LoadWeaponSectionFromKV(secondary)
	} else {
		weapons.secondary <- null
	}

	local melee = kv.FindKey("Melee")
	if (melee != null) {
		weapons.melee <- LoadWeaponSectionFromKV(melee)
	} else {
		weapons.melee <- null
	}

	return weapons
}

function AppendAttributesToArray(kv_in, ls)
{
	for (local kv = kv_in.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
	{
		local attr = {}
		attr.name <- kv.GetName()
		attr.value <- kv.GetFloat()
		ls.append(attr)
	}
}

function LoadDifficultyOverlay(config) {
	local diff = {}

	local attrs_kv = config.FindKey("Attributes")
	diff.attributes <- []
	if (attrs_kv != null)
	{
		for (local kv = attrs_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
		{
			local attr = {}
			attr.name <- kv.GetName()
			attr.value <- kv.GetFloat()
			diff.attributes.append(attr)
		}
	}
	local pattrs_kv = config.FindKey("PlayerAttributes")
	diff.player_attributes <- []
	if (pattrs_kv != null)
	{
		for (local kv = pattrs_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
		{
			local attr = {}
			attr.name <- kv.GetName()
			attr.value <- kv.GetFloat()
			diff.player_attributes.append(attr)
		}
	}
	diff.cvars <- {}
	local cvars_kv = config.FindKey("Cvars")
	if (cvars_kv != null)
	{
		for (local kv = cvars_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
		{
			diff.cvars[kv.GetName()] <- kv.GetString()
		}
	}
	local wattrs_kv = config.FindKey("WeaponAttributes")
	diff.weapon_attributes <- { melee = [], secondary = [], primary = [] }
	if (wattrs_kv != null)
	{
		local melee_kv = wattrs_kv.FindKey("Melee")
		if (melee_kv != null)
		{
			AppendAttributesToArray(melee_kv, diff.weapon_attributes.melee)
		}
		local primary_kv = wattrs_kv.FindKey("Primary")
		if (primary_kv != null)
		{
			AppendAttributesToArray(primary_kv, diff.weapon_attributes.primary)
		}
		local secondary_kv = wattrs_kv.FindKey("Secondary")
		if (secondary_kv != null)
		{
			AppendAttributesToArray(secondary_kv, diff.weapon_attributes.secondary)
		}
	}

	

	return diff
}

function LoadConfig() {
	local config = FileToKeyValues("tf2c_engipve.cfg")
	if (config == null) {
		throw "No tf2c_engipve.cfg in vscript_io!"
	}
	local names = config.FindKey("Names")
	local names_ls = []
	if (names != null) {
		for (local kv = names.GetFirstSubKey(); kv != null; kv = kv.GetNextKey()) {
			names_ls.append(kv.GetString())	
		}
	} else {
		names_ls = null
	}
	local difficulty = config.GetKeyInt("Difficulty")
	local clazz = config.GetKeyString("Class")

	local attributes_kv = config.FindKey("Attributes")
	local attributes = []
	if (attributes_kv != null) {
		for (local kv = attributes_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey()) {
			local attr = {}
			attr.name <- kv.GetName()
			attr.value <- kv.GetFloat()
			attributes.append(attr)
		}
	}

	local weapons_kv = config.FindKey("Weapons")
	local weapons = null
	if (weapons_kv != null) {
		weapons = LoadWeaponsFromKV(weapons_kv)
	} else {
		weapons = {
			primary = null,
			secondary = null,
			melee = null
		}
	}
	
	local diff_kv = config.FindKey("DifficultyLevels")
	local difficulty_order = []
	local diffs = {}
	if (diff_kv != null) {
		for (local kv = diff_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
		{
			local diff = LoadDifficultyOverlay(kv)
			difficulty_order.append(kv.GetName())
			diffs[kv.GetName().tolower()] <- diff
		}
	}
	if (!("normal" in diffs)) {
		diffs.normal <- {cvars = {}, attributes = [], weapon_attributes = { melee = [], secondary = [], primary = [] }}
		difficulty_order.append("Normal")
	}

	local counts = {}
	local count_order = []
	local counts_kv = config.FindKey("BotCounts")
	if (counts_kv != null)
	{
		for (local kv = counts_kv.GetFirstSubKey(); kv != null; kv = kv.GetNextKey())
		{
			local value = kv.GetInt()
			counts[kv.GetName().tolower()] <- value
			count_order.append(kv.GetName())
		}
	}
	if (!("normal" in counts))
	{
		counts.normal <- 32
		count_order.append("Normal")
	}



	return {
		bot_class = clazz,
		bot_counts = counts,
		bot_counts_order = count_order,
		bot_difficulty = difficulty,
		weapons = weapons,
		attributes = attributes,
		names = names_ls,
		difficulties = diffs,
		difficulty_order = difficulty_order,
	}
}

function ApplyConfig(config)
{
	Convars.SetStr("tf_bot_force_class", config.bot_class)
	Convars.SetBool("tf_bot_keep_class_after_death", true)
	Convars.SetBool("tf_bot_reevaluate_class_in_spawnroom", false)
	Convars.SetBool("tf_bot_auto_vacate", false)
	Convars.SetInt("tf_bot_quota", config.bot_counts["normal"])
	Convars.SetInt("tf_bot_difficulty", config.bot_difficulty)
	Convars.SetBool("mp_disable_respawn_times", true)
	Convars.SetInt("mp_teams_unbalance_limit", 0)
	Convars.SetInt("tf_bot_max_teleport_entrance_travel", -1)
	// force blue
	Convars.SetInt("mp_humans_must_join_team", 1)
	Convars.SetBool("mp_scrambleteams_auto", false)
	// disable ragdolls (OH MY PC!!!!!)
	Convars.SetInt("g_ragdoll_maxcount", 0)
	Convars.SetInt("tf_dropped_weapon_lifetime", 0)
	// YOU KNOW WHY.
	Convars.SetBool("tf2c_bot_random_loadouts", false)
	Convars.SetInt("mp_timelimit", 0)
}
