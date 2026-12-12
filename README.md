# cod2-shotmod

A small mod for Call of Duty 2 multiplayer (PC, v1.3) that saves your exact view and state for a screenshot, and puts them back later, so you can take the same shot again: after changing a setting, in another build of the game, or on another day.

A view holds where you are and where you look, whether you're a spectator or playing, and whether the HUD is shown. If you're playing, it also holds your team, class, the weapon in your hands, your stance, whether you're aiming down the sights, and your soldier's body, head and helmet. Every player saves and restores their own views, so several players can stage a shot together.

No game files are included. The installer reads the one game script it patches from your own copy of the game.

## Requirements

- Call of Duty 2 multiplayer, v1.3
- Python 3.10+ (standard library only)

## Install

```
python cod2_shotmod.py install "C:\Games\COD2\main"
```

This writes `zzz_shotmod.iwd` to the game's `main` folder. It holds:

- `maps/mp/gametypes/_shotmod.gsc`: the view script.
- `maps/mp/gametypes/_callbacksetup.gsc`: the game's own script, patched to start the view script in every gametype. The game loads archives in name order, so this copy wins over the stock one.
- `ui_mp/scriptmenus/shot*.menu`: small menus the script uses to change your stance and aim, and to read whether your HUD is shown. Scripts can't do those directly, but a menu can run a console command on your game.

Every player needs the same `zzz_shotmod.iwd`: the server reads the scripts, and each player's game runs the menus. Installs of the same version are byte-identical, so players can install it themselves.

### Mod folder

If you play with a mod folder (`+set fs_game mymod`), install into it instead:

```
python cod2_shotmod.py install "C:\Games\COD2\mymod"
```

If the mod has its own `_callbacksetup.gsc`, the installer uses it as the base, so the mod keeps its changes. Otherwise, it'll look for the file in a `main` folder next to the mod folder.

### Game folder elsewhere

If the mod folder isn't next to the game's `main` folder, tell the installer where `main` is with `--main`:

```
python cod2_shotmod.py install "D:\Code\mymod" --main "C:\Games\COD2\main"
```

A mod's own `_callbacksetup.gsc` is still used as the base: it's the copy the game runs. `--main` also helps if the installer can't read your `main` archives, for example when another tool has recompressed them: point it at a stock install's `main` folder instead.

## Use

Host a local game with `devmap`. For example:

```
CoD2MP_s.exe +set cg_draw2D 0 +set g_gametype dm +devmap mp_toujane
```

`devmap` loads the map with cheats on. The HUD setting (`cg_draw2D`) is cheat-protected, and `map` resets it as the map loads. [`examples/SCREENSHOTS.bat`](examples/SCREENSHOTS.bat) does this, and binds F11 to toggle the HUD.

Spectating flies fast for fine positioning. [`examples/spectate_speed.cfg`](examples/spectate_speed.cfg) binds F7 to step the spectator speed through 1, 0.1 and 0.01 (`player_spectateSpeedScale`). Copy it to the game's `main` folder, or your mod folder: `SCREENSHOTS.bat` loads it, or load it yourself with `/exec spectate_speed.cfg`. The speed is a server setting, so only the host can change it, and only in a `devmap` game. Edit the file to change the speeds.

In the console:

- `/openScriptMenu shot save:NAME` saves your view as NAME.
- `/openScriptMenu shot NAME` restores it.

Any player can use these, and they work as binds, which makes restaging a shot one key press:

```
/bind F5 "openScriptMenu shot jeep"
```

The host can also type `/set shot save NAME` and `/set shot NAME`.

Restoring closes any open menu, then changes only what differs from the view:

- The HUD is shown or hidden as it was.
- A spectator view puts you there as a spectator, floating with no weapon in view.
- A playing view switches your team and class if they differ, through the game's own team and class menus, so the game spawns you as usual. You're then moved into place, given the weapon you held, dressed as the soldier you were, and put in the saved stance and aim. You keep that soldier when you respawn, until you change team.

Views only restore on the map they were saved on. A soldier's models must be loaded by the map, which happens for every soldier the map's team can be, so a view's soldier restores wherever its map plays the same soldier types: a mod or build that changes them can't wear soldiers saved before. Gametypes that don't let you spawn mid-round, like Search & Destroy, can't restore playing views until the next round.

