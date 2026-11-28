
const TF_SLOT_PRIMARY = 0
const TF_SLOT_SECONDARY = 1
const TF_SLOT_MELEE = 2
const TF_SLOT_PDA = 3
const TF_SLOT_PDA2 = 4


function IsEquippedAsWeapon(weapon)
{
    // Only these support ANY form of upgrades (and thus need to be kept track of)
    return (weapon instanceof CTFWeaponBase) ||
        weapon.GetClassname() == "tf_wearable_demoshield"
}

function GetSlot(weapon)
{
    if (weapon instanceof CTFWeaponBase)
    {
        return weapon.GetSlot()
    } else if (weapon.GetClassname() == "tf_wearable_demoshield")
    {
        return TF_SLOT_SECONDARY
    }
    return null
}