-- A small copy of the game's Engine module: the same rules for hitting, holding and missing tiles, without sound and pictures.
local LP = game:GetService("Players").LocalPlayer
local module = make("ModuleScript", "Engine", make("Folder", "Client", make("Folder", "PlayerScripts", LP)))
local APPROACH, LEAD_IN, TILE_LEN = 1.5, 2.4, 0.375

local E, heard, judged = {}, {}, {}
local phase, mode, chart, startAt, frozen, speed, scroll, runId = "idle", "classic", nil, 0, 0, 1, 1, 0
local gates, gate, holding, off = {}, nil, {}, {}
local s
GAME = { wrong = 0, late = 0, engine = E }

local function window() return APPROACH / scroll end
local function lead() return APPROACH - window() end
local function clock() return (phase == "playing" or phase == "countdown") and os.clock() or frozen end
local function deadline(tile) return tile.t + APPROACH + (tile.hold and math.min(tile.hold * 0.25, 0.2) or tile.len / scroll) + 0.08 * speed end
local function tell(...) for _, fn in ipairs(table.clone(heard)) do fn(...) end end
local function lose(lane, tile)
    s.misses += 1
    s.combo = 0
    if tile then judged[tile.i] = true end
    tell("MISS", lane, 0, tile)
    if mode ~= "easy" then phase = "failed" frozen = os.clock() end
end

E.onJudge = { connect = function(fn)
    table.insert(heard, fn)
    return function() table.remove(heard, table.find(heard, fn)) end
end }
GAME.listeners = function() return #heard end
function E.phase() return phase end
function E.mode() return mode end
function E.runId() return runId end
function E.chart() return chart end
function E.gate() return gate end
function E.stats() return table.clone(s) end
function E.songTime() return phase == "idle" and 0 or (clock() - startAt - LEAD_IN) * speed end
function E.geometry() return { lead = lead(), window = window(), tapShare = 1 / scroll } end
function E.press(lane, at)
    if phase ~= "playing" and phase ~= "gated" then return end
    local now, hit = phase == "gated" and E.songTime() or (at - startAt - LEAD_IN) * speed, nil
    for i, tile in ipairs(chart.tiles) do
        if tile.t + lead() - 0.02 > now then break end
        if tile.lane == lane and not judged[i] and now <= deadline(tile) then hit = tile break end
    end
    if not hit then
        if phase == "gated" then return end
        GAME.wrong += 1
        s.wrongTaps += 1
        return lose(lane, nil)
    end
    judged[hit.i] = true
    s.hits += 1
    s.combo += 1
    if (now - hit.t - lead()) / window() < 0.5 and phase ~= "gated" then GAME.late += 1 end
    if phase == "playing" then
        table.insert(off, math.abs(now - (hit.t + lead() + 0.8 * window() + (hit.hold and 0 or math.min(hit.len, TILE_LEN) / scroll / 2))) / speed)
    end
    if hit.hold then holding[lane] = { tile = hit, till = now + hit.hold } end
    tell("PERFECT", lane, s.combo, hit)
    if phase == "gated" then
        table.remove(gate.lanes, table.find(gate.lanes, lane))
        if #gate.lanes == 0 then
            startAt += os.clock() - frozen
            gate, phase = nil, "playing"
        end
    end
end
function E.release(lane)
    local h = holding[lane]
    if h and E.songTime() < h.till - h.tile.hold * 0.18 then s.drops += 1 s.misses += 1 end
    holding[lane] = nil