## Changing your soldier

While playing, or as the camera after a [swap](#looking-at-your-soldier), you can change your soldier's body, head and helmet:

- `/openScriptMenu shot body:next` puts on the next body, and `body:prev` the one before. `head` and `helmet` work the same way.
- `/openScriptMenu shot head:3` picks a head by number, and `head:boon` the first head whose name contains `boon`.
- `/openScriptMenu shot head` prints your head and the numbered list to choose from. Likewise `body` and `helmet`.
- `/openScriptMenu shot helmet:none` takes your helmet off.
- `/openScriptMenu shot soldier:random` lets the game pick a soldier again, and `soldier` prints your body, head and helmet.

Each one works as a bind. For example, to flip through looks on the keypad:

```
/bind KP_7 "openScriptMenu shot body:next"
/bind KP_8 "openScriptMenu shot head:next"
/bind KP_9 "openScriptMenu shot helmet:next"
```

The host can also type these as `/set shot head next` and so on.

The choices are every body, head and helmet the game dresses your team in on this map, mixed however you like. A soldier can only wear models the map loaded, and this way the mod only offers those, including with mods that bring their own soldiers. The lists are sorted by name, so the numbers stay the same each time the map loads.

Your soldier stays the same when you respawn, until you change team. Saving a view records it like the rest of your state. A view named `body`, `head`, `helmet`, `soldier` or `swap` can't be restored, since those names run commands.

## Looking at your soldier

The game's camera is always the player: you either play your soldier and see through their eyes, or spectate. To look at your own soldier while staging a shot, swap:

```
/bind F6 "openScriptMenu shot swap"
```

- While playing, swap leaves a stand-in where you are: a copy of your soldier, posed as they stand, like the body the game leaves when a player dies. Like a body, it doesn't hold your weapon. You become a spectator, floating a few steps behind the soldier the first time, and where you last left the camera after that.
- As that camera, swap puts you back in the stand-in's place, with the same soldier, weapon, stance and aim, and the stand-in disappears. The camera's spot is remembered for the next swap.

As the camera, the commands for changing your soldier change the stand-in instead, and you come back wearing the new look. Restoring a spectator view moves the camera and keeps the stand-in. Restoring a playing view takes you out of the camera, the same as swapping back. If the game doesn't respawn you, you stay the camera and the stand-in stays put: swap again to retry. Gametypes that don't let you spawn mid-round, like Search & Destroy, can't swap back to the soldier until the next round.

## The views file

Views are saved in `scriptdata/shotmod.cfg` in the game folder in use: `main`, or the mod folder. One view per line:

```
name,map,state,team,class,weapon,stance,ads,x,y,z,pitch,yaw,roll,hud,body,head,helmet
jeep,mp_toujane,spectator,spectator,none,none,stand,0,1767.6,213.915,48.6523,34.7882,104.837,0,0,none,none,none
crouchads,mp_toujane,playing,allies,m1garand_mp,m1garand_mp,crouch,1,254.735,1385.79,-5.60219,-2.19177,1.14258,0,0,xmodel/playerbody_british_africa02,xmodel/head_british_boon,xmodel/helmet_british_afrca
```

It's a CSV file with a `.cfg` name: with `sv_pure 1`, the game only lets scripts read unpacked `.cfg` and `.menu` files. Lines the mod writes end with a comma, which is harmless.

Saving a name again adds a new line, and restoring uses the last one. The file is plain text: edit it, or copy it between installs and mod folders to take the same shots in each. A view without `hud` leaves the HUD alone, and one without `body,head,helmet` keeps the soldier the game picked for you. A `head` or `helmet` of `none` means the soldier has none. A line with just `name,map,state,x,y,z,pitch,yaw,roll` only restores where you are and where you look.

## Notes

- The game prints a warning in the console for each message the mod shows on screen. It's harmless.
- The HUD flickers briefly when you save, and after a restore that changes your stance or aim.

## License

MIT, for the code in this repository. Call of Duty 2 and its game files belong to their owners.
