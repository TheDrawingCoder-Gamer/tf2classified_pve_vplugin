// This is BASED on rock the upgrades, which is BASED on freaky fair
// Changes: we no longer use the menu included with the game - this means we don't need to deal with the BS wrt that

// THIS MORE OR LESS COMPLETELY EXCLUDES FREAKY FAIR AS AN OPTION!!!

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

// LOL
::PVE_Upgrades <- this

IncludeScript("tfe_common/game_menu_controller")
IncludeScript("include/chatlib")

::UpgradeFile <- {}
::Bank <- {}
::Slots <- {}

IncludeScript("tfe_upgrades/upgrade_file", UpgradeFile)
IncludeScript("tfe_upgrades/bank", Bank)
IncludeScript("tfe_upgrades/slots", Slots)

UpgradeFile.LoadUpgrades()
local Transaction = Bank.Transaction

local MAX_CLIENTS = MaxClients().tointeger()

const MAX_WEAPONS = 8
const UPGRADE_EVENT_LISTENER = "TF2CEngiPVE_Upgrades"
const CONTEXT_MENU_THINK = "TF2C_PVE_Upgrades_Menu_Think"
const DEFAULTPRINTCOLOUR = "\x07FFFFFF"
const EFFECTPRINTCOLOUR = "\x07FFD700"
const REDPRINTCOLOUR = "\x07FF3F3F"
const BLUPRINTCOLOUR = "\x0799CCFF"

const DIRECT_PAYMENT_SOUND = "vo/halloween_merasmus/hall2015_reward_01.mp3"
const BONUS_PAYMENT_SOUND = "vo/mvm_bonus01.mp3"
const CANT_USE_CANTEEN_SOUND = "replay/cameracontrolerror.wav"

const TF_SLOT_PRIMARY = 0
const TF_SLOT_SECONDARY = 1
const TF_SLOT_MELEE = 2
const TF_SLOT_PDA = 3
const TF_SLOT_PDA2 = 4

const CANTEEN_CONTENTS_ATTRIBUTE = "tf2c pve canteen contents"

const SPOOFVALUE = 69420

const C_DEATH_BONUS = "tf2c_hupg_death_bonus"
const C_OBJECT_BONUS = "tf2c_hupg_object_bonus"
const C_ASSIST_RATIO = "tf2c_hupg_assist_ratio"
const C_MEDIC_ASSIST_RATIO = "tf2c_hupg_medic_assist_ratio"
const C_AUTO_YER_ENABLED = "tf2c_hupg_auto_yer_enabled"
const C_AUTO_YER_FULL_CLOAK = "tf2c_hupg_auto_yer_full_cloak"

Convars.RegisterConvar(C_DEATH_BONUS, "25", "Amount to reward per kill", 0)
Convars.RegisterConvar(C_OBJECT_BONUS, "10", "Amount to reward per object destroyed", 0)
Convars.RegisterConvar(C_ASSIST_RATIO, "0.5", "When a non-medic player is given the assist, multiply the bonus by this", 0)
Convars.RegisterConvar(C_MEDIC_ASSIST_RATIO, "0.75", "When a medic is given the assist, multiply the bonus by this", 0)
Convars.RegisterConvar(C_AUTO_YER_ENABLED, "1", "Auto YER: Makes all spy knifes disguise on backstab", 0)
Convars.RegisterConvar(C_AUTO_YER_FULL_CLOAK, "1", "If Auto YER is enabled, also makes disguising need (and consume) a full cloak meter", 0)

CANTEENNOISERANGE <- 1024

AdminTests <- {}
IncludeScript("tfe_inc/admin_tests", AdminTests)
VoteCommon <- {}
IncludeScript("tfe_common/vote_common", VoteCommon)

// SCUFFED AF!
// When we're completely resetting a player, there's no need to resupply on each invidiual upgrade.
delay_resupply <- false

function DebugPrint(message)
{
    if (GetDeveloperLevel() > 0)
    {
        printl(message)
    }
}

