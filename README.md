# Yoki

**No key, just yoink.** One script for every Roblox game. It loads the hub made for the game you are in, and a default hub everywhere else.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/yoki/main/hub.lua", true))()
```

For your executor's AutoExec folder, use this one. It also starts when GitHub is down, once the hub has worked one time:

```lua
local ok, src = pcall(function() return game:HttpGet("https://raw.githubusercontent.com/Qryptic0/yoki/main/hub.lua", true) end)
local run = ok and loadstring(src) or loadstring(readfile("UniversalHub_Backup/hub.lua"))
run()
```

Keep the `true`: without it Roblox reuses the copy it downloaded earlier until you close the game, so you would miss updates.

| File | Purpose |
| --- | --- |
| `hub.lua` | Picks and loads the right hub. The list of games is at the top |
| `glorybound.lua` | Hub for GloryBound: trains at the barbells by itself, auto adrenaline, auto rebirth, auto attack, aim lock, auto block and dodge, auto blessing, Auto Archer that plays the whole fight with a bow and changes tactics for swarms and bosses, leaves marked danger zones, does the wave tasks, Keep Playing with run history and a stop limit that starts and retries solo survival runs, names and health of enemies through walls |
| `chicken_farm.lua` | Hub for Chicken Farm: collects eggs, sells them when the multiplier is high, buys, merges and upgrades, auto rebirth, auto obby, lucky blocks, gems and free gifts |
| `treasurehunt.lua` | Hub for Treasure Hunt Simulator: digs the deep sand or straight down as fast as possible, sells it at the best hut, auto rebirth (about 5 seconds each once it is deep), buys shovels and pets, goes after chests for rubies in the area you pick and digs out the buried ones, a Best Rubies mode that goes where the rich chests are, buys, opens (fast) and sends crates, a crate goal (all Sacred skins, a Godly hat), rare drop alerts, a stats page with how long rare skins and hats take, shows chests through sand, hides you from other players, performance switches, dark mode, teleports, speed and fly |
| `fish_evolve.lua` | Hub for Fish Evolve: swim speed, field of view, best food markers, Auto Eat, hunting, fight info, danger radar, and evolution advice |
| `roworld.lua` | Hub for RoWorld: an autopilot that picks a start, takes land, attacks, builds, sends boats, launches missiles and makes alliances, plus match numbers, warnings and joining the next match |
| `call_of_mini_zombies_2.lua` | Hub for Call of Mini Zombies 2: gun mods, aim at zombies, auto shoot, safe spot, zombie ESP, speed and field of view |
| `murder_mystery_2.lua` | Hub for Murder Mystery 2: see every role, murderer alarm and dodge, dropped gun, auto coins, speed, jump and fly |
| `tower_of_hell.lua` | Hub for Tower of Hell: climb to the goal, skip a section, free gear, no kill bricks, speed, extra jumps and fly |
| `piano_rhythm_tiles.lua` | Hub for Piano Rhythm Tiles: an auto player for every song and mode, with hold notes and doubles. Duels only when you switch that on |
| `natural_disaster_survival.lua` | Hub for Natural Disaster Survival: tells you the disaster about 40 seconds early, keeps you alive by itself on the lobby tower or on the best spot of the map, heals with your apple, and shows danger through walls |
| `noob_incremental.lua` | Hub for Noob Incremental: buys the upgrades, noobs and tree nodes that help most for their price, rebirths and prestiges when it pays off, stands at the runes, the fire button, the tycoon and the tiers for you, claims free rewards, plays the Christmas event, and says what it is doing and why |
| `survive_99_nights.lua` | Hub for Survive 99 Nights: goes for day 100 by itself. It hits everything in reach, rescues the kids, pulls wood, scrap and fuel from the whole map to the camp, feeds the fire, makes and places the beds, chops, plants, eats, opens every chest from the camp, floats where nothing reaches you, and says what it is doing and why. Can also build a fortress: a wall of trees around the safe zone that bends around obstacles, torches, lightning rods, a gate full of bear traps and 20 farm plots on one spot, raids the Stronghold for its Diamonds and starts new matches until one has a Stronghold, loads the whole map, picks up all ammo and one of each useful thing, and has an Ultra Performance switch |
| `ascendia_online.lua` | Hub for Ascendia Online: a build guide that rates your race, lineage and blessing and says when to spin again, auto farm and auto quests with the game's own Auto M1, which open your chests and take your drops, minibosses with their quests, quests that send you somewhere such as Find Lazy Dave, auto parry, dodge and heal, which also gets you out of the fire of bosses, auto equip for the best weapon, armour and accessories in your bag, auto forge that makes better gear and upgrades your weapon, who has PvP on with their level and build, and PvP help that keeps you facing your target and parries |
| `universal.lua` | The default hub, made with [Cool GUI](https://github.com/Qryptic0/cool-gui) |
| `kit.lua` | Parts that new hubs share: speed, fly, markers through walls, server hop |
| `template.lua` | A small working hub to start a new one from |
| `AGENTS.md` | The guide for an AI that adds or changes a hub. `CLAUDE.md` points to it |
| `tests/run.py` | Tries every hub without Roblox: `python tests/run.py` |

## Give a game its own hub

1. Join the game and play for a moment. The default hub opens.
2. Open **New Hub** and type what the hub should do (optional).
3. Optional: use **Record Actions** to show the AI what the game sends. Type what you will do, switch on *Record*, do it a few times and switch it off.
4. Press **Copy** next to *Copy Prompt* and paste it into your AI. The prompt points to `AGENTS.md`, which has the steps, rules and shared parts, and has notes about the game: your stats, tools, the map, its modules and its remotes. Other players are left out.
5. Upload the finished script and add the game to `GAMES` in `hub.lua`. *Copy Line for hub.lua* gives you the line, with the address the script gets when you upload it under the suggested name:

```lua
local GAMES = {
    [767752328] = { name = "SPTS", url = "https://raw.githubusercontent.com/Qryptic0/spts-testing/main/spts_utility.lua" },
}
```

`has` is optional: `has = { "noclip", "fullBright" }` names switches of the default hub that the game's hub has too. The default hub turns them off while both are open.

## Backup and updates

- **Backup:** every version that starts properly is saved in `UniversalHub_Backup` in your executor's workspace folder. If the newest one can't be downloaded, has a typo or stops while starting, the saved one opens and a message says why. Without a saved one, the default hub opens.
- **Next to a game's hub:** switch on *Server > Open With This Game's Hub* and the default hub opens there by itself, hidden, every time.
- **Updates:** open hubs look for a new version every 15 minutes and show a message with a *Reload* button. Nothing restarts by itself.
- To use both in your own hub, download the library with `getgenv()._UniversalHub.get(url)` and end the script with `return UI`.

## Record Actions

It notes which remotes the game calls while you play and what it sends with them, and Copy Prompt adds that to the notes. Other players' names and ids are replaced.

It is off until you switch on *Record*. That puts a hook on the game's calls, which stays in place, doing nothing, until you leave the game. Some anti-cheats look for hooks like this and can kick or ban you.

## What the default hub has

- **Movement:** walk speed, jump power, air jump, fly, noclip
- **Auto:** auto clicker (held tool or mouse pointer), key presser (again and again, or held down), instant prompts
- **Players:** names, distance and health through walls, anti-fling, go to a player, watch a player, alerts when a friend or staff joins, leave when staff join
- **World:** saved places, back to where you died, Ctrl + click to go, find objects by name, freecam, unlimited zoom, full bright, no fog, field of view
- **Server:** anti-AFK, auto-rejoin, quiet or random server, rejoin
- **Network:** stay behind, offset or fake lag, so others see you somewhere else than where you are, and a ghost that shows you where
- **Performance:** low graphics, FPS limit
- **New Hub:** a ready-made AI prompt for building a hub for the game you are in, with recordings of what the game sends

Every tool puts things back as they were when you turn it off or close the hub.
To keep your settings, press *Save* under *Settings > Configs* and switch on *Auto-Load on Run*. The default hub keeps them per game.
Some games check for speed or flying and can kick or ban you.
