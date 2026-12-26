-- A small copy of the game: flat ground, monsters that can be beaten, marked attacks, quest boards and the game's own settings.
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
getgenv().fireproximityprompt = function(prompt)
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
    value("StringValue", "Weapon", make("Folder", "Equipment", data), weapon)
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
}
module("Data", "Mobs", { GetByName = function(id) return MOBS[id] end })
module("Data", "Weapons", { GetByName = function(id) return id == "Bow" and { Class = "Bow", Projectile = { Range = 120 } } or id == "IronSpear" and { Class = "Spear" } or nil end })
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
    },
    Boards = { Town = { Name = "Town Square", Mobs = { "Slime", "Boar", "Wolf" } }, Far = { Name = "Far Board", Mobs = { "Crab" } } },
    BoardModels = function() return { Town = GAME.board, Far = GAME.farBoard } end,
    Offers = function(_, id) return id == "Far" and { "FarBoars", "FarWolves", "FarSlimes" } or { "SlimeSweep", "BoarTrouble", "BoarBane", "CrabHunt", "Deep", "Elder", "GhostLights", "Masks" } end,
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
        if state ~= Enum.UserInputState.Begin or os.clock() < (GAME.dodgeReady or 0) then return end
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
            local root, active = me(), data.Quests.Active
            local ok = ask.Action == "Take" and root ~= nil and (root.CFrame.Position - GAME.board:GetPivot().Position).Magnitude <= 30 and #active:GetChildren() < 3 and not GAME.refuse
            if ok then
                value("NumberValue", ask.Id, active, 0)
                value("NumberValue", ask.Id, data.Quests.Taken, Q.Window(serverNow()))
            end
            fn({ ok = ok, message = not ok and "Not now" or nil })
        end)
        return promise
    end
    function promise:catch() return promise end
    return promise
end }
module("Packages", "NetRay", { Client = client, RegisterRequestEvent = function(_, name) return name == "Quests" and request or nil end })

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
    put(0, 0)
    run(5)
    check("off: does nothing", #GAME.asked == 0 and #GAME.casts == 0 and GAME.dodges == 0 and #GAME.sets == 0 and away(0, 0) < 1, away(0, 0))

    -- the build page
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
    local before = kills("Boar")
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

    -- health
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
    local enemy = GAME.spawnMob("Wolf", 406, 400)
    local function attack(e, wait)
        GAME.hits, GAME.blocked, GAME.casts, GAME.dodges, GAME.stamina = 0, 0, {}, 0, GAME.stamina
        e.Request, e.Model, e.Radius = e.Request or "AttackRing", e.Model or enemy, e.Radius or 9
        GAME.warn(e)
        run(wait or 2.5)
    end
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
    GAME.stamina = 0
    attack({ Duration = 0.5 })
    check("no stamina for a parry: dodges", GAME.dodges == 1 and #GAME.casts == 0, GAME.dodges)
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
    check("counts what worked", shown("PARRIES THAT WORKED") and not shown("PARRIES THAT WORKED\n0"))
    off()

    -- quests
    enemy:Destroy()
    put(0, 0)
    data.Quests.Taken:ClearAllChildren()
    GAME.asked, GAME.double = {}, nil
    UI:setFlag("autoQuests", true)
    run(30)
    local ids = {}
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
