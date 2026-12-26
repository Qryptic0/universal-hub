-- Ascendia Online hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and data on 2026-12-26 (Floor 1):
--   Damage = weapon * (1 + skill tree + race + lineage). A blessing's form multiplies that. Height does nothing for it.
--   Attack speed is 1 + bonuses and stops at 3x. Races, lineages and blessings are in Modules.Data, with their chances.
--   Monsters are in workspace.Alive.Mobs, with their kind in the attribute MobType. ReplicatedStorage.QuestAreas has the places
--     where each kind lives. XP gets less from 5 levels below you, down to a quarter at 10 below.
--   Staying within 35 studs for 5 minutes cuts all rewards to 75%. So Auto Farm moves on after 4.
--   Attacking: the game has its own Auto M1 and Auto Skills (Settings > Farming). They face and hit what is in reach, never players.
--     Auto Farm only switches those on and walks. It puts your settings back afterwards.
--   Warnings: before a blow the server sends the effect AttackRing, BoarRush or DirewolfLeap, with the place, the size, the time
--     it takes and whether it can be parried. PvP attacks send the same ring with Pvp = true and the attacker.
--   Parry is the skill "Parry": it blocks for 0.52 s, costs 10% stamina, and can be used again after 0.8 s (0.1 s if it worked).
--   Dodging goes through the function behind the game's own dodge button, so it plays, costs and cools down as usual.
--   Quests: request "Quests" with { Action = "Take", Id = quest }, as the button on the board sends it, within 30 studs of the board.
--     What a board offers follows from the clock (Quests.Offers), 9 quests for 15 minutes. Three at a time.
--     Progress is in Data.Quests.Active. A finished quest needs no visit to the board: it drops a chest with the
--     reward (workspace.QuestChests, OwnerUserId). The setting Auto-open chests opens new ones, others open with their prompt from 12 studs.
--     The 60 seconds of a chest stand still while you are away.
--   Drops are folders ItemDrop and SkillDrop in the workspace, with the owner's username on a label. The setting Item magnet brings yours to you.
-- Left alone on purpose:
--   Everything for admins, testers and developers (AdminPanel, TesterPanel, Observe and so on), spins, Crowns and Robux.
--   Speed, fly and teleports: the game has an anti-cheat and staff who can look at your screen. This hub does not hide from either.
-- Tried live on 2026-12-26 at level 1 to 7: the Build page, walking, farming slimes to direwolves, parrying (about 9 of 10 worked), dodging a direwolf,
--   taking quests at the Town board and finishing them, their chests opening by themselves, the item magnet.
-- Not tried live: PvP, healing, and walking up to the high plateau.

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
    title        = "Ascendia Online",
    subtitle     = "Yoki",
    version      = "v1.1",
    glyph        = "A",
    theme        = "obsidian",
    configFolder = "AscendiaOnline",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)
local on = kit.on

