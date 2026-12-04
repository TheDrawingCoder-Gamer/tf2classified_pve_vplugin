local TfeMapFix = this

function MatchFilter(entity, filter)
{
    foreach (id, value in filter)
    {
        local res = entity.GetKeyValue(id)
        if (value instanceof regexp)
        {
            if (!value.match(res))
                return false
        } else if (value != res)
        {
            return false
        }
    }

    return true
}

class BaseStripEntry
{
    filter = null
    constructor(filter)
    {
        this.filter = filter
    }
}

class FilterStripEntry extends BaseStripEntry {}

class StripBasedSetup
{
    /**
     * @type {[BaseStripEntry]}
     */
    stripper_cfg = null
    constructor(cfg)
    {
        this.stripper_cfg = cfg
    }

    function OnRoundStart()
    {
        foreach (item in this.stripper_cfg)
        {
            if (item instanceof TfeMapFix.FilterStripEntry)
            {
                for (local entity = Entities.First(); entity != null; entity = Entities.Next(entity))
                {
                    if (entity != null && entity.IsValid())
                    {
                        if (TfeMapFix.MatchFilter(entity, item.filter))
                        {
                            entity.Kill()
                        }
                    }
                }
                
            }
        }
    }
}


pl_toy_fort <- StripBasedSetup([
    FilterStripEntry({
        classname = "trigger_teleport"
    })
])