local function GetWeaponID(weapon)
{
    return NetProps.GetPropInt(weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex")
}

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

// Map[Int (weaponid), Map[String (attribute name), Float|Array[Float]]]
local default_attributes = {}


UpgradeFile.Upgrade.BaseLevelsFor <- function(weapon)
{
    local base_value = this.base_value
    try
    {
        local wid = GetWeaponID(weapon)
        // EAFP, if we're a player we end up throwing here so NO HARM NO FOUL!
        local value = default_attributes[wid][this.attribute]
        if (typeof value == "array")
        {
            base_value = value
        }
        else
        {
            base_value = [value]
        }
    } catch (e) {}
    return base_value
}

UpgradeFile.Upgrade.ActualLevels <- function(weapon)
{
    local values = this.BaseLevelsFor(weapon)
    if (values == this.base_value)
        return this.levels
    
    local upward = this.increment[0] > 0
    if ((upward && values[0] >= this.cap[0]) || (!upward && values[0] <= this.cap[0]))
    {
        // we're outside the cap, so we actually have no way to improve this
        return 0
    }
    local levels = 0
    local inc = this.increment[0]
    local cap = this.cap[0]
    local bv = values[0]
    if (upward)
    {
        while (bv < cap)
        {
            bv += inc
            levels += 1
        }
    }
    else
    {
        while (bv > cap)
        {
            bv += inc
            levels += 1
        }
    }
    // If a weapon is so trashed in one stat that our upgrades would be unable to meet the cap, keep the normal cap
    if (levels > this.levels)
        return this.levels
    return levels
}

// Enable/Disable Handling (BARE BONES RN!)

enum UpgradeState
{
    unset,
    initial,
    enabled_by_map,
    enabled_by_script,
    disabled_by_script
}

upgrade_state <- UpgradeState.unset

// FUCKED!
// Returns the name _from the weapon class definition file_, so for tf2c_weapon_taser it returns the scripts/tf2c_weapon_taser file
// Because FUCK YOU THATS WHY
local function GetWeaponName(weapon)
{
    local name = weapon.GetName()
    local loc_name = Localize.GetTokenAsUTF8(name)
    if (loc_name != null)
        return loc_name
    return name
}


local function TestUpgradeState()
{
    local gamerules = Entities.FindByClassname(null, "tf_gamerules")
    if (NetProps.GetPropInt(gamerules, "m_nForceUpgrades") == 2)
    {
        upgrade_state = UpgradeState.enabled_by_map
    } else {
        upgrade_state = UpgradeState.initial
    }
}


// Are any form of upgrades present? (MvM OR our custom system)
function UpgradesPresent()
{
    switch (upgrade_state)
    {
        case UpgradeState.enabled_by_map:
            if (GetMapName() == "supertest")
            {
                DebugPrint("Since we're on supertest, we're pretending the map doesn't have MvM upgrades enabled")
                return false
            }
        case UpgradeState.enabled_by_script:
            return true
    }
    return false
}

function UpgradesEnabled()
{
    return upgrade_state == UpgradeState.enabled_by_script
}

function EnableUpgrades(player = null)
{
    if (UpgradesPresent())
    {
        if (player != null)
        {
            ClientPrint(player, HUD_PRINTTALK, "Upgrades already enabled!")
        }
        printl("Upgrades are present, not reenabling them!")
        return false
    }
    upgrade_state = UpgradeState.enabled_by_script
    // for disposable sentries, and possible some other BS
    ForceEnableUpgrades(2)

    BuildUpgradeStation()
    return true
}

function DisableUpgrades(player = null)
{
    if (upgrade_state == UpgradeState.enabled_by_map)
    {
        if (player != null)
        {
            ClientPrint(player, HUD_PRINTTALK, "ON FREAKY FAIR!!! ABSOLUTELY NOT TOUCHING THAT!")
        }
        printl("NOT DEALING WITH FREAKY FAIR BS, NOT DISABLING UPGRADES ON FREAKY FAIR")
        return false
    }
    if (!UpgradesPresent()) {
        if (player != null)
        {
            ClientPrint(player, HUD_PRINTTALK, "Upgrades already disabled!")
        }
        return false
    }
    
    upgrade_state = UpgradeState.disabled_by_script
    ForceEnableUpgrades(0)
    RevokeAllPlayerUpgrades(true)
    for (local i = 1; i <= MAX_PLAYERS; i++)
    {
        local player = EntIndexToHScript(i)
        if (player != null && player.IsValid() && (player instanceof CTFPlayer))
        {
            CloseMenuFor(player)
        }
    }
    return true
}

// tel aviv impressed
function BuildUpgradeStation()
{
    if (Entities.FindByClassname(null, "func_upgradestation") != null)
        return
    SpawnEntityFromTable("func_upgradestation", {
        origin = Vector(0, 0, 0)
    })
}

// PLAYER DOOHICKEYS
function GetPlayerName(player)
{
    return NetProps.GetPropString(player, "m_szNetname")
}

function CreatePlayerScriptScopeAndVariables(player)
{
    player.ValidateScriptScope()
    player.GetScriptScope().current_effect <- "none"
    player.GetScriptScope().is_in_effect <- false
    player.GetScriptScope().button_timeout <- 0.0
    player.GetScriptScope().last_buttons <- 0
    player.GetScriptScope().current_canteen <- "none"
    // tel aviv impressed
    player.GetScriptScope().ResetEffect <- ResetEffectOnPlayer
}

/** 
 * @type {function}
 * @param {CTFPlayer} player
 */
function ResupplyPlayerNoRefill(player)
{
    local cur_health = player.GetHealth()
    local is_at_max = cur_health >= player.GetMaxHealth()
    player.Regenerate(false)
    if (cur_health < player.GetMaxHealth() && !is_at_max)
    {
        player.SetHealth(cur_health)
    }
}



local function GetPlayerWeapons(player, includeWearables = false)
{
    local weapons = []
    for (local i = 0; i < MAX_WEAPONS; i++)
    {
        local weapon = NetProps.GetPropEntityArray(player, "m_hMyWeapons", i)
        if (weapon == null)
            continue
        weapons.push(weapon)
    }
    if (includeWearables)
    {
        for (local wearable = player.FirstMoveChild(); wearable != null; wearable = wearable.NextMovePeer())
        {
            if (Slots.IsEquippedAsWeapon(wearable))
            {
                weapons.push(wearable)
            }
        }
    }

    return weapons
}

local function GetWeapons(player)
{
    local is_spy = player.GetPlayerClass() == TF_CLASS_SPY
    local primary = null
    local secondary = null
    local melee = null
    local pda = null
    local weapons = GetPlayerWeapons(player, true)
    foreach (weapon in weapons)
    {
        switch (Slots.GetSlot(weapon))
        {
            case TF_SLOT_PRIMARY:
                primary = weapon
                break
            case TF_SLOT_SECONDARY:
                secondary = weapon
                break
            case TF_SLOT_MELEE:
                melee = weapon
                break
            case TF_SLOT_PDA:
                if (!is_spy)
                {
                    pda = weapon
                }
                break
            case TF_SLOT_PDA2:
                if (is_spy)
                {
                    pda = weapon
                }
                break
            default:
            // fallthrough that does nothing
        }
    }
    return {
        primary = primary,
        secondary = secondary,
        melee = melee,
        pda = pda
    }
}

local function SelectPlayersByTeam(team, opts = {})
{
    local no_bots = "no_bots" in opts ? opts.no_bots : true
    local matching = []
    for (local i = 1; i <= MAX_CLIENTS; i++)
    {
        local player = EntIndexToHScript(i)
        if (player != null && player.IsValid() && (player instanceof CTFPlayer))
        {
            if (no_bots && IsPlayerABot(player))
                continue
            if (team == -1 || player.GetTeam() == team)
            {
                matching.append(player)
            }
        }
    }
    return matching
}


local function FindPlayersByName(name, opts = {})
{
    local no_bots = "no_bots" in opts ? opts.no_bots : true
    // trailing * :eyes:
    local search_str = name + "*"
    local matching = []
    for (local i = 1; i <= MAX_CLIENTS; i++)
    {
        local player = EntIndexToHScript(i)
        if (player != null && player.IsValid() && (player instanceof CTFPlayer))
        {
            if (no_bots && IsPlayerABot(player))
                continue
            // hope the C++ arg order matches LOL!
            if (Matcher_NamesMatch(search_str, GetPlayerName(player)))
            {
                matching.append(player)
            }
        }
    }
    return matching
}

local function FindSinglePlayerByName(name, opts = {})
{
    local matching = FindPlayersByName(name, opts)
    if (matching.len() == 1)
    {
        return matching[0]
    }
    return null
}

local function UnambiguousFindPlayers(name, opts = {})
{
    switch (name.tolower())
    {
        case "@blue":
        case "@blu":
            return SelectPlayersByTeam(TF_TEAM_BLUE, opts)
        case "@red":
            return SelectPlayersByTeam(TF_TEAM_RED, opts)
        case "@yellow":
        case "@ylw":
            return SelectPlayersByTeam(5, opts)
        case "@grn":
        case "@green":
            return SelectPlayersByTeam(4, opts)
        case "@all":
            return SelectPlayersByTeam(-1, opts)
        default:
            // intentionally passing the normal, non-case-modified string
            local res = FindSinglePlayerByName(name, opts)
            if (res == null)
            {
                return []
            }
            return [res]
    }
}

// UTIL
local function ZipWith(arrs, cb)
{
    local i = 0
    while (true)
    {
        local values = array(arrs.len() + 1)
        values[0] = this
        foreach (k, arr in arrs)
        {
            if (i >= arr.len())
            {
                return
            }
            values[k + 1] = arr[i]
        }
        yield cb.acall(values)
        i += 1
    }
}

local function Join(arr, with)
{
    if (arr.len() == 0)
    {
        return ""
    } else {
        return arr.slice(1).reduce(@(pre, cur) pre + with + cur.tostring(), arr[0].tostring())
    }
}




// UPGRADE DOOHICKEYS

// #region canteen
// freaky region....


// ???
local ReverseCanteenType = [
    "none",
    "kritz",
    "uber",
    "ammo",
    "engi_quickbuild"
]


local function GetCanteenTypeID(name)
{
    return ReverseCanteenType.find(name)
}

function GetPlayerCanteen(player)
{
    local kind = player.GetScriptScope().current_canteen
    if (kind == "none")
        return null
    else
        return UpgradeFile.canteen_options_map[kind]
}

local function SimpleCanteenMessage(name, article = "a")
{
    return " has used " + article + " " + EFFECTPRINTCOLOUR + name + DEFAULTPRINTCOLOUR + " Canteen"
}

// freaky fair hours
local canteen_table = {
    kritz = {name = "Crit Boost", message = SimpleCanteenMessage("KRITZ")},
    uber = {name = "ÜberCharge", message = SimpleCanteenMessage("ÜBER", "an")},
    ammo = {name = "Ammo Refill", message = SimpleCanteenMessage("AMMO REFILL", "an")},
    engi_quickbuild = { name = "Instabuild", message = SimpleCanteenMessage("INSTABUILD", "an")}
}

local effects_table = {
    kritz = {
        behavior = function(params) { params.player.AddCondEx(TF_COND_CRITBOOSTED_USER_BUFF, params.duration, params.player) },
        reset_behavior = function(_params) {},
        requirements_check = @(_p) true,
        duration = 10,
        instant = false,
        message = "",
        player_tlk = "",
        sounds_on_use = ["weapons/weapon_crit_charged_off.wav"]
    },
    uber = {
        behavior = function(params) { params.player.AddCondEx(TF_COND_INVULNERABLE_USER_BUFF, params.duration, params.player) },
        reset_behavior = function(_params) {},
        requirements_check = @(_p) true,
        duration = 10,
        instant = false,
        message = "",
        player_tlk = "",
        sounds_on_use = ["player/invulnerable_on.wav"]
    },
    ammo = {
        behavior = function(params) { params.player.AddCustomAttribute("refill_ammo", 1, params.duration) },
        reset_behavior = function(_params) {},
        requirements_check = @(_p) true,
        duration = 5,
        // If instant is true, then duration multipliers won't apply since it acts more like a timeout
        instant = true,
        message = "",
        player_tlk = "",
        sounds_on_use = ["weapons/dispenser_generate_metal.wav"]
    },
    engi_quickbuild = {
        behavior = function(params) {
                params.player.AddCustomAttribute("building instant upgrade", 1, params.duration)
        },
        reset_behavior = function(_params) {},
        requirements_check = @(_p) true,
        duration = 5,
        instant = true,
        message = "",
        player_tlk = "",
        sounds_on_use = []
    }
}

local function GetCanteenKind(player)
{
    local class_entry = Bank.GetClassEntry(player)
    return class_entry.canteen_effect
}

local function GetCanteenName(kind)
{
    return canteen_table[kind].name
}


local function GetPotionEffect(player, canteen_type)
{
    local effect_type = canteen_type
    if (effect_type == "none")
        return "none"
    if (effects_table[effect_type].requirements_check(player) == false) {
        return "none"
    }
    return effect_type
}


function GiveNegativeCanteenUseFeedback(player)
{
    EmitSoundEx({
        sound_name = CANT_USE_CANTEEN_SOUND,
        origin = player.GetCenter(),
        entity = player,
        filter_type = RECIPIENT_FILTER_SINGLE_PLAYER
    })
}


function ApplyEffectOnPlayer(player, effect)
{
    local c_info = GetPlayerCanteen(player)
    if (c_info == null)
    {
        DebugPrint("Somehow got into apply effect with a null canteen, using defaults")
        c_info = { max_charges = 3, duration_ratio = 1.0 }
    }
    local effect_entry = effects_table[effect]
    local params = { player = player, duration = effect_entry.duration * c_info.duration_ratio }

    effect_entry.behavior(params)

    local sound = effect_entry.sounds_on_use.len() > 0 ? effect_entry.sounds_on_use[RandomInt(0, effect_entry.sounds_on_use.len() - 1)] : ""
    if (sound != "")
    {
        for(local noise_recipient; noise_recipient = Entities.FindByClassnameWithin(noise_recipient, "player", player.GetOrigin(), CANTEENNOISERANGE);)
        {
            EmitSoundEx({
                sound_name = sound,
                origin = player.GetCenter(),
                entity = noise_recipient,
                filter_type = RECIPIENT_FILTER_SINGLE_PLAYER
            })
        }
    }

    if (effect_entry.player_tlk != "") {
        player.AcceptInput("SpeakResponseConcept", effect_entry.player_tlk + " randomnum:100", null, null)
    }

    player.GetScriptScope().is_in_effect = true
    player.GetScriptScope().current_effect = effect
    // tel aviv impressed
    EntFireByHandle(player, "CallScriptFunction", "ResetEffect", effect_entry.duration, player, null)
    
}

// tel aviv impressed
function ResetEffectOnPlayer()
{
    local effect = activator.GetScriptScope().current_effect
    local effect_entry = effects_table[effect]
    local params = {player = activator, duration = effect_entry.duration}
    effect_entry.reset_behavior(params)
    activator.GetScriptScope().is_in_effect = false
    activator.GetScriptScope().current_effect = "none"
}

function ResetAllEffectsOnPlayer(player)
{
    foreach (effect, entry in effects_table)
    {
        entry.reset_behavior({player = player, duration = 0})
    }
    player.GetScriptScope().is_in_effect = false
    player.GetScriptScope().current_effect = "none"
}
// #endregion

local function GetBuilder(obj)
{
    return NetProps.GetPropEntity(obj, "m_hBuilder")
}

local function GetUpgradeString(weapon, upgrade, level)
{
    local base_value = upgrade.BaseLevelsFor(weapon)
    local vs = []
    foreach (v in ZipWith([base_value, upgrade.increment], @(bv, i) bv + i * level))
        vs.append(v);
    return Join(vs, " ")
}

const UPGRADES_KEY = "TF2C_PVE_has_upgrades"

const YER_KEY = "TF2C_HUPG_AUTO_YER_is_applied"

local function HasUpgrades(entity)
{
    entity.ValidateScriptScope()
    return UPGRADES_KEY in entity.GetScriptScope()
}

local function IsYERApplied(entity)
{
    entity.ValidateScriptScope()
    return YER_KEY in entity.GetScriptScope()
}

local function SetUpgrade(self, func_str, func_f, upgrade, level)
{
    if (upgrade.needs_string)
    {
        local v = GetUpgradeString(self, upgrade, level)
        func_str.call(self, upgrade.attribute, v)
    } else {
        local v = GetUpgradeString(self, upgrade, level).tofloat()
        func_f.call(self, upgrade.attribute, v, 0)
    }
}

const DEFAULT_OBJ_MAX_HEALTH = 150
const MINI_STARTING_HEALTH = 100
const OBJ_LEVEL_HEALTH_MULTIPLIER = 1.2
local obj_max_healths = {
    // LOL
    obj_jumppad = 90,
}

local function EngyGetMaxHealthForCurrentLevel(player, obj)
{
    // SCUFFED AF!
    local base_max_health = DEFAULT_OBJ_MAX_HEALTH
    local is_mini = NetProps.GetPropBool(obj, "m_bMiniBuilding")
    if (obj.GetClassname() in obj_max_healths)
    {
        base_max_health = obj_max_healths[obj.GetClassname()]
    } else if (is_mini)
    {
        base_max_health = MINI_STARTING_HEALTH
    }
    local obj_level = NetProps.GetPropInt(obj, "m_iUpgradeLevel")
    local max_health = base_max_health
    if (player != null)
    {
        // god is good
        max_health = (max_health * player.CallAttributeHook("mult_engy_building_health", 1.0)).tointeger()
    }
    if (!is_mini && obj_level > 1)
    {
        local mult = pow(OBJ_LEVEL_HEALTH_MULTIPLIER, obj_level - 1)
        max_health = (max_health * mult).tointeger()
    }
    return max_health
}

local function ForceSetUpgrade[this](player, weapon, upgrade, level)
{
    if (weapon != null)
    {
        local old_level = Bank.CurrentLevel(player, weapon, upgrade)
        weapon.ValidateScriptScope()
        weapon.GetScriptScope()[UPGRADES_KEY] <- true
        if (level > 0)
        {
            SetUpgrade(weapon, weapon.AddAttributeString, weapon.AddAttribute, upgrade, level)
        } else {
            // k
            SetUpgrade(weapon, weapon.AddAttributeString, weapon.AddAttribute, upgrade, 0)
            local wid = GetWeaponID(weapon)
            // if da attrib isnt specified then remove it so it doesnt show up in UI
            if (!(wid in default_attributes) || !(upgrade.attribute in default_attributes[wid]))
                weapon.RemoveAttribute(upgrade.attribute)
        }
        // hardcoding for select attributes
        switch (upgrade.attribute)
        {
            case "engy disposable sentries":
                if (old_level > level)
                {
                    // need to nuke all previous disposable sentries to prevent sadness
                    for (local obj; obj = Entities.FindByClassname(obj, "obj_sentrygun");)
                    {
                        if (!obj.IsValid())
                            continue
                        if (GetBuilder(obj) != player)
                            continue
                        if (!NetProps.GetPropBool(obj, "m_bDisposableBuilding"))
                            continue
                        EntFireByHandle(obj, "RemoveHealth", "999", 0, null, null)
                    }
                }
                break
            case "engy building health bonus":
                for (local obj; obj = Entities.FindByClassname(obj, "obj_*");)
                {
                    if (!obj.IsValid())
                        continue
                    if (GetBuilder(obj) != player) {
                        continue
                    }
                    if (obj.GetClassname() == "obj_attachment_sapper")
                        continue
                    // This means the engi will need to repair their buildings after upping the level of this upgrade, which imo is a fine tradeoff
                    local max_health = EngyGetMaxHealthForCurrentLevel(player, obj)
                    local old_health = obj.GetHealth()
                    // HACK! Instead of doing obj.SetMaxHealth, we do this so that we don't get a weird bug where
                    // wrench hits wont repair the building 
                    obj.AcceptInput("SetHealth", max_health.tostring(), null, null)
                    if (old_health <= max_health)
                    {
                        obj.AcceptInput("RemoveHealth", (max_health - old_health).tostring(), null, null)
                    }
                    
                }
                break
        }
    } else {
        if (level > 0)
        {
            SetUpgrade(player, player.AddCustomAttributeString, player.AddCustomAttribute, upgrade, level)
        } else {
            SetUpgrade(player, player.AddCustomAttributeString, player.AddCustomAttribute, upgrade, 1)
            player.RemoveCustomAttribute(upgrade.attribute)
        }
    }
    if (!delay_resupply)
    {
        ResupplyPlayerNoRefill(player)
    }
}

function TrySetLevel(player, weapon, upgrade, level)
{
    if (!Bank.SelectUpgrade(player, weapon, upgrade, level))
    {
        return false
    }
    ForceSetUpgrade(player, weapon, upgrade, level)
    return true
}

/** 
 * @type {function}
 * @param {CTFPlayer} player
 */
function RevokeAllUpgradesFrom(player, refund = false)
{
    delay_resupply = true
    local weapons = GetWeapons(player)
    local balance = null
    if (refund)
    {
        local account = Bank.GetAccountForPlayer(player)
        if (account != null)
        {
            balance = account.balance
        }
    }
    foreach (upgrade in UpgradeFile.upgrades.player_upgrades)
    {
        ForceSetUpgrade(player, null, upgrade, 0)
    }
    foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
    {
        foreach (_, weapon in weapons)
        {
            if (weapon != null)
            {
                ForceSetUpgrade(player, weapon, upgrade, 0)
            }
        }
    }
    delay_resupply = false
    // does it matter?
    player.Regenerate(false)
    Bank.ResetAccount(player)


    if (balance != null)
    {
        local account = Bank.GetAccountForPlayer(player)
        account.balance = balance
    }
    Bank.ApplyCurrencyToPlayer(player)
}

function RevokeAllPlayerUpgrades(refund = false)
{
    for (local player; player = Entities.FindByClassname(player, "player");)
    {
        if (player.IsValid()) {
            RevokeAllUpgradesFrom(player, refund)
        }
    }
}

// MENUS
function ShowLevelsMenu(player, weapon, upgrade, title)
{
    local cost = upgrade.GetCost(player, weapon)
    local opts = ["Remove 1", format("Add 1 for $%d", cost), "Return", "Close"]
    local closeBtn = 3
    local level = Bank.CurrentLevel(player, weapon, upgrade)
    local cap = upgrade.ActualLevels(weapon)
    local cb = function[this](idx)
    {
        
        if (idx >= 0 && idx < 2)
        {
            local new_level = idx == 0 ? level - 1 : level + 1
            if (new_level > cap)
            {
                ClientPrint(player, HUD_PRINTTALK, "Already at max level!")
            }
            else if (new_level < 0)
            {
                ClientPrint(player, HUD_PRINTTALK, "Already disabled!")
            }
            else if (TrySetLevel(player, weapon, upgrade, new_level))
            {
                ClientPrint(player, HUD_PRINTTALK, 
                    format("%s one level %s %s! (now level %d, Balance %d)",
                    idx == 0 ? "Removed" : "Added",
                    idx == 0 ? "from" : "to",
                    upgrade.display,
                    new_level,
                    Bank.Balance(player))
                )
            } else {
                ClientPrint(player, HUD_PRINTTALK, format("Not enough money to upgrade %s (need $%d, have $%d)", upgrade.display, cost, Bank.Balance(player)))
            }
            ShowLevelsMenu(player, weapon, upgrade, title)
            return
        }
        if (idx != closeBtn)
        {
            if (weapon == null) {
                ShowPlayerMenu(player)
            } else {
                ShowWeaponSubMenu(player, weapon, title)
            }
        }
    }
    local menu = GameMenu(format("%s bal: $%d, cur lvl: %d/%d", upgrade.display, Bank.Balance(player), level, cap), opts, cb)
    menu.show_to(player)
}



function ShowPlayerMenu(player)
{
    local opts = []
    /** @type {[null|table]} */
    local upgrades = []
    foreach (upgrade in UpgradeFile.upgrades.player_upgrades)
    {
        if (!upgrade.CanApplyTo(player, null))
        {
            continue
        }
        opts.append(format("%s (cur: %d/%d) $%d", upgrade.display, Bank.CurrentLevel(player, null, upgrade), upgrade.levels, upgrade.GetCost(player, null)))
        upgrades.append(upgrade)
    }
    local title = format("Player Upgrades bal $%d", Bank.Balance(player))
    local cb = function[this](idx)
    {
        if (idx < 0)
        {
            ShowUpgradeMenu(player)
            return
        } else 
        {
            local upgrade = upgrades[idx]
            ShowLevelsMenu(player, null, upgrade, null)
        }
        
        
    }
    // override page len because the FUCKING MENU HAS A BYTE SIZE LIMIT OF ~236!!!!!!!!
    local menu = PaginatedGameMenu(title, opts, cb, { close_name = "Return", page_len = 4 })
    menu.show_to(player)
}

function ShowWeaponSubMenu(player, weapon, titleIn)
{
    local opts = []
    /** @type {[null|table]} */
    local upgrades = []
    foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
    {
        if (!upgrade.CanApplyTo(player, weapon))
            continue
        local cap = upgrade.ActualLevels(weapon)
        // if we can't add no more don't bother showing it
        if (cap == 0)
            continue
        opts.append(format("%s (cur: %d/%d) $%d", upgrade.display, Bank.CurrentLevel(player, weapon, upgrade), cap, upgrade.GetCost(player, weapon)))
        upgrades.append(upgrade)
    }
    local slot_name = titleIn
    //slot_name = GetWeaponName(weapon)
    local title = format("%s Upgrades $%d", slot_name, Bank.Balance(player))
    local cb = function[this](idx)
    {
        if (idx < 0)
        {
            ShowUpgradeMenu(player)
            return
        } /*else if (idx == 0) {
            local upgrades_strs = ["Weapon Upgrades:"]
            foreach (upgrade in upgrades.slice(1))
            {
                local lvl = Bank.CurrentLevel(player, weapon, upgrade)
                if (lvl == 0)
                {
                    upgrades_strs.append(upgrade.display + ": Disabled")
                } else {
                    upgrades_strs.append(upgrade.display + ": Level " + lvl)
                }
            }
            ClientPrint(player, HUD_PRINTTALK, Join(upgrades_strs, "\n"))
            ShowWeaponSubMenu(player, weapon)
        } */else {
            local upgrade = upgrades[idx]
            ShowLevelsMenu(player, weapon,upgrade, titleIn)
        }
        
    }
    local menu = PaginatedGameMenu(title, opts, cb, { close_name = "Return", page_len = 4 })
    menu.show_to(player)
}

function RefundCanteenForPlayer(player)
{
    local class_entry = Bank.GetClassEntry(player)
    local current = class_entry.canteen_effect
    
    local charges = class_entry.canteen_charges
    if (current == "none" || charges == 0)
    {
        return
    }
    local current_display = GetCanteenName(current)
    local cost = UpgradeFile.upgrades.canteen_infos[current] * charges
    ClientPrint(player, HUD_PRINTTALK, format("Refunding charges of %s (got $%d back)", current_display, cost))
    class_entry.used -= cost
    class_entry.canteen_charges = 0
    class_entry.canteen_effect = "none"

}

function ShowCanteenLevelsMenu(player, effect)
{
    
    local display_name = GetCanteenName(effect)
    local class_entry = Bank.GetClassEntry(player)
    local c_info = GetPlayerCanteen(player)
    if (c_info == null)
    {
        DebugPrint("Player got into canteen levels menu without a canteen?")
        return
    }
    local cost = (UpgradeFile.upgrades.canteen_infos[effect].cost * c_info.cost_multiplier).tointeger()
    local opts = ["Remove 1", format("Add 1 for $%d", cost), "Return", "Close"]
    local returnBtn = 2
    local closeBtn = 3
    local current = GetCanteenKind(player)
    local level = effect == current ? class_entry.canteen_charges : 0
    local cb = function[this](idx)
    {
        
        switch (idx)
        {
            case 0:
                if (level == 0)
                {
                    ClientPrint(player, HUD_PRINTTALK, "Already out of charges!")
                } else {
                    class_entry.canteen_charges = level - 1
                    class_entry.canteen_effect = "none"
                    class_entry.used -= cost
                    Bank.ApplyCurrencyToPlayer(player)
                    ClientPrint(player, HUD_PRINTTALK, format("Removed one charge from Canteen (now have %d charge(s), balance $%d)", level - 1, Bank.Balance(player)))
                }
                break
            case 1:
                
                if (level == c_info.max_charges)
                {
                    ClientPrint(player, HUD_PRINTTALK, "Already at max charges!")
                } else if (Bank.Balance(player) < cost)
                {
                    ClientPrint(player, HUD_PRINTTALK, format("Not enough money to add charge. (need $%d, have $%d)", cost, Bank.Balance(player)))
                } else {
                    if (current != "none" && current != effect)
                    {
                        RefundCanteenForPlayer(player)
                        level = 0
                    }
                    class_entry.used += cost
                    Bank.ApplyCurrencyToPlayer(player)
                    class_entry.canteen_effect = effect
                    class_entry.canteen_charges = level + 1
                    ClientPrint(player, HUD_PRINTTALK, format("Added one charge of %s to Canteen (now have %d charge(s), balance $%d)", display_name, level + 1, Bank.Balance(player)))
                }
        }
        if (idx == returnBtn)
        {
            ShowCanteenMenu(player)
        } else if (idx != closeBtn)
        {
            ShowCanteenLevelsMenu(player, effect)
        }
    }
    local menu = GameMenu(format("%s bal: $%d, cur lvl: %d/%d", display_name, Bank.Balance(player), level, c_info.max_charges), opts, cb)
    menu.show_to(player)
}

function ShowSwapCanteenMenu(player)
{
    local canteens = [null]
    local opts = ["None"]
    foreach (canteen in UpgradeFile.canteen_options)
    {
        opts.append(format("%s (%dC,%.0f%%T,%.0f%%$)", canteen.name, canteen.max_charges, canteen.duration_ratio * 100, canteen.cost_multiplier * 100))
        canteens.append(canteen)
    }
    local cb = function[this](idx)
    {
        if (idx >= 0 && idx < opts.len())
        {
            local canteen = canteens[idx]
            RefundCanteenForPlayer(player)
            if (canteen == null)
            {
                // unequip
                player.GetScriptScope().current_canteen = "none"
                ClientPrint(player, HUD_PRINTTALK, "Unequipped Canteen")
            } else {
                // equip
                player.GetScriptScope().current_canteen = canteen.key
                ClientPrint(player, HUD_PRINTTALK, format("Equipped %s (%d max charges, %.0f%% duration, %.0f%% cost)", canteen.name, canteen.max_charges, canteen.duration_ratio * 100, canteen.cost_multiplier * 100))
            }
        }
        ShowUpgradeMenu(player)
    }
    local menu = PaginatedGameMenu("Select Canteen", opts, cb, {page_len = 4, close_name = "Return"})
    menu.show_to(player)
}

function ShowCanteenMenu(player)
{
    if (player.GetScriptScope().current_canteen == "none")
    {
        ShowSwapCanteenMenu(player)
    } else {
        local title = "Canteen Upgrades"
        local opts = []
        local names = []
        local class_entry = Bank.GetClassEntry(player)
        local current = class_entry.canteen_effect
        local cur_charges = class_entry.canteen_charges
        local canteen = GetPlayerCanteen(player)
        foreach (name, tbl in UpgradeFile.upgrades.canteen_infos)
        {
            if (tbl.group != null)
            {
                local group = UpgradeFile.loaded_groups[tbl.group]
                if (!group.test(player, null))
                {
                    continue
                }
            }
            local cost = (tbl.cost * canteen.cost_multiplier).tointeger()
            names.append(name)
            if (name == current)
            {
                opts.append(format("%s $%d (cur: %d)", GetCanteenName(name), cost, cur_charges))
            } else {
                opts.append(format("%s $%d", GetCanteenName(name), cost))
            }
        }
        local cb = function[this](idx)
        {
            if (idx < 0)
            {
                ShowUpgradeMenu(player)
            } else {
                ShowCanteenLevelsMenu(player, names[idx])
            }
        }
        local menu = PaginatedGameMenu(title, opts, cb, { page_len = 4, close_name = "Return" })
        menu.show_to(player)
    }
}



function DumpUpgrades(player, weapon)
{
    if (weapon != null)
    {
        local upgrades = []
        foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
        {
            if (upgrade.CanApplyTo(player, weapon))
            {
                upgrades.append(upgrade)
            }
        }
        ClientPrint(player, HUD_PRINTCONSOLE, "UPGRADED ATTRIBUTES FOR WEAPON " + weapon.GetPrintName())
        foreach (upgrade in upgrades)
        {
            if (upgrade.needs_string)
            {
                local attr = weapon.GetAttributeString(upgrade.attribute, "unset")
                ClientPrint(player, HUD_PRINTCONSOLE, format("%s - %s", upgrade.display, attr))
            } else {
                local attr = weapon.GetAttribute(upgrade.attribute, -1.0)
                if (attr == -1.0)
                {
                    attr = "unset"
                } else {
                    attr = format("%.2f", attr)
                }
                ClientPrint(player, HUD_PRINTCONSOLE, format("%s - %s", upgrade.display, attr))
            }
        }
    } else {
        local upgrades = []
        foreach (upgrade in UpgradeFile.upgrades.player_upgrades)
        {
            if (upgrade.CanApplyTo(player, null)) {
                upgrades.append(upgrade)
            }
        }
        ClientPrint(player, HUD_PRINTCONSOLE, "PLAYER UPGRADED ATTRIBUTES")
        foreach (upgrade in upgrades)
        {
            local attr = player.GetCustomAttribute(upgrade.attribute, -1.0)
            if (attr == -1.0)
            {
                attr = "unset"
            } else {
                attr = format("%.2f", attr)
            }
            ClientPrint(player, HUD_PRINTCONSOLE, format("%s - %s", upgrade.display, attr))
        }
    }
}

// COMMANDS
function ShowUpgradeMenu(player)
{
    local is_spy = player.GetPlayerClass() == TF_CLASS_SPY
    local weapons = GetWeapons(player)
    local primary = weapons.primary
    local secondary = weapons.secondary
    local melee = weapons.melee
    local pda = weapons.pda
    local prim_name = "Primary"
    local sec_name = "Secondary"
    local melee_name = "Melee"
    local pda_name = "PDA"
    local opts = []
    if (is_spy) {
        pda_name = "Invis Watch"
    }
    // Scuffed ordering, but I want the buttons pressed to match the button you press to swap to that item whenever possible
    opts.append(primary != null ? prim_name : null)
    opts.append(secondary != null ? sec_name : null)
    opts.append(melee != null ? melee_name : null)
    opts.append(pda != null ? pda_name : null)
    opts.append("Player")
    opts.append("Canteen")
    opts.append("Swap Canteen")
    opts.append("Close")

    local cb = function[this](idx)
    {
        switch (idx)
        {
            case 0:
                ShowWeaponSubMenu(player, primary, prim_name)
                break
            case 1:
                ShowWeaponSubMenu(player, secondary, sec_name)
                break
            case 2:
                ShowWeaponSubMenu(player, melee, melee_name)
                break
            case 3:
                ShowWeaponSubMenu(player, pda, pda_name)
                break
            case 4:
                ShowPlayerMenu(player)
                break
            case 5:
                ClientPrint(player, HUD_PRINTTALK, "Press 'F' (or your use key) to use canteen charges.")
                ShowCanteenMenu(player)
                break
            case 6:
                // swap canteen
                ShowSwapCanteenMenu(player)
                break
            default:
        }
    }

    local menu = GameMenu(format("Upgrades $%d", Bank.Balance(player)), opts, cb)
    menu.show_to(player)
}


class HUPGVoteLogic extends VoteCommon.VoteLogic
{
    function GetVoteMessage(player, have, needed)
    {
        return format("%s wants to enable upgrades (%d/%d). Type /hupg to vote.", player.GetPlayerName(), have, needed)
    }
    function OnVotePassed()
    {
        ::PVE_Upgrades.EnableUpgrades(null)
        ClientPrint(null, HUD_PRINTTALK, "Upgrades are now enabled!")
    }
    function ValidVote(player)
    {
        if (::PVE_Upgrades.UpgradesPresent()) {
            ClientPrint(player, HUD_PRINTTALK, "Upgrades are already enabled!")
            return false
        }
        return base.ValidVote(player)
    }
}
local vote_logic = HUPGVoteLogic()


function Command_DumpAllUpgrades(player)
{
    local weapons = GetWeapons(player)
    DumpUpgrades(player, null)
    if (weapons.primary != null)
    {
        DumpUpgrades(player, weapons.primary)
    }
    if (weapons.secondary != null)
    {
        DumpUpgrades(player, weapons.secondary)
    }
    if (weapons.melee != null)
    {
        DumpUpgrades(player, weapons.melee)
    }
    if (weapons.pda != null)
    {
        DumpUpgrades(player, weapons.pda)
    }
}

function Command_PayPlayer(player, args)
{
    if (args.len() != 2)
    {
        ClientPrint(player, HUD_PRINTTALK, "Need exactly two args for payment")
        return
    }
    local search = args[0]
    local sAmount = args[1]
    local iAmount = null
    
    local target = FindSinglePlayerByName(search)
    if (target == null)
    {
        ClientPrint(player, HUD_PRINTTALK, format("Can't find unique player '%s'", search))
        return
    }
    // balright.
    if (target.entindex() == player.entindex())
    {
        ClientPrint(player, HUD_PRINTTALK, "Can't pay yourself!")
        return
    }
    try
    {
        iAmount = sAmount.tointeger()
    } catch (e)
    {
        ClientPrint(player, HUD_PRINTTALK, format("Invalid amount '%s'", sAmount))
        return
    }
    if (iAmount < 50 || iAmount > 30000)
    {
        ClientPrint(player, HUD_PRINTTALK, format("Invalid amount '%s' (Must be at least 50 and less than 30000)", sAmount))
        return
    }
    local error_info = {}
    if (!Bank.DoTransaction(player, Transaction.withdraw, iAmount, error_info))
    {
        ClientPrint(player, HUD_PRINTTALK, error_info.message)
        return
    }
    ClientPrint(player, HUD_PRINTTALK, format("Sent $%d to %s", iAmount, target.GetPlayerName()))
    Bank.DoTransaction(target, Transaction.deposit, iAmount)
    ClientPrint(target, HUD_PRINTCENTER, format("You received %d from %s!", iAmount, player.GetPlayerName()))
    EmitSoundEx({
        sound_name = DIRECT_PAYMENT_SOUND,
        channel = 7, // CHAN_VOICE2 (announcer),
        filter_type = RECIPIENT_FILTER_SINGLE_PLAYER,
        entity = player
    })
}

function Command_AddMoney(player, args)
{
    if (args.len() < 1 || args.len() > 2)
    {
        ClientPrint(player, HUD_PRINTTALK, "hadd_money <amount> [target]")
        return
    }
    local sAmount = args[0]
    local targets = [player]
    local target = "self"
    if (args.len() == 2)
    {
        target = args[1]
        targets = UnambiguousFindPlayers(target)
    }
    local iAmount = null
    try {
        iAmount = sAmount.tointeger()
    } catch (e)
    {
        ClientPrint(player, HUD_PRINTTALK, "invalid amount " + sAmount)
        return
    }
    if (targets.len() == 0)
    {
        ClientPrint(player, HUD_PRINTTALK, "invalid target " + args[1])
        return
    }
    local target_display = ""
    if (targets.len() == 1)
    {
        target_display = targets[0].GetPlayerName()
    } else {
        target_display = target.slice(1)
    }
    ClientPrint(player, HUD_PRINTTALK, format("Added $%d to %s", iAmount, target_display))
    foreach (target2 in targets)
    {
        Bank.DoTransaction(target2, Transaction.deposit, iAmount)
        ClientPrint(target2, HUD_PRINTCENTER, format("%s gave you a bonus of $%d!", player.GetPlayerName(), iAmount))
        EmitSoundEx({
            sound_name = BONUS_PAYMENT_SOUND,
            channel = 7, // CHAN_VOICE2 (announcer),
            filter_type = RECIPIENT_FILTER_SINGLE_PLAYER,
            entity = target2
        })
    }
    
}

function Command_HomoUpgrades(player)
{
    if (UpgradesEnabled())
    {
        ShowUpgradeMenu(player)
    // only allow voting if 1. the map isnt enabled and 2. it wasnt disabled by admin
    } else if (upgrade_state == UpgradeState.initial)
    {
        vote_logic.TryVote(player)
    } else {
        ClientPrint(player, HUD_PRINTTALK, "Can't vote to enable upgrades!")
    }
}

function Command_EnableUpgrades(player)
{
    if (!CheckPerms(player, AdminTests.AdminBitFlag.generic))
    {
        return
    }
    if (EnableUpgrades(player))
    {
        ClientPrint(null, HUD_PRINTTALK, "Upgrades are enabled!")
    }
}

function Command_DisableUpgrades(player)
{
    if (!CheckPerms(player, AdminTests.AdminBitFlag.generic))
    {
        return
    }
    if (DisableUpgrades(player))
    {
        ClientPrint(null, HUD_PRINTTALK, "Upgrades are now disabled.")
    }
}

function Test_Enabled(player)
{
    if (!UpgradesEnabled())
    {
        ClientPrint(player, HUD_PRINTTALK, "Upgrades are disabled!")
        return false
    }
    return true
}



function CheckPerms(player, flags)
{
    local p_flags = AdminTests.GetAdminFlags(player)
    if ((p_flags & flags) != flags)
    {
        ClientPrint(player, HUD_PRINTTALK, "Need admin permissions for this command")
        return false
    }
    return true
}

function OnPlayerChat(player, text, _teamOnly) {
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
        case "hupg":
        case "homo_upgrades":
        // for old times sake
        case "rtu":
            Command_HomoUpgrades(player)
            return !parsed.isSilent
        case "hbal":
        case "hbalance":
            if (Test_Enabled(player))
            {
                ClientPrint(player, HUD_PRINTTALK, format("Your balance is $%d", Bank.Balance(player)))
            }
            return !parsed.isSilent
        case "dump_account":
            if (CheckPerms(player, AdminTests.AdminBitFlags.generic))
            {
                Bank.DumpAccountToConsole(player)
            }
            return !parsed.isSilent
        case "dump_all_upgrades":
            if (CheckPerms(player, AdminTests.AdminBitFlags.generic))
            {
                Command_DumpAllUpgrades(player)
            }
            return !parsed.isSilent
        case "homo_pay":
        case "hpay":
            if (Test_Enabled(player))
            {
                Command_PayPlayer(player, words.slice(1))
            }
            return !parsed.isSilent
        case "homo_add_money":
        case "hadd_money":
            if (CheckPerms(player, AdminTests.AdminBitFlags.generic) && Test_Enabled(player))
            {
                Command_AddMoney(player, words.slice(1))
            }
            return !parsed.isSilent
        case "homo_enable":
            if (CheckPerms(player, AdminTests.AdminBitFlag.generic))
            {
                EnableUpgrades(player)
            }
            return !parsed.isSilent
        case "homo_disable":
            if (CheckPerms(player, AdminTests.AdminBitFlag.generic))
            {
                DisableUpgrades(player)
            }
            return !parsed.isSilent
    }

	return true
}