local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabBuild = UI:addTab("Build", catMain, { icon = "star" })
local tabFarm = UI:addTab("Farm", catMain, { icon = "sword" })
local tabAlive = UI:addTab("Stay Alive", catMain, { icon = "shield" })
local tabPvp = UI:addTab("PvP", catMain, { icon = "swords" })
local tabPlayers = UI:addTab("Players", catWorld, { icon = "users" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
-- Everything that touches the game is in this part, so an update of the game breaks one place.
local G = {}

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- After a call into some of the game's functions the executor no longer lets that thread touch this window
-- ("lacking capability Plugin"). So each call gets a short thread of its own. Not for functions that wait.
local function outside(fn, ...)
    local got
    task.spawn(function(...) got = table.pack(pcall(fn, ...)) end, ...)
    if not got then error("the game's function did not answer", 0) end
    if not got[1] then error(got[2], 0) end
    return table.unpack(got, 2, got.n)
end

local loaded, askedAt = {}, {}
function G.module(...) -- G.module("Data", "Quests"), or nil while the game is loading
    local path = table.concat({ ... }, ".")
    if loaded[path] then return loaded[path] end
    -- The game has to start its own scripts first, not this hub
    if not game:IsLoaded() or not LocalPlayer:FindFirstChild("Data") or os.clock() - (askedAt[path] or -10) < 1 then return nil end
    local at = ReplicatedStorage:FindFirstChild("Modules")
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    if not at then return nil end
    askedAt[path] = os.clock()
    local identity = env.setthreadidentity
    task.spawn(function()
        if identity then pcall(identity, 2) end
        local ok, got = pcall(require, at)
        if identity then pcall(identity, 8) end
        if ok and type(got) == "table" then loaded[path] = got end
    end)
    return loaded[path]
end
function G.need(...)
    return G.module(...) or error("the game's " .. table.concat({ ... }, " ") .. " script can't be read", 0)
end

function G.saved(plr, ...) -- a value in someone's saved data: G.saved(plr, "Progression", "Level")
    local at = plr:FindFirstChild("Data")
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    if at and at:IsA("ValueBase") then return at.Value end
    return nil
end
function G.level(plr) return tonumber(G.saved(plr or LocalPlayer, "Progression", "Level")) or 1 end
function G.creating() -- in a menu before the game starts
    return LocalPlayer:GetAttribute("InCreator") == true or LocalPlayer:GetAttribute("InSlotMenu") == true or LocalPlayer:GetAttribute("ChoosingSlot") == true
end
function G.stamina(char)
    local most = tonumber(char:GetAttribute("MaxStamina")) or 100
    return math.clamp((tonumber(char:GetAttribute("Stamina")) or most) / math.max(most, 1), 0, 1)
end
function G.weapon()
    local id, weapons = G.saved(LocalPlayer, "Equipment", "Weapon"), G.module("Data", "Weapons")
    if not (weapons and type(id) == "string" and id ~= "") then return nil end
    local ok, got = pcall(outside, weapons.GetByName, id)
    return ok and type(got) == "table" and got or nil
end
function G.reach() -- from where the game's Auto M1 starts to swing
    local weapon = G.weapon()
    local shot = weapon and type(weapon.Projectile) == "table" and weapon.Projectile
    if shot then return math.min((tonumber(shot.Range) or 120) * 0.7, 110), true end
    return 11, false
end

local mobInfo = {}
function G.mob(id)
    if mobInfo[id] == nil then
        local mobs = G.module("Data", "Mobs")
        if not mobs then return nil end
        local ok, got = pcall(outside, mobs.GetByName, id)
        mobInfo[id] = ok and type(got) == "table" and tonumber(got.level) and got or false
    end
    return mobInfo[id] or nil
end
function G.foes()
    local alive, list = workspace:FindFirstChild("Alive"), {}
    local mobs = alive and alive:FindFirstChild("Mobs")
    for _, m in ipairs(mobs and mobs:GetChildren() or {}) do
        local hum, root = m:FindFirstChildOfClass("Humanoid"), m:FindFirstChild("HumanoidRootPart")
        if hum and root and hum.Health > 0 and not m:GetAttribute("Summon") and m:GetAttribute("AegisProtected") ~= true
            and m:GetAttribute("Owner") == nil and m:GetAttribute("OwnerUserId") == nil then
            table.insert(list, { model = m, hum = hum, root = root, kind = m:GetAttribute("MobType") or m.Name, wide = math.max(root.Size.X, root.Size.Z) / 2 })
        end
    end
    return list
end

local settingAt = {}
function G.setting(key, value) -- the game's own settings. Returns what it was
    local settings = G.module("Controllers", "Settings")
    if not settings then return nil end
    local was = outside(settings.Get, key)
    if value ~= nil and was ~= value and os.clock() - (settingAt[key] or -10) > 3 then
        settingAt[key] = os.clock()
        outside(settings.Set, key, value)
    end
    return was
end
local borrowed = {} -- settings this hub changed -> what they were
function G.borrow(key, value)
    local was = G.setting(key, value)
    if borrowed[key] == nil and was ~= nil then borrowed[key] = was end
end
function G.giveBack(key)
    if borrowed[key] == nil then return end
    local was = borrowed[key]
    borrowed[key], settingAt[key] = nil, nil
    pcall(G.setting, key, was)
end
local levels, levelsAt = nil, -10
function G.saveStamina(want) -- Auto Skills waits until a skill leaves 30% for parries and dodges. The game's setting for it: "Skill:75,Other:60"
    if not want then return G.giveBack("AutoSkillsStamina") end
    local farm, skills = G.module("Controllers", "AutoFarm"), G.module("Data", "Skills")
    if not (farm and skills) or (borrowed.AutoSkillsStamina or G.setting("AutoSkillsStamina")) ~= "" then return end -- your own choice stays
    if os.clock() - levelsAt > 5 then
        levelsAt = os.clock()
        local list = {}
        for _, id in ipairs(outside(farm.Usable)) do
            local cost = tonumber((outside(skills.Get, id) or {}).Stamina) or 0
            if cost > 0 then table.insert(list, ("%s:%d"):format(id, math.min(math.ceil(cost * 100) + 30, 100))) end
        end
        table.sort(list)
        while #table.concat(list, ",") > 240 do table.remove(list) end -- the game takes no more
        levels = table.concat(list, ",")
    end
    if levels and levels ~= "" then G.borrow("AutoSkillsStamina", levels) end
end

function G.canCast(id)
    local skills = G.module("Controllers", "Skills")
    local char = kit.parts()
    if not (skills and char) or G.creating() or not outside(skills.Has, id) then return false end
    return outside(skills.GetCooldown, id) <= 0 and outside(skills.CanAfford, id) == true
end
function G.cast(id) outside(G.need("Controllers", "Skills").Cast, id) end

local buttons
function G.press(name, state) -- the function behind one of the game's own buttons: "Dodge" or "Run"
    if not (buttons and buttons[name]) then
        local touch = G.module("Controllers", "TouchControls")
        local get = (debug and debug.getupvalues) or env.getupvalues
        if not (touch and get and type(touch.Bind) == "function") then return false end
        local ok, list = pcall(get, touch.Bind)
        for _, value in pairs(ok and list or {}) do
            if type(value) == "table" and type(value[name]) == "function" then buttons = value end
        end
        if not (buttons and buttons[name]) then return false end
    end
    outside(buttons[name], name, state or Enum.UserInputState.Begin)
    return true
end
function G.dodge() -- whether the game let you
    local before = LocalPlayer:GetAttribute("LastDodgeAt")
    return G.press("Dodge") and LocalPlayer:GetAttribute("LastDodgeAt") ~= before
end
local ranAt, running = -10, false
function G.run(want, char)
    local now = char:GetAttribute("Sprinting") == true
    local tired = (on.autoFarm or on.autoQuests) and G.stamina(char) < 0.3 -- keep some for a parry or a dodge, also when you started the sprint yourself
    if now == want or os.clock() - ranAt < 1.5 or (not want and not running and not tired) then return end
    ranAt = os.clock()
    local hold = LocalPlayer:GetAttribute("ToggleSprint") == false
    if G.press("Run", not want and hold and Enum.UserInputState.End or Enum.UserInputState.Begin) then running = want end
end

local quests
function G.takeQuest(id, answer) -- answer(ok, message) comes from one of the game's threads: only write things down in it
    if not quests then
        local net = G.need("Packages", "NetRay")
        quests = outside(net.RegisterRequestEvent, net, "Quests", { timeout = 10 })
    end
    outside(function()
        quests:Request({ Action = "Take", Id = id }):andThen(function(got)
            answer(type(got) == "table" and got.ok == true, type(got) == "table" and got.message)
        end):catch(function() answer(false, "the server did not answer") end)
    end)
end

-- What the server tells about attacks. The game calls this in its own thread, so it only writes them down.
local inbox = {}
local WARNINGS = { AttackRing = true, BoarRush = true, DirewolfLeap = true, Parry = true }
local function heard(e)
    if type(e) ~= "table" or type(e.Request) ~= "string" or #inbox >= 60 then return end
    if WARNINGS[e.Request] or e.Request:sub(-12) == "SwingEffects" then table.insert(inbox, e) end
end
local listening
local function listen()
    if listening then return end
    local net = G.module("Packages", "NetRay")
    local events = net and type(net.Client) == "table" and net.Client.Events
    local info = events and events.VFX
    if not (info and info.Event and type(info.Handlers) == "table") then return end -- the game has not made it yet
    outside(info.Event.OnEvent, info.Event, heard)
    listening = info
end
UI:loop(1, listen)
UI:onUnload(function()
    local at = listening and table.find(listening.Handlers, heard)
    if at then table.remove(listening.Handlers, at) end
end)

-- Three errors switch the feature off, with one message. They count until it went well for this many seconds
local function safe(title, flags, seconds, fn)
    local failed, failedAt = 0, -100
    return function(...)
        local ok, err = pcall(fn, ...)
        if ok then return end
        failed = os.clock() - failedAt < seconds and failed + 1 or 1
        failedAt = os.clock()
        if failed < 3 or not UI:isAlive() then return end
        failed = 0
        for _, flag in ipairs(flags) do if on[flag] then UI:setFlag(flag, false) end end
        UI:log(title .. ": " .. tostring(err), "danger")
        UI:notify("Switched off", ("Something changed in the game, so %s stopped: %s"):format(title, tostring(err):sub(1, 120)), "danger", 12)
    end
end

-- === BUILD ===
-- The ranks are an opinion, made from the numbers in the game's data. A race is worth keeping from 3, a lineage from 4.
local B = {
    rank = {
        Race = { Monarch = 5, Viltrumite = 5, Cyborg = 5, Kitsune = 4, Demon = 4, Angel = 4, Dragonkin = 4, PeakHuman = 3, Beastkin = 3,
            HighElf = 2, Zombie = 2, Elf = 2, Dwarf = 2, Skeletonkin = 2, Human = 1 },
        Lineage = { Gojo = 5, Hanma = 5, Otsutsuki = 5, Kamado = 5, Uchiha = 4, Ackerman = 4, Martinez = 4, Zoldyck = 3, Rengoku = 3,
            Agatsuma = 2, Inuzuka = 2, Tanaka = 1, Yamada = 1, Ishi = 1 },
        Blessing = { HeavenlyRestriction = 5, Sunshine = 4, Godspeed = 4, ThunderBreathing = 4, Phoenix = 4, StarPlatinum = 3, SinOfWrath = 3 },
    },
    note = {
        Monarch = "Best damage of all races, and raises monsters you beat.", Viltrumite = "20% damage, and it can fly.",
        Cyborg = "Its Spine Implant attacks 2.5x as fast. It can't be on together with Heavenly Restriction.",
        Kitsune = "Starts plain and grows: a tail every 10 levels, up to 9.", Demon = "Tough, with the most stamina for parries.",
        Angel = "Can fly and heal.", Dragonkin = "Hits a bit harder and heals fast.", PeakHuman = "The best race that is easy to get.",
        Beastkin = "Fast, and most monsters leave you alone until you hit them.",
        Gojo = "Strong moves of its own, and very tough.", Hanma = "Short bursts of 1.75x damage.", Otsutsuki = "Up to 45% damage in a long fight.",
        Kamado = "20% damage, but only with a blade.", Rengoku = "15% damage, but only with a blade.", Uchiha = "Damage, defense and the Sharingan.",
        Ackerman = "Damage and speed, and 50% more against giants.", Martinez = "Fast. Takes the health cost off the Cyborg's Spine Implant.",
        HeavenlyRestriction = "1.6x damage and attack speed while it is on, up to 2x later. Best for PvP, but it locks your other skills except Parry.",
        Sunshine = "Climbs from 1.2x to 1.8x damage in a minute. Best for bosses.", Godspeed = "Twice the attack speed while it is on.",
        ThunderBreathing = "1.5x attack speed.", Phoenix = "Stands up again once per life with 60% health.",
        StarPlatinum = "A stand with 1.2x damage for 30 seconds. Simple and good early.", SinOfWrath = "Claws with 1.2x damage for 30 seconds.",
    },
    files = { Race = "Races", Lineage = "Lineages", Blessing = "Blessings" },
    words = { "Weak", "Okay", "Good", "Strong", "Best" },
}
function B.info(kind, id) -- name, rarity, chance per spin
    local data = G.module("Data", B.files[kind])
    local def = data and type(data.Definitions) == "table" and data.Definitions[id]
    if type(def) ~= "table" then return tostring(id), nil, nil end
    local ok, chance = pcall(outside, data.Chance, id)
    return tostring(def.Name or id), def.Rarity, ok and tonumber(chance) or nil, def
end
function B.better(kind, from) -- chance that one spin gives this rank or higher
    local sum = 0
    for id, rank in pairs(B.rank[kind]) do
        if rank >= from then sum += select(3, B.info(kind, id)) or 0 end
    end
    return math.min(sum, 1)
end
function B.bonus(plr) -- damage, attack speed and defense from race and lineage
    local races, lineages = G.module("Data", "Races"), G.module("Data", "Lineages")
    local got = { Damage = 0, AttackSpeed = 0, Defense = 0 }
    if not (races and lineages) then return got end
    local ok, effects = pcall(outside, lineages.Effects, plr:GetAttribute("Lineage"))
    for stat in pairs(got) do
        local fine, race = pcall(outside, races.StatFor, plr, stat)
        got[stat] = (fine and tonumber(race) or 0) + (ok and type(effects) == "table" and tonumber(effects[stat]) or 0)
    end
    local blade = ok and type(effects) == "table" and tonumber(effects.BladeDamage)
    if blade and plr == LocalPlayer then
        local weapon = G.weapon()
        local yes, is = pcall(outside, lineages.IsBlade, weapon)
        if weapon and yes and is then got.Damage += blade end
    end
    return got
end
local function percent(n) return ("%+d%%"):format(math.floor(n * 100 + 0.5)) end
local function odds(chance, spins) return 100 * (1 - (1 - chance) ^ spins) end
local function spins(n) return n == 1 and "1 spin" or n .. " spins" end

local mineNow = tabBuild:addGroup("Your Character", true)
local buildGrid = mineNow:addStatGrid({
    { id = "Race", label = "Race", value = "-" }, { id = "Lineage", label = "Lineage", value = "-" },
    { id = "Blessing", label = "Blessing", value = "-" }, { id = "Height", label = "Height", value = "-" },
    { id = "Damage", label = "Damage", value = "-" }, { id = "AttackSpeed", label = "Attack Speed", value = "-" },
}, 2)
local advice = {
    Race = mineNow:addLabel("Race: waiting for the game to load."),
    Lineage = mineNow:addLabel("Lineage: waiting for the game to load."),
    Blessing = mineNow:addLabel("Blessing: waiting for the game to load."),
}
mineNow:addLabel("Height: keep it. It does nothing for damage, health or speed. A shorter body is probably a little harder to hit in PvP, but that is not worth Crowns.")
mineNow:addLabel("Damage and attack speed are what your race and lineage add. This page never spins for you.")

function B.advise(kind)
    local id = LocalPlayer:GetAttribute(kind)
    if type(id) ~= "string" or id == "" then return "-", nil, kind .. ": you don't have one yet." end
    local name, rarity, chance = B.info(kind, id)
    local rank = B.rank[kind][id]
    local left = tonumber(G.saved(LocalPlayer, kind .. "Rolls")) or 0
    if not rank then return name, nil, ("%s: %s is new, this guide doesn't know it."):format(kind, name) end
    local tone = rank >= 4 and "success" or rank == 3 and "accent" or "warning"
    local text = ("%s: %s is %s.%s"):format(kind, name, B.words[rank]:lower(), B.note[id] and " " .. B.note[id] or "")
    if kind == "Blessing" then
        return name, tone, text .. (rank >= 4 and " Keep it." or " Keep it for now. All seven blessings are equally rare, so spin only with free spins, not Crowns.")
    end
    local good = kind == "Race" and 3 or 4
    if rank >= good then return name, tone, text .. " Keep it, a spin would replace it." end
    if left <= 0 then
        return name, tone, text .. (" Spin again when you get free spins: %.0f%% of spins give something worth keeping."):format(100 * B.better(kind, good))
    end
    if kind == "Lineage" and left <= 2 and rank >= 2 then
        return name, tone, text .. (" Keep it. With only %s left the risk of ending with nothing is bigger than the chance (%.0f%%) of something better."):format(spins(left), odds(B.better(kind, good), left))
    end
    return name, tone, text .. (" Spin. With %s you have a %.0f%% chance of something worth keeping. Stop as soon as you have it."):format(spins(left), odds(B.better(kind, good), left))
end
local TONES = { success = Color3.fromRGB(90, 210, 130), accent = Color3.fromRGB(110, 162, 255), warning = Color3.fromRGB(240, 180, 80) }
UI:loop(2, function()
    if not G.module("Data", "Races") then return end
    for kind, label in pairs(advice) do
        local name, tone, text = B.advise(kind)
        buildGrid.set(kind, name, TONES[tone])
        if label.Text ~= text then label.Text = text end
    end
    local bonus = B.bonus(LocalPlayer)
    buildGrid.setMany({ Height = tostring(LocalPlayer:GetAttribute("Height") or "-"), Damage = percent(bonus.Damage), AttackSpeed = percent(bonus.AttackSpeed) })
end)

local goals = tabBuild:addGroup("The Best Build", true)
goals:addLabel("PvP: Monarch or Viltrumite, Hanma or Gojo, Heavenly Restriction. Most damage and speed in a short fight, and Parry still works.")
goals:addLabel("Bosses: Monarch or Viltrumite, Otsutsuki, Sunshine. The longer the fight, the harder you hit.")
goals:addLabel("Without much luck: Peak Human or Beastkin, Ackerman, Uchiha or Martinez, and any blessing.")
goals:addLabel("Worked out from the numbers in the game's files, not from real fights. Your weapon and skill tree matter more than your race.")

local lookup = tabBuild:addGroup("Look Up", true)
local lookNames, lookIds = {}, {}
for _, kind in ipairs({ "Race", "Lineage", "Blessing" }) do
    local ids = {}
    for id in pairs(B.rank[kind]) do table.insert(ids, id) end
    table.sort(ids, function(a, b)
        local ra, rb = B.rank[kind][a], B.rank[kind][b]
        if ra ~= rb then return ra > rb end
        return a < b
    end)
    for _, id in ipairs(ids) do
        table.insert(lookNames, kind .. ": " .. id:gsub("(%l)(%u)", "%1 %2"))
        table.insert(lookIds, { kind = kind, id = id })
    end
end
local looked = 1
local lookText
local function describe()
    local pick = lookIds[looked]
    local name, rarity, chance, def = B.info(pick.kind, pick.id)
    local lines = { ("%s: %s%s"):format(name, B.words[B.rank[pick.kind][pick.id]], rarity and (", %s, %.2f%% per spin"):format(rarity, (chance or 0) * 100) or "") }
    if B.note[pick.id] then table.insert(lines, B.note[pick.id]) end
    for _, perk in ipairs(def and type(def.Perks) == "table" and def.Perks or {}) do table.insert(lines, "• " .. tostring(perk)) end
    for stat, value in pairs(def and type(def.Effects) == "table" and def.Effects or {}) do
        if type(value) == "number" then table.insert(lines, ("• %s %s"):format(percent(value), stat:gsub("(%l)(%u)", "%1 %2"):lower())) end
    end
    lookText.Text = table.concat(lines, "\n")
end
lookup:addDropdown("Show", "The best ones come first.", lookNames, 1, function(_, i)
    looked = i or 1
    if lookText then describe() end
end)
lookText = lookup:addLabel("")
UI:loop(5, describe)

local codes = tabBuild:addGroup("Codes for Free Spins", true)
codes:addLabel("Type them in the game under Settings > Codes. They were in the game on 26 December 2026 and can stop working.")
codes:addCopyRow("500CCU", "10 race spins, 10 lineage spins and 3 blessing spins.", "500CCU", "Copy")
codes:addCopyRow("400CCU", "5 race spins.", "400CCU", "Copy")
codes:addCopyRow("Wrath", "3 blessing spins.", "Wrath", "Copy")

-- === ATTACKS THAT ARE COMING ===
-- threats: who, the ground it covers, when it lands (server time) and whether it can be parried
local threats, tally = {}, { parries = 0, parried = 0, dodges = 0, heals = 0 }
local parryLead, dodgeLead = 0.22, 0.22

local function size(a, b) -- the first one that is a real size
    a, b = tonumber(a), tonumber(b)
    return a and a > 0 and a or b and b > 0 and b or nil
end
local function readWarning(e, now)
    local mine = LocalPlayer.Character
    local model = e.Model
    if e.Request == "Parry" then
        if e.Action == "Parried" and model == mine then tally.parried += 1 end
        return
    end
    if typeof(model) ~= "Instance" or not mine then return end
    if e.Request:sub(-12) == "SwingEffects" then
        if model ~= mine and on.pvpSwings and Players:GetPlayerFromCharacter(model) then
            table.insert(threats, { who = model, model = model, pvp = true, swing = true, land = now + 0.2, radius = 13 })
        end
        return
    end
    local took = tonumber(e.Duration)
    if not took or took <= 0 or (e.Action ~= nil and e.Action ~= "Windup") then return end
    local pvp = e.Pvp == true
    local who = pvp and e.Attacker or model
    if typeof(who) ~= "Instance" or who == mine or e.Hold == true then return end
    table.insert(threats, {
        who = who, model = model, pvp = pvp, hard = e.Unparryable == true, rush = e.Request == "BoarRush",
        land = (type(e.SentAt) == "number" and math.clamp(e.SentAt, now - 0.5, now) or now) + took,
        radius = size(e.Radius), wide = size(e.BoxWidth, e.Width), long = size(e.BoxLength, e.Length),
        frame = typeof(e.Frame) == "CFrame" and e.Frame or nil, offset = typeof(e.Offset) == "CFrame" and e.Offset or nil,
        spot = typeof(e.Position) == "Vector3" and e.Position or nil,
    })
end
-- How far you are inside, and the shortest way out. nil when it doesn't reach you
local function covers(t, at, margin)
    local root = t.model.Parent and t.model:FindFirstChild("HumanoidRootPart")
    local frame = t.frame or root and (t.offset and root.CFrame * t.offset or root.CFrame)
    local middle = t.spot or frame and frame.Position
    if not middle or math.abs(at.Y - middle.Y) > 16 then return nil end
    local off = flat(at - middle)
    if t.wide and t.long and frame then
        local along = flat(t.rush and frame.RightVector or frame.LookVector) -- a boar runs towards its right side
        if along.Magnitude < 0.05 then return nil end
        along = along.Unit
        local side = Vector3.new(-along.Z, 0, along.X)
        if t.rush then off -= along * t.long / 2 end
        local across = off:Dot(side)
        if math.abs(off:Dot(along)) > t.long / 2 + margin then return nil end
        local deep = t.wide / 2 + margin - math.abs(across)
        if deep <= 0 then return nil end
        return deep, across >= 0 and side or -side
    end
    local deep = (t.radius or 0) + margin - off.Magnitude
    if not t.radius or deep <= 0 then return nil end
    return deep, off.Magnitude > 0.1 and off.Unit or Vector3.xAxis
end

local evade, castAt = nil, -10 -- evade: which way to step out of a marked spot. Only Auto Farm walks with it
local function farming() return on.autoFarm or on.autoQuests end
local defend = safe("Stay Alive", { "autoParry", "autoDodge", "pvpParry", "pvpDodge" }, 20, function()
    evade = nil
    local now = workspace:GetServerTimeNow()
    for _, e in ipairs(inbox) do readWarning(e, now) end
    table.clear(inbox)
    if #threats == 0 then return end
    local char, _, root = kit.parts()
    local ping = math.clamp(LocalPlayer:GetNetworkPing(), 0, 0.4)
    for i = #threats, 1, -1 do
        local t = threats[i]
        local hum = t.who.Parent and t.who:FindFirstChildOfClass("Humanoid")
        if t.land < now - 0.1 or not hum or hum.Health <= 0 or t.who:GetAttribute("Stunned") == true then table.remove(threats, i) end
    end
    if not char or G.creating() or char:GetAttribute("Stunned") == true then return end
    table.sort(threats, function(a, b) return a.land < b.land end)
    for _, t in ipairs(threats) do
        local deep, out = covers(t, root.Position, 3.5) -- the server is a little ahead of what you see, so with some room
        local left = t.land - now
        local body = not deep and t.offset and t.radius and not (t.hard or t.pvp) and t.who:FindFirstChild("HumanoidRootPart")
        if body and flat(root.Position - body.Position).Magnitude <= flat(t.offset.Position).Magnitude + t.radius then deep = 0 end -- it can still turn to you: worth a parry, not a dodge
        local parry, dodge = on.autoParry, on.autoDodge
        if t.pvp then parry, dodge = on.pvpParry, on.pvpDodge end
        if deep and t.swing then -- only when they look at you
            local other = t.who:FindFirstChild("HumanoidRootPart")
            local look = other and flat(root.Position - other.Position)
            if not other or not on.pvpSwings or look.Magnitude > 0.1 and flat(other.CFrame.LookVector):Dot(look.Unit) < 0.4 then deep = nil end
        end
        if deep and left > 0 and not t.done then
            local canParry = parry and not t.hard
            if canParry and left <= parryLead + ping and os.clock() - castAt > 0.15 then
                if G.canCast("Parry") then
                    castAt = os.clock()
                    G.cast("Parry")
                    tally.parries += 1
                    for _, other in ipairs(threats) do if not other.hard and other.land <= now + ping + 0.45 then other.done = true end end -- one parry stops all of these
                    t.done = true
                else
                    canParry = false -- used up or out of stamina
                end
            end
            if dodge and deep > 0 and not canParry and not t.done and not t.swing then
                if left <= dodgeLead + ping and os.clock() - castAt > 0.15 then
                    castAt = os.clock()
                    if G.dodge() then
                        tally.dodges += 1
                        t.done = true
                    end
                elseif not evade and left > dodgeLead + ping then
                    evade = out
                end
            end
        end
    end
end)
UI:track(RunService.Heartbeat:Connect(function() defend() end))

-- === STAY ALIVE ===
local alive = tabAlive:addGroup("Against Monsters", true)
local aliveGrid = alive:addStatGrid({
    { id = "tries", label = "Parries Tried", value = "0" }, { id = "worked", label = "Parries That Worked", value = "0" },
    { id = "dodges", label = "Dodges", value = "0" }, { id = "heals", label = "Heals", value = "0" },
}, 2)
local parryRow = kit.toggle(alive, "Auto Parry", "Parries marked attacks just before they land. Costs 10% stamina each time.", "autoParry", false)
UI:foldUnder(parryRow, alive:addSlider("Parry This Early", "Your ping is added by itself. Higher if parries come too late, lower if too early.", 0.05, 0.45, parryLead,
    function(v) parryLead = v end, { step = 0.01, suffix = " s", flag = "parryLead" }))
kit.toggle(alive, "Auto Dodge", "Dodges attacks that can't be parried, or when Parry isn't ready. While Auto Farm walks for you, it steps out of marked spots too.", "autoDodge", false)

local healing = tabAlive:addGroup("Health", true)
local healAt, backAt, restTill = 60, 35, 85
local healRow = kit.toggle(healing, "Auto Heal", "Uses your healing skill when your health gets low.", "autoHeal", false)
local healSlider = healing:addSlider("Heal Below", "Percent of your health.", 10, 90, healAt, function(v) healAt = v end, { suffix = "%", flag = "healAt" })
UI:foldUnder(healRow, healSlider)
healing:addLabel("Healing skills: Ki Heal from the Ki tree, and Healing Light for Angels.")
kit.auto("autoHeal", 0.4, function()
    local char, hum = kit.parts()
    if not char or hum.Health / math.max(hum.MaxHealth, 1) * 100 >= healAt then return end
    for _, id in ipairs({ "KiHeal", "HealingLight" }) do
        if G.canCast(id) then
            G.cast(id)
            tally.heals += 1
            return
        end
    end
end)
local backRow = kit.toggle(healing, "Back Off When Hurt", "For Auto Farm and Auto Quests: walks away from monsters at low health and comes back when you have healed.", "backOff", true)
UI:foldUnder(backRow,
    healing:addSlider("Back Off Below", "Percent of your health.", 10, 80, backAt, function(v) backAt = v end, { suffix = "%", flag = "backAt" }),
    healing:addSlider("Come Back At", "Percent of your health.", 50, 100, restTill, function(v) restTill = v end, { suffix = "%", flag = "restTill" }))
UI:loop(0.5, function()
    aliveGrid.setMany({ tries = tostring(tally.parries), worked = tostring(tally.parried), dodges = tostring(tally.dodges), heals = tostring(tally.heals) })
end)

-- === WALKING ===
-- One place decides where you walk: think() below sets M, and the render step at the end of this part follows it.
local WALK = "YokiAscendiaWalk"
local M = { route = nil, straight = nil, away = nil, finding = false, findAt = 0, lost = 0, stuck = 0, mark = nil, markAt = 0 }
local blocked = {} -- a kind, a board or a monster you couldn't get to -> until when
local function isBlocked(key)
    if blocked[key] and os.clock() > blocked[key] then blocked[key] = nil end
    return blocked[key] ~= nil
end
local function giveUp(key, seconds)
    blocked[key] = os.clock() + (seconds or 120)
    M.lost, M.stuck, M.route, M.straight = 0, 0, nil, nil
end
local function stand() M.route, M.straight, M.away, M.mark = nil, nil, nil, nil end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function ray(from, along)
    rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("Alive"), LocalPlayer.Character }
    return workspace:Raycast(from, along, rayParams)
end
local function clearWay(from, to)
    local gap = to - from
    return math.abs(gap.Y) < 7 and ray(from, gap) == nil and ray(from - Vector3.new(0, 1.5, 0), flat(gap)) == nil
end
local function turned(dir, degrees)
    local c, s = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
    return Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
end
local function ground(spot, up, down)
    local floor = ray(spot + Vector3.new(0, up, 0), Vector3.new(0, -down, 0))
    return floor and floor.Position
end
local function findRoute(from, goal, near)
    M.finding = true
    task.spawn(function()
        local found
        pcall(function()
            local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
            local gap = flat(goal - from)
            if gap.Magnitude < 0.1 then return end
            local ahead, tries = gap.Unit, {}
            if gap.Magnitude <= 700 then
                table.insert(tries, function() return goal end)
                for _, turn in ipairs({ 0, 50, -50, 100, -100, 180 }) do -- a quest board or a chest stands in its own way: next to it is fine
                    table.insert(tries, function() return ground(goal - turned(ahead, turn) * math.max(near * 0.6, 4), 5, 40) end)
                end
            end
            for _, far in ipairs({ 350, 160, 70 }) do -- the map is only loaded around you, so a long walk goes in parts
                for _, turn in ipairs(far < gap.Magnitude and { 0, 30, -30, 60, -60, 100, -100 } or {}) do
                    table.insert(tries, function() return ground(from + turned(ahead, turn) * far, 60, 160) end)
                end
            end
            for _, try in ipairs(tries) do
                if not UI:isAlive() or not farming() then return end
                local to = try()
                if to then
                    path:ComputeAsync(from, to)
                    local points = path.Status == Enum.PathStatus.Success and path:GetWaypoints() or {}
                    if #points > 1 then
                        found = { goal = goal, points = points, i = 2 }
                        return
                    end
                end
            end
        end)
        M.route, M.finding = found, false
        M.findAt = os.clock() + (found and 0.5 or 2)
        M.lost = found and 0 or M.lost + 1
    end)
end
local function walkTo(root, spot, near, key) -- true when you are there
    local gap = flat(spot - root.Position).Magnitude
    M.away = nil
    if gap <= near and math.abs(spot.Y - root.Position.Y) < 25 then
        stand()
        M.stuck, M.lost = 0, 0
        return true
    end
    if gap < 35 and clearWay(root.Position, spot) then
        M.route, M.straight = nil, spot
    else
        M.straight = nil
        if M.route and (M.route.done or flat(M.route.goal - spot).Magnitude > 12) and not M.finding then M.findAt = math.min(M.findAt, os.clock()) end
        local fresh = M.route and not M.route.done and flat(M.route.goal - spot).Magnitude <= 12
        if not fresh and not M.finding and os.clock() >= M.findAt then findRoute(root.Position, spot, near) end
    end
    if M.lost >= 3 then giveUp(key) return false end
    local moving = M.straight or M.route and not M.route.done
    if not moving or not M.mark or flat(root.Position - M.mark).Magnitude > 3 then
        if M.mark and moving then M.stuck = math.max(0, M.stuck - 0.2) end
        M.mark, M.markAt = root.Position, os.clock()
    elseif os.clock() - M.markAt > 1.5 then -- against something
        local _, hum = kit.parts()
        if hum then hum.Jump = true end
        M.stuck += 1
        M.markAt, M.route, M.findAt = os.clock(), nil, os.clock()
        if M.stuck >= 6 then giveUp(key) end
    end
    return false
end
local function wayOut(root, list) -- the direction that keeps the most room to the monsters
    local best, most
    for i = 0, 15 do
        local a = i * math.pi / 8
        local dir = Vector3.new(math.cos(a), 0, math.sin(a))
        local to, room = root.Position + dir * 14, math.huge
        for _, foe in ipairs(list) do room = math.min(room, flat(foe.root.Position - to).Magnitude) end
        if ray(root.Position, dir * 10) then room -= 40 end
        if not ray(to + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0)) then room -= 60 end -- a cliff or water
        if not most or room > most then best, most = dir, room end
    end
    return best
