-- Survive 99 Nights hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (read from its scripts and its map, 2026-12-25, unless it says web):
--   workspace has State (Day/Night), SecondsLeft, StoryDayCounter and Progress (campfire level). The server runs that clock:
--     a day is 3 minutes and a night 1:30 (web, fits the clock seen live). Nothing here can speed it up.
--   Every morning adds 1 day, 1 more per rescued kid (4) and 1 more per kind of bed (4): 9 days per night at most.
--   ToolDamageObject(target, tool, hit id, your CFrame, last hit) has no damage in it: the server decides that from the weapon.
--     The game's own swing hits everything in a box of about 7 studs, once per ToolCooldown.
--   Loose things are in workspace.Items: BurnFuel (campfire), Scrappable and the tag CanBeGrinded (bench), RestoreHunger, Cookable.
--     The sack: RequestBagStoreItem and RequestBagDropItem. Then RequestBurnItem, RequestCookItem or RequestScrapItem.
--   Prices, SoldOut and CraftingTableTier are on ReplicatedStorage["Crafting Table"], what the camp has is on Map.Campground.
--   Map.MissingKids holds where the kids are. Their door needs the key that the animals in front of it drop. Kids go in the sack.
--   Small trees have 50 health. Big ones 1750, need a tier 3 axe, and are the only ones that name a sapling.
--   The Deer can't be attacked (NotAttackable).
-- Tried live on 2026-12-25, alone in a match:
--   Hits count up to 64 studs (100 is refused), on every target at once, but only as often as ToolCooldown. The tool must be held.
--   Things can be dragged to the camp from anywhere (9700 studs) when you hold them there for 0.4 s first. Chests open from anywhere.
--   Floating 24 studs up, nothing hurts you. 5 wolves took 4 seconds. The kid can be picked up from 35 studs.
--   1 kid and 3 beds gave 5 days for the first night, 4 kids and 3 beds 8 days: day 1, 6, 14, 22 after three nights.
--   All 4 kids came home, the last three in 42 seconds once the campfire was big enough. Campfire level 6 on day 22.
--   The campfire takes fuel from anywhere too, half a second apiece, but only when the game's own touch script is kept out of it.
--   Ground far away loads late: without floating you fall through it and the run is over.
--   A thing that is lost keeps its name in workspace.Items but has no parts. The bench does not take it.
--   Fortress: 20 farm plots on one spot took 33 seconds. Torches and bear traps are refused on top of each other. Chopping big
--     trees with a Strong Axe gives about 45 saplings a minute. They come up in the morning when they were
--     planted 3 minutes before, also 1 stud apart.
--   Far things load when the game is asked to (RequestStreamAroundAsync): campfire level 6 after 23 seconds of a fresh match.
--   All chests of a fresh match (33 to 50) open within 15 seconds: 1967 of them in 51 matches held no Diamond. With campfire level 6
--     and the whole map loaded there are up to 65. The buildings only load near you, unless the game is asked for each part of the map.
--   A Diamond lay in a Jungle chest and could be taken from 512 studs away. Day 50 gave 2 more and day 99 gave 3.
--   Six cultists attacked the wall: the only ones inside came through the one hole that was still there. Saplings are also taken on paths.
--   20 farm plots on one spot: 17 of them were ripe on one morning, and about 100 carrots lay there.
--   A lightning rod caught a strike right where the player stood.
--   A storm: CreateLightning names the spot and the seconds until it hits (5.5). It hurts within 18 studs of the spot on the ground.
--   Stronghold: 11 waves of cultists on 3 floors took 41 seconds from 22 studs above them, without a scratch, and gave 5 Diamonds.
--     The second one ran into the night: the Deer stood on the roof next to you, 40 health a hit. The clock runs 20 minutes from the win.
--     It starts when you walk through the first room, never before OpenTime. Level goes up when it is won, OpenTime only later.
--   Ammo is taken with RequestConsumeItem, close by: 46 packs in 7 seconds. Two guns or swords can be carried, so the weaker is dropped.
-- Not tried live: cooking, Hunt, Dodge Lightning during a real strike, the third raid (more cultists), and starting new matches by itself.
-- Left alone on purpose: ForyxeAdmin_V3 and every other admin or test remote, revives and everything that costs Robux or Diamonds.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.14/library.lua"))()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Tags = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Survive 99 Nights",
    subtitle     = "Yoki",
    version      = "v1.10",
    glyph        = "9",
    theme        = "obsidian",
    configFolder = "Survive99Nights",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)

