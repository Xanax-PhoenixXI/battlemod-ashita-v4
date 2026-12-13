# Changes from the original

Base: Battlemod 3.31 by Byrth (maintainer SnickySnacks), from
https://gitlab.com/farmboy0/ashita-addons/-/tree/master/battlemod
That version only ran on Ashita v3. The combat log logic is unchanged.

Only these four code files were changed. Every other included file is identical to the original.

- `windower/shim.lua` - rewritten for Ashita v4. Maps Windower-style events
  (load, unload, addon command, incoming text, incoming/outgoing chunk) to the
  v4 `ashita.events` API, reads party/player/mob data through
  `AshitaCore:GetMemoryManager()`, prints with `AddChatMessage`, and runs its
  own small scheduler on `d3d_present` for delayed messages.
- `windower/pack.lua` - plain-Lua replacement for the lpack C module
  (`string.unpack`), so no native DLL is needed.
- `windower/resources.lua` - loads a fixed list of the bundled `res/` files
  instead of listing the directory.
- `battlemod.lua` - added the Ashita v4 `addon.*` header and a `package.path`
  line so the bundled `windower/` libraries are found.

Other changes:

- `readme.md` - added Ashita v4 install notes.
- Removed unused shared libraries Battlemod never loads: `windower/images.lua`,
  `windower/luau.lua`, `windower/texts.lua`, and the library `windower/readme.md`.
- The original repo's `battlemod/windower` was a symlink, which breaks on
Windows. The libraries are now real files in `windower/`.

## What it does and does not do

- Only reformats and condenses chat and battle messages on your own client.
- Does not automate any actions and sends nothing to the server.
- The only command it issues is `/addon unload battlemod`, when you type `/bm unload`.
