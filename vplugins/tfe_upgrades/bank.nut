local Bank = this

function GetSteamID(player)
{
	if (!("steamid" in player.GetScriptScope()))
	{
		local steamid = NetProps.GetPropString(player, "m_szNetworkIDString")
		if (steamid == "BOT") {
			steamid = "BOT" + (player_data.len() + 1)
		}
		player.GetScriptScope()["steamid"] <- steamid
	}

	return player.GetScriptScope()["steamid"]
}

bank_uid <- {}
bank <- {}

const STARTING_AMOUNT = 250
global_bonus <- STARTING_AMOUNT

function ResetBank()
{
    bank.clear()
    ban_uid.clear()
    global_bonus <- STARTING_AMOUNT
}

function ClassBank()
{

    return { 
        used = 0, 
        // table[string (upgrade "key" from file), int (upgrade level)]
        selected_player_upgrades = {},
        // In MvM, normally the upgrades controller completely handles tracking upgrades
        // We aren't using the upgrades controller so we track it ourselves.
        // table[integer (weapon id), table[string (upgrade "key" from file), int (upgrade level)]]
        selected_weapon_upgrades = {},
        canteen_charges = 0,
        canteen_effect = "none"
    }
}



Transaction <- {
    deposit = 0,
    withdraw = 1
}

function DefaultPlayerBank()
{
    return {
        classes = {
            [TF_CLASS_SCOUT] = ClassBank(),
            [TF_CLASS_SOLDIER] = ClassBank(),
            [TF_CLASS_PYRO] = ClassBank(),
            [TF_CLASS_DEMOMAN] = ClassBank(),
            [TF_CLASS_HEAVYWEAPONS] = ClassBank(),
            [TF_CLASS_ENGINEER] = ClassBank(),
            [TF_CLASS_MEDIC] = ClassBank(),
            [TF_CLASS_SNIPER] = ClassBank(),
            [TF_CLASS_SPY] = ClassBank(),
            [TF_CLASS_CIVILIAN] = ClassBank()
        },
        balance = 0,
        burnt = 0
    }
}

function SetupBankForPlayer(player)
{
    local da_bank = DefaultPlayerBank()
    local steamid = GetSteamID(player)
    // ???
    if (steamid == "")
    {
        if (GetDeveloperLevel() > 0)
        {
            printl("PLAYER DOESN'T HAVE STEAMID!")
        }

        bank_uid[player.GetUserID()] <- da_bank
    } else {
        bank[steamid] <- da_bank
    }
    ApplyCurrencyToPlayer(player)
    return da_bank
}

function GetBankForPlayer(player)
{
    local steamid = GetSteamID(player)
    if (steamid != "" && steamid in bank)
    {
        return bank[steamid]
    }
    if (player.GetUserID() in bank_uid)
    {
        if (steamid != "")
        {
            bank[steamid] <- bank_uid[player.GetUserID()]
        }
        return bank_uid[player.GetUserID()]
    }

    return null
}

function GetOrCreateBankForPlayer(player)
{
    local bank = GetBankForPlayer(player)
    if (bank != null)
        return bank
    return SetupBankForPlayer(player)
}

function GetClassEntry(player)
{
    local f = GetOrCreateBankForPlayer(player)
    return f.classes[player.GetPlayerClass()]
}

local function QuickBalance(bank, cls)
{
    return global_bonus + bank.balance - bank.classes[cls].used - bank.burnt
}

function Balance(player, cls = -1)
{
    local bank = GetBankForPlayer(player)
    if (bank == null)
    {
        return global_bonus
    }
    if (cls == -1)
    {
        cls = player.GetPlayerClass()
    }
    if (cls == 0)
        return global_bonus
    return QuickBalance(bank, cls)
}

function PruneUnusuedAccounts()
{
    local exists = {}
    for (local player; player = Entities.FindByClassname(player, "player");)
    {
        if (player != null && player.IsValid())
        {
            exists[GetSteamID(player)] <- true
        }
    }
    // Unconditionally clear UID accounts (they are scuffed)
    bank_uid.clear()
    foreach (account, _ in bank)
    {
        if (!(account in exists))
        {
            delete bank[account]
        }
    }
}