local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabRoute = UI:addTab("Day 100", catMain, { icon = "trophy" })
local tabFight = UI:addTab("Fight", catMain, { icon = "sword" })
local tabCamp = UI:addTab("Camp", catMain, { icon = "home" })
local tabFort = UI:addTab("Fortress", catMain, { icon = "shield" })
local tabDiamonds = UI:addTab("Diamonds", catMain, { icon = "star" })
local tabSee = UI:addTab("Find Things", catWorld, { icon = "eye" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
-- Everything that touches the game is in G, so an update of the game breaks one place.
local G = {}
local function flat(v) return Vector3.new(v.X, 0, v.Z) end -- without the height
local reach = 60 -- studs, the slider in Fight

function G.at(path) -- G.at("Map.Campground.MainFire") or nil
    local obj = workspace
    for name in path:gmatch("[^%.]+") do
        obj = obj and obj:FindFirstChild(name)
    end
    return obj
end
function G.list(path)
    local folder = G.at(path)
    return folder and folder:GetChildren() or {}
end
function G.pos(obj)
    if obj:IsA("BasePart") then return obj.Position end
    local ok, cf = pcall(function() return obj:GetPivot() end)
    return ok and cf.Position or nil
end
local function remote(name)
    local folder = ReplicatedStorage:FindFirstChild("RemoteEvents")
    return folder and folder:FindFirstChild(name)
end
function G.tell(name, ...)
    local r = remote(name)
    if r then r:FireServer(...) end
end
function G.ask(name, ...) -- the server's answer, or nil when it takes longer than 4 seconds
    local r = remote(name)
    if not r then return nil end
    local args, done, answer = table.pack(...), false, nil
    task.spawn(function()
        pcall(function() answer = r:InvokeServer(table.unpack(args, 1, args.n)) end)
        done = true
    end)
    local from = os.clock()
    while not done and os.clock() - from < 4 do task.wait() end
    return answer
end
function G.yes(answer) return answer == true or type(answer) == "table" and answer.Success == true end

function G.day() return workspace:GetAttribute("StoryDayCounter") or 1 end
function G.night() return workspace:GetAttribute("State") == "Night" end
function G.left() return workspace:GetAttribute("SecondsLeft") or 0 end
function G.level() return workspace:GetAttribute("Progress") or 1 end
function G.has(what) -- "Wood", "Scrap", "Gems": what the camp has
    local camp = G.at("Map.Campground")
    return camp and camp:GetAttribute("Total" .. what) or 0
end
function G.fire()
    local fire = G.at("Map.Campground.MainFire")
    if not fire then return nil, 0, 1 end
    return fire, fire:GetAttribute("FuelRemaining") or 0, math.max(1, fire:GetAttribute("FuelTarget") or 1)
end
function G.home()
    local fire = G.fire()
    return fire and G.pos(fire) or Vector3.zero
end
function G.bench() -- the thing that takes wood and scrap
    for _, obj in ipairs(Tags:GetTagged("CraftingBench")) do
        if obj:IsDescendantOf(workspace) then return obj end
    end
    return G.at("Map.Campground.CraftingBench")
end
function G.away(at) return flat(at - G.home()).Magnitude end
function G.mine(obj) -- not somebody else's
    local owner = obj:GetAttribute("Owner")
    return owner == nil or owner == LocalPlayer.UserId
end

local groundLook
function G.ground(at) -- the ground under or above a point, or nil
    local map = G.at("Map")
    local grass, snow = map and map:FindFirstChild("Ground"), map and map:FindFirstChild("Snow")
    if not grass then return nil end
    groundLook = groundLook or RaycastParams.new()
    groundLook.FilterType, groundLook.FilterDescendantsInstances = Enum.RaycastFilterType.Include, snow and { grass, snow } or { grass }
    local hit = workspace:Raycast(at + Vector3.new(0, 50, 0), Vector3.new(0, -120, 0), groundLook)
    return hit and hit.Position or nil
end

function G.tools()
    local inv = LocalPlayer:FindFirstChild("Inventory")
    return inv and inv:GetChildren() or {}
end
function G.sack() -- the sack, what is in it, and how much still fits
    for _, tool in ipairs(G.tools()) do
        if tool:HasTag("ItemBag") then
            local bag = LocalPlayer:FindFirstChild("ItemBag")
            local inside = bag and bag:GetChildren() or {}
            return tool, inside, math.max(0, (tool:GetAttribute("Capacity") or 0) - #inside)
        end
    end
    return nil, {}, 0
end
local MELEE = { GenericAxe = true, GenericSword = true, Chainsaw = true }
function G.damage(tool) return (tool:GetAttribute("WeaponDamage") or 0) / math.max(0.1, tool:GetAttribute("ToolCooldown") or 0.5) end
function G.weapon()
    local best
    for _, tool in ipairs(G.tools()) do
        if MELEE[tool:GetAttribute("ToolName")] and G.damage(tool) > (best and G.damage(best) or 0) then best = tool end
    end
    return best
end
function G.axe()
    local best
    for _, tool in ipairs(G.tools()) do
        local kind, power = tool:GetAttribute("ToolName"), tool:GetAttribute("WeaponResourceDamage") or 0
        if (kind == "GenericAxe" or kind == "Chainsaw") and power > (best and best:GetAttribute("WeaponResourceDamage") or 0) then best = tool end
    end
    return best
end

local held, heldBy, hits = nil, nil, 100000 + math.random(1, 9000) * 10
function G.hold(tool)
    local char = LocalPlayer.Character
    local handle = char and char:FindFirstChild("ToolHandle")
    local real = handle and handle:FindFirstChild("OriginalItem")
    if held == tool and heldBy == char and (not real or real.Value == tool) then return end
    held, heldBy = tool, char
    G.tell("EquipItemHandle", "FireAllClients", tool) -- how the game says it too
end
function G.hit(target, tool, last)
    local _, _, root = kit.parts()
    if not root then return end
    hits += 1
    local id = hits .. "_" .. math.abs(LocalPlayer.UserId or 0)
    task.spawn(function()
        local r = remote("ToolDamageObject")
        if r then pcall(function() r:InvokeServer(target, tool, id, root.CFrame, last) end) end
    end)
end
function G.health(npc)
    local hum = npc:FindFirstChild("NPC")
    return hum and hum:IsA("Humanoid") and hum.Health or 0, hum and hum:IsA("Humanoid") and hum.MaxHealth or 1
end
function G.enemy(npc) -- something the game lets you hit
    if npc:GetAttribute("KidId") or npc:GetAttribute("NotAttackable") or npc:GetAttribute("NotDamageable") then return false end
    if npc:GetAttribute("Tamed") or npc:GetAttribute("Dead") or npc:GetAttribute("OwnerId") then return false end
    return npc:HasTag("NPC") and G.health(npc) > 0
end
G.keep = function() return false end -- trees of your own wall, filled in below
function G.tree(obj, axe)
    if G.keep(obj) then return false end
    if obj:GetAttribute("Resource") ~= "Tree" or obj:GetAttribute("Destroyed") or obj:GetAttribute("LocalDestroyed") then return false end
    if not obj:GetAttribute("AllowTool_" .. tostring(axe:GetAttribute("ToolName"))) or (obj:GetAttribute("Health") or 0) <= 0 then return false end
    return (obj:GetAttribute("ToolTier") or 1) <= (axe:GetAttribute("AxeLevel") or axe:GetAttribute("ToolTier") or 1)
end

-- === THE PLAN ===
local ORDER = { "Old Bed", "Crafting Bench 2", "Regular Bed", "Crafting Bench 3", "Good Bed", "Crafting Bench 4", "Giant Bed" }
local BEDS = { "Old Bed", "Regular Bed", "Good Bed", "Giant Bed" }
local KIDS = { { "DinoKid", "Dino Kid" }, { "KrakenKid", "Kraken Kid" }, { "SquidKid", "Squid Kid" }, { "KoalaKid", "Koala Kid" } }
local TOP_FIRE = 6

local P = { crafted = {}, home = {}, counted = nil }
function P.entry(name)
    local folder = ReplicatedStorage:FindFirstChild("Crafting Table")
    return folder and folder:FindFirstChild(name)
end
function P.made(name)
    if P.crafted[name] then return true end
    local e = P.entry(name)
    return e ~= nil and e:GetAttribute("SoldOut") == true
end
function P.next()
    for _, name in ipairs(ORDER) do
        if P.entry(name) and not P.made(name) then return name end
    end
    return nil
end
function P.missing(name) -- what the camp still needs for one thing: wood, scrap, gems
    local e = P.entry(name)
    if not e then return 0, 0, 0 end
    local function short(price, have) return math.max(0, (e:GetAttribute(price) or 0) - G.has(have)) end
    return short("WoodPrice", "Wood"), short("ScrapPrice", "Scrap"), short("GemPrice", "Gems")
end
P.extra = function() return 0, 0 end -- wood and scrap for the fortress, filled in below
function P.stillNeeded(beds) -- wood and scrap for everything that is left. beds: whether to count the beds and benches
    local wood, scrap = P.extra()
    wood, scrap = wood - G.has("Wood"), scrap - G.has("Scrap")
    for _, name in ipairs(beds ~= false and ORDER or {}) do
        local e = not P.made(name) and P.entry(name)
        if e then
            wood += e:GetAttribute("WoodPrice") or 0
            scrap += e:GetAttribute("ScrapPrice") or 0
        end
    end
    return math.max(0, wood), math.max(0, scrap)
end
function P.kid(id)
    for _, npc in ipairs(G.list("Characters")) do
        if npc:GetAttribute("KidId") == id then return npc end
    end
    return nil
end
function P.isHome(id)
    if P.home[id] then return true end
    local kid = P.kid(id)
    if kid and kid:GetAttribute("Lost") == false then P.home[id] = true end -- nil: not loaded yet
    return P.home[id] == true
end
function P.count()
    local kids, beds = 0, 0
    for _, k in ipairs(KIDS) do if P.isHome(k[1]) then kids += 1 end end
    for _, name in ipairs(BEDS) do if P.made(name) then beds += 1 end end
    return kids, beds
end
function P.perNight()
    local kids, beds = P.count()
    return math.max(1 + kids + beds, P.counted or 1)
end
function P.timeLeft() -- seconds until day 100 when nothing more is added
    local day = G.day()
    if day >= 100 then return 0 end
    local mornings = math.ceil((100 - day) / P.perNight())
    return G.left() + (G.night() and 0 or 90) + (mornings - 1) * 270
end

-- === WHAT IS IT DOING ===
local doing, why = "Nothing yet", "Switch on Run It All, or single switches in Fight and Camp."
local function say(what, because)
    if doing ~= what then UI:log(what .. ": " .. because) end
    doing, why = what, because
end
local skip = {} -- thing -> when to try it again, after the server said no. Strong keys: Roblox drops weak ones too early
local function skipped(obj) return (skip[obj] or 0) > os.clock() end
local function giveUp(obj, seconds) skip[obj] = os.clock() + seconds end
UI:loop(30, function()
    for obj, untilWhen in pairs(skip) do
        if untilWhen < os.clock() then skip[obj] = nil end
    end
end)

local JOBS = { "autoKill", "autoKids", "autoChop", "autoPlant", "autoFire", "autoCraft", "autoEat", "autoChests", "loot" }
local function on(flag)
    return UI:isAlive() and (kit.on[flag] or (kit.on.route or kit.on.diamondRun) and table.find(JOBS, flag) ~= nil or kit.on.diamondRun and (flag == "raid" or flag == "route")) == true
end
local function working()
    for _, flag in ipairs(JOBS) do if flag ~= "autoKill" and on(flag) then return true end end
    return on("hunt") or on("fortress") or on("farm") or on("torches") or on("trapGate") or on("rods") or on("raid")
end

-- === MOVING === only the planner moves you. It lets you float, so nothing can bite you and you can't fall
-- through ground that has not loaded yet
local function hurt(share)
    local _, hum = kit.parts()
    return not hum or hum.Health < hum.MaxHealth * share
end
local float = nil -- where the planner holds you
local dodge = nil -- where a strike is about to hit you: { back = where you stood }
UI:track(RunService.Heartbeat:Connect(function()
    local to = float or dodge and dodge.back
    if not to then return end
    local _, _, root = kit.parts()
    if root then
        root.CFrame = dodge and to + Vector3.new(0, 60, 0) or to
        root.AssemblyLinearVelocity = Vector3.zero
    end
end))
-- Lightning tells where it hits 5.5 seconds before, and only hurts in a small circle on the ground. A strike that a rod caught is harmless
local strikes, dodged = { all = 0, rods = 0 }, 0
UI:loop(1, function() -- the remote may come later than the hub
    if strikes.on then task.wait(10) return end
    local bolt = remote("CreateLightning")
    if not bolt then return end
    strikes.on = true
    UI:track(bolt.OnClientEvent:Connect(function(at, delay, caught)
        if typeof(at) ~= "Vector3" then return end
        strikes.all += 1
        if caught then strikes.rods += 1 return end
        task.wait(math.max(0, (tonumber(delay) or 5) - 0.6))
        local _, _, root = kit.parts()
        if not (UI:isAlive() and kit.on.dodge and root) or dodge or flat(root.Position - at).Magnitude > 30 then return end
        local mine = { back = root.CFrame }
        dodge = mine
        dodged += 1
        UI:log("Lifted you out of the way of lightning.", "info")
        task.wait(1.6)
        dodge = nil
        if not float and UI:isAlive() then
            root.CFrame = mine.back
            root.AssemblyLinearVelocity = Vector3.zero
        end
    end))
end)
local function go(to) -- and a moment for the server to notice
    float = CFrame.new(to)
    task.wait(0.35)
    return kit.parts() ~= nil
end
local HIGH, LOW = Vector3.new(11, 50, 6), Vector3.new(11, 4, 6)
local function goHome() return go(G.home() + (G.night() and HIGH or LOW)) end
local function atHome()
    local _, _, root = kit.parts()
    return root ~= nil and G.away(root.Position) < 45
end
local function land() -- back on your own feet
    if not float then return end
    float = nil
    local _, _, root = kit.parts()
    if root then
        root.CFrame = CFrame.new(G.home() + LOW)
        root.AssemblyLinearVelocity = Vector3.zero
    end
end
UI:onUnload(land)

local nightOut = false
local function mayLeave() return nightOut or not G.night() end

-- === HITTING ===
local swingAt, chopping, fighting = 0, false, false -- the last two are set by the planner
local function near(range)
    local _, _, root = kit.parts()
    local found = {}
    if not root then return found end
    for _, npc in ipairs(G.list("Characters")) do
        if G.enemy(npc) and not skipped(npc) then
            local at = G.pos(npc)
            local away = at and (at - root.Position).Magnitude or math.huge
            if away <= range then table.insert(found, { npc = npc, away = away }) end
        end
    end
    table.sort(found, function(a, b) return a.away < b.away end)
    return found
end
UI:loop(0.05, function()
    if os.clock() < swingAt or not (on("autoKill") or fighting or chopping) then return end
    local enemies = (on("autoKill") or fighting) and near(reach) or {}
    local tool = #enemies > 0 and G.weapon()
    if tool then
        swingAt = os.clock() + (tool:GetAttribute("ToolCooldown") or 0.5) + 0.02
        G.hold(tool)
        for i = 1, math.min(#enemies, 12) do G.hit(enemies[i].npc, tool) end
        return
    end
    local axe = chopping and G.axe()
    local _, _, root = kit.parts()
    if not (axe and root) then return end
    swingAt = os.clock() + (axe:GetAttribute("ToolCooldown") or 0.5)
    G.hold(axe)
    local n = 0
    for _, tree in ipairs(G.list("Map.Foliage")) do
        if n >= 20 then break end
        if G.tree(tree, axe) and not skipped(tree) and (G.pos(tree) - root.Position).Magnitude <= reach then
            n += 1
            G.hit(tree, axe, tree:GetAttribute("Health") <= (axe:GetAttribute("WeaponResourceDamage") or 0))
        end
    end
end)
local function clear(seconds, keep) -- fights from the air until nothing is left in reach. Returns whether it is clear
    local from, quiet = os.clock(), os.clock()
    fighting = true
    while UI:isAlive() and keep() and os.clock() - from < seconds and not hurt(0.4) do
        if #near(reach) > 0 then quiet = os.clock() end
        if os.clock() - quiet > 1.5 then break end
        task.wait(0.1)
    end
    fighting = false
    return os.clock() - quiet > 1.5
end

-- === LOOSE THINGS === the server lets you drag them from any distance, so they come to you
local W = {}
local fireStuck, burnedFor = 0, 0 -- until when not to burn, and how often in a row nothing happened
function W.lying(item) return item.Parent ~= nil and item.Parent == G.at("Items") end
function W.untouch(item)
    -- The game's own script asks the moment something touches the fire or the bench. For a thing from far away that is too
    -- early: the server says no and the thing is lost. So it can't touch anything, and we ask a moment later
    for _, part in ipairs(item:GetDescendants()) do
        if part:IsA("BasePart") then part.CanTouch = false end
    end
end
function W.pull(item, to, done, seconds) -- drags it there, then done(). The server needs a moment to see where it is
    W.untouch(item)
    G.tell("RequestStartDraggingItem", item)
    local till = os.clock() + (seconds or 0.4)
    while os.clock() < till and W.lying(item) do
        pcall(function() item:PivotTo(CFrame.new(to)) end)
        task.wait()
    end
    local answer
    if W.lying(item) then answer = done() end
    G.tell("StopDraggingItem", item)
    return answer
end
function W.toMe(item, call) -- brings it to you and asks the server something about it
    local _, _, root = kit.parts()
    if not root then return false end
    local answer = W.pull(item, root.Position + Vector3.new(0, 0, -4), function() return G.ask(call, item) end)
    if G.yes(answer) then return true end
    giveUp(item, 60)
    return false
end
function W.food() -- cooked or fresh
    local list = {}
    for _, item in ipairs(G.list("Items")) do
        local hunger = item:GetAttribute("RestoreHunger")
        if hunger and hunger > 0 and not item:GetAttribute("Cookable") and G.mine(item) and not skipped(item) then
            table.insert(list, { item = item, value = hunger })
        end
    end
    table.sort(list, function(a, b) return a.value > b.value end)
    return list
end
function W.fuelLow()
    local _, fuel, full = G.fire()
    return fuel / full < 0.25
end
function W.wantsFuel()
    local _, fuel, full = G.fire()
    return os.clock() > fireStuck and (G.level() < TOP_FIRE or fuel / full < 0.8)
end
function W.solid(item) return item:FindFirstChildWhichIsA("BasePart", true) ~= nil end -- not loaded, or lost: only a name
function W.usable(item)
    if not W.solid(item) then return false end
    if skipped(item) or not G.mine(item) or item:GetAttribute("RagdollBody") or item:GetAttribute("Locked") then return false end
    local kind = item:GetAttribute("Interaction")
    return kind == nil or kind == "Item"
end
function W.forBench() -- wood and scrap that the beds and benches still need
    local wood, scrap = P.stillNeeded(on("autoCraft"))
    local list, other = {}, false
    for _, item in ipairs(G.list("Items")) do
        if W.usable(item) and item:GetAttribute("BurnFuel") and not item:HasTag("CanBeGrinded") then other = true end
    end
    if on("autoFire") and W.fuelLow() and W.wantsFuel() and not other then wood = 0 end -- the fire goes first
    for _, item in ipairs(G.list("Items")) do
        if #list >= 24 then break end
        if W.usable(item) or (item:HasTag("Gem") or item:HasTag("GreenGem")) and W.solid(item) and not skipped(item) then
            local worth = item:GetAttribute("Scrappable")
            if item:HasTag("Gem") or item:HasTag("GreenGem") then
                table.insert(list, item)
            elseif worth and scrap > 0 then
                scrap -= worth
                table.insert(list, item)
            elseif item:HasTag("CanBeGrinded") and wood > 0 then
                wood -= 1
                table.insert(list, item)
            end
        end
    end
    return list
end
function W.toBench()
    local bench, list = G.bench(), W.forBench()
    if not bench or #list == 0 then return false end
    local upNext = P.next()
    say("Collecting for the bench", #list .. " things fly to the bench" .. (upNext and " for the " .. upNext .. "." or "."))
    local place, busy = G.pos(bench) + Vector3.new(0, 5, 0), 0
    for _, item in ipairs(list) do
        busy += 1
        task.spawn(function()
            pcall(W.pull, item, place, function() return G.ask("RequestScrapItem", bench, item) end)
            local from = os.clock()
            while W.lying(item) and os.clock() - from < 1.5 do task.wait(0.1) end
            if W.lying(item) then giveUp(item, 45) end
            busy -= 1
        end)
        while busy >= 8 do task.wait() end
    end
    while busy > 0 do task.wait() end
    return true
end
-- Things far away are only a name until the game loads their area. It does so when asked, the most useful area first.
local asking = 0
local function area(at) return ("area %.0f %.0f"):format(at.X / 64, at.Z / 64) end
UI:loop(0.5, function()
    local forFire = on("autoFire") and G.level() < TOP_FIRE
    if asking > 0 or not (forFire or on("autoCraft") and P.next()) then return end
    local far, home = {}, G.home()
    for _, item in ipairs(G.list("Items")) do
        local worth = math.max(forFire and item:GetAttribute("BurnFuel") or 0, (item:GetAttribute("Scrappable") or item:HasTag("CanBeGrinded")) and 1 or 0)
        if worth > 0 and not W.solid(item) then
            local at = G.pos(item)
            -- close to the camp it is not far away but lost
            if at and flat(at - home).Magnitude > 150 and not skipped(area(at)) then table.insert(far, { at = at, worth = worth, area = area(at) }) end
        end
    end
    table.sort(far, function(a, b) return a.worth > b.worth end)
    for _, thing in ipairs(far) do
        if asking >= 3 then break end
        if not skipped(thing.area) then
            giveUp(thing.area, 90) -- the whole neighbourhood comes with it
            asking += 1
            task.spawn(function() pcall(function() LocalPlayer:RequestStreamAroundAsync(thing.at, 4) end) end)
            task.delay(1.5, function() asking -= 1 end) -- sometimes the game never answers, so don't wait for it
        end
    end
end)
function W.fuel() -- the biggest things first
    local wood = on("autoCraft") and P.stillNeeded() or 0
    local list = {}
    for _, item in ipairs(G.list("Items")) do
        local worth = item:GetAttribute("BurnFuel")
        if worth and W.usable(item) and (item:GetAttribute("Wet") or 0) < 1 and not (item:HasTag("CanBeGrinded") and wood > 0 and not W.fuelLow()) then
            table.insert(list, { item = item, worth = worth })
        end
    end
    table.sort(list, function(x, y) return x.worth > y.worth end)
    return list
end
function W.putDown(item, fire, call)
    W.untouch(item)
    G.tell("RequestStartDraggingItem", item)
    task.wait(0.2)
    if W.lying(item) then pcall(function() item:PivotTo(CFrame.new(G.pos(fire) + Vector3.new(0, 4.5, 0))) end) end
    task.wait(0.3)
    if W.lying(item) then G.tell(call, fire, item) end
end
function W.burn() -- a few at a time, so it sees what the fire does with them
    local fire = G.fire()
    if not fire or not W.wantsFuel() then return false end
    local list = W.fuel()
    if #list == 0 then return false end
    say("Feeding the fire", G.level() < TOP_FIRE and "A bigger fire opens more of the map." or "It must not go out.")
    local level, before = G.level(), select(2, G.fire())
    local busy = 0
    for i = 1, math.min(4, #list) do
        local item = list[i].item
        busy += 1
        task.spawn(function()
            pcall(W.putDown, item, fire, "RequestBurnItem")
            busy -= 1
        end)
    end
    while busy > 0 do task.wait() end
    local from = os.clock()
    while select(2, G.fire()) <= before and G.level() == level and os.clock() - from < 1.5 do task.wait(0.05) end
    task.wait(0.15)
    for i = 1, math.min(4, #list) do
        local item = list[i].item
        G.tell("StopDraggingItem", item)
        giveUp(item, 45) -- burned, or refused
    end
    if G.level() > level then
        burnedFor = 0
        UI:notify("Campfire level " .. G.level(), "More of the map is open.", "success")
    elseif select(2, G.fire()) > before then
        burnedFor = 0
    else
        burnedFor += 1
        if burnedFor >= 3 then
            burnedFor, fireStuck = 0, os.clock() + 120
            UI:notify("The campfire takes no fuel", "Trying again in two minutes.", "warning", 8)
        end
    end
    return true
end
function W.cook()
    local fire, fuel = G.fire()
    if not on("autoEat") or not fire or fuel <= 0 or #W.food() >= 5 then return false end
    for _, item in ipairs(G.list("Items")) do
        if item:GetAttribute("Cookable") and W.usable(item) then
            say("Cooking", item.Name .. " goes on the fire.")
            W.putDown(item, fire, "RequestCookItem")
            task.wait(0.3)
            G.tell("StopDraggingItem", item)
            giveUp(item, 60)
            return true
        end
    end
    return false
end

-- === THE JOBS === each returns whether it had something to do
local J = {}
function J.heal()
    if not hurt(0.45) and not J.resting then return false end
    J.resting = hurt(0.75)
    if not J.resting then return false end
    say("Resting above the fire", "Your health is low. Nothing reaches you up there.")
    go(G.home() + HIGH)
    task.wait(1)
    return true
end
function J.bring() -- a kid that is still in the sack
    local sack, inside = G.sack()
    if not on("autoKids") then return false end
    for _, kid in ipairs(inside) do
        local id = kid:GetAttribute("KidId")
        if id then
            say("Bringing " .. (kid:GetAttribute("PingName") or "a kid") .. " home", "Every kid at the camp adds a day to every night.")
            go(G.home() + LOW)
            G.tell("RequestBagDropItem", sack, kid, #inside <= 1)
            local from = os.clock()
            while (kid.Parent == LocalPlayer:FindFirstChild("ItemBag") or kid:GetAttribute("Lost")) and os.clock() - from < 4 do task.wait(0.1) end
            if kid:GetAttribute("Lost") == false then
                P.home[id] = true
                UI:notify("Kid is home", (kid:GetAttribute("PingName") or "A kid") .. " adds a day to every night.", "success")
            end
            return true
        end
    end
    return false
end
function J.eat()
    local hunger = LocalPlayer:GetAttribute("Hunger")
    if not on("autoEat") or not hunger or hunger > 90 then return false end
    local food = W.food()[1]
    if not food then return false end
    say("Eating", ("Hunger is at %d of 200."):format(hunger))
    W.toMe(food.item, "RequestConsumeItem")
    return true
end

local function freeSpot() -- a place for a bed: on the ground, inside the camp, away from everything else
    local home, taken = G.home(), {}
    for _, path in ipairs({ "Structures", "Map.Campground" }) do
        for _, obj in ipairs(G.list(path)) do
            local at = G.pos(obj)
            if at and G.away(at) < 45 and G.away(at) > 5 then table.insert(taken, at) end
        end
    end
    for _, radius in ipairs({ 24, 29, 18 }) do
        for i = 0, 15 do
            local a = i * math.pi / 8
            local spot = G.ground(home + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius))
            local free = spot ~= nil and not skipped(radius .. "/" .. i)
            for _, at in ipairs(free and taken or {}) do
                if flat(at - spot).Magnitude < 10 then free = false end
            end
            if free then return spot, radius .. "/" .. i end
        end
    end
    return nil
end
local function put(tool, spot) -- places a blueprint. Returns the server's answer
    G.hold(tool)
    local name = tool:GetAttribute("StructureName")
    local assets = ReplicatedStorage:FindFirstChild("Assets")
    local models, from, model = assets and assets:FindFirstChild("StructureTemplates"), os.clock(), nil
    while models and not model and os.clock() - from < 3 do -- the game sends it once you hold the blueprint
        model = models:FindFirstChild(name)
        if not model then task.wait(0.1) end
    end
    local main = model and model:FindFirstChildWhichIsA("BasePart")
    pcall(function() main = model.PrimaryPart or main end)
    local up = model and model:GetAttribute("StructureHeightOffset") or main and main.Size.Y / 2 or 1
    return G.ask("RequestPlaceStructure", tool, { Valid = true, Position = spot, CFrame = CFrame.new(spot + Vector3.new(0, up, 0)) }, CFrame.new(), model and model:GetAttribute("PlaceAnywhere"))
end
function J.place()
    for _, tool in ipairs(G.tools()) do
        local name = tool:GetAttribute("StructureName")
        local ours = false
        for _, bed in ipairs(BEDS) do ours = ours or name ~= nil and name:find(bed, 1, true) ~= nil end -- skins put a word in front
        if ours and not skipped(tool) then
            local spot, key = freeSpot()
            if not spot then
                say("No room for the " .. name, "Place it yourself inside the camp.")
                giveUp(tool, 60)
                return false
            end
            say("Placing the " .. name, "Beds add a day to every night.")
            go(G.home() + LOW)
            if not G.yes(put(tool, spot)) then
                giveUp(key, 120)
                giveUp(tool, 3)
            end
            return true
        end
    end
    return false
end
function J.craft()
    if not on("autoCraft") then return false end
    if J.place() then return true end
    local name = P.next()
    if not name or skipped(name) then return false end
    local wood, scrap, gems = P.missing(name)
    if wood + scrap + gems > 0 then return false end
    say("Crafting the " .. name, name:find("Bed") and "One more day per night." or "Opens the next bed.")
    local answer = G.ask("CraftItem", name)
    local from = os.clock()
    while not P.made(name) and os.clock() - from < 1.5 do task.wait(0.1) end
    if G.yes(answer) or P.made(name) then
        P.crafted[name] = true
        UI:notify("Crafted", name, "success")
    else
        giveUp(name, 15)
    end
    return true
end

-- === FORTRESS === everything here was measured live: saplings may stand 1 stud apart, grow over one night into a tree with a
-- trunk of 2 studs (a cultist is 2 wide) and can be planted from afar. 20 farm plots fit on one spot. A torch makes the safe
-- zone 10 studs wider. Bear traps need their own spot each
local F = { layers = 2, extra = 4, torches = 5, plots = 20, rods = 2 }
local GAP, GATE = 3, 7 -- studs between two trees, and half the width of the gate
local BUILD = { { "farm", "Farm Plot" }, { "torches", "Torch" }, { "trapGate", "Bear Trap" }, { "rods", "Lightning Rod" } }
local planted = env._n99wall -- a new sapling can't be seen until the morning, so it is remembered, also when the hub starts again
if not planted or planted.job ~= game.JobId then planted = { job = game.JobId } end
env._n99wall = planted

function F.zone() -- studs from the fire to the edge of the safe zone
    local camp = G.at("Map.Campground")
    return (camp and camp:GetAttribute("OuterZoneSize") or 70) / 2
end
function F.radius() return math.max(42, math.floor(F.zone() + F.extra + 0.5)) end
function F.built(name)
    local list = {}
    for _, obj in ipairs(G.list("Structures")) do
        if obj:GetAttribute("CraftedFrom") == name then table.insert(list, obj) end
    end
    return list
end
function F.wants(name)
    if name == "Farm Plot" then return F.plots end
    if name == "Lightning Rod" then return F.rods end
    return name == "Torch" and F.torches or 8
end
function F.can(name) -- whether the bench is good enough
    local e, bench = P.entry(name), ReplicatedStorage:FindFirstChild("Crafting Table")
    return e ~= nil and (bench:GetAttribute("CraftingTableTier") or 1) >= (e:GetAttribute("Tier") or 1)
end
P.extra = function()
    local wood, scrap = 0, 0
    for _, b in ipairs(BUILD) do
        if on(b[1]) and F.can(b[2]) then
            local e, left = P.entry(b[2]), math.max(0, F.wants(b[2]) - #F.built(b[2]))
            wood += left * (e:GetAttribute("WoodPrice") or 0)
            scrap += left * (e:GetAttribute("ScrapPrice") or 0)
        end
    end
    return wood, scrap
end
local wallLook
function F.free(at) -- the ground when a tree can stand there. The server takes grass and paths, so only buildings, rocks and water are in the way
    local map = G.at("Map")
    local look = {}
    for _, name in ipairs({ "Ground", "Snow", "Landmarks", "Water" }) do table.insert(look, map and map:FindFirstChild(name)) end
    wallLook = wallLook or RaycastParams.new()
    wallLook.FilterType, wallLook.FilterDescendantsInstances = Enum.RaycastFilterType.Include, look
    local hit = workspace:Raycast(at + Vector3.new(0, 50, 0), Vector3.new(0, -120, 0), wallLook)
    if not hit or hit.Instance.Name == "Grass" then return hit and hit.Position end
    local water, up = map:FindFirstChild("Water"), hit.Position.Y - G.home().Y
    return up < 3 and up > -12 and not (water and hit.Instance:IsDescendantOf(water)) and hit.Position or nil
end
local function line(radius) -- a closed line around the camp that bends around whatever is in the way
    local home, points = G.home(), {}
    local n = math.ceil(2 * math.pi * radius / 1.5)
    local far = {}
    for i = 0, n - 1 do
        local a = i * 2 * math.pi / n
        local way = Vector3.new(math.cos(a), 0, math.sin(a))
        for out = 0, 36, 1.5 do
            if F.free(home + way * (radius + out)) then far[i] = out break end
        end
        far[i] = far[i] or 0 -- nothing but water or rock: leave it, it is a wall of its own or it stays open
        if i % 40 == 39 then task.wait() end
    end
    for i = 0, n - 1 do
        local a, b = i * 2 * math.pi / n, (i + 1) * 2 * math.pi / n
        local from, to = far[i], far[(i + 1) % n]
        local side = from <= to and a or b -- the step out or in goes along the side where nothing stands
        table.insert(points, Vector3.new(math.cos(a), 0, math.sin(a)) * (radius + from))
        if math.abs(from - to) > 1.5 then
            table.insert(points, Vector3.new(math.cos(side), 0, math.sin(side)) * (radius + (side == a and to or from)))
        end
    end
    return points
end
local spots, spotsFor, spotAt = {}, nil, {}
local function cell(at) return math.floor(at.X) .. "/" .. math.floor(at.Z) end
function F.spots() -- one place per tree, the inner layer first
    local radius = F.radius()
    local key = ("%d %d %s"):format(radius, F.layers, tostring(on("trapGate")))
    if key == spotsFor then return spots end
    local list, where = {}, {}
    for layer = 0, F.layers - 1 do
        local points = line(radius + layer * GAP)
        local left = layer % 2 * GAP / 2 -- every second layer stands in front of the gaps
        for i, p in ipairs(points) do
            local step = points[i % #points + 1] - p
            local long = step.Magnitude
            while left <= long and long > 0 do
                local at = p + step * (left / long)
                if not (on("trapGate") and at.X > 0 and math.abs(at.Z) < GATE) then
                    local spot = { key = ("%.0f/%.0f"):format(at.X * 2, at.Z * 2), at = at, layer = layer }
                    table.insert(list, spot)
                    for x = -1, 1 do for z = -1, 1 do
                        local c = cell(at + Vector3.new(x, 0, z))
                        where[c] = where[c] or {}
                        table.insert(where[c], spot)
                    end end
                end
                left += GAP
            end
            left -= long
        end
    end
    spots, spotsFor, spotAt = list, key, where
    return spots
end
local wallAt = {} -- where a tree stands, so it is only looked up once. Not a weak table: Roblox empties those while the trees still stand
UI:loop(30, function()
    for tree in pairs(wallAt) do if not tree.Parent then wallAt[tree] = nil end end
end)
local function wallSpots(tree)
    if not wallAt[tree] then wallAt[tree] = cell(flat((G.pos(tree) or Vector3.new(1e5, 0, 0)) - G.home())) end
    return spotAt[wallAt[tree]]
end
G.keep = function(tree) return on("fortress") and wallSpots(tree) ~= nil end
local lastMorning, sunrise = nil, os.clock()
local missing, standing, growing, blocked, holes, lookedAt = {}, 0, 0, 0, 0, -9
function F.look(now) -- which trees are missing. Not more than once in 4 seconds, it is a lot of trees
    if not now and os.clock() - lookedAt < 4 then return missing end
    lookedAt = os.clock()
    local all, taken = F.spots(), {}
    for _, tree in ipairs(G.list("Map.Foliage")) do
        local here = wallSpots(tree) -- remembered per tree, so ask this first
        if here and tree:GetAttribute("Resource") == "Tree" then
            for _, spot in ipairs(here) do taken[spot] = true end
        end
    end
    local list, up, soon, no, open = {}, 0, 0, 0, 0
    local morning = workspace:GetAttribute("RealDayCounter") or G.day()
    for _, spot in ipairs(all) do
        if taken[spot] then
            up += 1
        else
            if spot.layer == 0 then open += 1 end
            if (planted[spot.key] or -9) >= morning - 1 then
                soon += 1 -- planted late in the day it takes a second night
            elseif skipped(spot.key) then
                no += 1
            else
                table.insert(list, spot)
            end
        end
    end
    missing, standing, growing, blocked, holes = list, up, soon, no, open
    return missing
end
function F.waits() -- why the wall can't be planted yet, or nil
    if on("autoFire") and G.level() < TOP_FIRE then return "The safe zone still grows with the campfire. The wall comes at level 6." end
    if on("torches") and F.can("Torch") and #F.built("Torch") < F.torches then return "The torches come first, they make the safe zone bigger." end
    return nil
end
function F.saplings()
    local list = {}
    for _, item in ipairs(G.list("Items")) do
        if item:HasTag("Plantable") and not item:HasTag("Acorn") and W.usable(item) and (item.Name ~= "Giant Sapling" or F.radius() > 53) then table.insert(list, item) end
    end
    return list
end
function F.needsSaplings() return on("fortress") and os.clock() - sunrise > 6 and not F.waits() and #F.look() > 0 and #F.saplings() == 0 end
function F.needsWood()
    if not (on("farm") or on("torches") or on("trapGate")) then return false end
    local wood, lying = P.stillNeeded(on("autoCraft")), 0
    if wood <= 0 then return false end
    for _, item in ipairs(G.list("Items")) do if item:HasTag("CanBeGrinded") and W.usable(item) then lying += 1 end end
    return lying < wood
end

function F.place(name) -- where the next one goes, and what to remember when the server says no
    local built = F.built(name)
    if name == "Farm Plot" and built[1] then return G.ground(G.pos(built[1])), "plots" end -- all on the same spot
    if name == "Bear Trap" then
        for i = 0, 8 do
            local key = "trap" .. i .. "/" .. F.radius()
            local at = G.home() + Vector3.new(F.radius() + (i // 3 - 0.5) * 4.5, 0, (i % 3 - 1) * 4.5)
            local free = not skipped(key)
            for _, trap in ipairs(built) do if flat(G.pos(trap) - at).Magnitude < 3 then free = false end end
            if free then return G.ground(at), key end
        end
        return nil
    end
    local small = name ~= "Farm Plot"
    local room, near = small and 5 or 11, {}
    for _, path in ipairs({ "Structures", "Map.Campground", "Map.Foliage" }) do
        for _, obj in ipairs(G.list(path)) do
            local at = G.pos(obj)
            if at and G.away(at) > 3 and G.away(at) < 50 then table.insert(near, at) end
        end
    end
    for _, radius in ipairs(name == "Torch" and { 36, 31, 21 } or small and { 14, 18, 23 } or { 33, 28, 23 }) do
        for i = 0, 19 do
            local a, key = i * math.pi / 10 + 0.15, name .. radius .. "/" .. i
            local at = G.home() + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
            local free = not skipped(key)
            for _, other in ipairs(free and near or {}) do if flat(other - at).Magnitude < room then free = false break end end
            if free then return G.ground(at), key end
        end
    end
    return nil
end
function J.build() -- farm plots, torches and traps
    for _, b in ipairs(BUILD) do
        local flag, name = b[1], b[2]
        if on(flag) and F.can(name) and not skipped(name) then
            local have, want, e = #F.built(name), F.wants(name), P.entry(name)
            local tool
            for _, t in ipairs(G.tools()) do if tostring(t:GetAttribute("StructureName")):find(name, 1, true) and not skipped(t) then tool = t end end
            if tool and have < want then
                local spot, key = F.place(name)
                if not spot then
                    giveUp(name, 60)
                    return false
                end
                say(("Placing %s %d of %d"):format(name, have + 1, want), name == "Farm Plot" and "All of them on the same spot. Each grows 6 carrots every two nights." or name == "Torch" and "Each one makes the safe zone 10 studs wider." or name == "Lightning Rod" and "It catches the lightning, so it doesn't hurt you." or "They hold whoever comes through the gate.")
                go(name == "Bear Trap" and mayLeave() and G.home() + Vector3.new(F.radius() - 12, 25, 0) or G.home() + (G.night() and HIGH or LOW))
                if G.yes(put(tool, spot)) then
                    local from = os.clock()
                    while #F.built(name) <= have and os.clock() - from < 1.5 do task.wait(0.05) end
                else
                    giveUp(key, 120)
                end
                if name == "Bear Trap" then goHome() end
                return true
            elseif not tool and have < want then
                local upNext = on("autoCraft") and P.next()
                local wood, scrap = 0, 0 -- the beds go first
                if upNext and P.entry(upNext) then wood, scrap = P.entry(upNext):GetAttribute("WoodPrice") or 0, P.entry(upNext):GetAttribute("ScrapPrice") or 0 end
                if G.has("Wood") >= wood + (e:GetAttribute("WoodPrice") or 0) and G.has("Scrap") >= scrap + (e:GetAttribute("ScrapPrice") or 0) then
                    if not G.yes(G.ask("CraftItem", name)) then giveUp(name, 15) end
                    task.wait(0.3)
                    return true
                end
            end
        end
    end
    if on("trapGate") then
        for _, trap in ipairs(F.built("Bear Trap")) do
            if trap:GetAttribute("TrapSet") == false and not skipped(trap) then
                G.tell("RequestSetTrap", trap)
                giveUp(trap, 5)
            end
        end
    end
    return false
end
function J.wall()
    if not on("fortress") or F.waits() then return false end
    if lastMorning ~= workspace:GetAttribute("RealDayCounter") then lastMorning, sunrise = workspace:GetAttribute("RealDayCounter"), os.clock() end
    if os.clock() - sunrise < 5 then return false end -- the new trees come up a moment after the day starts
    local gaps, saplings = F.look(true), F.saplings()
    local n = math.min(#gaps, #saplings, 8)
    if n == 0 then return false end
    say("Planting the wall", ("%d of %d trees are planted. They come up in the morning, late ones a day later."):format(standing + growing, #F.spots()))
    local busy, morning = n, workspace:GetAttribute("RealDayCounter") or G.day()
    for i = 1, n do
        task.spawn(function()
            pcall(function()
                local gap, item = gaps[i], saplings[i]
                local spot = F.free(G.home() + gap.at)
                for _, try in ipairs(spot and {} or { 1, -1, 2, -2 }) do -- one step out or in is still close enough
                    spot = spot or F.free(G.home() + gap.at + gap.at.Unit * try)
                end
                if not spot then giveUp(gap.key, 120) return end -- a rock or water
                if G.yes(W.pull(item, spot + Vector3.new(0, 3, 0), function() return G.ask("RequestPlantItem", item, spot) end)) then
                    planted[gap.key] = morning
                else
                    giveUp(gap.key, 300)
                end
            end)
            busy -= 1
        end)
    end
    while busy > 0 do task.wait() end
    return true
end

function J.kids()
    if not on("autoKids") or not mayLeave() or hurt(0.6) then return false end
    local spots = G.at("Map.MissingKids")
    local sack, _, room = G.sack()
    if not spots or not sack or room <= 0 then return false end
    for _, k in ipairs(KIDS) do
        local id, name = k[1], k[2]
        local at, key = spots:GetAttribute(id), id .. "/" .. G.level() -- a bigger fire builds more of the map
        if at and not P.isHome(id) and not skipped(id) and not skipped(key) then
            say("Looking for " .. name, "Every kid at the camp adds a day to every night.")
            local still = function() return on("autoKids") and mayLeave() and not hurt(0.4) end
            go(at + Vector3.new(0, 25, 0))
            local from, cave, kid = os.clock(), nil, nil
            repeat -- it loads when you get there
                for _, place in ipairs(G.list("Map.Landmarks")) do
                    if place:GetAttribute("KidId") == id then cave = place end
                end
                kid = P.kid(id)
                task.wait(0.1)
            until cave and kid or os.clock() - from > 5 or not still()
            if not kid then
                giveUp(key, 900)
                say(name .. " is not there yet", "That part of the map appears when the campfire is bigger.")
                goHome()
                return true
            end
            local function take()
                go(G.pos(kid) + Vector3.new(0, 30, 0))
                return G.yes(G.ask("RequestBagStoreItem", sack, kid)) and J.bring()
            end
            local door = cave and cave:FindFirstChild("LockedDoor", true)
            if door and not door:GetAttribute("DoorOpen") then
                local gate = door:GetAttribute("DoorClosedCF")
                gate = gate and gate.Position or G.pos(door)
                local function findKey()
                    for _, item in ipairs(G.list("Items")) do
                        if item:HasTag("KeyModel") and item:GetAttribute("UnlocksDoor") == door:GetAttribute("LockNumber") then return item end
                    end
                    return nil
                end
                local item = findKey()
                if not item then
                    say("Getting the key for " .. name, "The animals at the door drop it.")
                    go(gate + Vector3.new(0, 24, 0))
                    task.wait(1)
                    clear(60, still)
                    from = os.clock()
                    while not findKey() and os.clock() - from < 2 do task.wait(0.1) end
                    item = findKey()
                end
                if item and still() then
                    say("Opening the door for " .. name, "It has the key.")
                    go(gate + Vector3.new(0, 24, 0))
                    W.pull(item, gate, function() return G.ask("KeyUsed", item, door) end)
                    task.wait(0.3)
                end
            end
            if still() and take() then return true end
            giveUp(id, 45)
            goHome()
            return true
        end
    end
    return false
end

local BETTER = { ["Item Bag"] = "Capacity", GenericAxe = "WeaponResourceDamage", GenericSword = "WeaponDamage" }
local ONE = { Firearm = "ProjectileDamage", Flashlight = "MaxBattery" } -- only with Pick Up Useful Stuff
local function best(item, name, value) -- of its kind, of what lies around
    for _, other in ipairs(G.list("Items")) do
        if other ~= item and other:GetAttribute(name) == item:GetAttribute(name) and other:GetAttribute("Interaction") == item:GetAttribute("Interaction")
            and (other:GetAttribute(value) or 0) > (item:GetAttribute(value) or 0) and G.mine(other) and not skipped(other) and W.solid(other) then return false end
    end
    return true
end
function J.gear() -- better things than yours. The game throws the old one away, so only when it really is better
    for _, item in ipairs(G.list("Items")) do
        if not skipped(item) and G.mine(item) and W.solid(item) then
            local tool, slot = item:GetAttribute("ToolName"), item:GetAttribute("ArmourSlot")
            local call, mine
            local value = BETTER[tool] or on("loot") and ONE[tool]
            if item:GetAttribute("Interaction") == "Tool" and value then
                call, mine = "RequestHotbarItem", 0
                for _, own in ipairs(G.tools()) do
                    if own:GetAttribute("ToolName") == tool then mine = math.max(mine, own:GetAttribute(value) or 0) end
                end
                local _, inside = G.sack()
                if (item:GetAttribute(value) or 0) <= mine or tool == "Item Bag" and #inside > 0 then call = nil end
            elseif item:GetAttribute("Interaction") == "Armour" and slot then
                call, mine = "RequestEquipArmour", 0
                local worn = LocalPlayer:FindFirstChild("Armour")
                for _, own in ipairs(worn and worn:GetChildren() or {}) do
                    if own:GetAttribute("ArmourSlot") == slot then mine = math.max(mine, own:GetAttribute("Armour") or 0) end
                end
                if (item:GetAttribute("Armour") or 0) <= mine then call = nil end
            end
            if call and (call == "RequestEquipArmour" and best(item, "ArmourSlot", "Armour") or call == "RequestHotbarItem" and best(item, "ToolName", value)) then
                say("Taking a " .. item.Name, "It is better than what you have.")
                W.toMe(item, call)
                return true
            end
        end
    end
    return false
end
local AMMO = { "RifleAmmo", "RevolverAmmo", "ShotgunAmmo", "AmmoType" }
local HEALS = 3
local function spare() -- the weaker of two swords or two guns. The game only replaces axes, sacks and flashlights itself
    for kind, value in pairs({ GenericSword = "WeaponDamage", Firearm = "ProjectileDamage" }) do
        local best, worst
        for _, tool in ipairs(G.tools()) do
            if tool:GetAttribute("ToolName") == kind and (tool:GetAttribute(value) or 0) > 0 and not tool:GetAttribute("NoDropping") and not skipped(tool) then
                if not best or tool:GetAttribute(value) > best:GetAttribute(value) then best, worst = tool, best or worst else worst = tool end
            end
        end
        if best and worst then return worst end
    end
    return nil
end
function J.loot() -- ammo goes to your ammo count and takes no slot, so all of it. Of the rest only what is of use
    if not on("loot") then return false end
    local n, open = 0, 0
    for _, item in ipairs(G.list("Items")) do
        if item:GetAttribute("Interaction") == "Item" and G.mine(item) and not skipped(item) and W.solid(item) then
            local ammo = false
            for _, name in ipairs(AMMO) do ammo = ammo or item:GetAttribute(name) ~= nil end
            if ammo then
                n += 1
                open += 1
                task.spawn(function()
                    pcall(W.toMe, item, "RequestConsumeItem")
                    open -= 1
                end)
                if n >= 6 then break end
            end
        end
    end
    if n > 0 then
        say("Picking up ammo", n == 1 and "One pack, without going there." or n .. " packs, without going there.")
        local from = os.clock()
        repeat task.wait(0.1) until open == 0 or os.clock() - from > 4
        return true
    end
    if J.gear() then return true end
    local extra = spare()
    if extra then
        say("Dropping the " .. extra.Name, "You have a better one.")
        local _, _, root = kit.parts()
        if root then G.tell("RequestDropItem", extra, root.CFrame * CFrame.new(0, 0, -4)) end
        giveUp(extra, 600)
        task.wait(0.5)
        return true
    end
    local heals = 0
    for _, tool in ipairs(G.tools()) do
        if tool:GetAttribute("ToolName") == "Consumable" and (tool:GetAttribute("RestoreHealth") or 0) > 0 then heals += 1 end
    end
    if heals >= HEALS then return false end
    local best
    for _, item in ipairs(G.list("Items")) do
        local heal = item:GetAttribute("ToolName") == "Consumable" and item:GetAttribute("RestoreHealth") or 0
        if heal > (best and best:GetAttribute("RestoreHealth") or 0) and G.mine(item) and not skipped(item) and W.solid(item) then best = item end
    end
    if not best then return false end
    say("Taking a " .. best.Name, ("You carry %d of %d healing things."):format(heals, HEALS))
    W.toMe(best, "RequestHotbarItem")
    return true
end
function J.diamonds() -- they lie loose, and only count once you take them
    for _, item in ipairs(G.list("Items")) do
        if (item:GetAttribute("Diamonds") or 0) > 0 and G.mine(item) and not skipped(item) then
            say("Taking Diamonds", "They lie on the ground.")
            local before = LocalPlayer:GetAttribute("Diamonds") or 0
            G.tell("RequestTakeDiamonds", item)
            task.wait(1)
            if (LocalPlayer:GetAttribute("Diamonds") or 0) <= before and item.Parent and mayLeave() then -- then from close by
                go(G.pos(item) + Vector3.new(0, 8, 0))
                task.wait(0.5)
                G.tell("RequestTakeDiamonds", item)
                task.wait(1)
                goHome()
            end
            giveUp(item, 60)
            return true
        end
    end
    return false
end
function J.chests()
    if not on("autoChests") then return false end
    if J.diamonds() then return true end
    if J.gear() then return true end
    local me, n = math.abs(LocalPlayer.UserId or 0) .. "Opened", 0
    for _, chest in ipairs(G.list("Items")) do
        local opens = chest:GetAttribute("Interaction") == "ItemChest" and not chest:GetAttribute("LocalOpened") and not chest:GetAttribute(me)
        if opens and not chest:GetAttribute("Locked") and not chest:GetAttribute("RandomBox") and not skipped(chest) then
            n += 1
            G.tell("RequestOpenItemChest", chest)
            giveUp(chest, 600) -- once is enough
            task.wait(0.1)
            if n >= 10 or not on("autoChests") then break end
        end
    end
    if n == 0 then return false end
    say("Opening chests", n == 1 and "One chest, without going there." or n .. " chests, without going there.")
    task.wait(1)
    return true
end

local planted = 0
function J.plant()
    if not on("autoPlant") or on("fortress") then return false end -- the fortress uses them
    for _, folder in ipairs({ G.tools(), G.list("Items") }) do
        for _, item in ipairs(folder) do
            if item:HasTag("Plantable") and not item:HasTag("Acorn") and G.mine(item) and not skipped(item) then
                local big = item.Name == "Giant Sapling" and 12 or 0 -- the game wants them away from the fire: 40, or 52 for the giant one
                planted += 1
                local ring, turn = 44 + big + planted // 24 % 3 * 9, planted % 24 * math.pi / 12
                local spot = G.ground(G.home() + Vector3.new(math.cos(turn) * ring, 0, math.sin(turn) * ring))
                if not spot then return true end
                say("Planting a " .. item.Name, "It grows into a new tree close to the camp.")
                local ask = function() return G.ask("RequestPlantItem", item, spot) end
                local answer
                if W.lying(item) then answer = W.pull(item, spot + Vector3.new(0, 3, 0), ask) else answer = ask() end
                if not G.yes(answer) then giveUp(item, 60) end
                return true
            end
        end
    end
    return false
end
function J.chop()
    local forWall, forWood = F.needsSaplings(), F.needsWood()
    local axe = (on("autoChop") or forWall or forWood) and mayLeave() and not hurt(0.6) and G.axe()
    if not axe then return false end
    if forWall and (axe:GetAttribute("AxeLevel") or axe:GetAttribute("ToolTier") or 1) < 3 then forWall = false end
    if on("route") and not forWall and not forWood then -- no need for more while there is enough lying around
        local wood, lying = P.stillNeeded(), 0
        for _, item in ipairs(G.list("Items")) do if item:HasTag("CanBeGrinded") then lying += 1 end end
        if lying > wood + 20 or wood <= 0 and not W.wantsFuel() then return false end
    end
    local trees = {}
    for _, tree in ipairs(G.list("Map.Foliage")) do
        local at = G.tree(tree, axe) and not skipped(tree) and (not forWall or tree:GetAttribute("SaplingDrop")) and G.pos(tree)
        if at then table.insert(trees, { at = at, hits = math.ceil(tree:GetAttribute("Health") / math.max(1, axe:GetAttribute("WeaponResourceDamage") or 1)) }) end
    end
    local best, most
    for i = 1, #trees, math.max(1, #trees // 40) do -- where one swing touches the most trees
        local t, together = trees[i], 0
        for _, other in ipairs(trees) do if (other.at - t.at).Magnitude <= reach - 10 then together += 1 / other.hits end end
        local score = math.min(together, 20) - G.away(t.at) / 1e5
        if not most or score > most then best, most = t, score end
    end
    if not best then return false end
    say("Chopping", forWall and "Big trees drop saplings for the wall." or "Every tree in reach at the same time.")
    go(best.at + Vector3.new(0, 20, 0))
    task.wait(0.5)
    chopping = true
    local since, before = os.clock(), nil
    while UI:isAlive() and (on("autoChop") or on("fortress") or forWood) and mayLeave() and not hurt(0.45) do
        local _, _, root = kit.parts()
        if not root then break end
        local left, health = {}, 0
        for _, tree in ipairs(G.list("Map.Foliage")) do
            if G.tree(tree, axe) and not skipped(tree) and (G.pos(tree) - root.Position).Magnitude <= reach then
                table.insert(left, tree)
                health += tree:GetAttribute("Health")
            end
        end
        if #left == 0 then break end
        if health ~= before then before, since = health, os.clock() end
        if os.clock() - since > 5 then -- our hits don't count on these
            for _, tree in ipairs(left) do giveUp(tree, 300) end
            break
        end
        task.wait(0.15)
    end
    chopping = false
    task.wait(0.6)
    goHome()
    return true
end
function J.hunt()
    if not on("hunt") or not mayLeave() or hurt(0.5) then return false end
    for _, npc in ipairs(G.list("Characters")) do
        local at = G.enemy(npc) and not skipped(npc) and G.pos(npc)
        if at then
            say("Hunting", npc.Name .. " is next.")
            go(at + Vector3.new(0, 24, 0))
            clear(20, function() return on("hunt") end)
            if npc.Parent and G.enemy(npc) then giveUp(npc, 30) end
            return true
        end
    end
    return false
end
-- === STRONGHOLD === not every map has one. It opens 20 minutes after the match starts, and 20 minutes after every raid.
-- Its Functional folder holds OpenTime (server clock), Level, the waves with their spawn zones, and the loot zones
local S = { raids = 0, sweeps = 0 }
function S.look()
    local h = Tags:GetTagged("Stronghold")[1]
    local f = h and h:FindFirstChild("Functional")
    if f then
        S.at, S.opens, S.level = G.pos(h), f:GetAttribute("OpenTime") or S.opens, f:GetAttribute("Level") or 1
        S.inside = f
    end
    return S.at ~= nil
end
function S.left() return S.opens and math.max(0, S.opens - workspace:GetServerTimeNow()) or nil end
-- === LOADING THE MAP === the game only sends what is close to you. So ask for all of it,
-- piece by piece: the ground every time the campfire opened more of it, and the caves, which lie far to the side
local M = { sweptAt = -99, level = 0, again = 0, places = 0 }
M.spots = {}
for x = -1500, 1500, 250 do
    for z = -1500, 1500, 250 do
        local away = math.sqrt(x * x + z * z)
        if away > 250 and away < 1650 then table.insert(M.spots, { at = Vector3.new(x, 5, z), away = away }) end
    end
end
table.sort(M.spots, function(a, b) return a.away < b.away end)
for x = 9500, 10750, 250 do
    for z = -375, 375, 250 do table.insert(M.spots, { at = Vector3.new(x, -620, z), away = 0 }) end
end
function M.wanted() return UI:isAlive() and kit.on.loadMap and (working() or kit.on.autoKill) end
function M.sweep()
    M.sweptAt = os.clock()
    local range = (workspace:GetAttribute("MapRange") or 1400) + 250
    for i, spot in ipairs(M.spots) do
        if spot.away <= range then
            -- no waiting for the answer, sometimes there is none
            task.spawn(function() pcall(function() LocalPlayer:RequestStreamAroundAsync(spot.at, 3) end) end)
        end
        if i % 6 == 0 then
            task.wait(0.25)
            if not M.wanted() then return end
        end
    end
    M.places = #G.list("Map.Landmarks")
    S.sweeps += 1
end
UI:loop(1, function()
    S.look()
    if not M.wanted() then return end
    local level = G.level()
    if level > M.level then -- the new places are built in the seconds after it
        M.level, M.again = level, 3
        task.wait(1)
        M.sweep()
    elseif M.again > 0 and os.clock() - M.sweptAt > 15 then
        M.again -= 1
        M.sweep()
    elseif os.clock() - M.sweptAt > 150 then
        M.sweep()
    end
end)
local function raiders(from) -- who is in the building
    local list = {}
    for _, npc in ipairs(G.list("Characters")) do
        local at = G.enemy(npc) and npc.Name:find("Cultist") and G.pos(npc)
        if at and flat(at - S.at).Magnitude < 130 then table.insert(list, { npc = npc, at = at, away = (at - from).Magnitude }) end
    end
    table.sort(list, function(a, b) return a.away < b.away end)
    return list
end
function S.trigger()
    for _, part in ipairs(S.inside and S.inside:GetDescendants() or {}) do
        if part.Name == "TriggerZone" and part:IsA("BasePart") then return part end
    end
    return nil
end
local DAYLIGHT = 85 -- seconds a raid wants before the night. The Deer comes with the dark, climbs onto the roof and takes 40 health a hit
function S.dark() return G.night() or (workspace:GetAttribute("SecondsLeft") or 999) < DAYLIGHT end
local function monster() -- the Deer and its friends: they can't be fought, only avoided
    for _, npc in ipairs(G.list("Characters")) do
        if npc:GetAttribute("IsMonster") and G.pos(npc) then
            local _, _, root = kit.parts()
            if root and (G.pos(npc) - root.Position).Magnitude < 130 then return G.pos(npc) end
        end
    end
    return nil
end
local function above(target) -- where to float. With the Deer around higher up and on the other side, still within reach of the hits
    local deer = monster()
    if not deer then return target + Vector3.new(0, 22, 0) end
    local off = flat(target - deer)
    off = off.Magnitude > 1 and off.Unit or Vector3.new(1, 0, 0)
    return target + off * 34 + Vector3.new(0, 42, 0)
end
function J.raid()
    if S.dark() then return false end
    if not on("raid") or not S.look() or S.left() ~= 0 or skipped("raid") or hurt(0.8) or not G.weapon() then return false end
    say("Raiding the Stronghold", "It is open. Three floors of cultists, then the Diamonds.")
    local before, opened, level = LocalPlayer:GetAttribute("Diamonds") or 0, S.opens, S.level
    go(S.at + Vector3.new(0, 90, 0))
    local from = os.clock()
    while not S.trigger() and os.clock() - from < 8 do task.wait(0.2) S.look() end -- it loads when you get there
    local quiet, seen, done = os.clock(), 0, false
    local killed = {}
    while UI:isAlive() and on("raid") and os.clock() - from < 360 do
        local _, _, root = kit.parts()
        if not root then fighting = false return true end
        if hurt(0.45) then break end
        S.look()
        local list = raiders(root.Position)
        if #list == 0 and seen > 0 and S.level > level then done = true break end -- it goes up the moment the last gate opens
        if #list > 0 then
            quiet = os.clock()
            for _, e in ipairs(list) do if not killed[e.npc] then killed[e.npc] = true seen += 1 end end
            say("Raiding the Stronghold", ("%d cultists seen, %d alive."):format(seen, #list))
            fighting = true
            float = CFrame.new(above(list[1].at))
        else
            fighting = false
            local start = S.trigger()
            if seen == 0 and start then -- walk through the first room, that wakes them
                go(start.Position + Vector3.new(0, -2, -6))
                go(start.Position + Vector3.new(0, -2, 0))
                go(start.Position + Vector3.new(0, -2, 6))
            end
            if os.clock() - quiet > 25 then break end
        end
        task.wait(0.15)
    end
    fighting = false
    if done then -- the chest and the Diamonds appear when the last gate opens
        from = os.clock()
        while UI:isAlive() and os.clock() - from < 25 and (LocalPlayer:GetAttribute("Diamonds") or 0) < before + 5 do
            say("Taking the loot", "The Diamonds lie on the top floor.")
            if not J.diamonds() then
                go(S.at + Vector3.new(0, 90, 0))
                for _, chest in ipairs(G.list("Items")) do
                    local at = chest:GetAttribute("Interaction") == "ItemChest" and G.pos(chest)
                    if at and flat(at - S.at).Magnitude < 130 then G.tell("RequestOpenItemChest", chest) end
                end
                task.wait(1)
            end
        end
    end
    local got = (LocalPlayer:GetAttribute("Diamonds") or 0) - before
    if got > 0 then
        S.raids += 1
        UI:notify("Stronghold raided", got .. " Diamonds.", "success", 10)
    end
    UI:log(("Stronghold: %d cultists, %d Diamonds"):format(seen, got), got > 0 and "success" or "warning")
    giveUp("raid", done and 150 or seen == 0 and 120 or 40) -- the clock for the next one starts a while after a win
    goHome()
    return true
end
function J.fire() return on("autoFire") and W.burn() end
function J.bench() return (on("autoCraft") or on("farm") or on("torches") or on("trapGate") or on("rods")) and W.toBench() end
J.cook = W.cook

local STEPS = { "heal", "bring", "eat", "raid", "craft", "chests", "loot", "bench", "fire", "kids", "cook", "build", "wall", "plant", "chop", "hunt" }
local ATHOME = { eat = true, craft = true, chests = true, bench = true, fire = true, cook = true, build = true, wall = true, plant = true }
UI:loop(0.1, function()
    if not working() then
        chopping, fighting = false, false
        land()
        return
    end
    if not kit.parts() then
        say("Waiting", "You are dead. It goes on when you are back.")
        task.wait(0.5)
        return
    end
    if G.night() and not nightOut or on("route") and not atHome() then goHome() end
    local from = os.clock()
    for _, name in ipairs(STEPS) do
        if os.clock() - from > 0.002 then -- all checks in one frame would be a hitch
            task.wait()
            if not (UI:isAlive() and working() and kit.parts()) then return end
            from = os.clock()
        end
        if ATHOME[name] and on("route") and not atHome() then goHome() end
        local ok, did = pcall(J[name])
        if not ok then
            chopping, fighting = false, false
            UI:log(name .. ": " .. tostring(did), "danger")
            task.wait(1)
        elseif did then
            return
        end
        if not UI:isAlive() then return end
    end
    if not on("route") then
        say("Waiting", "There is nothing to do for the switches that are on.")
        if not G.night() then land() end
    else
        local upNext = P.next()
        local gems = upNext and select(3, P.missing(upNext)) or 0
        if G.night() then
            say("Waiting for the morning", ("The night ends in %d seconds. Tomorrow adds %d days."):format(G.left(), P.perNight()))
        elseif gems > 0 then
            say("Waiting at the camp", ("The %s needs %d more Cultist Gems. Cultists drop them when they attack."):format(upNext, gems))
        else
            say("Waiting at the camp", "Everything useful is done for now.")
        end
        if not G.night() then land() end
    end
    task.wait(0.4)
end)

-- === DAY 100 ===
local groupRun = tabRoute:addGroup("Run It All", true)
kit.toggle(groupRun, "Run It All", "Goes for day 100 by itself: fire, wood, beds, kids, food. You float while it works.", "route", false, function(is)
    if is then UI:notify("Run It All", "Other players see you float and things fly to the camp. That can get you reported.", "warning", 8) end
end)
local labelDoing = groupRun:addLabel("Doing: " .. doing)
local labelWhy = groupRun:addLabel("Why: " .. why)
local stats = groupRun:addStatGrid({
    { id = "day", label = "Day", value = "-" }, { id = "per", label = "Days per Night", value = "-" }, { id = "eta", label = "Day 100 In", value = "-" },
    { id = "fire", label = "Campfire", value = "-" }, { id = "kids", label = "Kids Home", value = "-" }, { id = "beds", label = "Beds", value = "-" },
}, 3)
kit.toggle(groupRun, "Load the Whole Map", "The game only loads what is close to you. This asks for the rest too, so chests, oil, kids and the Stronghold are found without going there.", "loadMap", true)
local mapInfo = groupRun:addLabel("Map: -")
local groupPlan = tabRoute:addGroup("How It Plays", true)
groupPlan:addToggle("Work at Night", "Also leaves the camp at night. Faster, but when you die alone the run is over.", false, function(v) nightOut = v end, "nightOut")
local groupSteps = tabRoute:addGroup("The Route", true)
groupSteps:addLabel("Every bed and every kid adds a day to every night, up to 9.")
local stepLabels = {}
for _, name in ipairs(ORDER) do stepLabels[name] = groupSteps:addLabel(name) end
for _, k in ipairs(KIDS) do stepLabels[k[1]] = groupSteps:addLabel(k[2]) end

-- === FIGHT ===
local groupFight = tabFight:addGroup("Enemies", true)
local killRow = kit.toggle(groupFight, "Auto Hit", "Hits every enemy near you as often as your weapon allows. The weapon decides the damage.", "autoKill", false)
UI:foldUnder(killRow, groupFight:addSlider("Reach", "In studs. The game's own swing is about 7. The server took 64 and refused 100.", 6, 64, reach, function(v) reach = v end, { flag = "reach" }))
kit.toggle(groupFight, "Hunt", "Also floats above the enemies, one group after the other.", "hunt", false)
local fightInfo = groupFight:addLabel("Weapon: -")

-- === CAMP ===
local groupWork = tabCamp:addGroup("Work", true)
kit.toggle(groupWork, "Rescue Kids", "Gets the lost kids, with their key if needed, and brings them home.", "autoKids", false)
kit.toggle(groupWork, "Chop Trees", "Floats above the trees and hits all of them in reach with your best axe.", "autoChop", false)
kit.toggle(groupWork, "Plant Saplings", "Plants every sapling around the camp. Only big trees drop them, for a Strong Axe or better.", "autoPlant", false)
kit.toggle(groupWork, "Feed the Fire", "Pulls fuel from the whole map onto the campfire. A bigger fire opens more of the map.", "autoFire", false)
kit.toggle(groupWork, "Beds and Benches", "Pulls wood and scrap from the whole map to the bench, then crafts and places all four beds.", "autoCraft", false)
local groupLife = tabCamp:addGroup("Staying Alive", true)
kit.toggle(groupLife, "Eat and Cook", "Eats when you get hungry and cooks meat.", "autoEat", false)
kit.toggle(groupLife, "Open Chests", "Opens every chest without going there and takes better axes, swords, sacks and armour. The game throws your old one away.", "autoChests", false)
kit.toggle(groupLife, "Pick Up Useful Stuff", "Takes all ammo on the map, it needs no slot. Of the rest only the best sword, one gun, one flashlight and 3 bandages or medkits. Drops the weaker sword or gun.", "loot", false)
kit.toggle(groupLife, "Dodge Lightning", "Lightning shows where it hits 5 seconds before. This lifts you out of the way for a moment and puts you back.", "dodge", true)
local rodRow = kit.toggle(groupLife, "Lightning Rods", "Makes lightning rods and places them at the camp. They catch the lightning and make it harmless. Needs Crafting Bench 3 and 8 scrap each.", "rods", false)
UI:foldUnder(rodRow, groupLife:addSlider("Rods", "One more helps when the camp is big.", 1, 5, F.rods, function(v) F.rods = v end, { flag = "rodCount" }))
local boltInfo = groupLife:addLabel("Lightning: none so far")
tabCamp:addGroup("Go To", true):addButton("Campfire", "Takes you home.", "Go", function()
    kit.moveTo(CFrame.new(G.home() + LOW))
end, "accent")

-- === FORTRESS ===
local groupWall = tabFort:addGroup("Tree Wall", true)
local wallRow = kit.toggle(groupWall, "Tree Wall", "Chops big trees for saplings and plants them side by side around the safe zone. The wall bends around buildings and water. They grow over one or two nights. You get out by flying, or through the Trap Gate.", "fortress", false)
UI:foldUnder(wallRow, groupWall:addSlider("Layers", "Every layer stands in front of the gaps of the last one.", 1, 5, F.layers, function(v) F.layers = v end, { flag = "wallLayers" }))
UI:foldUnder(wallRow, groupWall:addSlider("Distance", "In studs, from the edge of the safe zone to the wall.", 0, 30, F.extra, function(v) F.extra = v end, { flag = "wallExtra" }))
local wallInfo = groupWall:addLabel("Wall: -")
local torchRow = kit.toggle(groupWall, "Torches", "Makes torches and places them. Each one makes the safe zone 10 studs wider, and the wall follows. Needs Crafting Bench 3.", "torches", false)
UI:foldUnder(torchRow, groupWall:addSlider("How Many", "The game allows 10. More torches, bigger fortress, more trees.", 1, 10, F.torches, function(v) F.torches = v end, { flag = "torchCount" }))
kit.toggle(groupWall, "Trap Gate", "Leaves one opening in the wall and fills it with 8 bear traps that set themselves again. Auto Hit does the rest when you stand there. Needs Crafting Bench 2.", "trapGate", false)
local groupFarm = tabFort:addGroup("Carrot Farm", true)
local farmRow = kit.toggle(groupFarm, "Carrot Farm", "Places farm plots inside each other on one spot. Each grows 6 carrots every two nights. Needs Crafting Bench 2 and 10 wood per plot.", "farm", false)
UI:foldUnder(farmRow, groupFarm:addSlider("Plots", "The game allows 20.", 1, 20, F.plots, function(v) F.plots = v end, { flag = "plotCount" }))
local farmInfo = groupFarm:addLabel("Plots: -")
UI:loop(1, function()
    local all = #F.spots()
    if on("fortress") then
        F.look()
        wallInfo.Text = (("Wall: %d of %d trees, %d growing, %d studs from the fire%s"):format(standing, all, growing, F.radius(), holes == 0 and ". The ring is closed" or blocked > 0 and (". Nothing grows on " .. blocked .. " spots") or ""))
    else
        wallInfo.Text = (("Wall: %d trees, %d studs from the fire"):format(all, F.radius()))
    end
    mapInfo.Text = M.places > 0 and ("Map: %d places loaded"):format(#G.list("Map.Landmarks")) or "Map: not loaded yet"
    if strikes.all > 0 then boltInfo.Text = ("Lightning: %d strikes, %d caught by rods, %d dodged"):format(strikes.all, strikes.rods, dodged) end
    farmInfo.Text = (("Plots: %d of %d"):format(#F.built("Farm Plot"), F.plots))
end)

-- === DIAMONDS === measured: 1967 chests in 51 new matches held none, day 50 gives 2 and day 99 gives 3, a raid 5
do
    local FILE = "yoki_99nights_run.txt" -- tells the hub in the next match to go on. Only counts for three minutes
    local MATCHES = 40 -- then it stops looking
    local state = { matches = 0, got = 0, from = os.time() }
    local function save(running)
        pcall(function() env.writefile(FILE, running and ("%d %d %d %d"):format(os.time(), state.matches, state.got, state.from) or "off") end)
    end
    pcall(function()
        local at, matches, got, from = env.readfile(FILE):match("^(%d+) (%d+) (%d+) (%d+)$")
        if at and os.time() - tonumber(at) < 180 then
            state = { matches = tonumber(matches), got = tonumber(got), from = tonumber(from), again = true }
        end
        env.writefile(FILE, "off")
    end)
    local groupRunD = tabDiamonds:addGroup("Diamond Run", true)
    kit.toggle(groupRunD, "Diamond Run", "Starts new matches until one has a Stronghold. Needs Load the Whole Map. Then it plays Run It All there and raids the Stronghold every time it opens. Only when you are alone, and never on a run past day 1.", "diamondRun", false, function(is)
        if not is then save(false) state.again = false end
    end)
    local runInfo = groupRunD:addLabel("Diamonds: -")
    local groupRaid = tabDiamonds:addGroup("Stronghold", true)
    kit.toggle(groupRaid, "Raid When It Opens", "Flies to the Stronghold when it opens, hits all three floors of cultists from out of their reach and takes the Diamonds. Only by day, because at night the Deer comes along. Works together with Run It All.", "raid", false)
    local raidInfo = groupRaid:addLabel("Stronghold: -")
    groupRaid:addLabel("The Stronghold opens 20 minutes after a match starts, then every 20 minutes. Not every map has one.")

    local start = LocalPlayer:GetAttribute("Diamonds")
    local born, bigSince, leaving = os.clock(), nil, false
    local function leave() -- lose this match and start the next one, like the game's own Play Again
        leaving = true
        state.matches += 1
        save(true)
        local queue = env.queue_on_teleport or env.queueonteleport or queue_on_teleport
        if queue then pcall(queue, 'loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/yoki/main/hub.lua", true))()') end
        local _, hum = kit.parts()
        if hum then hum.Health = 0 end
        local from = os.clock()
        while not workspace:GetAttribute("GameLost") and os.clock() - from < 30 do task.wait(0.1) end
        for _ = 1, 15 do
            if not UI:isAlive() then return end
            G.tell("AcceptPlayAgain")
            task.wait(2)
        end
        leaving = false
    end
    UI:loop(1, function()
        start = start or LocalPlayer:GetAttribute("Diamonds")
        local got = state.got + (LocalPlayer:GetAttribute("Diamonds") or 0) - (start or 0)
        local left = S.left()
        raidInfo.Text = not S.at and (S.sweeps > 0 and "Stronghold: none found on this map" or "Stronghold: not seen yet, it takes campfire level 4")
            or left == 0 and (skipped("raid") and S.raids > 0 and "Stronghold: raided, the next clock starts soon" or S.dark() and "Stronghold: open, the raid waits for the morning because of the Deer" or "Stronghold: open now") or ("Stronghold: level %d, opens in %d:%02d"):format(S.level, left // 60, left % 60)
        runInfo.Text = ("Diamonds: %d now, %d won, %d raids, %d other matches tried"):format(LocalPlayer:GetAttribute("Diamonds") or 0, got, S.raids, state.matches)
        if not kit.on.diamondRun or leaving then return end
        if G.level() >= 6 then bigSince = bigSince or os.clock() end
        if S.look() then return end
        local searched = S.sweeps >= 2 and bigSince and os.clock() - bigSince > 40 or os.clock() - born > 170
        if not searched then return end
        if #Players:GetPlayers() > 1 or G.day() > 1 then
            UI:notify("No Stronghold on this map", G.day() > 1 and "Your run is past day 1, so it stays. Lose it yourself to look on." or "Others are here, so it stays.", "warning", 12)
            kit.on.diamondRun = false
            UI:setFlag("diamondRun", false)
            UI:setFlag("route", true)
            return
        end
        if state.matches >= MATCHES then
            UI:setFlag("diamondRun", false)
            return UI:notify("No Stronghold found", "It tried " .. MATCHES .. " matches and stops here.", "warning", 12)
        end
        UI:notify("No Stronghold on this map", "Starting a new match.", "info")
        state.got = got
        leave()
    end)
    if state.again then task.delay(1, function() if UI:isAlive() then UI:setFlag("diamondRun", true) end end) end
end

-- === FIND THINGS ===
local groupSee = tabSee:addGroup("Through Walls", true)
do
    local RED, GREEN, GOLD = Color3.fromRGB(255, 105, 97), Color3.fromRGB(120, 220, 140), Color3.fromRGB(255, 200, 90)
    local function marker(title, desc, flag, folder, look)
        local marks = kit.markers()
        kit.toggle(groupSee, title, desc, flag, false, function(is) if not is then marks.clear() end end)
        kit.auto(flag, 0.4, function()
            local _, _, root = kit.parts()
            local seen, list = {}, {}
            for _, obj in ipairs(G.list(folder)) do
                local text, color, health = look(obj)
                local part = text and (obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart", true))
                if part then
                    local away = root and (part.Position - root.Position).Magnitude or 0
                    table.insert(list, { obj = obj, part = part, text = text, color = color, health = health, away = away })
                end
            end
            table.sort(list, function(a, b) return a.away < b.away end)
            for i = 1, math.min(#list, 40) do
                local l = list[i]
                seen[l.obj] = true
                marks.set(l.obj, l.part, ("%s\n%d studs"):format(l.text, l.away), l.color, l.health)
            end
            marks.keep(seen)
        end)
    end
    marker("Show Lost Kids", "Kids that still need you.", "showKids", "Characters", function(npc)
        return npc:GetAttribute("KidId") and npc:GetAttribute("Lost") and (npc:GetAttribute("PingName") or npc.Name) or nil, GREEN
    end)
    marker("Show Enemies", "The closest 40, with their health.", "showEnemies", "Characters", function(npc)
        if not G.enemy(npc) then return nil end
        local health, max = G.health(npc)
        return npc.Name, RED, health / math.max(1, max)
    end)
    local me = math.abs(LocalPlayer.UserId or 0) .. "Opened"
    marker("Show Chests", "Chests you have not opened.", "showChests", "Items", function(item)
        if item:GetAttribute("Interaction") ~= "ItemChest" or item:GetAttribute("LocalOpened") or item:GetAttribute(me) then return nil end
        return item:GetAttribute("ChestName") or item.Name, GOLD
    end)
end
kit.players(groupSee)

-- === MOVEMENT AND TOOLS ===
-- === PERFORMANCE === measured live on day 94: the picture costs 4.4 ms of 11.6 per frame, animations of far creatures 2.0,
-- all of the game's own scripts that run every frame 0.2. So the scripts stay as they are
do
    local fast, look, quality, still = false, kit.override(), kit.override(), {}
    local off = {} -- the effects this switched off
    local EFFECTS = { "ParticleEmitter", "Trail", "Beam", "Smoke", "Sparkles", "PostEffect" }
    local function calm(obj)
        for _, class in ipairs(EFFECTS) do
            if obj:IsA(class) then
                if obj.Enabled then off[obj], obj.Enabled = true, false end
                return
            end
        end
    end
    local function wake(track)
        local speed = still[track]
        still[track] = nil
        pcall(function() if track.Speed == 0 then track:AdjustSpeed(speed) end end)
    end
    local function stop()
        look.restore()
        for obj in pairs(off) do pcall(function() obj.Enabled = true end) end
        table.clear(off)
        quality.restore()
        for track in pairs(still) do wake(track) end
    end
    local groupFast = tabTools:addGroup("Performance", true)
    kit.toggle(groupFast, "Ultra Performance", "Lowest picture quality, no shadows, blur or particles, and far creatures stand still in the picture. The game plays the same.", "ultra", false, function(is)
        fast = is
        if not is then return stop() end
        pcall(function() quality.set(settings().Rendering, "QualityLevel", Enum.QualityLevel.Level01) end)
        look.set(Lighting, "GlobalShadows", false)
        for _, root in ipairs({ Lighting, workspace }) do
            for i, obj in ipairs(root:GetDescendants()) do
                if i % 3000 == 0 then
                    task.wait()
                    if not (fast and UI:isAlive()) then return end
                end
                calm(obj)
            end
        end
    end)
    for _, root in ipairs({ Lighting, workspace }) do
        UI:track(root.DescendantAdded:Connect(function(obj) if fast then calm(obj) end end))
    end
    UI:loop(1, function() -- creatures more than 150 studs from the camera don't need to move their legs
        local camera = workspace.CurrentCamera
        if not fast or not camera then return end
        for track in pairs(still) do
            if not track.IsPlaying then still[track] = nil end
        end
        for i, npc in ipairs(G.list("Characters")) do
            if i % 60 == 0 then
                task.wait()
                if not fast then return end
            end
            local animator = npc ~= LocalPlayer.Character and not Players:GetPlayerFromCharacter(npc) and npc:FindFirstChildWhichIsA("Animator", true)
            local at = animator and G.pos(npc)
            if at then
                local far = (at - camera.CFrame.Position).Magnitude > 150
                for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                    if far and not still[track] and track.Speed ~= 0 then
                        still[track] = track.Speed
                        track:AdjustSpeed(0)
                    elseif not far and still[track] then
                        wake(track)
                    end
                end
            end
        end
    end)
    UI:onUnload(function() fast = false stop() end)
    UI:loop(30, function()
        for obj in pairs(off) do if not obj.Parent then off[obj] = nil end end
    end)
end

local groupMove = tabMove:addGroup("Movement", true)
kit.walkSpeed(groupMove, { normal = 16, max = 60, default = 29, desc = "The game's own sprint is 29." })
kit.fly(groupMove, { max = 150, default = 50 })
kit.noclip(groupMove)
kit.tools(tabTools:addGroup("Tools", true))

-- === NUMBERS ===
local function clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds >= 3600 then return ("%d h %02d min"):format(seconds // 3600, seconds % 3600 // 60) end
    return seconds >= 60 and ("%d min"):format(math.ceil(seconds / 60)) or seconds .. " s"
end
local lastDay = G.day()
UI:loop(0.5, function()
    local day = G.day()
    if day > lastDay then
        P.counted = day - lastDay
        UI:log(("Day %d, %d more than yesterday"):format(day, day - lastDay), "success")
    end
    lastDay = day
    local kids, beds = P.count()
    local _, fuel, full = G.fire()
    stats.setMany({
        day = ("%d · %s %s"):format(G.day(), G.night() and "night" or "day", clock(G.left())),
        per = tostring(P.perNight()), eta = G.day() >= 100 and "Done" or "About " .. clock(P.timeLeft()),
        fire = ("Level %d · %d%%"):format(G.level(), fuel / full * 100), kids = kids .. " of 4", beds = beds .. " of 4",
    })
    labelDoing.Text, labelWhy.Text = "Doing: " .. doing, "Why: " .. why
    for _, name in ipairs(ORDER) do
        local text = name .. ": done"
        if not P.made(name) then
            local wood, scrap, gems = P.missing(name)
            local parts = {}
            for _, p in ipairs({ { wood, "wood" }, { scrap, "scrap" }, { gems, "Cultist Gems" } }) do
                if p[1] > 0 then table.insert(parts, p[1] .. " " .. p[2]) end
            end
            text = name .. ": " .. (#parts > 0 and "needs " .. table.concat(parts, ", ") or "ready to craft")
        end
        stepLabels[name].Text = text
    end
    for _, k in ipairs(KIDS) do stepLabels[k[1]].Text = k[2] .. ": " .. (P.isHome(k[1]) and "home" or "still lost") end
    local weapon = G.weapon()
    fightInfo.Text = weapon and ("Weapon: %s, %d damage per hit"):format(weapon.Name, weapon:GetAttribute("WeaponDamage") or 0) or "Weapon: none"
end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
