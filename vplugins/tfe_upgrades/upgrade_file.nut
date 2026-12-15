group_classes <- {}
loaded_groups <- {}

local Slots = {}

IncludeScript("tfe_upgrades/slots", Slots)

local class_map = {
    scout = Constants.ETFClass.TF_CLASS_SCOUT,
    soldier = Constants.ETFClass.TF_CLASS_SOLDIER,
    pyro = Constants.ETFClass.TF_CLASS_PYRO,
    demoman = Constants.ETFClass.TF_CLASS_DEMOMAN,
    heavy = Constants.ETFClass.TF_CLASS_HEAVYWEAPONS,
    engineer = Constants.ETFClass.TF_CLASS_ENGINEER,
    medic = Constants.ETFClass.TF_CLASS_MEDIC,
    sniper = Constants.ETFClass.TF_CLASS_SNIPER,
    spy = Constants.ETFClass.TF_CLASS_SPY,
    civilian = Constants.ETFClass.TF_CLASS_CIVILIAN
}

local gamemode_map = {
    ctf = 1,
    cp = 2,
    // ???
    payload = 3
}

local function DebugPrint(message)
{
    if (GetDeveloperLevel() > 0)
    {
        printl(message)
    }
}

/** 
 * @type {function}
 * @param {any} kv
 * @returns {table|instance}
 * @throws {string}
 */
local ParseGroup = function[this](kv)
{
    if (kv.GetString().len() > 0)
    {
        // reference another group
        DebugPrint("Trying to parse an inline group...")
        return ReferenceGroup(kv.GetString())
    }
    local type = kv.GetKeyString("type")
    if (!(type in group_classes))
    {
        throw "no such type " + type
    }
    local cls = group_classes[type]
    return cls(kv)
}

class IsClassGroup {
    cls = null
    constructor(kv)
    {
        local x = kv.GetKeyString("value")
        if (!(x in class_map))
        {
            throw "invalid class " + x
        }
        this.cls = class_map[x]
    }

    function test(player, weapon)
    {
        return player.GetPlayerClass() == this.cls
    }
}

group_classes["is_class"] <- IsClassGroup

// NOTE: This actually refers to buckets
local slot_map = {
    primary = 0,
    secondary = 1,
    melee = 2,
    pda = 5
}

class IsSlotGroup {
    slot = null
    constructor(kv)
    {
        local x = kv.GetKeyString("value")
        if (!(x in slot_map))
        {
            throw "invalid slot " + x
        }
        this.slot = slot_map[x]
    }
    function test(player, weapon)
    {
        return weapon != null && Slots.GetSlot(weapon) == this.slot
    }
}

group_classes["is_slot"] <- IsSlotGroup

class SetFunctionGroup {
    subgroups = null
    constructor(kv)
    {
        this.subgroups = []
        local values = kv.FindKey("values")
        if (values != null)
        {
            for (local i = values.GetFirstSubKey(); i != null; i = i.GetNextKey())
            {
                local group = ParseGroup(i)
                this.subgroups.append(group)
            }
        } else {
            throw "missing values"
        }
    }
}

class UnionGroup extends SetFunctionGroup {
    function test(player, weapon)
    {
        foreach (subgroup in this.subgroups)
        {
            if (subgroup.test(player, weapon))
            {
                return true
            }
        }
        return false
    }
}

group_classes["union"] <- UnionGroup

class IntersectionGroup extends SetFunctionGroup {
    function test(player, weapon)
    {
        foreach (subgroup in this.subgroups)
        {
            if (!subgroup.test(player, weapon))
            {
                return false
            }
        }
        return true
    }
}

group_classes["intersection"] <- IntersectionGroup

class NegateGroup {
    subgroup = null
    constructor(kv)
    {
        local value = kv.FindKey("value")
        if (value == null)
        {
            throw "must specify value for negate"
        }
        this.subgroup = ParseGroup(value)
    }
    function test(player, weapon)
    {
        return !this.subgroup.test(player, weapon)
    }
}

group_classes["negate"] <- NegateGroup