// -> can afford it
function SelectWeaponUpgrade(player, weapon, upgrade, level)
{
    local bank = GetOrCreateBankForPlayer(player)
    local cls_bank = bank.classes[player.GetPlayerClass()]
    local current_level = 0
    local weaponID = NetProps.GetPropInt(weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex")
    if (weaponID in cls_bank.selected_weapon_upgrades)
    {
        local weapon_upgrades = cls_bank.selected_weapon_upgrades[weaponID]
        if (upgrade.key in weapon_upgrades)
        {
            current_level = weapon_upgrades[upgrade.key]
        }
    } else {
        cls_bank.selected_weapon_upgrades[weaponID] <- {}
    }
    local cost = (level - current_level) * upgrade.GetCost(player, weapon)
    if (cost > 0)
    {
        local balance = QuickBalance(bank, player.GetPlayerClass())
        if (balance < cost)
        {
            return false
        }
        
    }
    cls_bank.used += cost
    cls_bank.selected_weapon_upgrades[weaponID][upgrade.key] <- level
    ApplyCurrencyToPlayer(player)
    return true
}

/** 
 * @type {function}
 * @param {CTFPlayer} player
 */
function ApplyCurrencyToPlayer(player)
{
    local balance = Balance(player)
    player.SetCurrency(balance)
}

function SelectPlayerUpgrade(player, upgrade, level)
{
    local bank = GetOrCreateBankForPlayer(player)
    local cls_bank = bank.classes[player.GetPlayerClass()]
    local current_level = 0
    if (upgrade.key in cls_bank.selected_player_upgrades)
    {
        current_level = cls_bank.selected_player_upgrades[upgrade.key]
    }
    local cost = (level - current_level) * upgrade.GetCost(player, null)
    if (cost > 0)
    {
        local balance = QuickBalance(bank, player.GetPlayerClass())
        if (balance < cost)
        {
            return false
        }
    }
    cls_bank.used += cost
    cls_bank.selected_player_upgrades[upgrade.key] <- level
    ApplyCurrencyToPlayer(player)
    return true
}

function SelectUpgrade(player, weapon, upgrade, level)
{
    if (weapon != null)
    {
        return SelectWeaponUpgrade(player, weapon, upgrade, level)
    } else {
        return SelectPlayerUpgrade(player, upgrade, level)
    }
}

function DoTransaction(player, kind, amount, info = {})
{
    local bank = GetOrCreateBankForPlayer(player)
    switch (kind)
    {
        case Transaction.deposit:
            // note: you can do a negative amount here and give a penalty to cash
            bank.balance += amount
            break
        case Transaction.withdraw:
            // note: this can totally cause you to go negative in other classes but i lowk dont gaf
            if (Balance(player) - amount < 0) {
                info.message <- format("Not enough money in account (need %d, have %d)", amount, Balance(player))
                return false
            }
            bank.balance -= amount
            break
    }
    ApplyCurrencyToPlayer(player)
    return true
}

function ResetAccount(player)
{
    local account = GetBankForPlayer(player)
    if (account != null)
    {
        account.balance = 0
        account.burnt = 0
        foreach (_, tbl in account.classes)
        {
            tbl.used = 0
            tbl.selected_player_upgrades.clear()
            tbl.selected_weapon_upgrades.clear()
            tbl.canteen_charges = 0
        }
    }
    ApplyCurrencyToPlayer(player)
}

function CurrentLevel(player, weapon, upgrade)
{
    local bank = GetBankForPlayer(player)
    if (bank == null)
    {
        return 0
    }
    local cls_bank = bank.classes[player.GetPlayerClass()]
    if (weapon != null)
    {
        local weapon_id = NetProps.GetPropInt(weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex")
        if (weapon_id in cls_bank.selected_weapon_upgrades)
        {
            local w_map = cls_bank.selected_weapon_upgrades[weapon_id]
            if (upgrade.key in w_map)
            {
                return w_map[upgrade.key]
            }
        }
    } else {
        if (upgrade.key in cls_bank.selected_player_upgrades)
        {
            return cls_bank.selected_player_upgrades[upgrade.key]
        }
    }

    return 0
}

local classes = [
    {name = "Scout", value = TF_CLASS_SCOUT},
    {name = "Soldier", value = TF_CLASS_SOLDIER},
    {name = "Pyro", value = TF_CLASS_PYRO},
    {name = "Demoman", value = TF_CLASS_DEMOMAN},
    {name = "Heavy", value = TF_CLASS_HEAVYWEAPONS},
    {name = "Engineer", value = TF_CLASS_ENGINEER},
    {name = "Medic", value = TF_CLASS_MEDIC},
    {name = "Sniper", value = TF_CLASS_SNIPER},
    {name = "Spy", value = TF_CLASS_SPY},
    {name = "Civilian", value = TF_CLASS_CIVILIAN}
]

function DumpAccountToConsole(player)
{
    local bank = GetBankForPlayer(player)
    if (bank == null)
    {
        ClientPrint(player, HUD_PRINTCONSOLE, "No account!")
        return
    }
    local lines = [
        format("SteamID %s ; Global Bonus %d; Indv. Balance %d; Burnt %d;", GetSteamID(player), global_bonus, bank.balance, bank.burnt),
    ]
    foreach (cls in classes)
    {
        local cls_bank = bank.classes[cls.value]
        lines.append("CLASS: " + cls.name)
        lines.append(format("!Used: %d", cls_bank.used))
        if (cls_bank.selected_player_upgrades.len() == 0)
        {
            lines.append("No selected player upgrades!")
        } else {
            lines.append("!Player Upgrades:")
            foreach (k, v in cls_bank.selected_player_upgrades)
            {
                lines.append(format("!! Upgrade Key [%s]: Level %d", k, v))
            }
        }
        if (cls_bank.selected_weapon_upgrades.len() == 0)
        {
            lines.append("No selected weapon upgrades!")
        } else {
            lines.append("!Weapon Upgrades:")
            foreach (i, v in cls_bank.selected_weapon_upgrades)
            {
                if (v.len() == 0)
                {
                    lines.append(format("!! WeaponID %d: No upgrades!", i))
                } else {
                    lines.append(format("!!WeaponID %d:", i))
                    foreach (key, value in v)
                    {
                        lines.append(format("!!! Upgrade Key [%s]: Level %d", key, value))
                    }
                }
            }
        }
        foreach (line in lines)
        {
            ClientPrint(player, HUD_PRINTCONSOLE, line)
        }
    }
}