local CloseMenuCopy = CloseMenuFor.bindenv(this)

local function PlayerThink(player, ...)
{
    local buttons = player.GetButtons()
    local last_buttons = player.GetScriptScope().last_buttons
    player.GetScriptScope().last_buttons = buttons
    local buttons_changed = last_buttons ^ buttons
    local buttons_pressed = buttons_changed & buttons
    local buttons_released = buttons_changed & (~buttons)
    if ((buttons & (IN_FORWARD | IN_BACK | IN_MOVELEFT | IN_MOVERIGHT | IN_ATTACK | IN_ATTACK2 | IN_ATTACK3 | IN_USE)) != 0)
    {
        CloseMenuCopy(player, true)
    }

    // worse than 9/11?
    if ((buttons_pressed & IN_USE) != 0)
    {
        PVE_Upgrades.TryUsePowerup(player)
    }

    // this is so fucking stupid
    return 0.05
}

local function BindThink(player)
{
    // worse than 9/11?
    return function(...)
    {
        return PlayerThink.acall([this, player].extend(vargv))
    }
}

const DEATH_BONUS = 5
const OBJECT_BONUS = 3
const ASSIST_RATIO = 0.3
const ASSIST_RATIO_MEDIC = 0.75

local function GiveBonuses(owner, attacker, assister, bonus)
{
    if (attacker == null || (owner != null && owner.GetUserID() == attacker.GetUserID()))
    {
        return
    }
    Bank.DoTransaction(attacker, Bank.Transaction.deposit, bonus)
    // Sometimes you can assist yourself so lets _not_ do that?
    if (assister != null && assister.GetTeam() != owner.GetTeam())
    {
        local res = 0
        if (assister.GetPlayerClass() == TF_CLASS_MEDIC)
        {
            res = ceil(bonus * Convars.GetFloat(C_MEDIC_ASSIST_RATIO)).tointeger()
        } else {
            res = ceil(bonus * Convars.GetFloat(C_ASSIST_RATIO)).tointeger()
        }
        Bank.DoTransaction(assister, Bank.Transaction.deposit, res)
    }
}