class DifferenceGroup {
    including = null
    excluding = null
    constructor(kv)
    {
        local inc = kv.FindKey("including")
        local exc = kv.FindKey("excluding")
        if (inc == null || exc == null)
        {
            throw "must specify including and excluding for difference"
        }
        this.including = ParseGroup(inc)
        this.excluding = ParseGroup(exc)
    }
    function test(player, weapon)
    {
        return this.including.test(player, weapon) && !this.excluding.test(player, weapon)
    }
}

group_classes["difference"] <- DifferenceGroup

class InstanceOfGroup {
    cls = null
    constructor(kv)
    {
        local value = kv.GetKeyString("value")
        if (value == "")
        {
            throw "must specify value for instance_of"
        }
        this.cls = value
    }

    function test(_player, weapon)
    {
        return weapon != null && Matcher_NamesMatch(this.cls, weapon.GetClassname())
    }
}

group_classes["instance_of"] <- InstanceOfGroup

local SingletonDelegate = {
    _call = function(...)
    {
        return this
    }
}

local DummyFalseGroup = {
    test = @(_p, _w) false
}.setdelegate(SingletonDelegate)

local DummyTrueGroup = {
    test = @(_p, _w) true
}.setdelegate(SingletonDelegate)

group_classes["never"] <- DummyFalseGroup
group_classes["always"] <- DummyTrueGroup

// SCUFFED AF!
// i ASSUME this means "a bar that, once filled, gives you another charge of the item"
// ATP THIS FUCKING MEANS NOTHING JESUS CHRIST
local regen_matches = [
    "tf2c_weapon_brick",
    "tf2c_weapon_taser", // WTF IS GOING ON WITH THIS THING. GOD.
    // "tf2c_weapon_umbrella", // governed by different thing because fuck you
    "tf_weapon_bat_giftwrap",
    "tf_weapon_bat_wood",
    "tf_weapon_grenade_mirv", // used for dynamite pack
    "tf_weapon_jar*", // all jars (jarate, milk, gas)
    //"tf_weapon_lunchbox*", // lunchbox has a "drink" subclass, so we capture that here // FUCK YOU, USES SOMETHING ELSE
    "tf_weapon_rocketpack", // IM UNSURE?
    // spellbook TECHNICALLY has it, but I've never ever considered that to actually be a regen bar
]

local HasRegenBarGroup = {
    test = function(_p, weapon)
    {
        if (weapon == null || !(weapon instanceof CBaseCombatWeapon))
        {
            return false
        }
        local cname = weapon.GetClassname()
        foreach (match in regen_matches)
        {
            if (Matcher_NamesMatch(match, cname))
                return true
        }
        return false
    }
}.setdelegate(SingletonDelegate)

local HasItemMeterGroup = {
    test = function(_p, weapon)
    {
        // FUCK!
        if (weapon == null || !(weapon instanceof CTFWeaponBase) || weapon.GetClassname() == "tf2c_weapon_taser")
        {
            return false
        }

        local attr =  weapon.GetAttribute("item_meter_charge_type", 0)
        // worse than 9/11?
        return attr > 0
    }
}.setdelegate(SingletonDelegate)

group_classes["has_regen_bar"] <- HasRegenBarGroup
group_classes["has_item_meter"] <- HasItemMeterGroup

local upgrade_file = this

class ReferenceGroup
{
    reference = null
    constructor(kv)
    {
        local ref = kv.GetKeyString("reference")
        if (ref == "")
        {
            throw "expected reference"
        }
        this.reference = ref
    }
    function test(player, weapon)
    {
        return upgrade_file.loaded_groups[this.reference].test(player, weapon)
    }
}

group_classes["group"] <- ReferenceGroup


local IsMeleeGroup = {
    test = function(_p, weapon) {
        return weapon != null && (weapon instanceof CBaseCombatWeapon) && weapon.IsMeleeWeapon()
    }
}.setdelegate(SingletonDelegate)


group_classes["is_melee"] <- IsMeleeGroup