end
local touchedAt = -10
local STEER = { "W", "A", "S", "D", "Up", "Down", "Left", "Right" }
local function steering() -- you are walking yourself
    if UserInputService:GetFocusedTextBox() then return false end
    for _, key in ipairs(STEER) do if UserInputService:IsKeyDown(Enum.KeyCode[key]) then return true end end
    return false
end
RunService:BindToRenderStep(WALK, Enum.RenderPriority.Input.Value + 1, function()
    if not farming() then return end
    if steering() then touchedAt = os.clock() end
    local char, hum, root = kit.parts()
    if not char or G.creating() or os.clock() - touchedAt < 2 or hum.WalkSpeed <= 0 then return end
    local dir = evade or M.away
    if not dir and M.straight then
        local gap = flat(M.straight - root.Position)
        dir = gap.Magnitude > 1 and gap.Unit or nil
    elseif not dir and M.route and not M.route.done then
        local r = M.route
        while r.points[r.i] and flat(r.points[r.i].Position - root.Position).Magnitude < 3 do r.i += 1 end
        local point = r.points[r.i]
        if point then
            local gap = flat(point.Position - root.Position)
            if point.Action == Enum.PathWaypointAction.Jump and gap.Magnitude < 7 then hum.Jump = true end
            dir = gap.Unit
        else
            r.done = true
        end
    end
    if dir then hum:Move(dir, false) end
end)
UI:onUnload(function() RunService:UnbindFromRenderStep(WALK) end)

