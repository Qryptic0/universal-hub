-- Noob Incremental hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (read from its own scripts on 2026-12-25, unless it says "live"):
--   Every action is ReplicatedStorage.__Net.MainRemote:FireServer(action, ...). Your progress is mirrored as values under
--   LocalPlayer: CURRENCIES.<name>.Amount["1"] is what you have and ["2"] what you ever got, UPGRADES, UPGRADE_TREES,
--   UI_UPGRADE_TREE (the Prism tree), GINGERBREAD_UI_UPGRADE_TREE, FEATURES and SIMPLE_VALUES.
--   Amounts are texts such as "2.95e11" and go past 1e45000, so this hub calculates with their log10.
--   Prices, limits and effects come from Shared.Modules (Upgrades, UpgradeTrees, UIUpgradeTree, Noobs, Prestiges, ...).
--   applyBoost(profile, ...) of an upgrade says what it helps: it is called with a made-up profile that writes that down.
--   Live: buying works from anywhere (tried with a noob level). Standing on the rune spot rolls (5 runes cost 5 x the price), standing on the fire
--   button gives fire. Both stop when you walk away.
--   Rebirth: Oof / 10,000 x your Rebirth multiplier, resets Oof, Oof upgrades and noobs. Blaze: the same with Fire / 100,000.
--   Tycoon reset: costs Cash, x5 for good, resets the tycoon, Cash and Cash upgrades. Prestige: costs Oof. The game does not
--   say what it resets.
--   Max on a board or a noob buys levels until the money or the levels run out (from the module for the Prism tree, which only
--   does that with the setting "Max UI Tree Upg."). ToggleSetting(name) flips a setting.
--   The first level of a noob, tycoon parts and snow noobs are bought by standing on their pad.
--   Event: snow blocks are dug with DigChristmasSnow(column) from at most 20 studs away and sold at a cannon.
--   Gifts go from the sleigh to eight houses, from bell level 15.
-- Left alone on purpose: everything of Cmdr and the admin panel, everything for Robux or Tickets, chests, potions, dice, the
--   missed calendar days (they cost Tickets), old events, and the resets of the Christmas event.
--   Tree nodes in the world are clicked from at most 36 studs away and only exist near you. From the Christmas event the server
--   refused them, so the hub walks there first.
-- Tried live (2026-12-25, Prestige 2): one minute of Smart Buying from the Christmas event. A Fire upgrade and two Prism levels
--   with one press were bought, both tree nodes were refused, the Prism setting went back. Before that (Prestige 1 and 2): one noob level from afar, the rune spot, the fire button, and this window with its
--   buying plan while sending was blocked. Not tried live: Max on boards and noobs, walking to a tree, every reset, and all other places.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.14/library.lua"))()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = game:GetService("Players").LocalPlayer