local UsesClipsGroup = {
    test = @(_p, weapon) weapon != null && (weapon instanceof CBaseCombatWeapon) && weapon.UsesClipsForAmmo1() && weapon.GetMaxClip1() > 1
}.setdelegate(SingletonDelegate)

group_classes["uses_clips"] <- UsesClipsGroup


local HasInfiniteReserveGroup = {
    test = @(_p, weapon) weapon != null && (weapon.GetClassname() == "tf2c_weapon_heallauncher") || weapon.GetAttribute("energy weapon no ammo", 0) > 0
}.setdelegate(SingletonDelegate)


group_classes["has_infinite_reserve"] <- HasInfiniteReserveGroup

local IsTeleporterPDAGroup = {
    test = @(_p, weapon) weapon != null && (weapon instanceof CEconEntity) && weapon.GetClassname() == "tf_weapon_pda_engineer_build" && weapon.GetAttribute("teleporter is jump pad", 0) == 0
}.setdelegate(SingletonDelegate)

group_classes["is_teleporter_pda"] <- IsTeleporterPDAGroup

local CanAirblastGroup = {
    test = @(_p, weapon) weapon != null && (weapon instanceof CEconEntity) && weapon.GetAttribute("airblast disabled", 0) == 0
}.setdelegate(SingletonDelegate)

group_classes["can_airblast"] <- CanAirblastGroup

local ReloadsSinglyGroup = {
    test = @(_p, weapon) weapon != null && (weapon instanceof CBaseCombatWeapon) && weapon.ReloadsSingly()
}.setdelegate(SingletonDelegate)


group_classes["reloads_singly"] <- ReloadsSinglyGroup

local ammo_types = {
    primary = 1,
    secondary = 2,
    metal = 3,
    grenades1 = 4,
    grenades2 = 5
}

local function GetActualAmmoWeaponType(weapon)
{
    local value = weapon.GetAttribute("mod use custom ammo type", 0)
    if (value != 0) {
        return value
    }
    return weapon.GetPrimaryAmmoType()
}

class AmmoTypeGroup
{
    kind = null
    constructor(kv)
    {
        local value = kv.GetKeyString("value")
        if (!(value in ammo_types))
        {
            throw "no such ammo type " + value
        }
        this.kind = ammo_types[value]
    }
    function test(player, weapon)
    {
        return weapon != null && (weapon instanceof CBaseCombatWeapon) && GetActualAmmoWeaponType(weapon) == this.kind
    }
}

group_classes["ammo_type"] <- AmmoTypeGroup

local ProjectileType = {
    bullet = 1,
    rocket = 2,
    pipebomb = 3,
    pipebomb_remote = 4,
    syringe = 5,
    flare = 6,
    jar = 7,
    arrow = 8,
    flame_rocket = 9,
    jar_milk = 10,
    healing_bolt = 11,
    energy_ball = 12,
    energy_ring = 13,
    pipebomb_practice = 14,
    cleaver = 15,
    sticky_ball = 16,
    cannonball = 17,
    building_repair_bolt = 18,
    festive_arrow = 19,
    throwable = 20,
    spell = 21,
    festive_jar = 22,
    festive_healing_bolt = 23,
    breadmonster_jarate = 24,
    breadmonster_madmilk = 25,
    grapplinghook = 26,
    sentry_rocket = 27,
    bread_monster = 28,
    jar_gas = 29,
    flame_ball = 30,
    // based on the thingie included with new old weapons pack
    nail = 31,
    brick = 32,
    coil = 33,
    mirv = 34,
    tf2c_arrow = 35,
    grenade_cyclops = 36,
    healgrenade = 37,
    ubergenerator = 38,
    dart = 39
}