-- === AUTO FARM AND AUTO QUESTS ===
local RISK = "This game has an anti-cheat, and its staff can look at your screen. Fighting by itself can get you banned, so use an account you can miss."
local WATER = { SeaMonster = true, Leviathankin = true, GlacialShardcrawler = true } -- live under water
local F = { doing = "Off", above = 0, pick = nil, kills = 0, gained = 0, since = nil, deaths = {}, fade = { at = nil, since = 0 }, visited = {}, refused = {}, seen = {}, lootAt = 0 }
local kinds, kindsAt = {}, -100
function F.kinds() -- every kind of monster on this floor: id -> name, level, places
    if os.clock() - kindsAt < 10 and next(kinds) then return kinds end
    kindsAt = os.clock()
    local list = {}
    local function add(id)
        local info = not list[id] and G.mob(id)
        if info then
            list[id] = { id = id, name = tostring(info.displayName or id), level = tonumber(info.level), health = tonumber(info.health) or 1, xp = tonumber(info.experience) or 0,
                boss = info.boss == true or info.miniboss == true or info.worldBoss == true, skip = WATER[id] == true or info.flying == true, spots = {} }
        end
        return list[id]
    end
    local areas = ReplicatedStorage:FindFirstChild("QuestAreas")
    for _, area in ipairs(areas and areas:GetChildren() or {}) do
        local kind = add(area.Name)
        for _, spot in ipairs(kind and area:GetChildren() or {}) do
            if typeof(spot.Value) == "Vector3" then table.insert(kind.spots, spot.Value) end
        end
    end
    for _, foe in ipairs(G.foes()) do add(foe.kind) end
    kinds = list
    return kinds
