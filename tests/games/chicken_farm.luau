-- A small copy of the farm: eggs, a lucky block the server refuses, and the game's own modules. The Eggs folder loads late.
local RS = game:GetService("ReplicatedStorage")
local asked, sent = {}, {} -- request -> how often, egg -> how often
local save = { Cash = 0, Rebirth = 0, Eggs = 0, CashCollect = 0, EquippedLuckyBlock = 0, AwardedChicken = 0, TotalChickens = 1, LastObbyClaim = 0 }

local modules, tables = make("Folder", "Modules", RS), make("Folder", "Tables", RS)
MODULES[make("ModuleScript", "Paper", RS)] = {
    Stats = { IsLoaded = function() return true end, GetValue = function(name) return save[name] end },
    Network = {
        InvokeServer = function(name) asked[name] = (asked[name] or 0) + 1 return false, "no" end,
        FireServer = function(name, egg) if name == "Collect Egg" then sent[egg] = (sent[egg] or 0) + 1 end end,
    },
    GlobalEvents = { IsActive = function() return false end, GetBoost = function() return 1 end },
    Number = { format = function(n) return tostring(n) end },
}
MODULES[make("ModuleScript", "Chickens", make("Folder", "Shared", modules))] = {
    OBBY_COOLDOWN = 900, KeepUp = function() return 1 end, GetRebirthReq = function() return 1000 end, GetRebirthBoost = function() return 1 end,
    GetLuckyBlockCost = function() return 10 end, GetBulkBuyCost = function() return 1e9 end, GetProcessAmount = function() return 1 end,
    GetUpgradeBoost = function() return 1 end, GetProcessCost = function() return 1e9 end, GetUpgTierCost = function() return nil end, GetBuyTierCap = function() return 1 end,
    IsValidUpgrade = function() return false end,
}
MODULES[make("ModuleScript", "Chickens", tables)] = { { Name = "White" }, { Name = "Brown" } }

function GAME_TEST(UI, check)
    UI:setFlag("eggs", true)
    UI:setFlag("luckyBlocks", true)
    run(2)
    local eggs = make("Folder", "Eggs", workspace)
    local function egg(name, attribute)
        local e = make("Part", name, nil)
        e:SetAttribute(attribute, 1)
        e.Parent = eggs
        return e
    end
    local one = egg("one", "Tier")
    run(3)
    check("collects eggs, also when their folder loads after the hub", sent.one == 1 and one.Parent == nil, sent.one)
    egg("two", "Tier")
    run(3)
    check("each egg once", sent.one == 1 and sent.two == 1, sent.two)
    local block = egg("block", "LuckyBlock")
    run(40)
    check("a lucky block the server refuses is tried 5 times", asked["Collect Lucky Block"] == 5, asked["Collect Lucky Block"])
    eggs:Destroy()
    UI:setFlag("eggs", false)
    UI:setFlag("luckyBlocks", false)
end
