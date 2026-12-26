-- A small copy of the game: flat ground, monsters that can be beaten, marked attacks, quest boards and the game's own settings.
-- parts: 6
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
CLASS.Vector3Value = { Value = Vector3.new() }
ISA.ValueBase.Vector3Value = 1

GAME = { asked = {}, casts = {}, dodges = 0, hits = 0, blocked = 0, xp = 0, killed = {}, settings = { AutoM1 = false, AutoSkills = false, AutoOpenChests = false, ItemMagnet = false, AutoSkillsStamina = "" }, sets = {},
    cooldown = 0, parryTill = 0, safeTill = 0, stamina = 1, owned = { Parry = true }, heals = 0, sprints = 0 }
local function me() return LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") end
local function serverNow() return workspace:GetServerTimeNow() end

-- Ground at height 0 everywhere, no walls
function M:Raycast(from, along)
    if along.Y < 0 and math.abs(along.Y) > math.abs(along.X) + math.abs(along.Z) then return { Position = Vector3.new(from.X, 0, from.Z) } end
    return nil
end
-- You can't stand inside the quest board
local create = M.CreatePath
function M:CreatePath()
    local path = create(self)
    local compute = path.ComputeAsync
    function path:ComputeAsync(a, b)
        compute(self, a, b)
        if (Vector3.new(b.X, 0, b.Z) - Vector3.new(0, 0, -200)).Magnitude < 5 then path.Status = Enum.PathStatus.NoPath end
    end
    return path
end
getgenv().firesignal = function(signal) signal:Fire() end
getgenv().fireproximityprompt = function(prompt)
    if prompt.Name == "TalkPrompt" then return GAME.talk(prompt) end
    local chest = prompt.Parent.Parent
    GAME.prompts = (GAME.prompts or 0) + 1
    if (prompt.Parent.CFrame.Position - me().CFrame.Position).Magnitude <= 12 then chest:SetAttribute("OpenedAt", serverNow()) end
end
local going = nil
function M:Move(dir) going = dir end

-- Data ---------------------------------------------------------------------------------------------
local function value(class, name, parent, v) return make(class, name, parent, { Value = v }) end
local function saves(plr, level, weapon)
    local data = make("Folder", "Data", plr)
    local progress = make("Folder", "Progression", data)
    value("NumberValue", "Level", progress, level)
    value("NumberValue", "Experience", progress, 0)
    value("NumberValue", "RaceRolls", data, 5)
    value("NumberValue", "LineageRolls", data, 5)
    value("NumberValue", "BlessingRolls", data, 0)
    local wears = make("Folder", "Equipment", data)
    value("StringValue", "Weapon", wears, weapon)
    value("StringValue", "WeaponId", wears, "")
    value("StringValue", "Armor", wears, "")
    local slots = make("Folder", "Accessories", wears)
    value("StringValue", "Slot1", slots, "")
    value("StringValue", "Slot2", slots, "")
    local bag = make("Folder", "Inventory", data)
    for _, name in ipairs({ "Weapons", "Armors", "Accessories", "Materials" }) do make("Folder", name, bag) end
    value("NumberValue", "Marks", make("Folder", "Currencies", data), 0)
    make("Folder", "SkillTrees", data)
    local quests = make("Folder", "Quests", data)
    make("Folder", "Active", quests)
    make("Folder", "Taken", quests)
    return data
end
local data = saves(LP, 5, "IronSpear")
for name, v in pairs({ Race = "Human", Lineage = "Inuzuka", Blessing = "StarPlatinum", Height = 70 }) do LP:SetAttribute(name, v) end

local modules = make("Folder", "Modules", RS)
local folders = { Data = make("Folder", "Data", modules), Controllers = make("Folder", "Controllers", modules), Packages = make("Folder", "Packages", modules) }
local function module(folder, name, content) MODULES[make("ModuleScript", name, folders[folder])] = content return content end

local MOBS = {
    Slime = { displayName = "Slime", level = 1, health = 8, experience = 5 },
    Boar = { displayName = "Boar", level = 3, health = 29, experience = 12 },
    Wolf = { displayName = "Wolf", level = 4, health = 58, experience = 25 },
    Crab = { displayName = "Rock Crab", level = 14, health = 201, experience = 110 },
    SeaMonster = { displayName = "Sea Monster", level = 4, health = 20, experience = 500 },
    Ghost = { displayName = "Ghost", level = 1, health = 1, experience = 30, flying = true },
    Shaman = { displayName = "Shaman", level = 5, health = 20, experience = 900 }, -- only in a dungeon far away
    Kodo = { displayName = "Mossback Elder", level = 5, health = 100, experience = 900, boss = true },
    Golem = { displayName = "Golem", level = 6, health = 60, experience = 900, boss = true }, -- in an arena behind a portal
    Titan = { displayName = "Titan", level = 30, health = 60, experience = 900, boss = true },
}
module("Data", "Mobs", { GetByName = function(id) return MOBS[id] end })
local function gun(class, level, damage, swing, crit, more) return { Class = class, LevelRequirement = level, Damage = damage, AttackSpeed = swing, CriticalChance = crit, Weight = more or 6 } end
local GEAR = {
    Weapons = { Bow = { Class = "Bow", Projectile = { Range = 120 } }, IronSpear = gun("Spear", 1, 4, 0.5, 0), LongSpear = gun("Spear", 5, 5, 0.5, 0), GreatSpear = gun("Spear", 7, 9, 0.5, 0), KingSpear = gun("Spear", 20, 50, 0.5, 0),
        Knife = gun("OneHanded", 1, 5.5, 0.5, 0), Katana = gun("OneHanded", 1, 9, 0.5, 0), ForgeSpear = gun("Spear", 5, 7, 0.5, 0), LongBow = { Class = "Ranged", LevelRequirement = 1, Damage = 90, AttackSpeed = 1, Projectile = { Range = 120 } } },
    Armors = { Rags = { Health = 30, Defense = 0, Weight = 4, LevelRequirement = 1 }, Plate = { Health = 70, Defense = 0, Weight = 12, LevelRequirement = 4 }, Crown = { Health = 500, Weight = 1, LevelRequirement = 50 }, Mail = { Health = 150, Weight = 9, LevelRequirement = 5 } },
    Accessories = { Shield = { Defense = 0.06, Slot = "Back", Weight = 4 }, Cape = { Defense = 0.1, Slot = "Back", Weight = 2 }, Hat = { Defense = 0.02, Slot = "Head", Weight = 1 }, Halo = { Defense = 0.9, Slot = "Head", Cosmetic = true } },
}
for folder, list in pairs(GEAR) do
    for id, def in pairs(list) do def.DisplayName = id:gsub("(%l)(%u)", "%1 %2") end
    module("Data", folder, { GetByName = function(id) return list[id] end })
end
module("Data", "Quality", { GetDamageMultiplier = function(q) return type(q) == "number" and 1 + (q - 50) / 50 * 0.3 or 1 end })
module("Data", "Upgrades", { MaxLevel = 20, Crystals = { Common = "CommonCrystal" }, Fee = function() return 25 end, Chance = function(n) return 0.95 - n * 0.042 end, Multiplier = function(n) return 1 + (n or 0) * 0.05 end })
module("Data", "Balance", { CritMultiplier = 2, MaxHealth = function(n) return 95 + n * 5 end })
module("Data", "Builds", { MediumFrom = 15 })
module("Data", "SkillTrees", { TreeFor = function(def) return def.Class end, Decode = function() return {} end, WithGiven = function(_, nodes) return nodes end, Bonuses = function(tree) return { Damage = tree == "Spear" and 0.1 or 0 } end })
module("Data", "Rarities", { FindItem = function(id) return "Things", "Common", { DisplayName = id:gsub("(%l)(%u)", "%1 %2") } end })
module("Data", "Onboarding", { Places = { Blacksmith = Vector3.new(0, 3, -300) } })
local RECIPES = {
    ForgeSpear = { Category = "Weapons", Marks = 100, Materials = { { "Iron", 6 }, { "Wood", 2 } } },
    KingSpear = { Category = "Weapons", Marks = 1, Materials = {} }, -- not for your level
    Mail = { Category = "Armors", Marks = 60, Materials = { { "Iron", 5 }, { "BoarHide", 4 } } },
    Rags = { Category = "Armors", Marks = 1, Materials = {} },
}
module("Data", "Recipes", { Order = { "ForgeSpear", "KingSpear", "Mail", "Rags" }, List = RECIPES, Locked = function() return false end, CurrentFloor = function() return 1 end,
    Level = function(id) return (GEAR.Weapons[id] or GEAR.Armors[id]).LevelRequirement end })
