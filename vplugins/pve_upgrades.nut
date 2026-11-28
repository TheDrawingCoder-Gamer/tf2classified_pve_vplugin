// This is BASED on rock the upgrades, which is BASED on freaky fair
// Changes: we no longer use the menu included with the game - this means we don't need to deal with the BS wrt that

// THIS MORE OR LESS COMPLETELY EXCLUDES FREAKY FAIR AS AN OPTION!!!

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

const MAX_WEAPONS = 8
const UPGRADE_EVENT_LISTENER = "TF2CEngiPVE_Upgrades"
const CONTEXT_MENU_THINK = "TF2C_PVE_Upgrades_Menu_Think"
const DEFAULTPRINTCOLOUR = "\x07FFFFFF";
const EFFECTPRINTCOLOUR = "\x07FFD700";

const DIRECT_PAYMENT_SOUND = "vo/halloween_merasmus/hall2015_reward_01.mp3"

const TF_SLOT_PRIMARY = 0
const TF_SLOT_SECONDARY = 1
const TF_SLOT_MELEE = 2
const TF_SLOT_PDA = 3
const TF_SLOT_PDA2 = 4

const TF_SLOT_MANTREADS = 5

function DebugPrint(message)
{
    if (developer() > 0)
    {
        printl(message)
    }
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
}

function GetPlayerCanteen(player)
{
    for (local item = player.FirstMoveChild(); item != null; item = item.NextMovePeer())
    {
        if (item.GetClassname() == "tf_powerup_bottle")
            return item
    }
    return null
}

function GetCanteenCharges(canteen)
{
    if (canteen != null) {
        return NetProps.GetPropInt(canteen, "m_usNumCharges")
    }
    return 0
}

function SetCanteenCharges(canteen, amount)
{
    if (canteen == null)
        return
    if (amount < 0) amount = 0
    if (amount > 3) amount = 3
    NetProps.SetPropInt(canteen, "m_usNumCharges", amount)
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

local function FindPlayersByName(name, opts = {})
{
    local no_bots = "no_bots" in opts ? opts.no_bots : true
    // trailing * :eyes:
    local search_str = name + "*"
    local matching = []
    for (local i = 1; i <= MAX_PLAYERS; i++)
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
local function GetUpgradeString(upgrade, level)
{
    local vs = []
    foreach (v in ZipWith([upgrade.base_value, upgrade.increment], @(bv, i) bv + i * level))
        vs.append(v);
    return Join(vs, " ")
}

const UPGRADES_KEY = "TF2C_PVE_has_upgrades"

local function HasUpgrades(entity)
{
    entity.ValidateScriptScope()
    return UPGRADES_KEY in entity.GetScriptScope()
}

local function SetUpgrade(self, func_str, func_f, upgrade, level)
{
    if (upgrade.needs_string)
    {
        local v = GetUpgradeString(upgrade, level)
        func_str.call(self, upgrade.attribute, v)
    } else {
        local v = GetUpgradeString(upgrade, level).tofloat()
        func_f.call(self, upgrade.attribute, v, 0)
    }
}

local function ForceSetUpgrade(player, weapon, upgrade, level)
{
    if (weapon != null)
    {
        weapon.ValidateScriptScope()
        weapon.GetScriptScope()[UPGRADES_KEY] <- true
        if (level > 0)
        {
            SetUpgrade(weapon, weapon.AddAttributeString, weapon.AddAttribute, upgrade, level)
        } else {
            weapon.RemoveAttribute(upgrade.attribute)
        }
    } else {
        
        if (level > 0)
        {
            SetUpgrade(player, player.AddCustomAttributeString, player.AddCustomAttribute, upgrade, level)
        } else {
            player.RemoveCustomAttribute(upgrade.attribute)
        }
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

// MENUS
function ShowLevelsMenu(player, weapon, upgrade)
{
    local opts = ["Remove 1", format("Add 1 for $%d", upgrade.cost), "Return", "Close"]
    local closeBtn = 3
    local level = Bank.CurrentLevel(player, weapon, upgrade)
    local cb = function[this](idx)
    {
        
        if (idx >= 0 && idx < 2)
        {
            local new_level = idx == 0 ? level - 1 : level + 1
            if (new_level > upgrade.levels)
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
                ClientPrint(player, HUD_PRINTTALK, format("Not enough money to upgrade %s (need $%d, have $%d)", upgrade.display, upgrade.cost, Bank.Balance(player)))
            }
            ShowLevelsMenu(player, weapon, upgrade)
            return
        }
        if (idx != closeBtn)
        {
            if (weapon == null) {
                ShowPlayerMenu(player)
            } else {
                ShowWeaponSubMenu(player, weapon)
            }
        }
    }
    local menu = GameMenu(format("%s bal: $%d, cur lvl: %d/%d", upgrade.display, Bank.Balance(player), level, upgrade.levels), opts, cb)
    menu.show_to(player)
}



function ShowPlayerMenu(player)
{
    local opts = []
    /** @type {[null|table]} */
    local upgrades = []
    foreach (upgrade in UpgradeFile.upgrades.player_upgrades)
    {
        if (upgrade.only_on != null && upgrade.only_on != player.GetPlayerClass())
        {
            continue
        }
        opts.append(format("%s (cur: %d) $%d", upgrade.display, Bank.CurrentLevel(player, null, upgrade), upgrade.cost))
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
            ShowLevelsMenu(player, null, upgrade)
        }
        
        
    }
    // override page len because the FUCKING MENU HAS A BYTE SIZE LIMIT OF ~236!!!!!!!!
    local menu = PaginatedGameMenu(title, opts, cb, { close_name = "Return", page_len = 4 })
    menu.show_to(player)
}

function ShowWeaponSubMenu(player, weapon)
{
    local opts = []
    /** @type {[null|table]} */
    local upgrades = []
    foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
    {
        if (!(upgrade.key in UpgradeFile.loaded_groups))
        {
            printl("key " + upgrade.key + " missing in loaded groups")
            continue
        }
        local assigned_group =  UpgradeFile.loaded_groups[upgrade.key]
        if (assigned_group.test(player, weapon))
        {
            opts.append(format("%s (cur: %d) $%d", upgrade.display, Bank.CurrentLevel(player, weapon, upgrade), upgrade.cost))
            upgrades.append(upgrade)
        }
    }
    local slot_name = ""
    switch (Slots.GetSlot(weapon))
    {
        case TF_SLOT_PRIMARY:
            slot_name = "Primary"
            break
        case TF_SLOT_SECONDARY:
            slot_name = "Secondary"
            break
        case TF_SLOT_MELEE:
            slot_name = "Melee"
            break
        case TF_SLOT_PDA:
            slot_name = "PDA"
            break
        case TF_SLOT_PDA2:
            slot_name = "Invis Watch"
            break
    }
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
            ShowLevelsMenu(player, weapon,upgrade)
        }
        
    }
    local menu = PaginatedGameMenu(title, opts, cb, { close_name = "Return", page_len = 4 })
    menu.show_to(player)
}