// HACK: There's no clean way to get the projectile type of a weapon,
// so i'm keeping a map of all the builtin class defaults
local projectile_maps = {
    tf2c_weapon_aagun = ProjectileType.bullet,
    tf2c_weapon_brick = ProjectileType.brick,
    tf2c_weapon_coilgun = ProjectileType.coil,
    tf2c_weapon_cyclops = ProjectileType.grenade_cyclops,
    tf2c_weapon_doubleshotgun = ProjectileType.bullet,
    tf2c_weapon_heallauncher = ProjectileType.healgrenade,
    tf2c_weapon_hunting_revolver = ProjectileType.bullet,
    tf2c_weapon_nailgun = ProjectileType.nail,
    tf2c_weapon_tranq = ProjectileType.dart,
    tf_weapon_cannon = ProjectileType.cannonball,
    tf_weapon_charged_smg = ProjectileType.bullet,
    tf_weapon_cleaver = ProjectileType.cleaver,
    // TF2C arrow _doesn't_ support penetration, so I'm seperating it so that it doesnt end up getting upgrades it cant use
    tf_weapon_compound_bow = ProjectileType.tf2c_arrow,
    tf_weapon_crossbow = ProjectileType.healing_bolt,
    tf_weapon_drg_pomson = ProjectileType.energy_ring,
    tf_weapon_flaregun = ProjectileType.flare,
    tf_weapon_flaregun_revenge = ProjectileType.flare,
    tf_weapon_grapplinghook = ProjectileType.grapplinghook,
    tf_weapon_grenade_mirv = ProjectileType.mirv,
    tf_weapon_grenadelauncher = ProjectileType.pipebomb,
    tf_weapon_handgun_scout_primary = ProjectileType.bullet,
    tf_weapon_handgun_scout_secondary = ProjectileType.bullet,
    tf_weapon_jar = ProjectileType.jar,
    tf_weapon_jar_gas = ProjectileType.jar_gas,
    tf_weapon_jar_milk = ProjectileType.jar_milk,
    // ???
    tf_weapon_laser_pointer = ProjectileType.bullet,
    tf_weapon_mechanical_arm = ProjectileType.bullet,
    tf_weapon_particle_cannon = ProjectileType.energy_ball,
    tf_weapon_pep_brawler_blaster = ProjectileType.bullet,
    tf_weapon_pipebomblauncher = ProjectileType.pipebomb_remote,
    tf_weapon_pistol = ProjectileType.bullet,
    tf_weapon_pistol_scout = ProjectileType.bullet,
    tf_weapon_raygun = ProjectileType.energy_ring,
    tf_weapon_revolver = ProjectileType.bullet,
    tf_weapon_rocketlauncher = ProjectileType.rocket,
    tf_weapon_rocketlauncher_airstrike = ProjectileType.rocket,
    tf_weapon_rocketlauncher_directhit = ProjectileType.rocket,
    tf_weapon_rocketlauncher_fireball = ProjectileType.flame_ball,
    tf_weapon_scattergun = ProjectileType.bullet,
    tf_weapon_sentry_revenge = ProjectileType.bullet,
    // ???
    tf_weapon_shotgun_building_rescue = ProjectileType.arrow,
    tf_weapon_shotgun_hwg = ProjectileType.bullet,
    tf_weapon_shotgun_primary = ProjectileType.bullet,
    tf_weapon_shotgun_pyro = ProjectileType.bullet,
    tf_weapon_shotgun_soldier = ProjectileType.bullet,
    tf_weapon_smg = ProjectileType.bullet,
    tf_weapon_sniperrifle = ProjectileType.bullet,
    tf_weapon_sniperrifle_classic = ProjectileType.bullet,
    tf_weapon_sniperrifle_decap = ProjectileType.bullet,
    tf_weapon_soda_popper = ProjectileType.bullet,
    tf_weapon_spellbook = ProjectileType.throwable,
    tf_weapon_syringegun_medic = ProjectileType.syringe,
}

class ProjectileTypeGroup {
    kind = null
    constructor(kv)
    {
        local value = kv.GetKeyString("value")
        if (value == "")
        {
            throw "expected value for projectile type"
        }
        if (!(value in ProjectileType))
        {
            throw "invalid projectile type " + value
        }
        this.kind = ProjectileType[value]
    }
    function test(_p, weapon)
    {
        if (weapon == null || !(weapon instanceof CEconEntity))
        {
            return false
        }
        local attr = weapon.GetAttribute("override projectile type", 0)
        if (attr != 0) {
            return this.kind == attr
        } else {
            if (weapon.GetClassname() in projectile_maps)
            {
                return projectile_maps[weapon.GetClassname()] == this.kind
            }
        }
        return false
    }
}