local races = { Human = {}, PeakHuman = { Damage = 0.05 }, Monarch = { Damage = 0.3, Perks = { "+30% damage" } }, Beastkin = {} }
local function definitions(list, rarity) for id, def in pairs(list) do def.Name, def.Rarity = def.Name or id, def.Rarity or rarity end return list end
module("Data", "Races", { Definitions = definitions(races, "Common"), Chance = function(id) return ({ Human = 0.9, PeakHuman = 0.05, Beastkin = 0.04, Monarch = 0.01 })[id] end,
    StatFor = function(plr, stat) return (races[plr:GetAttribute("Race")] or {})[stat] or 0 end })
local lineages = { Inuzuka = { Effects = { Damage = 0.05, AttackSpeed = 0.05 } }, Gojo = { Effects = { Damage = 0.15, Defense = 0.2 } }, Kamado = { Effects = { BladeDamage = 0.2 } } }
module("Data", "Lineages", { Definitions = definitions(lineages, "Uncommon"), Chance = function() return 0.02 end,
    Effects = function(id) return (lineages[id] or { Effects = {} }).Effects end, IsBlade = function(w) return w.Class == "Rapier" end })
module("Data", "Blessings", { Definitions = definitions({ StarPlatinum = { Name = "Star Platinum" }, Godspeed = {} }, "Legendary"), Chance = function() return 1 / 7 end })

local function quest(name, mob, count, level, tier, extra)
    local q = { Name = name, Objective = { Kind = "Defeat", Mob = mob, Count = count }, LevelRequirement = level, Tier = tier, Order = 1 }
    for k, v in pairs(extra or {}) do q[k] = v end
    return q
end
local Q
Q = module("Data", "Quests", {
    MaxActive = 3, TierOrder = { "F", "C", "B", "A", "S" }, Floor = 1,
    Definitions = {
        SlimeSweep = quest("Slime Sweep", "Slime", 4, 1, "F"), BoarTrouble = quest("Boar Trouble", "Boar", 4, 1, "F"), BoarBane = quest("Boar Bane", "Boar", 6, 4, "C"),
        FarBoars = quest("Far Boars", "Boar", 3, 1, "S"), FarWolves = quest("Far Wolves", "Wolf", 3, 1, "S"), FarSlimes = quest("Far Slimes", "Slime", 3, 1, "S"),
        GhostLights = quest("Ghost Lights", "Ghost", 3, 1, "S"), Masks = quest("Masks", "Shaman", 3, 5, "S"),
        CrabHunt = quest("Crab Hunt", "Crab", 4, 14, "A"), Deep = quest("Deep Trouble", "SeaMonster", 3, 4, "S"), Elder = quest("The Elder", "Kodo", 1, 5, "S", { Miniboss = true }),
        MinibossKodo = quest("Miniboss: Elder", "Kodo", 1, 5, "S", { Miniboss = true }), MinibossTitan = quest("Miniboss: Titan", "Titan", 1, 30, "S", { Miniboss = true }),
        FindLazyDave = { Name = "Find Lazy Dave", Tier = "F", LevelRequirement = 1, Enabled = false, Outside = true, Objective = { Kind = "Visit", Area = "LazyDave", Spot = Vector3.new(-300, 3, 200), Radius = 25, Count = 1 } },
        FindDaveSpot = { Name = "Find Dave a better spot", Tier = "A", LevelRequirement = 1, Enabled = false, Outside = true, Objective = { Kind = "Visit", Area = "DaveSpot", Spot = Vector3.new(-400, 3, 100), Radius = 24, Count = 1 } },
        Nowhere = { Name = "Go Nowhere", Tier = "F", LevelRequirement = 1, Enabled = false, Outside = true, Objective = { Kind = "Visit", Area = "Nowhere", Spot = Vector3.new(-330, 3, 260), Radius = 20, Count = 1 } },
    },
    Boards = { Town = { Name = "Town Square", Mobs = { "Slime", "Boar", "Wolf" } }, Far = { Name = "Far Board", Mobs = { "Crab" } } },
    BoardModels = function() return { Town = GAME.board, Far = GAME.farBoard } end,
    Offers = function(_, id) return id == "Far" and { "FarBoars", "FarWolves", "FarSlimes" } or { "SlimeSweep", "BoarTrouble", "BoarBane", "CrabHunt", "Deep", "Elder", "GhostLights", "Masks" } end,
    MinibossOffers = function(_, id) return id == "Town" and { "MinibossKodo", "MinibossTitan" } or {} end, MinibossHour = function(t) return math.floor(t / 3600) end,
    Window = function(t) return math.floor(t / 900) end, SecondsLeft = function(t) return 900 - t % 900 end, OnThisFloor = function() return true end,
})

-- The game's own controls ----------------------------------------------------------------------------
module("Controllers", "Settings", { Get = function(key) return GAME.settings[key] end, Set = function(key, v) GAME.settings[key] = v table.insert(GAME.sets, key .. "=" .. tostring(v)) end })
module("Controllers", "AutoFarm", { Usable = function() return { "RapidThrusts", "Stand" } end })
module("Data", "Skills", { Get = function(id) return id == "RapidThrusts" and { Stamina = 0.45 } or {} end })
module("Controllers", "Skills", {
    Has = function(id) return GAME.owned[id] == true end,
    GetCooldown = function(id) return id == "Parry" and math.max(0, GAME.cooldown - os.clock()) or 0 end,
    CanAfford = function() return GAME.stamina >= 0.1 end,
    Cast = function(id)
        table.insert(GAME.casts, id)
        if id == "KiHeal" then
            local hum = LP.Character:FindFirstChildOfClass("Humanoid")
            GAME.heals += 1
            hum.Health = math.min(100, hum.Health + 25)
        end
        if id ~= "Parry" then return end
        GAME.stamina -= 0.1
        task.delay(0.048, function() -- the server hears it a little later
            GAME.parryTill = serverNow() + 0.52
            GAME.cooldown = os.clock() + 0.8
        end)
    end,
})
local buttons = {
    Dodge = function(_, state)
        if state ~= Enum.UserInputState.Begin or os.clock() < (GAME.dodgeReady or 0) or os.clock() < (GAME.busyTill or 0) then return end
        GAME.dodges += 1
        GAME.dodgeReady = os.clock() + 1.5
        LP:SetAttribute("LastDodgeAt", os.clock())
        task.delay(0.048, function() GAME.safeTill = serverNow() + 0.4 end)
    end,
    Run = function()
        GAME.sprints += 1
        LP.Character:SetAttribute("Sprinting", LP.Character:GetAttribute("Sprinting") ~= true)
    end,
}
local touch = module("Controllers", "TouchControls", { Bind = function(name, fn) buttons[name] = fn end })
getgenv().getupvalues = function(fn) return fn == touch.Bind and { "x", buttons } or {} end

