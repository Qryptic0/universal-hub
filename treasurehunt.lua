-- Treasure Hunt Simulator hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and tried on a live account (2026-12-23):
--   Sand blocks have health. Every hit gives as much sand as the health it takes away, so weak blocks near the
--     surface waste most of a hit. Health grows with depth and differs per mine.
--   A hit = your shovel + your pet + a bonus that stays (9,230 on the account it was tried on).
--   The server takes hits up to 50 studs away, also through sand, as fast as the shovel's own speed. You must hold it.
--     With the Quick Dig pass no shovel is slower than once per second.
--   Sand is worth what the hut pays where you SELL it, not where you dug it. You have to stand on the sell pad.
--   Shops and crates work from anywhere. A hut takes your sand once every 2 seconds.
--   Rebirth: costs (rebirths ^ 1.5 + 1) * 500,000 coins and gives +0.5x sand and chest value and 50 rubies.
--     It takes your coins, sand, backpacks, shovels AND pets (the game's own text leaves the pets out).
--   Breaking a block shows the ones around it. One in twenty is a chest, and deeper means better chests.
--     Buried chests can't be seen from here: a block only exists for us once it is uncovered. So the hub digs for them.
--     Breaking one also uncovers the block two below it, so always hitting the lowest one is the fastest way down.
--     There is no floor, but Roblox removes your character 50,000 studs down.
--   The game only loads sand near you (512 studs), but the list of dug out places is always complete.
--   Every 30 minutes the mines collapse and fill up again.
-- Left alone on purpose: AdminAction, trading, and everything that costs Robux.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.14/library.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Treasure Hunt",
    subtitle     = "Digs, sells and rebirths for you",
    version      = "v1.19",
    glyph        = "T",
    theme        = "obsidian",
    configFolder = "TreasureHuntSimulator",
    toggleKey    = Enum.KeyCode.RightShift,
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabFarm = UI:addTab("Farm", catMain, { icon = "coin" })
local tabSpend = UI:addTab("Rebirth and Shop", catMain, { icon = "chart" })
local tabCrates = UI:addTab("Crates", catMain, { icon = "box" })
local tabStats = UI:addTab("Stats", catMain, { icon = "list" })
local tabChests = UI:addTab("See Chests", catWorld, { icon = "eye" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
local Events = ReplicatedStorage:FindFirstChild("Events")
local Sand = workspace:FindFirstChild("SandBlocks")
local Gone = workspace:FindFirstChild("DestroyedLocations")
local Islands = ReplicatedStorage:FindFirstChild("Islands")
local Shovels, Pets = ReplicatedStorage:FindFirstChild("Shovels"), ReplicatedStorage:FindFirstChild("Pets")
local ready = Events and Sand and Gone and Islands and Shovels and Pets and Events:FindFirstChild("GetStats") and true or false
if not ready then
    UI:notify("The game changed", "This hub can't find the game's mines or requests any more, so the farm won't work.", "danger", 15)
end

local on = {} -- which switches are on
local function toggle(group, title, desc, flag, default, changed)
    on[flag] = default or false
    return group:addToggle(title, desc, default or false, function(v)
        on[flag] = v
        if changed then changed(v) end
    end, flag)
end
local function value(obj, name)
    local v = obj and obj:FindFirstChild(name)
    return v and v.Value
end
local function short(n)
    n = tonumber(n) or 0
    for _, s in ipairs({ { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
        if math.abs(n) >= s[1] then return ("%.2f%s"):format(n / s[1], s[2]) end
    end
    return tostring(math.floor(n))
end
local function clock(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 3600 then return ("%dh %dm"):format(sec // 3600, sec % 3600 // 60) end
    return ("%d:%02d"):format(sec // 60, sec % 60)
end
local function parts()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root) or hum.Health <= 0 then return nil end
    return char, hum, root
end

-- Hide From Players puts your character into solid sand for the moment the server is told where you are.
-- While it stands there, at = that spot and real = where you really are
local away = { at = nil, real = nil, root = nil }
local function isAway(root) return away.at ~= nil and away.root == root and (root.Position - away.at).Magnitude < 0.05 end
local function realPos(root) return isAway(root) and away.real.Position or root.Position end

-- Your numbers. The server sends 45 values in a fixed order; these are the ones the game's own menus read.
local me = nil
local earned, gems = 0, 0 -- since the hub opened
local asked, answered = 0, 0
local function set(list) -- names as keys, whichever way the server sends them
    local out = {}
    for k, v in pairs(type(list) == "table" and list or {}) do out[type(k) == "number" and v or k] = true end
    return out
end
local function poll()
    if not ready then return false end
    asked += 1
    local mine, at = asked, os.clock()
    local s = table.pack(pcall(function() return Events.GetStats:InvokeServer() end))
    if not s[1] or type(s[2]) ~= "number" or type(s[8]) ~= "number" or mine < answered then return false end
    answered = mine
    table.remove(s, 1)
    local now = {
        rebirths = s[1], sand = tonumber(s[2]) or 0, bag = s[3], shovel = s[4], pet = s[5], coins = s[7], rubies = tonumber(s[15]) or 0,
        owned = set(s[38]), passes = set(s[39]), islands = set(s[42]), totalSand = tonumber(s[9]) or 0, raw = s, at = at,
    }
    if me then
        earned += math.max(0, now.coins - me.coins)
        gems += math.max(0, now.rubies - me.rubies)
    end
    me = now
    return true
end
UI:loop(0.6, function() poll() end) -- not poll itself: a loop stops for good when it gets false back

local function has(pass) return me and me.passes[pass] or false end
local function worth() return (1 + 0.5 * me.rebirths) * (has("VIP") and 2 or 1) end -- what your rebirths and VIP multiply by
local function rebirthCost() return math.floor((me.rebirths ^ 1.5 + 1) * 500000) end
local function storage()
    if has("Infinite Inventory") or me.bag == "Infinite" then return math.huge end
    local bags = ReplicatedStorage:FindFirstChild("Backpacks")
    return value(bags and bags:FindFirstChild(me.bag), "Storage") or 10
end

-- Mines
local MINES = {}
for _, island in ipairs(Islands and Islands:GetChildren() or {}) do
    local start, sell = island:FindFirstChild("StartPos"), value(island, "SellCF")
    if start and sell then
        table.insert(MINES, {
            name = island.Name, folder = island, start = start.Position, sell = sell.Position + Vector3.new(0, 4, 0),
            shop = value(island, "UpgradeCF"), pay = value(island, "CoinsPerSand") or 0, hard = value(island, "SandHealthMulti") or 1,
        })
    end
end
table.sort(MINES, function(a, b) return a.hard < b.hard end)
local function unlocked(mine)
    if not me then return false end
    if me.islands[mine.name] then return true end
    local needs = mine.folder:FindFirstChild("Requirements")
    for _, need in ipairs(needs and needs:GetChildren() or {}) do
        local fine = false
        if need.Name == "TotalSand" then fine = me.totalSand >= need.Value
        elseif need.Name == "Rebirths" then fine = me.rebirths >= need.Value
        elseif need.Name == "Gamepass" then fine = has(need.Value) end
        if not fine then return false end
    end
    return true
end
local function bestHut()
    local best
    for _, m in ipairs(MINES) do if unlocked(m) and (not best or m.pay > best.pay) then best = m end end
    return best
end
local function sandPrice() -- coins for one sand at your best hut
    local hut = bestHut()
    return hut and hut.pay * worth() or 1
end
local function mineAt(pos)
    for _, m in ipairs(MINES) do
        if math.abs(pos.X - m.start.X) <= 31 and math.abs(pos.Z - m.start.Z) <= 31 then return m end
    end
end

-- Which places are known: a block is there, or it was dug out. The game names both after their position.
local known, gone, chests = {}, {}, {}
local sent = {} -- the blocks the farm has hit. Not a weak table: Roblox drops objects from those while they still exist
local around = {} -- block -> names of the places that breaking it uncovers
local chestsOpened = 0
local function placeOf(name) -- "12, -8.5, 30" back to a position
    local x, y, z = name:match("^(.-), (.-), (.-)$")
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    return x and y and z and Vector3.new(x, y, z) or true
end
local function addBlock(b)
    known[b.Name] = true
    if b:FindFirstChild("Reward") then chests[b] = true end
end
local collapsed = 0
if ready then
    for _, b in ipairs(Sand:GetChildren()) do addBlock(b) end
    for _, v in ipairs(Gone:GetChildren()) do known[v.Name], gone[v.Name] = true, placeOf(v.Name) end
    UI:track(Sand.ChildAdded:Connect(function(b)
        known[b.Name] = true
        task.defer(function() if b.Parent == Sand then addBlock(b) end end)
    end))
    UI:track(Sand.ChildRemoved:Connect(function(b)
        if chests[b] and sent[b] then chestsOpened += 1 end
        chests[b], sent[b], around[b] = nil, nil, nil
        if not gone[b.Name] then known[b.Name] = nil end
    end))
    UI:track(Gone.ChildAdded:Connect(function(v) known[v.Name], gone[v.Name] = true, placeOf(v.Name) end))
    UI:track(Gone.ChildRemoved:Connect(function(v)
        gone[v.Name] = nil
        if not Sand:FindFirstChild(v.Name) then known[v.Name] = nil end
    end))
    local left = workspace:FindFirstChild("Settings") and workspace.Settings:FindFirstChild("TimeUntilCollapse")
    if left then
        local last = left.Value
        UI:track(left.Changed:Connect(function()
            if left.Value > last + 5 then collapsed += 1 end
            last = left.Value
        end))
    end
end

-- === HITS ===
local SKIP = { ["Black Hole"] = true, Scythe = true, ["Lightning Bolt"] = true, Teleporter = true, ["Dark Pegasus"] = true } -- cost Robux
local TOOLS, PETS = {}, {}
for _, f in ipairs(Shovels and Shovels:GetChildren() or {}) do
    local tool = f:FindFirstChildOfClass("Tool")
    local c = tool and tool:FindFirstChild("Configurations")
    local price = value(f, "Price")
    if c and price and not SKIP[f.Name] and value(c, "ToolType") ~= "Bomb" then
        TOOLS[f.Name] = { name = f.Name, price = price, dig = value(c, "BlockDamage") or 1, speed = value(c, "AttackLength") or 2,
            auto = value(c, "ToolType") == "AutoDig", island = value(f, "Island"), kind = "shovel" }
    end
end
for _, f in ipairs(Pets and Pets:GetChildren() or {}) do
    local price = value(f, "Price")
    if price and not SKIP[f.Name] then
        PETS[f.Name] = { name = f.Name, price = price, dig = value(f, "DigPowerBoost") or 0, island = value(f, "Island"), kind = "pet" }
    end
end

local bonus = 0 -- the part of your dig power that neither shovel nor pet explains, learned from the first hits
local function petPower() return me and value(Pets:FindFirstChild(me.pet or ""), "DigPowerBoost") or 0 end
local function pause(speed) return has("Quick Dig") and math.min(speed, 1) or speed end -- seconds between two hits
local function held() -- the shovel in your hand, equips it when it is in the backpack
    local char, hum = parts()
    if not char then return nil end
    local tool = char:FindFirstChildOfClass("Tool")
    if tool and tool:FindFirstChild("RemoteClick") then return tool end
    local bag = LocalPlayer:FindFirstChildOfClass("Backpack") or LocalPlayer:FindFirstChild("Backpack")
    local first
    for _, t in ipairs(bag and bag:GetChildren() or {}) do
        if t:IsA("Tool") and t:FindFirstChild("RemoteClick") then
            if me and t.Name == me.shovel then first = t break end
            first = first or t
        end
    end
    if first then hum:EquipTool(first) end
    return nil
end
local function config(tool, name) return value(tool:FindFirstChild("Configurations"), name) end

-- Damage that is on its way: the server answers a moment later, and a second hit on a finished block is a wasted one
local power = 1 -- what one hit takes right now
local seenBonus, bonusKnown
local function left(b)
    local health = b:FindFirstChild("Health")
    if not health then return 0 end
    local h, s = health.Value, sent[b]
    if s then
        if h < s.seen then
            local drop = s.seen - h
            local extra = drop - s.base
            if extra >= 0 and extra == seenBonus then bonus, bonusKnown = extra, true end -- twice the same: that is it
            if s.count == 1 then seenBonus = extra end
            s.count, s.seen = math.max(0, s.count - math.max(1, math.floor(drop / power + 0.5))), h
        end
        if os.clock() - s.time > 1.2 then s.count = 0 end
        return h - s.count * power, h
    end
    return h, h
end

local spot, settle = nil, 0 -- where the farm keeps you, and when the server knows you are there
UI:track(RunService.Heartbeat:Connect(function()
    if not spot then return end
    local _, _, root = parts()
    if not root then return end
    root.CFrame = CFrame.new(spot.X, spot.Y, spot.Z)
    root.AssemblyLinearVelocity = Vector3.zero
end))
local function goTo(pos)
    local _, _, root = parts()
    if not root then return end
    if (realPos(root) - pos).Magnitude > 20 then settle = os.clock() + 0.3 end
    spot = pos
end

local SIDES = { Vector3.new(0, 6, 0), Vector3.new(6, 0, 0), Vector3.new(-6, 0, 0), Vector3.new(0, 0, 6), Vector3.new(0, 0, -6), Vector3.new(0, -6, 0), Vector3.new(0, -12, 0) }
local function neighbors(b)
    local list = around[b]
    if not list then
        list = {}
        for i, side in ipairs(SIDES) do list[i] = tostring(b.Position + side) end
        around[b] = list
    end
    return list
end
local function openCell(b) -- a dug out place next to it, so you don't stand in the sand
    for i, name in ipairs(neighbors(b)) do
        if gone[name] then return b.Position + SIDES[i] end
    end
    return b.Position + SIDES[1]
end
local function surface(mine) return mine.start + Vector3.new(0, 6.5, 0) end
local function visit(pos) -- go somewhere that may not be loaded yet
    goTo(pos)
    task.spawn(pcall, function() LocalPlayer:RequestStreamAroundAsync(pos, 2) end)
end
local function diggable(b) return b.Parent == Sand and b:FindFirstChild("Health") and not b:FindFirstChild("Rock") end

local REACH = 47 -- the server says 50

-- Where others see you while Hide From Players is on: a place with sand or rock on all six sides
local AROUND_YOU = {}
for x = -4, 4 do for y = -4, 4 do for z = -4, 4 do
    local v = Vector3.new(x, y, z) * 6
    if v.Magnitude <= 27 then table.insert(AROUND_YOU, v) end
end end end
table.sort(AROUND_YOU, function(a, b) return a.Magnitude < b.Magnitude end)
local function closed(pos)
    if pos.Y > -8 or gone[tostring(pos)] then return false end
    for i = 1, 6 do if gone[tostring(pos + SIDES[i])] then return false end end
    return true
end
local hideAt, hideFrom, hideTime = nil, nil, 0
local function hidingPlace(pos) -- nil when everything around you is dug out
    local mine = pos.Y < 12 and mineAt(pos)
    if not mine then return Vector3.new(pos.X, math.min(-12, pos.Y - 14), pos.Z) end -- under the ground, close enough to sell
    if hideFrom == pos and os.clock() - hideTime < 0.03 then return hideAt end -- asked for every block, so not worked out each time
    hideTime = os.clock()
    if hideAt and (hideFrom - pos).Magnitude < 3 and closed(hideAt) then
        hideFrom = pos
        return hideAt
    end
    local function snap(n, zero) return zero + math.floor((n - zero) / 6 + 0.5) * 6 end
    local cell = Vector3.new(snap(pos.X, mine.start.X - 27), math.min(3.5, snap(pos.Y, 3.5)), snap(pos.Z, mine.start.Z - 27))
    hideAt, hideFrom = nil, pos
    for _, v in ipairs(AROUND_YOU) do
        if closed(cell + v) then hideAt = cell + v break end
    end
    return hideAt
end
local reports = {} -- what the server was told lately
local function comeBack()
    local root, at = away.root, away.at
    if not at then return end
    if root.Parent and isAway(root) then -- else something moved you meanwhile, and that counts
        root.CFrame = away.real
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = away.speed, away.spin
    end
    away.at, away.real, away.root = nil, nil, nil
end
local function goAway()
    if away.at or not on.hide or not UI:isAlive() then return end
    local _, hum, root = parts()
    if not root or root.Anchored or hum.SeatPart then return end
    local place = hidingPlace(root.Position)
    table.insert(reports, { os.clock(), place or root.Position })
    while os.clock() - reports[1][1] > 0.25 do table.remove(reports, 1) end
    if not place then return end
    away.real, away.speed, away.spin, away.root = root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity, root
    root.CFrame = CFrame.new(place.X, place.Y, place.Z)
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    away.at = place
end
-- After everything else in a frame, and back before the next picture is drawn: you notice nothing yourself
UI:track(RunService.Heartbeat:Connect(function() if on.hide then task.defer(goAway) end end))
RunService:BindToRenderStep("TreasureHuntHide", 0, comeBack)
UI:track(RunService.Stepped:Connect(comeBack)) -- no pictures are drawn while the window is minimized
UI:onUnload(function()
    RunService:UnbindFromRenderStep("TreasureHuntHide")
    comeBack()
end)
local function inReach(pos) -- from where you are and from where the server sees you
    if (pos - spot).Magnitude > REACH then return false end
    local place = on.hide and hidingPlace(spot)
    return not place or (pos - place).Magnitude <= REACH
end
local function serverSees(pos) -- close enough to every place it was told in the last moment
    if not on.hide then return true end
    for _, rep in ipairs(reports) do
        if os.clock() - rep[1] < 0.25 and (pos - rep[2]).Magnitude > 49 then return false end
    end
    return true
end

local filter = OverlapParams.new()
filter.FilterType = Enum.RaycastFilterType.Include
filter.FilterDescendantsInstances = { Sand }
filter.MaxParts = 600
local function near()
    local list = {}
    for _, b in ipairs(workspace:GetPartBoundsInRadius(spot, REACH, filter)) do
        if diggable(b) and inReach(b.Position) then table.insert(list, b) end
    end
    return list
end

-- === FARM TAB ===
local start = tabFarm:addGroup("Start", true)
start:addButtonRow("Whole Farm", "Digs, sells and buys shovels. Rebirth has its own switch in the next tab.", {
    { text = "All On", style = "accent", callback = function()
        for _, flag in ipairs({ "dig", "sell", "shovels" }) do UI:setFlag(flag, true) end
        UI:notify("Farm is running", "It moves you around by itself. All Off puts you back.", "success", 6)
    end },
    { text = "All Off", callback = function()
        for _, flag in ipairs({ "dig", "depth", "autoChest", "bestRubies", "sell", "shovels", "pets", "rebirth" }) do UI:setFlag(flag, false) end
    end },
})
local now = tabFarm:addGroup("Right Now", true)
local numbers = now:addStatGrid({
    { id = "doing", label = "Now", value = "Off" },
    { id = "coins", label = "Coins", value = "-" },
    { id = "sand", label = "Sand you carry", value = "-" },
    { id = "income", label = "Coins per minute", value = "-" },
    { id = "rubies", label = "Rubies per minute", value = "-" },
    { id = "collapse", label = "Mine collapses in", value = "-" },
}, 3)

local digging = tabFarm:addGroup("Dig and Sell", true)
UI:foldUnder(toggle(digging, "Auto Dig", "Digs the sand that fills your backpack fastest, at the bottom of the mine.", "dig"),
    toggle(digging, "Dig Deeper", "Makes its own way down, because deep sand gives more per hit.", "deeper", true),
    toggle(digging, "Chests First", "Takes chests in reach before sand. With Auto Rebirth on, only the quick ones.", "chestsFirst", true))
local AUTO = "Best for you"
local names, chosenMine = { AUTO }, AUTO
for _, m in ipairs(MINES) do table.insert(names, m.name) end
digging:addDropdown("Mine", "Where to dig. It always sells at the hut that pays you most.", names, 1, function(v) chosenMine = v end, "mine")
local sellEvery = 30
UI:foldUnder(toggle(digging, "Auto Sell", "Goes to the sell hut and straight back. Also works while you dig by hand.", "sell"),
    digging:addSlider("Sell Every", "Sooner when your backpack is full or a rebirth is ready.", 5, 300, sellEvery, function(v) sellEvery = v end,
        { step = 5, suffix = " s", flag = "sellEvery" }))

local deepest, depthMine = 0, AUTO
local plunge = tabFarm:addGroup("Depth Digger", true)
toggle(plunge, "Dig Straight Down", "As deep as possible, as fast as possible. Goes before the other farms, and no selling or rebirths.", "depth")
plunge:addDropdown("Depth Mine", "Best for you is the one where you get deepest before the collapse.", names, 1, function(v) depthMine = v end, "depthMine")
local depthInfo = plunge:addStatGrid({
    { id = "depth", label = "Your depth", value = "-" }, { id = "speed", label = "Studs per second", value = "-" }, { id = "deepest", label = "Deepest so far", value = "-" },
}, 3)

local hunt = tabFarm:addGroup("Chests and Rubies", true)
toggle(hunt, "Best Rubies", "Dives to where the rich chests are and stays there. Picks the mine and depth itself.", "bestRubies")
UI:foldUnder(toggle(hunt, "Auto Chest", "Goes to every chest in the area below. Best Rubies goes before this.", "autoChest"),
    toggle(hunt, "Dig for Hidden Chests", "Digs out the sand in the area to find buried chests. The game hides them until then.", "findMore", true))
local longest = 60
hunt:addSlider("Longest Chest", "Skips chests that take longer than this to open.", 2, 180, longest, function(v) longest = v end,
    { step = 1, suffix = " s", flag = "longest" })

local EVERYWHERE, AROUND, NO_LIMIT = "Everywhere", "Around a spot", 15000
local zone = { kind = EVERYWHERE, center = nil, size = 60, from = 0, to = NO_LIMIT }
local area = tabFarm:addGroup("Chest Area", true)
local areaNames = { EVERYWHERE, AROUND }
for _, m in ipairs(MINES) do table.insert(areaNames, m.name) end
area:addDropdown("Area", "Auto Chest stays inside it.", areaNames, 1, function(v) zone.kind = v end, "chestArea")
area:addButton("Spot", "For Around a spot. Without it, the spot is where you stood when you turned Auto Chest on.", "Set Here", function()
    local _, _, root = parts()
    if not root then return end
    zone.center = realPos(root)
    UI:setFlag("chestArea", AROUND)
    UI:notify("Spot set", ("Auto Chest stays within %d studs of here."):format(zone.size), "success", 5)
end)
area:addSlider("Spot Size", "How far from the spot it may go.", 10, 300, zone.size, function(v) zone.size = v end, { step = 5, suffix = " studs", flag = "chestSize" })
area:addSlider("From Depth", "Deeper has better chests, but stronger sand.", 0, NO_LIMIT, zone.from, function(v) zone.from = v end, { step = 50, suffix = " studs", flag = "chestFrom" })
area:addSlider("To Depth", "All the way right is no limit.", 0, NO_LIMIT, zone.to, function(v) zone.to = v end, { step = 50, suffix = " studs", flag = "chestTo" })
local areaInfo = area:addStatGrid({ { id = "depth", label = "Your depth", value = "-" }, { id = "chests", label = "Uncovered chests in it", value = "-" } }, 2)

-- === REBIRTH AND SHOP TAB ===
local again = tabSpend:addGroup("Rebirth", true)
again:addBanner("A rebirth takes your coins, sand, backpacks, shovels and pets. You keep rubies, skins, hats and mines.", "warning")
toggle(again, "Auto Rebirth", "As fast as possible, again and again. Also turns on Auto Dig, Auto Sell and Auto Buy Shovels.", "rebirth", false, function(v)
    if not v then return end
    UI:notify("Auto Rebirth is on", "It takes all your coins, shovels and pets as soon as you can pay.", "warning", 8)
    if not (on.autoChest or on.bestRubies or on.depth) then
        for _, flag in ipairs({ "dig", "sell", "shovels" }) do if not on[flag] then UI:setFlag(flag, true) end end
    end
end)
local bar = again:addProgressBar("Next Rebirth", "Your coins and the sand you carry.", 0)
local counts = again:addStatGrid({
    { id = "rebirths", label = "Rebirths", value = "-" },
    { id = "worth", label = "Sand and chest value", value = "-" },
    { id = "done", label = "Done by this hub", value = "0" },
    { id = "each", label = "Seconds each", value = "-" },
}, 2)
local shop = tabSpend:addGroup("Shop", true)
toggle(shop, "Auto Buy Shovels", "The best one you can pay for with coins. Never the Robux ones.", "shovels")
toggle(shop, "Auto Buy Pets", "Pets add dig power. A rebirth takes them, so then it only buys what pays off.", "pets")
local gear = shop:addStatGrid({
    { id = "shovel", label = "Shovel", value = "-" }, { id = "pet", label = "Pet", value = "-" }, { id = "power", label = "Sand per hit", value = "-" },
}, 3)

-- === THE FARM ===
local failed, lastSell, carrying, soldOut = {}, os.clock(), false, 0
local rebirthsDone = 0
local doing = "Off"
local home, homeCollapse -- where you were when the farm took over
local function busy() return on.dig or on.autoChest or on.bestRubies or on.depth end
local function rebirthing() return on.rebirth and not on.depth end -- it would take the shovel on the way down
local function waitFor(sec, check) -- asks the server again until it is so
    local t = os.clock()
    repeat
        task.wait(0.1)
        if not UI:isAlive() then return false end
        poll()
        if me and check() then return true end
    until os.clock() - t > sec
    return false
end

local function comeBack(from, collapse) -- after a trip that was not part of digging: where you stood before
    if busy() then return end
    if collapse == collapsed then goTo(from) task.wait(0.25) end
    if not busy() then spot = nil end
end

local function sell()
    local hut = bestHut()
    local _, _, root = parts()
    if not (hut and root) then return false end
    doing = "Selling"
    local from, collapse = realPos(root), collapsed
    goTo(hut.sell)
    task.wait(0.25)
    local t, done = os.clock(), false
    repeat
        Events.AreaSell:FireServer()
        task.wait(0.1)
        poll()
        done = me.sand <= 0
    until done or os.clock() - t > 4 or not UI:isAlive()
    lastSell, carrying = os.clock(), false
    if not done and UI:isAlive() then
        soldOut = os.clock() + 20
        UI:notify("Could not sell", "The hut did not take your sand. Trying again in 20 seconds.", "warning", 6)
    end
    if not home then comeBack(from, collapse) end
    return done
end

local function speedOf(t, pet) -- sand per second with this shovel, when the blocks are strong enough
    return (t.dig + pet + bonus) / pause(t.speed) * (t.auto and 0.95 or 1)
end
local function offers()
    local list = {}
    local current = TOOLS[me.shovel]
    if not current then return list, nil end
    local pet = petPower()
    local function add(item, rate)
        if me.owned[item.name] or (failed[item.name] or 0) > os.clock() then return end
        if item.island then
            local mine
            for _, m in ipairs(MINES) do if m.name == item.island.Name then mine = m end end
            if not (mine and unlocked(mine)) then return end
        end
        table.insert(list, { item = item, rate = rate })
    end
    if on.shovels then for _, t in pairs(TOOLS) do add(t, speedOf(t, pet)) end end
    if on.pets then for _, p in pairs(PETS) do add(p, speedOf(current, p.dig)) end end
    return list, speedOf(current, pet)
end
local function plan() -- what to buy next, if anything
    local list, rate = offers()
    if not rate then return nil end
    local price = sandPrice()
    local rich = me.coins + (on.sell and me.sand * price or 0)
    local best, score
    if rebirthing() then -- only what brings the next rebirth closer: everything you buy is gone after it
        local need = rebirthCost()
        score = math.max(0, need - rich) / (price * rate)
        for _, o in ipairs(list) do
            local cost = o.item.price
            local t = math.max(0, cost - rich) / (price * rate) + 1.8 + math.max(0, need - math.max(0, rich - cost)) / (price * o.rate)
            if t < score - 0.3 then best, score = o.item, t end
        end
        return best, rich
    end
    score = rate
    for _, o in ipairs(list) do
        local cost = o.item.price
        local pays = cost <= me.coins or (cost <= rich and o.rate > rate * 1.3) -- a much better one is worth selling for first
        if pays and o.rate > score and (o.rate > rate * 1.03 or cost < me.coins / 4) then best, score = o.item, o.rate end
    end
    return best, rich
end
local function buy(item)
    doing = "Buying " .. item.name
    local _, _, root = parts()
    local from, collapse = realPos(root), collapsed
    if item.island then
        for _, m in ipairs(MINES) do
            if m.name == item.island.Name then goTo(m.sell) task.wait(0.4) end
        end
    end
    Events.Checkout:FireServer(item.name)
    if waitFor(3, function() return me.owned[item.name] end) then
        UI:log("Bought " .. item.name .. " for " .. short(item.price), "success")
    elseif UI:isAlive() then
        failed[item.name] = os.clock() + 300
        UI:log(item.name .. " could not be bought, trying again in 5 minutes", "warning")
    end
    if item.island and not home then comeBack(from, collapse) end
end
local function useBest() -- something better that you own already
    local current, pet = TOOLS[me.shovel], petPower()
    local best, rate = nil, current and speedOf(current, pet) or 0
    for name, t in pairs(TOOLS) do
        if me.owned[name] and speedOf(t, pet) > rate * 1.001 then best, rate = name, speedOf(t, pet) end
    end
    if best and (failed["use " .. best] or 0) < os.clock() then
        failed["use " .. best] = os.clock() + 30
        Events.EquipShovel:FireServer(best)
        waitFor(2, function() return me.shovel == best end)
    end
end

-- A rebirth takes all your coins, so crates for coins are bought right before one: that is when you have the most
function zone.spendFirst() -- true when it bought something, so the rebirth has to wait for new coins
    if zone.order then return zone.orderStep() end
    local buy = zone.buyFirst
    zone.buyFirst = nil
    return buy ~= nil and buy() == true
end
local function rebirth()
    local before, cost = me.rebirths, rebirthCost()
    if me.coins < cost or (failed.rebirth or 0) > os.clock() then return false end
    if zone.spendFirst() then return false end
    doing = "Rebirth"
    Events.Rebirth:FireServer()
    if waitFor(4, function() return me.rebirths > before end) then
        rebirthsDone += 1
        UI:log("Rebirth " .. me.rebirths .. ": sand and chests are worth " .. (1 + 0.5 * me.rebirths) .. "x", "success")
        return true
    end
    failed.rebirth = os.clock() + 15
    return false
end

-- Digging
local nextHit = 0
local function hit(tool, b)
    local speed = pause(config(tool, "AttackLength") or 1)
    local t = os.clock()
    nextHit = (t - nextHit < speed and nextHit or t) + speed
    local s = sent[b]
    local health = b:FindFirstChild("Health")
    if not s then s = { count = 0, seen = health.Value } sent[b] = s end
    s.count, s.time, s.base = s.count + 1, t, (config(tool, "BlockDamage") or 1) + petPower()
    s.total, s.since = (s.total or 0) + 1, s.since or { t, health.Value }
    tool.RemoteClick:FireServer(b)
end
local ignore = {} -- chests that don't take hits
local function chestTime(b) -- seconds to open it, nil to leave it alone
    if (ignore[b] or 0) > os.clock() then return nil end
    local rest, h = left(b)
    local s = sent[b]
    if s and s.since and os.clock() - s.since[1] > 4 then -- four seconds of hits
        if s.since[2] == h and s.total >= 3 then ignore[b] = os.clock() + 60 return nil end
        s.since, s.total = nil, 0
    end
    local tool = TOOLS[me.shovel]
    local sec = math.ceil(math.max(rest, 0) / power) * pause(tool and tool.speed or 1)
    local limit = longest
    if rebirthing() and not (on.autoChest or on.bestRubies) then limit = math.min(limit, 3) end
    return sec <= limit and sec or nil, rest
end

local lastLook = 0
local function lowest(mine) -- the deepest block of a mine that is worth digging
    if os.clock() - lastLook < 0.6 then return nil end -- looks at every block, so not too often
    lastLook = os.clock()
    local best
    for _, b in ipairs(Sand:GetChildren()) do
        local p = b.Position
        if (not best or p.Y < best.Position.Y) and math.abs(p.X - mine.start.X) <= 28 and math.abs(p.Z - mine.start.Z) <= 28 and diggable(b)
            and not chests[b] then best = b end
    end
    return best
end
local function digMine()
    if chosenMine ~= AUTO then
        for _, m in ipairs(MINES) do if m.name == chosenMine and unlocked(m) then return m end end
    end
    local best
    for _, m in ipairs(MINES) do if unlocked(m) then best = m end end -- sorted: the strongest sand comes last
    return best
end

local shaft, emptySince = nil, nil
zone.skip = {} -- hole -> the collapse in which nothing loaded there
function zone.deepStart(mine) -- the deepest hole anybody dug: deep sand is strong, so every hit counts in full
    local hole
    for name, p in pairs(gone) do
        if p ~= true and p.Y > -29900 and zone.skip[name] ~= collapsed and (not hole or p.Y < hole.Y) and mineAt(p) == mine then hole = p end
    end
    if not hole or (spot and mineAt(spot) == mine and spot.Y < hole.Y + 100) then return false end
    zone.skip[tostring(hole)] = collapsed -- once is enough
    visit(hole)
    task.wait(0.4)
    return true
end
local function startAt(mine, b)
    shaft = { x = b.Position.X, z = b.Position.Z, y = b.Position.Y, mine = mine, collapse = collapsed, pos = b.Position + SIDES[1] }
    emptySince = nil
    goTo(b.Position + SIDES[1])
end
local function digSand()
    local mine = digMine()
    if not mine then return end
    if shaft and shaft.mine == mine and shaft.collapse == collapsed and spot and mineAt(spot) ~= mine then
        return goTo(shaft.pos) -- back from the sell hut
    end
    if not shaft or shaft.mine ~= mine or shaft.collapse ~= collapsed or not spot then
        shaft = nil
        if on.deeper and zone.deepStart(mine) then return end
        local b = lowest(mine)
        if b then startAt(mine, b) elseif not spot or mineAt(spot) ~= mine then visit(surface(mine)) end
        return
    end
    doing = "Digging in " .. mine.name
    local best, score, top
    for _, b in ipairs(near()) do
        local rest = left(b)
        if rest > 0 then
            local p, isChest = b.Position, chests[b]
            local column = math.abs(p.X - shaft.x) < 1 and math.abs(p.Z - shaft.z) < 1 and p.Y <= shaft.y + 1
            local s = math.min(rest, power) / power
            if isChest then
                local sec = chestTime(b)
                -- the hit that opens a chest gives no sand, but a quick one in the way down is worth it
                s = sec and (on.chestsFirst and 5 - sec * 0.01 or column and (on.deeper and sec <= 3 and 1.45 or 0.3)) or nil
                if column and not sec then shaft = nil return end -- too strong to dig through: another way down
            end
            if s then
                if column then
                    if not top or p.Y > top then top = p.Y end
                    if on.deeper and b.Health.Value < 4 * power then s += 0.5 end
                end
                s -= (p - spot).Magnitude * 0.0001
                if not score or s > score then best, score = b, s end
            end
        end
    end
    if top then
        emptySince = nil
        shaft.y = top
        if on.deeper then
            shaft.pos = Vector3.new(shaft.x, top + 6, shaft.z)
            goTo(shaft.pos)
        end
    else
        emptySince = emptySince or os.clock()
        if os.clock() - emptySince > 1.2 and (on.deeper or not best) then shaft = nil end
    end
    return best
end

local function center() return zone.center or home end
local function inColumn(p, mine) -- inside the area, looking from above
    if math.abs(p.X - mine.start.X) >= 30 or math.abs(p.Z - mine.start.Z) >= 30 then return false end
    if zone.over then return mine == zone.over.mine end -- Best Rubies picks its own area
    if zone.kind == EVERYWHERE then return true end
    if zone.kind ~= AROUND then return zone.kind == mine.name end
    local c = center()
    return c and (Vector3.new(p.X - c.X, 0, p.Z - c.Z)).Magnitude <= zone.size or false
end
local function depths() -- highest and lowest Y of the area
    if zone.over then return 3.6 - zone.over.from, zone.over.bottom or -math.huge end
    local top, bottom = 3.5 - math.min(zone.from, zone.to), 3.5 - math.max(zone.from, zone.to)
    if math.max(zone.from, zone.to) >= NO_LIMIT then bottom = -math.huge end
    return top + 0.1, bottom - 0.1
end
local function inArea(p, mine)
    local top, bottom = depths()
    if p.Y > top or p.Y < bottom or not inColumn(p, mine) then return false end
    return zone.over ~= nil or zone.kind ~= AROUND or (p - center()).Magnitude <= zone.size
end
local function areaMine() -- where to dig for hidden ones: the weakest sand when every mine is fine
    if zone.over then return zone.over.mine end
    if zone.kind == AROUND then
        local c = center()
        local best, away
        for _, m in ipairs(c and MINES or {}) do -- the circle may reach into a mine you are standing next to
            local x, z = math.max(0, math.abs(c.X - m.start.X) - 27), math.max(0, math.abs(c.Z - m.start.Z) - 27)
            local d = math.sqrt(x * x + z * z)
            if d <= zone.size and (not away or d < away) then best, away = m, d end
        end
        return best
    end
    for _, m in ipairs(MINES) do if unlocked(m) and (zone.kind == EVERYWHERE or m.name == zone.kind) then return m end end
end

local lastTry = {}
local function nextChest()
    local best, score
    local limit = os.clock()
    for b in pairs(chests) do
        local mine = diggable(b) and mineAt(b.Position)
        if mine and inArea(b.Position, mine) and unlocked(mine) then
            local sec, rest = chestTime(b)
            if sec and rest > 0 then
                local travel = spot and inReach(b.Position) and 0 or 0.5
                local s = ((value(b, "RubyReward") or 0) + 1) / (sec + travel + 0.05)
                if lastTry[1] == b and limit - lastTry[2] < 5 then s *= 3 end -- finish what it started
                local rich = not zone.over or s >= zone.over.floor -- digging on pays more than a poor chest
                if zone.diving and (sec > 1 or not (spot and inReach(b.Position))) then rich = false end
                if rich and (not score or s > score) then best, score = b, s end
            end
        end
    end
    return best
end
local function bestToBreak(list, mine) -- the block that uncovers the most hidden places of the area for the fewest hits
    local best, score
    local from = spot or mine.start
    for _, b in ipairs(list) do
        local p = b.Position
        if mineAt(p) == mine and not chests[b] and diggable(b) then
            local rest = left(b)
            local s = (from.Y - p.Y) / 6 * (zone.digging and zone.pull or 0.3) - math.ceil(rest / power) * 3
            if rest > 0 and (not score or s + #SIDES > score) then -- looking up the places around it is the slow part
                local new = 0
                for i, name in ipairs(neighbors(b)) do if not known[name] and inArea(p + SIDES[i], mine) then new += 1 end end
                if new > 0 and (not score or s + new > score) then best, score = b, s + new end
            end
        end
    end
    return best
end
local function wayDown(list, mine) -- the deepest block above the area
    local top = depths()
    if zone.kind == AROUND and not zone.over then top = math.min(top, center().Y + zone.size) end
    local best
    for _, b in ipairs(list) do
        local p = b.Position
        if p.Y > top and (not best or p.Y < best.Position.Y) and inColumn(p, mine) and not b:FindFirstChild("Reward") and diggable(b) and left(b) > 0 then best = b end
    end
    return best
end
local lastScan, resting = 0, 0
local function touched(mine) -- has anything in the area been uncovered yet
    for _, b in ipairs(Sand:GetChildren()) do if inArea(b.Position, mine) then return true end end
    for _, p in pairs(gone) do if p ~= true and inArea(p, mine) then return true end end
    return false
end
local visited = {} -- places whose surroundings were loaded, and in which collapse
local function unloaded(mine) -- a dug out place in the area whose neighbors we have not been sent
    local best, away
    for name, p in pairs(gone) do
        if p ~= true and visited[name] ~= collapsed and inArea(p, mine) then
            local d = spot and (p - spot).Magnitude or 0
            if not away or d < away then
                for i = 1, 6 do
                    local q = p + SIDES[i]
                    if q.Y <= 3.6 and not known[tostring(q)] then best, away = p, d break end
                end
            end
        end
    end
    if not best and visited[mine] ~= collapsed then return surface(mine) end
    return best
end
function zone.follow(b) -- closer to a block in reach, in steps so small that the farm needn't wait for the server
    local best, away
    for _, v in ipairs(AROUND_YOU) do
        local p = b.Position + v
        if gone[tostring(p)] and (p - spot).Magnitude < 19 then
            local d = v.Magnitude
            if not away or d < away then best, away = p, d end
        end
    end
    if best and away < (b.Position - spot).Magnitude - 3 then return goTo(best) end
    if (b.Position - spot).Magnitude > 40 then goTo(openCell(b)) end
end
local descend = false -- still on the way down to the area
local function uncover()
    local mine = areaMine()
    if not mine or not unlocked(mine) then
        doing = mine and "Mine not unlocked" or zone.kind == AROUND and "Spot not in a mine" or "Mine not unlocked"
        return
    end
    if os.clock() < resting then return end
    doing = descend and "Digging down" or "Looking for chests"
    if spot and mineAt(spot) == mine then
        local list = near()
        local b = bestToBreak(list, mine)
        if b then descend = false elseif descend then b = wayDown(list, mine) end
        if b then
            if (b.Position - spot).Magnitude > 22 then zone.follow(b) end
            return b
        end
    end
    if os.clock() - lastScan < 0.6 then return end -- nothing in reach: look at every block, so not too often
    lastScan = os.clock()
    local all = Sand:GetChildren()
    local b = bestToBreak(all, mine)
    descend = false
    if not b and not touched(mine) then
        b = wayDown(all, mine)
        descend = b ~= nil
    end
    if b then goTo(openCell(b)) return end
    local far = unloaded(mine)
    if far then
        visited[mine] = collapsed
        for name, p in pairs(gone) do if p ~= true and (p - far).Magnitude < 100 then visited[name] = collapsed end end
        doing = "Looking for chests"
        resting = os.clock() + 1.5
        return visit(far)
    end
    doing = "Area is empty"
    resting = os.clock() + 3
end
local function huntChests()
    local b = nextChest()
    if b then
        lastTry = { b, os.clock() }
        doing = "Opening a " .. (value(b, "Mat") or "chest")
        if not spot or not inReach(b.Position) then goTo(openCell(b)) end
        return b
    end
    if on.findMore or zone.over then return uncover() end
    doing = "Waiting for chests"
    if not spot then local hut = bestHut() if hut then goTo(hut.sell) end end
end

-- Straight down
local LOWEST = -49800 -- below -50,000 Roblox removes your character
local HEALTH = { { 100, 5 }, { 200, 50 }, { 300, 150 }, { 666, 500 }, { 900, 1500 }, { 1300, 3000 }, { 2000, 5000 }, { 5000, 10000 }, { math.huge, 50000 } }
local function answer() -- seconds until the server shows the next block
    local ok, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
    return ok and type(ping) == "number" and ping + 0.1 or 0.25
end
local function sandHealth(y, mine)
    local layer = (3.5 - y) / 6
    for _, row in ipairs(HEALTH) do if layer <= row[1] then return row[2] * mine.hard end end
end
local function downTime(y, mine) -- for two layers
    local tool = TOOLS[me.shovel]
    local wait = pause(tool and tool.speed or 1)
    return math.max(wait, (math.ceil(sandHealth(y, mine) / power) - 1) * wait + answer())
end
local function reachable(y, mine, sec) -- how deep you get in that time
    while sec > 0 and y > LOWEST do
        sec -= downTime(y, mine) * 10
        y -= 120
    end
    return y
end
local dive, badHole = nil, {}
local function startDive() -- from the deepest hole that is there already, whoever dug it
    if os.clock() - lastScan < 0.6 then return end
    lastScan = os.clock()
    local low = {}
    for name, p in pairs(gone) do
        local mine = p ~= true and badHole[name] ~= collapsed and mineAt(p)
        if mine and (not low[mine] or p.Y < low[mine].Y) then low[mine] = p end
    end
    local time = value(workspace:FindFirstChild("Settings"), "TimeUntilCollapse") or 600
    local best, score
    for _, mine in ipairs(MINES) do
        if unlocked(mine) and (depthMine == AUTO or depthMine == mine.name) then
            local y = reachable((low[mine] or surface(mine)).Y, mine, time)
            if not score or y < score then best, score = mine, y end
        end
    end
    if not best then doing = "Mine not unlocked" return end
    dive = { mine = best, choice = depthMine, collapse = collapsed, hole = low[best] }
    emptySince = nil
    visit(low[best] or surface(best))
end
local function digDown()
    if not dive or dive.choice ~= depthMine or dive.collapse ~= collapsed or not spot or mineAt(spot) ~= dive.mine then
        dive = nil
        return startDive()
    end
    doing = "Straight down"
    if spot.Y < LOWEST + 20 then doing = "At the very bottom" return end
    local tool = TOOLS[me.shovel]
    local wait = pause(tool and tool.speed or 1)
    local two = downTime(spot.Y, dive.mine)
    local best, score, coming
    for _, b in ipairs(near()) do
        local y = b.Position.Y
        if y > LOWEST then
            local rest = left(b)
            if chests[b] then chestTime(b) end -- notices chests that take no hits
            if rest <= 0 then coming = math.min(coming or y, y) -- about to break
            elseif (ignore[b] or 0) < os.clock() then
                local s = math.ceil(rest / power) * wait + y / 12 * two -- strong ones only when the way around takes longer
                if not score or s < score then best, score = b, s end
            end
        end
    end
    if best then
        emptySince = nil
        if coming and coming <= best.Position.Y then return end -- the next one shows up in a moment
        goTo(openCell(best))
        return best
    end
    emptySince = emptySince or os.clock()
    if os.clock() - emptySince > 4 then -- time enough to load
        if dive.hole and (dive.hole - spot).Magnitude < 60 then badHole[tostring(dive.hole)] = collapsed end
        dive = nil
    end
end

-- Best Rubies. Measured live: which chests a mine has depends on the depth only, so the softest
-- sand wins. { layers down, rubies a minute with one hit per block }; the first one is a guess.
zone.pull = 1 -- how much one layer deeper is worth on the way down, in uncovered places
zone.bands = { { 0, 1500 }, { 200, 3800 }, { 500, 7500 } }
function zone.plan()
    local low = {}
    for name, p in pairs(gone) do
        local mine = p ~= true and badHole[name] ~= collapsed and mineAt(p)
        if mine and (not low[mine] or p.Y < low[mine].Y) then low[mine] = p end
    end
    local time = value(workspace:FindFirstChild("Settings"), "TimeUntilCollapse") or 600
    local best, score
    for _, mine in ipairs(MINES) do
        if unlocked(mine) then
            local from = low[mine] or surface(mine)
            for _, band in ipairs(zone.bands) do
                local y = 3.5 - band[1] * 6 -- a hole that goes deeper is fine: it stays where the sand is soft
                local sec, at = 0, from.Y
                while at > y and sec < time do
                    sec += downTime(at, mine) * 10
                    at -= 120
                end
                local rate = band[2] / math.max(1, math.ceil(sandHealth(y, mine) / power))
                local total = rate * math.max(0, time - sec)
                if not score or total > score * 1.02 then -- the softest mine when it hardly matters
                    -- poor chests are left alone only when you hit hard: with a weak shovel every chest is slow
                    best, score = { mine = mine, from = band[1] * 6, hole = low[mine], collapse = collapsed, dive = sec, floor = power >= 10000 and rate / 60 * 0.7 or 0 }, total
                end
            end
        end
    end
    if best then -- not into sand that takes more hits: 30,000 studs down it gets five times as hard
        local y = 3.5 - best.from
        local hits = math.ceil(sandHealth(y, best.mine) / power)
        best.bottom = LOWEST + 100
        for _, row in ipairs(HEALTH) do
            if math.ceil(row[2] * best.mine.hard / power) > hits and row[1] * 6 > best.from then break end
            best.limit = row[1]
        end
        if best.limit then best.bottom = math.max(best.bottom, 3.4 - best.limit * 6) end
        if best.hole and best.hole.Y < best.bottom then -- somebody dug deeper than that
            best.hole = nil
            for name, p in pairs(gone) do
                if p ~= true and badHole[name] ~= collapsed and p.Y >= best.bottom and mineAt(p) == best.mine and (not best.hole or p.Y < best.hole.Y) then best.hole = p end
            end
            if not best.hole then best.dive = math.huge end -- from the top, so chests on the way count
        end
    end
    return best
end
function zone.hunt()
    if not zone.over or zone.over.collapse ~= collapsed then
        if os.clock() - lastScan < 0.6 then return end
        lastScan = os.clock()
        zone.over, zone.diving, zone.digging, dive = zone.plan(), true, false, nil
        if not zone.over then doing = "Mine not unlocked" return end
    end
    local over = zone.over
    if zone.diving and over.dive > (zone.longDive or 15) and not over.goal then -- a long way: take the chests along, so it pays from the start
        over.goal, over.from, zone.diving, zone.digging = over.from, 0, false, true
        visit(over.hole or surface(over.mine))
        return
    end
    if over.goal and spot and mineAt(spot) == over.mine and spot.Y <= 3.5 - over.goal then
        over.from, over.goal, zone.digging = over.goal, nil, false
    end
    if zone.diving then
        if spot and mineAt(spot) == over.mine and spot.Y <= 3.5 - over.from then
            zone.diving, dive = false, nil
        else
            local rich = nextChest() -- a quick one in reach, without leaving the way down
            if rich then
                doing = "Opening a " .. (value(rich, "Mat") or "chest")
                return rich
            end
            if not dive then
                if not over.started then
                    over.started = true
                    dive = { mine = over.mine, choice = depthMine, collapse = collapsed, hole = over.hole }
                    emptySince = nil
                    visit(over.hole or surface(over.mine))
                else
                    zone.over = nil -- got stuck: look for another way
                end
                return
            end
            local b = digDown()
            doing = ("Diving to %s studs"):format(short(over.from))
            return b
        end
    end
    local b = huntChests()
    if zone.digging and doing == "Looking for chests" then doing = ("Digging to %s studs"):format(short(over.goal)) end
    return b
end

-- Rebirths as fast as they go. What counts, measured live: only sand below about 1,800 studs is strong
-- enough to give a full hit, the hut takes sand once every 2 seconds, and a faster shovel pays for itself.
;(function()
    local rush = { sold = -9, times = {}, fired = {} }
    zone.rush = rush
    local TRIP, BACK = 0.2, 0.2 -- selling, and buying plus the way back
    local function back() -- to the sand
        goTo(rush.pos)
        settle = math.min(settle, os.clock() + 0.2) -- the server knew it after 0.16 s
    end
    function rush.each()
        local t = rush.times
        return #t >= 2 and ("%.1f"):format((t[#t] - t[1]) / (#t - 1)) or "-"
    end
    function rush.active() return rebirthing() and on.dig and on.sell and not on.autoChest and not on.bestRubies end

    local function choose()
        local mine = digMine()
        if not mine then return end
        local top -- where one block takes at least one full hit, also with a better shovel
        local layer = 0
        local strong = bonusKnown and power or 10000 -- near the top every block breaks at once, which says nothing: go deep until one holds
        for _, row in ipairs(HEALTH) do
            if row[2] * mine.hard >= strong * 1.05 then top = 3.5 - (layer + 1) * 6 break end
            layer = row[1]
        end
        local hole
        for name, p in pairs(gone) do
            if p ~= true and p.Y > LOWEST + 200 and badHole[name] ~= collapsed and (not hole or p.Y < hole.Y) and mineAt(p) == mine then hole = p end
        end
        local place = { mine = mine, collapse = collapsed, top = top or 3.5, hole = hole, choice = chosenMine, base = bonus + petPower(), known = bonusKnown }
        local time = value(workspace:FindFirstChild("Settings"), "TimeUntilCollapse") or 600
        local from = hole and hole.Y or 3.5
        local way = math.max(0, from - place.top) / 12 * pause((TOOLS[me.shovel] or { speed = 1 }).speed)
        place.down = way > 0 and way < time * 0.5 -- not worth it right before the mine fills up again
        dive, rush.place = nil, place
        if place.down then dive = { mine = mine, choice = depthMine, collapse = collapsed, hole = hole } end
        emptySince = nil
        rush.pos = hole or surface(mine)
        visit(rush.pos)
    end

    local function carried() -- the sand you will have when the hits on their way have landed
        local sum = me.sand
        for i = #rush.fired, 1, -1 do
            local f = rush.fired[i]
            if f[1] < me.at then table.remove(rush.fired, i) else sum += f[2] end
        end
        return sum
    end
    local function buyNow(name)
        doing = "Buying " .. name
        Events.Checkout:FireServer(name)
        back()
        local t = os.clock()
        repeat poll() until me.owned[name] or os.clock() - t > 2 or not UI:isAlive()
        if not me.owned[name] then failed[name] = os.clock() + 300 else nextHit = 0 end
    end
    local function sellNow(want) -- false when you turn out to carry less than that
        doing = "Selling"
        local hut = bestHut()
        rush.pos = spot or rush.pos
        goTo(hut.sell)
        local left_ = os.clock()
        while want and me.sand < want and os.clock() - left_ < 0.35 and UI:isAlive() do poll() end
        if want and me.sand < want then rush.fired = {} back() return false end -- a hit got lost
        task.wait(math.max(0.06 - (os.clock() - left_), rush.sold + 1.95 - os.clock()))
        local t, over = os.clock(), false
        task.spawn(function() -- it takes the first one after you arrived
            while not over and UI:isAlive() do
                Events.AreaSell:FireServer()
                task.wait(0.06)
            end
        end)
        repeat poll() until me.sand <= 0 or os.clock() - t > 4 or not UI:isAlive()
        over = true
        rush.sold, lastSell, carrying, rush.fired = os.clock() - 0.05, os.clock(), false, {}
        if me.sand > 0 then
            soldOut = os.clock() + 20
            UI:notify("Could not sell", "The hut did not take your sand. Trying again in 20 seconds.", "warning", 6)
        end
    end
    local function landed() -- the last hit had time to reach the server, so you can leave
        local last = rush.fired[#rush.fired]
        if last and os.clock() - last[1] < 0.09 then task.wait(0.09 - (os.clock() - last[1])) end
    end
    local function rebirthNow()
        if zone.spendFirst() then return back() end
        doing = "Rebirth"
        local before, t = me.rebirths, os.clock()
        Events.Rebirth:FireServer()
        back()
        repeat poll() until me.rebirths > before or os.clock() - t > 4 or not UI:isAlive()
        if me.rebirths <= before then failed.rebirth = os.clock() + 15 return end
        rebirthsDone += 1
        nextHit, rush.fired = 0, {}
        table.insert(rush.times, os.clock())
        if #rush.times > 11 then table.remove(rush.times, 1) end
        UI:log("Rebirth " .. me.rebirths .. ": sand and chests are worth " .. (1 + 0.5 * me.rebirths) .. "x", "success")
    end

    -- Works out the whole way to the next rebirth: how many hits first, which shovel then, how many hits after
    local function choice(rich, need, price)
        local tool = TOOLS[me.shovel]
        if not tool then return nil end
        local clock_ = os.clock()
        local w, v = pause(tool.speed), price * power
        local first = math.max(0, nextHit - clock_)
        local again_ = math.max(0, rush.sold + 2 - clock_)
        local function hits(n, wait) return n > 0 and (n - 1) * wait or 0 end
        local n = math.max(0, math.ceil((need - rich) / v))
        local bestTime = math.max(first + hits(n, w) + 0.1, again_) + TRIP
        local item, after
        if not on.shovels then return nil end
        for name, t in pairs(TOOLS) do
            if not t.island and not me.owned[name] and (failed[name] or 0) < clock_ and (pause(t.speed) < w or t.dig > tool.dig) then
                for k = 0, 12 do
                    local money = rich + k * v - t.price
                    if money >= 0 then
                        local v2, w2 = v + (t.dig - tool.dig) * price, pause(t.speed) * (t.auto and 1.05 or 1)
                        local left_ = math.max(1, math.ceil((need - money) / v2))
                        local sale = me.coins >= t.price and k == 0 and 0 or math.max(k > 0 and first + hits(k, w) + 0.1 or 0, again_) + TRIP
                        local total = math.max(sale + BACK + hits(left_, w2) + 0.1, sale > 0 and sale + 2 or again_) + TRIP
                        if total < bestTime - 0.05 or (item and total < bestTime + 0.01 and k > after) then bestTime, item, after = math.min(total, bestTime), t, k end
                    end
                end
            end
        end
        return item, after
    end
    local function fasterDown(rich) -- on the way down a hit is a hit, only the speed counts
        local tool = TOOLS[me.shovel]
        if not (tool and on.shovels) then return nil end
        local steps = math.max(0, (spot and spot.Y or 0) - rush.place.top) / 12
        local w = math.max(pause(tool.speed), answer())
        local best, gain = nil, 2
        for name, t in pairs(TOOLS) do
            if not t.island and not me.owned[name] and t.price <= rich and (failed[name] or 0) < os.clock() then
                local g = (w - math.max(pause(t.speed), answer())) * steps
                if g > gain + 0.01 or (best and g > gain - 0.01 and t.price < best.price) then best, gain = t, g end
            end
        end
        return best
    end

    local function target() -- the block that gives the most sand for one hit, in reach
        local best, score, lowest_, low
        for _, b in ipairs(near()) do
            local rest = left(b)
            if rest > 0 and not (chests[b] and not chestTime(b)) then
                local y = b.Position.Y
                local s
                if chests[b] then s = rest <= power and 0.5 or 0 -- only to clear the way
                else s = math.min(rest / power, 1) end
                s -= (b.Position - spot).Magnitude * 0.0001
                if not score or s > score then best, score = b, s end
                if y > LOWEST and not chests[b] and (not low or y < low) then lowest_, low = b, y end
            end
        end
        if score and score < 0.9 and lowest_ then best = lowest_ end -- nothing strong left here: further down
        if lowest_ and low < spot.Y - 30 then goTo(openCell(lowest_)) end
        return best
    end

    function rush.step()
        local place = rush.place
        if not place or place.collapse ~= collapsed or place.choice ~= chosenMine then return choose() end
        local tool = held()
        if not tool then return task.wait() end
        if config(tool, "ToolType") == "Bomb" then doing = "Needs a shovel" return task.wait(0.2) end
        power = (config(tool, "BlockDamage") or 1) + petPower() + bonus
        if bonusKnown and (not place.known or bonus + petPower() > place.base * 1.2 + 5) then return choose() end -- the first hits show how strong you really are
        local price, need = sandPrice(), rebirthCost()
        local canSell = os.clock() >= soldOut
        if place.down then
            if spot and spot.Y <= place.top and mineAt(spot) == place.mine then
                place.down, dive, rush.pos = false, nil, spot
            else
                local item = canSell and os.clock() - rush.sold > 2 and fasterDown(me.coins + me.sand * price)
                if item then
                    if me.coins < item.price then sellNow() end
                    if me.coins >= item.price then buyNow(item.name) else back() end
                    return
                end
                if os.clock() < nextHit or os.clock() < settle then return end
                local b = digDown()
                if not dive then rush.place = nil return end -- stuck: another way
                doing = "Digging down to strong sand"
                if b and os.clock() >= settle and inReach(b.Position) and serverSees(b.Position) then hit(tool, b) end
                return
            end
        end
        -- With a Bucket the way down in the new mine takes twice as long, so no rebirth in the last seconds
        local mineLeft = value(workspace:FindFirstChild("Settings"), "TimeUntilCollapse") or 600
        local mine_ = TOOLS[me.shovel]
        local keep = mineLeft <= 8 and mine_ and pause(mine_.speed) <= 0.25
        if not keep and me.coins >= need and (failed.rebirth or 0) < os.clock() then return rebirthNow() end
        local sand = carried()
        local rich = me.coins + sand * price
        if not keep and canSell and rich >= need and (failed.rebirth or 0) < os.clock() then
            landed()
            if sellNow((need - me.coins) / price) ~= false then if me.coins >= need then rebirthNow() else back() end end
            return
        end
        local item, more
        if not keep then item, more = choice(rich, need, price) end
        if item and more == 0 and canSell then
            if me.coins >= item.price then return buyNow(item.name) end
            landed()
            if sellNow((item.price - me.coins) / price) ~= false then if me.coins >= item.price then buyNow(item.name) else back() end end
            return
        end
        if mineAt(spot) ~= place.mine then return back() end
        local ready_ = math.max(nextHit, settle)
        if os.clock() < ready_ then -- to the frame: a slow loop costs a bit on every hit
            if ready_ - os.clock() < 0.06 then
                while os.clock() < ready_ do task.wait() end
                if not (UI:isAlive() and rush.active() and tool.Parent) then return end
            else return end
        end
        doing = keep and "Keeping the shovel for the new mine" or "Digging for rebirth " .. (me.rebirths + 1)
        local b = target()
        if b then
            emptySince = nil
            if os.clock() >= settle and inReach(b.Position) and serverSees(b.Position) then
                if not chests[b] then table.insert(rush.fired, { os.clock(), math.min(left(b), power) }) end
                hit(tool, b)
                nextHit += 0.02 -- a hit that comes too early is lost
                task.delay(0.08, poll)
            end
        else
            emptySince = emptySince or os.clock()
            if os.clock() - emptySince > 3 then
                if place.hole then badHole[tostring(place.hole)] = collapsed end
                rush.place = nil
            end
        end
    end
end)()

-- One step at a time: money first, then the next hit
local function letGo(stay) -- back to where you were before the farm took over
    if not home then return end
    local back = home
    if back.Y < 0 and homeCollapse ~= collapsed then -- that hole is full of sand again
        local m = mineAt(back) or MINES[1]
        back = m and m.sell or back
    end
    home, shaft, spot, dive = nil, nil, nil, nil
    zone.over, zone.diving, zone.digging = nil, nil, nil
    local char, _, root = parts()
    if char and not stay then
        root.CFrame = CFrame.new(back.X, back.Y, back.Z)
        root.AssemblyLinearVelocity = Vector3.zero
    end
end
local lastShop, warned = 0, false
local function step()
    local _, _, root = parts()
    if not (ready and me and root) then return end
    if busy() and not home then home, homeCollapse = realPos(root), collapsed end
    if not busy() then
        if home then letGo(dive ~= nil and dive.collapse == collapsed and not zone.over) end -- the depth digger leaves you at the bottom
        doing = (on.sell or on.rebirth or on.shovels or on.pets) and "Waiting for you to dig" or "Off"
    end

    if me.sand > 0 and not carrying then carrying, lastSell = true, os.clock() end
    if home and zone.rush.active() then return zone.rush.step() end
    if zone.rush.place then zone.rush.place, dive, shaft = nil, nil, nil end
    if rebirthing() and rebirth() then return end
    local canSell = on.sell and me.sand > 0 and os.clock() >= soldOut
    if (on.shovels or on.pets) and os.clock() - lastShop > 0.5 then
        lastShop = os.clock()
        if on.shovels then useBest() end
        local item, rich = plan()
        if item and me.coins >= item.price then return buy(item) end
        if item and canSell and rich >= item.price then return sell() end
    end
    if canSell then
        if me.sand >= storage() * 0.98 or (not on.depth and os.clock() - lastSell >= sellEvery)
            or (rebirthing() and me.coins + me.sand * sandPrice() >= rebirthCost()) then return sell() end
    end
    if not busy() then return end

    local tool = held()
    if not tool then return task.wait(0.15) end
    if config(tool, "ToolType") == "Bomb" then
        if not warned then
            warned = true
            UI:notify("Hold a shovel", "The farm can't use bombs. Pick a shovel in the shop, or turn on Auto Buy Shovels.", "warning", 8)
        end
        doing = "Needs a shovel"
        return
    end
    warned = false
    power = (config(tool, "BlockDamage") or 1) + petPower() + bonus
    if os.clock() < nextHit or os.clock() < settle then return end
    local b
    if on.depth or not on.bestRubies then
        if zone.over then zone.over, zone.diving, zone.digging, dive = nil, nil, nil, nil end
    end
    if on.depth then b = digDown() elseif on.bestRubies then b = zone.hunt() elseif on.autoChest then b = huntChests() else b = digSand() end
    if not on.depth and not zone.diving then dive = nil end
    if b and spot and os.clock() >= settle and inReach(b.Position) and serverSees(b.Position) then hit(tool, b) end
end
local problem
UI:loop(0.03, function()
    local ok, err = pcall(step)
    if not ok and problem ~= tostring(err) then
        problem = tostring(err)
        UI:log("The farm had a problem: " .. problem, "danger")
    end
end)
UI:onUnload(function()
    for flag in pairs(on) do on[flag] = false end
    letGo()
    spot = nil
end)

-- === NUMBERS ON SCREEN ===
local history, lastDepths = {}, {}
local function perMinute(i)
    local a, b = history[1], history[#history]
    if not a or b[1] - a[1] < 15 then return nil end
    return (b[i] - a[i]) / (b[1] - a[1]) * 60
end
UI:loop(1, function()
    if not me then return end
    table.insert(history, { os.clock(), earned, gems })
    while os.clock() - history[1][1] > 180 do table.remove(history, 1) end
    local income, rubies = perMinute(2), perMinute(3)
    local wait = workspace:FindFirstChild("Settings") and value(workspace.Settings, "TimeUntilCollapse")
    numbers.setMany({
        doing = doing, coins = short(me.coins), sand = short(me.sand), income = income and short(income) or "...",
        rubies = rubies and short(rubies) or "...", collapse = wait and clock(wait) or "-",
    })
    counts.setMany({ rebirths = tostring(me.rebirths), worth = ("%.1fx"):format(1 + 0.5 * me.rebirths), done = tostring(rebirthsDone), each = zone.rush.each() })
    gear.setMany({ shovel = tostring(me.shovel), pet = me.pet ~= "" and tostring(me.pet) or "None", power = power > 1 and short(power) or "-" })
    local _, _, root = parts()
    local inside = 0
    for b in pairs(chests) do
        local mine = mineAt(b.Position)
        if mine and unlocked(mine) and inArea(b.Position, mine) then inside += 1 end
    end
    local depth = root and math.max(0, math.floor(3.5 - realPos(root).Y))
    if depth then deepest = math.max(deepest, depth) end
    table.insert(lastDepths, depth or 0)
    if #lastDepths > 6 then table.remove(lastDepths, 1) end
    depthInfo.setMany({ depth = depth and depth .. " studs" or "-", deepest = deepest .. " studs",
        speed = on.depth and tostring(math.max(0, math.floor((lastDepths[#lastDepths] - lastDepths[1]) / math.max(1, #lastDepths - 1)))) or "-" })
    areaInfo.setMany({ depth = depth and depth .. " studs" or "-", chests = tostring(inside) })
    local need, rich = rebirthCost(), me.coins + me.sand * sandPrice()
    bar.set(math.clamp(rich / need * 100, 0, 100), short(need) .. " coins" .. (rich >= need and ", ready" or ""))
end)

-- === CRATES ===
function zone.handlers(event) -- the game's own, not ours
    local found = {}
    pcall(function()
        for _, c in ipairs(getconnections(Events[event].OnClientEvent)) do
            local ok, src = pcall(function() return debug.info(c.Function, "s") end)
            if ok and tostring(src):find("ClientScripts.Main", 1, true) then table.insert(found, c) end
        end
    end)
    return found
end
local CRATES = { -- where the server's list has the number you own
    { "Tier4", 19 }, { "Tier5", 20 }, { "Tier6", 21 }, { "Tier4Hat", 25 }, { "Tier5Hat", 26 }, { "Tier6Hat", 27 },
    { "Tier1", 16 }, { "Tier2", 17 }, { "Tier3", 18 }, { "Tier1Hat", 22 }, { "Tier2Hat", 23 }, { "Tier3Hat", 24 },
}
local crateFolder = ReplicatedStorage:FindFirstChild("Crates")
local forSale, crateNames = {}, {}
for _, c in ipairs(CRATES) do
    c.obj = crateFolder and crateFolder:FindFirstChild(c[1])
    c.rubies = c.obj and value(c.obj, "RubyCost")
    c.title = c.obj and value(c.obj, "CaseName") or c[1]
    if c.rubies then
        table.insert(forSale, c)
        table.insert(crateNames, c.title .. " (" .. c.rubies .. ")")
    end
end
local gifts, giftNames = table.clone(forSale), table.clone(crateNames)
for _, c in ipairs(CRATES) do -- the ones for coins come after the ruby ones
    c.coins = c.obj and value(c.obj, "CoinsCost")
    if c.coins then
        local label = c.title .. " (" .. short(c.coins):gsub("%.00", "") .. " coins)"
        table.insert(gifts, c)
        table.insert(giftNames, label)
        if c[1] == "Tier3" or c[1] == "Tier3Hat" then
            table.insert(forSale, c)
            table.insert(crateNames, label)
        end
    end
end
local function collection(folder, rarity) -- how many kinds there are, and which you miss
    local owned, all, miss = me.raw[41], 0, {}
    for _, item in ipairs(folder and folder:GetChildren() or {}) do
        if value(item, "Rarity") == rarity and not item:GetAttribute("HalloweenItem") then -- those only come from the Halloween crates
            all += 1
            if type(owned) ~= "table" or not ((tonumber(owned[item.Name]) or 0) > 0) then table.insert(miss, item.Name) end
        end
    end
    table.sort(miss)
    return all, miss
end
local goal, goalNames, nextGoal = 1, nil, nil
do
    local GOALS = { -- "count" is how many different ones are enough, nil is all of them
        skins = { crate = "Tier6", folder = "Skins", rarity = 6, what = "Sacred skins" },
        hat = { crate = "Tier6Hat", folder = "Hats", rarity = 7, what = "Godly hat", count = 1 },
    }
    goalNames = { "None", "All Sacred skins", "A Godly hat", "All Sacred skins, then a Godly hat" }
    local goalSteps = { {}, { GOALS.skins }, { GOALS.hat }, { GOALS.skins, GOALS.hat } }
    function nextGoal() -- what to buy for the goal, a line about it, and whether everything is reached
        for _, step in ipairs(goalSteps[goal]) do
            local all, miss = collection(ReplicatedStorage:FindFirstChild(step.folder), step.rarity)
            if all == 0 or type(me.raw[41]) ~= "table" then return nil, "The game's list of your items has not loaded.", false end
            local need = step.count or all
            if all - #miss < need then
                for _, c in ipairs(forSale) do
                    if c[1] == step.crate then return c, ("%s: %d of %d. Buying %s."):format(step.what, all - #miss, need, c.title), false end
                end
                return nil, "The crate for this goal is not for sale.", false
            end
        end
        return nil, "Goal reached.", true
    end
end
local crates = tabCrates:addGroup("Buy Crates", true)
local pick, keep, keepCoins = 1, 5000, 0
toggle(crates, "Buy and Open", "Spends rubies or coins, never Robux.", "buyCrates")
if #crateNames > 0 then
    crates:addDropdown("Which Crate", "The price is in rubies, unless it says coins.", crateNames, 1, function(_, i) pick = i or pick end, "crate")
end
zone.second = 0
function zone.picked() -- the crates you chose: one, or two at the same time
    local list = { forSale[pick] }
    if forSale[zone.second] and zone.second ~= pick then table.insert(list, forSale[zone.second]) end
    return list
end
if #crateNames > 0 then
    local names = table.clone(crateNames)
    table.insert(names, 1, "None")
    crates:addDropdown("Second Crate", "Bought and opened at the same time, for example hats next to skins.", names, 1, function(_, i) zone.second = (i or 1) - 1 end, "crate2")
end
crates:addDropdown("Crate Goal", "While Buy and Open is on, this picks one crate and stops when you have it.", goalNames, 1, function(_, i) goal = i or goal end, "crateGoal")
local goalInfo = crates:addBanner("No goal. Buys the crate you picked.", "info")
on.batch = 25
do
    local warn
    local function tell()
        if on.skipSpin then
            warn.Text = "More at a time is faster. A crate goal uses 10 at most."
        elseif on.batch > 25 then
            warn.Text = "Low frame rate: the game can get choppy while it opens this many. Go lower, or turn on Skip Opening Animation."
        else
            warn.Text = "Opening lowers your frame rate. Turn on Skip Opening Animation to avoid that."
        end
    end
    crates:addSlider("Crates at a Time", "How many it buys in one go. Crates you already have open at full speed.", 1, 100, on.batch, function(v)
        on.batch = math.clamp(math.floor(v), 1, 100)
        if warn then tell() end
    end, { step = 1, flag = "crateBatch" })
    toggle(crates, "Skip Opening Animation", "While this hub opens crates. Twice as fast, and keeps your frame rate up.", "skipSpin", true, function() if warn then tell() end end)
    warn = crates:addBanner("", "warning")
    tell()
end
crates:addNumberBox("Keep Rubies", "Stops buying before you have fewer than this.", 0, 100000000, keep, function(v) keep = v end, { step = 100, flag = "keepRubies" })
crates:addNumberBox("Keep Coins", "The same for crates that cost coins.", 0, 1e15, keepCoins, function(v) keepCoins = v end, { step = 1000000, flag = "keepCoins" })
toggle(crates, "Open the Ones I Have", "Opens every crate you already own, up to 200 a second without the animation.", "openCrates")
local crateInfo = crates:addStatGrid({
    { id = "rubies", label = "Rubies", value = "-" }, { id = "own", label = "Unopened crates", value = "-" }, { id = "opened", label = "Opened now", value = "0" },
}, 3)
-- Many crates at once, to open later or while Auto Rebirth runs: a rebirth leaves them alone
do
    local stock = tabCrates:addGroup("Stock Up", true)
    local busyBuying, amountBox = false, nil
    local function canPay(crate, parts_) -- how many you can buy without going under what you keep, when the money is for so many crates
        local pays = crate.rubies and (me.rubies - keep) / crate.rubies or (me.coins - keepCoins) / crate.coins
        return math.max(0, math.floor(pays / (parts_ or 1)))
    end
    local function plan(list, amount_) -- how many of each. Two crates share the money evenly
        local out = {}
        for i, crate in ipairs(list) do
            local parts_ = 0
            for _, other in ipairs(list) do if (other.rubies ~= nil) == (crate.rubies ~= nil) then parts_ += 1 end end
            out[i] = math.min(type(amount_) == "table" and amount_[crate] or amount_, canPay(crate, parts_))
        end
        return out
    end
    local function buyMany(list, amount_, quiet_) -- true when you got some. amount_: for all of them, or a table with a number for each
        local since = os.clock()
        while busyBuying do
            if os.clock() - since > 20 or not UI:isAlive() then return false end
            task.wait(0.1)
        end
        busyBuying = true
        poll()
        local names, total, each = {}, 0, {}
        for i, count in ipairs(plan(list, amount_)) do
            local crate, got = list[i], 0
            while got < count and UI:isAlive() do
                local before = tonumber(me.raw[crate[2]]) or 0
                local now = math.min(5000, count - got, canPay(crate))
                if now < 1 then break end
                for at = 0, now - 1, 100 do -- the game allows 100 in one go, but takes fifty of those at the same time
                    Events.BuyCrate:FireServer(crate.obj, LocalPlayer.Name, math.min(100, now - at))
                end
                -- a few less is fine: some may be opened in the meantime
                if not waitFor(4, function() return (tonumber(me.raw[crate[2]]) or 0) >= before + math.max(now / 2, now - 200) end) then break end
                got += now
            end
            if got > 0 then
                total += got
                each[crate] = got
                table.insert(names, got .. "x " .. crate.title)
            end
        end
        busyBuying = false
        if not UI:isAlive() then return false end
        if total > 0 then
            UI:log("Bought " .. table.concat(names, " and "), "success")
            if not quiet_ then UI:notify("Bought " .. total .. " crates", table.concat(names, " and ") .. ".", "success") end
        elseif not quiet_ then
            UI:notify("Nothing bought", "The game did not give you any crates. Check what you can pay and try again.", "warning")
        end
        return total > 0, each
    end
    function zone.stockUp(list, amount_, quiet_, wanted) -- waits for the moment before a rebirth
        zone.buyFirst = zone.buyFirst or function() return (not wanted or wanted()) and buyMany(list, amount_, quiet_) end
    end
    zone.shares = plan
    -- More than one round of digging can pay for: every round goes into crates until you have them all
    local orderInfo
    local function dots(n) -- 100000 is easier to read as 100,000
        local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (text:gsub("^,", ""))
    end
    local function leftOf(o)
        local left, list = 0, {}
        for _, crate in ipairs(o.list) do
            if o.left[crate] > 0 then
                left += o.left[crate]
                table.insert(list, crate)
            end
        end
        return left, list
    end
    local function orderEnds(title, text, kind)
        zone.order = nil
        if UI:isAlive() then UI:notify(title, text, kind, 10) end
    end
    function zone.orderStep()
        local o = zone.order
        local _, list = leftOf(o)
        local some, each = buyMany(list, o.left, true)
        if zone.order ~= o then return some end
        for crate, got in pairs(each or {}) do o.left[crate] = math.max(0, o.left[crate] - got) end
        o.fails = some and 0 or o.fails + 1
        if leftOf(o) == 0 then
            orderEnds("Order complete", dots(o.total) .. " crates bought.", "success")
        elseif o.fails >= 3 then
            orderEnds("Order stopped", "The game gave no crates three times in a row. Check Keep Coins.", "warning")
        end
        return some
    end
    local function order(list, amount_)
        local o = { list = list, left = {}, total = amount_ * #list, fails = 0, began = os.clock() }
        for _, crate in ipairs(list) do o.left[crate] = amount_ end
        zone.order, zone.buyFirst = o, nil
    end
    UI:loop(1, function()
        local o = zone.order
        if not orderInfo then return end -- still opening
        if not o or not me then
            orderInfo.Text = "Your crates stay when you rebirth. To open them meanwhile, turn on Open the Ones I Have."
            return
        end
        local left, list = leftOf(o)
        local done, text = o.total - left, nil
        if not on.dig then
            text = "Paused: turn on Auto Dig to earn the coins."
        elseif done > 0 then
            text = ("About %d min left."):format(math.ceil(left / (done / (os.clock() - o.began)) / 60))
        else
            text = "Starts when this round of digging pays out."
        end
        orderInfo.Text = ("Order: %s of %s crates. %s"):format(dots(done), dots(o.total), text)
        if on.dig and not rebirthing() and not busyBuying then -- no rebirths, so it can buy whenever there is enough
            for i, count in ipairs(plan(list, o.left)) do
                if count >= math.min(1000, o.left[list[i]]) then zone.orderStep() break end
            end
        end
    end)
    local MOST = 1000000
    local function howMany() -- 100000, 100.000, 100,000 and 100k are all the same
        local text = amountBox.get():lower():gsub("[%s%.,]", "")
        local number, unit = text:match("^(%d+)([km]?)$")
        local n = tonumber(number)
        return n and n > 0 and math.min(MOST, n * (unit == "k" and 1000 or unit == "m" and 1000000 or 1)) or nil
    end
    amountBox = stock:addInput("How Many to Buy", "Of each crate you picked. For example 5000 or 100.000, at most a million.", "1000", "1000", function() end, "stockAmount")
    local function buyNow_()
        local list, amount = zone.picked(), howMany()
        if not amount then return UI:notify("How many?", "Type a number in How Many to Buy, like 5000.", "warning") end
        if zone.order then return UI:notify("Still busy with your order", "Press Stop first if you want something else.", "info") end
        if not (ready and me and #list > 0) then return UI:notify("Can't buy yet", "Your numbers have not loaded. Try again in a moment.", "warning") end
        if busyBuying then return UI:notify("Still buying", "Wait until the last ones are in.", "info") end
        local forCoins, forRubies = {}, {}
        for _, crate in ipairs(list) do table.insert(crate.coins and forCoins or forRubies, crate) end
        local function most(some) return math.max(0, table.unpack(plan(some, amount))) end
        if #forRubies > 0 then
            if most(forRubies) < 1 then
                UI:notify("Not enough rubies", "Keep Rubies counts too.", "warning")
            else
                local names, cost = {}, 0
                for i, count in ipairs(plan(forRubies, amount)) do
                    if count > 0 then table.insert(names, count .. "x " .. forRubies[i].title) end
                    cost += count * forRubies[i].rubies
                end
                UI:confirm("Buy crates?", ("%s for %s rubies."):format(table.concat(names, " and "), short(cost)), function() buyMany(forRubies, amount) end, { confirmText = "Buy" })
            end
        end
        if #forCoins == 0 then return end
        if on.dig then
            order(forCoins, amount)
            return UI:notify("Order placed", rebirthing() and "It buys right before a rebirth, when you have the most coins. A big order takes a few rounds, and you rebirth again after it."
                or "It buys as your coins come in.", "info", 8)
        end
        if most(forCoins) < 1 then return UI:notify("Not enough coins", "Keep Coins counts too.", "warning") end
        buyMany(forCoins, amount)
    end
    stock:addButtonRow("Buy Now", "The crates picked above. Asks first only when it costs rubies. With Auto Dig on, it keeps buying until you have them all.", {
        { text = "Buy", style = "accent", callback = buyNow_ },
        { text = "Stop", callback = function()
            if not zone.order then return UI:notify("No order", "There is nothing to stop.", "info") end
            local left = leftOf(zone.order)
            orderEnds("Order stopped", dots(zone.order.total - left) .. " crates were bought. You keep those.", "info")
        end },
    })
    orderInfo = stock:addBanner("Your crates stay when you rebirth. To open them meanwhile, turn on Open the Ones I Have.", "info")
end
local opened, lastPrize, openTimes, rareDrops = 0, nil, {}, {}
local checkRare
do
    local alerts = tabCrates:addGroup("Rare Drops", true)
    toggle(alerts, "Rare Drop Alert", "Shows a message when a Sacred or Godly item drops.", "rareAlert", true)
    toggle(alerts, "Alert Sound", "Plays a short sound with the message.", "rareSound")
    function checkRare(crate, name)
        local folder = ReplicatedStorage:FindFirstChild(crate:find("Hat") and "Hats" or "Skins")
        local item = folder and folder:FindFirstChild(name)
        local rarity = item and value(item, "Rarity") or 0
        if rarity < 6 then return end
        local kind = (rarity >= 7 and "Godly " or "Sacred ") .. (folder.Name == "Hats" and "hat" or "skin")
        table.insert(rareDrops, 1, { name = name, kind = kind, rarity = rarity, at = os.date("%H:%M") })
        zone.rareCount = (zone.rareCount or 0) + 1
        if #rareDrops > 50 then -- thousands would slow the Stats page down: the oldest Sacred goes, a Godly stays
            for i = #rareDrops, 1, -1 do
                if rareDrops[i].rarity < 7 then table.remove(rareDrops, i) break end
            end
        end
        UI:log(kind .. ": " .. name, "success")
        if rarity < 7 and os.clock() - (zone.toldRare or -9) < 5 then return end -- they can come many a second: the log and Best Drops have them all
        zone.toldRare = os.clock()
        if on.rareAlert then UI:notify(kind .. "!", "You got " .. name .. ".", "success", rarity >= 7 and 60 or 10) end
        if on.rareSound then
            local sound = Instance.new("Sound")
            sound.SoundId, sound.Volume = "rbxasset://sounds/electronicpingshort.wav", 1
            sound.Parent = game:GetService("SoundService")
            sound:Play()
            task.delay(3, function() sound:Destroy() end)
        end
    end
end
if ready and Events:FindFirstChild("ReceiveOpenCrate") then
    UI:track(Events.ReceiveOpenCrate.OnClientEvent:Connect(function(crate, prize)
        local function nameOf(x) return typeof(x) == "Instance" and x.Name or tostring(x) end
        checkRare(nameOf(crate), nameOf(prize))
        if not (on.buyCrates or on.openCrates) then return end
        opened += 1
        table.insert(openTimes, os.clock())
        lastPrize = tostring(prize)
    end))
end
do
    local crateRest = 0
    -- For every crate the game plays its animation and draws its whole menu again. Both only change
    -- your own screen, so they rest while the hub opens crates, and the menu is drawn once per batch.
    local calm = { list = {}, last = 0, rate = 200 }
    do
        function calm.start() -- true when it worked
            calm.stop()
            if not on.skipSpin then return false end
            local spin, menu = zone.handlers("ReceiveOpenCrate"), zone.handlers("UpdateStats")
            for _, c in ipairs(spin) do if pcall(function() c:Disable() end) then table.insert(calm.list, c) end end
            for _, c in ipairs(menu) do if pcall(function() c:Disable() end) then table.insert(calm.list, c) end end
            calm.menu = menu
            if #spin == 0 then -- after a respawn the game can be without its animation: then there is nothing to skip
                local ok, all = pcall(function() return #getconnections(Events.ReceiveOpenCrate.OnClientEvent) end)
                if not ok or all ~= 1 then return false end -- 1 is this hub
            end
            return #menu > 0 and #calm.list == #spin + #menu
        end
        function calm.draw()
            for _, c in ipairs(calm.menu or {}) do pcall(function() c:Fire() end) end
        end
        function calm.stop()
            for _, c in ipairs(calm.list) do pcall(function() c:Enable() end) end
            table.clear(calm.list)
        end
    end
    UI:onUnload(function() calm.stop() end) -- closing the hub gives the game its menu back
    UI:loop(0.5, function()
        if not me then return end
        local own = 0
        for _, c in ipairs(CRATES) do own += tonumber(me.raw[c[2]]) or 0 end
        crateInfo.setMany({ rubies = short(me.rubies), own = tostring(own), opened = tostring(opened) })
        local aim, line, reached
        if goal > 1 then aim, line, reached = nextGoal() end
        if aim and on.buyCrates and me.rubies - aim.rubies < keep and (tonumber(me.raw[aim[2]]) or 0) == 0 then
            line = line:gsub("Buying (.+)%.$", "Waiting for rubies for %1.")
        elseif goal > 1 and not reached and not on.buyCrates then
            line = line:gsub("Buying .+$", "Turn on Buy and Open to start.")
        end
        goalInfo.Text = line or "No goal. Buys the crate you picked."
        if reached and on.buyCrates then
            UI:setFlag("buyCrates", false)
            UI:notify("Goal reached", goalNames[goal] .. ". Buy and Open is off now.", "success", 30)
            return
        end
        if #calm.list > 0 and os.clock() - calm.last > 1.5 then calm.stop() calm.draw() end
        if os.clock() < crateRest or not (on.buyCrates or on.openCrates) then return end
        local function own_(c) return tonumber(me.raw[c[2]]) or 0 end
        local wants, opens = {}, {}
        if on.buyCrates then
            if goal > 1 then wants = { aim } else wants = zone.picked() end
        end
        local needs = {}
        for _, c in ipairs(wants) do if own_(c) == 0 then table.insert(needs, c) end end
        if #needs > 0 then
            poll() -- fresh numbers: a rebirth or a shovel may just have cost you something
            if not on.buyCrates then return end
            local counts, bought = zone.shares(wants, goal > 1 and math.min(10, on.batch) or on.batch), false -- fewer for a goal, so little is left over when you reach it
            local later = {}
            for i, c in ipairs(wants) do
                if c.coins and rebirthing() and on.dig then -- a lot at once, or it would take the coins for your shovel every round
                    table.insert(later, c)
                elseif own_(c) == 0 and counts[i] > 0 then
                    Events.BuyCrate:FireServer(c.obj, LocalPlayer.Name, counts[i])
                    if not waitFor(3, function() return own_(c) > 0 end) then crateRest = os.clock() + 20 return end
                    bought = true
                end
            end
            if #later > 0 then
                local p, q = pick, zone.second
                zone.stockUp(later, 1000, true, function()
                    if not (on.buyCrates and pick == p and zone.second == q and goal == 1) then return false end
                    for _, c in ipairs(later) do if own_(c) == 0 then return true end end
                    return false -- they came in with the last purchase
                end)
            end
            if bought then return end
        end
        for _, c in ipairs(wants) do if own_(c) > 0 then table.insert(opens, c) end end
        local flag = #opens > 0 and "buyCrates" or "openCrates"
        if #opens == 0 and on.openCrates then -- one kind of skin crate and one kind of hat crate together
            local skin, hat
            for _, c in ipairs(CRATES) do
                if c.obj and own_(c) > 0 then
                    if c[1]:find("Hat") then hat = hat or c else skin = skin or c end
                end
            end
            if skin then table.insert(opens, skin) end
            if hat then table.insert(opens, hat) end
        end
        if #opens == 0 then return end
        local before, sent_, sentNow, began, openedBefore = {}, {}, 0, os.clock(), opened
        for i, c in ipairs(opens) do before[i], sent_[i] = own_(c), 0 end
        -- One by one is all the server takes. 200 a second goes well, at 350 it gets slow for everyone
        local fast = calm.start()
        local gap = fast and 1 / calm.rate or 0.1
        local nextAt = began
        for n = 1, fast and math.max(on.batch, math.floor(600 / #opens)) or on.batch do
            local any = false
            for i, c in ipairs(opens) do
                if n <= before[i] and on[flag] and UI:isAlive() then
                    any = true
                    Events.SendOpenCrate:FireServer(c.obj)
                    sent_[i] += 1
                    sentNow += 1
                    nextAt = math.max(nextAt + gap, os.clock() - 0.05) -- after a hiccup: no burst to catch up
                    while os.clock() < nextAt do task.wait() end
                end
            end
            if not any then break end
        end
        calm.last = os.clock()
        if sentNow == 0 then return end
        local asked_ = os.clock()
        local took = waitFor(5, function()
            if opened - openedBefore >= sentNow then return true end -- new ones may have come in meanwhile, so count the prizes too
            for i, c in ipairs(opens) do if own_(c) > before[i] - sent_[i] then return false end end
            return true
        end)
        calm.last = os.clock()
        if fast then -- a slow answer means the server is busy: go easier on it
            calm.rate = (not took or calm.last - asked_ > 1) and math.max(40, calm.rate / 2) or math.min(200, calm.rate + 20)
        end
        if #calm.list > 0 then calm.draw() end
        if took then
            for i, c in ipairs(opens) do UI:log(("Opened %dx %s"):format(sent_[i], c.title), "success") end
        else
            crateRest = os.clock() + 10
        end
    end)
end

-- The game's own gift button: buys new crates and gives them to someone in this server
do
    local giving = tabCrates:addGroup("Send Crates", true)
    local giftPick, giftCount, sending = 1, 1, false
    -- Coin crates go out without a question, so nobody is picked until you do it, also when the one you picked leaves
    local function people(leaving)
        local list = { { label = "Pick a player" } }
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr ~= leaving then
                table.insert(list, { label = plr.DisplayName == plr.Name and plr.Name or plr.DisplayName .. " (@" .. plr.Name .. ")", player = plr })
            end
        end
        table.insert(list, { label = "Everyone in this server", all = true })
        return list
    end
    local giftTo = giving:addDropdown("Send To", "One player, or everyone at the bottom of the list.", people(), 1, function() end)
    local function refresh(leaving)
        local chosen, list, keepAt = giftTo.get(), people(leaving), 1
        for i, item in ipairs(list) do
            if chosen and (item.all and chosen.all or item.player and item.player == chosen.player) then keepAt = i end
        end
        giftTo.setOptions(list, keepAt)
    end
    UI:track(Players.PlayerAdded:Connect(function() refresh() end))
    UI:track(Players.PlayerRemoving:Connect(refresh))
    if #giftNames > 0 then
        giving:addDropdown("Which Crate to Send", "Price for one. In rubies, unless it says coins.", giftNames, 1, function(_, i) giftPick = i or giftPick end, "giftCrate")
    end
    giving:addNumberBox("How Many", "The game allows 100 at a time.", 1, 100, giftCount, function(v) giftCount = math.floor(v) end, { step = 1, flag = "giftCount" })
    local function send(crate, to, count)
        if sending then return UI:notify("Still sending", "Wait until the last ones are on their way.", "info") end
        sending = true
        local kind = crate.rubies and "rubies" or "coins"
        local cost = (crate.rubies or crate.coins) * count
        local what = ("%dx %s"):format(count, crate.title)
        local sent, unsure, short_ = {}, {}, false
        for _, plr in ipairs(to) do
            if not UI:isAlive() then break end
            if table.find(Players:GetPlayers(), plr) then
                poll()
                local before = me[kind]
                if before < cost then short_ = true break end
                Events.BuyCrate:FireServer(crate.obj, plr.Name, count)
                table.insert(waitFor(#to > 1 and 2 or 4, function() return me[kind] < before end) and sent or unsure, plr.Name)
            end
        end
        sending = false
        if not UI:isAlive() then return end
        if #sent > 0 then UI:notify("Sent", what .. " to " .. (#sent == 1 and sent[1] or #sent .. " players") .. ".", "success") end
        if #unsure > 0 then
            UI:notify("Probably not sent", ("Your %s did not go down for %s. Check them before you try again."):format(kind, table.concat(unsure, ", ")), "warning", 8)
        end
        if short_ then UI:notify("Not enough " .. kind, #sent + #unsure > 0 and "The others got nothing." or "Nothing was sent.", "warning", 8)
        elseif #sent + #unsure == 0 then UI:notify("Not sent", "They left the server.", "warning") end
    end
    giving:addButton("Send", "Buys new ones for them. Asks first only when it costs rubies.", "Send", function()
        local chosen = giftTo.get() -- read now: the list changes when players come and go
        local crate, count, to = gifts[giftPick], giftCount, {}
        if not (ready and me and crate) then return UI:notify("Can't send yet", "Your numbers have not loaded. Try again in a moment.", "warning") end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and chosen and (chosen.all or chosen.player == plr) then table.insert(to, plr) end
        end
        if #to == 0 then
            return UI:notify(chosen and chosen.all and "Nobody else here" or "Pick a player", chosen and chosen.all and "You are alone in this server." or "Choose who gets them in Send To.", "warning")
        end
        local kind = crate.rubies and "rubies" or "coins"
        local total = (crate.rubies or crate.coins) * count * #to
        if me[kind] < total then return UI:notify("Not enough " .. kind, ("That costs %s and you have %s."):format(short(total), short(me[kind])), "warning") end
        if kind == "coins" then return send(crate, to, count) end
        local who = #to == 1 and ("%s (@%s)"):format(to[1].DisplayName, to[1].Name) or "each of " .. #to .. " players"
        UI:confirm("Send crates?", ("%dx %s to %s for %s rubies%s. You can't get them back."):format(count, crate.title, who, short(total), #to > 1 and " in total" or ""), function()
            send(crate, to, count)
        end, { confirmText = "Send" })
    end)
end

-- === STATS TAB ===
do
    local begun = os.clock()
    local firstRebirths
    local session = tabStats:addGroup("Since the Hub Opened", true)
    local sums = session:addStatGrid({
        { id = "time", label = "Time", value = "-" }, { id = "coins", label = "Coins earned", value = "-" }, { id = "rubies", label = "Rubies earned", value = "-" },
        { id = "chests", label = "Chests opened", value = "-" }, { id = "crates", label = "Crates opened", value = "-" }, { id = "rebirths", label = "Rebirths", value = "-" },
        { id = "coinsH", label = "Coins per hour", value = "-" }, { id = "rubiesH", label = "Rubies per hour", value = "-" }, { id = "speed", label = "Crates per minute", value = "-" },
    }, 3)
    local skins = tabStats:addGroup("All Sacred Skins", true)
    local skinStats = skins:addStatGrid({
        { id = "own", label = "You have", value = "-" }, { id = "t3", label = "Tier 3 crates needed", value = "-" }, { id = "t3Time", label = "Time with Tier 3", value = "-" },
        { id = "chance", label = "Chance in Tier 3 / Sacred", value = "-" }, { id = "sacred", label = "Sacred crates needed", value = "-" }, { id = "sacredTime", label = "Time with Sacred", value = "-" },
    }, 3)
    local missing = skins:addBanner("Loading...", "info")
    local hats = tabStats:addGroup("Godly Hats", true)
    local hatStats = hats:addStatGrid({
        { id = "own", label = "You have", value = "-" }, { id = "cost", label = "Rubies for one (0.01%)", value = "-" }, { id = "rate", label = "Rubies per minute", value = "-" },
        { id = "half", label = "Half the time within", value = "-" }, { id = "time", label = "On average", value = "-" }, { id = "sure", label = "9 out of 10 within", value = "-" },
    }, 3)
    hats:addBanner("This is about Bowtie, Tophat and Wings. The three dark ones only come from the Death Hat Crate, which costs Halloween candy.", "info")
    hats:addBanner("Averages, not promises. They count the rubies you have above Keep Rubies, and every skin being equally likely within Sacred. The ruby rate is from the last 3 minutes.", "info")

    local best = tabStats:addGroup("Best Drops", true):addBanner("No Sacred or Godly drops since the hub opened.", "info")

    local function long(sec)
        if sec ~= sec or sec == math.huge then return "-" end
        if sec >= 172800 then return ("%.1f days"):format(sec / 86400) end
        if sec >= 3600 then return ("%dh %dm"):format(sec // 3600, sec % 3600 // 60) end
        return ("%d min"):format(math.max(1, math.ceil(sec / 60)))
    end
    local function chance(crate, rarity) -- 0 to 1. Godly counts per 10,000, the rest are percent. The Luck pass doubles Mythical and Sacred
        local obj = crateFolder and crateFolder:FindFirstChild(crate)
        local percent = value(obj and obj:FindFirstChild("PercentOdds"), tostring(rarity)) or 0
        return percent / (rarity == 7 and 10000 or 100) * (has("Luck") and (rarity == 5 or rarity == 6) and 2 or 1)
    end
    local function price(crate) return value(crateFolder and crateFolder:FindFirstChild(crate), "RubyCost") or 0 end
    UI:loop(1, function()
        if not me then return end
        firstRebirths = firstRebirths or me.rebirths
        local old = 0
        while openTimes[old + 1] and os.clock() - openTimes[old + 1] > 180 do old += 1 end
        if old > 0 then -- all at once: there can be tens of thousands
            local size = #openTimes
            table.move(openTimes, old + 1, size, 1)
            for i = size, size - old + 1, -1 do openTimes[i] = nil end
        end
        local gaps, busySec = 0, 0
        for i = 2, #openTimes do
            local gap = openTimes[i] - openTimes[i - 1]
            if gap < 6 then gaps, busySec = gaps + 1, busySec + gap end -- longer: it was switched off in between
        end
        local perMin = gaps >= 4 and busySec > 0 and gaps / busySec * 60 or nil
        local open = perMin or 800 -- what was measured on a live server
        local coins, rubies = perMinute(2), perMinute(3)
        sums.setMany({
            time = clock(os.clock() - begun), coins = short(earned), rubies = short(gems), chests = tostring(chestsOpened), crates = tostring(opened),
            rebirths = tostring(me.rebirths - firstRebirths), coinsH = coins and short(coins * 60) or "...", rubiesH = rubies and short(rubies * 60) or "...",
            speed = perMin and ("%.0f"):format(perMin) or "-",
        })
        if #rareDrops > 0 then
            local list = table.clone(rareDrops) -- newest first, Godly on top
            for i, d in ipairs(list) do d.order = i end
            table.sort(list, function(a, b) if a.rarity ~= b.rarity then return a.rarity > b.rarity end return a.order < b.order end)
            local lines = {}
            for i = 1, math.min(10, #list) do lines[i] = ("%s  %s (%s)"):format(list[i].at, list[i].name, list[i].kind) end
            if zone.rareCount > 10 then table.insert(lines, ("and %d more"):format(zone.rareCount - 10)) end
            best.Text = table.concat(lines, "\n")
        end
        local spare = math.max(0, me.rubies - keep)
        local function earn(need) -- seconds until you have that many
            if need <= spare then return 0 end
            return rubies and rubies > 0 and (need - spare) / rubies * 60 or math.huge
        end

        local all, miss = collection(ReplicatedStorage:FindFirstChild("Skins"), 6)
        local pulls = 0 -- Sacred skins to get before you have seen every one: doubles make the last ones slow
        for i = 1, #miss do pulls += all / i end
        local t3, t6 = chance("Tier3", 6), chance("Tier6", 6)
        local need3, need6 = t3 > 0 and pulls / t3 or math.huge, t6 > 0 and pulls / t6 or math.huge
        local done = all > 0 and #miss == 0
        skinStats.setMany({
            own = (all - #miss) .. " of " .. all, chance = ("%.1f%% / %.0f%%"):format(t3 * 100, t6 * 100),
            t3 = done and "Done" or short(need3), t3Time = done and "Done" or long(need3 / open * 60),
            sacred = done and "Done" or ("%s (%s rubies)"):format(short(need6), short(need6 * price("Tier6"))),
            sacredTime = done and "Done" or long(math.max(need6 / open * 60, earn(need6 * price("Tier6")))),
        })
        missing.Text = done and "You have them all." or "Still missing: " .. table.concat(miss, ", ")

        local allHats, missHats = collection(ReplicatedStorage:FindFirstChild("Hats"), 7)
        local p = chance("Tier6Hat", 7)
        local function hatTime(count) return long(math.max(count / open * 60, earn(count * price("Tier6Hat")))) end
        local within = function(part) return p > 0 and p < 1 and math.log(1 - part) / math.log(1 - p) or math.huge end
        hatStats.setMany({
            own = (allHats - #missHats) .. " of " .. allHats, cost = p > 0 and short(price("Tier6Hat") / p) or "-", rate = rubies and short(rubies) or "...",
            half = hatTime(within(0.5)), time = hatTime(p > 0 and 1 / p or math.huge), sure = hatTime(within(0.9)),
        })
    end)
end

-- === SEE CHESTS ===
local seeing = tabChests:addGroup("Chests Through Sand", true)
local tags, holder = {}, nil
local function clearTags()
    for b, t in pairs(tags) do t.board:Destroy() tags[b] = nil end
end
local leastRubies, seeRange = 0, 1500
UI:foldUnder(toggle(seeing, "Show Chests", "Name, rubies and distance of every chest that is uncovered.", "seeChests", false, function(v) if not v then clearTags() end end),
    seeing:addSlider("From This Many Rubies", "Raise it to see only the valuable ones.", 0, 1000, leastRubies, function(v) leastRubies = v end, { step = 10, flag = "leastRubies" }),
    seeing:addSlider("Range", "Hides chests farther away.", 100, 5000, seeRange, function(v) seeRange = v end, { step = 100, suffix = " studs", flag = "seeRange" }))
local seen = seeing:addStatGrid({ { id = "all", label = "Uncovered chests", value = "-" }, { id = "rubies", label = "Their rubies", value = "-" } }, 2)
local function tag(b)
    if not holder then
        holder = Instance.new("Folder")
        holder.Name, holder.Parent = "TreasureHuntChests", UI.ScreenGui
    end
    local board = Instance.new("BillboardGui")
    board.AlwaysOnTop, board.Size, board.Adornee = true, UDim2.fromOffset(180, 32), b
    local text = Instance.new("TextLabel")
    text.BackgroundTransparency, text.Size, text.Font, text.TextSize = 1, UDim2.fromScale(1, 1), Enum.Font.GothamMedium, 12
    text.TextStrokeTransparency = 0.4
    text.Parent, board.Parent = board, holder
    tags[b] = { board = board, text = text }
    return tags[b]
end
UI:loop(0.4, function()
    local _, _, root = parts()
    local list, all, total = {}, 0, 0
    for b in pairs(chests) do
        if b.Parent == Sand then
            local rubies = value(b, "RubyReward") or 0
            all += 1
            total += rubies
            local away = root and (b.Position - realPos(root)).Magnitude or math.huge
            if on.seeChests and rubies >= leastRubies and away <= seeRange then table.insert(list, { b, away, rubies }) end
        end
    end
    seen.setMany({ all = tostring(all), rubies = short(total) })
    if not on.seeChests then return end
    table.sort(list, function(x, y) return x[2] < y[2] end)
    local keepTags = {}
    for i = 1, math.min(#list, 60) do
        local b, away, rubies = list[i][1], list[i][2], list[i][3]
        local t = tags[b] or tag(b)
        keepTags[b] = true
        t.text.Text = ("%s\n%d rubies · %d studs"):format(value(b, "Mat") or "Chest", rubies, away)
        t.text.TextColor3 = rubies >= 300 and Color3.fromRGB(255, 120, 200) or rubies >= 80 and Color3.fromRGB(255, 205, 90) or Color3.fromRGB(215, 220, 230)
    end
    for b, t in pairs(tags) do
        if not keepTags[b] then t.board:Destroy() tags[b] = nil end
    end
end)
UI:onUnload(clearTags)

-- === MOVEMENT ===
local trips = tabMove:addGroup("Teleport", true)
local place = MINES[1] and MINES[1].name
local mineNames = {}
for i, m in ipairs(MINES) do mineNames[i] = m.name end
if #mineNames > 0 then
    trips:addDropdown("Mine", "Where the buttons below take you.", mineNames, 1, function(v) place = v end, "tripMine")
end
local function trip(pos)
    local _, _, root = parts()
    if not root then return UI:notify("Can't go there", "Your character has not loaded yet.", "warning") end
    if busy() then return UI:notify("The farm is moving you", "Turn off the digging and Auto Chest first.", "warning") end
    root.CFrame = CFrame.new(pos.X, pos.Y, pos.Z)
    root.AssemblyLinearVelocity = Vector3.zero
end
local function tripMine()
    for _, m in ipairs(MINES) do
        if m.name == place then
            if unlocked(m) then return m end
            UI:notify("Not unlocked yet", "You don't have the " .. m.name .. " mine yet.", "warning")
        end
    end
end
local lastDig
UI:loop(0.5, function() -- remembers the last place under the ground
    local _, _, root = parts()
    if root and realPos(root).Y < -8 then lastDig = { pos = realPos(root), collapse = collapsed } end
end)
trips:addButtonRow("Go To", "Sell hut, shop, or the bottom of that mine.", {
    { text = "Sell", style = "accent", callback = function() local m = tripMine() if m then trip(m.sell) end end },
    { text = "Shop", callback = function() local m = tripMine() if m and m.shop then trip(m.shop.Position + Vector3.new(0, 4, 0)) end end },
    { text = "Bottom", callback = function()
        local m = tripMine()
        if not m then return end
        local hole
        for _, p in pairs(gone) do if p ~= true and mineAt(p) == m and (not hole or p.Y < hole.Y) then hole = p end end
        if not hole then return UI:notify("Nothing dug yet", "That mine is still full of sand.", "info") end
        if busy() then return trip(hole) end -- says why not
        visit(hole)
        task.wait(1.5) -- holds you there until the sand under you has loaded
        if not busy() and spot == hole then spot = nil end
    end },
})
trips:addButton("Last Digging Spot", "Back to where you were last under the ground.", "Go", function()
    if not lastDig or lastDig.collapse ~= collapsed then return UI:notify("No spot yet", "Dig somewhere first. A collapse clears it.", "info") end
    trip(lastDig.pos)
end)

local hiding = tabMove:addGroup("Hide From Players", true)
toggle(hiding, "Hide From Players", "Others see you inside solid sand or under the ground, so not at all. You notice nothing, and the farm keeps working.", "hide", false, function(v)
    reports, hideAt, hideFrom = {}, nil, nil
    if not v then return end
    local ok, mode = pcall(function() return workspace.AuthorityMode end)
    if ok and typeof(mode) == "EnumItem" and mode.Name == "Server" then
        UI:notify("Does nothing in this server", "The server decides where you are here, so it can't be told anything else.", "warning", 6)
    end
end)
local hideInfo = hiding:addStatGrid({ { id = "state", label = "Hidden", value = "No" }, { id = "away", label = "Others have you", value = "-" } }, 2)
UI:loop(0.5, function()
    local _, _, root = parts()
    local last = on.hide and reports[#reports]
    local place = root and last and os.clock() - last[1] < 0.5 and hidingPlace(realPos(root))
    hideInfo.setMany({ state = place and "Yes" or on.hide and "No solid sand near you" or "No",
        away = place and math.floor((place - realPos(root)).Magnitude) .. " studs away" or "-" })
end)

local walk = tabMove:addGroup("Walk Speed", true)
local speedOn, speed, gameSpeed, speedHum = false, 60, nil, nil
local function normalSpeed()
    local _, hum = parts()
    if hum and hum == speedHum and gameSpeed and hum.WalkSpeed == speed then hum.WalkSpeed = gameSpeed end
    gameSpeed, speedHum = nil, nil
end
UI:foldUnder(walk:addToggle("Walk Speed", "Keeps your speed at the number you pick.", false, function(v)
    if not v then normalSpeed() end
    speedOn = v
end, "speedOn"), walk:addSlider("Speed", "Normal is 16, or 32 with the Sprint pass.", 16, 200, speed, function(v)
    if speedHum and speedHum.WalkSpeed == speed then speedHum.WalkSpeed = v end
    speed = v
end, { flag = "speed", typeMax = 300 }))
UI:track(RunService.Heartbeat:Connect(function()
    if not speedOn then return end
    local _, hum = parts()
    if not hum or hum.WalkSpeed == 0 then return end
    if hum ~= speedHum then speedHum, gameSpeed = hum, nil end
    if hum.WalkSpeed ~= speed then gameSpeed, hum.WalkSpeed = hum.WalkSpeed, speed end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    speedOn = false
end)

local air = tabMove:addGroup("Fly", true)
local flyOn, flySpeed, flying = false, 60, nil
local function stopFlying()
    if not flying then return end
    local f = flying
    flying = nil
    for _, obj in ipairs(f.made) do obj:Destroy() end
    pcall(function() f.hum.PlatformStand = false end)
end
local function startFlying(hum, root)
    local at = Instance.new("Attachment")
    local push = Instance.new("LinearVelocity")
    push.Attachment0, push.MaxForce, push.VectorVelocity = at, math.huge, Vector3.zero
    local turn = Instance.new("AlignOrientation")
    turn.Mode, turn.Attachment0, turn.RigidityEnabled = Enum.OrientationAlignmentMode.OneAttachment, at, true
    at.Parent, push.Parent, turn.Parent = root, root, root
    flying = { hum = hum, root = root, push = push, turn = turn, made = { push, turn, at } }
end
local function down(key) return UserInputService:IsKeyDown(Enum.KeyCode[key]) end
local function flyDirection(facing, hum)
    local ahead, side, up = 0, 0, 0
    if not UserInputService:GetFocusedTextBox() then
        ahead = (down("W") and 1 or 0) - (down("S") and 1 or 0)
        side = (down("D") and 1 or 0) - (down("A") and 1 or 0)
        up = ((down("Space") or down("E")) and 1 or 0) - ((down("LeftControl") or down("Q")) and 1 or 0)
    end
    local look, right = facing.LookVector, facing.RightVector
    if ahead == 0 and side == 0 and hum.MoveDirection.Magnitude > 0.05 then -- thumbstick on a phone or controller
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude > 0.01 then ahead = hum.MoveDirection:Dot(flat.Unit) end
        side = hum.MoveDirection:Dot(right)
    end
    local dir = look * ahead + right * side + Vector3.yAxis * up
    return dir.Magnitude > 1 and dir.Unit or dir
end
UI:foldUnder(air:addToggle("Fly", "WASD to steer, Space or E up, Ctrl or Q down. Waits while the farm runs.", false, function(v)
    flyOn = v
    if not v then stopFlying() end
end, "fly"), air:addSlider("Fly Speed", "Studs per second.", 10, 400, flySpeed, function(v) flySpeed = v end, { flag = "flySpeed" }))
UI:track(RunService.RenderStepped:Connect(function()
    if not flyOn or spot then return stopFlying() end
    local _, hum, root = parts()
    local cam = workspace.CurrentCamera
    if not (hum and cam) then return stopFlying() end
    if flying and (flying.root ~= root or not flying.push.Parent) then stopFlying() end
    if not flying then startFlying(hum, root) end
    hum.PlatformStand = true
    flying.push.VectorVelocity = flyDirection(cam.CFrame, hum) * flySpeed
    flying.turn.CFrame = cam.CFrame.Rotation
end))
UI:onUnload(function()
    flyOn = false
    stopFlying()
end)

-- === DARK MODE ===
;(function()
    local Lighting = game:GetService("Lighting")
    local look = tabTools:addGroup("Looks", true)
    local much = 60
    UI:foldUnder(toggle(look, "Dark Mode", "Makes the game world night. Only on your screen.", "darkMode"),
        look:addSlider("Darkness", "Lower it if you can't see the sand.", 10, 100, much, function(v) much = v end, { step = 5, suffix = "%", flag = "darkness" }))

    local function dark() -- what the world looks like at this darkness
        local light = 1 - much / 100
        local function grey(from, to) return Color3.new(from + (to - from) * light, from + (to - from) * light, from * 1.4 + (to - from) * light) end
        return { Brightness = 0.1 + 1.2 * light, Ambient = grey(0.05, 0.4), OutdoorAmbient = grey(0.04, 0.45), FogColor = grey(0.02, 0.15) }
    end
    local game_, ours = nil, {} -- the game's own values, and what was set last
    local clockNow
    local function apply()
        if on.darkMode then
            game_ = game_ or {}
            for name, v in pairs(dark()) do
                local now = Lighting[name]
                if ours[name] == nil or now ~= ours[name] then game_[name] = now end -- the game changed it: that is what comes back later
                Lighting[name] = v
                ours[name] = Lighting[name] -- read back: Roblox rounds it
            end
        elseif game_ then
            for name, v in pairs(game_) do Lighting[name] = v end
            if clockNow then Lighting.ClockTime = clockNow end
            game_, ours, clockNow = nil, {}, nil
        end
    end
    UI:loop(0.25, apply)
    UI:track(RunService.RenderStepped:Connect(function() -- the server moves the sun all the time
        if on.darkMode and Lighting.ClockTime ~= 0 then
            clockNow = Lighting.ClockTime
            Lighting.ClockTime = 0
        end
    end))

    -- Some layers are neon, which glows however dark the world is. Chests keep their colors.
    local real = {}
    local dimmed -- how much, nil when the blocks are as the game made them
    local function restore(b)
        local was = real[b]
        if was then b.Color, b.Material, real[b] = was[1], was[2], nil end
    end
    local function dim(b, part)
        if not b:IsA("BasePart") then return end
        if b:FindFirstChild("Reward") then return restore(b) end
        local was = real[b]
        if not was then
            was = { b.Color, b.Material }
            real[b] = was
            if was[2] == Enum.Material.Neon then b.Material = Enum.Material.Sand end
        end
        local c = was[1]
        b.Color = Color3.new(c.R * part, c.G * part, c.B * part)
    end
    local function dimAll()
        local want = on.darkMode and 1 - 0.8 * much / 100 or nil
        if want == dimmed or not Sand then return end
        dimmed = want
        for i, b in ipairs(Sand:GetChildren()) do
            if i % 1500 == 0 then
                task.wait()
                if dimmed ~= want then return end
            end
            if want then dim(b, want) else restore(b) end
        end
    end
    UI:loop(0.25, function() dimAll() end)
    if Sand then
        UI:track(Sand.ChildAdded:Connect(function(b)
            if not dimmed then return end
            dim(b, dimmed)
            task.defer(function() if dimmed and b.Parent == Sand then dim(b, dimmed) end end) -- by now it is clear whether it is a chest
        end))
        UI:track(Sand.ChildRemoved:Connect(function(b) real[b] = nil end))
    end
    UI:onUnload(function()
        on.darkMode = false
        apply()
        dimmed = nil
        for b in pairs(table.clone(real)) do pcall(restore, b) end
    end)
end)()

-- === PERFORMANCE ===
;(function() -- a function of its own: one script can only have 200 locals
    local perf = tabTools:addGroup("Performance", true)
    toggle(perf, "Calm Menu", "While the hub works, the game's menu updates every 5 seconds, not after every chest.", "calmMenu", true)
    toggle(perf, "Fewer Effects", "Turns off particles, shadows and the coin popups.", "fewEffects")
    toggle(perf, "Limit Frames When Away", "30 frames a second while you are in another window. Saves power.", "awayCap")

    -- The game draws its whole menu again after every chest: that took a quarter of the frames
    local resting = {}
    local function rest(event, yes)
        if yes then
            local list = zone.handlers(event) -- asked again each time: a respawn makes new ones
            for _, c in ipairs(list) do pcall(function() c:Disable() end) end
            resting[event] = list
        elseif resting[event] then
            for _, c in ipairs(resting[event]) do pcall(function() c:Enable() end) end
            resting[event] = nil
        end
    end
    local drawn = 0
    UI:loop(1, function()
        local working = busy() or on.buyCrates or on.openCrates
        local before = resting.UpdateStats
        rest("UpdateStats", on.calmMenu and working)
        if on.calmMenu and working and os.clock() - drawn >= 5 or before and not resting.UpdateStats then
            drawn = os.clock()
            for _, c in ipairs(resting.UpdateStats or before) do pcall(function() c:Fire() end) end
        end
        rest("MoneyEarned", on.fewEffects)
        rest("RubiesEarned", on.fewEffects)
    end)

    local Lighting = game:GetService("Lighting")
    local kinds = { ParticleEmitter = true, Fire = true, Smoke = true, Trail = true }
    local off, shadows = {}, nil
    local function hush(obj)
        if kinds[obj.ClassName] and obj.Enabled then
            obj.Enabled = false
            off[obj] = true
        end
    end
    local function effects(yes)
        if yes and shadows == nil then
            shadows = Lighting.GlobalShadows
            Lighting.GlobalShadows = false
            for i, obj in ipairs(workspace:GetDescendants()) do
                if i % 5000 == 0 then task.wait() end
                if not on.fewEffects then return end
                hush(obj)
            end
        elseif not yes and shadows ~= nil then
            Lighting.GlobalShadows, shadows = shadows, nil
            for obj in pairs(off) do pcall(function() obj.Enabled = true end) end
            table.clear(off)
        end
    end
    UI:loop(0.5, function() effects(on.fewEffects) end)
    UI:loop(20, function() -- forgets what is gone
        for obj in pairs(table.clone(off)) do if not obj:IsDescendantOf(workspace) then off[obj] = nil end end
    end)
    UI:track(workspace.DescendantAdded:Connect(function(obj) if on.fewEffects then hush(obj) end end))

    local Input = game:GetService("UserInputService")
    local setCap, getCap = setfpscap, getfpscap
    local away, oldCap = false, nil
    local function cap()
        if not setCap then return end
        if on.awayCap and away then
            if oldCap then return end
            oldCap = getCap and tonumber(getCap()) or 60
            setCap(30)
        elseif oldCap then
            setCap(oldCap)
            oldCap = nil
        end
    end
    UI:track(Input.WindowFocusReleased:Connect(function() away = true cap() end))
    UI:track(Input.WindowFocused:Connect(function() away = false cap() end))
    UI:loop(1, cap)

    UI:onUnload(function() -- everything back the way the game had it
        on.fewEffects, away = false, false
        cap()
        effects(false)
        for event in pairs(table.clone(resting)) do
            local list = resting[event]
            rest(event, false)
            if event == "UpdateStats" then for _, c in ipairs(list) do pcall(function() c:Fire() end) end end
        end
    end)
end)()

-- === TOOLS ===
kit.tools(tabTools:addGroup("Tools", true))

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
