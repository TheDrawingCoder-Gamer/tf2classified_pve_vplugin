

/** 
 * @type {function}
 * @param {string} title
 * @param {[string]} options
 * @param {function} callback
 * @param {float} holdtime
 */
function CreateMenu(title, options, callback, holdtime = -1.0)
{
    local tbl = {
        holdtime = holdtime,
        title = title,
    }
    if (options.len() < 1 || options.len() > 10)
    {
        printl("options is incorrectly sized")
        return null
    }

    foreach (idx, option in options)
    {
        local name = format("Case%02d", idx + 1)
        tbl[name] <- option
    }
    local menu_ent = SpawnEntityFromTable("game_menu", tbl)

    if (menu_ent == null)
    {
        printl("failed to make game menu?")
        return null
    }
    menu_ent.ValidateScriptScope()
    for (local i = 1; i <= 10; i++)
    {
        local x = i
        menu_ent.GetScriptScope()["CBOnCase" + i] <- function()
        {
            // ?????????????
            callback(x)
        }
        menu_ent.ConnectOutput(format("OnCase%02d", i), "CBOnCase" + i)
    }
    menu_ent.GetScriptScope()["OnTimeoutCB"] <- function()
    {
        callback(-1)
    }

    menu_ent.ConnectOutput("OnTimeout", "OnTimeoutCB")

    return menu_ent
}

function ShowMenu(player, menu)
{
    EntFireByHandle(menu, "ShowMenu", "", 0, player, player)
}

function HideMenu(player, menu)
{
    EntFireByHandle(menu, "HideMenu", "", 0, player, player)
}