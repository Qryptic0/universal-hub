# Universal Hub

One script for every Roblox game. It loads the hub made for the game you are in, and a default hub everywhere else.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua"))()
```

| File | Purpose |
| --- | --- |
| `hub.lua` | Picks and loads the right hub. The list of games is at the top |
| `universal.lua` | The default hub, made with [Cool GUI](https://github.com/Qryptic0/cool-gui) |

## Give a game its own hub

1. Join the game. The default hub opens.
2. Go to **Server > This Game** and press **Copy** next to *Copy Line for hub.lua*.
3. Paste the line into `GAMES` in `hub.lua` and put the link to your script in `url`:

```lua
local GAMES = {
    [767752328] = { name = "SPTS", url = "https://raw.githubusercontent.com/Qryptic0/spts-testing/main/spts_utility.lua" },
}
```

If a game's hub can't be downloaded or has a typo, the default hub opens and a message says why.

## What the default hub has

- **Movement:** walk speed, jump power, air jump, fly, noclip
- **Players:** names, distance and health through walls, go to a player, watch a player
- **World:** saved places, Ctrl + click to go, full bright, no fog, field of view
- **Server:** anti-AFK, quiet or random server, rejoin

Every tool puts things back as they were when you turn it off or close the hub. Settings are saved per game.
Some games check for speed or flying and can kick or ban you.