// CACHEMAXXING
function PrecacheSounds()
{
    PrecacheSound(DIRECT_PAYMENT_SOUND)
    PrecacheSound(BONUS_PAYMENT_SOUND)
    PrecacheSound(CANT_USE_CANTEEN_SOUND)
    foreach (_, entry in effects_table)
    {
        foreach (path in entry.sounds_on_use)
        {
            PrecacheSound(path)
        }
    }
}

PrecacheSounds()

function ReapplyPlayerUpgrades(player)
{
    local player_entry = Bank.GetOrCreateBankForPlayer(player)
    local class_entry = player_entry.classes[player.GetPlayerClass()]
    // nope
    delay_resupply = true
    foreach (k, v in class_entry.selected_player_upgrades)
    {
        if (v == 0)
            continue
        local upgrade = UpgradeFile.upgrades.player_upgrade_map[k]
        ForceSetUpgrade(player, null, upgrade, v)
    }
    delay_resupply = false
    player.Regenerate(true)
}

::TF2C_PVE_UPGRADES_ReapplyPlayerUpgrades <- function()
{
    PVE_Upgrades.ReapplyPlayerUpgrades(self)
}

ListenToGameEvent("player_spawn", function[this](params)
{
    if (GetRoundState() == GR_STATE_PREGAME || params.team == 0) { CreatePlayerScriptScopeAndVariables(GetPlayerFromUserID(params.userid)); return; }
    local player = GetPlayerFromUserID(params.userid)
    local player_entry = Bank.GetOrCreateBankForPlayer(player)
    local class_entry = player_entry.classes[player.GetPlayerClass()]

    ResetAllEffectsOnPlayer(player)

    
    EntFireByHandle(player, "CallScriptFunction", "TF2C_PVE_UPGRADES_ReapplyPlayerUpgrades", 0, null, null)
    Bank.ApplyCurrencyToPlayer(player)

    if (!IsPlayerABot(player))
        player.SetContextThink(CONTEXT_MENU_THINK, BindThink(player), 0)
}, UPGRADE_EVENT_LISTENER)