group_classes["projectile"] <- ProjectileTypeGroup

local grules = null

class GamemodeGroup {
    gamemode = 0
    constructor(kv)
    {
        local value = kv.GetKeyString("value")
        if (value == "")
        {
            throw "expected value for gamemode"
        }
        if (!(value in gamemode_map))
        {
            throw "invalid gamemode " + value
        }
        this.gamemode = gamemode_map[value]
    }
    function test(_p, _w)
    {
        if (grules == null || !grules.IsValid())
            grules = Entities.FindByClassname(null, "tf_gamerules")
        return NetProps.GetPropInt(grules, "m_nGameType") == this.gamemode
    }
}

class Upgrade
{
    key = null
    name = null
    display = null
    attribute = null
    increment = null
    cap = null
    base_cost = null
    format_mode = null
    levels = 0
    needs_string = false
    base_value = null
    constructor(upgrade)
    {
        this.key = upgrade.GetName()
        this.name = upgrade.GetKeyString("name")
        this.attribute = upgrade.GetKeyString("attribute")
        local arr = false
        local i_str = upgrade.GetKeyString("increment")
        if (i_str.find(" ") != null)
        {
            arr = true
            local c_str = upgrade.GetKeyString("cap")
            this.increment = []
            this.cap = []
            foreach (segment in split(i_str, " "))
            {
                this.increment.append(segment.tofloat())
            }
            foreach (segment in split(c_str, " "))
            {
                this.cap.append(segment.tofloat())
            }
            if (this.increment.len() != this.cap.len())
            {
                throw "mismatch in cap and increment length!"
            }
        } else {
            this.increment = [upgrade.GetKeyFloat("increment")]
            this.cap = [upgrade.GetKeyFloat("cap")]
        }
        this.base_cost = upgrade.GetKeyInt("cost")
        this.format_mode = upgrade.GetKeyString("format_mode")
        if (this.format_mode == "")
        {
            this.format_mode = "percentage"
        }
        // there's lowk levels to ts
        if (this.format_mode == "additive")
        {
            this.base_value = array(cap.len(), 0.0)
        } else {
            this.base_value = array(cap.len(), 1.0)
        }
        local levels_arr = array(this.cap.len(), 0)
        for (local i = 0; i < this.cap.len(); i++)
        {
            local lvl = 0
            local inc = this.increment[i]
            local c = this.cap[i]
            local bv = this.base_value[i]
            if (inc < 0)
            {
                while (bv > c)
                {
                    bv += inc
                    lvl += 1
                }
            } else {
                while (bv < c)
                {
                    bv += inc
                    lvl += 1
                }
            }
            levels_arr[i] = lvl
        }

        this.levels = levels_arr[0]
        foreach (level in levels_arr)
        {
            if (level != this.levels)
            {
                printl("warning, mismatched autodetected level in array levels, freaky stuff may happen")
            }
        }

        local display = this.name
        if (!arr) {
            switch (this.format_mode)
            {
                case "percentage":
                    local v = this.increment[0] * 100.0
                    display = format(this.name, v)
                    break
                case "inverted_percentage":
                    local v = -this.increment[0] * 100.0
                    display = format(this.name, v)
                    break
                case "additive":
                    display = format(this.name, this.increment[0])
            }
        }
        this.display = display
        this.needs_string = arr
    }

    function CanApplyTo(player, weapon)
    {
        if (this.key in upgrade_file.loaded_groups)
        {
            local group = upgrade_file.loaded_groups[this.key]
            return group.test(player, weapon)
        }
        if (weapon != null)
        {
            printl("WARNING: a weapon upgrade has no associated group!")
        }
        return true
    }

