# Battlemod - Ashita v4 port (Phoenix XI)

## What this addon does
Battlemod is a chat-log formatter. It reads the combat/action packets your client already receives and rewrites the battle text in your chat log so it is shorter and easier to read:

- Condenses multi-target messages into one line (e.g. one AoE line instead of one line per mob).
- Combines repeated damage lines against the same target and can sum the damage.
- Cancels duplicate consecutive lines.
- Lets you recolor battle text and filter messages by actor (you, party, alliance, others, monsters) and per job.
- Optionally shows crafting results early.

What it does NOT do:

- No automation of any kind - it never casts, uses abilities, targets, or moves.
- Sends nothing to the server and never modifies or injects outgoing packets.
- Only changes how text is displayed on your own client. To do this it hides some incoming battle-message packets locally (so the original line is not printed) and prints its condensed line instead; nothing is changed server-side.

This is Byrth's Battlemod 3.31 (maintainer SnickySnacks) ported from Ashita v3 to Ashita v4. Combat log logic is unchanged; see [CHANGES.md](CHANGES.md) for every file that was changed.

## Files / DLLs
This addon is 100% Lua source. It uses **no compiled DLLs or native modules** - the lpack C module used by the original was replaced with a plain-Lua unpacker (`windower/pack.lua`). Every file the addon loads is in this repository.

## Download
Grab the latest zip from the [Releases page](../../releases/latest), extract it, and place the `battlemod` folder in `Ashita\addons\`.

## Screenshots
Screenshots are in the [`media/`](media/) folder.

**Before - default chat log (Battlemod unloaded):**

![Before](media/before.png)

**After - Battlemod loaded (condensed, color-coded actor → target lines):**

![After](media/after.png)

## Install
1. Download the zip from Releases (or copy this repo) and place the `battlemod` folder at `Ashita\addons\battlemod\` (the main file must be `Ashita\addons\battlemod\battlemod.lua`).
2. In game: `/addon load battlemod`
3. Optional: add `/addon load battlemod` to your `scripts\default.txt` to load it automatically.

Commands are `/bm <command>` (or `/battlemod <command>`), e.g. `/bm help`, `/bm simplify`, `/bm condensedamage`.
Settings, colors, and filters are created in `battlemod\data\` on first load.

## What changed for Ashita v4
- `windower\shim.lua` rewritten for the Ashita v4 API (the original targeted Ashita v3).
- `windower\pack.lua` replaced with a pure-Lua unpacker (lpack does not ship with v4).
- The `windower` folder is now a real folder inside `battlemod` (the original was a symlink that breaks on Windows).
- `windower\resources.lua` uses a fixed list of resource files instead of listing the directory.
- `battlemod.lua` now declares the v4 `addon.*` header.

---

Author: Byrth

Version: 3.21

Date: 20/9/15

Battlemod, packet version

Abbreviation: //bm

Commands:

Toggles:  
* simplify - Condenses battle text using custom messages (Default: True)
* condensetargets - Collapse similar messages with multiple targets (Default: True)
    * targetnumber - Toggle condensed target number display (Default: True)
    * condensetargetname - Toggle target name condensation (Default: False)
    * oxford - Toggle use of oxford comma (Default: True)
    * commamode - Toggle comma-only mode (Default: False)
* condensedamage - Collapses similar damage messages with the same target (Default: True)
    * swingnumber - Toggle condensed damage number display (Default: True)
    * sumdamage - Sums condensed damage if true, comma-separated if false (Default: True)
    * condensecrits - Condenses critical hits and normal hits together (Default: False)
* cancelmulti - Cancels multiple consecutive identical lines (Default: True)
* showonernames - Shows the name of the owner on pet messages (Default: False)
* crafting - Toggle early display of crafting results (Default: True)

Utilities:  
* colortest - Shows the 509 possible colors for use with the settings file
* reload - Reloads the settings file
* unload - unloads Battlemod
* help - shows a menu of these commands in game

Purpose: To allow chat log customization.

Settings Files:  
The settings files for battlemod are composed of 3 to 25 xml files (depending on how much you like unique filters). XML files can be opened with Notepad, edited, and saved safely. If you are going to "Save As..." an xml from Notepad, be sure to change "Text Documents (.txt)" to "All Files" file type and make sure the file ends in ".xml"  

* data/settings.xml         - contains basic flags that control the features of the program.  
* data/colors.xml           - contains all the color codes relevant to the program, which can be adjusted using colors from the colortext command.  
* filters/filters.xml       - contains the chat filter settings and is explained more thoroughly therein.  
* filters/filters-<job>.xml - Several examples are provided, but these are specific filter files that will load for your individual jobs. You can use this to, for instance, make sure your healing jobs can always see damage taken (by unfiltering the <monsters></monsters> section or make sure your zerg jobs don't have to see the entire alliance's damage spam. The filter file is organized by actor, so if you wanted to filter by target you would have to go through each class of actor and change the setting that affected the given target.  
