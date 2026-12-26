-- Piano Rhythm Tiles hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (read from its own scripts on 2026-12-25, game version 852):
--   One module on your side, PlayerScripts.Client.Engine, runs every song: normal, community, daily, fade, endless and duels.
--   A key press only calls Engine.press(lane, os.clock()). Requiring the module gives the same copy the game uses (checked live).
--   Engine.chart().tiles is the whole song, sorted by time: { i = place in the list, t, lane 1-4, len, hold = seconds or nil, double }.
--     All times are song time, Engine.songTime(), which already counts the speed of the song.
--   A tile can be hit from t + lead until a bit after t + lead + window (Engine.geometry()). PERFECT is the second half of that.
--     The best moment is the line at 0.8 of the window, for a normal tile plus half its length. "Grade by the line" counts from there.
--   A press goes to the first open tile of its lane. A press in a lane without one is a wrong tap, which ends a classic run.
--   Hold tiles end by themselves when nobody lets go.
--   Two tiles at once are two tiles with the same t. The tutorial stops the song ("gated") until you press Engine.gate().lanes.
--   Engine.onJudge tells about every tile that is hit or missed, also the ones you press yourself.
--   "duel" is the mode of everything against others: 1v1, ranked, battles and tournaments, also when the other one is a bot.
--   The game pauses a song when its window loses focus or the Roblox menu opens (not in duels).
-- What the server sees: after a run the game sends the score and how far each tap was from the line (the last 600).
--   In a duel it also sends the average and the spread. Under 6 ms on average (from 40 taps) doesn't count as a real timing there.
--   It also sends errors and warnings from the console to its developers, so this hub never uses warn or error for messages.
--   This hub changes none of that and doesn't hide anything.
-- Left alone on purpose: Remotes.Request, DuelSync and Push (scores are never sent or changed here), and everything that costs Robux.
-- Tried live on 2026-12-25: one solo run, "Sonata in C" (EXPERT) at RUSH speed: 478 of 478 PERFECT, 1.6 ms from the line on average.
--   The server did NOT save that run: "NOT SAVED" on the results, no coins, no best score. Runs played by hand were saved before it.
--   Why is not known, the server decides it. The timing it gets is the likely reason. Don't add fake mistakes or timing to get past that.
-- Not tried live: community, daily, fade, endless and duels, pausing, and a second chance.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.14/library.lua"))()

local RunService = game:GetService("RunService")
local LocalPlayer = game:GetService("Players").LocalPlayer

