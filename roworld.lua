-- RoWorld hub, made with Cool GUI. Loaded by hub.lua when you join the game.
--
-- How the game works: there is no character. The match runs in the game's own engine (ReplicatedStorage.Engine), and
-- your game keeps a full copy of it: who owns which tile, everybody's troops, gold and alliances. Clicking the map makes
-- an order such as { kind = "send", tile = 995093, share = 250 } that goes out through session:send_order.
-- This hub reads that copy, asks the engine's own rules what is allowed right now, and sends the same orders a click does.
-- It never touches admin or tester messages, and it can't do anything you could not do by hand.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/library.lua"))()
local DEFAULT_HUB = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua"
local HUB_URL = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua"
local HOP_URL = "https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/addons/serverhop.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

-- === BRAIN ===
-- Decides one order at a time. It only reads what the game already shows you, asks the game's own rules whether an
-- order is allowed, and hands it to the game's own send_order. No Roblox calls in here, so it can be tested offline.
local STYLES = {
    Careful    = { reserve = .45, odds = 2.2, wars = 1, expandKeep = .22 },
    Balanced   = { reserve = .34, odds = 1.5, wars = 2, expandKeep = .15 },
    Aggressive = { reserve = .24, odds = 1.1, wars = 3, expandKeep = .10 },
}
-- Weapons are paid from what is left over. Cities win matches: buying missiles early made it lose more often in tests.
local ARM_FROM, SHIP_SPARE, BOMB_SPARE = 20, 10, 3 -- city levels before silos; how many times the price you must own
local STEPS = 10 -- the game counts 10 steps a second