end
local TOO_FAR = 4000 -- dungeons are on the same map, but you can't walk there
function F.near(kind, from) -- how far the closest place of a kind is
    local best = math.huge
    for _, spot in ipairs(kind.spots) do best = math.min(best, flat(spot - from).Magnitude) end
    return best
end
function F.best(root) -- the kind with the most XP for the health it has, near your level
    local level, best, most = G.level(), nil, nil
    for id, kind in pairs(F.kinds()) do
        local far = F.near(kind, root.Position)
        if not kind.boss and not kind.skip and far < TOO_FAR and kind.level <= level + F.above and not isBlocked(id) then
            local below = level - kind.level
            local share = below <= 5 and 1 or math.max(0.25, 1 - (below - 5) * 0.15)
            local score = kind.xp * share / (kind.health + 30) / (1 + far / 2500)
            if id == F.auto then score *= 1.2 end -- no changing back and forth
            if not most or score > most then best, most = id, score end
        end
    end
    F.auto = best
    return best
end

local farmTop = tabFarm:addGroup("Farm", true)
farmTop:addBanner(RISK, "warning")
local farmGrid = farmTop:addStatGrid({
    { id = "doing", label = "Doing", value = "Off" }, { id = "level", label = "Level", value = "-" },
    { id = "xp", label = "XP per Hour", value = "-" }, { id = "kills", label = "Beaten", value = "0" },
}, 2)
local function letGo() -- puts back what farming changed
    F.doing = "Off"
    stand()
    for _, key in ipairs({ "AutoM1", "AutoSkills", "AutoSkillsStamina", "AutoOpenChests", "ItemMagnet" }) do G.giveBack(key) end
    local char = kit.parts()
    if char then pcall(G.run, false, char) end
end
local function switched(other)
    return function(now)
        if now then
            F.since, F.gained, F.deaths, F.fade.at = os.clock(), 0, {}, nil
        else
            if not on[other] then letGo() end
        end
    end
end
local farmRow = kit.toggle(farmTop, "Auto Farm", "Walks to monsters and beats them with the game's own Auto M1. Moves on every 4 minutes, because the game cuts rewards when you stay in one spot. Your own keys take over at any time.", "autoFarm", false, switched("autoQuests"))
local BEST = "Best for my level"
local pickNames, pickIds = { BEST }, { false }
local pickDrop = farmTop:addDropdown("Monster", "Which kind to go for.", pickNames, 1, function(_, i) F.pick = pickIds[i or 1] or nil end, "farmKind")
UI:foldUnder(farmRow, pickDrop)
UI:loop(5, function() -- the list follows the floor you are on
    local list = {}
    for _, kind in pairs(F.kinds()) do table.insert(list, kind) end
    if #list == 0 then return end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
    local names, ids, at = { BEST }, { false }, 1
    for _, kind in ipairs(list) do
        table.insert(names, ("%s (level %d%s)"):format(kind.name, kind.level, kind.boss and ", boss" or ""))
        table.insert(ids, kind.id)
        if kind.id == F.pick then at = #ids end
    end
    if table.concat(names, "|") == table.concat(pickNames, "|") then return end
    pickNames, pickIds = names, ids
    pickDrop.setOptions(names, at)
end)