function DumpUpgrades(player, weapon)
{
    if (weapon != null)
    {
        local upgrades = []
        foreach (upgrade in UpgradeFile.upgrades.item_upgrades)
        {
            if (!(upgrade.key in UpgradeFile.loaded_groups))
            {
                printl("key " + upgrade.key + " missing in loaded groups")
                continue
            }
            local assigned_group =  UpgradeFile.loaded_groups[upgrade.key]
            if (assigned_group.test(player, weapon))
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
            if (upgrade.only_on != null && upgrade.only_on != player.GetPlayerClass())
            {
                continue
            }
            upgrades.append(upgrade)
        }
        ClientPrint(player, HUD_PRINTCONSOLE, "PLAYER UPGRADED ATTRIBUTES")
        foreach (upgrade in upgrades)
        {
            local attr = player.GetCustomAttribute(upgrade.attribute, -1.0)
            if (attr = -1.0)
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
    local sec_name = "Secondary"
    local melee_name = "Melee"
    local opts = ["Player"]
    local primary_index = 1
    local secondary_index = 2
    local melee_index = 3
    local pda_index = 4
    local canteen_index = 5
    local closeBtn = 6
    opts.append(primary != null ? "Primary" : null)
    opts.append(secondary != null ? "Secondary" : null)
    opts.append(melee != null ? "Melee" : null)
    if (pda != null)
    {
        if (is_spy) {
            opts.append("Invis Watch")
        }
        else
        {
            opts.append("PDA")
        }
    } else {
        opts.append(null)
    }
    // canteen placeholder
    opts.append(null)
    opts.append("Close")

    local cb = function[this](idx)
    {
        if (idx < 0 || idx == closeBtn)
        {
            return
        }
        if (idx == 0)
        {
            ShowPlayerMenu(player)
        }
        else if (idx == primary_index)
        {
            ShowWeaponSubMenu(player, primary)
        }
        else if (idx == secondary_index)
        {
            ShowWeaponSubMenu(player, secondary)
        }
        else if (idx == melee_index)
        {
            ShowWeaponSubMenu(player, melee)
        }
        else if (idx == pda_index)
        {
            ShowWeaponSubMenu(player, pda)
        }
    }

    local menu = GameMenu(format("Upgrades $%d", Bank.Balance(player)), opts, cb)
    menu.show_to(player)
}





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
    Bank.DoTransaction(target, Transaction.deposit, iAmount)
    ClientPrint(target, HUD_PRINTCENTER, format("You received %d from %s!", iAmount, player.GetPlayerName()))
    EmitSoundEx({
        sound_name = DIRECT_PAYMENT_SOUND,
        channel = 7, // CHAN_VOICE2 (announcer),
        filter_type = RECIPIENT_FILTER_SINGLE_PLAYER,
        entity = player
    })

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
            ShowUpgradeMenu(player)

            return !parsed.isSilent
        case "hbal":
        case "hbalance":
            ClientPrint(player, HUD_PRINTTALK, format("Your balance is $%d", Bank.Balance(player)))
            return !parsed.isSilent
        case "dump_account":
            Bank.DumpAccountToConsole(player)
            return !parsed.isSilent
        case "dump_all_upgrades":
            Command_DumpAllUpgrades(player)
            return !parsed.isSilent
        case "homo_pay":
        case "hpay":
            Command_PayPlayer(player, words.slice(1))
            return !parsed.isSilent
    }

	return true
}