ListenToGameEvent("player_death", function[this](params)
{
    local dead_user = GetPlayerFromUserID(params.userid)
    local attacker = GetPlayerFromUserID(params.attacker)
    local assister = GetPlayerFromUserID(params.assister)
    // feign death
    if (params.death_flags & 32)
    {
        return
    }
    GiveBonuses(dead_user, attacker, assister, Convars.GetInt(C_DEATH_BONUS))
}, UPGRADE_EVENT_LISTENER)


ListenToGameEvent("object_destroyed", function[this](params)
{
    local owner = GetPlayerFromUserID(params.userid)
    local attacker = GetPlayerFromUserID(params.attacker)
    local assister = GetPlayerFromUserID(params.assister)
    
    GiveBonuses(owner, attacker, assister, Convars.GetInt(C_OBJECT_BONUS))
}, UPGRADE_EVENT_LISTENER)



ListenToGameEvent("post_inventory_application", function[this](params)
{
    local player = GetPlayerFromUserID(params.userid)
    if (player != null)
    {
        if (player.GetPlayerClass() == 0)
            return
        DebugPrint("ON RESUPPLY")
        local needs_resupply = false
        local bank = Bank.GetOrCreateBankForPlayer(player)
        local cls_bank = bank.classes[player.GetPlayerClass()]
        local weapons = GetWeapons(player)
        // this will be called twice if we need a resupply but im lowkirkuinely ok with that since this isnt TOO bad
        foreach (_, weapon in weapons)
        {
            if (weapon == null || !weapon.IsValid())
            {
                continue
            }
            local wid = GetWeaponID(weapon)
            if (!HasUpgrades(weapon) && !(wid in default_attributes))
            {
                local tbl = {}
                default_attributes[wid] <- tbl
                foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
                {
                    local attr = upgrade.attribute
                    if (!(attr in tbl))
                    {
                        if (upgrade.needs_string)
                        {
                            local res = weapon.GetAttributeString(attr, "unset")
                            if (res != "unset")
                            {
                                local as = split(res, " ")
                                local is = []
                                foreach (s in as)
                                {
                                    is.append(s.tofloat())
                                }
                                tbl[attr] <- is
                            } else {
                                // tbl[attr] <- null
                            }
                        }
                        else
                        {
                            local res = weapon.GetAttribute(attr, SPOOFVALUE)
                            if (res != SPOOFVALUE)
                            {
                                tbl[attr] <- res
                            } else {
                                // tbl[attr] <- null
                            }
                        }
                    }
                }
            }
            if (!HasUpgrades(weapon) && wid in cls_bank.selected_weapon_upgrades)
            {
                delay_resupply = true
                // weapon _has_ selected upgrades but they aren't applied
                foreach (k, v in cls_bank.selected_weapon_upgrades[wid])
                {
                    if (v == 0)
                        continue
                    needs_resupply = true
                    local upgrade = UpgradeFile.upgrades.item_upgrade_map[k]
                    ForceSetUpgrade(player, weapon, upgrade, v)
                }
                weapon.GetScriptScope()[UPGRADES_KEY] <- true
                delay_resupply = false
            } else if (!(wid in cls_bank.selected_weapon_upgrades)) {
                // to say that "hey you pulled this out pal"
                cls_bank.selected_weapon_upgrades[wid] <- {}
            }


            if (weapon.GetClassname() == "tf_weapon_knife" && !IsYERApplied(weapon) && Convars.GetBool(C_AUTO_YER_ENABLED))
            {
                local also_consume_cloak = Convars.GetBool(C_AUTO_YER_FULL_CLOAK)
                local already_consumes_cloak = weapon.CallAttributeHook("mod_disguise_consumes_cloak", 0) > 0
                local already_replicates_stab = weapon.CallAttributeHook("set_disguise_on_backstab", 0) > 0
                // i hate this game
                local is_a_different_weapon = weapon.CallAttributeHook("set_weapon_mode", 0) > 0
                local did_something = false
                weapon.GetScriptScope()[YER_KEY] <- true
                if (!is_a_different_weapon) {
                    if (!already_consumes_cloak && also_consume_cloak)
                    {
                        weapon.AddAttribute("mod_disguise_consumes_cloak", 1, -1)
                        did_something = true
                    }
                    if (!already_replicates_stab)
                    {
                        printl("stab maxxing")
                        weapon.AddAttribute("disguise on backstab", 1.0, -1)
                        weapon.AddAttribute("silent killer", 1.0, -1)
                        // Makes the game think this is the YER because for some fucking reason disguise on backstab requires a different weapon mode
                        // to function properly
                        // Thanks valve
                        weapon.AddAttribute("lunchbox adds minicrits", 1, -1)
                        did_something = true
                    }
                }
                if (did_something)
                {
                    ClientPrint(player, HUD_PRINTTALK, "Auto YER Enabled! Weapon now cloaks on backstab" + (also_consume_cloak ? " and requires a full cloak bar to disguise" : ""))
                    // fuck me
                    needs_resupply = true
                }
            }
        }
        if (!needs_resupply)
        {

            // if there's currently a menu open for the player, force close it (to prevent sadness)
            ForceCloseMenuFor(player)
        }
        if (needs_resupply) {
            ResupplyPlayerNoRefill(player)
        }
    }
}, UPGRADE_EVENT_LISTENER)