    function GetCost(player, weapon)
    {
        local cost = this.base_cost.tofloat()
        foreach (discount in upgrade_file.upgrades.discounts)
        {
            if (discount.only_on != null && discount.only_on.find(this.key) == null)
            {
                DebugPrint("we aren't in list, continuing; for " + this.key + "; discount " + discount.name)
                continue
            }
            if (discount.filter != null)
            {
                local group = upgrade_file.loaded_groups[discount.filter]
                if (!group.test(player, weapon)) {
                    DebugPrint("failed filter test for discount " + discount.name)
                    continue
                }
            }
            DebugPrint("discount " + discount.name + " matches " + this.key + "!")
            switch (discount.action)
            {
                case "multiply":
                    cost *= discount.value
                    break
                default:
                    printl("FOR SOME FUCKING REASON WE SOMEHOW HAVE AN INVALID DISCOUNT TYPE")
            }
        }
        return cost.tointeger()
    }
}

class CanteenOption
{
    key = ""
    name = ""
    max_charges = 3
    duration_ratio = 1.0
    cost_multiplier = 1.0
    constructor(canteen)
    {
        this.key = canteen.GetName()
        this.name = canteen.GetKeyString("Name")
        if (this.name == "")
            throw "need name field"
        local max_charges = canteen.FindKey("MaxCharges")
        if (max_charges != null)
            this.max_charges = max_charges.GetInt()
        local duration_ratio = canteen.FindKey("DurationRatio")
        if (duration_ratio != null)
            this.duration_ratio = duration_ratio.GetFloat()
        local cost_multiplier = canteen.FindKey("CostMultiplier")
        if (cost_multiplier != null)
            this.cost_multiplier = cost_multiplier.GetFloat()
    }
}

upgrades <- {
    player_upgrades = [],
    item_upgrades = [],
    item_upgrade_map = {},
    player_upgrade_map = {},
    canteen_infos = {},
    discounts = []
}

canteen_options <- []
canteen_options_map <- {}

function ValidateFile()
{
    foreach (upgrade in upgrades.item_upgrades)
    {
        if (!(upgrade.key in loaded_groups))
        {
            DebugPrint(format("WARNING! A weapon upgrade (%s) has no associated group (IT WILL ALWAYS APPEAR!)", upgrade.key))
        }
    }
    foreach (group_key, group in loaded_groups)
    {
        if (group instanceof ReferenceGroup)
        {
            if (!(group.reference in loaded_groups))
            {
                DebugPrint(format("ERROR! A reference group (%s) is pointing to a non-existent group (%s)! THIS WILL CAUSE BREAKAGE!", group_key, group.reference))
            }
        }
    }
    foreach (key, canteen in upgrades.canteen_infos)
    {
        if (canteen.group != null)
        {
            if (!(canteen.group in loaded_groups))
            {
                DebugPrint(format("ERROR! A canteens filter (canteen %s) is pointing to a non-existent group (group %s)! THIS WILL CAUSE BREAKAGE!", key, canteen.group))
            }
        }
    }
    foreach (discount in upgrades.discounts)
    {
        if (discount.filter != null && !(discount.filter in loaded_groups))
        {
            DebugPrint(format("ERROR! A discount's filter (discount %s) is pointing to a non-existent group (group %s)! THIS WILL CAUSE BREAKAGE!", discount.name, discount.filter))
        }
        if (discount.only_on != null)
        {
            foreach (key in discount.only_on)
            {
                if (!(key in upgrades.item_upgrade_map) && !(key in upgrades.player_upgrade_map))
                {
                    DebugPrint(format("WARNING! A key in a discount's (%s) only_on filter is pointing to a non-existent upgrade (%s)! This is probably unintended!", discount.name, key))
                }
            }
        }
    }

}

