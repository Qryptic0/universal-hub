# Universal Hub

One script for every Roblox game. It loads the hub made for the game you are in, and a default hub everywhere else.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua", true))()
```

Keep the `true`: without it Roblox reuses the copy it downloaded earlier until you close the game, so you would miss updates.

| File | Purpose |
| --- | --- |
| `hub.lua` | Picks and loads the right hub. The list of games is at the top |
| `fish_evolve.lua` | Hub for Fish Evolve: swim speed, field of view, best food markers, Auto Eat, hunting, fight info, danger radar, and evolution advice |
| `roworld.lua` | Hub for RoWorld: an autopilot that picks a start, takes land, attacks, builds, sends boats, launches missiles and makes alliances, plus match numbers, warnings and joining the next match |
| `universal.lua` | The default hub, made with [Cool GUI](https://github.com/Qryptic0/cool-gui) |

## Give a game its own hub

1. Join the game and play for a moment. The default hub opens.
2. Open **New Hub** and type what the hub should do (optional).
3. Optional: use **Record Actions** to show the AI what the game sends. Type what you will do, switch on *Record*, do it a few times and switch it off.
4. Press **Copy** next to *Copy Prompt* and paste it into your AI. The prompt has the rules for Cool GUI and notes about the game: your stats, tools, the map and its remotes. Other players are left out.
5. Upload the finished script and add the game to `GAMES` in `hub.lua`. *Copy Line for hub.lua* gives you the line, you fill in `url`:

```lua
local GAMES = {
    [767752328] = { name = "SPTS", url = "https://raw.githubusercontent.com/Qryptic0/spts-testing/main/spts_utility.lua" },
}
```

If a game's hub can't be downloaded or has a typo, the default hub opens and a message says why.

## Record Actions

It notes which remotes the game calls while you play and what it sends with them, and Copy Prompt adds that to the notes. Other players' names and ids are replaced.

It is off until you switch on *Record*. That puts a hook on the game's calls, which stays in place, doing nothing, until you leave the game. Some anti-cheats look for hooks like this and can kick or ban you.

## What the default hub has

- **Movement:** walk speed, jump power, air jump, fly, noclip
- **Auto:** auto clicker (held tool or mouse pointer), instant prompts
- **Players:** names, distance and health through walls, go to a player, watch a player
- **World:** saved places, Ctrl + click to go, find objects by name, freecam, unlimited zoom, full bright, no fog, field of view
- **Server:** anti-AFK, auto-rejoin, quiet or random server, rejoin
- **Performance:** low graphics, FPS limit
- **New Hub:** a ready-made AI prompt for building a hub for the game you are in, with recordings of what the game sends

Every tool puts things back as they were when you turn it off or close the hub. Settings are saved per game.
Some games check for speed or flying and can kick or ban you.
