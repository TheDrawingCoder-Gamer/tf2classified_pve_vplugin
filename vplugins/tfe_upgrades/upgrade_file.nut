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

local ParseGroup = function[this](kv)
{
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
        return Slots.GetSlot(weapon) == this.slot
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

    function test(player, weapon)
    {
        return weapon.GetClassname() == this.cls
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


// TODO
group_classes["has_regen_bar"] <- DummyFalseGroup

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

// HACK: On TF2C, weapon.IsMeleeWeapon isn't real, so i'm just using weapon slot and praying
local IsMeleeGroup = {
    test = function(_p, weapon) {
        return (weapon instanceof CBaseCombatWeapon) && weapon.GetSlot() == 2
    }
}.setdelegate(SingletonDelegate)


group_classes["is_melee"] <- IsMeleeGroup

local UsesClipsGroup = {
    test = @(_p, weapon) (weapon instanceof CBaseCombatWeapon) && weapon.UsesClipsForAmmo1() && weapon.GetMaxClip1() > 1
}.setdelegate(SingletonDelegate)

group_classes["uses_clips"] <- UsesClipsGroup


local HasInfiniteReserveGroup = {
    test = @(_p, weapon) (weapon.GetClassname() == "tf2c_weapon_heallauncher") || weapon.GetAttribute("energy weapon no ammo", 0) > 0
}.setdelegate(SingletonDelegate)


group_classes["has_infinite_reserve"] <- HasInfiniteReserveGroup

local IsTeleporterPDAGroup = {
    test = @(_p, weapon) (weapon instanceof CEconEntity) && weapon.GetAttribute("teleporter is jump pad", 0) != 0
}.setdelegate(SingletonDelegate)

group_classes["is_teleporter_pda"] <- IsTeleporterPDAGroup

local CanAirblastGroup = {
    test = @(_p, weapon) (weapon instanceof CEconEntity) && weapon.GetAttribute("airblast disabled", 0) == 0
}.setdelegate(SingletonDelegate)

group_classes["can_airblast"] <- CanAirblastGroup

local ReloadsSinglyGroup = {
    test = @(_p, weapon) (weapon instanceof CBaseCombatWeapon) && weapon.ReloadsSingly()
}.setdelegate(SingletonDelegate)


group_classes["reloads_singly"] <- ReloadsSinglyGroup

local ammo_types = {
    primary = 1,
    secondary = 2,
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
        return (weapon instanceof CBaseCombatWeapon) && weapon.GetPrimaryAmmoType() == this.kind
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
    flame_ball = 30
}


// HACK: There's no clean way to get the projectile type of a weapon,
// so i'm keeping a map of all the builtin class defaults
local projectile_maps = {
    tf2c_weapon_aagun = ProjectileType.bullet,
    // tf2c_weapon_brick =
    // tf2c_weapon_coilgun
    // tf2c_weapon_cyclops
    tf2c_weapon_doubleshotgun = ProjectileType.bullet,
    // tf2c_weapon_heallauncher
    tf2c_weapon_hunting_revolver = ProjectileType.bullet,
    // tf2c_weapon_nailgun
    // tf2c_weapon_tranq
    tf_weapon_cannon = ProjectileType.cannonball,
    tf_weapon_charged_smg = ProjectileType.bullet,
    tf_weapon_cleaver = ProjectileType.cleaver,
    // tf2c projectile arrow??????
    // NOTE: This is a blatant lie (it uses a custom arrow type for tf2c), but that doesnt REALLY matter that much for our purposes
    tf_weapon_compound_bow = ProjectileType.arrow
    tf_weapon_crossbow = ProjectileType.healing_bolt,
    tf_weapon_drg_pomson = ProjectileType.energy_ring,
    tf_weapon_flaregun = ProjectileType.flare,
    tf_weapon_flaregun_revenge = ProjectileType.flare,
    tf_weapon_grapplinghook = ProjectileType.grapplinghook,
    // tf_weapon_grenade_mirv = mirv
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
        if (!(weapon instanceof CEconEntity))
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

upgrades <- {
    player_upgrades = [],
    item_upgrades = [],
    item_upgrade_map = {},
    player_upgrade_map = {}
}

function SharedUpgradeLoader(upgrade)
{
    local name = upgrade.GetKeyString("name")
    local attribute = upgrade.GetKeyString("attribute")
    local arr = false
    local i_str = upgrade.GetKeyString("increment")
    local increment = null
    local cap = null
    if (i_str.find(" ") != null)
    {
        arr = true
        local c_str = upgrade.GetKeyString("cap")
        increment = []
        cap = []
        foreach (segment in split(i_str, " "))
        {
            increment.append(segment.tofloat())
        }
        foreach (segment in split(c_str, " "))
        {
            cap.append(segment.tofloat())
        }
        if (increment.len() != cap.len())
        {
            throw "mismatch in cap and increment length!"
        }
    } else {
        increment = [upgrade.GetKeyFloat("increment")]
        cap = [upgrade.GetKeyFloat("cap")]
    }
    local cost = upgrade.GetKeyInt("cost")
    local format_mode = upgrade.GetKeyString("format_mode")
    if (format_mode == "")
    {
        format_mode = "percentage"
    }
    // there's lowk levels to ts
    local levels = 0
    local base_value = null
    if (format_mode == "additive")
    {
        base_value = array(cap.len(), 0.0)
    } else {
        base_value = array(cap.len(), 1.0)
    }
    local levels_arr = array(cap.len(), 0)
    for (local i = 0; i < cap.len(); i++)
    {
        local lvl = 0
        local inc = increment[i]
        local c = cap[i]
        local bv = base_value[i]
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

    levels = levels_arr[0]
    foreach (level in levels_arr)
    {
        if (level != levels)
        {
            printl("warning, mismatched autodetected level in array levels, freaky stuff may happen")
        }
    }

    local display = name
    if (!arr) {
        switch (format_mode)
        {
            case "percentage":
                local v = increment[0] * 100.0
                display = format(name, v)
                break
            case "inverted_percentage":
                local v = -increment[0] * 100.0
                display = format(name, v)
                break
            case "additive":
                display = format(name, increment[0])
        }
    }
    local tbl = {
        name = name,
        display = display,
        key = upgrade.GetName(),
        attribute = attribute,
        increment = increment,
        cap = cap,
        levels = levels,
        cost = cost,
        base_value = base_value,
        needs_string = arr
    }
    return tbl
}

function LoadUpgrades()
{
    loaded_groups = {}
    upgrades.player_upgrades.clear()
    upgrades.item_upgrades.clear()
    upgrades.player_upgrade_map.clear()
    upgrades.item_upgrade_map.clear()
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
            local tbl = SharedUpgradeLoader(upgrade)
            upgrades.item_upgrades.append(tbl)
            upgrades.item_upgrade_map[tbl.key] <- tbl
        }
    }
    local player_upgrades = file.FindKey("PlayerUpgrades")
    if (player_upgrades != null)
    {
        for (local upgrade = player_upgrades.GetFirstSubKey(); upgrade != null; upgrade = upgrade.GetNextKey())
        {
            local tbl = SharedUpgradeLoader(upgrade)
            tbl.only_on <- null
            if (!upgrade.IsKeyEmpty("only_on"))
            {
                tbl.only_on <- class_map[upgrade.GetKeyString("only_on")]
            }
            upgrades.player_upgrades.append(tbl)
            upgrades.player_upgrade_map[tbl.key] <- tbl
        }
    }
}