function LoadUpgrades()
{
    loaded_groups = {}
    canteen_options.clear()
    upgrades.player_upgrades.clear()
    upgrades.item_upgrades.clear()
    upgrades.player_upgrade_map.clear()
    upgrades.item_upgrade_map.clear()
    upgrades.canteen_infos.clear()
    upgrades.discounts.clear()
    local file = FileToKeyValues("tf2c_pve_upgrades.cfg")
    if (file == null) {
        return
    }
    local groups = file.FindKey("Groups")
    if (groups == null)
    {
        printl("so no groups?")
        return
    }
    for (local group = groups.GetFirstSubKey(); group != null; group = group.GetNextKey())
    {
        local parsed_group = ParseGroup(group)
        loaded_groups[group.GetName()] <- parsed_group
    }
    local item_upgrades = file.FindKey("ItemUpgrades")
    if (item_upgrades != null)
    {
        for (local upgrade = item_upgrades.GetFirstSubKey(); upgrade != null; upgrade = upgrade.GetNextKey())
        {
            local tbl = Upgrade(upgrade)
            upgrades.item_upgrades.append(tbl)
            upgrades.item_upgrade_map[tbl.key] <- tbl
        }
    }
    local player_upgrades = file.FindKey("PlayerUpgrades")
    if (player_upgrades != null)
    {
        for (local upgrade = player_upgrades.GetFirstSubKey(); upgrade != null; upgrade = upgrade.GetNextKey())
        {
            local tbl = Upgrade(upgrade)
            upgrades.player_upgrades.append(tbl)
            upgrades.player_upgrade_map[tbl.key] <- tbl
        }
    }
    local canteen_upgrades = file.FindKey("CanteenUpgrades")
    if (canteen_upgrades != null)
    {
        // HACK: For some reason ammo is being autocapitialized and i GENUINELY have no clue why
        // so im forcing this to be lowercase
        for (local entry = canteen_upgrades.GetFirstSubKey(); entry != null; entry = entry.GetNextKey())
        {
            // hack: no way to check type, so just pray no one enters 0 as a cost
            if (entry.GetInt() != 0)
            {
                upgrades.canteen_infos[entry.GetName().tolower()] <- { cost = entry.GetInt(), group = null }
            } else {
                // try doing a more complicated system
                local tbl = { cost = 0, group = null}
                local cost_kv = entry.FindKey("cost")
                if (cost_kv == null)
                {
                    throw "cost must either be defined inline, or as a 'cost' key inside a subtable (note that inline 0 doesnt work)"
                }
                tbl.cost = cost_kv.GetInt()
                local group = entry.GetKeyString("filter_with")
                if (group != "")
                {
                    tbl.group = group
                }
                upgrades.canteen_infos[entry.GetName().tolower()] <- tbl
            }
        }
    }
    local discounts = file.FindKey("Discounts")
    if (discounts != null)
    {
        for (local entry = discounts.GetFirstSubKey(); entry != null; entry = entry.GetNextKey())
        {
            local action = entry.GetKeyString("action")
            if (action == "")
            {
                throw "action must be specified"
            }
            // Not technically required but may god have mercy on your soul if u omit it
            local filter = entry.GetKeyString("filter_with")
            if (filter == "")
                filter = null
            local only_on = null
            local only_on_kv = entry.FindKey("only_on")
            if (only_on_kv != null)
            {
                only_on = []
                for (local key = only_on_kv.GetFirstSubKey(); key != null; key = key.GetNextKey())
                {
                    only_on.append(key.GetString())
                }
            }
            local value = null
            switch (action)
            {
                case "multiply":
                    value = entry.GetKeyFloat("value")
                    break
                default:
                    throw "invalid action " + action
            }
            upgrades.discounts.append({
                name = entry.GetName(),
                action = action,
                filter = filter,
                only_on = only_on,
                value = value
            })
        }
    } else {
        printl("so no discounts?")
    }
    local canteen_opts_kv = file.FindKey("CanteenOptions")
    if (canteen_opts_kv != null)
    {
        for (local kv = canteen_opts_kv.GetFirstSubKey(), i = 0; kv != null; kv = kv.GetNextKey(), i++)
        {
            local v = CanteenOption(kv)
            canteen_options.append(v)
            canteen_options_map[v.key] <- v
        }
    }
    ValidateFile()
}