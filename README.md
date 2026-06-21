# Prestige

A standalone AzerothCore ALE/Lua module letting a max-level character reset back to level 1 via a dedicated gossip NPC. Prestige has no built-in rewards and no opinion on what a reset is "worth" - any other module can hook in and react however it wants.

Based on [Youpeoples/Prestige-and-Draft-Mode](https://github.com/Youpeoples/Prestige-and-Draft-Mode), where most of this logic originally came from.

**Work in progress** - see Todo below.

## Requirements

- [ALE](https://github.com/azerothcore/mod-ale) ("AzerothCore Lua Engine") installed and running.

## Setup

1. Symlink (or copy) `serverside/prestige/` into ALE's configured script path (`lua_scripts/prestige` by default - see `ALE.ScriptPath` in `mod_ale.conf`).
2. Apply the SQL in `sql/` - `01_schema.sql` against `acore_characters`, `02_npc.sql` against `acore_world`.
3. `02_npc.sql` adds a `creature_template` row and an `npc_text` row, both loaded into memory once at worldserver startup - a full restart is needed after applying it (not just `.reload ale`).
4. `.reload ale` to load the Lua.

## How it works

- Trigger: gossip with the Prestige NPC (`creature_template` entry 900100, model borrowed from the real Chromie - her own rows are never touched).
- Greeting text (`npc_text` 900100) explains what prestiging does. Below it, a Prestige option is always shown - green with a confirmation popup if eligible, red (listing exactly which requirement is unmet, on click) otherwise - plus a "Never mind" option. Both branches always show two options: a gossip menu with only one option and no popup/code gets auto-selected by the client instead of ever showing the menu.
- Requires level 60 (configurable), 10 free bag slots, and no active pet.
- Resets to level 1 (55 for Death Knights). Spells/talents, action bars, quest progress, and any tamed pet are wiped.
- Equipped gear is removed by item instance (not entry+count, which could grab a different copy of the same item) and mailed back in a single mail with normal stationery (shows the item's icon, not the Blizzard/GM envelope) - split across multiple mails only if there are more than 12 equipped items.
- Starting gear comes from `charstartoutfit_dbc` (the real client `CharStartOutfit.dbc`, keyed by race/class/gender) - not `playercreateinfo_item`, which is empty on this server except for one Death Knight row. Starting location comes from `playercreateinfo`.
- Tracks prestige count per character in its own `prestige_stats` table.
- Logout is announced via chat plus a ticking on-screen notification, then the player is teleported to their real starting location and logged out.

## Rewards are entirely pluggable

Prestige fires a generic event once a reset completes and has no knowledge of who's listening or what they do. `prestige_api.lua` exposes:

```lua
local PrestigeAPI = require("prestige_api")

PrestigeAPI.RegisterOnPrestigeHandler(function(player, context)
    -- context.newPrestigeLevel: number
end)
```

Any other Lua module can register a handler to react to a prestige however it wants - granting currency, levels, items, achievements, anything - without Prestige needing to know that module exists at all.

## Architecture

- `prestige.lua` - the gossip NPC, eligibility checks, and the actual reset logic (level/spells/talents/quest-progress/pet wipe, starting gear/location, equipped-gear mailing). Calls `PrestigeAPI.FireOnPrestige` once the reset completes; otherwise has no knowledge of any other system.
- `prestige_api.lua` - `RegisterOnPrestigeHandler`/`FireOnPrestige`, the only way this module talks to anything else.
- `prestige_config.lua` - every tunable (NPC entry, required level, bag slots, logout delay, mail text).

## Todo

- Configurable wipe of achievements and skills (professions, weapon skills, etc.) on prestige, if those should also be reset.
