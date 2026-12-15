# TF2 Classified; Engineer Fortress

This is a vplugin for TF2 Classified, based on [MoonlyDays/TF2_EngineerPVE](https://github.com/MoonlyDays/TF2_EngineerPVE/tree/master).

ONLY for TF2 Classified - this vscript uses many mapbase specific functions that live TF2 doesn't have.

NOTE: The sourcemod plugins IN THIS REPO (right now) aren't required for core gameplay - they are moreso tests of the khook branch which I run

The Be the robot plugin is required for bots to appear as robots. This will NOT break if the plugin is missing, you'll just get console spam

This is actually moreso a mega repo for all things related to EF on my test server.

THIS BY DEFAULT REQUIRES NOWP! Otherwise, the canteen will be broken, as well as the default weapon selection given to engineers being broken.


## Freaky Features

In General
* Sourcemod admin level integration with tf2c_tmp_bridge plugin (higher level commands will check for appropiate admin permission levels)
    * If you don't have sourcemod installed on your dedicated server, these commands will be disabled
    * On listen servers without sourcemod, _all_ commands will be enabled for the server host.
* Sourcemod is NOT required! It merely has optional integrations

For Upgrades:

* Custom (ugly) menu with custom (awesome) config file that isnt as restrictive as normal MvM upgrades
    * If there's an attribute for it, you can probably make it an upgrade.
    * By default, matches live TF2 as closely as I could (excepting some prices), and adds a radius buff to nader.
* If you like programming, a way to add more canteen abilities
    * Check canteen_table and effect_table in pve_upgrades.nut!

For Engineer Fortress:
* Customizable config file with bot names, attribute and weapon selection, and difficulty settings
* Convert CTF Maps into asymmetric maps
* Building a sentry
* Erecting a dispenser

## Features TODO

Note that many maps require special handling that isn't implemented yet!

This project really made me appreciate Bangerz.TF even more because it shows how each
map is tested to make sure it works.

Most payload maps should JUST WORK.

Most CTF maps with the above conversion should JUST WORK, but if they don't have
spawn shutter doors it may end up breaking as players will be able to walk out during
setup (with all the setup buffs, before the bots got a chance to place a foothold down).

CP maps work only if they are Attack/Defense already. The balance of said maps may be questionable,
especially if they aren't linear maps. Examples of maps that are trivial are Gravel Pit, Junction, DeGroot Keep,
Steel
(any map [on the wiki not listed as Linear](https://wiki.teamfortress.com/wiki/Control_Point_(game_mode)#Attack.2FDefend) is
usually busted)

Any other map will likely not be balanced at all.

TODO:
- [ ] Make symmetric capture points attack/defend
- [ ] Doomsday
- [ ] Make CTF somewhat difficult with higher playcounts (bot crits on cap, etc.)
- [ ] Fix DeGroot Keep (and other pyramid style maps, like wafflehouse or junction)
- [ ] Lock last control point of centralized-style maps
- [ ] Figure out why non-sourcemod (listen server) is crashing


## Thanks

* Dynamilk, for hosting Bangerz.tf
* murderousIntent, for giving me access to the Rock the Upgrades code for 3 days
* MoonlyDays, for programming the original One Thousand Engineers sourcemod plugin
* Uncle Dane, for making me aware of this gamemode and commissoning MoonlyDays in the first place