end
game:GetService("RunService").Heartbeat:Connect(function()
    if phase == "countdown" and os.clock() - startAt >= LEAD_IN then phase = "playing" end
    if phase ~= "playing" then return end
    local now = E.songTime()
    if gates[1] and now >= gates[1].t + lead() + 0.55 * window() then
        gate, frozen, phase = table.remove(gates, 1), os.clock(), "gated"
        return
    end
    for i, tile in ipairs(chart.tiles) do
        if not judged[i] and now > deadline(tile) then
            lose(tile.lane, tile)
            if phase ~= "playing" then return end
        end
    end
    local last = chart.tiles[#chart.tiles]
    if now > last.t + APPROACH + (last.hold or 0) + 0.3 then phase = "done" end
end)
MODULES[module] = E

function GAME.start(list, opts) -- list: { t, lane, hold? }
    opts = opts or {}
    chart = { tiles = {} }
    for i, v in ipairs(list) do table.insert(chart.tiles, { i = i, t = v[1], lane = v[2], hold = v[3], len = v[3] or TILE_LEN }) end
    table.clear(judged) table.clear(holding) table.clear(off)
    s = { hits = 0, misses = 0, wrongTaps = 0, drops = 0, combo = 0, total = #list }
    speed, scroll, mode, gates, gate = opts.speed or 1, opts.scroll or 1, opts.mode or "classic", opts.gates or {}, nil
    GAME.wrong, GAME.late = 0, 0
    runId += 1
    startAt, phase = os.clock(), "countdown"
end
function GAME.pause() frozen, phase = os.clock(), "paused" end
function GAME.resume() startAt += os.clock() - frozen phase = "playing" end
function GAME.revive() -- goes back a little, and the missed tile is over
    startAt += os.clock() - frozen + 0.5
    phase = "playing"
end
function GAME.off() local sum = 0 for _, v in ipairs(off) do sum += v end return sum / math.max(#off, 1) * 1000 end
GAME.start({ { 0, 1 } })
phase = "idle"

local function song(count, gap, seed) -- a busy song that keeps the game's rules: 0.17 s between tiles in a lane, two at once at most
    local rng, list, free, t = seed, {}, { 0, 0, 0, 0 }, 0
    local function random(n) rng = (rng * 1103515245 + 12345) % 2147483648 return rng // 65536 % n + 1 end
    while #list < count do
        for _ = 1, random(4) == 1 and 2 or 1 do
            local lane = random(4)
            if free[lane] <= t then
                local hold = random(6) == 1 and 0.6 + random(10) / 10 or nil
                table.insert(list, { t, lane, hold })
                free[lane] = t + math.max(0.17, (hold or 0) + 0.16)
            end
        end
        t += gap
    end
    return list
end

function GAME_TEST(UI, check)
    local function finish(limit) for _ = 1, limit or 200 do if phase == "done" or phase == "failed" then break end run(1) end end
    local function clean(name)
        check(name, phase == "done" and s.hits == s.total and s.misses == 0 and GAME.wrong == 0 and GAME.late == 0,
            ("%s, %d of %d hit, %d misses, %d wrong taps, %d not perfect"):format(phase, s.hits, s.total, s.misses, GAME.wrong, GAME.late))
    end
    GAME.start(song(20, 0.3, 1))
    run(6)
    check("off: presses nothing", s.hits == 0 and GAME.wrong == 0 and phase == "failed")

    UI:setFlag("autoPlay", true)
    for _, speed in ipairs({ 0.5, 1, 1.5, 3 }) do
        for _, scroll in ipairs({ 1, 2, 4 }) do
            GAME.start(song(150, 0.12, speed * 10 + scroll), { speed = speed, scroll = scroll })
            finish()
            clean(("whole song, speed %s, scroll %s"):format(speed, scroll))
        end
    end
    check("close to the beat", GAME.off() < 25, GAME.off())

    GAME.start({ { 0, 1 }, { 0.17, 1, 1 }, { 1.4, 1 }, { 1.4, 3 } })
    finish()
    clean("hold right after a tile in the same lane")

    GAME.start({ { 0, 2 }, { 0, 3 }, { 1, 1, 1 }, { 2.5, 4 } }, { gates = {
        { t = 0, lanes = { 2, 3 }, tiles = { [2] = 1, [3] = 2 } }, { t = 1, lanes = { 1 }, tiles = { [1] = 3 } } } })
    finish()
    clean("tutorial that stops the song")

    GAME.start(song(60, 0.2, 5))
    run(6)
    GAME.pause()
    run(3)
    check("paused: waits", phase == "paused")
    GAME.resume()
    finish()
    clean("goes on after a pause")

    GAME.start(song(60, 0.2, 6)) -- you press along
    for _ = 1, 40 do
        run(0.25)
        for i, tile in ipairs(chart.tiles) do
            if phase == "playing" and not judged[i] and E.songTime() > tile.t + lead() + 0.1 then E.press(tile.lane, os.clock()) break end
        end
    end
    finish()
    check("you press along: no wrong taps", phase == "done" and s.hits == s.total and GAME.wrong == 0, phase .. " " .. GAME.wrong)

    UI:setFlag("autoPlay", false)
    GAME.start(song(60, 0.2, 7))
    for _ = 1, 40 do
        run(0.1)
        for i, tile in ipairs(chart.tiles) do
            if phase == "playing" and not judged[i] and E.songTime() > tile.t + lead() + 0.7 * window() then E.press(tile.lane, os.clock()) end
        end
    end
    local yours = s.hits
    UI:setFlag("autoPlay", true)
    finish()
    check("switched on halfway", yours > 3 and phase == "done" and s.hits == s.total and GAME.wrong == 0, yours .. " " .. phase)

    GAME.start(song(60, 0.2, 8))
    run(6)
    UI:setFlag("autoPlay", false)
    finish()
    local failedAt = s.hits
    check("switched off halfway: stops", phase == "failed" and failedAt < s.total)
    UI:setFlag("autoPlay", true)
    GAME.revive()
    finish()
    check("goes on after a second chance", phase == "done" and s.hits == s.total - 1 and GAME.wrong == 0, phase .. " " .. s.hits)

    GAME.start(song(20, 0.3, 9), { mode = "duel" })
    run(6)
    check("duel: leaves it to you", s.hits == 0 and phase == "failed")
    UI:setFlag("autoDuels", true)
    GAME.start(song(20, 0.3, 9), { mode = "duel" })
    finish()
    clean("duel: plays when you ask for it")
    UI:setFlag("autoDuels", false)

    local press = E.press
    E.press = function() error("changed", 0) end
    for _ = 1, 2 do
        GAME.start(song(20, 0.3, 10))
        run(6)
    end
    check("game changed: switches itself off", UI:getFlag("autoPlay") == false)
    E.press = press
    check("listens once", GAME.listeners() == 1, GAME.listeners())
    UI:onUnload(function() task.delay(0.5, function() check("stops listening when closed", GAME.listeners() == 0, GAME.listeners()) end) end)
    phase = "idle"
end
