-- Chicken Farm hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and tried on a live farm (2026-12-23):
--   Chickens drop eggs. You collect them, deposit them, the farm sells them for cash, and cash buys more chickens.
--   Three chickens of one kind merge into one of the next kind. Its eggs are worth about 4 times more.
--   Egg multiplier: changes every 30 seconds between 0.5x and 1.5x and counts at the moment you DEPOSIT,
--     so keeping eggs until it is high is worth more than anything else here.
--   Selling has a speed (Processing). If more eggs come in than it can sell, that is what holds you back.
--   Tried in a simulated farm with the game's own prices (22 minutes, two seeds): depositing from 1.1x and
--     upgrading Processing at 15 seconds of waiting eggs earned about 3 times as much as not waiting.
--   Rebirth: costs cash, starts the farm over and multiplies all cash you earn after it.
--   The server takes every request from anywhere on the map (tried 390 studs away), so nothing here moves you.
--   All requests go through the game's own Network module, with the names its pads and buttons use.
-- Left alone on purpose: "Admin Panel ..." and "Studio Test" (for the developers), and everything that costs Robux.
--   Obby: "Claim Obby" also works from your farm (tried live). 2x eggs for 5 minutes, counted when you collect an egg.
-- Not tried live: rebirth, gem upgrades, the free gifts and the Christmas shop.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/library.lua"))()
local DEFAULT_HUB = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua"
local HUB_URL = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua"
local HOP_URL = "https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/addons/serverhop.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Chicken Farm",
    subtitle     = "Runs your farm for you",
    version      = "v1.1",
    glyph        = "C",
    theme        = "obsidian",
    configFolder = "ChickenFarm",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabFarm = UI:addTab("Farm", catMain, { icon = "coin" })