local UI = CoolGUI.new({
    title        = "Piano Rhythm Tiles",
    subtitle     = "Yoki",
    version      = "v1.2",
    glyph        = "P",
    theme        = "obsidian",
    configFolder = "PianoRhythmTiles",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)

local catMain, catMisc = UI:addCategory("Main"), UI:addCategory("Misc")
local tabPlay = UI:addTab("Auto Player", catMain, { icon = "play" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
local TILE_LEN = 0.375 -- Config.TileLen: the longest a normal tile is drawn
local LINE = 0.8       -- Engine.lineShare()

local Engine        -- the game's module, once the game has loaded it
local run, tiles    -- the run that is being followed, and its tiles
local done, first = {}, 1 -- tiles that are hit or missed, and the first one that isn't
local broken -- what went wrong, for the loop that may touch the window
local fails, missed = 0, 0 -- errors in a row: in any call, and in presses
local seen = { status = "Waiting for a song", hits = 0, total = 0, misses = 0, combo = 0 }

-- After a call into the game's functions some executors no longer let that thread touch this window.
-- So everything that calls the game runs in a short thread of its own and leaves its answers in the variables above.
local function outside(fn)
    task.spawn(function()
        local ok, err = pcall(fn)
        fails = ok and 0 or fails + 1
        if fails >= 3 then broken = tostring(err) end
    end)
end

local function follow() -- a new run starts with a clean list
    local id = Engine.runId()
    if id == run then return end
    run, tiles, first = id, Engine.chart().tiles, 1
    table.clear(done)
    local s = Engine.stats() -- when the hub opens in the middle of a song, the tiles before this one are over
    for i = 1, s.hits + s.misses - s.wrongTaps - s.drops do done[i] = true end
end

local function find()
    local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
    local folder = scripts and scripts:FindFirstChild("Client")
    local module = folder and folder:FindFirstChild("Engine")
    -- The game has to load it first. Otherwise it would start in the wrong place
    if not module or type(env.getloadedmodules) == "function" and not table.find(env.getloadedmodules(), module) then return end
    local got = require(module)
    for _, name in ipairs({ "press", "phase", "mode", "songTime", "geometry", "chart", "runId", "stats", "gate" }) do
        if type(got[name]) ~= "function" then error("the game no longer has \"" .. name .. "\"", 0) end
    end
    local stop = got.onJudge.connect(function(_, _, _, tile)
        pcall(function()
            follow()
            if type(tile) == "table" then done[tile.i] = true end
        end)
    end)
    UI:onUnload(function() pcall(stop) end)
    Engine = got
end

local function press(tile)
    done[tile.i] = true -- before the press: a second press for the same tile would be a wrong tap
    local ok, err = pcall(Engine.press, tile.lane, os.clock())
    missed = ok and 0 or missed + 1 -- counted apart: the frames without a press go well
    if missed >= 3 then broken = tostring(err) end
end

local function mine() return Engine.mode() ~= "duel" or kit.on.autoDuels end

local function play()
    local phase = Engine.phase()
    if phase ~= "playing" and phase ~= "gated" or not mine() then return end
    follow()
    if phase == "gated" then
        local gate = Engine.gate()
        local lane = gate and gate.lanes[1]
        local tile = lane and tiles[gate.tiles[lane]]
        if tile then press(tile) end
        return
    end
    while done[first] do first += 1 end
    local now, g = Engine.songTime(), Engine.geometry()
    local size = (g.lead + g.window) / g.window * g.tapShare
    local longest = TILE_LEN / math.max(size, 1)
    local used = {} -- one press per lane and frame, and always the first tile of a lane, like the game does
    for i = first, #tiles do
        local tile = tiles[i]
        if tile.t + g.lead > now then break end
        if not done[i] and not used[tile.lane] then
            used[tile.lane] = true
            local best = tile.t + g.lead + LINE * g.window
            if not tile.hold then best += math.min(tile.len > 0 and tile.len or longest, longest) * g.tapShare / 2 end
            if now >= best then
                press(tile)
                if Engine.phase() ~= "playing" then return end
            end
        end
    end
end

local WORDS = { countdown = "Starting", playing = "Playing", gated = "Playing", paused = "Paused", resuming = "Starting again", failed = "Missed a tile" }
local opened = os.clock()
local function look()
    if not Engine then
        if os.clock() - opened > 60 then seen.status = "Can't find the game's player" end -- or it looks as if the hub just waits
        return find()
    end
    local s, word = Engine.stats(), WORDS[Engine.phase()]
    if word and not mine() then word = "Duel: you play" end
    seen.status = word or "Waiting for a song"
    seen.hits, seen.total, seen.misses, seen.combo = s.hits, s.total, s.misses, s.combo
end

-- === AUTO PLAYER ===
local group = tabPlay:addGroup("Auto Player", true)
local row = kit.toggle(group, "Auto Play", "Plays every tile for you, in every song and mode. You start the song yourself.", "autoPlay", false)
local duels = kit.toggle(group, "Play Duels Too", "Also plays 1v1, ranked, battles and tournaments. This takes wins from real players, so they may report you.", "autoDuels", false)
UI:foldUnder(row, duels)
local grid = group:addStatGrid({
    { id = "status", label = "Now", value = seen.status },
    { id = "tiles", label = "Tiles Hit", value = "0" },
    { id = "misses", label = "Misses", value = "0" },
    { id = "combo", label = "Combo", value = "0" },
}, 2)
group:addLabel("Keep the Roblox window in front: the game pauses the song when you click away.")
group:addBanner("Your score may not count: in our test the game did not save a perfect run, so no coins and no best score. It sees the timing of every tap, so this can also get you noticed.", "warning")

UI:track(RunService.Heartbeat:Connect(function()
    if Engine and kit.on.autoPlay and not broken then outside(play) end
end))
UI:loop(0.25, function()
    outside(look)
    if broken then
        local why = broken
        broken, fails, missed = nil, 0, 0
        if kit.on.autoPlay then
            UI:setFlag("autoPlay", false)
            UI:notify("Switched off", "Something changed in the game, so Auto Play stopped: " .. why:sub(1, 120), "danger", 12)
        end
    end
    grid.setMany({
        status = seen.status,
        tiles = seen.total > 0 and ("%d of %d"):format(seen.hits, seen.total) or "0",
        misses = tostring(seen.misses),
        combo = tostring(seen.combo),
    })
end)

-- === TOOLS ===
kit.tools(tabTools:addGroup("Tools", true))

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
