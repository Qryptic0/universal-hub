-- A small copy of the game: a few boards, trees, noobs, places and the Christmas event, with a server that follows the same rules.
-- The numbers are made up. Amounts are texts, as in the game, but small enough to calculate with.
local LP = game:GetService("Players").LocalPlayer
local RS = game:GetService("ReplicatedStorage")
local V = Vector3.new
CLASS.StringValue, CLASS.BoolValue = CLASS.StringValue or { Value = "" }, CLASS.BoolValue or { Value = false }

-- === PLAYER DATA ===
local function set(new, ...)
    local at, path = LP, { ... }
    for i = 1, #path - 1 do at = at:FindFirstChild(path[i]) or make("Folder", path[i], at) end
    local v = at:FindFirstChild(path[#path])
    if type(new) == "number" then new = ("%.10e"):format(new) end
    if v then v.Value = new else make(type(new) == "boolean" and "BoolValue" or "StringValue", path[#path], at, { Value = new }) end
end
local function get(...)
    local at = LP
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    return at and at.Value
end
local function n(...) return tonumber(get(...)) or 0 end
local function money(name) return n("CURRENCIES", name, "Amount", "1") end
local function give(name, amount)
    set(money(name) + amount, "CURRENCIES", name, "Amount", "1")
    if amount > 0 then set(n("CURRENCIES", name, "Amount", "2") + amount, "CURRENCIES", name, "Amount", "2") end
end
for _, name in ipairs({ "Oof", "Rebirth", "Fire", "Blaze", "Cash", "Prism", "Snow", "Jingles", "Gifts", "SnowBag", "SpookyOof", "Tickets" }) do
    set(0, "CURRENCIES", name, "Amount", "1")
    set(0, "CURRENCIES", name, "Amount", "2")
    set(1, "CURRENCIES", name, "TotalMultiplier")
end
set(5, "CURRENCIES", "RuneBulk", "TotalMultiplier")
set(1, "CURRENCIES", "RuneCost", "TotalMultiplier")
set(100, "CURRENCIES", "SnowBagCapacity", "TotalMultiplier")
set(1, "CURRENCIES", "ChristmasDigCooldown", "TotalMultiplier")
set("0", "FEATURES", "PrestigeAmount")
set("0", "FEATURES", "TycoonResetCount")
set("", "SIMPLE_VALUES", "CurrentRuneZone")
set(false, "EXTRA", "SETTINGS", "Max UI Tree Upg.")
set(false, "SIMPLE_VALUES", "InChristmasZone")
for name, open in pairs({ Starter = true, Cooker = false }) do
    set(open, "FEATURES", "NOOBS", name, "Unlocked")
    set(open and "1" or "0", "FEATURES", "NOOBS", name, "Level")
    set("1", "FEATURES", "NOOBS", name, "_cooldown")
end
for name, done in pairs({ BuyUpgrades = "10", RollRunes = "3" }) do
    set(done, "FEATURES", "QUESTS", "Daily", "Quests", name, "Progress")
    set("10", "FEATURES", "QUESTS", "Daily", "Quests", name, "Goal")
    set(false, "FEATURES", "QUESTS", "Daily", "Quests", name, "Claimed")
end
for day = 1, 25 do set(false, "FEATURES", "XMAS_CALENDAR", "Claimed", "Day" .. day) end
set("1", "FEATURES", "CHRISTMAS_SNOW", "Shovel")
set("1", "FEATURES", "CHRISTMAS_SNOW", "Bag")
set("0", "FEATURES", "CHRISTMAS_BELL", "Level")
set("0", "FEATURES", "CHRISTMAS_SPIRIT", "Level")
set("20", "FEATURES", "CHRISTMAS_DELIVERIES", "Stock")
set("0", "FEATURES", "CHRISTMAS_DELIVERIES", "Carrying")
for i = 1, 8 do set("0", "FEATURES", "CHRISTMAS_DELIVERIES", "ReadyAt", "House_" .. i) end
set(false, "FEATURES", "SNOW_NOOBS", "Elf", "Unlocked")
for _, item in ipairs({ "Conveyor", "Dropper_1" }) do set(false, "FEATURES", "TYCOON", item) end
set("0", "FEATURES", "TIER", "Tier")
set("0", "FEATURES", "TIER", "Awakening")
set("0", "FEATURES", "FACTORIES", "_rate_1")
set("7", "FEATURES", "FACTORIES", "1")
set("0", "FEATURES", "FACTORIES", "2")

-- === THE GAME'S SCRIPTS ===
local shared = make("Folder", "Modules", make("Folder", "Shared", RS))
local function module(path, content)
    local at, parts = shared, path:split(".")
    for i, name in ipairs(parts) do at = at:FindFirstChild(name) or make(i == #parts and "ModuleScript" or "Folder", name, at) end
    MODULES[at] = content
end
local function board(title, base, grow, most, currency, power, unlock)
    return {
        title = title, cost = function(level) return base * grow ^ (level - 1) end, boost = function(level) return power ^ level end,
        max = function() return most end, unlock = unlock,
        applyBoost = function(profile, amount) profile.currency(currency):SetMul(title, amount) end,
    }
end
local ups = {
    TypeUnlocks = { Fire = "Fire", Cash = "Cash" }, TypeRealmUnlocks = {}, TypeBoardUnlocks = {}, TypeCustomUnlocks = {},
    List = {
        Oof = { Good = board("Good Oof", 100, 3, 5, "Oof", 2), Poor = board("Poor Oof", 100, 3, 5, "Oof", 1.01),
            Locked = board("Locked", 1, 1, 5, "Oof", 9, function(player) assert(player == LP) return false end) },
        Rebirth = { MoreOof = board("Rebirth Oof", 5, 4, 10, "Oof", 3) },
        Fire = { MoreOof = board("Fire Oof", 100, 5, 5, "Oof", 2) },
        Snow = { MoreSnow = board("More Snow", 20, 2, 5, "Snow", 2) },
        SpookyOof = { Old = board("Old Event", 1, 1, 5, "Oof", 9) },
    },
}
module("Upgrades", ups)
module("Realms", { isUnlocked = function() return true end })
module("Prestiges", { Unlocks = { Fire = 1, Rune_Basic = 1, Christmas = 1, BuyMaxNoobs = 1, Blaze = 2, RebirthPassive = 2, StarterUpgradeTree = 2, Tycoon = 3, Cash = 3, Factories = 4, Tiers = 5 },
    List = { { cost = { type = "Oof", cost = 1e7 } }, { cost = { type = "Oof", cost = "2.5e31" } }, { cost = { cost = "1e200" } } } })
local noobs = { List = {
    Starter = { order = 1, noobPrice = function(level) return 10 * 1.5 ^ level end, oofGeneration = function(level) return 5 * level end },
    Cooker = { order = 2, noobPrice = function(level) return 3000 * 2 ^ level end, oofGeneration = function(level) return 100 * level end },
} }
module("Noobs", noobs)
local tree = {
    First = { title = "First", unlocks = { "Second" }, cost = { type = "Oof", cost = 50 }, boost = 2, applyBoost = function(p, is, boost) p.currency("Oof"):SetMul("a", is and boost or 1) end },
    Second = { title = "Second", cost = { type = "Oof", cost = 60 }, boost = 1, applyBoost = function() end },
}
module("UpgradeTrees", { List = { StarterTree = tree, HalloweenTree = { Old = { cost = { type = "Oof", cost = 1 } } } }, TreeUnlocks = { StarterTree = "StarterUpgradeTree" },
    getRequiredUpgradesForOneUpgrade = function(which, node) return which == "StarterTree" and node == "Second" and { { "First", 1 } } or {} end })
local prism = { Nodes = {
    TheStart = { title = "Start", unlocks = { "MoreOof", "Late" }, cost = { type = "Prism" }, getCost = function() return 0 end, maxLevel = 1, boost = function() return 1 end },
    MoreOof = { title = "Prism Oof", cost = { type = "Prism" }, getCost = function(level) return 2 * 2 ^ level end, maxLevel = 3, boost = function(level) return 1.5 ^ level end,
        applyBoost = function(p, _, boost) p.currency("Oof"):SetMul("p", boost) end },
    Late = { title = "Late", requiredPrestige = 9, cost = { type = "Prism" }, getCost = function() return 1 end, maxLevel = 1, boost = function() return 1 end },
} }
module("UIUpgradeTree", prism)
module("Runes", { Runes = {
    Basic = { cost = { "Fire", 50 }, order = 1, prestigeKey = "Rune_Basic", isUnlocked = function() return true end },
    Super = { cost = { "Cash", 1 }, order = 2, prestigeKey = "Cash" },
} })
module("Converts", { Tycoon = { requirement = { 1e4, 1e6 } } })
module("Tycoon", { Tags = { Button = "TycoonButton" }, StarterItems = { "Conveyor" }, Upgraders = {}, Decorations = { Conveyor = { Name = "Conveyor", Price = 0, Unlocks = { "Dropper_1" } } },
    Droppers = { Dropper_1 = { Name = "Dropper #1", Price = 100, Position = V(1132, 22, -881), Unlocks = {} } } })
module("Factories", { MergeCount = 5, Tiers = { { cost = function(owned) return 10 * 2 ^ owned end }, {} } })
module("Tiers", { RollCost = { cost = function(tier) return 100 * 1.25 ^ tier end }, TiersAwakenings = { { requiredTier = 15 } } })
module("Christmas.ChristmasSnow", {
    Layers = { { hp = 5, snow = 1, shovel = 1, color = Color3.fromRGB(245, 250, 255) }, { hp = 5, snow = 90, shovel = 3, color = Color3.fromRGB(200, 220, 240) } },
    Shovels = { { name = "Shovel", cost = 0 }, { name = "Big Shovel", cost = 5e22 } }, Bags = { { name = "Snow Bag", cost = 0 }, { name = "Big Snow Bag", cost = 1000 } },
})
module("Christmas.SnowNoobs", { List = { Elf = { displayName = "Elf", price = 500 } } })
module("Christmas.XmasCalendar", { GetCurrentDay = function() return 25 end, IsClaimableDay = function(day) return day == 24 or day == 25 end })

-- === THE MAP ===
local content = make("Folder", "__GAME_CONTENT", workspace)
local world = make("Folder", "WORLD - 1", make("Folder", "Contents", content))
make("Part", "FireButtonPart", make("Model", "FireButtonModel", world), { CFrame = CFrame.new(1080, 10, -675) })
make("Part", "TierButton", make("Model", "TierRollButton", world), { CFrame = CFrame.new(1191, 21, -804) })
local zones, pads = make("Folder", "RuneZones", content), make("Folder", "Noobs", content)
local nodes = make("Folder", "StarterTree", make("Folder", "UpgradeTree", content))
local NODES = { First = V(1008, 15, -789), Second = V(960, 15, -789) }
make("Part", "_Zone_Rune_Roll", make("Model", "Basic", zones), { CFrame = CFrame.new(1114, 10, -644) })
make("Part", "_Zone_Buy_Noob", make("Model", "Cooker", pads), { CFrame = CFrame.new(1178, 10, -691) })
TAGS.TycoonButton = {}
for i, name in ipairs({ "Conveyor", "Dropper_1" }) do
    local button = make("Model", name, content)
    make("Part", "BuyingButtonPart", button, { CFrame = CFrame.new(1130 + i * 10, 22, -870) })
    table.insert(TAGS.TycoonButton, button)
end
local function pad(tag, name, x, z)
    local model = make("Model", name, content)
    make("Part", tag == "SnowNoob" and "BuyUIPart" or "Pad", model, { CFrame = CFrame.new(x, 30, z) })
    TAGS[tag] = TAGS[tag] or {}
    table.insert(TAGS[tag], model)
end
pad("ChristmasSnowCannon", "Cannon", -15200, 16900)
pad("ChristmasSleigh", "Sleigh", -15250, 16900)
pad("SnowNoob", "Elf", -15300, 16850)
for i = 1, 8 do pad("ChristmasHouse", "House_" .. i, -15000 - i * 20, 16700) end
local field = make("Folder", "ClientChristmasSnow", workspace)
CLASS.Part.CanQuery = true
local function block(column, x, color)
    local b = make("Part", "Snow_" .. column .. "_0", field, { CFrame = CFrame.new(x, 30, 17000), Size = V(4, 4, 4), Color = color })
    b:SetAttribute("Column", column)
end

-- === THE SERVER ===
make("RemoteEvent", "MainRemote", make("Folder", "__Net", RS))
local ASKED, digs, wrong = {}, 0, {} -- action -> how often
local function me() local c = LP.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function near(x, z, far) local r = me() return r and (V(r.CFrame.Position.X, 0, r.CFrame.Position.Z) - V(x, 0, z)).Magnitude <= (far or 3) end
local function buy(kind, name, max)
    local up = ups.List[kind][name]
    repeat
        local level = n("UPGRADES", kind, name)
        if level >= up.max(LP) or money(kind) < up.cost(level + 1) then return end
        give(kind, -up.cost(level + 1))
        set(tostring(level + 1), "UPGRADES", kind, name)
    until not max
end
local answer = {}
function answer.UpgradeUpgrade(kind, name) buy(kind, name) end
function answer.UpgradeUpgradeMax(kind, name) buy(kind, name, true) end
function answer.UpgradeNoob(name)
    local level = n("FEATURES", "NOOBS", name, "Level")
    local price = noobs.List[name].noobPrice(level + 1)
    if get("FEATURES", "NOOBS", name, "Unlocked") and money("Oof") >= price then
        give("Oof", -price)
        set(tostring(level + 1), "FEATURES", "NOOBS", name, "Level")
    end
end
function answer.UpgradeNoobMax(name)
    if n("FEATURES", "PrestigeAmount") < 1 then table.insert(wrong, "Max noob") return end
    local before
    repeat before = n("FEATURES", "NOOBS", name, "Level") answer.UpgradeNoob(name) until n("FEATURES", "NOOBS", name, "Level") == before
end
function answer.ToggleSetting(name) set(not get("EXTRA", "SETTINGS", name), "EXTRA", "SETTINGS", name) end
function answer.PurchaseUpgradeTreeNode(which, node)
    if which ~= "StarterTree" then table.insert(wrong, which) return end
    if (NODES[node] - me().CFrame.Position).Magnitude > 36 then table.insert(wrong, node .. " from afar") return end
    if node == "Second" and n("UPGRADE_TREES", which, "First") < 1 then table.insert(wrong, node) return end
    if money("Oof") >= tree[node].cost.cost then
        give("Oof", -tree[node].cost.cost)
        set("1", "UPGRADE_TREES", which, node)
    end
end
function answer.BuyUITreeNode(node)
    local level = n("UI_UPGRADE_TREE", node)
    local price = prism.Nodes[node].getCost(level)
    if node == "Late" or node == "MoreOof" and n("UI_UPGRADE_TREE", "TheStart") < 1 then table.insert(wrong, node) return end
    while money("Prism") >= price and level < prism.Nodes[node].maxLevel do
        give("Prism", -price)
        level += 1
        set(tostring(level), "UI_UPGRADE_TREE", node)
        if not get("EXTRA", "SETTINGS", "Max UI Tree Upg.") then break end
        price = prism.Nodes[node].getCost(level)
    end
end
function answer.Rebirth()
    if money("Oof") < 1e4 then table.insert(wrong, "Rebirth") return end
    give("Rebirth", money("Oof") / 1e4)
    set(0, "CURRENCIES", "Oof", "Amount", "1")
    LP.UPGRADES.Oof:ClearAllChildren()
end
function answer.Prestige()
    if money("Oof") < 1e7 or n("FEATURES", "PrestigeAmount") > 0 then table.insert(wrong, "Prestige") return end
    give("Oof", -money("Oof"))
    set("1", "FEATURES", "PrestigeAmount")
end
function answer.TeleportToArea(area)
    set(area == "R1_Christmas", "SIMPLE_VALUES", "InChristmasZone")
    me().CFrame = area == "R1_Christmas" and CFrame.new(-15296, 32, 16954) or CFrame.new(1143, 26, -593)
end
function answer.DigChristmasSnow(column)
    local b = field:FindFirstChild("Snow_" .. column .. "_0")
    if not b or (b.CFrame.Position - me().CFrame.Position).Magnitude > 20 then table.insert(wrong, "dig " .. column) return end
    digs += 1
    give("SnowBag", math.min(20, 100 - money("SnowBag")))
end
function answer.ClaimQuest(period, name) set(true, "FEATURES", "QUESTS", period, "Quests", name, "Claimed") end
function answer.ClaimXmasCalendarDay(day)
    if day ~= "Day24" and day ~= "Day25" then table.insert(wrong, day) end
    set(true, "FEATURES", "XMAS_CALENDAR", "Claimed", day)
end
function answer.Tycoon() give("Cash", -money("Cash")) set("1", "FEATURES", "TycoonResetCount") end
function answer.BuyFactory() give("Cash", -10) end
function answer.MergeFactory(tier) set("2", "FEATURES", "FACTORIES", tostring(tier)) end
function answer.AwakenTier() set("1", "FEATURES", "TIER", "Awakening") end

local fire = M.FireServer
function M:FireServer(action, ...)
    fire(self, action, ...)
    if self.Name ~= "MainRemote" then return end
    ASKED[action] = (ASKED[action] or 0) + 1
    if answer[action] then answer[action](...) else table.insert(wrong, "unknown " .. tostring(action)) end
end
local income = 0 -- Oof per second
task.spawn(function()
    while true do
        task.wait(1)
        if income > 0 then give("Oof", income) end
        for name, spot in pairs(NODES) do -- the map loads what is near
            local close, model = me() and (me().CFrame.Position - spot).Magnitude < 150, nodes:FindFirstChild(name)
            if close and not model then
                make("Part", "Main", make("Model", name, nodes), { CFrame = CFrame.new(spot.X, spot.Y, spot.Z) })
            elseif model and not close then
                model:Destroy()
            end
        end
        if me() then
            local xmas = get("SIMPLE_VALUES", "InChristmasZone")
            local level = n("FEATURES", "PrestigeAmount")
            if near(1080, -675) and level >= 1 then give("Fire", 100) end
            local rolling = near(1114, -644, 7)
            set(rolling and "Basic" or "", "SIMPLE_VALUES", "CurrentRuneZone")
            if rolling and money("Fire") >= 250 then
                give("Fire", -250)
                ASKED.roll = (ASKED.roll or 0) + 1
            end
            if near(1178, -691) and money("Oof") >= 6000 and not get("FEATURES", "NOOBS", "Cooker", "Unlocked") then
                give("Oof", -6000)
                set(true, "FEATURES", "NOOBS", "Cooker", "Unlocked")
                set("1", "FEATURES", "NOOBS", "Cooker", "Level")
            end
            if near(1140, -870) then set(true, "FEATURES", "TYCOON", "Conveyor") end
            if near(1150, -870) and get("FEATURES", "TYCOON", "Conveyor") and money("Cash") >= 100 then set(true, "FEATURES", "TYCOON", "Dropper_1") end
            if near(1191, -804) and money("Cash") >= 100 and level >= 5 then give("Cash", -100) ASKED.tier = (ASKED.tier or 0) + 1 end
            if xmas and near(-15200, 16900) and money("SnowBag") > 0 then
                give("Snow", money("SnowBag"))
                give("SnowBag", -money("SnowBag"))
                ASKED.sold = (ASKED.sold or 0) + 1
            end
            if xmas and near(-15300, 16850) and money("Snow") >= 500 then set(true, "FEATURES", "SNOW_NOOBS", "Elf", "Unlocked") end
            if xmas and near(-15250, 16900) and n("FEATURES", "CHRISTMAS_DELIVERIES", "Carrying") == 0 then set("1", "FEATURES", "CHRISTMAS_DELIVERIES", "Carrying") end
            for i = 1, 8 do
                if xmas and near(-15000 - i * 20, 16700) and n("FEATURES", "CHRISTMAS_DELIVERIES", "Carrying") > 0 then
                    set("0", "FEATURES", "CHRISTMAS_DELIVERIES", "Carrying")
                    set(tostring(workspace:GetServerTimeNow() + 30), "FEATURES", "CHRISTMAS_DELIVERIES", "ReadyAt", "House_" .. i)
                    ASKED.gift = (ASKED.gift or 0) + 1
                end
            end
        end
    end
end)

function GAME_TEST(UI, check)
    local function shown(text)
        for _, d in ipairs(UI.ScreenGui:GetDescendants()) do
            if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and tostring(d.Text):find(text, 1, true) then return true end
        end
        return false
    end
    local function at() local p = me().CFrame.Position return ("%d %d %d"):format(p.X, p.Y, p.Z) end
    local function level(name) return n("UPGRADES", "Oof", name) end
    local function asked(action) return ASKED[action] or 0 end
    local function wallet(name, amount) set(amount, "CURRENCIES", name, "Amount", "1") set(math.max(amount, n("CURRENCIES", name, "Amount", "2")), "CURRENCIES", name, "Amount", "2") end
    me().CFrame = CFrame.new(1143, 26, -593)
    run(3)
    check("off: asks for nothing and stays put", #SENT == 0 and at() == "1143 26 -593", #SENT)

    -- buying
    wallet("Oof", 350)
    wallet("SpookyOof", 100)
    UI:setFlag("autoBuy", true)
    run(3)
    check("buys what helps most, not what is as cheap but poor", level("Good") >= 1 and level("Poor") == 0, level("Good") .. " " .. level("Poor"))
    check("says what it saves for", shown("Good Oof (300 Oof") or shown("Good Oof (900 Oof"))
    wallet("Oof", 1e6)
    run(6)
    check("buys everything when it is rich", level("Good") == 5 and level("Poor") == 5, level("Good") .. " " .. level("Poor"))
    check("leaves locked and old event boards alone", level("Locked") == 0 and n("UPGRADES", "SpookyOof", "Old") == 0)
    local count = #SENT
    run(5)
    check("stops at the maximum", #SENT == count)
    LP.UPGRADES.Oof:ClearAllChildren()
    UI:setFlag("neverSpend", { "Oof" })
    run(4)
    check("never spends what you want to keep", #SENT == count, #SENT - count)
    UI:setFlag("neverSpend", {})
    run(2)
    UI:setFlag("autoBuy", false)
    run(1)
    count = #SENT
    LP.UPGRADES.Oof:ClearAllChildren()
    run(4)
    check("off: stops buying", #SENT == count)

    -- Max
    LP.UPGRADES.Oof:ClearAllChildren()
    wallet("Oof", 1e6)
    local single, most = asked("UpgradeUpgrade"), asked("UpgradeUpgradeMax")
    UI:setFlag("autoBuy", true)
    run(6)
    check("rich: one press of Max per board", asked("UpgradeUpgradeMax") == most + 2 and asked("UpgradeUpgrade") == single, asked("UpgradeUpgradeMax") - most .. " max, " .. asked("UpgradeUpgrade") - single .. " single")
    UI:setFlag("autoBuy", false)
    LP.UPGRADES.Oof:ClearAllChildren()
    ups.List.Oof.Trap = { title = "Trap", cost = function(level) return 2 ^ level end, boost = function(level) return 1.02 ^ level end, max = function() return 999 end,
        applyBoost = function(profile, amount) profile.currency("Oof"):SetMul("trap", amount) end }
    set("5", "UPGRADES", "Oof", "Poor")
    wallet("Oof", 90)
    income = 10
    UI:setFlag("autoBuy", true)
    run(25)
    check("Max does not eat the money for something better", level("Good") >= 1 and level("Trap") < 8, level("Good") .. " good, " .. level("Trap") .. " trap")
    income = 0
    UI:setFlag("autoBuy", false)
    run(1)
    ups.List.Oof.Trap = nil
    LP.UPGRADES.Oof:ClearAllChildren()

    -- a server that says no
    local sells = answer.UpgradeUpgrade
    answer.UpgradeUpgrade = function() end
    answer.UpgradeUpgradeMax = function() end
    UI:setFlag("autoBuy", true)
    run(40)
    count = #SENT
    run(30)
    check("gives up for a while when the server says no", #SENT == count, #SENT - count)
    UI:setFlag("autoBuy", false)
    answer.UpgradeUpgrade, answer.UpgradeUpgradeMax = sells, function(kind, name) buy(kind, name, true) end

    -- noobs
    wallet("Oof", 100)
    UI:setFlag("autoNoobs", true)
    run(4)
    check("levels up a noob", n("FEATURES", "NOOBS", "Starter", "Level") > 1)
    wallet("Oof", 20000)
    run(8)
    check("walks to the pad of a new noob", get("FEATURES", "NOOBS", "Cooker", "Unlocked") == true, at())
    UI:setFlag("autoNoobs", false)
    run(2)
    check("puts you back", at() == "1143 26 -593", at())

    -- the trees
    wallet("Oof", 1000)
    wallet("Prism", 3)
    UI:setFlag("autoTree", true)
    UI:setFlag("autoPrism", true)
    run(4)
    check("tree stays closed until its prestige", n("UPGRADE_TREES", "StarterTree", "First") == 0)
    check("Prism tree: the free start first, then the next", n("UI_UPGRADE_TREE", "TheStart") == 1 and n("UI_UPGRADE_TREE", "MoreOof") == 1)
    check("uses the game's setting for many levels", get("EXTRA", "SETTINGS", "Max UI Tree Upg.") == true and asked("ToggleSetting") == 1)
    set("2", "FEATURES", "PrestigeAmount")
    wallet("Prism", 50)
    run(14)
    check("Prism tree: the rest in one request", n("UI_UPGRADE_TREE", "MoreOof") == 3 and asked("BuyUITreeNode") == 3, asked("BuyUITreeNode"))
    check("tree: in the right order", n("UPGRADE_TREES", "StarterTree", "First") == 1 and n("UPGRADE_TREES", "StarterTree", "Second") == 1)
    run(6)
    check("tree: walks there and back", at() == "1143 26 -593", at())
    -- a node where Max buys more than is sensible: it must still be bought
    prism.Nodes.TheStart.unlocks = { "MoreOof", "Late", "Steep", "Other" }
    prism.Nodes.Steep = { title = "Steep", cost = { type = "Prism" }, getCost = function(level) return 100 * 30 ^ level end, maxLevel = 9, boost = function(level) return 1.5 ^ level end,
        applyBoost = function(p, _, boost) p.currency("Oof"):SetMul("steep", boost) end }
    prism.Nodes.Other = { title = "Other", cost = { type = "Prism" }, getCost = function() return 200 end, maxLevel = 1, boost = function() return 1.4 end,
        applyBoost = function(p, _, boost) p.currency("Oof"):SetMul("other", boost) end }
    wallet("Prism", 3300)
    run(4)
    check("Max never makes the best one wait", n("UI_UPGRADE_TREE", "Steep") == 2, n("UI_UPGRADE_TREE", "Steep"))
    prism.Nodes.Steep, prism.Nodes.Other, prism.Nodes.TheStart.unlocks = nil, nil, { "MoreOof", "Late" }
    UI:setFlag("autoTree", false)
    UI:setFlag("autoPrism", false)
    run(5)
    check("puts that setting back", get("EXTRA", "SETTINGS", "Max UI Tree Upg.") == false and asked("ToggleSetting") == 2, asked("ToggleSetting"))
    wallet("Oof", 1e7)
    set("40", "FEATURES", "NOOBS", "Cooker", "Level")
    local starter = n("FEATURES", "NOOBS", "Starter", "Level")
    UI:setFlag("autoNoobs", true)
    run(4)
    UI:setFlag("autoNoobs", false)
    check("Max on noobs", asked("UpgradeNoobMax") >= 1 and n("FEATURES", "NOOBS", "Starter", "Level") > starter + 3, asked("UpgradeNoobMax") .. " " .. n("FEATURES", "NOOBS", "Starter", "Level") - starter)
    set("0", "FEATURES", "PrestigeAmount")

    -- a tree node while you are at the event yourself
    LP.UPGRADE_TREES.StarterTree:ClearAllChildren()
    set("2", "FEATURES", "PrestigeAmount")
    set(true, "SIMPLE_VALUES", "InChristmasZone")
    me().CFrame = CFrame.new(-15296, 32, 16954)
    wallet("Oof", 1000)
    UI:setFlag("autoTree", true)
    run(8)
    check("tree: does not pull you out of the event", at() == "-15296 32 16954" and shown("somewhere else") and n("UPGRADE_TREES", "StarterTree", "First") == 0, at())
    UI:setFlag("autoTree", false)
    UI:setFlag("autoTycoon", true)
    run(2)
    check("tree: forgotten when switched off", not shown("somewhere else"))
    UI:setFlag("autoTycoon", false)
    run(1)
    set(false, "SIMPLE_VALUES", "InChristmasZone")
    me().CFrame = CFrame.new(1143, 26, -593)
    set("0", "FEATURES", "PrestigeAmount")
    run(1)

    -- resets
    wallet("Rebirth", 100)
    wallet("Oof", 2e4)
    UI:setFlag("autoRebirth", true)
    run(5)
    check("no rebirth for next to nothing", asked("Rebirth") == 0 and shown("Waiting until that is 100%"))
    wallet("Oof", 3e6)
    run(20)
    check("rebirth when it pays off", asked("Rebirth") == 1 and money("Rebirth") >= 400, money("Rebirth"))
    set("10", "UPGRADES", "Rebirth", "MoreOof")
    wallet("Oof", 3e8)
    run(20)
    check("no rebirth when there is nothing left to buy", asked("Rebirth") == 1 and shown("nothing left to buy"))
    UI:setFlag("autoRebirth", false)
    wallet("Oof", 5e6)
    UI:setFlag("autoPrestige", true)
    run(3)
    check("prestige waits for the price", asked("Prestige") == 0 and shown("Next costs 10M Oof") or shown("Next costs 10.00M Oof"))
    income = 5e5
    LP.UPGRADES.Oof:ClearAllChildren()
    UI:setFlag("autoBuy", true)
    set("5", "UPGRADES", "Oof", "Good")
    run(20)
    check("prestiges when it can", n("FEATURES", "PrestigeAmount") == 1, money("Oof"))
    income = 0
    UI:setFlag("autoPrestige", false)
    UI:setFlag("autoBuy", false)

    -- places
    UI:setFlag("autoFire", true)
    run(6)
    check("stands on the fire button", near(1080, -675) and money("Fire") > 0, at())
    UI:setFlag("autoRunes", true)
    wallet("Fire", 10000)
    run(35)
    check("rolls runes when there is Fire", asked("roll") >= 4, asked("roll"))
    run(20)
    check("keeps its share, then back to the button", near(1080, -675) and money("Fire") > 6000, at() .. " " .. money("Fire"))
    LP.Character:FindFirstChildOfClass("Humanoid").MoveDirection = V(1, 0, 0)
    me().CFrame = CFrame.new(1100, 26, -600)
    run(2)
    check("lets you walk", at() == "1100 26 -600", at())
    LP.Character:FindFirstChildOfClass("Humanoid").MoveDirection = V()
    run(7)
    check("and goes on afterwards", at() ~= "1100 26 -600", at())

    wallet("Fire", 1e9)
    local press, roll = 0, 0
    for _ = 1, 100 do
        run(1)
        if near(1080, -675) then press += 1 elseif near(1114, -644) then roll += 1 end
    end
    check("rich: runes and the button take turns", press >= 25 and roll >= 25, press .. " " .. roll)


    -- runes wait for an upgrade that is close (the button gives 100 a second)
    ups.List.Oof.Good.max, ups.List.Oof.Poor.max, ups.List.Rebirth.MoreOof.max = function() return 0 end, function() return 0 end, function() return 0 end
    ups.List.Fire.MoreOof.cost = function(level) return level == 1 and 20000 or 1e6 end
    wallet("Fire", 3000)
    UI:setFlag("autoRunes", false)
    run(15)
    UI:setFlag("autoBuy", true)
    run(2)
    UI:setFlag("autoRunes", true)
    wallet("Fire", 14000)
    local rolls = asked("roll")
    run(40)
    check("runes wait for a close upgrade", asked("roll") == rolls and near(1080, -675) and shown("Runes wait, because Fire Oof is close"), asked("roll") - rolls)
    run(35)
    check("then buys it", n("UPGRADES", "Fire", "MoreOof") == 1, money("Fire"))
    wallet("Fire", 14000)
    run(45)
    check("runes go on when the next one is far away", asked("roll") > rolls, asked("roll") - rolls)
    LP.UPGRADES.Fire:ClearAllChildren()
    run(35)
    rolls = asked("roll")
    for _ = 1, 25 do
        wallet("Fire", 14000)
        run(10)
    end
    check("runes never wait forever", asked("roll") > rolls + 5 and asked("roll") < rolls + 90, asked("roll") - rolls)
    wallet("Fire", 14000)
    UI:setFlag("runeWait", false)
    rolls = asked("roll")
    run(45)
    check("without waiting they take turns", asked("roll") > rolls + 5, asked("roll") - rolls)
    UI:setFlag("runeWait", true)
    UI:setFlag("autoBuy", false)

    -- the event
    block(1, -15300, Color3.fromRGB(245, 250, 255))
    block(2, -15304, Color3.fromRGB(200, 220, 240))
    UI:setFlag("timeMode", "Christmas First")
    UI:setFlag("xmasDig", true)
    run(25)
    check("goes to the event, digs and sells", digs >= 5 and asked("sold") >= 1 and money("Snow") >= 100, digs .. " " .. asked("sold"))
    check("only digs what the shovel can", #wrong == 0, table.concat(wrong, ", "))
    check("digs at the speed of the game", digs <= 25, digs)
    UI:setFlag("xmasBuy", true)
    run(5)
    check("buys event upgrades", n("UPGRADES", "Snow", "MoreSnow") >= 1)
    UI:setFlag("xmasBuy", false)
    wallet("Snow", 600)
    UI:setFlag("xmasNoobs", true)
    run(8)
    check("buys a snow noob", get("FEATURES", "SNOW_NOOBS", "Elf", "Unlocked") == true, at())
    UI:setFlag("xmasGifts", true)
    run(6)
    check("no gifts before bell level 15", asked("gift") == 0)
    set("15", "FEATURES", "CHRISTMAS_BELL", "Level")
    run(15)
    check("delivers gifts", asked("gift") >= 2, asked("gift"))
    field:ClearAllChildren()
    UI:setFlag("timeMode", "Take Turns")
    run(40)
    check("nothing to dig: back to the main game", get("SIMPLE_VALUES", "InChristmasZone") == false or asked("gift") >= 4, at())
    for _, flag in ipairs({ "xmasDig", "xmasGifts", "xmasNoobs", "autoFire", "autoRunes" }) do UI:setFlag(flag, false) end
    run(4)
    check("everything off: back in Realm 1", get("SIMPLE_VALUES", "InChristmasZone") == false and shown("Free"), at())

    -- later prestiges
    set("5", "FEATURES", "PrestigeAmount")
    wallet("Cash", 5000)
    UI:setFlag("autoTycoon", true)
    run(10)
    check("builds the tycoon", get("FEATURES", "TYCOON", "Conveyor") == true and get("FEATURES", "TYCOON", "Dropper_1") == true, at())
    UI:setFlag("autoTycoon", false)
    UI:setFlag("autoTiers", true)
    run(6)
    check("rolls tiers", asked("tier") >= 2, asked("tier"))
    UI:setFlag("autoTiers", false)
    UI:setFlag("autoFactories", true)
    run(4)
    check("buys and merges factories", asked("BuyFactory") >= 1 and asked("MergeFactory") == 1, asked("MergeFactory"))
    UI:setFlag("autoFactories", false)
    wallet("Cash", 9000)
    UI:setFlag("autoTycoonReset", true)
    run(3)
    check("tycoon reset waits for the price", asked("Tycoon") == 0)
    wallet("Cash", 20000)
    run(3)
    check("tycoon reset", asked("Tycoon") == 1, asked("Tycoon"))
    UI:setFlag("autoTycoonReset", false)

    -- free things
    UI:setFlag("autoQuests", true)
    UI:setFlag("autoCalendar", true)
    run(12)
    check("claims only finished quests", asked("ClaimQuest") == 1 and get("FEATURES", "QUESTS", "Daily", "Quests", "BuyUpgrades", "Claimed") == true)
    check("claims only the free days", asked("ClaimXmasCalendarDay") == 2, asked("ClaimXmasCalendarDay"))
    UI:setFlag("autoQuests", false)
    UI:setFlag("autoCalendar", false)
    check("never asks for something wrong", #wrong == 0, table.concat(wrong, ", "))
end