local questGroup = tabFarm:addGroup("Quests", true)
local questGrid = questGroup:addStatGrid({ { id = "active", label = "Your Quests", value = "-" }, { id = "board", label = "New Quests In", value = "-" } }, 2)
local questText = questGroup:addLabel("Nothing taken yet.")
kit.toggle(questGroup, "Auto Quests", "Walks to a quest board, takes up to 3 quests for your level and beats those monsters. Goes before Auto Farm when both are on.", "autoQuests", false, switched("autoFarm"))
questGroup:addLabel("Quests for bosses, ghosts and monsters under water are left out.")

local lootGroup = tabFarm:addGroup("Chests and Drops", true)
kit.toggle(lootGroup, "Open Your Chests", "While farming: turns on the game's Auto-open chests, and walks back to one of yours that is still closed.", "openChests", true)
kit.toggle(lootGroup, "Take Your Drops", "While farming: turns on the game's Item magnet, and walks to what it leaves lying. Drops of other players stay where they are.", "takeDrops", true)

local how = tabFarm:addGroup("How to Fight", true)
how:addSlider("Levels Above You", "How strong monsters may be. 0 is safe, lower is safer.", -5, 10, 0, function(v) F.above = v end, { flag = "above" })
kit.toggle(how, "Use Skills", "Turns on the game's own Auto Skills while farming. With Auto Parry or Auto Dodge on, skills leave 30% stamina for those. Pick which skills in the game under Settings > Farming.", "useSkills", true)
kit.toggle(how, "Sprint on Long Walks", "Keeps a third of your stamina for parries and dodges.", "sprint", true)
how:addLabel("Turn on Auto Parry and Auto Dodge on the Stay Alive page too. If the game closes while this is farming, its own Auto M1 stays on: turn it off under Settings > Farming.")

-- Quests ------------------------------------------------------------------------------------------
function F.active() -- quest id -> how far
    local data, list = LocalPlayer:FindFirstChild("Data"), {}
    local folder = data and data:FindFirstChild("Quests")
    folder = folder and folder:FindFirstChild("Active")
    for _, value in ipairs(folder and folder:GetChildren() or {}) do
        if value:IsA("ValueBase") then list[value.Name] = tonumber(value.Value) or 0 end
    end
    return list