local tabSpend = UI:addTab("Upgrades", catMain, { icon = "chart" })
local tabGifts = UI:addTab("Gifts", catMain, { icon = "gift" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME'S OWN MODULES ===
local function module(...)
    local at = ReplicatedStorage
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    local ok, got = pcall(function() return at and require(at) end)
    return ok and type(got) == "table" and got or nil
end
-- After a call into some of the game's functions the executor no longer lets that thread touch this window
-- ("lacking capability Plugin"). So each call gets a short thread of its own. Not for functions that wait.
local function outside(fn, ...)
    local got
    task.spawn(function(...) got = table.pack(pcall(fn, ...)) end, ...)
    if not got then error("the game's function did not answer", 0) end
    if not got[1] then error(got[2], 0) end
    return table.unpack(got, 2, got.n)
end
local function guard(from)
    if type(from) ~= "table" then return nil end
    local made = {}
    return setmetatable({}, { __index = function(_, key)
        local v = from[key]
        if type(v) ~= "function" then return v end
        made[key] = made[key] or function(...) return outside(v, ...) end
        return made[key]
    end })
end
local Paper = module("Paper") or {}
local Stats, Network, Global, Number = guard(Paper.Stats), Paper.Network, guard(Paper.GlobalEvents), guard(Paper.Number)
local Prices = guard(module("Modules", "Shared", "Chickens"))
local Kinds = module("Tables", "Chickens")
local Playtime = module("Tables", "PlaytimeRewards")
local Calendar = module("Tables", "CalendarRewards")
local Index = guard(module("Tables", "IndexRewards"))
local Event = guard(module("Tables", "Halloween")) -- the seasonal event, Christmas right now
local ready = Stats and Network and Global and Prices and Kinds and true or false
if not ready then
    UI:notify("The game changed", "This hub can't read the game's own scripts any more, so the farm features won't work.", "danger", 15)
end

local function stat(name) -- nil until your save has loaded
    if not ready or not Stats.IsLoaded() then return nil end
    return Stats.GetValue(name)
end
local function num(name) local v = stat(name) return type(v) == "number" and v or 0 end
local function has(t, key) -- the server sends some lists with text keys
    return type(t) == "table" and (t[key] or t[tostring(key)]) and true or false
end
local function short(n)
    local ok, text = pcall(function() return Number.format(n) end)
    return ok and tostring(text) or tostring(math.floor(n))
end
local function clock(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 3600 then return ("%dh %dm"):format(sec // 3600, sec % 3600 // 60) end
    return ("%d:%02d"):format(sec // 60, sec % 60)
end
local function world(name) -- ReplicatedStorage.Values
    local values = ReplicatedStorage:FindFirstChild("Values")
    local v = values and values:FindFirstChild(name)
    return v and v.Value
end
local function eventRunning(name)
    local ok, on = pcall(function() return Global.IsActive(name) end)
    return ok and on and true or false
end

-- One request to the server. After a "no" the same request rests for a while.
local rest, said = {}, {}
local function resting(name) return rest[name] and os.clock() < rest[name] end
local function ask(name, pause, ...)
    if not ready or resting(name) then return false end
    local args = table.pack(...)
    local ok, yes, info = pcall(function() return Network.InvokeServer(name, table.unpack(args, 1, args.n)) end)
    if not UI:isAlive() then return false end
    if ok and yes then return true, info end
    rest[name] = os.clock() + pause
    local why = ok and info or yes
    if type(why) == "string" and said[name] ~= why then
        said[name] = why
        UI:log(name .. ": " .. why, "warning")
    end
    return false, why
end

-- Loops that wait for the server must not overlap, and one error must not stop them
local function every(sec, label, fn)
    local busy = false
    UI:loop(sec, function()
        if busy or not ready or stat("Cash") == nil then return end
        busy = true
        local ok, err = pcall(fn)
        busy = false
        if not ok and said[label] ~= tostring(err) then
            said[label] = tostring(err)
            task.defer(function() UI:log(label .. " had a problem: " .. tostring(err), "danger") end)
        end
    end)
end

-- === FARM ===
local start = tabFarm:addGroup("Start", true)
local FARM = { "eggs", "deposit", "cash", "chickens", "merge", "tier", "process", "luckyBlocks", "playtime", "obby" }
local function all(on) for _, flag in ipairs(FARM) do UI:setFlag(flag, on) end end
start:addButtonRow("Whole Farm", "Collects, sells and grows your farm. Rebirth and gems stay as they are.", {
    { text = "All On", style = "accent", callback = function()
        all(true)
        UI:notify("Farm is running", "You can walk around or leave it alone. Rebirth has its own switch in Upgrades.", "success", 6)
    end },
    { text = "All Off", callback = function() all(false) end },
})

local now = tabFarm:addGroup("Right Now", true)
local numbers = now:addStatGrid({
    { id = "cash", label = "Cash", value = "-" },
    { id = "income", label = "Per minute", value = "-" },
    { id = "chickens", label = "Chickens", value = "-" },
    { id = "held", label = "Eggs you hold", value = "-" },
    { id = "queue", label = "Being sold", value = "-" },
    { id = "mult", label = "Multiplier", value = "-" },
}, 3)
local bar = now:addProgressBar("Next Rebirth", "How close your cash is.", 0)

local farm = tabFarm:addGroup("Eggs and Cash", true)
local on = {} -- which features are on
local function toggle(group, title, desc, flag, default) -- a switch that the loops below read from `on`
    on[flag] = default or false
    return group:addToggle(title, desc, default or false, function(v) on[flag] = v end, flag)
end

-- Eggs: only your own are ever in this folder, the game makes them on your side
local taken = setmetatable({}, { __mode = "k" })
local function take(egg)
    if not on.eggs or taken[egg] or not egg:GetAttribute("Tier") or stat("Cash") == nil then return end
    taken[egg] = true
    outside(Network.FireServer, "Collect Egg", egg.Name)
    task.defer(function() if egg.Parent then egg:Destroy() end end) -- the game does the same when you touch one
end
local eggs = workspace:FindFirstChild("Eggs")
if eggs and ready then
    UI:track(eggs.ChildAdded:Connect(take))
    UI:loop(1, function()
        if on.eggs then for _, egg in ipairs(eggs:GetChildren()) do take(egg) end end
    end)
end
toggle(farm, "Collect Eggs", "Picks up every egg the moment it drops, from anywhere.", "eggs")

local waitMult, wantMult, longest = true, 1.1, 60
toggle(farm, "Deposit Eggs", "Sends your eggs off to be sold.", "deposit")
farm:addToggle("Wait for a Good Multiplier", "It changes every 30 seconds, from 0.5x to 1.5x.", true, function(v) waitMult = v end, "waitMult")
farm:addSlider("Deposit From", "Higher pays more per egg, but you wait longer.", 0.8, 1.5, wantMult, function(v) wantMult = v end,
    { step = 0.05, suffix = "x", flag = "wantMult" })
farm:addSlider("Longest Wait", "After this, 1x is good enough. After twice this, anything is.", 30, 600, longest, function(v) longest = v end,
    { step = 10, suffix = " s", flag = "longest" })
toggle(farm, "Collect Cash", "Empties the cash pad every 2 seconds.", "cash")

-- The obby reward: 2x eggs for 5 minutes (longer with the gem upgrade), once every 15 minutes, from Rebirth 1
local course = tabFarm:addGroup("Obby", true)
toggle(course, "Auto Obby", "Claims 2x eggs for 5 minutes, every 15 minutes, without running the obby.", "obby")
local obbyInfo = course:addStatGrid({ { id = "bonus", label = "Egg boost", value = "-" }, { id = "next", label = "Next claim", value = "-" } }, 2)
local function obbyLocked() -- the rebirth it needs, if you don't have that yet
    local obby = workspace:FindFirstChild("Obby")
    local need = obby and obby:GetAttribute("RebirthRequired") or 1
    return num("Rebirth") < need and need or nil
end
local function obbyWait()
    return num("LastObbyClaim") + (Prices.OBBY_COOLDOWN or 900) + 1 - (world("SyncedTime") or os.time())
end
every(1, "Auto Obby", function()
    if not on.obby or obbyLocked() or obbyWait() > 0 then return end
    if ask("Claim Obby", 60) then UI:log("Obby reward claimed: 2x eggs", "success") end
end)

local lastDeposit, lastCash = os.clock(), 0
local function multiplier()
    return world("EggMultiplier") or 1, eventRunning("MaximizeEggMultiplier")
end
local function goodTime()
    if not waitMult then return true end
    local mult, maxed = multiplier()
    if maxed or mult >= wantMult - 0.001 then return true end
    local waited = os.clock() - lastDeposit
    return waited >= longest * 2 or (waited >= longest and mult >= 1)
end
every(0.5, "Farm", function()
    if on.deposit and num("Eggs") > 0 and goodTime() then
        if os.clock() - lastDeposit >= 3 then -- the game's own pad waits 2 seconds
            lastDeposit = os.clock()
            ask("Deposit Eggs", 5)
        end
    end
    if on.cash and num("CashCollect") > 0 and os.clock() - lastCash >= 2 then
        lastCash = os.clock()
        ask("Collect Cash", 5)
    end
end)

-- What comes in per second, over the last three minutes
local sales, laid = {}, {}
local sold, gathered, lastPad, lastHeld = 0, 0, nil, nil
local function forget() sales, laid, lastPad, lastHeld = {}, {}, nil, nil end
local function note(list, amount)
    local t = os.clock()
    table.insert(list, { t, amount })
    while list[1] and t - list[1][1] > 180 do table.remove(list, 1) end
end
local function rate(list)
    local first, last = list[1], list[#list]
    if not first or last[1] - first[1] < 15 then return 0 end
    return (last[2] - first[2]) / (last[1] - first[1])
end
UI:loop(1, function()
    if stat("Cash") == nil then return end
    local pad, held = num("CashCollect"), num("Eggs")
    if lastPad then sold += pad >= lastPad and pad - lastPad or pad end -- less than before: you emptied it
    if lastHeld then gathered += held >= lastHeld and held - lastHeld or held end
    lastPad, lastHeld = pad, held
    note(sales, sold)
    note(laid, gathered)
end)
local function income() return rate(sales) end

-- === UPGRADES ===
local grow = tabSpend:addGroup("Spend Cash", true)
local plan = grow:addStatGrid({ { id = "plan", label = "Now", value = "Off" } }, 1)
toggle(grow, "Buy Chickens", "The biggest pack you can pay for.", "chickens")
toggle(grow, "Merge Chickens", "Three of a kind become one better one.", "merge")
toggle(grow, "Better Chickens", "Unlocks the next kind to buy, and saves up when it is close.", "tier")
toggle(grow, "Upgrade Processing", "Only when eggs come in faster than they sell.", "process")

local again = tabSpend:addGroup("Rebirth", true)
local saveFor = 180
toggle(again, "Auto Rebirth", "Starts your farm over for more cash per egg, as soon as you can pay.", "rebirth")
again:addSlider("Save Up For", "Stops spending when the next rebirth is this close.", 0, 900, saveFor, function(v) saveFor = v end,
    { step = 30, suffix = " s", flag = "saveFor" })

local function keepUp() return Prices.KeepUp(LocalPlayer) end
local function rebirthCost() return ready and Prices.GetRebirthReq(num("Rebirth") + 1) or nil end
-- Can you have this much more cash within that time? Eggs you hold or are selling count as cash on its way,
-- because nothing comes in while you wait for a good multiplier. Once it saves for something, it doesn't give up easily.
local goal, goalSince
local function onItsWay()
    local waiting = (on.deposit and num("Eggs") * 0.8 or 0) + num("EggsProcessing")
    return on.cash and num("CashCollect") + waiting * Prices.GetRebirthBoost(num("Rebirth")) * math.max(1, num("CashMultiplier")) or 0
end
local function close(what, missing, seconds)
    local same = goal == what and os.clock() - goalSince < 300
    local yes = missing <= onItsWay() + income() * seconds * (same and 2 or 1)
    if yes and goal ~= what then goal, goalSince = what, os.clock() end
    if not yes and goal == what then goal = nil end
    return yes
end
local function sellSpeed()
    local ok, per = pcall(function()
        return Prices.GetProcessAmount(num("ProcessingLevel"), num("Rebirth"))
            * (1 + num("Friends") * 0.3)
            * Prices.GetUpgradeBoost("ProcessSpeedUpgrade", num("ProcessSpeedUpgrade"))
            * (Global.GetBoost("ProcessingSpeed") or 1)
    end)
    return ok and math.max(1, per) or 1
end
local function canMerge() -- the same check as the game's merge button
    local plain, special = stat("Chickens") or {}, {}
    for key, kinds in pairs(stat("ChickenMutations") or {}) do
        local tier, count = tonumber(key), 0
        if tier and tier < #Kinds and type(kinds) == "table" then
            for _, n in pairs(kinds) do
                if n >= 3 then return true end
                count += n
            end
            special[tier] = count
        end
    end
    for key, n in pairs(plain) do
        local tier = tonumber(key)
        if tier and tier < #Kinds and n - (special[tier] or 0) >= 3 then return true end
    end
    return false
end
local function packs() -- biggest first; the game's pads turn into the two big ones when you can pay for them
    return { 10000, 1000, 100, 25, 1 }
end
local function packCost(amount)
    return Prices.GetBulkBuyCost(num("TotalChickens"), num("BuyTierLevel"), amount, num("ChickenDiscountUpgrade"), keepUp())
end

local lastMerge, saving = 0, false
local function spend() -- returns what it is doing
    local cash, reb = num("Cash"), num("Rebirth")
    saving = false
    if on.merge and os.clock() - lastMerge >= 1.5 and canMerge() then
        lastMerge = os.clock()
        ask("Merge Chickens", 5)
        cash = num("Cash")
    end

    local need = on.rebirth and rebirthCost()
    if need then
        if cash >= need then
            if ask("Rebirth", 10) then
                forget()
                goal = nil
                UI:notify("Rebirth " .. (reb + 1), "Your farm starts over with a bigger cash multiplier.", "success", 6)
                task.wait(2)
            end
            return "Rebirth"
        elseif close("rebirth", need - cash, saveFor) then
            saving = true
            return "Saving for a rebirth"
        end
    end

    local waiting
    if on.process then
        local level, speed = num("ProcessingLevel"), sellSpeed()
        local late = num("EggsProcessing") > speed * 15 or rate(laid) * 1.3 > speed
        if late then
            local ten = reb >= (Prices.ProcessBulkRebirth or 1) and Prices.GetProcessBulkCost(level, Prices.ProcessBulkLevels)
            local one = Prices.GetProcessCost(level)
            if ten and ten <= cash / 2 then
                if ask("Upgrade Process Level x10", 3) then return "Faster processing" end
            elseif one <= cash then
                if ask("Upgrade Process Level", 3) then return "Faster processing" end
            elseif close("process", one - cash, 60) then
                waiting = "Saving for processing"
            end
        end
    end

    if on.tier and not waiting then
        local level, rate2 = num("BuyTierLevel"), keepUp()
        local price = Prices.GetUpgTierCost(level, rate2)
        if price and level < Prices.GetBuyTierCap(reb, rate2) and num("TotalChickens") >= Prices.GetUpgTierReq(level, rate2) then
            if cash >= price then
                if ask("Upgrade Buy Tier Level", 5) then
                    goal = nil
                    if Kinds[level + 1] then UI:log("You can buy " .. tostring(Kinds[level + 1].Name) .. " chickens now", "success") end
                    return "Better chickens"
                end
            elseif close("tier", price - cash, 120) then
                waiting = "Saving for better chickens"
            end
        end
    end
    if waiting then return waiting end

    if on.chickens then
        for _, amount in ipairs(packs()) do
            if packCost(amount) <= cash then
                ask("Buy Chickens", 3, amount)
                return "Buying chickens"
            end
        end
    end
    return (on.chickens or on.merge or on.tier or on.process) and "Waiting for cash" or on.rebirth and "Waiting for a rebirth" or "Off"
end
local doing = "Off"
every(0.25, "Upgrades", function() doing = spend() end)

-- Gems
local gems = tabSpend:addGroup("Spend Gems", true)
local GEMS = {
    { "EggValueUpgrade", "Egg value" }, { "DepositMultiUpgrade", "Deposit bonus" }, { "ProcessSpeedUpgrade", "Processing speed" },
    { "GoldenChanceUpgrade", "Golden eggs" }, { "DiamondChanceUpgrade", "Diamond eggs" }, { "VoidChanceUpgrade", "Void eggs" },
    { "StartChickenUpgrade", "Start chicken" }, { "GemMultiUpgrade", "More gems" }, { "LuckyBlockSpeedUpgrade", "Lucky block speed" },
    { "OfflineMultiUpgrade", "Offline eggs" }, { "FreeMoneyUpgrade", "Free money" }, { "ObbyTimerUpgrade", "Obby bonus time" },
    { "ChickenDiscountUpgrade", "Chicken discount" },
}
local names, chosen = {}, {}
for i, g in ipairs(GEMS) do names[i] = g[2] end
local first = { "Egg value", "Deposit bonus", "Processing speed", "Golden eggs", "Diamond eggs", "Start chicken", "More gems" }
local function choose(list)
    chosen = {}
    for key, v in pairs(list) do chosen[type(key) == "number" and v or (v and key) or ""] = true end
end
choose(first)
toggle(gems, "Buy Gem Upgrades", "Always the cheapest one from your list.", "gemsOn")
gems:addMultiDropdown("Which Ones", "You get gems from diamond eggs, from Rebirth 3.", names, first, choose, "gemList")
every(2, "Gem upgrades", function()
    if not on.gemsOn then return end
    local best, price
    for _, g in ipairs(GEMS) do
        if chosen[g[2]] and Prices.IsValidUpgrade(g[1]) then
            local cost = Prices.GetUpgradeCost(g[1], num(g[1]))
            if cost and (not price or cost < price) then best, price = g, cost end
        end
    end
    if best and price <= num("Gems") and ask("Purchase Upgrade", 10, best[1]) then UI:log("Gem upgrade: " .. best[2], "success") end
end)

-- === GIFTS ===
local free = tabGifts:addGroup("Free Rewards", true)
toggle(free, "Playtime Gifts", "The 15 gifts for time played, as soon as each one is ready.", "playtime")
toggle(free, "Lucky Blocks", "Picks them up and opens them when you can pay the in-game cash price.", "luckyBlocks")
toggle(free, "Daily Calendar", "Today's calendar gift and the timed ones next to it.", "calendar")
toggle(free, "Index Rewards", "For every 5 kinds of chicken you have found.", "index")
toggle(free, "Offline Eggs", "Claims what your farm laid while you were away. Leave off if you want to double it with an ad.", "offline")
toggle(free, "Group Gift", "Cash every 10 minutes, if you are in the game's group.", "group")

local function blockFree() return num("EquippedLuckyBlock") == 0 and num("AwardedChicken") == 0 end
local tries = setmetatable({}, { __mode = "k" })
every(1, "Lucky blocks", function()
    if not on.luckyBlocks then return end
    for _, block in ipairs(eggs and eggs:GetChildren() or {}) do
        if block:GetAttribute("LuckyBlock") and (tries[block] or 0) < 5 and (block:GetAttribute("Christmas") or blockFree()) then
            tries[block] = (tries[block] or 0) + 1
            if ask("Collect Lucky Block", 2, block.Name) then
                if block.Parent then block:Destroy() end
                task.wait(0.3)
            end
        end
    end
    local mine = num("EquippedLuckyBlock")
    if mine == 0 or num("AwardedChicken") ~= 0 or resting("Open Lucky Block") then return end
    local isFree = stat("IsCurrentLuckyBlockFree")
    local cost = Prices.GetLuckyBlockCost(num("TotalChickens"), mine, num("Rebirth"), keepUp())
    if not isFree and (saving or cost > num("Cash")) then return end
    local opened, tier = ask("Open Lucky Block", 10)
    if not opened then return end
    local t = os.clock()
    while num("AwardedChicken") == 0 and os.clock() - t < 3 do task.wait(0.1) end
    outside(Network.FireServer, "Claim Opened Chicken")
    local kind = Kinds[tier]
    UI:log("Lucky block: " .. (kind and tostring(kind.Name) .. " chicken" or "opened"), "success")
    task.wait(1)
end)

local gave = { time = -math.huge, elapsed = 0, claimed = {} }
every(5, "Playtime gifts", function()
    if not (on.playtime and Playtime and Playtime.Rewards) then return end
    if os.clock() - gave.time > 300 then
        local ok, info = ask("Get Playtime Rewards", 60)
        if not ok or type(info) ~= "table" then return end
        gave = { time = os.clock(), elapsed = tonumber(info.Elapsed) or 0, claimed = {} }
        for _, i in pairs(info.Claimed or {}) do gave.claimed[tonumber(i) or i] = true end
    end
    local played = gave.elapsed + os.clock() - gave.time
    for i, gift in ipairs(Playtime.Rewards) do
        if not gave.claimed[i] and played >= gift.Time + 1 and (gift.Type ~= "LuckyBlock" or blockFree()) then
            if ask("Claim Playtime Reward", 30, i) then
                gave.claimed[i] = true
                UI:log("Playtime gift " .. i .. " claimed", "success")
                task.wait(1)
            else
                gave.time = -math.huge -- out of step with the server: read it again
                return
            end
        end
    end
end)

every(20, "Calendar", function()
    if not on.calendar then return end
    local ok, info = ask("Get Calendar", 120)
    if not ok or type(info) ~= "table" or not info.Active then return end
    if not table.find(info.Claimed or {}, info.Today) then
        if ask("Claim Calendar Day", 600) then UI:log("Calendar gift of today claimed", "success") end
        task.wait(1)
    end
    local daily = info.DailyUnlocked and info.Daily
    if type(daily) ~= "table" or not (Calendar and Calendar.DailyTimes) then return end
    for i, t in ipairs(Calendar.DailyTimes) do
        local gift = daily.Rewards and daily.Rewards[i]
        if t < (tonumber(daily.Elapsed) or 0) and not table.find(daily.Claimed or {}, i)
            and not (gift and gift.Type == "LuckyBlock" and not blockFree()) then
            if not ask("Claim Daily Reward", 60, i) then return end
            UI:log("Daily gift " .. i .. " claimed", "success")
            task.wait(1)
        end
    end
end)

every(5, "Rewards", function()
    if on.index and Index then
        local claimed = stat("IndexRewardsClaimed")
        local key, goal = Index.GetNext(claimed)
        if key and goal and Index.CountDiscovered(stat("ChickenIndex") or {}, stat("SpecialIndex") or {}) >= goal.Count then
            if ask("Claim Index Reward", 60, key) then UI:log("Index reward for " .. goal.Count .. " kinds claimed", "success") end
        end
    end
    if on.offline and num("OfflineEarnings") > 0 then
        local menus = module("Modules", "Client", "UI")
        if menus and menus.Menu and outside(menus.Menu.IsMenuOpen, "OfflineEarnings") then
            task.spawn(menus.Menu.CloseMenu, "OfflineEarnings") -- closing that window is how the game claims them
            task.wait(1)
        end
        if num("OfflineEarnings") > 0 then ask("Claim Offline Earnings", 30) end
    end
    local unix = world("SyncedTime") or os.time()
    if on.group and stat("InGroup") and stat("TutorialCompleted") and unix >= num("LastGroupClaim") + 601 then
        ask("Claim Group Reward", 60)
    end
end)

-- The event shop. Only there while the event runs.
local function eventOn()
    local ok, active = pcall(function() return Event.IsActive() end)
    return Event ~= nil and ok and active and true or false
end
if eventOn() then
    local theme = Event.Theme or {}
    local fest = tabGifts:addGroup(theme.EventName or "Event", true)
    toggle(fest, "Open " .. (theme.BlockName or "Event Block") .. "s", "Opens the ones you have: cash, eggs or a chicken.", "eventBlocks")
    toggle(fest, "Spend Gifts", "Buys what you pick below as soon as you have enough.", "eventSpend")
    local BUY = { "Next Christmas chicken", "2x and 5x eggs", "2x and 5x cash" }
    local buy = BUY[1]
    fest:addDropdown("Spend Them On", "Christmas chickens lay eggs up to 4 times as good as your best.", BUY, 1, function(v) buy = v end, "eventBuy")
    every(3, "Event", function()
        if not eventOn() then return end
        local blocks = num("HauntedBlocks")
        if on.eventBlocks and blocks > 0 then
            local n = blocks >= 10 and 10 or blocks >= 3 and 3 or 1
            if ask("Open Haunted Block", 30, n) then UI:log("Opened " .. n .. " event block" .. (n > 1 and "s" or ""), "success") end
        end
        if not on.eventSpend then return end
        if buy == BUY[1] then
            local stage = num(Event.ShopLadder.Stat)
            local nextOne = Event.GetShopStage(stage + 1)
            if nextOne and num("Candy") >= nextOne.Price and ask("Halloween Shop", 30, "HarvestChicken") then
                UI:notify("New chicken", "You bought the " .. nextOne.Name .. " chicken.", "success", 6)
            end
            return
        end
        for _, boost in ipairs(Event.TieredBoosts) do
            if boost.Id == (buy == BUY[2] and "EggBoost" or "CashBoost") then
                local have, outside = stat(boost.Stat), Global.GetBoost(boost.Event) or 1
                local offer = Event.GetBoostTier(boost, have, outside)
                if offer and num("Candy") >= offer.Price and Event.ApplyBoostTier(boost, have, offer, outside) then
                    if ask("Halloween Shop", 30, boost.Id .. ":" .. offer.Mult) then UI:log("Bought " .. offer.Title, "success") end
                end
            end
        end
    end)
end
tabGifts:addGroup("Good to Know", true):addLabel("Nothing in this hub ever spends Robux.")

-- === NUMBERS ON SCREEN ===
UI:loop(0.5, function()
    plan.set("plan", doing)
    local cash = stat("Cash")
    if cash == nil then return end
    local mult, maxed = multiplier()
    local left = world("EggMultiplierCountdown")
    local per = income()
    numbers.setMany({
        cash = "$" .. short(cash), income = per > 0 and "$" .. short(per * 60) or "...",
        chickens = short(num("TotalChickens")), held = short(num("Eggs")), queue = short(num("EggsProcessing")),
        mult = maxed and "MAX" or ("%.2fx"):format(mult) .. (left and " (" .. tostring(left) .. "s)" or ""),
    })
    local boost = stat("EggBoost")
    local running = type(boost) == "table" and (boost.TimeLeft or 0) > 0
    local locked, wait = obbyLocked(), obbyWait()
    obbyInfo.setMany({
        bonus = running and ("%sx, %s left"):format(tostring(boost.Multiplier), clock(boost.TimeLeft)) or "None",
        next = locked and "From Rebirth " .. locked or wait > 0 and "In " .. clock(wait) or "Ready",
    })
    local need = rebirthCost()
    if not need then return bar.set(100, "Highest rebirth") end
    local missing = need - cash
    bar.set(math.clamp(cash / need * 100, 0, 100), "$" .. short(need)
        .. (missing <= 0 and ", ready" or per > 0 and missing / per < 86400 and ", about " .. clock(missing / per) or ""))
end)

-- === MOVEMENT ===
local walk = tabMove:addGroup("Walk Speed", true)
local speedOn, speed, gameSpeed, speedHum = false, 32, nil, nil
local function human()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0 and hum or nil
end
local function normalSpeed()
    local hum = human()
    if hum and hum == speedHum and gameSpeed and hum.WalkSpeed == speed then hum.WalkSpeed = gameSpeed end
    gameSpeed, speedHum = nil, nil
end
walk:addToggle("Walk Speed", "The farm doesn't need this, it runs from anywhere.", false, function(v)
    if not v then normalSpeed() end
    speedOn = v
end, "speedOn")
walk:addSlider("Speed", "Normal is 16.", 16, 100, speed, function(v)
    if speedHum and speedHum.WalkSpeed == speed then speedHum.WalkSpeed = v end
    speed = v
end, { flag = "speed", typeMax = 250 })
UI:track(RunService.Heartbeat:Connect(function()
    if not speedOn then return end
    local hum = human()
    if not hum or hum.WalkSpeed == 0 then return end
    if hum ~= speedHum then speedHum, gameSpeed = hum, nil end
    if hum.WalkSpeed ~= speed then gameSpeed, hum.WalkSpeed = hum.WalkSpeed, speed end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    speedOn = false
end)

local trips = tabMove:addGroup("Go To", true)
trips:addButton("My Farm", "Puts you back on your own farm.", "Go", function()
    local plot = workspace:FindFirstChild("Plots") and workspace.Plots:FindFirstChild(LocalPlayer.Name)
    local spot = plot and plot:FindFirstChild("TpPart")
    if not (spot and human()) then return UI:notify("Can't go there", "Your farm has not loaded yet.", "warning") end
    LocalPlayer.Character:PivotTo(spot.CFrame)
end)

-- === TOOLS ===
local tools = tabTools:addGroup("Tools", true)
local antiAfk, reload, lastInput = true, false, os.clock()
tools:addToggle("Anti-AFK", "The game sends you to a new server after 15 minutes without a key press. This stops that.", true, function(v) antiAfk = v end, "antiAfk")
local function wiggle()
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
    lastInput = os.clock()
end
UI:track(UserInputService.InputBegan:Connect(function() lastInput = os.clock() end))
UI:track(LocalPlayer.Idled:Connect(function() if antiAfk then wiggle() end end))
UI:loop(30, function() if antiAfk and os.clock() - lastInput > 300 then wiggle() end end) -- the game counts by itself too
tools:addToggle("Start Again After a Hop", "Turn on if this hub is not in your executor's AutoExec folder.", false, function(v) reload = v end, "reload")
local function travel(how, opts)
    local ok, src = pcall(download, HOP_URL)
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
tools:addButton("Default Hub", "Opens next to this one: auto-rejoin, staff alerts, FPS limit and more.", "Open", function()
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

UI:onUnload(function() for flag in pairs(on) do on[flag] = false end end) -- a loop that is waiting for the server stops too

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
