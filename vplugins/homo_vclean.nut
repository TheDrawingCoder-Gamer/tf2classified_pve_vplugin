IncludeScript("tfe_inc/sm_bridge")

if (!::SM_IsPresent)
{
    Entities.EnableEntityListening()
    Hooks.Add(Entities, "OnEntityCreated", function(entity)
    {
        if (entity.GetClassname() == "tf_ragdoll")
        {
            entity.Kill()
        }
    }, "HOMO_VCLEAN")
}