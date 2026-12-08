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
* Building a sentry
* Erecting a dispenser

## Thanks

* Dynamilk, for hosting Bangerz.tf
* murderousIntent, for giving me access to the Rock the Upgrades code for 3 days
* MoonlyDays, for programming the original One Thousand Engineers sourcemod plugin
* Uncle Dane, for making me aware of this gamemode and commissoning MoonlyDays in the first place