end
function F.window(Q) return outside(Q.Window, workspace:GetServerTimeNow()) end
function F.offers(Q, board, active, from) -- what that board has for you, best first
    local list, worth, level, window = {}, {}, G.level(), F.window(Q)
    local data = LocalPlayer:FindFirstChild("Data")
    local taken = data and data:FindFirstChild("Quests")
    taken = taken and taken:FindFirstChild("Taken")
    for _, id in ipairs(outside(Q.Offers, window, board)) do
        local quest = Q.Definitions[id]
        local goal = quest and quest.Objective
        local kind = goal and goal.Kind == "Defeat" and F.kinds()[goal.Mob]
        local before = taken and taken:FindFirstChild(id)
        if kind and not active[id] and not (before and before.Value == window) and (F.refused[id] or 0) < os.clock() and not kind.boss and not kind.skip and F.near(kind, from) < TOO_FAR
            and not isBlocked(kind.id) and math.max(tonumber(quest.LevelRequirement) or 1, kind.level) <= level + F.above and kind.level >= level - 9 then
            local value = (table.find(Q.TierOrder, quest.Tier) or 1) + kind.level / 100
            worth[kind.id] = (worth[kind.id] or 0) + value
            table.insert(list, { id = id, kind = kind.id, value = value })
        end
    end
    table.sort(list, function(a, b) -- quests for the same monster count at the same time, so those go together
        if worth[a.kind] ~= worth[b.kind] then return worth[a.kind] > worth[b.kind] end
        if a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    return list
end
function F.boards(Q, root)
    local list = {}
    for id, model in pairs(outside(Q.BoardModels)) do
        local info, at = Q.Boards[id] or {}, model:GetPivot().Position
        local sum, count = 0, 0
        for _, mob in ipairs(type(info.Mobs) == "table" and info.Mobs or {}) do
            local kind = F.kinds()[mob]
            if kind and not kind.boss and not kind.skip then sum, count = sum + kind.level, count + 1 end
        end
        local safe = count == 0 or sum / count <= G.level() + F.above + 2 or flat(at - root.Position).Magnitude < 700 -- no long walk into a place that is too strong for you
        if safe and not isBlocked(id) then table.insert(list, { id = id, at = at, name = info.Name or id }) end
    end
    return list
end
function F.quests(root) -- which monsters the quests need. Second value: busy walking to or standing at a board
    local Q = G.need("Data", "Quests")
    local active, wanted, todo, count = F.active(), {}, 0, 0
    for id, progress in pairs(active) do
        local quest = Q.Definitions[id]
        if quest and outside(Q.OnThisFloor, id) then
            count += 1
            local goal = quest.Objective
            if progress < (tonumber(goal.Count) or 1) and goal.Kind == "Defeat" and F.kinds()[goal.Mob] and not isBlocked(goal.Mob) then
                wanted[goal.Mob] = true
                todo += 1
            end
        end
    end
    local room = (tonumber(Q.MaxActive) or 3) - count
    if F.asking then
        if os.clock() - F.asking > 12 then F.asking = nil end
        F.doing = "Taking a quest"
        return nil, true
    end
    local best, most, pick
    if room > 0 then
        for _, board in ipairs(F.boards(Q, root)) do
            local offers = F.offers(Q, board.id, active, root.Position)
            local gap = flat(board.at - root.Position).Magnitude
            local score = math.min(#offers, room) - gap / 1500
            if #offers > 0 and (todo == 0 or gap < 60) and (not most or score > most) then best, most, pick = board, score, offers[1] end
        end
    end
    if best then
        if not walkTo(root, best.at, 18, best.id) then
            F.doing = "Walking to the board: " .. best.name
            return nil, true
        end
        F.doing, F.asking = "Taking a quest", os.clock()
        local id = pick.id
        G.takeQuest(id, function(ok, message)
            F.asking = nil
            F.refused[id] = os.clock() + (ok and 5 or 300)
            if not ok then F.said = tostring(message or "no reason given") end
        end)
        return nil, true
    end
    return next(wanted) and wanted or nil, false
end

-- Fighting ----------------------------------------------------------------------------------------
local target, struck = nil, nil -- struck: the last time the target lost health while you were in reach
local function others(at) -- someone else is fighting there
    for _, plr in ipairs(Players:GetPlayers()) do
        local body = plr ~= LocalPlayer and plr.Character
        local part = body and body:FindFirstChild("HumanoidRootPart")
        if part and (part.Position - at).Magnitude < 18 then return true end
    end
    return false
end
function F.choose(root, wanted, list, moveOn)
    local best, least
    for _, foe in ipairs(list) do
        local at = foe.root.Position
        if wanted[foe.kind] and not isBlocked(foe.model) and not (moveOn and flat(at - F.fade.at).Magnitude < 45) then
            local cost = (at - root.Position).Magnitude + math.abs(at.Y - root.Position.Y)
            if target and target.model == foe.model then cost -= 15 elseif others(at) then cost += 80 end
            if cost < 700 and (not least or cost < least) then best, least = foe, cost end
        end
    end
    return best
end
function F.fight(root, wanted, list)
    if not F.fade.at or flat(root.Position - F.fade.at).Magnitude > 35 then F.fade.at, F.fade.since = root.Position, os.clock() end
    local moveOn = os.clock() - F.fade.since > 240
    if target and target.hum.Health <= 0 and target.close then F.kills += 1 end
    local foe = F.choose(root, wanted, list, moveOn)
    if not foe then
        target = nil
        local spot, least, kind
        for id in pairs(wanted) do
            for _, at in ipairs(F.kinds()[id].spots) do
                local gap = flat(at - root.Position).Magnitude
                local key = id .. tostring(at)
                if gap < 25 then F.visited[key] = os.clock() end
                if os.clock() - (F.visited[key] or -100) > 45 and not (moveOn and flat(at - F.fade.at).Magnitude < 45) and gap < TOO_FAR and (not least or gap < least) then spot, least, kind = at, gap, F.kinds()[id] end
            end
        end
        if not spot then
            stand()
            F.doing = "Waiting for monsters"
            return
        end
        F.doing = "Looking for " .. kind.name
        walkTo(root, spot, 20, kind.id)
        return least
    end
    if not target or target.model ~= foe.model then
        target, struck = foe, { health = foe.hum.Health, at = os.clock() }
    end
    local reach, ranged = G.reach()
    local gap = (foe.root.Position - root.Position).Magnitude - foe.wide
    local name = F.kinds()[foe.kind] and F.kinds()[foe.kind].name or foe.kind
    target.close = gap <= reach
    if foe.hum.Health < struck.health or not target.close then struck.health, struck.at = foe.hum.Health, os.clock() end
    if os.clock() - struck.at > 12 then -- in reach, but it doesn't lose health
        giveUp(foe.model, 60)
        return
    end
    F.doing = (target.close and "Fighting " or "Going to ") .. name
    walkTo(root, foe.root.Position, foe.wide + (ranged and reach * 0.75 or 6), foe.model)
    return gap
end

-- Loot --------------------------------------------------------------------------------------------
function F.findLoot(root) -- the closest thing of yours that still lies around
    local best, least
    local function look(key, at, most, found)
        local gap = (at - root.Position).Magnitude
        if gap < most and (not least or gap < least) and not isBlocked(key) then
            best, least = found, gap
            best.key, best.at = key, at
        end
    end
    local chests = on.openChests and workspace:FindFirstChild("QuestChests")
    for _, chest in ipairs(chests and chests:GetChildren() or {}) do
        if chest:GetAttribute("OwnerUserId") == LocalPlayer.UserId and chest:GetAttribute("OpenedAt") == nil
            and workspace:GetServerTimeNow() - (tonumber(chest:GetAttribute("SpawnedAt")) or 0) > 4 then -- new ones open by themselves
            look(chest, chest:GetPivot().Position, 400, { chest = chest, near = 7, name = "Opening your chest" })
        end
    end
    local seen = {}
    for _, drop in ipairs(on.takeDrops and workspace:GetChildren() or {}) do
        if drop.Name == "ItemDrop" or drop.Name == "SkillDrop" then
            seen[drop] = F.seen[drop] or os.clock()
            local part = os.clock() - seen[drop] > 4 and drop:FindFirstChildWhichIsA("BasePart", true) -- the magnet takes most of them sooner
            for _, label in ipairs(part and drop:GetDescendants() or {}) do
                local text = label:IsA("TextLabel") and label.Text or ""
                if text == LocalPlayer.Name or text:sub(1, #LocalPlayer.Name + 2) == LocalPlayer.Name .. " (" then -- "Name (25s)"
                    look(drop, part.Position, 120, { near = 2, name = "Taking your drop" })
                    break
                end
            end
        end
    end
    F.seen = seen
    return best
end
function F.takeLoot(root) -- true while it is busy with that
    if target and target.close and target.hum.Health > 0 and target.model.Parent then return false end -- first finish the fight
    if os.clock() - F.lootAt > 1 then F.lootAt, F.loot = os.clock(), F.findLoot(root) end
    local loot = F.loot
    if not loot or not loot.key.Parent or isBlocked(loot.key) then return false end
    F.doing = loot.name
    if not walkTo(root, loot.at, loot.near, loot.key) then
        return not isBlocked(loot.key)
    end
    F.reachedAt = F.reachedAt and F.reachedAt.key == loot.key and F.reachedAt or { key = loot.key, at = os.clock() }
    local prompt = loot.chest and loot.chest:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt and env.fireproximityprompt and os.clock() - (F.openedAt or -10) > 2 then
        F.openedAt = os.clock()
        env.fireproximityprompt(prompt)
    end
    if os.clock() - F.reachedAt.at > 8 then giveUp(loot.key, 300) end -- it does not want to
    return true
end

local think = safe("Auto Farm", { "autoFarm", "autoQuests" }, 1, function()
    if not farming() then return end
    local char, hum, root = kit.parts()
    if G.creating() then
        F.doing = "Finish your character first"
        return stand()
    elseif not char then
        F.doing = "Waiting until you are back"
        return stand()
    elseif char:GetAttribute("Mounted") == true then
        F.doing = "Get off your mount first"
        return stand()
    end
    G.borrow("AutoM1", true)
    if on.useSkills then G.borrow("AutoSkills", true) else G.giveBack("AutoSkills") end
    G.saveStamina(on.useSkills and (on.autoParry or on.autoDodge))
    if on.openChests then G.borrow("AutoOpenChests", true) else G.giveBack("AutoOpenChests") end
    if on.takeDrops then G.borrow("ItemMagnet", true) else G.giveBack("ItemMagnet") end
    if os.clock() - touchedAt < 2 then
        F.doing = "You are walking"
        M.route, M.straight, M.away, M.mark = nil, nil, nil, nil
        return
    end
    local list, health = G.foes(), hum.Health / math.max(hum.MaxHealth, 1) * 100
    if on.backOff and health < backAt then F.resting = true elseif not on.backOff or health >= restTill then F.resting = false end
    if F.resting then
        local close = {}
        for _, foe in ipairs(list) do if (foe.root.Position - root.Position).Magnitude < 60 then table.insert(close, foe) end end
        stand()
        M.away = #close > 0 and wayOut(root, close) or nil
        F.doing = #close > 0 and "Backing off" or "Healing"
        G.run(#close > 0 and G.stamina(char) > 0.2, char)
        return
    end
    if (on.openChests or on.takeDrops) and F.takeLoot(root) then
        G.run(on.sprint and M.route ~= nil and G.stamina(char) > 0.35, char)
        return
    end
    local wanted, busy
    if on.autoQuests then wanted, busy = F.quests(root) end
    if busy then
        G.run(on.sprint and (M.route or M.straight) ~= nil and G.stamina(char) > 0.35, char)
        return
    end
    if not wanted and on.autoFarm then
        local id = F.pick
        if not id or not F.kinds()[id] then id = F.best(root) end
        if id and isBlocked(id) then
            stand()
            F.doing = "Can't find the way. Walk closer"
            return
        end
        wanted = id and { [id] = true }
    end
    if not wanted then
        stand()
        F.doing = on.autoQuests and "No quests for your level right now" or "No monsters for your level here"
        return
    end
    local far = F.fight(root, wanted, list)
    G.run(on.sprint and (far or 0) > 45 and G.stamina(char) > (running and 0.35 or 0.6), char)
end)
UI:loop(0.2, function() think() end)
UI:onUnload(letGo)

-- Three deaths in ten minutes: something is too strong here
local wasAlive = false
UI:loop(0.5, function()
    local living = kit.parts() ~= nil
    if wasAlive and not living and farming() then
        table.insert(F.deaths, os.clock())
        F.resting, F.fade.at = false, nil
        local recent = 0
        for _, at in ipairs(F.deaths) do if os.clock() - at < 600 then recent += 1 end end
        if recent >= 3 then
            F.deaths = {}
            for _, flag in ipairs({ "autoFarm", "autoQuests" }) do if on[flag] then UI:setFlag(flag, false) end end
            UI:notify("Farming stopped", "You died 3 times in 10 minutes. Pick a weaker monster or lower Levels Above You.", "warning", 15)
        end
    end
    wasAlive = living
end)

local function commas(n)
    local text = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (text:gsub("^,", ""))
end
local lastXp
UI:loop(1, function()
    local xp = tonumber(G.saved(LocalPlayer, "Progression", "Experience"))
    if xp and lastXp and farming() then F.gained += xp >= lastXp and xp - lastXp or xp end -- it starts at 0 again on a new level
    lastXp = xp or lastXp
    local hours = F.since and (os.clock() - F.since) / 3600 or 0
    farmGrid.setMany({ doing = F.doing, level = tostring(G.level()), kills = tostring(F.kills), xp = hours > 0.008 and commas(F.gained / hours) or "-" })
    local Q = G.module("Data", "Quests")
    if not Q then return end
    local lines = {}
    for id, progress in pairs(F.active()) do
        local quest = Q.Definitions[id]
        if quest then table.insert(lines, ("%s: %d of %d"):format(tostring(quest.Name), progress, tonumber(quest.Objective.Count) or 1)) end
    end
    table.sort(lines)
    local count = #lines
    if F.said then table.insert(lines, "The board said: " .. F.said) end
    local text = #lines > 0 and table.concat(lines, "\n") or "Nothing taken yet."
    if questText.Text ~= text then questText.Text = text end
    local ok, left = pcall(outside, Q.SecondsLeft, workspace:GetServerTimeNow())
    questGrid.setMany({ active = ("%d of %d"):format(count, tonumber(Q.MaxActive) or 3), board = ok and tonumber(left) and ("%d:%02d"):format(left // 60, left % 60) or "-" })
end)

-- === PLAYERS ===
local P = { range = 40, target = nil }
function P.on(plr)
    local char = plr.Character
    return char ~= nil and char:GetAttribute("PvPOn") == true
end
function P.about(plr)
    local bonus = B.bonus(plr)
    local ahead = G.level(plr) - G.level()
    local text = ahead >= 5 and ahead .. " levels above you" or ahead <= -5 and -ahead .. " levels below you" or "About your level"
    local rank = math.max(B.rank.Race[plr:GetAttribute("Race")] or 0, B.rank.Lineage[plr:GetAttribute("Lineage")] or 0)
    return bonus, text .. (rank >= 5 and ", top build" or rank == 4 and ", strong build" or "")
end
local around = tabPlayers:addGroup("PvP Around You", true)
local aroundGrid = around:addStatGrid({ { id = "you", label = "Your PvP", value = "-" }, { id = "count", label = "Players With PvP On", value = "-" } }, 2)
local aroundText = around:addLabel("Nobody here has PvP on.")
local marks = kit.markers()
local RED, BLUE, ORANGE = Color3.fromRGB(255, 95, 95), Color3.fromRGB(110, 162, 255), Color3.fromRGB(255, 170, 60)
local function drawPlayers()
    local seen = {}
    local _, _, me = kit.parts()
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr ~= LocalPlayer and plr.Character
        local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
        if hum and root and (P.on(plr) or not on.espPvp) then
            seen[char] = true
            local away = me and (", %d studs"):format((root.Position - me.Position).Magnitude) or ""
            marks.set(char, root, ("%s\nLevel %d%s%s"):format(plr.DisplayName, G.level(plr), P.on(plr) and ", PvP" or "", away),
                plr == P.target and ORANGE or P.on(plr) and RED or BLUE, hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 0)
        end
    end
    marks.keep(seen)
end
local espRow = kit.toggle(around, "Show Players", "Name, level, health and distance through walls. Red has PvP on.", "esp", false, function(now)
    if now then drawPlayers() else marks.clear() end
end)
UI:foldUnder(espRow, kit.toggle(around, "Only Players With PvP On", "Leaves everyone else out.", "espPvp", false))
UI:loop(0.2, function() if on.esp then drawPlayers() end end)
kit.toggle(around, "Warn Me", "Says so when someone with PvP on comes within 120 studs while your own PvP is on.", "pvpWarn", true)
local warned = {}
UI:loop(1, function()
    local mine, lines, close = P.on(LocalPlayer), {}, {}
    local _, _, me = kit.parts()
    for _, plr in ipairs(Players:GetPlayers()) do
        local root = plr ~= LocalPlayer and P.on(plr) and plr.Character:FindFirstChild("HumanoidRootPart")
        if root then
            local away = me and (root.Position - me.Position).Magnitude or math.huge
            table.insert(lines, ("%s: level %d%s"):format(plr.DisplayName, G.level(plr), me and (", %d studs away"):format(away) or ""))
            if mine and away < 120 then
                close[plr] = true
                if on.pvpWarn and os.clock() - (warned[plr] or -60) > 60 then
                    warned[plr] = os.clock()
                    local _, about = P.about(plr)
                    UI:notify("PvP player close", ("%s, level %d. %s."):format(plr.DisplayName, G.level(plr), about), "warning", 6)
                end
            end
        end
    end
    for plr in pairs(warned) do if not plr.Parent then warned[plr] = nil end end
    table.sort(lines)
    aroundGrid.setMany({ you = mine and "On" or G.level() < 25 and "From level 25" or "Off", count = tostring(#lines) })
    local text = #lines > 0 and table.concat(lines, "\n") or "Nobody here has PvP on."
    if aroundText.Text ~= text then aroundText.Text = text end
end)

local who = tabPlayers:addGroup("Look at a Player", true)
local chosen
who:addPlayerDropdown("Player", "Shows their level, build and weapon.", { excludeSelf = true, includeNone = true }, function(plr) chosen = plr end)
local whoGrid = who:addStatGrid({
    { id = "level", label = "Level", value = "-" }, { id = "pvp", label = "PvP", value = "-" },
    { id = "race", label = "Race", value = "-" }, { id = "lineage", label = "Lineage", value = "-" },
    { id = "blessing", label = "Blessing", value = "-" }, { id = "height", label = "Height", value = "-" },
    { id = "weapon", label = "Weapon", value = "-" }, { id = "damage", label = "Damage From Build", value = "-" },
}, 2)
local whoText = who:addLabel("Pick a player.")
UI:loop(1, function()
    local plr = chosen and chosen.Parent and chosen or nil
    local text = "Pick a player."
    if plr then
        local bonus, about = P.about(plr)
        local function name(kind)
            local id = plr:GetAttribute(kind)
            return id and id ~= "" and (B.info(kind, id)) or "-"
        end
        text = about .. "."
        whoGrid.setMany({ level = tostring(G.level(plr)), pvp = P.on(plr) and "On" or "Off", race = name("Race"), lineage = name("Lineage"), blessing = name("Blessing"),
            height = tostring(plr:GetAttribute("Height") or "-"), damage = percent(bonus.Damage), weapon = tostring(G.saved(plr, "Equipment", "Weapon") or "-"):gsub("(%l)(%u)", "%1 %2") })
    else
        whoGrid.setMany({ level = "-", pvp = "-", race = "-", lineage = "-", blessing = "-", height = "-", weapon = "-", damage = "-" })
    end
    if whoText.Text ~= text then whoText.Text = text end
end)

-- === PVP ASSIST ===
local assist = tabPvp:addGroup("PvP Assist", true)
assist:addBanner("Other players can report you, and staff can watch. PvP help is the quickest way to get noticed here.", "warning")
local pvpGrid = assist:addStatGrid({
    { id = "target", label = "Target", value = "-" }, { id = "level", label = "Level", value = "-" },
    { id = "health", label = "Health", value = "-" }, { id = "away", label = "Distance", value = "-" },
}, 2)
assist:addLabel("You do the attacking. This only works on players who have PvP on, while yours is on too (from level 25, in the game's settings).")
local turn = kit.override()
local faceRow = kit.toggle(assist, "Keep Facing Target", "Turns you to the closest player with PvP on, so your swings don't miss.", "pvpFace", false, function(now)
    if not now then turn.restore() end
end)
UI:foldUnder(faceRow, assist:addSlider("Within", "How close they must be.", 10, 100, P.range, function(v) P.range = v end, { suffix = " studs", flag = "pvpRange" }))
kit.toggle(assist, "Parry Players", "Parries their marked attacks just before they land.", "pvpParry", false)
UI:foldUnder(kit.toggle(assist, "Parry Normal Swings Too", "Also when someone close swings at you without a mark. Costs a lot of stamina and won't always be in time.", "pvpSwings", false))
kit.toggle(assist, "Dodge Players", "Dodges what can't be parried, or when Parry isn't ready.", "pvpDodge", false)
assist:addLabel("Tip: PvP damage is a tenth of normal and health comes back 3 seconds after the last hit. So keep hitting, and save stamina for parries.")

function P.find(me)
    if not P.on(LocalPlayer) then return nil end
    local best, least
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr ~= LocalPlayer and P.on(plr) and plr.Character
        local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
        if hum and root and hum.Health > 0 then
            local away = (root.Position - me.Position).Magnitude
            if plr == P.target then away -= 8 end -- stays on the same one
            if away <= P.range and (not least or away < least) then best, least = plr, away end
        end
    end
    return best
end
UI:loop(0.1, function()
    local _, _, me = kit.parts()
    P.target = me and (on.pvpFace or on.pvpParry or on.pvpDodge) and P.find(me) or nil
end)
UI:loop(0.3, function()
    local char = P.target and P.target.Character
    local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
    local _, _, me = kit.parts()
    if not (hum and root and me) then return pvpGrid.setMany({ target = "-", level = "-", health = "-", away = "-" }) end
    pvpGrid.setMany({ target = P.target.DisplayName, level = tostring(G.level(P.target)), health = ("%d of %d"):format(hum.Health, hum.MaxHealth), away = ("%d studs"):format((root.Position - me.Position).Magnitude) })
end)
UI:track(RunService.RenderStepped:Connect(function()
    if not on.pvpFace then return end
    local char, hum, root = kit.parts()
    local other = P.target and P.target.Character and P.target.Character:FindFirstChild("HumanoidRootPart")
    local gap = char and other and flat(other.Position - root.Position)
    if not gap or gap.Magnitude < 1 or char:GetAttribute("Stunned") == true or char:GetAttribute("Ragdolled") == true
        or os.clock() - (tonumber(LocalPlayer:GetAttribute("LastDodgeAt")) or -10) < 0.6 then -- a dodge turns you itself
        return turn.restore()
    end
    turn.set(hum, "AutoRotate", false)
    root.CFrame = CFrame.lookAt(root.Position, root.Position + gap)
end))

-- === TOOLS ===
kit.tools(tabTools:addGroup("Tools", true))
tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