local function newBrain(E, opt, breathe)
    local B = { survey = nil, nextAt = {} }
    local Const, Rules, Build, Sea, Arsenal, Aim = E.Const, E.Rules, E.Build, E.Sea, E.ArsenalRules, E.Aim
    local Kind, Phase, Building, Weapon, Unit = Const.Kind, Const.Phase, Const.Building, Const.Weapon, Const.Unit
    local r8, r16 = buffer.readu8, buffer.readu16

    local function due(name, step) return step >= (B.nextAt[name] or -1) end
    local function later(name, step, seconds) B.nextAt[name] = step + math.floor(seconds * STEPS) end
    function B.reset() B.survey, B.nextAt, B.state, B.armed, B.target = nil, {}, nil, false, nil end

    -- One look over your land: who touches it and where, coast tiles, and tiles deep inside for buildings.
    function B.look(state)
        local ctx = state:ctx()
        local me, shown, terrain = state.local_owner, ctx.shown, ctx.terrain
        local owner, code, W, N = shown.owner, terrain.code, terrain.width, terrain.n
        local touch, tiles, coast, inland, front = {}, {}, {}, {}, {}
        local ash, ashSeen = nil, 0 -- empty land with fallout: slow and costly, only for when nothing else is left
        local land, coastSeen, inlandSeen = 0, 0, 0
        local old = B.survey
        local y0, y1 = 0, N // W - 1
        if old and old.y0 and not due("fullLook", shown.step) then
            y0, y1 = math.max(0, old.y0 - 60), math.min(y1, old.y1 + 60)
        else
            later("fullLook", shown.step, 30)
        end
        local top, bottom = nil, nil
        for y = y0, y1 do
            local base = y * W
            for t = base, base + W - 1 do
                if r16(owner, t * 2) == me then
                    land += 1
                    top, bottom = top or y, y
                    local x, edge = t - base, false
                    for d = 1, 4 do
                        local q = if d == 1 then (if x > 0 then t - 1 else -1)
                            elseif d == 2 then (if x < W - 1 then t + 1 else -1)
                            elseif d == 3 then t - W else t + W
                        if q >= 0 and q < N then
                            local o = r16(owner, q * 2)
                            if o ~= me then
                                local c = r8(code, q) % 8
                                if c >= 2 and c <= 4 and (o ~= 0 or r8(shown.fallout, q) == 0) then
                                    edge = true
                                    local n = (touch[o] or 0) + 1
                                    touch[o] = n
                                    if n == 1 or math.random(n) == 1 then tiles[o], front[o] = q, t end
                                elseif c >= 2 and c <= 4 then
                                    ashSeen += 1
                                    if math.random(ashSeen) == 1 then ash = q end
                                end
                            end
                        end
                    end
                    if r8(code, t) >= 8 then
                        coastSeen += 1
                        if #coast < 24 then coast[#coast + 1] = t elseif math.random(coastSeen) <= 24 then coast[math.random(24)] = t end
                    elseif not edge then
                        inlandSeen += 1
                        if #inland < 40 then inland[#inland + 1] = t elseif math.random(inlandSeen) <= 40 then inland[math.random(40)] = t end
                    end
                end
            end
            breathe()
        end
        B.survey = { touch = touch, tiles = tiles, front = front, coast = coast, inland = inland, land = land, ash = ash, y0 = top, y1 = bottom, step = shown.step }
        return B.survey
    end

    local function friendly(ctx, a, b) return ctx.isAllied(a, b) or ctx.isTeammate(a, b) end
    local function person(o) return o.kind == Kind.Person or o.kind == Kind.BotPlayer end
    local function name(o) return (o and o.name ~= "" and o.name) or "a neighbour" end

    -- Every coast tile of the map, found once per map. Boats can only land on these.
    local shore, shoreOf
    local function shoreline(terrain)
        if shoreOf ~= terrain.code then
            local list, code = {}, terrain.code
            for t = 0, terrain.n - 1 do
                local c = r8(code, t)
                if c >= 10 and c <= 12 then list[#list + 1] = t end
                if t % 4000 == 0 then breathe() end
            end
            shore, shoreOf = list, code
        end
        return shore
    end

    -- How eager to be: with a full army nothing grows any more, so waiting only costs you.
    local function wanted(ctx, me, style)
        local full = ctx.troops(me) / math.max(1, ctx.cap(me))
        return style.odds * (1 - .4 * math.clamp((full - .7) / .28, 0, 1)), full
    end

    -- What a neighbour's army is worth against you: your troops / theirs, helped by who else is fighting them.
    function B.odds(ctx, me, id, myTroops)
        local shown = ctx.shown
        local o = shown.owners[id]
        local v = myTroops / (ctx.troops(id) + 1)
        for _, a in shown.attacks do
            if a.target == id and a.attacker ~= me then v *= 1.25
            elseif a.attacker == id and a.target ~= me then v *= 1.1 end
        end
        if o.kind == Kind.Tribe then v *= 1.4 end
        if o.traitorUntil > shown.step then v *= 1.3 end
        return v
    end

    local function mine(ctx, me)
        local out, count = {}, 0
        for _, a in ctx.shown.attacks do
            if a.attacker == me and not a.retreating then
                out[a.target] = (out[a.target] or 0) + a.troops
                if a.target ~= 0 then count += 1 end
            end
        end
        return out, count
    end

    local function send(ctx, me, tile, amount)
        local troops = ctx.troops(me)
        if amount < 1 or troops < 1 or not tile then return end
        local share = math.clamp(math.ceil(amount * 1000 / troops), 1, 1000)
        local check = Rules.sendCheck(ctx, me, tile, share)
        if check.ok then return { kind = "send", tile = tile, share = share }, check end
    end

    -- START: a free spot with a lot of open land around it, away from the others, near water if possible.
    function B.pickStart(state)
        local ctx = state:ctx()
        local shown, terrain, me = ctx.shown, ctx.terrain, state.local_owner
        local W, N, H = terrain.width, terrain.n, terrain.n // terrain.width
        local best, bestScore = nil, -1
        local starts = {}
        for id, o in shown.owners do
            if id ~= me and o.alive and o.placed and o.start >= 0 and o.kind ~= Kind.Tribe then
                starts[#starts + 1] = { o.start % W, o.start // W, if person(o) then 1.5 else 1 }
            end
        end
        for try = 1, 4000 do
            local t = math.random(0, N - 1)
            local c = r8(terrain.code, t) % 8
            if c >= 2 and c <= 3 and r16(shown.owner, t * 2) == 0 and r8(shown.fallout, t) == 0 then
                local x, y = t % W, t // W
                local free, coast = 0, false
                for ring = 8, 56, 12 do
                    for a = 0, 7 do
                        local px, py = math.floor(x + math.cos(a * .7854) * ring), math.floor(y + math.sin(a * .7854) * ring)
                        if px >= 0 and px < W and py >= 0 and py < H then
                            local q = py * W + px
                            local k = r8(terrain.code, q) % 8
                            if k >= 2 and k <= 4 then
                                if r16(shown.owner, q * 2) == 0 then free += if k == 4 then .5 else 1 end
                            elseif k <= 1 then coast = true end
                        end
                    end
                end
                local near = math.huge
                for _, s in starts do near = math.min(near, math.sqrt((s[1] - x) ^ 2 + (s[2] - y) ^ 2) / s[3]) end
                local score = free * (.35 + .65 * math.min(1, near / 70)) + (if coast then 4 else 0)
                if score > bestScore and Rules.startCheck(ctx, me, t).ok then best, bestScore = t, score end
            end
            if try % 100 == 0 then breathe() end
        end
        return best
    end

    -- LAND: send troops into empty land while there is any, but keep enough at home to keep growing.
    local function expand(ctx, me, style, look, out)
        local troops, cap = ctx.troops(me), ctx.cap(me)
        if not look.touch[0] then
            if not look.ash or troops < cap * .6 or (out[0] or 0) > troops * .1 then return end
            local order = send(ctx, me, look.ash, troops * .25)
            if order then return order, "Taking back fallout land", 6 end
            return
        end
        local spare = troops - cap * style.expandKeep
        if spare < math.max(cap * .04, 200) then return end
        if (out[0] or 0) > troops * .5 then return end
        local order = send(ctx, me, look.tiles[0], spare)
        if order then return order, "Taking empty land", 1.5 end
    end

    -- DEFENCE: hit back at whoever attacks you, if you can take them on.
    local function strikeBack(ctx, me, style, look, out)
        local worst, size = nil, 0
        for _, a in ctx.shown.attacks do
            if a.target == me and not a.retreating and a.troops > size then worst, size = a, a.troops end
        end
        if not worst then return end
        local id, troops = worst.attacker, ctx.troops(me)
        if (out[id] or 0) >= size * .8 or troops < size * .5 or size < troops * .02 then return end
        local order = send(ctx, me, look.tiles[id], math.min(size * 1.25, troops * .5))
        if order then return order, "Hitting back at " .. name(ctx.shown.owners[id]), 3 end
    end

    -- WAR: the neighbour that is easiest to beat, never an ally, a teammate or someone with a shield.
    local function war(ctx, me, style, look, out, wars)
        local shown = ctx.shown
        local troops, cap = ctx.troops(me), math.max(1, ctx.cap(me))
        local spare = troops - cap * style.reserve
        if spare < cap * .05 then return end
        local shielded = shown.owners[me].shieldEnd > shown.step
        local need, full = wanted(ctx, me, style)
        local best, bestScore
        for id, touch in look.touch do
            local o = id ~= 0 and shown.owners[id]
            if o and o.alive and not friendly(ctx, me, id) and o.shieldEnd <= shown.step
                and not (shielded and o.kind ~= Kind.Tribe) and not (person(o) and not opt.players) then
                local odds = B.odds(ctx, me, id, troops)
                local score = odds * (.6 + .4 * math.min(1, touch / 40)) * (if out[id] then 1.5 else 1)
                if odds >= need and score > (bestScore or 0) then best, bestScore = id, score end
            end
        end
        if not best then return end
        if out[best] then
            if out[best] > ctx.troops(best) * .9 then return end
        elseif wars >= style.wars + (if full > .85 then 1 else 0) then return end
        local want = math.min(spare, math.max(ctx.troops(best) * 1.6, cap * .08))
        local order = send(ctx, me, look.tiles[best], want)
        if order then return order, ("Attacking %s (%.1fx their troops)"):format(name(shown.owners[best]), troops / (ctx.troops(best) + 1)), 3 end
    end

    -- BOATS: when nothing next to you is worth taking, land somewhere else.
    local function boat(ctx, me, style, look)
        local shown, terrain = ctx.shown, ctx.terrain
        if not ctx.hasCoast(me) or #look.coast == 0 then return end
        local troops, cap = ctx.troops(me), ctx.cap(me)
        if troops < cap * (style.reserve + .08) then return end
        local W = terrain.width
        local all, need = shoreline(terrain), wanted(ctx, me, style)
        if #all == 0 then return end
        -- Nobody left to fight on this land: the boats are the front now, so fill them better and send them sooner.
        local alone = not look.touch[0]
        for id in look.touch do
            if id ~= 0 and not friendly(ctx, me, id) then alone = false end
        end
        local share = if alone then 300 else 200
        local best, bestScore, bestCheck
        for _ = 1, 400 do
            local t = all[math.random(#all)]
            local id, score = r16(shown.owner, t * 2), 0
            if id == 0 then
                if r8(shown.fallout, t) == 0 then score = 3 end
            elseif id ~= me and not look.touch[id] then
                local o = shown.owners[id]
                if not (person(o) and not opt.players) and not friendly(ctx, me, id) then
                    -- A landing meets the troops standing on that piece of land, not their whole army at once.
                    local odds = B.odds(ctx, me, id, troops)
                    if odds >= need * 1.2 then score = math.min(2.5, odds / 2) end
                end
            end
            if score > 0 then
                local from = look.coast[math.random(#look.coast)]
                local dx, dy = t % W - from % W, t // W - from // W
                score *= 200 / (200 + math.sqrt(dx * dx + dy * dy))
                if score > (bestScore or 0) then
                    local check = Sea.boatCheck(ctx, me, t, share)
                    if check.ok then best, bestScore, bestCheck = t, score, check end
                end
            end
        end
        if best then
            local where = if bestCheck.target == 0 then "empty land" else name(shown.owners[bestCheck.target])
            return { kind = "boat", tile = best, share = share }, "Boat to " .. where, if alone then 2 else 8
        end
    end

    -- GOLD: cities for a bigger army, then ports and factories for income, defence posts where someone strong is waiting.
    local function build(ctx, me, look)
        local shown = ctx.shown
        local gold = ctx.gold(me)
        local have = {}
        for _, id in ctx.buildingsOf(me) do
            local b = shown.buildings[id]
            have[b.kind] = (have[b.kind] or 0) + math.max(1, b.level)
        end
        local city, port, factory, post = have[Building.City] or 0, have[Building.Port] or 0, have[Building.Factory] or 0, have[Building.DefencePost] or 0
        local function try(kind, spots, label)
            local price = Build.price(ctx, me, kind, 1)
            if price > gold then return end
            local levels = if Build.UPGRADABLE[kind] then math.clamp(gold // (price * 4), 1, 10) else 1 -- more at once when rich
            for i = 1, math.min(6, #spots) do
                local plan = Build.plan(ctx, me, kind, spots[if #spots <= 6 then i else math.random(#spots)], levels)
                if plan.ok then return { kind = "build", building = kind, tile = plan.tile, levels = levels }, label, 2 end
            end
        end
        if city > 0 and opt.posts and due("post", shown.step) then
            local threat, size = nil, ctx.troops(me) * .8
            for id, touch in look.touch do
                if id ~= 0 and touch >= 6 and not friendly(ctx, me, id) and ctx.troops(id) > size then threat, size = id, ctx.troops(id) end
            end
            if threat and post < math.clamp(look.land // 4000 + 1, 1, 6) then
                local a, b, c = try(Building.DefencePost, { look.front[threat] }, "Building a defence post")
                later("post", shown.step, 25)
                if a then return a, b, c end
            end
        end
        local cities, silos, silo, battery = {}, {}, have[Building.Silo] or 0, have[Building.Battery] or 0
        for _, id in ctx.buildingsOf(me) do
            local b = shown.buildings[id]
            if b.kind == Building.City then cities[#cities + 1] = b.tile elseif b.kind == Building.Silo then silos[#silos + 1] = b.tile end
        end
        if opt.shield and city >= ARM_FROM and battery < math.min(8, city * .2) and due("armed", shown.step) then
            later("armed", shown.step, 5)
            for _, b in shown.buildings do -- only worth it once somebody could fire at you
                if b.kind == Building.Silo and b.owner ~= me and not friendly(ctx, me, b.owner) then B.armed = true break end
            end
        end
        if opt.shield and B.armed and city >= ARM_FROM and battery < math.min(8, city * .2) then
            local a, b, c = try(Building.Battery, cities, "Building missile defense")
            if a then return a, b, c end
        end
        if opt.missiles and city >= ARM_FROM and silo < (if gold > 4e7 then 12 elseif gold > 1.2e7 then 5 elseif city >= 12 then 2 else 1) then
            local a, b, c = try(Building.Silo, if silo > 0 and math.random() < .5 then silos else look.inland, "Building a missile silo")
            if a then return a, b, c end
        end
        local coastal = #look.coast > 0
        if coastal and (port == 0 or (port + 1) <= city * .75) then
            local a, b, c = try(Building.Port, look.coast, "Building a port")
            if a then return a, b, c end
        end
        if city > 0 and (factory + 1) <= city * (if coastal then .3 else .75) then
            local a, b, c = try(Building.Factory, look.inland, "Building a factory")
            if a then return a, b, c end
        end
        return try(Building.City, look.inland, "Building a city")
    end

    -- MISSILES: at the biggest rival, where the blast hits a lot of their land and nobody you are friends with.
    local function pickTarget(ctx, me, look)
        local shown, best, bestScore = ctx.shown, nil, 0
        for id, o in shown.owners do
            if id ~= me and o.alive and o.land >= 1500 and o.kind ~= Kind.Tribe and not friendly(ctx, me, id) and not (person(o) and not opt.players) then
                local score = o.land * (if look.touch[id] then 1.6 else 1) * math.clamp(ctx.troops(id) / (ctx.troops(me) + 1), .3, 2)
                if score > bestScore then best, bestScore = id, score end
            end
        end
        return best
    end
    local function missile(ctx, me, look)
        local shown = ctx.shown
        local ready = Aim.readySilos(ctx, me)
        if #ready == 0 then return end
        local id = pickTarget(ctx, me, look)
        B.target = id
        if not id then return end
        local gold, land = ctx.gold(me), shown.owners[id].land
        local function can(w, spare) return Aim.price(ctx, w) * spare <= gold end
        local weapon = if land > shown.victoryLand * .06 and can(Weapon.MultiWarhead, BOMB_SPARE) then Weapon.MultiWarhead
            elseif land > 12000 and can(Weapon.HydrogenBomb, BOMB_SPARE) then Weapon.HydrogenBomb
            elseif land <= 12000 and can(Weapon.AtomicBomb, BOMB_SPARE) then Weapon.AtomicBomb else nil
        if not weapon then return end
        local owner, W, N = shown.owner, ctx.terrain.width, ctx.terrain.n
        local spots = { look.tiles[id] or shown.owners[id].start }
        for _, b in ctx.buildingsOf(id) do spots[#spots + 1] = shown.buildings[b].tile end
        local _, radius = Aim.blast(ctx, weapon)
        radius = math.max(radius, 10)
        local best, bestScore
        for _ = 1, math.min(10, #spots) do
            local t = spots[math.random(#spots)]
            if t >= 0 and r16(owner, t * 2) == id then
                local hit, mineHit, bad = 0, 0, false
                if weapon ~= Weapon.MultiWarhead then
                    for _ = 1, 60 do
                        local a, d = math.random() * 6.283, math.sqrt(math.random()) * radius
                        local x, y = math.floor(t % W + math.cos(a) * d), math.floor(t // W + math.sin(a) * d)
                        local q = y * W + x
                        if x >= 0 and x < W and q >= 0 and q < N then
                            local o = r16(owner, q * 2)
                            if o == id then hit += 1 elseif o == me then mineHit += 1 elseif o ~= 0 and friendly(ctx, me, o) then bad = true end
                        end
                    end
                end
                local score = (hit + 5 - mineHit * 5) * (if #Aim.threats(ctx, me, t) > 0 then .4 else 1)
                if not bad and score > (bestScore or 0) then best, bestScore = t, score end
            end
        end
        if not best then return end
        local check = Aim.check(ctx, me, weapon, best, 1)
        if not check.ok or Aim.breaksAlliance(ctx, me, weapon, best) then return end
        local label = if weapon == Weapon.MultiWarhead then "Multi-warhead missile" elseif weapon == Weapon.HydrogenBomb then "Hydrogen bomb" else "Atomic bomb"
        return { kind = "launch", weapon = weapon, tile = best, count = 1 }, label .. " at " .. name(shown.owners[id]), if gold > Aim.price(ctx, weapon) * 4 then 3 else 8
    end

    -- WARSHIPS: a few near your ports. They guard your trade and sink landings on their own.
    local function warship(ctx, me, look)
        local shown, terrain = ctx.shown, ctx.terrain
        local ports = {}
        for _, id in ctx.buildingsOf(me) do
            local b = shown.buildings[id]
            if b.kind == Building.Port and b.done <= shown.step then ports[#ports + 1] = b.tile end
        end
        local owned = Sea.warshipsOf(ctx, me)
        if #ports < 2 or owned >= math.min(5, 1 + #ports // 3) or ctx.gold(me) < Sea.warshipPrice(ctx, owned) * SHIP_SPARE then return end
        local W = terrain.width
        for _ = 1, 40 do
            local from = ports[math.random(#ports)]
            local t = from + math.random(-60, 60) + math.random(-60, 60) * W
            if t >= 0 and t < terrain.n and r8(terrain.code, t) % 8 <= 1 and Sea.warshipCheck(ctx, me, t).ok then
                return { kind = "warship", tile = t }, "Sending out a warship", 20
            end
        end
    end

    -- FRIENDS: say yes to those who ask, keep alliances going, and ask the strongest neighbours.
    local function friends(ctx, me, look)
        local shown = ctx.shown
        -- Someone has to be left to fight: allied with everybody around you means no more land.
        local foes, need = {}, wanted(ctx, me, STYLES[opt.style] or STYLES.Balanced)
        local foeCount, allies = 0, 0
        for id in look.touch do
            local o = id ~= 0 and shown.owners[id]
            if o and o.alive then
                if friendly(ctx, me, id) then allies += 1
                elseif B.odds(ctx, me, id, ctx.troops(me)) >= need then foes[id] = true; foeCount += 1 end
            end
        end
        local function roomWithout(id) return look.touch[0] ~= nil or foeCount - (if foes[id] then 1 else 0) >= 1 end
        for _, r in shown.requests do
            if r.to == me then
                local o = shown.owners[r.from]
                if o and o.alive and roomWithout(r.from) and ctx.troops(r.from) > ctx.troops(me) * .5 then return { kind = "ally", action = "accept", other = r.from }, "Allying with " .. name(o), 2 end
            end
        end
        for id, a in shown.alliances do
            if (a.a == me or a.b == me) and a.expires - shown.step < ctx.P.renewWindow - 20 and due("renew" .. id .. "/" .. a.expires, shown.step) then
                local mineSaid = if a.a == me then a.renewA else a.renewB
                local other = if a.a == me then a.b else a.a
                if not mineSaid and (foeCount > 0 or look.touch[0] or ctx.troops(other) > ctx.troops(me)) then
                    later("renew" .. id .. "/" .. a.expires, shown.step, 60)
                    return { kind = "ally", action = "renew", other = other }, "Renewing with " .. name(shown.owners[other]), 2
                end
            end
        end
        if not opt.askAllies or not due("ask", shown.step) then return end
        local best, size = nil, ctx.troops(me) * 1.1
        for id in look.touch do
            local o = id ~= 0 and shown.owners[id]
            if o and o.alive and o.kind ~= Kind.Tribe and not friendly(ctx, me, id) then
                local n = shown.nextAsk[me * 4096 + id]
                if ctx.troops(id) > size and not (n and n > shown.step) and not ctx.extra.hasRequest(me, id) then best, size = id, ctx.troops(id) end
            end
        end
        if best and (foeCount > 0 or look.touch[0]) then
            later("ask", shown.step, 15)
            return { kind = "ally", action = "ask", other = best }, "Asking " .. name(shown.owners[best]) .. " to ally", 2
        end
    end

    -- STUCK: only friends around you and a full army. Off unless you turn it on: it makes you a traitor for 30 seconds.
    local function leaveAlly(ctx, me, look)
        if ctx.troops(me) < ctx.cap(me) * .9 or look.touch[0] then return end
        local best, bestOdds
        for id, touch in look.touch do
            if not ctx.isAllied(me, id) then
                if not ctx.isTeammate(me, id) then return end
            elseif touch >= 6 and ctx.shown.owners[id].kind == Kind.Nation then
                local odds = B.odds(ctx, me, id, ctx.troops(me))
                if odds >= 2.5 and odds > (bestOdds or 0) then best, bestOdds = id, odds end
            end
        end
        if best then return { kind = "ally", action = "break", other = best }, "Leaving the alliance with " .. name(ctx.shown.owners[best]), 60 end
    end

    -- RETREAT: call back an attack that has got hopeless.
    local function retreat(ctx, me, out)
        for id, a in ctx.shown.attacks do
            if a.attacker == me and a.target ~= 0 and not a.retreating and not a.boat then
                local theirs = ctx.troops(a.target)
                if theirs > a.troops * 12 and ctx.troops(me) < theirs * .5 and a.troops > ctx.troops(me) * .05 then
                    return { kind = "retreat", attack = a.id or id }, "Pulling back from " .. name(ctx.shown.owners[a.target]), 5
                end
            end
        end
    end

    -- One decision. Returns the order, what it is in words, and how many seconds to wait before that kind again.
    function B.think(state)
        if not state or state.local_owner == 0 then return end
        if B.state ~= state then B.reset(); B.state = state end
        local ctx = state:ctx()
        local me, shown = state.local_owner, ctx.shown
        local o = shown.owners[me]
        if not o or not o.alive or shown.phase == Phase.Over then return end
        if not o.placed then
            if opt.start and due("start", shown.step) and shown.step >= (opt.startAfter or 0) then
                local t = B.pickStart(state)
                later("start", shown.step, 4)
                if t then return { kind = "start", tile = t }, "Picked a starting spot" end
            end
            return
        end
        if shown.phase ~= Phase.Play then return end
        local style = STYLES[opt.style] or STYLES.Balanced
        if not B.survey or shown.step - B.survey.step >= 15 then
            B.look(state)
            if B.state ~= state then return end
        end
        local look = B.survey
        local out, wars = mine(ctx, me)
        local function try(on, key, fn, ...)
            if not on or not due(key, shown.step) then return end
            local order, words, wait = fn(ctx, me, ...)
            if order then later(key, shown.step, wait or 2) return order, words end
        end
        local order, words = try(opt.friends, "friends", friends, look)
        if not order then order, words = try(opt.defend, "back", strikeBack, style, look, out) end
        if not order then order, words = try(opt.defend, "retreat", retreat, out) end
        if not order then order, words = try(opt.expand, "expand", expand, style, look, out) end
        if not order then order, words = try(opt.missiles, "missile", missile, look) end
        if not order then order, words = try(opt.warships, "warship", warship, look) end
        if not order then order, words = try(opt.build, "build", build, look) end
        if not order then order, words = try(opt.war, "war", war, style, look, out, wars) end
        if not order then order, words = try(opt.breakAllies, "leave", leaveAlly, look) end
        if not order and opt.boats and due("boat", shown.step) then
            later("boat", shown.step, 4)
            if not look.touch[0] or shown.step - shown.playStart > 900 then
                local wait
                order, words, wait = boat(ctx, me, style, look)
                if order then later("boat", shown.step, wait) end
            end
        end
        if not order and opt.reinforce and due("reinforce", shown.step) then
            later("reinforce", shown.step, 5)
            if ctx.troops(me) < ctx.cap(me) * .6 and Arsenal.reinforceCheck(ctx, me).ok then order, words = { kind = "reinforce" }, "Calling reinforcements" end
        end
        return order, words
    end
    return B
end
-- === END BRAIN ===

-- === WINDOW ===
local UI = CoolGUI.new({
    title        = "RoWorld",
    subtitle     = "Plays the map for you",
    version      = "v1.2",
    glyph        = "R",
    theme        = "obsidian",
    configFolder = "RoWorld",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabAuto = UI:addTab("Autopilot", catMain, { icon = "play" })
local tabMatch = UI:addTab("Match", catMain, { icon = "chart" })
local tabFriends = UI:addTab("Alliances", catWorld, { icon = "users" })
local tabNext = UI:addTab("Next Match", catWorld, { icon = "globe" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
-- The engine is a normal module. The session is the table the game keeps your match in.
local Engine, session
local missing = nil -- why the hub can't work, in words
local nextLook, looks = 0, 0
local function find()
    if session and Engine then return session end
    if os.clock() < nextLook then return nil end
    looks += 1
    nextLook = os.clock() + math.min(30, 3 * looks)
    if not env.getgc then missing = "Your executor has no getgc, which this hub needs to read the match." return nil end
    if not Engine then
        local folder = ReplicatedStorage:FindFirstChild("Engine")
        local ok, value = pcall(function() return folder and require(folder) end)
        if ok and type(value) == "table" and value.Rules and value.Build and value.Sea then Engine = value end
    end
    for _, value in ipairs(env.getgc(true)) do
        if type(value) == "table" and rawget(value, "lobby") and rawget(value, "_queued") and rawget(value, "state_ready") and type(value.send_order) == "function" then
            session = value
            break
        end
    end
    if session and Engine then missing = nil return session end
    if looks >= 4 then missing = "The game was changed, so this hub can't read the match any more." end
    return nil
end

-- The match you play in right now, or nil on the title screen and while watching
local function playing()
    local s = find()
    local state = s and s.state
    if not state or s.mode == 0 or not state.shown or (state.local_owner or 0) == 0 then return nil end
    local owner = state.shown.owners[state.local_owner]
    if not owner then return nil end
    return state, owner, s
end

local function short(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return ("%.2fB"):format(n / 1e9) elseif n >= 1e6 then return ("%.2fM"):format(n / 1e6) elseif n >= 1e4 then return ("%.0fK"):format(n / 1e3) end
    return ("%.0f"):format(n)
end
local function men(n) return short((tonumber(n) or 0) / 10) end -- the game shows troops divided by 10
local function ownerName(state, id)
    local o = state.shown.owners[id]
    return o and o.name ~= "" and o.name or "Someone"
end

-- === AUTOPILOT ===
local on, pace = false, 1.5
local opt = { style = "Balanced", start = true, expand = true, war = true, players = true, defend = true, boats = true, build = true, posts = true, missiles = true, shield = true, warships = true, reinforce = true, friends = true, askAllies = true, breakAllies = false }
local slice = os.clock()
local function breathe() -- reading the whole map takes a while, so it is spread over frames
    if os.clock() - slice > 0.003 then
        task.wait()
        slice = os.clock()
    end
end
local brain

local pilot = tabAuto:addGroup("Autopilot", true)
local grid = pilot:addStatGrid({
    { id = "land", label = "Your Land", value = "-" },
    { id = "rank", label = "Place", value = "-" },
    { id = "troops", label = "Troops", value = "-" },
}, 3)
local setPilot = pilot:addToggle("Play for Me", "Plays the match with the options below. You can still click yourself.", false, function(v)
    on = v
    UI:setStatus(v and "Playing for you" or "Autopilot off", v and "success" or nil)
end, "pilot")
local doing = pilot:addLabel("Turn it on in a match or before one.")
pilot:addDropdown("Style", "Careful keeps more troops home. Aggressive attacks sooner.", { "Careful", "Balanced", "Aggressive" }, 2, function(v) opt.style = v end, "style")
pilot:addSlider("Time Between Orders", "Slower looks more like a person.", 1, 10, pace, function(v) pace = v end, { step = 0.5, suffix = " s", flag = "pace" })

local parts = tabAuto:addGroup("What It May Do", true)
local function part(title, desc, key) parts:addToggle(title, desc, opt[key], function(v) opt[key] = v end, key) end
part("Pick a Start", "Finds open land away from others, near water.", "start")
part("Take Empty Land", "While there is any next to you.", "expand")
part("Attack", "The neighbor that is easiest to beat. Never allies or teammates.", "war")
part("Attack Real Players", "Off: only nations and tribes, also for boats and missiles.", "players")
part("Hit Back", "Answers attacks on you and calls off hopeless ones.", "defend")
part("Send Boats", "Lands on other coasts when nothing nearby is worth it.", "boats")
part("Build", "Cities first, then ports and factories.", "build")
part("Defense Posts", "Where a stronger neighbor touches your land.", "posts")
part("Launch Missiles", "Bombs your biggest rival with gold you have left over. Never where allies would be hit.", "missiles")
part("Missile Defense", "Protects your cities once someone else has a silo.", "shield")
part("Warships", "A few near your ports, to guard trade and stop landings.", "warships")
part("Reinforcements", "If you own them in the game's shop.", "reinforce")

-- === ALLIANCES ===
local friends = tabFriends:addGroup("Alliances", true)
friends:addToggle("Accept and Renew", "Always leaves someone you can still attack.", true, function(v) opt.friends = v end, "friends")
friends:addToggle("Ask Strong Neighbors", "So they fight someone else.", true, function(v) opt.askAllies = v end, "askAllies")
friends:addToggle("Leave When Stuck", "Breaks an alliance with a weak nation if only allies are around you. Marks you as a traitor for 30 seconds. Never done to players.", false, function(v) opt.breakAllies = v end, "breakAllies")
friends:addLabel("These work while Play for Me is on.")

-- === MATCH ===
local now = tabMatch:addGroup("Right Now", true)
local stats = now:addStatGrid({
    { id = "growth", label = "Troops per Second", value = "-" },
    { id = "full", label = "Army Full", value = "-" },
    { id = "gold", label = "Gold", value = "-" },
}, 3)
now:addLabel("Your army grows fastest at about 42% full. Above that, use troops instead of saving them.")
local near = tabMatch:addGroup("Neighbors", true)
local nearText = near:addLabel("Shows up when you play.")
local alerts = tabMatch:addGroup("Warnings", true)
local warnAttack, warnBomb = true, true
alerts:addToggle("Attack Warning", "Who is attacking you and with how many.", true, function(v) warnAttack = v end, "warnAttack")
alerts:addToggle("Missile Warning", "When a missile is on its way to your land.", true, function(v) warnBomb = v end, "warnBomb")
tabMatch:addGroup("What Happened", true):addLog({ title = "Log" })

-- === NEXT MATCH ===
local MODES = { ["Free for all"] = "ffa", ["Teams"] = "team", ["World"] = "world" }
local nextOn, nextMode = false, "ffa"
local again = tabNext:addGroup("Next Match", true)
again:addToggle("Join by Itself", "Leaves 15 seconds after a match is over for you and lines up for the next one.", false, function(v) nextOn = v end, "nextOn")
again:addDropdown("Mode", nil, { "Free for all", "Teams", "World" }, 1, function(v) nextMode = MODES[v] or "ffa" end, "nextMode")
local nextText = again:addLabel("Together with Play for Me it keeps playing match after match.")

-- === LOOPS ===
local busy, nextOrder, fails, lastState = false, 0, 0, nil
UI:loop(0.25, function()
    if not on or busy or os.clock() < nextOrder then return end
    local state, _, s = playing()
    if not state then lastState = nil doing.Text = missing or "Waiting for a match." return end
    if state ~= lastState then -- a new match: look around for a moment first
        lastState = state
        nextOrder = os.clock() + 2 + math.random() * 2
        return
    end
    brain = brain or newBrain(Engine, opt, breathe)
    busy, slice = true, os.clock()
    local ok, order, words = pcall(brain.think, state)
    busy = false
    if not ok then
        fails += 1
        nextOrder = os.clock() + 3
        if fails == 5 then
            setPilot.set(false)
            UI:notify("Autopilot stopped", "Something in the game does not work as expected: " .. tostring(order):sub(1, 120), "danger", 10)
            fails = 0
        end
        return
    end
    fails = 0
    if not order then nextOrder = os.clock() + 0.75 return end
    if not on or not UI:isAlive() or s.state ~= state then return end -- turned off or a new match while it was thinking
    s:send_order(order)
    nextOrder = os.clock() + pace * (0.8 + math.random() * 0.5)
    doing.Text = words .. "."
    UI:log(words, "info")
end)

local told = false
UI:loop(1, function()
    local state, me = playing()
    if missing and not told then
        told = true
        UI:notify("RoWorld hub can't start", missing, "danger", 12)
    end
    if not state or not me.alive or not me.placed then
        grid.setMany({ land = "-", rank = "-", troops = "-" })
        stats.setMany({ growth = "-", full = "-", gold = "-" })
        nearText.Text = "Shows up when you play."
        return
    end
    local shown, id, ctx = state.shown, state.local_owner, state:ctx()
    local rank, count = 1, 0
    for other, o in pairs(shown.owners) do
        if o.alive and o.land > 0 then
            count += 1
            if other ~= id and o.land > me.land then rank += 1 end
        end
    end
    local cap = math.max(1, ctx.cap(id))
    grid.setMany({ land = ("%.1f%%"):format(me.land * 100 / math.max(1, shown.victoryLand)), rank = ("%d of %d"):format(rank, count), troops = men(ctx.troops(id)) })
    stats.setMany({ growth = men(Engine.Info.growth(ctx, id)), full = ("%d%%"):format(ctx.troops(id) * 100 // cap), gold = short(ctx.gold(id)) })
    local list = {}
    for _, other in ipairs(me.borders or {}) do
        local o = other ~= 0 and shown.owners[other]
        if o and o.alive then
            local why = ctx.isTeammate(id, other) and "teammate" or ctx.isAllied(id, other) and "ally" or o.shieldEnd > shown.step and "shielded"
                or ("you have %.1fx"):format(ctx.troops(id) / (ctx.troops(other) + 1))
            table.insert(list, { t = ctx.troops(other), s = ("%s: %s troops, %s"):format(ownerName(state, other), men(ctx.troops(other)), why) })
        end
    end
    table.sort(list, function(a, b) return a.t > b.t end)
    local lines = {}
    for i = 1, math.min(8, #list) do lines[i] = list[i].s end
    if #list > 8 then table.insert(lines, ("and %d more"):format(#list - 8)) end
    nearText.Text = #lines > 0 and table.concat(lines, "\n") or "Nobody touches your land."
end)

local seen, seenState = {}, nil
UI:loop(0.5, function()
    local state = playing()
    if not state then return end
    if state ~= seenState then seen, seenState = {}, state end
    local shown, id = state.shown, state.local_owner
    for key, a in pairs(shown.attacks) do
        if a.target == id and not a.retreating and not seen["a" .. key] then
            seen["a" .. key] = true
            -- Small attacks come all the time, so only those of at least 5% of your troops
            if warnAttack and a.troops * 20 >= state:ctx().troops(id) then
                UI:notify("Under attack", ("%s, %s troops."):format(ownerName(state, a.attacker), men(a.troops)), "warning", 5)
            end
        end
    end
    for key, f in pairs(shown.flights) do
        if not seen["f" .. key] then
            seen["f" .. key] = true
            if warnBomb and f.owner ~= id and f.to and f.to >= 0 and buffer.readu16(shown.owner, f.to * 2) == id then
                UI:notify("Missile on its way", ("From %s, %d seconds left."):format(ownerName(state, f.owner), math.max(0, (f.launched + f.flight - shown.step) // 10)), "danger", 6)
            end
        end
    end
end)

local overSince, askedAt
UI:loop(1, function()
    local s = nextOn and find()
    if not s then overSince = nil nextText.Text = "Together with Play for Me it keeps playing match after match." return end
    local clock = os.clock()
    if s.mode ~= 0 then
        askedAt = nil
        local state, me = playing()
        local over = state and (state.shown.phase == 3 or (me.placed and not me.alive))
        if not over then overSince = nil nextText.Text = "You are in a match." return end
        overSince = overSince or clock
        local left = math.ceil(15 - (clock - overSince))
        nextText.Text = ("The match is over. Leaving in %d seconds."):format(math.max(0, left))
        if left <= 0 then
            overSince = nil
            s:leave_match()
        end
        return
    end
    overSince = nil
    local line = s.public and s.public.state or "idle"
    if line ~= "idle" then nextText.Text = "Waiting in line." return end
    if s:is_building() or not s:multiplayer_available() then nextText.Text = "Waiting for the game." return end
    askedAt = askedAt or clock - 25 -- 5 seconds on the title screen first, then once every 30
    if clock - askedAt >= 30 then
        askedAt = clock
        s:join_public(nextMode)
    end
    nextText.Text = "Lining up."
end)

-- === TOOLS ===
local tools = tabTools:addGroup("Tools", true)
local antiAfk = true
tools:addToggle("Anti-AFK", "Neither Roblox nor the match counts you as away.", true, function(v) antiAfk = v end, "antiAfk")
UI:track(LocalPlayer.Idled:Connect(function()
    if not antiAfk then return end
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
end))
UI:loop(20, function() -- the same sign of life the game sends when you move the mouse
    local _, _, s = playing()
    if antiAfk and s and s.mode == 2 then s:note_activity() end
end)
local reload = false
tools:addToggle("Start Again After a Hop", "Turn on if this hub is not in your executor's AutoExec folder.", false, function(v) reload = v end, "reload")
local function travel(how, opts)
    local ok, src = pcall(function() return game:HttpGet(HOP_URL) end)
    local fn = ok and loadstring(src)
    if not fn then return UI:notify("Could not hop", "The hop helper did not download. Try again.", "danger") end
    opts.autoExecUrl = reload and HUB_URL or nil
    UI:notify("Leaving", how == "rejoin" and "Joining this server again..." or "Looking for a server...", "info")
    local went, why = fn()[how](opts)
    if not went then UI:notify("Could not hop", tostring(why), "danger") end
end
tools:addButtonRow("Join Another Server", "Quiet has the fewest players.", {
    { text = "Quiet", style = "accent", callback = function() travel("hop", { sort = "smallest" }) end },
    { text = "Random", callback = function() travel("hop", { sort = "random" }) end },
})
tools:addButton("Join This Server Again", "Fixes most stuck games.", "Rejoin", function() travel("rejoin", {}) end)
tools:addButton("Default Hub", "Opens next to this one: auto-rejoin, FPS limit, Record Actions and Copy Prompt.", "Open", function()
    if shared then
        local opened, why = shared.openDefault()
        if not opened then UI:notify("Could not open", "The default hub " .. why, "danger") end
        return
    end
    local ok, src = pcall(function() return game:HttpGet(DEFAULT_HUB, true) end)
    local fn = ok and loadstring(src, "=Universal Hub")
    if not fn then return UI:notify("Could not open", "The default hub did not download. Try again.", "danger") end
    fn()
end)

UI:onUnload(function() on, nextOn = false, false end)
tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