local handlers = {}
local event, client = {}, { Events = { VFX = { Handlers = handlers } } }
task.delay(4, function() client.Events.VFX.Event = event end) -- the game needs a moment before it listens itself
function event.OnEvent(self, fn) table.insert(handlers, fn) return self end
GAME.handlers = handlers
local taking = false
local request = { Request = function(_, ask)
    table.insert(GAME.asked, ask)
    if taking then GAME.double = true end
    taking = true
    local promise = {}
    function promise:andThen(fn)
        task.delay(0.2, function()
            taking = false
            local root, active, own = me(), data.Quests.Active, 0
            for _, q in ipairs(active:GetChildren()) do if not Q.Definitions[q.Name].Outside then own += 1 end end
            local ok = ask.Action == "Take" and root ~= nil and (root.CFrame.Position - GAME.board:GetPivot().Position).Magnitude <= 30 and own < 3 and not GAME.refuse
            if ok then
                value("NumberValue", ask.Id, active, 0)
                value("NumberValue", ask.Id, data.Quests.Taken, Q.Definitions[ask.Id].Miniboss and -Q.MinibossHour(serverNow()) or Q.Window(serverNow()))
            end
            fn({ ok = ok, message = not ok and "Not now" or nil })
        end)
        return promise
    end
    function promise:catch() return promise end
    return promise
end }
-- The bag and the blacksmith
GAME.gear, GAME.gearCount, GAME.luck = {}, 0, true
local function own(folder, id, quality)
    GAME.gearCount += 1
    local item = make("Folder", ("uid%03d"):format(GAME.gearCount), data.Inventory[folder])
    value("StringValue", "ItemId", item, id)
    value("NumberValue", "UpgradeLevel", item, 0)
    if quality then value("NumberValue", "Quality", item, quality) end
    return item.Name
end
GAME.own = own
local function wearOrForge(name, ask)
    local wears, bag, root = data.Equipment, data.Inventory, me()
    local function item(folder) return bag[folder]:FindFirstChild(ask.Id) end
    local function fits(it, folder) return it and (GEAR[folder][it.ItemId.Value].LevelRequirement or 1) <= data.Progression.Level.Value end
    if GAME.refuseGear then return { ok = false, message = "Not in a fight" } end
    if name == "Inventory" then
        if ask.Action == "Equip" and fits(item("Weapons"), "Weapons") then wears.WeaponId.Value, wears.Weapon.Value = ask.Id, item("Weapons").ItemId.Value return { ok = true } end
        if ask.Action == "EquipArmor" and fits(item("Armors"), "Armors") then wears.Armor.Value = ask.Id return { ok = true } end
        for _, slot in ipairs({ wears.Accessories.Slot1, wears.Accessories.Slot2 }) do
            if ask.Action == "EquipAccessory" and slot.Value == "" and item("Accessories") then slot.Value = ask.Id return { ok = true } end
            if ask.Action == "UnequipAccessory" and slot.Value == ask.Id then slot.Value = "" return { ok = true } end
        end
        return { ok = false, message = "Can't do that" }
    end
    local marks = data.Currencies.Marks
    local function spend(name, n) local v = bag.Materials:FindFirstChild(name) if not v or v.Value < n then return false end v.Value -= n return true end
    if (root.CFrame.Position - Vector3.new(0, 3, -300)).Magnitude > 18 then return { ok = false, message = "Come to the forge" } end
    if ask.Action == "Craft" then
        for _, need in ipairs(RECIPES[ask.Id].Materials) do if not spend(need[1], need[2]) then return { ok = false, message = "Missing materials" } end end
        marks.Value -= RECIPES[ask.Id].Marks
        own(RECIPES[ask.Id].Category, ask.Id, RECIPES[ask.Id].Category == "Weapons" and 62 or nil)
        return { ok = true, Quality = 62 }
    elseif ask.Action == "Upgrade" and item("Weapons") and spend("CommonCrystal", 1) then
        marks.Value -= 25
        if not GAME.luck then return { ok = true, Success = false } end
        item("Weapons").UpgradeLevel.Value += 1
        return { ok = true, Success = true, Level = item("Weapons").UpgradeLevel.Value }
    end
    return { ok = false, message = "That didn't work" }
end
local function gearRequest(name)
    return { Request = function(_, ask)
        table.insert(GAME.gear, ask)
        local promise = {}
        function promise:andThen(fn) task.delay(0.2, function() fn(wearOrForge(name, ask)) end) return promise end
        function promise:catch() return promise end
        return promise
    end }
end
local gearRequests = { Inventory = gearRequest("Inventory"), Forge = gearRequest("Forge") }
module("Packages", "NetRay", { Client = client, RegisterRequestEvent = function(_, name) return name == "Quests" and request or gearRequests[name] end })

-- The map --------------------------------------------------------------------------------------------
local bodies = make("Folder", "Alive", workspace)
local mobs = make("Folder", "Mobs", bodies)
local board = make("Model", "QuestBoard", workspace)
make("Part", "HumanoidRootPart", board, { CFrame = CFrame.new(0, 0, -200) })
GAME.board = setmetatable({}, { __index = function(_, k) if k == "GetPivot" then return function() return CFrame.new(0, 0, -200) end end return board[k] end })
GAME.farBoard = { GetPivot = function() return CFrame.new(1500, 0, 0) end }
local places = { Slime = { { -150, -60 } }, Boar = { { 60, 0 }, { 200, 40 } }, Wolf = { { 0, 1200 } }, Crab = { { -500, 0 } }, SeaMonster = { { 20, 20 } }, Kodo = { { 25, 30 } }, Ghost = { { 200, -120 } }, Shaman = { { 0, -6000 } } }
local areas = make("Folder", "QuestAreas", RS)
for id, list in pairs(places) do
    local area = make("Folder", id, areas)
    for i, p in ipairs(list) do value("Vector3Value", tostring(i), area, Vector3.new(p[1], 0, p[2])) end
end
local born = {}
local function spawnMob(id, x, z)
    local m = make("Model", id .. "-" .. math.random(1e6), mobs)
    m:SetAttribute("MobType", id)
    make("Part", "HumanoidRootPart", m, { CFrame = CFrame.new(x, 3, z), Size = Vector3.new(4, 4, 4) })
    make("Humanoid", "Humanoid", m, { Health = MOBS[id].health, MaxHealth = MOBS[id].health })
    return m
end
GAME.spawnMob = spawnMob
local function fill()
    for id, list in pairs(places) do
        for i, p in ipairs(list) do
            for n = 1, 3 do
                local key = id .. i .. n
                if not born[key] or not born[key].Parent then born[key] = spawnMob(id, p[1] + n * 9 - 18, p[2] + n * 7 - 14) end
            end
        end
    end
end
fill()

-- What the server does -------------------------------------------------------------------------------
local coming, swingAt = {}, 0
function GAME.warn(e) -- a marked attack, for everyone who listens
    e.SentAt = serverNow()
    task.delay(0.03, function() for _, fn in ipairs(handlers) do pcall(fn, e) end end)
    if e.Duration then table.insert(coming, { e = e, at = e.SentAt + e.Duration }) end