function TryUsePowerup(player)
{
    local bank = Bank.GetOrCreateBankForPlayer(player)
    local class_entry = Bank.GetClassEntry(player)
    local canteen_kind = GetCanteenKind(player)
    local effect = GetPotionEffect(player, canteen_kind)
    local player_cant_use = 
        canteen_kind == "none" || 
        player.InCond(TF_COND_STEALTHED) ||
        player.InCond(TF_COND_STEALTHED_BLINK) ||
        player.InCond(TF_COND_SHIELD_CHARGE) ||
        player.GetScriptScope().is_in_effect ||
        NetProps.GetPropBool(player, "m_Shared.m_bFeignDeathReady")
    if (player_cant_use) {
        GiveNegativeCanteenUseFeedback(player)
        return
    }

    if (player.InCond(TF_COND_DISGUISED) || player.InCond(TF_COND_DISGUISING) || player.InCond(TF_COND_DISGUISE_WEARINGOFF)) {
        player.RemoveDisguise()
    }
    ApplyEffectOnPlayer(player, effect)
    local PLAYER_PRINT_COLOR = player.GetTeam() == TF_TEAM_RED ? REDPRINTCOLOUR : BLUPRINTCOLOUR
    local printed_message = (PLAYER_PRINT_COLOR + GetPlayerName(player) + DEFAULTPRINTCOLOUR + canteen_table[canteen_kind].message + " " + effects_table[effect].message)
    ClientPrint(null, HUD_PRINTTALK, printed_message)
    local cost = UpgradeFile.upgrades.canteen_infos[canteen_kind].cost
    class_entry.used -= cost
    bank.burnt += cost
    class_entry.canteen_charges--
    if (class_entry.canteen_charges == 0)
    {
        class_entry.canteen_effect = "none"
    }
}

ListenToGameEvent("teamplay_round_start", function[this](params)
{
    DebugPrint("im in da club... straigh up revoking it...")
    RevokeAllPlayerUpgrades(false)
}, UPGRADE_EVENT_LISTENER)

Entities.EnableEntityListening()

// STOP CRASHING!!
Hooks.Add(Entities, "OnEntityCreated", function(entity)
{
    if (NetProps.HasProp(entity, "m_bForcePurgeFixedupStrings"))
    {
        // whatever
        NetProps.SetPropBool(entity, "m_bForcePurgeFixedupStrings", true)
    }
}, UPGRADE_EVENT_LISTENER)

// in case we ARE in freaky fair, delay it so their script runs first and we have time to not
RunWithDelay(function[this]() {
    printl("THOSE WHO UPGRADE")
    TestUpgradeState()
    //EnableUpgrades()
}, 0.1)