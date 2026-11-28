::ROOT <- getroottable()

local MAXCLIENTS = MaxClients()

// each player gets their own menu since they can only see one at a time
local game_menus = array(MAXCLIENTS, null)
if ("TF2C_PVE_gamemenus" in ::ROOT)
{
    game_menus = ::ROOT.TF2C_PVE_gamemenus
} else {
    ::ROOT.TF2C_PVE_gamemenus <- game_menus
    
}

local function CreateMenu(title, options, callback, holdtime = -1.0)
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
        if (option == null) {
            continue
        }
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
            callback(x - 1)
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

class GameMenu {
    title = null
    options = null
    callback = null
    constructor(title, options, cb)
    {
        if (options.len() < 1 || options.len() > 10)
        {
            throw "invalid options length for single page gamemenu"
        }
        this.title = title
        this.options = options
        this.callback = cb
    }

    /** 
     * @type {function}
     * @param {CTFPlayer} player
     */
    function show_to(player)
    {
        local c_idx = player.entindex() - 1
        if (game_menus[c_idx] != null && game_menus[c_idx].menu != null && game_menus[c_idx].menu.IsValid())
        {
            game_menus[c_idx].menu.Kill()
        }
        local menu = CreateMenu(this.title, this.options, this.callback)
        game_menus[c_idx] = { menu = menu }
        EntFireByHandle(menu, "ShowMenu", "", 0, player, player)
    }
}

const PAGE_SIZE = 6

class PaginatedGameMenu
{
    title = null
    options = null
    callback = null
    close_name = null
    extra_force_close = false
    page_count = 0
    page_len = PAGE_SIZE
    constructor(title, options, cb, extras = {})
    {
        this.title = title
        this.options = options
        this.callback = cb
        this.close_name = "close_name" in extras ? extras.close_name : "Close"
        this.extra_force_close = "extra_force_close" in extras ? extras.extra_force_close : "close_name" in extras
        this.page_len = "page_len" in extras ? extras.page_len : PAGE_SIZE
        this.page_count = ceil(options.len().tofloat() / this.page_len).tointeger()
        
    }

    // worse than 9/11?
    function show_to(player, page = 0)
    {
        local c_idx = player.entindex() - 1
        if (game_menus[c_idx] != null && game_menus[c_idx].menu != null && game_menus[c_idx].menu.IsValid())
        {
            game_menus[c_idx].menu.Kill()
        }
        local opts = []
        local minRange = page * this.page_len
        if (minRange > this.options.len())
        {
            page = 0
            minRange = 0
        }
        local maxRange = (page + 1) * this.page_len
        for (local i = minRange; i < maxRange; i++)
        {
            // do this so that even if a page is smaller than max amount, the pagination buttons are still the same
            if (i < this.options.len())
                opts.append(this.options[i])
            else
                opts.append(null)
        }
        local prevBtn = opts.len()
        opts.append("Previous")
        local nextBtn = opts.len()
        opts.append("Next")
        local closeBtn = opts.len()
        opts.append(this.close_name)
        if (this.extra_force_close) {
            opts.append("Close")
        }
        local our_cb = this.callback
        local us = this
        local cb = function(x)
        {
            if (x < 0) {
                our_cb(x)
            } else if (x < prevBtn)
            {
                our_cb(minRange + x)
            } else if (x == prevBtn)
            {
                local new_page = page - 1
                if (new_page < 0)
                {
                    new_page = us.page_count - 1
                }
                if (new_page < 0)
                {
                    // FUCK!
                    new_page = 0
                }
                us.show_to(player, new_page)
            } else if (x == nextBtn) {
                local new_page = page + 1
                if (new_page == us.page_count)
                {
                    new_page = 0
                }
                us.show_to(player, new_page)
            } else if (x == closeBtn) {
                // close
                our_cb(-2)
            }
            // else if force close, do nothing (calling would let us reopen the menu)
        }
        local title = format("%s (%d/%d)", this.title, page + 1, this.page_count)
        local menu = CreateMenu(title, opts, cb)
        game_menus[c_idx] = { menu = menu, page = page }
        EntFireByHandle(menu, "ShowMenu", "", 0, player, player)
    }
}

function CloseMenuFor(player, graceful = false)
{
    local c_idx = player.entindex() - 1
    if (game_menus[c_idx] != null && game_menus[c_idx].menu != null && game_menus[c_idx].menu.IsValid())
    {
        EntFireByHandle(game_menus[c_idx].menu, "HideMenu", "", 0, player, player)
        if (!graceful)
        {
            EntFireByHandle(game_menus[c_idx].menu, "Kill", "", 0.05, null, null)
        }
    }
}

function ForceCloseMenuFor(player)
{
    CloseMenuFor(player, false)
}

function DumpMenuForPlayer(player)
{
    local c_idx = player.entindex() - 1
    if (game_menus[c_idx] != null) {
        if (game_menus[c_idx].menu != null && game_menus[c_idx].menu.IsValid())
        {
            ClientPrint(player, HUD_PRINTCONSOLE, format("Player has menu entity [ent: %d]", game_menus[c_idx].menu.entindex()))
        } else {
            ClientPrint(player, HUD_PRINTCONSOLE, "Player has invalid menu entity")
        }
    } else {
        ClientPrint(player, HUD_PRINTCONSOLE, "Player has never opened a menu?")
    }
}