local UI = CoolGUI.new({
    title        = "Noob Incremental",
    subtitle     = "Yoki",
    version      = "v1.4",
    glyph        = "N",
    theme        = "obsidian",
    configFolder = "NoobIncremental",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)
local on = kit.on

local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabHome = UI:addTab("Overview", catMain, { icon = "home" })
local tabBuy = UI:addTab("Buying", catMain, { icon = "coin" })
local tabReset = UI:addTab("Resets", catMain, { icon = "star" })
local tabWork = UI:addTab("Places", catWorld, { icon = "map" })
local tabXmas = UI:addTab("Christmas", catWorld, { icon = "gift" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === NUMBERS === as log10, because they do not fit in a normal number
local ZERO = -math.huge
local function lg(v)
    if type(v) == "table" then -- { 2.5, 31 }
        local m = tonumber(v[1]) or 0
        return m > 0 and math.log10(m) + (tonumber(v[2]) or 0) or ZERO
    elseif type(v) == "string" then
        local m, e = v:match("^%s*([%d%.]+)[eE]([%+%-]?%d+)%s*$")
        m = tonumber(m or v) or 0
        return m > 0 and math.log10(m) + (tonumber(e) or 0) or ZERO
    end
    return type(v) == "number" and v > 0 and math.log10(v) or ZERO
end
local function plus(a, b)
    if a < b then a, b = b, a end
    return b == ZERO and a or a + math.log10(1 + 10 ^ (b - a))
end
local function minus(a, b)
    if b == ZERO then return a end
    return a <= b and ZERO or a + math.log10(1 - 10 ^ (b - a))
end
local NAMES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No" }
local function short(l)
    if l == ZERO then return "0" end
    if l < 3 then return (("%.1f"):format(10 ^ l):gsub("%.0$", "")) end
    local group = math.floor(l / 3 + 1e-9)
    if NAMES[group] then return ("%.2f%s"):format(10 ^ (l - group * 3), NAMES[group]) end
    local whole = math.floor(l)
    return ("%.2fe%d"):format(10 ^ (l - whole), whole)
end
local function clock(seconds)
    if seconds ~= seconds or seconds > 86400 then return "more than a day" end
    if seconds < 60 then return ("%ds"):format(math.max(1, seconds)) end
    if seconds < 3600 then return ("%dm %ds"):format(seconds // 60, seconds % 60) end
    return ("%dh %dm"):format(seconds // 3600, seconds % 3600 // 60)
end

-- === THE GAME ===
local function value(...)
    local at = LocalPlayer
    for _, name in ipairs({ ... }) do
        at = at and at:FindFirstChild(tostring(name))
    end
    if not at or at.ClassName == "Folder" then return nil end
    return at.Value
end
local function num(...) return tonumber(value(...)) or 0 end
local function have(currency) return lg(value("CURRENCIES", currency, "Amount", "1")) end
local function ever(currency) return lg(value("CURRENCIES", currency, "Amount", "2")) end
local function times(currency) return value("CURRENCIES", currency, "TotalMultiplier") end
local function prestige() return num("FEATURES", "PrestigeAmount") end
local function send(...)
    local net = ReplicatedStorage:FindFirstChild("__Net")
    local remote = net and net:FindFirstChild("MainRemote")
    if not remote then error("the game's remote is gone", 0) end
    remote:FireServer(...)
end
-- The game's own functions run in a thread of their own: a thread that called one may not touch the window any more
local function outside(fn, ...)
    local got
    task.spawn(function(...) got = table.pack(pcall(fn, ...)) end, ...)
    if not got then error("the game's function did not answer", 0) end
    if not got[1] then error(got[2], 0) end
    return table.unpack(got, 2, got.n)
end
local loaded = {}
local function module(...) -- a module of the game, or nil
    local path = table.concat({ ... }, ".")
    if loaded[path] then return loaded[path] end
    local at = ReplicatedStorage:FindFirstChild("Shared")
    at = at and at:FindFirstChild("Modules")
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    if not at then return nil end
    local identity = env.setthreadidentity
    task.spawn(function()
        if identity then pcall(identity, 2) end
        local ok, got = pcall(require, at)
        if identity then pcall(identity, 8) end
        if ok then loaded[path] = got end
    end)
    return loaded[path]
end
local function need(...)
    return module(...) or error("the game's " .. table.concat({ ... }, " ") .. " script can't be read", 0)
end
local function unlocked(key) -- a feature that a prestige unlocks
    local list = module("Prestiges")
    local at = list and list.Unlocks and list.Unlocks[key]
    return at == nil or prestige() >= at
end
local function shown(name) -- "MoreOofBonus" -> "More Oof Bonus"
    return (name:gsub("_", " "):gsub("(%l)(%u)", "%1 %2"))
end

-- === WHAT YOU EARN === per second as log10, from the total that spending does not lower
local income = {}
local last = {} -- currency or reset -> when it was last done
local function rate(currency)
    local r = income[currency]
    return r and r.per or ZERO
end
local WATCHED = { "Oof", "Rebirth", "Fire", "Blaze", "Cash", "Prism", "Snow", "Jingles", "Gifts" }
local function measure()
    local now = os.clock()
    for _, name in ipairs(WATCHED) do
        local total, r = ever(name), income[name]
        if not r or total < r.total then
            income[name] = { total = total, at = now, per = ZERO }
        elseif now - r.at >= 3 then
            local per = minus(total, r.total) - math.log10(now - r.at)
            -- up at once, down slowly: currencies come in bursts
            if now - (last[name] or -99) > 5 then r.per = per >= r.per and per or plus(per - 0.6, r.per - 0.125) end -- not what a reset gave
            r.total, r.at = total, now
        end
    end
end
local function watch(name)
    if not table.find(WATCHED, name) then table.insert(WATCHED, name) end
end
local function wait4(currency, price) -- seconds until you have this much
    local missing = minus(price, have(currency))
    if missing == ZERO then return 0 end
    local per = rate(currency)
    return per == ZERO and math.huge or 10 ^ math.min(missing - per, 300)
end

-- === WHAT TO BUY ===
-- How much a currency matters. Everything pays back in Oof in the end, because prestiges cost Oof
local MATTERS = {
    Oof = 1, NoobsSpeed = 1, Prism = 0.8, PrismSpeed = 0.8, Rebirth = 0.7, Fire = 0.6, Cash = 0.6, Blaze = 0.5, RuneBulk = 0.5,
    RuneLuck = 0.5, RuneSpeed = 0.5, TierLuck = 0.4, TierBulk = 0.4, Snow = 0.7, Jingles = 0.7, SnowBagCapacity = 0.5,
    ChristmasShovelDamage = 0.7, Gifts = 0.6, WalkSpeed = 0.02,
}
local XMAS = { Snow = true, Jingles = true, Gifts = true, Steam = true, Gears = true, Gingerbread = true }
local OLD = { -- events that are over
    SpookyOof = true, DarkMagic = true, Sweets = true, Spells = true, Pumpkin = true, Ghost = true, CandyCorn = true,
    TurkeyOof = true, Feathers = true, Pies = true, Goals = true,
}
local OLD_TREES = { HalloweenTree = true, SecondHalloweenTree = true, ThanksgivingTree = true }
local UNKNOWN = 0.12 -- opens something new, or its effect can't be read: about as good as x1.3

-- Calls apply with a made-up profile and returns what it sets: { Oof = 6 }, { RuneBulk = 2 (added) }
local function effects(apply)
    local mul, add = {}, {}
    local profile = { currency = function(name)
        return setmetatable({}, { __index = function(_, method)
            return function(_, _, amount) (method == "SetAdd" and add or mul)[name] = amount end
        end })
    end }
    pcall(apply, profile)
    return mul, add
end
-- How much better it gets from "before" to "after", in powers of ten
local function helps(currency, before, after)
    local mul0, add0 = {}, {}
    if before then mul0, add0 = effects(before) end
    local mul, add = effects(after)
    local total, known = 0, false
    local function count(name, better)
        if better ~= better or math.abs(better) == math.huge then return end
        known = true
        local weight = name == currency and 1 or MATTERS[name] or 0.4
        local bonus = name:match("Speed$") or name:match("Luck$") or name:match("Bulk$") or name:match("Capacity$") or name:match("Damage$")
        if not bonus and ever(name) == ZERO then weight = math.min(weight, 0.1) end -- you don't use that currency yet
        total += math.min(math.abs(better), 6) * weight -- speeds are waiting times, so lower is better
    end
    for name, amount in pairs(mul) do count(name, lg(amount) - (mul0[name] and lg(mul0[name]) or 0)) end
    for name, amount in pairs(add) do
        local now = lg(times(name) or 1)
        count(name, plus(math.max(now, 0), minus(lg(amount), lg(add0[name] or 0))) - math.max(now, 0))
    end
    return known and math.max(total, 1e-4) or UNKNOWN
end

local spare = {} -- currencies the user wants to keep
local broken = {} -- item -> { level, tries, till }: the server did not sell it
local function offer(list, item)
    if item.price == math.huge or item.price ~= item.price then return end
    local bad = broken[item.id]
    if bad and bad.till > os.clock() then return end
    item.score = item.price - math.log10(item.help) -- the price of one step of help
    list[item.pay] = list[item.pay] or {}
    table.insert(list[item.pay], item)
end
local function rich(currency) return not OLD[currency] and not spare[currency] and have(currency) ~= ZERO end

local function boards(list, only) -- only: one currency, also when its switch is off
    local ups, realms = need("Upgrades"), module("Realms")
    for kind, items in pairs(ups.List) do
        local wanted = XMAS[kind] and on.xmasBuy or not XMAS[kind] and on.autoBuy
        if only then wanted = kind == only end
        if wanted and rich(kind) then
            local key = ups.TypeBoardUnlocks and ups.TypeBoardUnlocks[kind] or ups.TypeUnlocks and ups.TypeUnlocks[kind]
            local realmKey, custom = ups.TypeRealmUnlocks and ups.TypeRealmUnlocks[kind], ups.TypeCustomUnlocks and ups.TypeCustomUnlocks[kind]
            local open = (not key or unlocked(key))
                and (not realmKey or not realms or realms.isUnlocked(LocalPlayer, realmKey))
                and (not custom or not custom.check or custom.check(LocalPlayer) == true)
            for name, up in pairs(open and items or {}) do
                pcall(function()
                    if up.unlock and not up.unlock(LocalPlayer) then return end
                    local level, most = num("UPGRADES", kind, name), tonumber(up.max(LocalPlayer)) or 0
                    if level >= most then return end
                    offer(list, {
                        id = kind .. "/" .. name, name = up.title or shown(name), pay = kind, price = lg(up.cost(level + 1)), level = level, left = most - level, max = true,
                        cost = up.cost, now = function() return num("UPGRADES", kind, name) end,
                        help = up.applyBoost and helps(kind, level > 0 and function(p) up.applyBoost(p, up.boost(level)) end, function(p) up.applyBoost(p, up.boost(level + 1)) end) or UNKNOWN,
                        buy = function(max) send(max and "UpgradeUpgradeMax" or "UpgradeUpgrade", kind, name) end,
                    })
                end)
            end
        end
    end
end

local function noobs(list)
    local all, total, rows = need("Noobs").List, ZERO, {}
    for name, noob in pairs(all) do
        if value("FEATURES", "NOOBS", name, "Unlocked") == true and noob.noobPrice and noob.oofGeneration then
            pcall(function()
                local level = num("FEATURES", "NOOBS", name, "Level")
                local wait = math.max(num("FEATURES", "NOOBS", name, "_cooldown"), 0.05)
                local pay = noob.currency or "Oof"
                local now = lg(noob.oofGeneration(level)) - math.log10(wait)
                if pay == "Oof" then total = plus(total, now) end
                table.insert(rows, { name = name, noob = noob, level = level, pay = pay, now = now, after = lg(noob.oofGeneration(level + 1)) - math.log10(wait) })
            end)
        end
    end
    for _, r in ipairs(rows) do
        if rich(r.pay) then
            pcall(function()
                local rest = minus(total, r.now)
                offer(list, {
                    id = "Noob/" .. r.name, name = r.name .. " Noob", pay = r.pay, price = lg(r.noob.noobPrice(r.level + 1)), level = r.level, left = math.huge, max = unlocked("BuyMaxNoobs"),
                    cost = r.noob.noobPrice, now = function() return num("FEATURES", "NOOBS", r.name, "Level") end,
                    help = math.max(plus(rest, r.after) - total, 1e-4),
                    buy = function(max) send(max and "UpgradeNoobMax" or "UpgradeNoob", r.name) end,
                })
            end)
        end
    end
end

local function trees(list, only)
    local all, realms = need("UpgradeTrees"), module("Realms")
    for tree, nodes in pairs(all.List) do
        local lock = all.TreeUnlocks and all.TreeUnlocks[tree]
        local xmas = tree == "ChristmasTree"
        local open = not OLD_TREES[tree] and (xmas and on.xmasBuy and unlocked("Christmas") or not xmas and (on.autoTree or only ~= nil))
        if open and type(lock) == "table" then
            open = num("UI_UPGRADE_TREE", lock.uiNode) >= 1
        elseif open and lock then
            open = unlocked(lock) and (not realms or realms.isUnlocked(LocalPlayer, lock))
        end
        for name, node in pairs(open and nodes or {}) do
            pcall(function()
                local pay = node.cost and node.cost.type
                if not pay or only and pay ~= only or not rich(pay) then return end
                local level, most = num("UPGRADE_TREES", tree, name), node.maxLevel or 1
                if level >= most then return end
                for _, before in ipairs(all.getRequiredUpgradesForOneUpgrade(tree, name) or {}) do
                    if num("UPGRADE_TREES", tree, before[1]) < (tonumber(before[2]) or 1) then return end
                end
                for _, extra in ipairs(node.extraRequires or {}) do
                    if extra.type ~= "prestige" or prestige() < extra.level then return end
                end
                local cost = node.cost.cost
                if type(cost) == "function" then cost = cost(level + 1) end
                local boost = node.boost
                if type(boost) == "function" then boost = boost(level + 1) end
                offer(list, {
                    id = tree .. "/" .. name, name = node.title or shown(name), pay = pay, price = lg(cost), level = level, left = 1, tree = tree, node = name,
                    now = function() return num("UPGRADE_TREES", tree, name) end,
                    help = math.max(node.applyBoost and helps(pay, nil, function(p) node.applyBoost(p, true, boost) end) or 0, UNKNOWN),
                    buy = function() send("PurchaseUpgradeTreeNode", tree, name) end,
                })
            end)
        end
    end
end

-- The Prism tree and the Gingerbread tree: a node opens when one node before it is bought
local function screenTree(list, tree, folder, action, prefix)
    local parents, needs = {}, {}
    for name, node in pairs(tree.Nodes) do
        for _, child in pairs(node.unlocks or {}) do
            parents[child] = parents[child] or {}
            table.insert(parents[child], name)
        end
    end
    local function needed(name, seen) -- a prestige that a node asks for also counts for every node after it
        if needs[name] then return needs[name] end
        if seen[name] or not tree.Nodes[name] then return 0 end
        seen[name] = true
        local most = tree.Nodes[name].requiredPrestige
        if not most then
            most = 0
            for _, before in ipairs(parents[name] or {}) do most = math.max(most, needed(before, seen)) end
        end
        needs[name] = most
        return most
    end
    for name, node in pairs(tree.Nodes) do
        pcall(function()
            local level, most = num(folder, name), node.maxLevel or 1
            if level >= most or prestige() < needed(name, {}) then return end
            local open = parents[name] == nil
            for _, before in ipairs(parents[name] or {}) do open = open or num(folder, before) >= 1 end
            local pay = node.cost and node.cost.type
            if not open or not pay or spare[pay] then return end
            local price = lg(node.getCost(level))
            if price ~= ZERO and not rich(pay) then return end
            offer(list, {
                id = prefix .. name, name = node.title or shown(name), pay = pay, price = price, level = level, left = most - level,
                cost = function(to) return node.getCost(to - 1) end, always = value("EXTRA", "SETTINGS", "Max UI Tree Upg.") == true,
                now = function() return num(folder, name) end,
                help = price == ZERO and 1 or helps(pay, level > 0 and function(p) node.applyBoost(p, true, node.boost(level)) end, function(p) node.applyBoost(p, true, node.boost(level + 1)) end),
                buy = function() send(action, name) end,
            })
        end)
    end
end

local function elfShop(list) -- the next shovel and the next bag
    local snow = need("Christmas", "ChristmasSnow")
    for _, shop in ipairs({ { "Shovel", snow.Shovels, "BuyChristmasShovel", 0.4 }, { "Bag", snow.Bags, "BuyChristmasBag", 0.5 } }) do
        local owned = math.max(1, num("FEATURES", "CHRISTMAS_SNOW", shop[1]))
        local thing = shop[2][owned + 1]
        if thing and rich("Jingles") then
            offer(list, {
                id = "Elf/" .. shop[1], name = thing.name, pay = "Jingles", price = lg(thing.cost), level = owned, left = 1, help = shop[4],
                now = function() return num("FEATURES", "CHRISTMAS_SNOW", shop[1]) end,
                buy = function() send(shop[3], owned + 1) end,
            })
        end
    end
end

local problems = {}
local function part(name, fn, ...) -- one part of the game that changed should not stop the rest
    local ok, why = pcall(fn, ...)
    if not ok and problems[name] ~= why then UI:log(name .. ": " .. tostring(why), "warning") end
    problems[name] = not ok and why or nil
    return ok
end
local function offers() -- { Oof = { best first }, ... }
    local list = {}
    if on.autoBuy or on.xmasBuy then part("Upgrade boards", outside, boards, list) end
    if on.autoNoobs then part("Noobs", outside, noobs, list) end
    if on.autoTree or on.xmasBuy then part("Trees", outside, trees, list) end
    if on.autoPrism then part("Prism tree", outside, screenTree, list, need("UIUpgradeTree"), "UI_UPGRADE_TREE", "BuyUITreeNode", "Prism/") end
    if on.xmasBuy and unlocked("Christmas") then
        part("Elf shop", outside, elfShop, list)
        local ginger = module("Christmas", "UIGingerbreadTree")
        if ginger and num("FEATURES", "CHRISTMAS_SPIRIT", "Level") >= (ginger.RequiredSpiritLevel or 1) then
            part("Gingerbread tree", outside, screenTree, list, ginger, "GINGERBREAD_UI_UPGRADE_TREE", "BuyGingerbreadUITreeNode", "Ginger/")
        end
    end
    for currency, items in pairs(list) do
        watch(currency)
        table.sort(items, function(a, b) return a.score < b.score end)
    end
    return list
end

-- === THE OVERVIEW ===
local home = tabHome:addGroup("Doing Now", true)
local info = home:addStatGrid({
    { id = "place", label = "Your character", value = "Free" },
    { id = "saving", label = "Saving for", value = "Nothing" },
    { id = "bought", label = "Last bought", value = "Nothing yet" },
    { id = "rebirth", label = "Rebirth", value = "Off" },
    { id = "prestige", label = "Prestige", value = "Off" },
    { id = "other", label = "Other resets", value = "Off" },
}, 1)
local numbers = tabHome:addGroup("Earning per Second", true):addStatGrid({
    { id = "Oof", label = "Oof", value = "0" }, { id = "Rebirth", label = "Rebirth", value = "0" },
    { id = "Fire", label = "Fire", value = "0" }, { id = "Prism", label = "Prism", value = "0" },
    { id = "Cash", label = "Cash", value = "0" }, { id = "Snow", label = "Snow", value = "0" },
}, 2)
UI:loop(1, function()
    measure()
    for _, name in ipairs({ "Oof", "Rebirth", "Fire", "Prism", "Cash", "Snow" }) do numbers.set(name, short(rate(name))) end
end)

-- === BUYING ===
local plan = {} -- currency -> what you are saving for
local bought = 0
local function prestigePrice() -- of the next prestige, or nil
    local list = module("Prestiges")
    local nextOne = list and list.List and list.List[prestige() + 1]
    return nextOne and nextOne.cost and lg(nextOne.cost.cost)
end
local aim = {} -- Oof or Fire -> how much a reset needs to pay off, and which one
local waiting = {} -- item -> what was asked for, to see whether the server sold it
local function settle()
    for id, ask in pairs(waiting) do
        if ask.item.now() > ask.item.level then
            broken[id], waiting[id] = nil, nil
            bought += 1
            info.set("bought", ("%s, level %d"):format(ask.item.name, ask.item.now()))
        elseif os.clock() - ask.at > 3 then
            waiting[id] = nil
            local bad = broken[id] or { tries = 0, till = 0 }
            bad.tries += 1
            if bad.tries >= 3 then
                bad.tries, bad.till = 0, os.clock() + 120
                UI:log(ask.item.name .. " could not be bought. Trying again in 2 minutes.", "warning")
            end
            broken[id] = bad
        end
    end
end
-- The game's Max buys one thing until your money or its levels run out. So first work out what that would do.
-- Returns "max", or how many single levels to buy (0: leave it)
local function amount(item, money, cap, rival)
    if item.price > cap then return 0 end
    if item.left <= 1 or not item.cost then return 1 end
    local levels, good, sum, final = 0, 0, ZERO, ZERO
    local worthTo = rival and math.max(rival.score + 0.3, item.score) or math.huge -- up to where the next best thing is a better buy
    pcall(outside, function()
        for level = item.level + 1, item.level + math.min(item.left, 500) do
            local price = lg(item.cost(level))
            local after = plus(sum, price)
            if after > money then break end
            levels, sum, final = levels + 1, after, price
            if after <= cap and price - math.log10(item.help) <= worthTo then good = levels end
        end
    end)
    local cheap = sum <= money - 1 -- all of it together costs under a tenth of what you have
    local fine = levels > 0 and sum <= cap and (cheap or good > 20 or final - math.log10(item.help) <= worthTo + 0.7) -- a little too far is fine, one press is quicker
    if item.always then return (fine or cap == math.huge) and "max" or 0 end -- one click buys as many as you can pay; the best one never waits for that
    if fine and levels > 1 and item.max then return "max", sum end
    return math.clamp(good, 1, 5)
end
-- Tree nodes are bought by clicking them, so from close by. This says where to go for one
local visit = { can = function() return false end } -- main / xmas -> the node to walk to; can() is set below, with the places
local function treeSpot(item) -- where it is, and whether that is the node itself (nodes load when you come closer)
    local folder = workspace:FindFirstChild("__GAME_CONTENT")
    folder = folder and folder:FindFirstChild("UpgradeTree")
    folder = folder and folder:FindFirstChild(item.tree)
    local node = folder and folder:FindFirstChild(item.node)
    if node then return node:GetPivot().Position, true end
    node = folder and folder:FindFirstChildWhichIsA("Model")
    if node then return node:GetPivot().Position, false end
    if item.tree == "StarterTree" or item.tree == "TycoonTree" or item.tree == "FarmTree" then return Vector3.new(1008, 15, -789), false end
end
local spree -- for requests: at most this many per second
local function shop()
    settle()
    plan = {}
    local list, saving = offers(), {}
    local goal = on.autoPrestige and prestigePrice()
    spree, visit.main, visit.xmas, visit.wait = 12, nil, nil, nil
    for currency, items in pairs(list) do
        local money, best = have(currency), items[1]
        local limit, canPay = math.huge, best.price <= money
        if currency == "Oof" and goal and wait4("Oof", goal) < 180 then -- almost there: only what costs next to nothing
            limit = goal - 1.7
            plan.Oof = { name = "Prestige " .. prestige() + 1, price = goal }
        elseif aim[currency] and wait4(currency, aim[currency].price) < 60 then
            limit = aim[currency].price - 1
            plan[currency] = aim[currency]
        end
        for i, item in ipairs(items) do
            if spree <= 0 then break end
            if item.price <= money and item.price <= limit and not waiting[item.id] then
                -- While saving for something better, cheap things go on. The longer the wait, the more they may cost
                local share = math.huge
                if item ~= best then share = canPay and math.max(best.price - 1, money - 1.3) or best.price - (wait4(currency, best.price) > 120 and 0.6 or 1.3) end
                local rival = best
                if item == best then rival = items[i + 1] end
                local many, sum
                local spot, exact
                if item.tree and item.price <= share then spot, exact = treeSpot(item) end
                local _, _, root = kit.parts()
                if item.tree and item.price <= share and not (exact and root and (root.Position - spot).Magnitude < 25) then
                    many = 0
                    local side = item.tree == "ChristmasTree" and "xmas" or "main"
                    if spot and visit.can(side) then
                        visit[side] = visit[side] or item
                        money = minus(money, item.price) -- keep it for when you are there
                    else
                        visit.wait = visit.wait or item.name
                    end
                else
                    many, sum = amount(item, money, math.min(share, limit), rival)
                end
                for step = 1, many == "max" and 1 or many do
                    if not pcall(item.buy, many == "max") then break end
                    waiting[item.id] = { item = item, at = os.clock() }
                    money = minus(money, sum or item.cost and step > 1 and lg(outside(item.cost, item.level + step)) or item.price)
                    spree -= 1
                    if spree <= 0 then break end
                end
                if item == best and item.left <= 1 then -- that one is finished: the next is the best now
                    best = items[i + 1]
                    if not best then break end
                    canPay = best.price <= money
                end
            end
        end
        if not plan[currency] and best and best.price > money then plan[currency] = best end
        if plan[currency] then
            local left = wait4(currency, plan[currency].price)
            table.insert(saving, { left = left, text = ("%s (%s %s%s)"):format(plan[currency].name, short(plan[currency].price), shown(currency), left < 86400 and ", " .. clock(left) or "") })
        end
    end
    table.sort(saving, function(a, b) return a.left < b.left end)
    local text = {}
    for i = 1, math.min(3, #saving) do text[i] = saving[i].text end
    info.set("saving", #text > 0 and table.concat(text, "\n") or next(list) and "Buying the best one now" or "Nothing useful to buy yet")
end
local BUYERS = { "autoBuy", "autoNoobs", "autoTree", "autoPrism", "xmasBuy" }
local buying = false
UI:loop(1, function() -- one loop for all buying switches, so they don't spend each other's money
    local any = false
    for _, flag in ipairs(BUYERS) do any = any or on[flag] end
    if not any then
        visit.main, visit.xmas, visit.wait = nil, nil, nil
        if buying then buying, plan = false, {} info.set("saving", "Nothing") end
        return
    end
    buying = true
    part("Buying", shop)
end)

local smart = tabBuy:addGroup("Smart Buying", true)
smart:addLabel("Buys what helps most for its price, as many levels at once as makes sense, and saves up when something better is close. Skips what you have not unlocked.")
kit.toggle(smart, "Upgrade Boards", "Oof, Rebirth, Fire, Blaze, Cash and every board you unlock later.", "autoBuy", false)
kit.toggle(smart, "Noobs", "Levels up your noobs. Walks to the pad of a new noob when you can pay for it.", "autoNoobs", false)
kit.toggle(smart, "Upgrade Trees", "The trees in the world, such as the Starter and Tycoon tree. Walks to them, because you can only buy there.", "autoTree", false)
local prismRow = kit.toggle(smart, "Prism Tree", "Spends your Prism on the tree on your screen.", "autoPrism", false)
UI:foldUnder(prismRow, kit.toggle(smart, "Many Levels at Once", "Switches on the game's own setting \"Max UI Tree Upg.\" while the hub buys there, and off again afterwards.", "treeMax", true))
do
    local mine, asked = false, 0
    local function set(is) -- the request flips the setting, so look first
        if value("EXTRA", "SETTINGS", "Max UI Tree Upg.") ~= not is or os.clock() - asked < 3 then return false end
        asked = os.clock()
        return (pcall(send, "ToggleSetting", "Max UI Tree Upg."))
    end
    UI:loop(1, function()
        if on.treeMax and (on.autoPrism or on.xmasBuy) then
            if set(true) then mine = true end
        elseif mine and (set(false) or value("EXTRA", "SETTINGS", "Max UI Tree Upg.") == false) then
            mine = false
        end
    end)
    UI:onUnload(function()
        asked = 0
        if mine then set(false) end
    end)
end
smart:addMultiDropdown("Never Spend", "The hub does not buy anything with these.", { "Oof", "Rebirth", "Fire", "Blaze", "Cash", "Prism", "Snow", "Jingles", "Gifts" }, {}, function(picked)
    spare = {}
    for _, name in ipairs(picked) do spare[name] = true end
end, "neverSpend")

local works = tabBuy:addGroup("Factories", true)
kit.toggle(works, "Auto Factories", "From Prestige 4. Buys factories and merges them. Buys one at a time while you save Cash for an upgrade.", "autoFactories", false)
kit.auto("autoFactories", 3, function()
    if not unlocked("Factories") then return end
    local all = need("Factories")
    if not spare.Cash and lg(outside(all.Tiers[1].cost, num("FEATURES", "FACTORIES", "_rate_1"))) <= have("Cash") - 0.7 then
        if plan.Cash then send("BuyFactory") else send("BuyFactory", true) end -- the maximum when no upgrade needs your Cash
    end
    for tier = 1, #all.Tiers - 1 do
        local above = all.Tiers[tier + 1]
        local node = above.requiredUITreeNode
        -- the game keeps your best boosts while "Lock Max Stats" is on, so merging costs nothing then
        if value("FEATURES", "FACTORIES", "_lockMaxStats") ~= false and lg(value("FEATURES", "FACTORIES", tier)) >= math.log10(all.MergeCount or 5)
            and (not node or num("UI_UPGRADE_TREE", node) >= 1) then
            send("MergeFactory", tier, true)
        end
    end
end)

local free = tabBuy:addGroup("Free Rewards", true)
kit.toggle(free, "Claim Quests", "Claims daily and weekly quests when they are done.", "autoQuests", false)
kit.auto("autoQuests", 5, function()
    for _, period in ipairs({ "Daily", "Weekly" }) do
        local features = LocalPlayer:FindFirstChild("FEATURES")
        local quests = features and features:FindFirstChild("QUESTS")
        quests = quests and quests:FindFirstChild(period)
        quests = quests and quests:FindFirstChild("Quests")
        for _, quest in ipairs(quests and quests:GetChildren() or {}) do
            local goal = lg(value("FEATURES", "QUESTS", period, "Quests", quest.Name, "Goal"))
            if goal ~= ZERO and value("FEATURES", "QUESTS", period, "Quests", quest.Name, "Claimed") == false
                and lg(value("FEATURES", "QUESTS", period, "Quests", quest.Name, "Progress")) >= goal then
                send("ClaimQuest", period, quest.Name)
            end
        end
    end
end)
kit.toggle(free, "Claim Christmas Calendar", "Today and yesterday are free. Never buys missed days, because those cost Tickets.", "autoCalendar", false)
kit.auto("autoCalendar", 10, function()
    if not unlocked("Christmas") then return end
    local calendar = need("Christmas", "XmasCalendar")
    local today = outside(calendar.GetCurrentDay)
    for day = math.max(1, today - 1), today do
        if value("FEATURES", "XMAS_CALENDAR", "Claimed", "Day" .. day) == false and outside(calendar.IsClaimableDay, day) == true then
            send("ClaimXmasCalendarDay", "Day" .. day)
        end
    end
end)

-- === RESETS ===
local worth = 100 -- percent
local function dear(currency) -- the cheapest thing you still want from this currency, as log10
    local list, low = {}, nil
    part("Upgrade boards", outside, boards, list, currency)
    part("Trees", outside, trees, list, currency)
    for _, item in ipairs(list[currency] or {}) do
        if not low or item.price < low then low = item.price end
    end
    return low
end
-- Rebirth and Blaze work the same: hand in one currency, get another. Returns whether it pays off, and why
local function pays(from, to, price)
    local got = have(from)
    aim[from] = nil
    if got < price then return false, ("Needs %s %s"):format(short(price), from) end
    local gain, held = got - price + lg(times(to) or 1), have(to)
    local text = ("Gives %s now"):format(short(gain))
    local goal = prestigePrice()
    if from == "Oof" and on.autoPrestige and goal and wait4("Oof", goal) < 180 then return false, "Waiting: the next prestige is close" end
    if unlocked(to .. "Passive") and rate(to) ~= ZERO and rate(to) + math.log10(60) >= gain then return false, text .. ". Waiting: you earn that in a minute anyway" end
    local cheapest = held ~= ZERO and dear(to)
    if cheapest then
        local gives = math.max(held + math.log10(worth / 100), minus(cheapest, held)) -- the gain that is worth it
        aim[from] = { name = to == "Rebirth" and "Rebirth" or "the Blaze reset", price = gives + price - lg(times(to) or 1) }
    end
    if held ~= ZERO and gain < held + math.log10(worth / 100) then return false, text .. ". Waiting until that is " .. worth .. "% of what you have" end
    if held ~= ZERO then -- without any of it yet, the first one is always worth it
        if not cheapest then return false, text .. ". Waiting: nothing left to buy with it" end
        if plus(gain, held) < cheapest then return false, text .. (". Waiting: the next upgrade costs %s"):format(short(cheapest)) end
    end
    if rate(from) + 1 >= got then return false, text .. ". Waiting: it still doubles every few seconds" end
    if os.clock() - (last[to] or -99) < 15 then return false, text end
    return true, text
end
local resets = tabReset:addGroup("Smart Resets", true)
resets:addLabel("These reset part of your progress, like the boards in the game. They wait until it pays off.")
kit.toggle(resets, "Auto Rebirth", "Resets Oof, Oof upgrades and noobs for Rebirths, when that buys you something new.", "autoRebirth", false, function(is)
    if not is then aim.Oof = nil info.set("rebirth", "Off") end
end)
kit.auto("autoRebirth", 2, function()
    local go, why = pays("Oof", "Rebirth", 4)
    info.set("rebirth", go and "Doing it now" or why)
    if go then
        last.Rebirth = os.clock()
        send("Rebirth")
        UI:log("Rebirth. " .. why)
    end
end)
kit.toggle(resets, "Auto Blaze", "From Prestige 2. Resets Fire and Fire upgrades for Blaze.", "autoBlaze", false, function(is)
    if not is then aim.Fire = nil end
end)
kit.toggle(resets, "Auto Prestige", "Spends Oof on the next prestige as soon as you can pay it. The game does not say what it resets.", "autoPrestige", false, function(is)
    if not is then info.set("prestige", "Off") end
end)
kit.auto("autoPrestige", 1, function()
    local price = prestigePrice()
    if not price then
        info.set("prestige", module("Prestiges") and "You have them all" or "The game changed: prices can't be read")
        return
    end
    local left = wait4("Oof", price)
    if left > 0 then
        info.set("prestige", ("Next costs %s Oof%s"):format(short(price), left < 86400 and ", in about " .. clock(left) or ""))
    elseif os.clock() - (last.Prestige or -99) > 5 then
        last.Prestige = os.clock()
        info.set("prestige", "Doing it now")
        send("Prestige")
        UI:log("Prestige " .. prestige() + 1)
    end
end)
kit.toggle(resets, "Auto Tycoon Reset", "From Prestige 3. Resets the tycoon, Cash and Cash upgrades for x5 Cash that stays.", "autoTycoonReset", false)
resets:addSlider("Worth It From", "Rebirth and Blaze wait until they give this much of what you already have.", 10, 1000, worth, function(v) worth = v end, { step = 10, suffix = "%", flag = "resetWorth" })
local others = {}
UI:loop(1, function()
    local text = {}
    for _, flag in ipairs({ "autoBlaze", "autoTycoonReset" }) do
        if on[flag] and others[flag] then table.insert(text, others[flag]) end
    end
    info.set("other", #text > 0 and table.concat(text, "\n") or "Off")
end)
kit.auto("autoBlaze", 2, function()
    if not unlocked("Blaze") then others.autoBlaze = "Blaze: from Prestige 2" return end
    local go, why = pays("Fire", "Blaze", 5)
    others.autoBlaze = "Blaze: " .. why
    if go then
        last.Blaze = os.clock()
        send("Blaze")
        UI:log("Blaze. " .. why)
    end
end)
kit.auto("autoTycoonReset", 2, function()
    if not unlocked("Tycoon") then others.autoTycoonReset = "Tycoon: from Prestige 3" return end
    local steps = need("Converts").Tycoon.requirement
    local price = steps[num("FEATURES", "TycoonResetCount") + 1]
    if not price then others.autoTycoonReset = "Tycoon: all resets done" return end
    others.autoTycoonReset = ("Tycoon: needs %s Cash"):format(short(lg(price)))
    if have("Cash") >= lg(price) and os.clock() - (last.Tycoon or -99) > 5 then
        last.Tycoon = os.clock()
        send("Tycoon")
        UI:log("Tycoon reset")
    end
end)

-- === PLACES === one loop decides where your character goes, so nothing fights over it
local place = {} -- where things are
function place.content() return workspace:FindFirstChild("__GAME_CONTENT") end
function place.world()
    local content = place.content()
    local contents = content and content:FindFirstChild("Contents")
    return contents and contents:FindFirstChild("WORLD - 1")
end
function place.at(folder, ...) -- a part further down, or nil when it is too far away to be loaded
    for _, name in ipairs({ ... }) do folder = folder and folder:FindFirstChild(name) end
    return folder
end
function place.xmas() return value("SIMPLE_VALUES", "InChristmasZone") == true end
function place.tagged(tag)
    local list = {}
    for _, obj in ipairs(CollectionService:GetTagged(tag)) do
        if obj:IsDescendantOf(workspace) then table.insert(list, obj) end
    end
    return list
end

local HUB = Vector3.new(1143, 26, -593)
local HIGH = Vector3.new(0, 3, 0)
local walk = { pause = 0, tries = 0, since = 0, turn = os.clock(), side = "main", task = nil, slot = 0 }
local minutes, mode, share, pick = 3, "Take Turns", 30, "Best I Can Pay"
local rest = {} -- task -> not before this time

function walk.go(spot) -- puts you there unless you already stand there
    local char, hum, root = kit.parts()
    if not char then return false end
    walk.home = walk.home or not place.xmas() and root.CFrame or nil
    local away = root.Position - spot
    if Vector3.new(away.X, 0, away.Z).Magnitude > 1.5 or math.abs(away.Y) > 8 then
        if hum.SeatPart then hum.Sit = false end
        root.AssemblyLinearVelocity = Vector3.zero
        char:PivotTo(CFrame.new(spot.X, spot.Y, spot.Z))
        walk.moved = true
    end
    return true
end
function walk.back() -- everything is off: to where you were
    if not walk.moved then return end
    walk.moved, walk.task = false, nil
    local char, _, root = kit.parts()
    if char and place.xmas() then
        pcall(send, "TeleportToArea", "Realm1")
    elseif char and walk.home and (root.Position - walk.home.Position).Magnitude < 3000 then
        char:PivotTo(walk.home)
    end
    walk.home = nil
end
UI:onUnload(walk.back)
function walk.travel(area) -- the game's own teleporter. Returns whether you are there
    if place.xmas() == (area == "R1_Christmas") then
        walk.tries = 0
        return os.clock() - walk.since > 2 -- the map needs a moment to load
    end
    if os.clock() - walk.since > 6 then
        walk.since = os.clock()
        walk.tries += 1
        if walk.tries > 3 then
            walk.tries = 0
            rest[area] = os.clock() + 60
            UI:log("The teleporter did not take you to " .. (area == "Realm1" and "Realm 1" or "Christmas") .. ". Trying again in a minute.", "warning")
            return false
        end
        send("TeleportToArea", area)
        walk.moved = true
    end
    return false
end

-- A task is { id, why, spot, act?, done?(), most }: stand at spot, until done or for at most that many seconds.
-- errands are short and go first, stays are where you spend the rest of the time
local function errand(id, why, spot, done, act)
    if not spot or (rest[id] or 0) > os.clock() then return nil end
    return { id = id, why = why, spot = spot, done = done, act = act, most = 5, errand = true }
end
local function treeJob(side)
    local item = visit[side]
    if not item then return nil end
    local spot, exact = treeSpot(item)
    local job = spot and errand((exact and "tree " or "to tree ") .. item.id, "Buying " .. item.name .. " at the tree", spot + HIGH, function()
        if not exact and select(2, treeSpot(item)) then return true end -- it is loaded now
        return item.now() > item.level or broken[item.id] ~= nil and broken[item.id].till > os.clock()
    end)
    if job then job.most = 12 end
    return job
end
local jobs = {}
function jobs.noob()
    if not on.autoNoobs or spare.Oof then return end
    local list = outside(function()
        local rows = {}
        for name, noob in pairs(need("Noobs").List) do
            if (noob.currency or "Oof") == "Oof" and not noob.special and noob.noobPrice then
                table.insert(rows, { name = name, order = noob.order or 999, price = lg(noob.noobPrice(1)), prestige = tonumber(noob.requirePrestige) or 0 })
            end
        end
        return rows
    end)
    table.sort(list, function(a, b) return a.order < b.order end)
    for _, noob in ipairs(list) do
        if value("FEATURES", "NOOBS", noob.name, "Unlocked") ~= true then -- the next one opens after this one
            local pad = place.at(place.content(), "Noobs", noob.name, "_Zone_Buy_Noob")
            if not pad or have("Oof") < noob.price or prestige() < noob.prestige then return nil end
            return errand("noob " .. noob.name, "Buying the " .. noob.name .. " noob", pad.Position + HIGH, function()
                return value("FEATURES", "NOOBS", noob.name, "Unlocked") == true
            end)
        end
    end
end
function jobs.tycoon()
    if not on.autoTycoon or spare.Cash or not unlocked("Tycoon") then return end
    local all = need("Tycoon")
    local opened, best = {}, nil
    for _, name in ipairs(all.StarterItems or {}) do opened[name] = true end
    for _, kind in ipairs({ all.Droppers, all.Upgraders, all.Decorations }) do
        for name, item in pairs(kind or {}) do
            if value("FEATURES", "TYCOON", name) == true then
                for _, after in ipairs(item.Unlocks or {}) do opened[after] = true end
            end
        end
    end
    for _, kind in ipairs({ all.Droppers, all.Upgraders, all.Decorations }) do
        for name, item in pairs(kind or {}) do
            local price = lg(item.Price)
            if opened[name] and value("FEATURES", "TYCOON", name) == false and price <= have("Cash") and (not best or price < best.price) and (rest["tycoon " .. name] or 0) < os.clock() then
                best = { name = name, price = price, text = item.Name or shown(name) }
            end
        end
    end
    if not best then return nil end
    local spot
    for _, button in ipairs(place.tagged(all.Tags and all.Tags.Button or "TycoonButton")) do
        local pad = button.Name == best.name and button:FindFirstChild("BuyingButtonPart")
        if pad then spot = pad.Position + HIGH end
    end
    local near = not spot
    if near then spot = all.Droppers.Dropper_1 and all.Droppers.Dropper_1.Position + HIGH end -- go closer, then the button loads
    return errand((near and "tycoon near " or "tycoon ") .. best.name, "Buying " .. best.text .. " for the tycoon", spot, function()
        if near then
            for _, button in ipairs(place.tagged(all.Tags and all.Tags.Button or "TycoonButton")) do
                if button.Name == best.name then return true end
            end
        end
        return value("FEATURES", "TYCOON", best.name) == true
    end)
end
-- Is an upgrade so close that runes should wait? Mostly it is about time: at the runes you are not on the fire button.
-- Runes help too, so after 3 minutes of waiting they get a turn anyway
local function runesWait(pay, roll) -- roll: what one roll costs
    local goal = on.runeWait and plan[pay]
    if not goal or (walk.runeTurn or 0) > os.clock() then return nil end
    local missing = minus(goal.price, have(pay))
    if missing == ZERO then return nil end
    local button = pay == "Fire" and on.autoFire
    local per = button and math.max(walk.fireRate or ZERO, rate(pay)) or rate(pay)
    if per == ZERO or missing - per > math.log10(120) then return nil end -- more than 2 minutes away
    if not button and roll + math.log10(30) < missing - 1.7 then return nil end -- a turn costs next to nothing
    walk.waitSince = walk.waitSince or os.clock()
    if os.clock() - walk.waitSince > 180 then
        walk.waitSince, walk.runeTurn = nil, os.clock() + 32
        return nil
    end
    return goal.name
end
function jobs.runes()
    walk.waitFor = nil
    if not on.autoRunes then return end
    local best
    outside(function()
        for name, rune in pairs(need("Runes").Runes) do
            pcall(function()
                local zone = place.at(place.content(), "RuneZones", name, "_Zone_Rune_Roll")
                if not zone or (zone.Position - HUB).Magnitude > 1500 or pick ~= "Best I Can Pay" and pick ~= name then return end
                local pay = rune.cost and rune.cost[1]
                if not pay or spare[pay] or (rest["runes " .. name] or 0) > os.clock() or rune.prestigeKey and not unlocked(rune.prestigeKey) or rune.isUnlocked and rune.isUnlocked(LocalPlayer) == false then return end
                local price = lg(rune.cost[2]) + math.max(0, lg(times("RuneBulk") or 1)) + lg(times("RuneCost") or 1)
                local money = have(pay)
                -- start with enough for ten rolls, stop when your share is used up
                local busy = walk.task and walk.task.id == "runes " .. name and walk.floor
                if money < (busy and math.max(price, walk.floor) or price + 1) then
                    if busy then rest["runes " .. name] = os.clock() + 45 end -- your share is used up: earn first
                    return
                end
                local close = runesWait(pay, price)
                if close then
                    walk.waitFor = close
                    return
                end
                if not best or (rune.order or 0) > best.order then
                    best = { name = name, order = rune.order or 0, zone = zone, floor = money + math.log10(1 - math.min(share, 99) / 100), pay = pay }
                end
            end)
        end
    end)
    if not best then return nil end
    if not walk.waitFor then walk.waitSince = nil end
    return { id = "runes " .. best.name, why = "Rolling " .. best.name .. " runes with your " .. best.pay, spot = best.zone.Position + Vector3.new(0, 1, 0), floor = best.floor }
end
function jobs.tiers()
    if not on.autoTiers or spare.Cash or not unlocked("Tiers") then return end
    local tiers = need("Tiers")
    local price = lg(outside(tiers.RollCost.cost, num("FEATURES", "TIER", "Tier")))
    if have("Cash") < price + (walk.task and walk.task.id == "tiers" and 0.3 or 1) then return end
    local model = place.at(place.world(), "TierRollButton")
    if not model then return end
    local button = model:FindFirstChild("TierButton")
    local spot = button and (button:IsA("BasePart") and button.Position or button:GetPivot().Position) or model:GetPivot().Position
    return { id = "tiers", why = "Rolling tiers", spot = spot + HIGH }
end
function jobs.fire()
    if not on.autoFire or not unlocked("Fire") then return end
    local button = place.at(place.world(), "FireButtonModel", "FireButtonPart")
    if not button then return end
    if walk.task and walk.task.id == "fire" and os.clock() - walk.task.start > 8 then walk.fireRate = rate("Fire") end
    return { id = "fire", why = walk.waitFor and "Standing on the fire button. Runes wait, because " .. walk.waitFor .. " is close" or "Standing on the fire button", spot = button.Position + HIGH }
end

local snow = {}
function snow.pad(tag, name)
    local _, _, root = kit.parts()
    local best, near
    for _, model in ipairs(place.tagged(tag)) do
        local pad = (not name or model.Name == name) and model:FindFirstChild("Pad")
        local away = pad and root and (pad.Position - root.Position).Magnitude
        if away and (not near or away < near) then best, near = pad, away end
    end
    return best
end
function snow.block() -- the closest one your shovel can dig
    local _, _, root = kit.parts()
    local folder, rules = workspace:FindFirstChild("ClientChristmasSnow"), module("Christmas", "ChristmasSnow")
    if not (root and folder and rules) then return nil end
    local shovel, best, score = math.max(1, num("FEATURES", "CHRISTMAS_SNOW", "Shovel")), nil, nil
    local perHit = {} -- color of a layer you can dig -> snow per hit. Worked out once, not for every block
    for _, layer in ipairs(rules.Layers) do
        local hex = layer.color:ToHex()
        if layer.shovel <= shovel then perHit[hex] = math.max(perHit[hex] or 0, layer.snow / layer.hp * 1000) end
    end
    for _, block in ipairs(folder:GetDescendants()) do
        local column = block:IsA("BasePart") and block:GetAttribute("Column")
        local good = column and block.CanQuery and perHit[block.Color:ToHex()]
        if good then
            -- richest snow first, then the closest. The block you were digging goes on
            local worthIt = good - (block.Position - root.Position).Magnitude / 100 + (column == snow.column and 1e4 or 0)
            if not score or worthIt > score then best, score = block, worthIt end
        end
    end
    return best
end
function snow.bag() return have("SnowBag"), lg(times("SnowBagCapacity") or 100) end
function snow.sell(why)
    local pad = snow.pad("ChristmasSnowCannon")
    return pad and errand("cannon", why, pad.Position + HIGH, function() return have("SnowBag") == ZERO end)
end
function snow.gifts()
    if not on.xmasGifts or num("FEATURES", "CHRISTMAS_BELL", "Level") < 15 then return end
    local now = workspace:GetServerTimeNow()
    local house
    for i = 1, 8 do
        if num("FEATURES", "CHRISTMAS_DELIVERIES", "ReadyAt", "House_" .. i) <= now and (rest["House_" .. i] or 0) < os.clock() and snow.pad("ChristmasHouse", "House_" .. i) then house = i end
    end
    if not house then return end
    local carrying = num("FEATURES", "CHRISTMAS_DELIVERIES", "Carrying")
    if carrying > 0 then
        local before = num("FEATURES", "CHRISTMAS_DELIVERIES", "ReadyAt", "House_" .. house)
        return errand("House_" .. house, "Bringing gifts to house " .. house, snow.pad("ChristmasHouse", "House_" .. house).Position + HIGH, function()
            return num("FEATURES", "CHRISTMAS_DELIVERIES", "ReadyAt", "House_" .. house) > before
        end)
    end
    local sleigh = snow.pad("ChristmasSleigh")
    if not sleigh or num("FEATURES", "CHRISTMAS_DELIVERIES", "Stock") <= 0 then return end
    return errand("sleigh", "Getting gifts from the sleigh", sleigh.Position + HIGH, function() return num("FEATURES", "CHRISTMAS_DELIVERIES", "Carrying") > 0 end)
end
function snow.noob()
    if not on.xmasNoobs or spare.Snow then return end
    local list = need("Christmas", "SnowNoobs").List
    for name, noob in pairs(list) do
        local before = noob.previous
        if value("FEATURES", "SNOW_NOOBS", name, "Unlocked") == false and (not before or value("FEATURES", "SNOW_NOOBS", before, "Unlocked") == true) and have("Snow") >= lg(noob.price) then
            for _, model in ipairs(place.tagged("SnowNoob")) do
                local pad = model.Name == name and (model:FindFirstChild("BuyUIPart") or model:FindFirstChildWhichIsA("BasePart", true))
                if pad then
                    return errand("snow noob " .. name, "Buying the " .. (noob.displayName or name) .. " noob", Vector3.new(pad.Position.X, model:GetPivot().Position.Y + 3, pad.Position.Z), function()
                        return value("FEATURES", "SNOW_NOOBS", name, "Unlocked") == true
                    end)
                end
            end
        end
    end
end
function snow.dig()
    if not on.xmasDig then return end
    local bag, room = snow.bag()
    if bag >= room - 0.001 and bag ~= ZERO then return snow.sell("Bag full: selling snow at the cannon") end
    local block = snow.block()
    if not block then return bag ~= ZERO and snow.sell("No snow left: selling what you have") or nil end
    return { id = "dig", why = "Digging snow", spot = block.Position + Vector3.new(0, block.Size.Y / 2 + 3, 0), act = function()
        local wait = math.max(0.25, 10 ^ lg(times("ChristmasDigCooldown") or 1))
        if os.clock() - (snow.last or 0) < wait then return end
        snow.last, snow.column = os.clock(), block:GetAttribute("Column")
        send("DigChristmasSnow", snow.column)
    end }
end
function jobs.xmas() return treeJob("xmas") or snow.noob() or snow.gifts() or snow.dig() end

local MAIN = { "runes", "tiers", "fire" }
local PLACES = { "autoRunes", "autoFire", "autoTiers", "autoTycoon", "autoNoobs", "autoTree", "xmasBuy", "xmasDig", "xmasGifts", "xmasNoobs" }
local function stays() return on.autoRunes or on.autoFire or on.autoTiers end
local function wantsMain() return stays() or visit.main ~= nil end
local function wantsXmas() return (on.xmasDig or on.xmasGifts or on.xmasNoobs) and unlocked("Christmas") and (rest.R1_Christmas or 0) < os.clock() end
function visit.can(side) -- the hub does not take you to another place only for one tree node
    if place.xmas() == (side == "xmas") then return true end
    if side == "xmas" then return wantsXmas() and (mode ~= "Main Game First" or not stays()) end
    return stays() or wantsXmas() and mode ~= "Christmas First"
end
local function choose() -- the next task, or nil and the reason
    local task_ = walk.task
    if task_ and task_.errand and not task_.over then return task_ end
    -- Realm 1 or the event
    local side = walk.side
    if not wantsXmas() then
        side = "main"
    elseif not wantsMain() or mode == "Christmas First" then
        side = "xmas"
    elseif mode == "Main Game First" then
        side = "main"
    elseif os.clock() - walk.turn > minutes * 60 or walk.dry and os.clock() - walk.turn > 10 then
        side = side == "main" and "xmas" or "main"
    end
    if side ~= walk.side then walk.side, walk.turn, walk.dry, walk.task = side, os.clock(), false, nil end
    if side == "xmas" then
        if not walk.travel("R1_Christmas") then return nil, "Going to the Christmas event" end
        local job = jobs.xmas()
        walk.dry = not job
        return job, "Waiting for snow at the event"
    end
    if place.xmas() then
        if stays() or walk.moved then walk.travel("Realm1") return nil, "Going back to Realm 1" end
        return nil, "Free"
    end
    local short_ = treeJob("main") or jobs.noob() or jobs.tycoon()
    if short_ then return short_ end
    -- 30 seconds each, in a circle. Runes stop earlier when their share is used up
    local ready, current = {}, 0
    for _, name in ipairs(MAIN) do
        local job = jobs[name]()
        if job then
            table.insert(ready, job)
            if task_ and task_.id == job.id then current = #ready end
        end
    end
    if current > 0 and os.clock() - walk.slot < 30 then return ready[current] end
    local job = ready[current % math.max(#ready, 1) + 1]
    if job and current > 0 and job.id == task_.id then walk.slot = os.clock() end -- nothing else to do: another turn
    return job, walk.waitFor and "Runes wait, because " .. walk.waitFor .. " is close" or "Waiting: nothing to do at your places yet"
end
local function step()
    local any = false
    for _, flag in ipairs(PLACES) do any = any or on[flag] end
    if not any then
        if walk.moved or walk.busy then info.set("place", "Free") end
        walk.busy = false
        return walk.back()
    end
    walk.busy = true
    local _, hum = kit.parts()
    if not hum then return info.set("place", "Waiting until you spawn") end
    if on.walkPause and hum.MoveDirection.Magnitude > 0.05 then walk.pause = os.clock() + 5 end
    if walk.pause > os.clock() then
        walk.task = nil
        return info.set("place", "You are walking, so this waits a few seconds")
    end
    local job, why = choose()
    if not job then
        walk.task = nil
        walk.idle = walk.idle or os.clock()
        if walk.moved and not stays() and not wantsXmas() and os.clock() - walk.idle > 3 then walk.back() end -- only errands are on: to where you were
        return info.set("place", visit.wait and visit.wait .. " can be bought at the tree, but you are somewhere else" or why or "Free")
    end
    walk.idle = nil
    if not walk.task or walk.task.id ~= job.id then
        walk.slot, walk.floor = os.clock(), job.floor
        job.start = os.clock()
    else
        job.start = walk.task.start
    end
    walk.task = job
    info.set("place", job.why)
    if job.done and job.done() then
        job.over = true
        return
    end
    if job.most and os.clock() - job.start > job.most then -- the server did not count it: not again for a while
        job.over = true
        rest[job.id] = os.clock() + 60
        UI:log(job.why .. ": did not work. Trying again in a minute.", "warning")
        return
    end
    walk.go(job.spot)
    if job.act then job.act() end
end
UI:loop(0.25, function()
    part("Places", step)
end)

local rolls = tabWork:addGroup("Runes and Fire", true)
rolls:addLabel("Your character stands where it is needed. With several switches on, they get 30 seconds each.")
kit.toggle(rolls, "Fire Button", "From Prestige 1. Stands on the button for Fire.", "autoFire", false)
local runeRow = kit.toggle(rolls, "Roll Runes", "Stands on the rune spot. The Super rune opens at Prestige 3.", "autoRunes", false)
local runePick = rolls:addDropdown("Rune", "Which one to roll.", { "Best I Can Pay", "Basic", "Super", "Advanced", "Awakend", "Cosmic Prism" }, 1, function(name) pick = name end, "runePick")
local runeShare = rolls:addSlider("Spend on Runes", "How much of what you have goes to runes before you earn again. The rest is for upgrades.", 5, 95, share, function(v) share = v end, { step = 5, suffix = "%", flag = "runeShare" })
local runeWait = kit.toggle(rolls, "Wait for Close Upgrades", "Works with Upgrade Boards. When you can pay for the next upgrade within 2 minutes, that goes first.", "runeWait", true)
UI:foldUnder(runeRow, runePick, runeShare, runeWait)
local later = tabWork:addGroup("Tycoon and Tiers", true)
kit.toggle(later, "Build the Tycoon", "From Prestige 3. Buys droppers and upgraders, cheapest first.", "autoTycoon", false)
kit.toggle(later, "Roll Tiers", "From Prestige 5. Rolls while you have Cash for at least ten rolls.", "autoTiers", false)
kit.toggle(later, "Awaken Tiers", "Awakens as soon as your tier is high enough. The game does not say what this resets.", "autoAwaken", false)
kit.auto("autoAwaken", 5, function()
    if not unlocked("Tiers") then return end
    local nextOne = need("Tiers").TiersAwakenings[num("FEATURES", "TIER", "Awakening") + 1]
    if nextOne and num("FEATURES", "TIER", "Tier") >= nextOne.requiredTier then send("AwakenTier") end
end)
local own = tabWork:addGroup("Walking Yourself", true)
kit.toggle(own, "Wait While I Walk", "When you walk, your character is yours for 5 seconds.", "walkPause", true)

-- === CHRISTMAS ===
local event = tabXmas:addGroup("Christmas Event", true)
event:addLabel("From Prestige 1. The hub takes you there with the game's teleporter.")
kit.toggle(event, "Dig and Sell Snow", "Digs the best snow your shovel can take and sells it at a cannon.", "xmasDig", false)
kit.toggle(event, "Deliver Gifts", "From bell level 15. Takes gifts from the sleigh to the houses that are ready.", "xmasGifts", false)
kit.toggle(event, "Buy Snow Noobs", "Buys the next snow noob when you can pay for it. They dig for you.", "xmasNoobs", false)
kit.toggle(event, "Buy Event Upgrades", "Boards, both trees, shovels and bags of the event. What helps most for its price goes first.", "xmasBuy", false)
local turns = tabXmas:addGroup("Your Time", true)
turns:addDropdown("Main Game and Event", "What to do when both have something to do.", { "Take Turns", "Christmas First", "Main Game First" }, 1, function(name) mode = name end, "timeMode")
turns:addSlider("Minutes per Turn", "Only when they take turns.", 1, 15, minutes, function(v) minutes = v end, { suffix = " min", flag = "turnMinutes" })

-- === EVERYTHING AT ONCE ===
local SAFE = { "autoBuy", "autoNoobs", "autoTree", "autoPrism", "autoFactories", "autoQuests", "autoCalendar", "autoFire", "autoRunes", "autoTycoon", "autoTiers" }
local EVENT = { "xmasDig", "xmasGifts", "xmasNoobs", "xmasBuy" }
local RESETS = { "autoRebirth", "autoBlaze", "autoPrestige", "autoTycoonReset", "autoAwaken" }
local function switch(is, ...)
    for _, list in ipairs({ ... }) do
        for _, flag in ipairs(list) do UI:setFlag(flag, is) end
    end
end
local quick = tabHome:addGroup("Quick Start", true)
quick:addButtonRow("Switch On", "Buying, places and free rewards. Resets have their own button.", {
    { text = "Main Game", style = "accent", callback = function() switch(true, SAFE) end },
    { text = "Christmas", callback = function() switch(true, EVENT) end },
})
quick:addButton("Resets", "Rebirth, Blaze, prestige, tycoon and tiers, when they pay off.", "Switch On", function()
    UI:confirm("Switch on the resets?", "They reset part of your progress, like the boards in the game. You can't undo a reset.", function() switch(true, RESETS) end, { confirmText = "Switch On" })
end)
quick:addButton("Stop", "Switches all of it off and puts you back where you were.", "Stop All", function() switch(false, SAFE, EVENT, RESETS) end)

-- === TOOLS ===
kit.tools(tabTools:addGroup("Tools", true))

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