local CloseMenuCopy = CloseMenuFor.bindenv(this)

local function PlayerThink(player, ...)
{
    local buttons = player.GetButtons()
    if ((buttons & (IN_FORWARD | IN_BACK | IN_MOVELEFT | IN_MOVERIGHT)) != 0)
    {
        CloseMenuCopy(player, true)
    }

    return 1.0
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
    // Skip if it isnt a bot, or if they killed themselves
    if (owner.GetTeam() != TF_TEAM_RED || attacker == null)
    {
        return
    }
    Bank.DoTransaction(attacker, Bank.Transaction.deposit, bonus)
    // Sometimes you can assist yourself so lets _not_ do that?
    if (assister != null && assister.GetTeam() != TF_TEAM_RED)
    {
        local res = 0
        if (assister.GetPlayerClass() == TF_CLASS_MEDIC)
        {
            res = ceil(bonus * ASSIST_RATIO_MEDIC).tointeger()
        } else {
            res = ceil(bonus * ASSIST_RATIO).tointeger()
        }
        Bank.DoTransaction(assister, Bank.Transaction.deposit, res)
    }
}

// CACHEMAXXING
function PrecacheSounds()
{
    PrecacheSound(DIRECT_PAYMENT_SOUND)

}

PrecacheSounds()

ListenToGameEvent("player_spawn", function[this](params)
{
    if (GetRoundState() == GR_STATE_PREGAME || params.team == 0) { CreatePlayerScriptScopeAndVariables(GetPlayerFromUserID(params.userid)); return; }
    local player = GetPlayerFromUserID(params.userid)
    local player_entry = Bank.GetOrCreateBankForPlayer(player)
    local class_entry = player_entry.classes[player.GetPlayerClass()]
    local canteen = GetPlayerCanteen(player)

    // reset effects

    SetCanteenCharges(canteen, class_entry.canteen_charges)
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
    GiveBonuses(dead_user, attacker, assister, DEATH_BONUS)
}, UPGRADE_EVENT_LISTENER)


ListenToGameEvent("object_destroyed", function[this](params)
{
    local owner = GetPlayerFromUserID(params.userid)
    local attacker = GetPlayerFromUserID(params.attacker)
    local assister = GetPlayerFromUserID(params.assister)
    
    GiveBonuses(owner, attacker, assister, OBJECT_BONUS)
}, UPGRADE_EVENT_LISTENER)

ListenToGameEvent("post_inventory_application", function[this](params)
{
    local player = GetPlayerFromUserID(params.userid)
    if (player != null)
    {
        local bank = Bank.GetOrCreateBankForPlayer(player)
        local cls_bank = bank.classes[player.GetPlayerClass()]
        local weapons = GetWeapons(player)
        foreach (_, weapon in weapons)
        {
            if (weapon == null || !weapon.IsValid())
            {
                continue
            }
            local wid = NetProps.GetPropInt(weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex")
            if (wid in cls_bank.selected_weapon_upgrades && !HasUpgrades(weapon))
            {
                // weapon _has_ selected upgrades but they aren't applied
                foreach (k, v in cls_bank.selected_weapon_upgrades[wid])
                {
                    if (v == 0)
                        continue
                    local upgrade = UpgradeFile.upgrades.item_upgrade_map[k]
                    ForceSetUpgrade(player, weapon, upgrade, v)
                }
            } else if (!(wid in cls_bank.selected_weapon_upgrades)) {
                // to say that "hey you pulled this out pal"
                cls_bank.selected_weapon_upgrades[wid] <- {}
            }
        }
        foreach (k, v in cls_bank.selected_player_upgrades)
        {
            if (v == 0)
                continue
            local upgrade = UpgradeFile.upgrades.player_upgrade_map[k]
            ForceSetUpgrade(player, null, upgrade, v)
        }
        // if there's currently a menu open for the player, force close it (to prevent sadness)
        ForceCloseMenuFor(player)
    }
}, UPGRADE_EVENT_LISTENER)

Entities.EnableEntityListening()

Hooks.Add(Entities, "OnEntityCreated", function(entity)
{
    if (NetProps.HasProp(entity, "m_bForcePurgeFixedupStrings"))
    {
        // whatever
        NetProps.SetPropBool(entity, "m_bForcePurgeFixedupStrings", true)
    }
}, UPGRADE_EVENT_LISTENER)