end
RunService.Heartbeat:Connect(function(dt)
    dt = type(dt) == "number" and dt or 1 / 60
    local root = me()
    local hum = root and LP.Character:FindFirstChildOfClass("Humanoid")
    if going and root and hum.Health > 0 then
        local fast = LP.Character:GetAttribute("Sprinting") and 26 or 16
        root.CFrame = CFrame.new(root.CFrame.Position + going * fast * dt)
    end
    going = nil
    GAME.stamina = math.min(1, GAME.stamina + 0.08 * dt)
    if LP.Character then LP.Character:SetAttribute("Stamina", GAME.stamina * 100) end
    for i = #coming, 1, -1 do
        local c = coming[i]
        if serverNow() >= c.at then
            table.remove(coming, i)
            local from = c.e.Model:FindFirstChild("HumanoidRootPart")
            local off = root and from and (root.CFrame.Position - from.CFrame.Position)
            if off and Vector3.new(off.X, 0, off.Z).Magnitude <= c.e.Radius then
                if serverNow() < GAME.safeTill or (not c.e.Unparryable and serverNow() < GAME.parryTill) then
                    GAME.blocked += 1
                    if serverNow() < GAME.parryTill then
                        GAME.cooldown = os.clock() + 0.1
                        for _, fn in ipairs(handlers) do pcall(fn, { Request = "Parry", Action = "Parried", Model = LP.Character }) end
                    end
                else
                    GAME.hits += 1
                end
            end
        end
    end
    if GAME.settings.AutoM1 and root and hum.Health > 0 and os.clock() - swingAt > 0.5 then -- the game's own Auto M1
        swingAt = os.clock()
        for _, m in ipairs(mobs:GetChildren()) do
            local at, mh = m:FindFirstChild("HumanoidRootPart"), m:FindFirstChildOfClass("Humanoid")
            if at and mh.Health > 0 and (at.CFrame.Position - root.CFrame.Position).Magnitude - 2 < 11 and not GAME.immortal then
                mh.Health -= 12
                if mh.Health <= 0 then
                    local id = m:GetAttribute("MobType")
                    GAME.killed[id] = (GAME.killed[id] or 0) + 1
                    data.Progression.Experience.Value += MOBS[id].experience
                    for _, q in ipairs(data.Quests.Active:GetChildren()) do
                        local goal = Q.Definitions[q.Name].Objective
                        if goal.Mob == id then
                            q.Value += 1
                            if q.Value >= goal.Count and not GAME.keepDone then task.delay(1, function() q:Destroy() end) end
                        end
                    end
                    task.delay(0.6, function() m:Destroy() task.wait(4) fill() end)
                end
                break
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
    local function pos() return me().CFrame.Position end
    local function put(x, z) me().CFrame = CFrame.new(x, 3, z) end
    local function away(x, z) return (Vector3.new(pos().X, 0, pos().Z) - Vector3.new(x, 0, z)).Magnitude end
    local function kills(id) return GAME.killed[id] or 0 end
    local function off() for _, f in ipairs({ "autoFarm", "autoQuests", "autoParry", "autoDodge", "autoHeal", "pvpParry", "pvpDodge", "pvpSwings", "pvpFace" }) do UI:setFlag(f, false) end run(0.5) end
    local before, enemy, ids
    local function attack(e, wait)
        GAME.hits, GAME.blocked, GAME.casts, GAME.dodges, GAME.stamina = 0, 0, {}, 0, GAME.stamina
        e.Request, e.Model, e.Radius = e.Request or "AttackRing", e.Model or enemy, e.Radius or 9
        GAME.warn(e)
        run(wait or 2.5)
    end
    put(0, 0)
    run(5)
    check("off: does nothing", #GAME.asked == 0 and #GAME.casts == 0 and GAME.dodges == 0 and #GAME.sets == 0 and away(0, 0) < 1, away(0, 0))

    if PART == 1 then -- the build page
    check("build: human is weak, says to spin", shown("Race: Human is weak. Spin.") and shown("Spin. With 5 spins"))
    check("build: right chance", shown(("have a %.0f%% chance"):format(100 * (1 - 0.9 ^ 5))))
    check("build: star platinum stays", shown("Star Platinum is good"))
    LP:SetAttribute("Race", "PeakHuman")
    LP:SetAttribute("Lineage", "Gojo")
    run(3)
    check("build: keeps a good race and lineage", shown("Race: PeakHuman is good.") and shown("Lineage: Gojo is best.") and not shown("Spin. With"))
    check("build: adds up the damage", shown("+20%"))
    LP:SetAttribute("Lineage", "Inuzuka")
    data.LineageRolls.Value = 2
    run(3)
    check("build: careful with the last spins", shown("With only 2 spins left"))
    LP:SetAttribute("Race", "SomethingNew")
    run(3)
    check("build: a new race is no error", shown("SomethingNew is new"))
    LP:SetAttribute("Race", "Human")

    -- farming
    UI:setFlag("autoFarm", true)
    run(12)
    check("farm: uses the game's Auto M1", GAME.settings.AutoM1 == true and GAME.settings.AutoSkills == true)
    check("farm: walks to boars and beats them", kills("Boar") >= 1, ("%d boars, %d studs away"):format(kills("Boar"), away(60, 0)))
    check("farm: leaves bosses and water alone", kills("Kodo") == 0 and kills("SeaMonster") == 0)
    check("farm: no ghosts and no far dungeons", not shown("Looking for Ghost") and not shown("Looking for Shaman") and shown("Boar"))
    local longest, from, since = 0, pos(), os.clock()
    for _ = 1, 340 do
        run(1)
        if (Vector3.new(pos().X, 0, pos().Z) - Vector3.new(from.X, 0, from.Z)).Magnitude > 35 then from, since = pos(), os.clock() end
        longest = math.max(longest, os.clock() - since)
    end
    check("farm: never 5 minutes in one spot", longest < 285, longest)
    check("farm: keeps going", kills("Boar") > 20, kills("Boar"))
    check("farm: shows XP per hour", not shown("Doing\n-"))
    before = kills("Boar")
    GAME.immortal = true
    run(15)
    GAME.immortal = nil
    run(40)
    check("farm: leaves a monster it can't hurt", kills("Boar") > before, kills("Boar") - before)
    LP:SetAttribute("InCreator", true)
    run(1)
    local stayed = pos()
    run(3)
    check("farm: waits in the character creator", (pos() - stayed).Magnitude < 1 and shown("Finish your character first"))
    LP:SetAttribute("InCreator", nil)
    off()
    run(1)
    local spot = pos()
    run(5)
    check("farm off: stands still, your settings are back", (pos() - spot).Magnitude < 1 and GAME.settings.AutoM1 == false and GAME.settings.AutoSkills == false)
    GAME.settings.AutoM1 = true -- you had it on yourself
    UI:setFlag("autoFarm", true)
    run(3)
    off()
    check("farm off: leaves your own Auto M1 on", GAME.settings.AutoM1 == true)
    GAME.settings.AutoM1 = false
    end

    if PART == 2 then -- health
    put(60, 0)
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 20
    UI:setFlag("autoFarm", true)
    run(6)
    check("hurt: backs off", away(60, 0) > 40 and shown("Healing"), away(60, 0))
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 100
    before = kills("Boar")
    run(20)
    check("healed: comes back", kills("Boar") > before)
    off()
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 40
    UI:setFlag("autoHeal", true)
    run(2)
    check("heal: nothing without the skill", GAME.heals == 0)
    GAME.owned.KiHeal = true
    run(2)
    check("heal: until it is enough", GAME.heals == 1, GAME.heals)
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 100
    GAME.owned.KiHeal = nil
    off()

    -- chests and drops
    put(60, 0)
    local chests = make("Folder", "QuestChests", workspace)
    local function chest(owner, x)
        local m = make("Model", "QuestChest", chests)
        m:SetAttribute("OwnerUserId", owner)
        m:SetAttribute("SpawnedAt", serverNow() - 30)
        make("ProximityPrompt", "QuestChestPrompt", make("Part", "Root", m, { CFrame = CFrame.new(x, 3, 100) }))
        return m
    end
    local function drop(owner, x)
        local f = make("Folder", "ItemDrop", workspace)
        local p = make("Part", "Part", f, { CFrame = CFrame.new(x, 1, 50) })
        make("TextLabel", "TextLabel", make("BillboardGui", "BillboardGui", p), { Text = owner .. " (25s)" })
        return f
    end
    LP.DisplayName = "Somebody" -- the labels use the username
    local myChest, theirChest, myDrop, theirDrop = chest(LP.UserId, 120), chest(77, 20), drop(LP.Name, 90), drop("Somebody", 30)
    local tookAt, otherAt = 1e9, 1e9
    UI:setFlag("autoFarm", true)
    for _ = 1, 60 do
        run(0.5)
        if myDrop.Parent and away(90, 50) < 3 then myDrop:Destroy() tookAt = 0 end
        otherAt = math.min(otherAt, away(30, 50))
        if myChest:GetAttribute("OpenedAt") and tookAt == 0 then break end
    end
    check("loot: the game's own chest opener and magnet are on", GAME.settings.AutoOpenChests == true and GAME.settings.ItemMagnet == true)
    check("loot: opens your chest", myChest:GetAttribute("OpenedAt") ~= nil and GAME.prompts == 1, GAME.prompts)
    check("loot: takes your drop", tookAt == 0)
    check("loot: leaves other players' things", theirChest:GetAttribute("OpenedAt") == nil and otherAt > 3, otherAt)
    before = kills("Boar")
    run(15)
    check("loot: farms on afterwards", kills("Boar") > before)
    off()
    check("loot off: your settings are back", GAME.settings.AutoOpenChests == false and GAME.settings.ItemMagnet == false)
    chests:Destroy()
    theirDrop:Destroy()

    -- a sprint you started yourself
    GAME.stamina = 0.1
    LP.Character:SetAttribute("Sprinting", true)
    UI:setFlag("autoFarm", true)
    run(2.5)
    check("farm: keeps stamina for a parry", LP.Character:GetAttribute("Sprinting") == false)
    check("farm: skills only wait when you parry or dodge", GAME.settings.AutoSkillsStamina == "")
    UI:setFlag("autoParry", true)
    run(1)
    check("farm: skills leave stamina for a parry", GAME.settings.AutoSkillsStamina == "RapidThrusts:75", GAME.settings.AutoSkillsStamina)
    off()
    UI:setFlag("autoParry", false)
    check("farm off: skills are as they were", GAME.settings.AutoSkillsStamina == "")
    GAME.settings.AutoSkillsStamina = "Stand:20"
    UI:setFlag("autoFarm", true)
    UI:setFlag("autoParry", true)
    run(4)
    check("farm: your own stamina choice stays", GAME.settings.AutoSkillsStamina == "Stand:20", GAME.settings.AutoSkillsStamina)
    off()
    UI:setFlag("autoParry", false)
    GAME.settings.AutoSkillsStamina = ""
    GAME.stamina = 1

    -- attacks
    put(400, 400)
    enemy = GAME.spawnMob("Wolf", 406, 400)
    attack({ Duration = 1 })
    check("parry off: lets it hit", GAME.hits == 1 and #GAME.casts == 0)
    UI:setFlag("autoParry", true)
    for _, took in ipairs({ 0.3, 0.6, 1, 1.7 }) do
        attack({ Duration = took }, took + 1.5)
        check(("parries an attack of %.1f s, with one try"):format(took), GAME.blocked == 1 and GAME.hits == 0 and #GAME.casts == 1, ("%d hits, %d tries"):format(GAME.hits, #GAME.casts))
    end
    enemy.HumanoidRootPart.CFrame = CFrame.new(Vector3.new(406, 3, 400), Vector3.new(406, 3, 410)) -- looks past you, but the server sees it turn
    attack({ Duration = 1, Radius = 3.5, Offset = CFrame.new(0, 0, 7) })
    check("parries a bite next to you, it can still turn", #GAME.casts == 1, #GAME.casts)
    attack({ Duration = 1, Radius = 3.5, Offset = CFrame.new(0, 0, 7), Unparryable = true })
    enemy.HumanoidRootPart.CFrame = CFrame.new(406, 3, 400)
    attack({ Duration = 1, Radius = 2 })
    check("ignores what doesn't reach you", #GAME.casts == 0)
    attack({ Duration = 1, Unparryable = true })
    check("dodge off: doesn't waste a parry", #GAME.casts == 0 and GAME.dodges == 0 and GAME.hits == 1)
    UI:setFlag("autoDodge", true)
    attack({ Duration = 1, Unparryable = true })
    check("dodges what can't be parried", GAME.dodges == 1 and GAME.hits == 0 and #GAME.casts == 0, GAME.dodges)
    GAME.cooldown = os.clock() + 5
    attack({ Duration = 0.5 })
    check("parry not ready: dodges", GAME.dodges == 1 and #GAME.casts == 0, GAME.dodges)
    GAME.cooldown = 0
    GAME.stamina = 0
    attack({ Duration = 0.5 })
    check("no stamina: doesn't try what the game refuses", GAME.dodges == 0 and #GAME.casts == 0, GAME.dodges)
    GAME.stamina = 1
    GAME.hits, GAME.blocked, GAME.casts = 0, 0, {}
    for _ = 1, 3 do GAME.warn({ Request = "AttackRing", Model = enemy, Radius = 9, Duration = 1 }) run(0.05) end
    run(2.5)
    check("three at once: one parry", #GAME.casts == 1 and GAME.blocked == 3, ("%d tries, %d blocked"):format(#GAME.casts, GAME.blocked))
    attack({ Duration = 1, Request = "BoarRush", Unparryable = true, Action = "Windup", Width = 7, Length = 30, Radius = 0 })
    check("a boar that runs the other way", GAME.dodges == 0, GAME.dodges)
    enemy.HumanoidRootPart.CFrame = CFrame.new(Vector3.new(406, 3, 400), Vector3.new(406, 3, 410)) -- its right side now points at you
    attack({ Duration = 1, Request = "BoarRush", Unparryable = true, Action = "Windup", Width = 7, Length = 30, Radius = 0 })
    check("a boar that runs at you", GAME.dodges == 1, GAME.dodges)
    for _, bad in ipairs({ {}, { Request = 5 }, { Request = "AttackRing" }, { Request = "AttackRing", Model = "x", Duration = "y" }, { Request = "AttackRing", Model = enemy, Duration = 1, BoxWidth = 5 } }) do
        for _, fn in ipairs(handlers) do pcall(fn, bad) end
    end
    run(2)
    check("strange warnings are no problem", UI:getFlag("autoParry") == true and UI:getFlag("autoDodge") == true)
    UI:setFlag("autoParry", true)
    -- in the middle of a swing until just before it lands
    enemy.HumanoidRootPart.CFrame = CFrame.new(406, 3, 400)
    GAME.busyTill = os.clock() + 0.9
    attack({ Duration = 1, Unparryable = true })
    GAME.busyTill = nil
    check("busy with a swing: keeps trying to dodge", GAME.dodges == 1 and GAME.hits == 0, ("%d dodges, %d hits"):format(GAME.dodges, GAME.hits))
    -- something thrown: a rock that comes down on you after a second, and one that goes past
    local function throw(speed)
        GAME.casts = {}
        for _, fn in ipairs(handlers) do fn({ Request = "MobProjectile", Phase = "Windup", Kind = "Rock", Model = enemy, Time = 0.6 }) end
        for _, fn in ipairs(handlers) do fn({ Request = "MobProjectile", Kind = "Rock", From = Vector3.new(440, 3, 400), Velocity = speed, Gravity = 80, Life = 2 }) end
        run(0.6)
        local early = #GAME.casts
        run(1.5)
        return early, #GAME.casts
    end
    local early, all = throw(Vector3.new(-40, 40, 0))
    check("parries a thrown rock, not too early", early == 0 and all == 1, ("%d early, %d in all"):format(early, all))
    early, all = throw(Vector3.new(0, 40, 40))
    check("leaves a rock that goes past", all == 0, all)
    -- the tornado
    enemy:Destroy()
    enemy = GAME.spawnMob("Boar", 406, 400)
    UI:setFlag("autoFarm", true)
    GAME.immortal = true
    put(400, 400)
    GAME.stamina = 1
    run(1)
    GAME.dodges = 0
    for _, fn in ipairs(handlers) do fn({ Request = "LazyGolem", Action = "Tornado", Model = enemy, Duration = 4, Size = 3.4 }) end
    run(1.6)
    local inside = 0
    for _ = 1, 20 do
        run(0.1)
        if away(406, 400) < 22 then inside += 1 end
    end
    check("tornado: out of it and stays out", inside == 0 and GAME.dodges == 1, ("%d times inside, %d dodges"):format(inside, GAME.dodges))
    run(3.5)
    check("tornado over: goes back in", away(406, 400) < 14, away(406, 400))
    -- the Fire King: a rain of fireballs on you and next to you
    local function fire(e) e.Request, e.Model = "FireKing", enemy for _, fn in ipairs(handlers) do fn(e) end end
    put(400, 400)
    GAME.stamina, GAME.dodges = 1, 0
    local burned, balls = 0, {}
    for i = 1, 8 do
        local at = i % 2 == 1 and pos() or pos() + Vector3.new(i % 3 * 6 - 6, 0, 9)
        fire({ Action = "Fireball", Position = at, Radius = 8, Delay = 1.35 })
        table.insert(balls, { at = at, land = os.clock() + 1.35 })
        for _ = 1, 9 do
            run(0.02)
            for n = #balls, 1, -1 do
                if os.clock() >= balls[n].land then
                    if away(balls[n].at.X, balls[n].at.Z) < 8 and serverNow() > GAME.safeTill then burned += 1 end
                    table.remove(balls, n)
                end
            end
        end
    end
    for _ = 1, 80 do
        run(0.02)
        for n = #balls, 1, -1 do
            if os.clock() >= balls[n].land then
                if away(balls[n].at.X, balls[n].at.Z) < 8 and serverNow() > GAME.safeTill then burned += 1 end
                table.remove(balls, n)
            end
        end
    end
    check("fire king: walks out of the fireballs", burned == 0, burned)
    -- a tornado that rushes over you
    run(1)
    local from = pos() + Vector3.new(-30, 0, 0)
    local lineZ, passed = pos().Z, nil
    fire({ Action = "Tornado", From = from, To = from + Vector3.new(70, 0, 0), Radius = 6, RushAt = serverNow() + 1, Travel = 0.5, Linger = 0.45 })
    run(1.2)
    passed = math.abs(pos().Z - lineZ)
    check("fire king: steps aside for a tornado", passed > 6.5, passed)
    -- his breath burns for a second: leaves, and parries more than once when it can't
    enemy:SetAttribute("MobType", "FireKing")
    UI:setFlag("autoFarm", false)
    run(1)
    put(400, 400)
    run(1)
    GAME.stamina, GAME.casts, GAME.cooldown = 1, {}, 0
    attack({ Duration = 2.5, Radius = 31 }, 4.5)
    check("fire king: keeps parrying his breath", #GAME.casts >= 2, #GAME.casts)
    enemy:SetAttribute("MobType", "Boar")
    GAME.immortal = nil
    UI:setFlag("autoFarm", false)
    check("counts what worked", shown("PARRIES THAT WORKED") and not shown("PARRIES THAT WORKED\n0"))
    off()
    end

    if PART == 3 then -- quests
    put(0, 0)
    data.Quests.Taken:ClearAllChildren()
    GAME.asked, GAME.double = {}, nil
    UI:setFlag("autoQuests", true)
    run(30)
    ids = {}
    for _, ask in ipairs(GAME.asked) do ids[ask.Id] = (ids[ask.Id] or 0) + 1 end
    check("quests: walks to the board and takes the right ones", #GAME.asked == 3 and ids.BoarBane == 1 and ids.BoarTrouble == 1 and ids.SlimeSweep == 1, #GAME.asked)
    check("quests: no long walk to a board that is too hard", not shown("Far Board"))
    check("quests: one at a time", not GAME.double)
    check("quests: opens chests by itself", GAME.settings.AutoOpenChests == true)
    for _ = 1, 120 do
        if #data.Quests.Active:GetChildren() == 0 then break end
        run(1)
    end
    run(6)
    check("quests: finishes them all", #data.Quests.Active:GetChildren() == 0, #data.Quests.Active:GetChildren())
    check("quests: doesn't ask twice in the same quarter", #GAME.asked == 3, #GAME.asked)
    check("quests: says that it waits", shown("No quests for your level right now"))
    data.Quests.Taken:ClearAllChildren()
    GAME.refuse, GAME.asked = true, {}
    run(40)
    check("quests: refused, so it stops asking", #GAME.asked == 3 and shown("Not now"), #GAME.asked)
    GAME.refuse = nil
    off()
    check("quests off: chest setting is back", GAME.settings.AutoOpenChests == false)

    -- players
    local other = addPlayer("Rival")
    local body = spawnChar(other, 0)
    saves(other, 30, "Rapier")
    other:SetAttribute("Race", "Monarch")
    other:SetAttribute("Lineage", "Gojo")
    body:FindFirstChild("HumanoidRootPart").CFrame = CFrame.new(20, 3, 0)
    put(0, 0)
    UI:setFlag("esp", true)
    run(1.5)
    check("players: name and level", shown("Rival\nLevel 30"))
    check("players: nobody with PvP on", shown("Nobody here has PvP on."))
    UI:setFlag("espPvp", true)
    run(1)
    check("players: only PvP", not shown("Rival\nLevel 30"))
    body:SetAttribute("PvPOn", true)
    run(1.5)
    check("players: sees PvP", shown("Rival\nLevel 30, PvP") and shown("Rival: level 30"))
    UI:setFlag("esp", false)
    UI:setFlag("espPvp", false)

    -- PvP
    local function strike(extra)
        local e = { Duration = 0.8, Pvp = true, Attacker = body, Model = body, Radius = 25 }
        for k, v in pairs(extra or {}) do e[k] = v end
        attack(e)
    end
    UI:setFlag("autoParry", true)
    strike()
    check("pvp: Auto Parry is only for monsters", #GAME.casts == 0 and GAME.hits == 1)
    off()
    UI:setFlag("pvpParry", true)
    UI:setFlag("pvpDodge", true)
    strike()
    check("pvp: parries", #GAME.casts == 1 and GAME.blocked == 1, #GAME.casts)
    strike({ Unparryable = true })
    check("pvp: dodges", GAME.dodges == 1 and GAME.hits == 0)
    strike({ Attacker = LP.Character, Model = LP.Character })
    check("pvp: not its own attacks", #GAME.casts == 0 and GAME.dodges == 0)
    UI:setFlag("pvpFace", true)
    run(0.5)
    check("pvp: your PvP is off, so no target", shown("Target") and LP.Character:FindFirstChildOfClass("Humanoid").AutoRotate == true)
    LP.Character:SetAttribute("PvPOn", true)
    run(0.5)
    local look = me().CFrame.LookVector
    check("pvp: faces the target", look.X > 0.95 and LP.Character:FindFirstChildOfClass("Humanoid").AutoRotate == false, look.X)
    run(0.8) -- it looks once a second
    check("pvp: warns you", shown("level 30. 25 levels above you, top build"))
    body:FindFirstChild("HumanoidRootPart").CFrame = CFrame.new(300, 3, 0)
    run(0.5)
    check("pvp: too far away, lets go", LP.Character:FindFirstChildOfClass("Humanoid").AutoRotate == true)
    body:FindFirstChild("HumanoidRootPart").CFrame = CFrame.new(10, 3, 0)
    GAME.casts = {}
    for _, fn in ipairs(handlers) do fn({ Request = "RapierSwingEffects", Model = body, Combo = 1 }) end
    run(1)
    check("pvp: normal swings only when you ask", #GAME.casts == 0)
    UI:setFlag("pvpSwings", true)
    LOOK = Vector3.new(-1, 0, 0)
    for _, fn in ipairs(handlers) do fn({ Request = "RapierSwingEffects", Model = body, Combo = 1 }) end
    run(1)
    LOOK = nil
    check("pvp: parries a swing", #GAME.casts == 1, #GAME.casts)
    off()
    check("pvp off: you turn by yourself again", LP.Character:FindFirstChildOfClass("Humanoid").AutoRotate == true)
    removePlayer(other)
    body:Destroy()

    -- dying
    UI:setFlag("autoFarm", true)
    for i = 1, 3 do
        run(2)
        LP.Character:FindFirstChildOfClass("Humanoid").Health = 0
        run(2)
        if i < 3 then check("death " .. i .. ": keeps going", UI:getFlag("autoFarm") == true) end
        spawnChar(LP, 0)
    end
    run(1)
    check("three deaths: stops", UI:getFlag("autoFarm") == false)

    -- the game changed
    local cast = MODULES[folders.Controllers.Skills].Cast
    MODULES[folders.Controllers.Skills].Cast = nil
    enemy = GAME.spawnMob("Wolf", 5, 0)
    UI:setFlag("autoParry", true)
    for _ = 1, 3 do
        GAME.warn({ Request = "AttackRing", Model = enemy, Radius = 30, Duration = 0.6 })
        run(2)
    end
    check("game changed: switches itself off", UI:getFlag("autoParry") == false)
    MODULES[folders.Controllers.Skills].Cast = cast
    enemy:Destroy()
    end

    if PART == 4 then -- quests that send you somewhere
    local dave = make("Model", "LazyDave", workspace)
    local lying = make("Part", "HumanoidRootPart", dave, { CFrame = CFrame.new(-300, 3, 200) })
    make("Part", "Head", dave, { CFrame = CFrame.new(-300, 3, 202) })
    make("ProximityPrompt", "TalkPrompt", lying, { Enabled = true })
    make("Folder", "Completed", data.Quests)
    local state = value("StringValue", "State", make("Folder", "Dave", data), "")
    GAME.answers, GAME.talks = {}, 0
    function GAME.talk(prompt)
        if (prompt.Parent.CFrame.Position - pos()).Magnitude > 12 then return end
        GAME.talks += 1
        LP:SetAttribute("InDialogue", true)
        local box = make("Frame", "Box", make("ScreenGui", "DaveDialogue", LP:FindFirstChildOfClass("PlayerGui")))
        local function ask(names, fn)
            local frame = make("Frame", "Choices", box)
            for _, name in ipairs(names) do
                make("TextButton", name, frame).Activated:Connect(function()
                    table.insert(GAME.answers, name)
                    frame:Destroy()
                    task.delay(0.5, fn, name)
                end)
            end
        end
        ask({ "Bye", "Nerd", "Yeah" }, function(name)
            if name == "Yeah" then
                state.Value = "Active"
                value("NumberValue", "FindDaveSpot", data.Quests.Active, 0)
            end
            ask({ "Next" }, function() ask({ "Bye" }, function()
                box.Parent:Destroy()
                LP:SetAttribute("InDialogue", nil)
            end) end)
        end)
    end
    local watching = RunService.Heartbeat:Connect(function()
        local find, spot = data.Quests.Active:FindFirstChild("FindLazyDave"), data.Quests.Active:FindFirstChild("FindDaveSpot")
        local camera, head = workspace.CurrentCamera, dave.Head.CFrame.Position
        if find and (pos() - head).Magnitude < 24 and camera.CFrame.LookVector:Dot((head - camera.CFrame.Position).Unit) >= 0.75 then
            find:Destroy()
            value("NumberValue", "FindLazyDave", data.Quests.Completed, 1)
        end
        if spot and away(-400, 100) < 24 then
            spot:Destroy()
            state.Value = "Done"
        end
    end)
    workspace.CurrentCamera.CFrame = CFrame.new(Vector3.new(-290, 8, 180), Vector3.new(-290, 8, 100)) -- looks away from him
    put(-200, 100)
    value("NumberValue", "FindLazyDave", data.Quests.Active, 0)
    GAME.asked = {}
    UI:setFlag("autoQuests", true)
    run(12)
    check("dave: walks to him and looks at him", data.Quests.Completed:FindFirstChild("FindLazyDave") ~= nil, away(-300, 200))
    run(20)
    check("dave: talks once and says yes", GAME.talks == 1 and table.concat(GAME.answers, " ") == "Yeah Next Bye", table.concat(GAME.answers, " "))
    check("dave: finds him a better spot", state.Value == "Done", state.Value)
    run(20)
    check("dave: then back to the board", #GAME.asked >= 1 or away(0, -200) < 60, away(0, -200))
    off()
    data.Quests.Active:ClearAllChildren()
    data.Quests.Taken:ClearAllChildren()
    value("NumberValue", "Nowhere", data.Quests.Active, 0)
    GAME.asked = {}
    put(-300, 250)
    UI:setFlag("autoQuests", true)
    run(4)
    check("visit: walks to the spot", away(-330, 260) < 10, away(-330, 260))
    local three = false
    for _ = 1, 100 do
        run(1)
        three = three or shown("3 of 3") and shown("Go Nowhere: 0 of 1")
        if three then break end
    end
    check("visit: nothing happens there, so it goes on, with three board quests next to it", #GAME.asked == 3 and three, #GAME.asked)
    off()
    data.Quests.Active:ClearAllChildren()
    data.Quests.Taken:ClearAllChildren()
    Q.Definitions.Dangerous = { Name = "Dangerous Walk", Outside = true, LevelRequirement = 1, Objective = { Kind = "Visit", Spot = Vector3.new(-600, 3, 260), Radius = 20, Count = 1 } }
    value("NumberValue", "Dangerous", data.Quests.Active, 0)
    local function doing(text)
        for _, d in ipairs(UI.ScreenGui:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text == text then return true end end
        return false
    end
    UI:setFlag("autoQuests", true)
    run(2)
    check("visit: on the way", doing("Dangerous Walk"))
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 0
    run(1)
    spawnChar(LP, 0)
    run(3)
    check("visit: you died on the way, so not again for now", not doing("Dangerous Walk") and UI:getFlag("autoQuests") == true)
    LP:SetAttribute("InDialogue", true) -- a conversation you started yourself
    run(1)
    local stood = pos()
    run(3)
    check("a conversation: stands still", (pos() - stood).Magnitude < 1 and shown("In a conversation"))
    LP:SetAttribute("InDialogue", nil)
    off()
    watching:Disconnect()
    dave:Destroy()
    end

    if PART == 5 then -- bosses
    data.Quests.Active:ClearAllChildren()
    data.Quests.Taken:ClearAllChildren()
    check("bosses: none so far", kills("Kodo") == 0, kills("Kodo"))
    put(0, -150)
    GAME.asked = {}
    UI:setFlag("bosses", true)
    UI:setFlag("autoQuests", true)
    run(8)
    check("bosses: takes the boss quest first, not the one that is too strong", #GAME.asked >= 1 and (GAME.asked[1].Id == "MinibossKodo" or GAME.asked[1].Id == "Elder"), GAME.asked[1] and GAME.asked[1].Id)
    run(50)
    ids = {}
    for _, ask in ipairs(GAME.asked) do ids[ask.Id] = (ids[ask.Id] or 0) + 1 end
    check("bosses: beats it", kills("Kodo") >= 1 and ids.MinibossKodo == 1 and not ids.MinibossTitan, kills("Kodo"))
    off()
    local spawns = make("Folder", "BossSpawns", RS)
    local function bossSpawn(id, x, z, alive)
        local c = make("Folder", id .. "_Place", spawns)
        c:SetAttribute("MobType", id)
        c:SetAttribute("Position", Vector3.new(x, 3, z))
        c:SetAttribute("Alive", alive)
        c:SetAttribute("RespawnAt", alive and 0 or serverNow() + 100)
        return c
    end
    local golemSpawn, elderSpawn = bossSpawn("Golem", 5300, -1850, true), bossSpawn("Kodo", 25, 30, false)
    bossSpawn("Titan", 2300, 700, true)
    local portals = make("Folder", "ArenaPortals", workspace)
    local function portal(name, x, z) make("Part", "PortalSurface", make("Model", name, portals), { CFrame = CFrame.new(Vector3.new(x, 3, z), Vector3.new(x - 10, 3, z)) }) end
    portal("WorldGate", 2268, 853)
    portal("ArenaGate", 5354, -1747)
    GAME.through = 0
    local moving = RunService.Heartbeat:Connect(function()
        if away(2272, 853) < 3 then GAME.through += 1 put(5344, -1747) elseif away(5358, -1747) < 3 then GAME.through += 1 put(2258, 853) end
    end)
    local golem = GAME.spawnMob("Golem", 5300, -1850)
    before = kills("Kodo")
    put(2200, 800)
    run(11) -- the list of kinds is made every 10 seconds
    check("bosses: says how each one is", shown("Golem (level 6): too strong for you yet") and shown("Titan (level 30): too strong for you yet") and shown("Mossback Elder (level 5): back in"))
    UI:setFlag("above", 1)
    UI:setFlag("autoFarm", true)
    run(8)
    check("bosses: through the portal", GAME.through == 1 and pos().X > 4800, pos().X)
    golemSpawn:SetAttribute("Alive", true)
    run(12)
    golemSpawn:SetAttribute("Alive", false)
    golemSpawn:SetAttribute("RespawnAt", serverNow() + 5)
    check("bosses: beats the one in the arena", kills("Golem") == 1, kills("Golem"))
    golemSpawn:SetAttribute("Alive", true)
    run(12)
    check("bosses: not the same one twice in 10 minutes, and back out", GAME.through == 2 and pos().X < 4000, GAME.through)
    off()
    UI:setFlag("bosses", false)
    local behind = GAME.spawnMob("Wolf", 2330, 853) -- the portal stands right in between
    GAME.immortal = true
    put(2258, 853)
    UI:setFlag("autoFarm", true)
    run(12)
    check("portal: walks around it to a monster on the other side", GAME.through == 2 and away(2330, 853) < 15, away(2330, 853))
    GAME.immortal = nil
    behind:Destroy()
    off()
    UI:setFlag("bosses", true)
    elderSpawn:SetAttribute("Alive", true)
    golemSpawn:SetAttribute("Alive", false)
    step(601) -- ten minutes in one go
    run(1)
    put(0, 0)
    UI:setFlag("above", 0)
    UI:setFlag("autoFarm", true)
    GAME.immortal = true
    run(4)
    check("bosses: after 10 minutes again", shown("Mossback Elder") and away(25, 30) < 25, away(25, 30))
    for _ = 1, 4 do
        LP.Character:FindFirstChildOfClass("Humanoid").Health = 20
        run(1)
        LP.Character:FindFirstChildOfClass("Humanoid").Health = 100
        run(4)
    end
    check("bosses: leaves one that is too strong", shown("Mossback Elder (level 5): left alone for a while"))
    GAME.immortal = nil
    off()
    UI:setFlag("bosses", false)
    moving:Disconnect()
    spawns:Destroy()
    portals:Destroy()
    if golem.Parent then golem:Destroy() end
    end

    if PART == 6 then -- gear
    local wears, slots, stuff = data.Equipment, data.Equipment.Accessories, data.Inventory.Materials
    local function asked(action) local n = 0 for _, ask in ipairs(GAME.gear) do if ask.Action == action then n += 1 end end return n end
    local first = GAME.own("Weapons", "IronSpear", 50)
    wears.WeaponId.Value = first
    run(3)
    check("gear: off, so it changes nothing", #GAME.gear == 0 and wears.Armor.Value == "")
    UI:setFlag("autoEquip", true)
    run(4)
    check("gear: the only weapon stays", #GAME.gear == 0, #GAME.gear)
    local good = GAME.own("Weapons", "LongSpear", 60)
    GAME.own("Weapons", "LongSpear", 40)
    GAME.own("Weapons", "GreatSpear", 90)
    GAME.own("Weapons", "Knife", 60)
    GAME.own("Weapons", "LongBow", 90)
    local rags = GAME.own("Armors", "Rags")
    run(8)
    check("gear: the best weapon for your level, of your own kind", wears.WeaponId.Value == good, wears.Weapon.Value)
    check("gear: armour", wears.Armor.Value == rags)
    check("gear: asks once for each", #GAME.gear == 2, #GAME.gear)
    check("gear: says what comes later", shown("From level 7: Great Spear"))
    local plate = GAME.own("Armors", "Plate")
    GAME.own("Armors", "Crown")
    local shield, hat = GAME.own("Accessories", "Shield"), GAME.own("Accessories", "Hat")
    GAME.own("Accessories", "Halo")
    run(10)
    check("gear: better armour, not above your level", wears.Armor.Value == plate)
    local both = { [slots.Slot1.Value] = true, [slots.Slot2.Value] = true }
    check("gear: accessories in both slots", both[shield] and both[hat])
    local cape = GAME.own("Accessories", "Cape")
    run(8)
    both = { [slots.Slot1.Value] = true, [slots.Slot2.Value] = true }
    check("gear: a better one for the same place", both[cape] and both[hat] and asked("UnequipAccessory") == 1)
    UI:setFlag("stayLight", true)
    run(8)
    check("gear: stays light", wears.Armor.Value == rags, wears.Armor.Value)
    UI:setFlag("stayLight", false)
    run(6)
    check("gear: heavy armour again", wears.Armor.Value == plate)
    local katana = GAME.own("Weapons", "Katana", 60)
    LP.Character:SetAttribute("StandOut", true)
    run(5)
    check("gear: not while a stand is out", wears.WeaponId.Value == good)
    LP.Character:SetAttribute("StandOut", nil)
    GAME.refuseGear, GAME.gear = true, {}
    run(10)
    check("gear: a refusal is not repeated all the time", #GAME.gear == 1 and shown("Not in a fight"), #GAME.gear)
    GAME.refuseGear = nil
    step(121)
    run(4)
    check("gear: another kind when it is much stronger", wears.WeaponId.Value == katana, wears.Weapon.Value)
    UI:setFlag("autoEquip", false)
    data.Progression.Level.Value = 7
    GAME.gear = {}
    run(5)
    check("gear: off again", #GAME.gear == 0, #GAME.gear)
    data.Progression.Level.Value = 5

    -- the forge
    for _, folder in ipairs({ "Weapons", "Armors", "Accessories" }) do data.Inventory[folder]:ClearAllChildren() end
    first = GAME.own("Weapons", "LongSpear", 60)
    wears.WeaponId.Value, wears.Armor.Value = first, GAME.own("Armors", "Plate")
    value("NumberValue", "Iron", stuff, 11)
    value("NumberValue", "Wood", stuff, 1)
    value("NumberValue", "BoarHide", stuff, 4)
    value("NumberValue", "CommonCrystal", stuff, 0)
    data.Currencies.Marks.Value = 1000
    run(4)
    check("forge: says what is next and what is missing", shown("Next: Forging Mail") and shown("Worth saving for: Forge Spear. Still needs 1 Wood"))
    check("forge: off, so nothing happens", #GAME.gear == 0)
    local soon = GAME.own("Armors", "Crown")
    GEAR.Armors.Crown.LevelRequirement = 7
    run(4)
    check("forge: makes nothing that you replace soon", not shown("Forging Mail"))
    data.Inventory.Armors[soon]:Destroy()
    put(0, 0)
    UI:setFlag("autoForge", true)
    run(6)
    check("forge: doesn't walk by itself", #GAME.gear == 0 and away(0, 0) < 1)
    UI:setFlag("autoFarm", true)
    run(28)
    check("forge: walks there and makes it", asked("Craft") == 1 and GAME.gear[1].Id == "Mail" and data.Currencies.Marks.Value == 940, #GAME.gear)
    run(24)
    check("forge: then farms on", kills("Boar") >= 1 and #GAME.gear == 1, kills("Boar"))
    stuff.CommonCrystal.Value = 1
    run(15)
    check("forge: no long walk for one upgrade", #GAME.gear == 1, #GAME.gear)
    off()
    put(0, -290)
    run(6)
    check("forge: does it when you stand there yourself", asked("Upgrade") == 1 and data.Inventory.Weapons[first].UpgradeLevel.Value == 1, #GAME.gear)
    stuff.CommonCrystal.Value = 9
    GAME.luck = false
    run(7)
    check("forge: a failed upgrade is tried again", shown("the upgrade did not hold") and asked("Upgrade") >= 3, asked("Upgrade"))
    GAME.luck = true
    run(25)
    check("forge: stops at the level you set", data.Inventory.Weapons[first].UpgradeLevel.Value == 5, data.Inventory.Weapons[first].UpgradeLevel.Value)
    UI:setFlag("upgradeTo", 10)
    stuff.CommonCrystal.Value = 9
    data.Currencies.Marks.Value = 560
    run(12)
    check("forge: keeps your Marks", data.Currencies.Marks.Value == 510, data.Currencies.Marks.Value)
    data.Currencies.Marks.Value = 5000
    LP:SetAttribute("CombatUntil", serverNow() + 1000)
    before = #GAME.gear
    run(6)
    check("forge: not in a fight", #GAME.gear == before)
    LP:SetAttribute("CombatUntil", nil)
    GAME.refuseGear = true
    run(20)
    check("forge: stops asking when it is refused", #GAME.gear <= before + 2 and shown("The forge said: Not in a fight"), #GAME.gear - before)
    GAME.refuseGear = nil
    UI:setFlag("autoForge", false)
    for _, ask in ipairs(GAME.gear) do if ask.Action ~= "Craft" and ask.Action ~= "Upgrade" then check("forge: never sells or takes apart", false, ask.Action) end end
    end

    local allowed = true
    for _, ask in ipairs(GAME.asked) do if ask.Action ~= "Take" then allowed = false end end
    check("only ever asks for quests", allowed and #SENT == 0, #SENT)
    check("listens once", #handlers == 1, #handlers)
    UI:onUnload(function()
        task.delay(0.5, function()
            check("stops listening when closed", #handlers == 0, #handlers)
            check("settings are back when closed", GAME.settings.AutoM1 == false and GAME.settings.AutoSkills == false and GAME.settings.AutoOpenChests == false and GAME.settings.ItemMagnet == false)
        end)
    end)
end
