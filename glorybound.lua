-- GloryBound hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts (2026-12-23):
--   Training: stand at a barbell and push. The server counts at most 3 pushes a second. When your strength reaches
--     the cap of your rebirth, more pushes do nothing until you rebirth, which also needs a level.
--   Adrenaline: while you lift, a stamp pops up. x2 can be caught at any moment for 2 seconds, x3 when its ring closes.
--     The server writes down catches quicker than a person can react, and a row of 12 with the same timing.
--   Fighting: a hit has a start and a moment it lands. Every character carries the move it is doing (Move, MoveAt,
--     MoveDuration), and the reach, angle and landing time of each move are in Defs.Kits and Defs.CombatMoves.
--   Enemies carry AIState "Windup" and WindupEnd before they hit.
--   Teams: PvpTeam, and PvpSide in Free For All. In the sparring pit: Sparring and SparRing.
--   Bow: a tap is a quick shot. Holding draws it, full after about 0.65 s, for up to 2.4 times the damage and through two enemies.
--   Boons: the offer comes as a match event ("boonOffer"), the answer is BoonPick with its id.
--   Runs: the lobby and the arena are different places, so the hub starts again on every trip.
--   MatchmakingController.join("ArenaPVE", "solo") starts a run, RetryQueueS1.retry() is the Retry button at the end.
-- Everything is done through the game's own key handlers (push, attack, block, dash, blessing), so its own
-- cooldowns and checks still count. Nothing changes your reach, damage or cooldowns: the server decides those.
-- The server keeps count of how many of your parries are perfect, and looks at how you move in matches.
-- Left alone on purpose: AdminGive and everything else for staff, and everything that costs Robux.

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
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = Players.LocalPlayer

-- After a trip this can start before the game has loaded its own scripts. Reading them too early gives nothing.
do
    local function there(root, ...)
        for _, name in ipairs({ ... }) do root = root and root:FindFirstChild(name) end
        return root ~= nil
    end
    local function loaded()
        return LocalPlayer:GetAttribute("DataLoaded") == true and there(LocalPlayer, "PlayerScripts", "Controllers", "CombatController")
            and there(LocalPlayer, "PlayerScripts", "Controllers", "RetryQueueS1") and there(ReplicatedStorage, "Shared", "Defs", "Kits") and there(ReplicatedStorage, "GameState")
    end
    if not loaded() then
        local since = os.clock()
        while not loaded() and os.clock() - since < 60 do task.wait(0.25) end
        task.wait(3) -- the game starts them itself first
    end
end

local UI = CoolGUI.new({
    title        = "GloryBound",
    subtitle     = "Training and combat",
    version      = "v1.11",
    glyph        = "G",
    theme        = "obsidian",
    configFolder = "GloryBound",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabTrain = UI:addTab("Training", catMain, { icon = "dumbbell" })
local tabFight = UI:addTab("Combat", catMain, { icon = "swords" })
local tabSee = UI:addTab("Enemies", catWorld, { icon = "eye" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME'S OWN MODULES ===
local function module(root, ...)
    local at = root
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    if not at then return end
    local got, done
    task.spawn(function() -- in its own thread, see outside()
        local ok, value = pcall(require, at)
        got, done = ok and type(value) == "table" and value or nil, true
    end)
    local since = os.clock()
    while not done and os.clock() - since < 10 do task.wait() end -- some wait for others
    return got
end
-- After a call into a game's own functions the executor may no longer let that thread touch this window
-- ("lacking capability Plugin"). So each call gets a short thread of its own. Not for functions that wait.
local function outside(fn, ...)
    if type(fn) ~= "function" then return nil end
    local got
    task.spawn(function(...) got = table.pack(pcall(fn, ...)) end, ...)
    if got and got[1] then return table.unpack(got, 2, got.n) end
    return nil
end
local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
local controllers = scripts and scripts:FindFirstChild("Controllers")
local Combat = module(controllers, "CombatController") or {}
local Input = module(controllers, "InputController") or {}
local State = module(controllers, "ClientState") or {}
local Training = module(controllers, "TrainingController") or {}
local Camera = module(controllers, "CameraController") or {}
local Blessing = module(controllers, "AbilityFx") or {}
local Adrenaline = module(controllers, "InkAdrenaline") or {}
local NewInput = module(controllers, "CombatV2Input") or {}
local BoonMenu = module(controllers, "BoonController") or {}
local Matchmaking = module(controllers, "MatchmakingController") or {}
local RetryButton = module(controllers, "RetryQueueS1") or {}
local gameShared = ReplicatedStorage:FindFirstChild("Shared")
local Kits = module(gameShared, "Defs", "Kits") or {}
local NewMoves = module(gameShared, "Defs", "CombatMoves") or {}
local Boons = module(gameShared, "Defs", "Boons") or {}
local Abilities = module(gameShared, "Defs", "Abilities") or {}
local Rebirths = module(gameShared, "Defs", "Rebirth") or {}
local canTrain = Input.pressBound and State.get and Training.autoInfo and true or false
local canFight = Combat.attack and Combat.isActive and Combat.getCooldowns and Input.pressBound and Kits.getMove and true or false
if not (canTrain and canFight) then
    UI:notify("The game changed", "This hub can't read some of the game's own scripts any more, so "
        .. (canTrain and "combat" or canFight and "training" or "training and combat") .. " won't work.", "danger", 15)
end

local function mine(name) return LocalPlayer:GetAttribute(name) end
local function state() local s = outside(State.get) return type(s) == "table" and s or {} end
local function press(name) -- the same as tapping that key
    outside(Input.pressBound, name, true)
    outside(Input.pressBound, name, false)
end
local function body() -- only while you are alive
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (root and hum and hum.Health > 0) then return end
    return char, hum, root
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function short(n)
    for _, unit in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e4, "K" } }) do
        if n >= unit[1] then return ("%.4g%s"):format(n / (unit[1] == 1e4 and 1e3 or unit[1]), unit[2]) end
    end
    return tostring(math.floor(n + 0.001))
end
local function clock(sec)
    sec = math.max(0, math.ceil(sec))
    if sec >= 3600 then return ("%dh %dm"):format(sec // 3600, sec % 3600 // 60) end
    return ("%d:%02d"):format(sec // 60, sec % 60)
end
local on = {} -- which features are on
local function toggle(group, title, desc, flag, default, fn)
    on[flag] = default or false
    return group:addToggle(title, desc, default or false, function(v)
        on[flag] = v
        if fn then fn(v) end
    end, flag)
end
local said = {}
local function safe(label, fn, ...) -- one error must not stop a loop
    local ok, err = pcall(fn, ...)
    if not ok and said[label] ~= tostring(err) then
        said[label] = tostring(err)
        task.defer(function() UI:log(label .. " had a problem: " .. tostring(err), "danger") end)
    end
end

-- === TRAINING ===
local lift = tabTrain:addGroup("Training", true)
local trainInfo = lift:addStatGrid({
    { id = "doing", label = "Doing", value = "Off" },
    { id = "strength", label = "Strength", value = "-" },
    { id = "rate", label = "Per minute", value = "-" },
    { id = "left", label = "Full in", value = "-" },
}, 2)
local bar = lift:addProgressBar("Barbell", "Your strength on the way to the cap of this rebirth.", 0)
local doing, walkId, rebirthRest, stepsAt = "Off", 0, 0, 0
local function stopWalking()
    walkId += 1
    local _, hum, root = body()
    if hum then hum:MoveTo(root.Position) end
end
toggle(lift, "Auto Train", "Goes to a free barbell in the lobby and pushes as fast as the server counts.", "train", false, function(v)
    if v then return end
    if doing == "Walking to a barbell" then stopWalking() end
    doing = "Off"
end)
toggle(lift, "Walk There by Itself", "Off: it only pushes once you are at a barbell yourself.", "walkThere", true)
toggle(lift, "Boosted Barbells First", "They give 1.5x, if you have unlocked them.", "boosted", true)
local function atBarbell()
    local name = mine("Training")
    return type(name) == "string" and name ~= "" and name or nil
end
local rush = tabTrain:addGroup("Adrenaline", true)
local rushInfo = rush:addStatGrid({ { id = "now", label = "Boost", value = "-" }, { id = "caught", label = "Caught", value = "0" } }, 2)
local react = 0.6
local rushToggle = toggle(rush, "Auto Adrenaline", "Catches the x2 and x3 stamps that pop up while you train, also when you push yourself.", "adrenaline")
rush:addSlider("Catch After", "For x2. The x3 is always caught when its ring closes.", 0.3, 1.5, react, function(v) react = v end, { step = 0.1, suffix = " s", flag = "react" })
rush:addLabel("The game writes down players whose timing is the same every time, and this hub does not hide that. Catching some yourself is the safest.")
local canCatch = type(Adrenaline._st) == "function" and type(Adrenaline.tap) == "function"
if not canCatch then rushToggle.setEnabled(false) end
local rushSeen, caught, boostAt, triedAt = nil, 0, nil, -math.huge
UI:track(RunService.Heartbeat:Connect(function()
    if not canCatch or not atBarbell() then rushSeen = nil return end
    safe("Auto Adrenaline", function()
        local all = outside(Adrenaline._st)
        local now = type(all) == "table" and all.state
        rushSeen = type(now) == "table" and now.boost or nil
        if rushSeen and rushSeen.at ~= boostAt then -- the server said yes to a catch, yours or the hub's
            boostAt = rushSeen.at
            caught += 1
        end
        local seal = type(now) == "table" and now.seal
        if not on.adrenaline or not seal or seal.pressed or os.clock() - triedAt < 0.2 then return end
        local open = os.clock() - seal.at
        local closes = (seal.n == 3 and seal.d or 0) + seal.w
        if open >= (seal.n == 3 and closes or math.min(react, closes)) and open <= closes + (seal.l or 0) then
            triedAt = os.clock()
            outside(Adrenaline.tap, seal.id)
        end
    end)
end))
UI:loop(0.25, function()
    local left = rushSeen and rushSeen.at + rushSeen.dur - os.clock() or 0
    rushInfo.setMany({ now = left > 0 and ("x%d, %d s"):format(rushSeen.n, math.ceil(left)) or "-", caught = tostring(caught) })
end)
local again = tabTrain:addGroup("Rebirth", true)
local nextUp = again:addStatGrid({ { id = "now", label = "Rebirth", value = "-" }, { id = "level", label = "Level needed", value = "-" } }, 2)
toggle(again, "Auto Rebirth", "Rebirths at the barbell when it is full and your level is high enough. Strength starts over, level, gear and cash stay.", "rebirth")

local function strengthNow()
    local s = state()
    local rebirth = tonumber(mine("Rebirth")) or tonumber(s.Rebirth) or 0
    local strength, cap = tonumber(s.Strength) or 0, tonumber(s.StrengthCap) or 0
    local need, have = tonumber(s.StrengthXPToNext) or 0, tonumber(s.StrengthXP) or 0
    return { strength = strength, cap = cap, rebirth = rebirth, level = tonumber(mine("Level")) or tonumber(s.Level) or 0,
        part = need > 0 and math.clamp(have / need, 0, 1) or 0, last = rebirth >= (Rebirths.MaxRebirth or 50) }
end
local function full(s) return s.cap > 0 and s.strength >= s.cap and not s.last end
local function inLobby()
    return mine("Zone") ~= "Arena" and mine("Sparring") ~= true and mine("TrainRoom") ~= true
end
local function freeBarbell(root)
    local lobby = workspace:FindFirstChild("Lobby")
    local gym = lobby and lobby:FindFirstChild("Gym")
    local bars = gym and gym:FindFirstChild("Barbells")
    if not bars then return end
    local taken = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local name = plr ~= LocalPlayer and plr:GetAttribute("Training")
        if name and name ~= "" then taken[name] = true end
    end
    local best, bestCost, spot
    for _, b in ipairs(bars:GetChildren()) do
        local prompt = b:FindFirstChildWhichIsA("ProximityPrompt", true)
        if prompt and prompt.Enabled and not taken[b.Name] then
            local boost = prompt.ObjectText:find("Boosted") ~= nil
            if not boost or mine("BoostUnlocked") == true then
                local at = prompt.Parent:IsA("Attachment") and prompt.Parent.WorldPosition or prompt.Parent:IsA("BasePart") and prompt.Parent.Position or b:GetPivot().Position
                local cost = (at - root.Position).Magnitude + (on.boosted and not boost and 1000 or 0)
                if not best or cost < bestCost then best, bestCost, spot = prompt, cost, at end
            end
        end
    end
    return best, spot
end
local function walkTo(spot, near) -- true when you got there
    walkId += 1
    local id = walkId
    local _, hum, root = body()
    if not hum then return false end
    local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
    local found = pcall(function() path:ComputeAsync(root.Position, spot) end) and path.Status == Enum.PathStatus.Success
    local points = found and path:GetWaypoints() or { { Position = spot } }
    for i, point in ipairs(points) do
        if i > 1 or #points == 1 then
            if point.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
            local till = os.clock() + 4
            hum:MoveTo(point.Position)
            while flat(root.Position - point.Position).Magnitude > 2.5 do
                task.wait(0.1)
                if id ~= walkId or not on.train or not UI:isAlive() or not root.Parent or not inLobby() then return false end
                if flat(root.Position - spot).Magnitude <= near then return true end
                if os.clock() > till then return false end
            end
        end
    end
    return flat(root.Position - spot).Magnitude <= near + 2
end
local steer = { "W", "A", "S", "D", "Up", "Down", "Left", "Right" }
local function steering() -- you are walking yourself
    if UserInputService:GetFocusedTextBox() then return false end
    for _, key in ipairs(steer) do if UserInputService:IsKeyDown(Enum.KeyCode[key]) then return true end end
    return false
end
local touchedAt, travelAt, goBusy = -math.huge, -math.huge, false
local function goTrain()
    if not on.walkThere then doing = "Stand at a barbell" return end
    if os.clock() - touchedAt < 5 then doing = "Waiting, you are walking" return end
    local _, _, root = body()
    if not root then return end
    local prompt, spot = freeBarbell(root)
    if not prompt or (spot - root.Position).Magnitude > 90 then -- far away or not loaded: the game's own fast travel
        if os.clock() - travelAt > 8 and type(Camera.travelFade) == "function" then
            travelAt = os.clock()
            doing = "Travelling to the gym"
            outside(Camera.travelFade, "Gym")
            task.wait(2.5)
        elseif not prompt then
            doing = "No free barbell"
        end
        return
    end
    if (spot - root.Position).Magnitude > prompt.MaxActivationDistance - 2 then
        doing = "Walking to a barbell"
        local there = walkTo(spot, prompt.MaxActivationDistance - 3)
        stopWalking()
        if not there then return end
    end
    if on.train and prompt.Parent and not atBarbell() then
        fireproximityprompt(prompt)
        task.wait(1.2)
    end
end
local function doRebirth(s)
    rebirthRest = os.clock() + 8
    doing = "Rebirth"
    outside(State.fire, "Rebirth")
    local before = s.rebirth
    task.delay(6, function()
        if not UI:isAlive() then return end
        if (tonumber(mine("Rebirth")) or 0) > before then
            UI:notify("Rebirth " .. (before + 1), "Your strength starts over with a higher cap.", "success", 6)
        else
            rebirthRest = os.clock() + 60
            UI:log("The server did not accept the rebirth, trying again in a minute", "warning")
        end
    end)
end
UI:loop(0.5, function()
    if steering() then touchedAt = os.clock() end
    if not on.train or not canTrain or goBusy then return end
    goBusy = true
    safe("Auto Train", function()
        if not inLobby() then doing = "Waits until you are back in the lobby" return end
        if not atBarbell() then return goTrain() end
        local s = strengthNow()
        if not full(s) then doing = "Pushing" return end
        if not on.rebirth then doing = "Full, ready to rebirth" return end
        local need = outside(Rebirths.levelFor, s.rebirth) or 0
        if s.level < need then doing = "Needs level " .. need return end
        if os.clock() > rebirthRest then doRebirth(s) end
    end)
    goBusy = false
end)
-- The pushing itself. When the bar is full the same key rebirths, so then it must not be pressed.
UI:track(RunService.Heartbeat:Connect(function()
    if not on.train or not canTrain or os.clock() < stepsAt or not atBarbell() then return end
    stepsAt = os.clock() + 1 / 3
    if full(strengthNow()) then return end
    local info = outside(Training.autoInfo)
    if type(info) == "table" and info.mode == "push" and not info.running then press("training_push") end
end))

local samples, lastRebirth = {}, nil
UI:loop(1, function()
    local s = strengthNow()
    if s.cap <= 0 then return end
    local value = s.strength + s.part
    if s.rebirth ~= lastRebirth or (samples[1] and value < samples[#samples].v) then samples, lastRebirth = {}, s.rebirth end
    table.insert(samples, { t = os.clock(), v = value })
    while samples[1].t < os.clock() - 60 do table.remove(samples, 1) end
    local span = os.clock() - samples[1].t
    local rate = span > 5 and (value - samples[1].v) / span * 60 or 0
    trainInfo.setMany({
        doing = not on.train and "Off" or doing,
        strength = s.last and short(s.strength) or short(s.strength) .. " of " .. short(s.cap),
        rate = rate > 0 and "+" .. (rate < 10 and ("%.1f"):format(rate) or short(rate)) or "-",
        left = s.last and "-" or full(s) and "Full" or rate > 0 and clock((s.cap - value) / rate * 60) or "-",
    })
    bar.set(math.clamp(value / s.cap * 100, 0, 100), full(s) and "Full" or short(s.strength) .. " of " .. short(s.cap))
    local need = outside(Rebirths.levelFor, s.rebirth)
    nextUp.setMany({ now = tostring(s.rebirth), level = s.last and "Highest rebirth" or need and ("%d, you have %d"):format(need, s.level) or "-" })
end)
UI:onUnload(function() if doing == "Walking to a barbell" then stopWalking() end end)

-- === WHO IS AN ENEMY ===
local function shielded(...) -- just spawned, can't be hurt yet
    for _, obj in ipairs({ ... }) do
        local v = obj:GetAttribute("SpawnShield")
        if v == true or type(v) == "number" and (v > 1e9 and v > workspace:GetServerTimeNow() or v > 0 and v <= 1e9) then return true end
    end
    return false
end
local function side(who) return who:GetAttribute("PvpSide") or who:GetAttribute("PvpTeam") end
local function isFoe(plr)
    if plr == LocalPlayer then return false end
    if mine("Sparring") == true then
        return plr:GetAttribute("Sparring") == true and plr:GetAttribute("SparProtected") ~= true
            and (mine("SparRing") == nil or plr:GetAttribute("SparRing") == mine("SparRing"))
    end
    local my, their = side(LocalPlayer), side(plr)
    return my ~= nil and my ~= "" and their ~= nil and their ~= "" and my ~= their
end
local function rootOf(model)
    local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
    return root and root:IsA("BasePart") and root or nil
end
local plan = {} -- helpers of Auto Archer; one table, because a script may only have 200 locals
function plan.weakSpot(model) -- Gaea (round 100) opens her heart now and then
    if (tonumber(model:GetAttribute("GaeaHeart")) or 0) <= 0 then return nil end
    local torso = model:FindFirstChild("Torso")
    local core = torso and torso:FindFirstChild("Core") or model:FindFirstChild("Core", true)
    return core and core:IsA("BasePart") and core or nil
end
local function addModel(list, model, kind)
    local root = model:IsA("Model") and model:IsDescendantOf(workspace) and rootOf(model)
    local hp = tonumber(model:GetAttribute("Health")) or 1
    if not root or hp <= 0 or model:GetAttribute("AIState") == "Dead" then return end
    table.insert(list, { model = model, root = root, aim = plan.weakSpot(model) or root, hp = hp, max = tonumber(model:GetAttribute("MaxHealth")) or hp, kind = kind, owner = model,
        name = model:GetAttribute("DisplayName") or model.Name, class = model:GetAttribute("PvpKit") or model:GetAttribute("Kit") })
end
local function findFoes()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = isFoe(plr) and plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root and hum and hum.Health > 0 and char:GetAttribute("Downed") ~= true then
            table.insert(list, { model = char, root = root, aim = root, hp = hum.Health, max = hum.MaxHealth, kind = "player", owner = plr, name = plr.DisplayName,
                class = plr:GetAttribute("PvpKit") or plr:GetAttribute("Kit") })
        end
    end
    local my = side(LocalPlayer)
    if my then
        for _, bot in ipairs(CollectionService:GetTagged("Bot")) do
            if side(bot) and side(bot) ~= my then addModel(list, bot, "player") end
        end
    end
    if mine("TrainRoom") == true then
        for _, dummy in ipairs(CollectionService:GetTagged("TrainingRoomDummy")) do addModel(list, dummy, "beast") end
    end
    for _, beast in ipairs(CollectionService:GetTagged("Enemy")) do addModel(list, beast, "beast") end
    return list
end

-- === COMBAT ===
local archer = tabFight:addGroup("Auto Archer", true)
local archerInfo = archer:addStatGrid({ { id = "doing", label = "Doing", value = "Off" }, { id = "boon", label = "Last boon", value = "-" } }, 2)
local keepAway, legs = 30, nil
toggle(archer, "Auto Archer", "Fights for you with a bow: keeps its distance, aims, shoots, dodges and uses your blessing. Walk yourself and it lets you.", "archer")
archer:addSlider("Keep Distance", "How far it tries to stay from its target.", 15, 60, keepAway, function(v) keepAway = v end, { suffix = " studs", flag = "keepAway" })
toggle(archer, "Circle Around Swarms", "With five or more beasts near you it runs wide circles through the arena, so they end up behind you instead of around you.", "swarm", true)
toggle(archer, "Boss Tactics", "Against bosses it shoots fast instead of drawing the bow when your boons work per hit, and stands 38 studs away when you have Orion's Reach.", "bossy", true)
toggle(archer, "Leave Danger Zones", "Walks out of the marked spots on the ground before they go off, arrow storms and the burning edge too. Dashes when walking is too slow, and breaks free from vines.", "zones", true)
toggle(archer, "Do Wave Tasks", "Stays in the emperor's eye, pushes the chariot, grabs coin purses, and shoots thieves, rivals and marked enemies first.", "quests", true)
toggle(archer, "Charged Shots", "Draws the bow fully when the target is far or two stand in a line. Quick shots up close.", "charge", true)
toggle(archer, "Pick Boons", "Takes the best boon for a bow when the cards come up. You have 2 seconds to choose yourself.", "boons", true)
toggle(archer, "Against Players Too", "Off: it waits in PvP. The game looks for players who are not really playing there, and others can report you.", "archerPvp")
local runs = tabFight:addGroup("Keep Playing", true)
local runInfo = runs:addStatGrid({ { id = "doing", label = "Doing", value = "Off" }, { id = "runs", label = "Runs ended", value = "0" }, { id = "best", label = "Best round", value = "-" }, { id = "last", label = "Last run", value = "-" } }, 2)
local playAgain
local againToggle = toggle(runs, "Keep Playing", "Starts a solo survival run from the lobby, fights with Auto Archer, and starts a new one when it ends. Stays on after a trip and the next time you join, until you turn it off.", "again", false, function(v) if playAgain then playAgain(v) end end)
runs:addSlider("Stop After Runs", "0 never stops. It finishes the run it is in, then turns Keep Playing off.", 0, 20, 0, nil, { flag = "stopRuns", typeMax = 500 })
runs:addSlider("Stop After Hours", "The same by time, counted from when you turned Keep Playing on.", 0, 24, 0, nil, { step = 0.5, suffix = " h", flag = "stopHours" })
runs:addLabel("Never buys a revive. Leave your party first. Starts 10 seconds after you arrive, so you have time to turn it off.")
local pastRuns = tabFight:addGroup("Run History", false):addLabel("No runs yet. Solo survival runs show up here when they end.")
local CLASS = { Gladiator = "Gladiator", Lancer = "Lancer", Archer = "Archer", Berserker = "Berserker", Arcanist = "Arcanist" }
local targetGroup = tabFight:addGroup("Target", true)
local targetInfo = targetGroup:addStatGrid({
    { id = "name", label = "Target", value = "-" },
    { id = "class", label = "Class", value = "-" },
    { id = "health", label = "Health", value = "-" },
    { id = "far", label = "Distance", value = "-" },
}, 2)
local pickBy, aimRange, aimSpeed, spellRange, guardExtra, dodgeAll = "Closest", 25, 12, 12, 0.2, false
targetGroup:addDropdown("Go For", "It stays on one enemy until they are gone or out of range.", { "Closest", "Lowest health", "In front of you" }, 1,
    function(v) pickBy = v end, "pickBy")
targetGroup:addSlider("Look for Enemies Within", "Bows and staffs always look further, as far as they shoot.", 10, 80, aimRange, function(v) aimRange = v end, { suffix = " studs", flag = "aimRange" })
toggle(targetGroup, "Players Only", "Ignores beasts and training dummies.", "playersOnly")

local offence = tabFight:addGroup("Attack", true)
toggle(offence, "Auto Attack", "Hits when an enemy is in reach of your weapon and in front of you. You still move yourself.", "attack")
toggle(offence, "Aim Lock", "Turns your camera and body to your target. Leads the shot with a bow.", "aim")
offence:addSlider("Aim Speed", "Lower turns more slowly.", 2, 40, aimSpeed, function(v) aimSpeed = v end, { flag = "aimSpeed" })
toggle(offence, "Auto Blessing", "Uses your blessing when it is ready and your target is close.", "spell")
offence:addSlider("Blessing Within", nil, 4, 60, spellRange, function(v) spellRange = v end, { suffix = " studs", flag = "spellRange" })

local defence = tabFight:addGroup("Defend", true)
toggle(defence, "Auto Block", "Raises your guard when a hit is coming at you, then lowers it. Your class needs to be able to block or deflect.", "block")
defence:addSlider("Keep It Up For", "After the hit should have landed. Raise this if your ping is high.", 0.05, 0.6, guardExtra, function(v) guardExtra = v end,
    { step = 0.05, suffix = " s", flag = "guardExtra" })
toggle(defence, "Auto Dodge", "Dashes to the side just before a hit lands.", "dodge")
defence:addDropdown("Dodge", nil, { "Only heavy hits", "Every hit" }, 1, function(v) dodgeAll = v == "Every hit" end, "dodgeWhat")
defence:addLabel("Blocks and dodges use your normal cooldowns. The game keeps count of perfect parries, so someone who blocks everything stands out.")

local fight = { foes = {}, target = nil, ready = false, kit = nil, reach = 8, arc = 60, ranged = false, shot = 170 }
local function archerOn() return on.archer and fight.kit == "Archer" and (on.archerPvp or side(LocalPlayer) == nil and mine("Sparring") ~= true) end
local function want(flag) return on[flag] or archerOn() end
local function readKit()
    local kit = outside(Combat.kit)
    fight.kit = kit
    local def = Kits.byId and Kits.byId[kit]
    if not def then return end
    fight.ranged = def.ranged == true
    if fight.ranged then
        local shot = outside(Kits.getMove, def.quickShot)
        fight.reach, fight.arc, fight.shot = shot and shot.range or 95, 10, shot and shot.speed or 170
        return
    end
    local reach, arc = math.huge, 360
    for _, move in ipairs(outside(Kits.comboOf, kit) or {}) do
        reach = math.min(reach, move.pitRange or move.range or move.radius or 8) -- the shortest hit of the combo, so all of them land
        if move.shape ~= "circle" then arc = math.min(arc, move.arc or 60) end
    end
    fight.reach, fight.arc = reach < math.huge and reach or 8, arc
end
local function canBlock()
    local def = Kits.byId and Kits.byId[fight.kit]
    return def and def.block and true or outside(NewInput.deflects, fight.kit) == true
end
local function angleTo(root, spot) -- from where your body faces
    local to, look = flat(spot - root.Position), flat(root.CFrame.LookVector)
    if to.Magnitude < 0.5 or look.Magnitude < 0.01 then return 0 end
    return math.deg(math.acos(math.clamp(to.Unit:Dot(look.Unit), -1, 1)))
end
local function gap(root, foe) return flat(foe.root.Position - root.Position).Magnitude - math.min(foe.root.Size.X, foe.root.Size.Z) / 2 end
local solidOnly -- walls and props, not characters
local function wallRay(from, way)
    return workspace:Raycast(from, way, solidOnly)
end
function plan.gaeaGround() -- the ledges and pillars that rise in Gaea's fight
    local things = workspace:FindFirstChild("ChallengeObjects")
    return things and things:FindFirstChild("AscGaeaTerrain")
end
local function clearView(from, foe)
    local skip = RaycastParams.new()
    skip.FilterType = Enum.RaycastFilterType.Exclude
    skip.RespectCanCollide = true
    local hide = { LocalPlayer.Character }
    for _, other in ipairs(fight.foes) do table.insert(hide, other.model) end
    local ground = plan.gaeaGround()
    table.insert(hide, ground and ground:FindFirstChild("Shell")) -- the shell around Gaea herself
    skip.FilterDescendantsInstances = hide
    return workspace:Raycast(from, foe.aim.Position - from, skip) == nil
end
function plan.taskNow() -- the task of this wave, by the game's own name for it
    local gs = on.quests and ReplicatedStorage:FindFirstChild("GameState")
    local phase = gs and gs:GetAttribute("RoundPhase")
    if phase ~= "Combat" and phase ~= "Overtime" then return nil end
    return gs:GetAttribute("Challenge"), gs
end
function plan.taskFoe(foe, task) -- enemies the task is about
    local model = foe.model
    if not task or foe.kind == "player" then return false end
    return model:GetAttribute("ObjectiveBoss") == true or task == "Treasure" and model:GetAttribute("Thief") and true
        or task == "Rivals" and tonumber(model:GetAttribute("RivalOf")) == LocalPlayer.UserId
        or task == "Hunt" and model:GetAttribute("Champion") == true
end
function plan.taskSpot(root) -- where the task wants you, how close is close enough, and what to call it
    local task, gs = plan.taskNow()
    if task == "Eye" or task == "Chariot" then
        local at = gs:GetAttribute("ObjectivePos")
        if typeof(at) ~= "Vector3" or at.Magnitude < 0.1 then return nil end
        return at, 8, task == "Eye" and "Staying in the eye" or "Pushing the chariot" -- they count within 13 and 12 studs
    elseif task == "Treasure" then
        local best, bestFar
        for _, purse in ipairs(CollectionService:GetTagged("Purse")) do
            local at = purse:IsDescendantOf(workspace) and (purse:IsA("BasePart") and purse.Position or purse:IsA("Attachment") and purse.WorldPosition or purse:IsA("Model") and purse:GetPivot().Position)
            local far = at and flat(at - root.Position).Magnitude
            if far and (not best or far < bestFar) then best, bestFar = at, far end
        end
        if best then return best, 1, "Grabbing purses" end
    end
end
function plan.weakerSister() -- the one with more health left; changes when they are a tenth apart
    local a, b
    for _, foe in ipairs(fight.foes) do
        if foe.model:GetAttribute("CreatureId") == "gaea_daughter" then
            if not a then a = foe else b = b or foe end
        end
    end
    if not b then return nil end
    local apart = a.hp / a.max - b.hp / b.max
    if math.abs(apart) < 0.1 and fight.target and (fight.target.model == a.model or fight.target.model == b.model) then return fight.target end
    return apart >= 0 and a or b
end
local function chooseTarget(root)
    local range = fight.ranged and fight.reach or aimRange
    local beastsOnly = archerOn() and not on.archerPvp
    local best, bestScore
    local task = beastsOnly and plan.taskNow()
    local sisters = on.bossy and beastsOnly and plan.weakerSister() -- wear Gaea's two daughters down together, they heal each other
    for _, foe in ipairs(fight.foes) do
        local far = gap(root, foe)
        local keep = fight.target and foe.model == fight.target.model
        if far <= range * (keep and 1.3 or 1) and math.abs(foe.root.Position.Y - root.Position.Y) < (fight.ranged and 60 or 12)
            and not (on.playersOnly and foe.kind ~= "player") and not (beastsOnly and foe.kind == "player") and not shielded(foe.owner, foe.model) and clearView(root.Position, foe) then
            local score = pickBy == "Lowest health" and foe.hp or pickBy == "In front of you" and angleTo(root, foe.root.Position) or far
            if sisters and foe.model == sisters.model then score = -math.huge
            elseif plan.taskFoe(foe, task) then score = keep and -1e9 or -1e8 + far
            elseif keep and not sisters then score = -1e7 end
            if not best or score < bestScore then best, bestScore = foe, score end
        end
    end
    return best
end

-- Hits on their way to you. Server clock, because MoveAt and WindupEnd are too.
local newRows = {}
for _, from in ipairs({ NewMoves.MOVES or {}, NewMoves.COMBO4 and NewMoves.COMBO4.MOVES or {} }) do
    for _, row in ipairs(from) do newRows[row.id] = row end
end
local moveCache = {}
local function moveInfo(id)
    if type(id) ~= "string" or id == "" then return nil end
    if moveCache[id] == nil then
        local row = newRows[id]
        local base = outside(Kits.getMove, id) or row and outside(Kits.getMove, row.from) or nil
        local function get(key) if row and row[key] ~= nil then return row[key] end return base and base[key] end
        local live = row and row.v2 or NewMoves.LIVE and NewMoves.LIVE[id] or {}
        local delay = get("hitDelay")
        moveCache[id] = delay and (get("damageMult") or 1) > 0 and {
            delay = delay, duration = get("duration") or delay, reach = math.max(get("range") or 0, get("radius") or 0),
            arc = get("shape") == "circle" and 360 or get("arc") or 60, speed = get("shape") == "projectile" and (get("speed") or 170) or nil,
            heavy = live.heavy == true or (get("damageMult") or 1) >= 1.25,
        } or false
    end
    return moveCache[id] or nil
end
local windups = setmetatable({}, { __mode = "k" }) -- beast -> its current hit, and whether it was a long one
local function incoming(root) -- the next hit that will reach you: when, how heavy, from where
    local now, best = workspace:GetServerTimeNow(), nil
    local function add(at, heavy, foe, late)
        if at + late > now and (not best or at < best.at) then best = { at = at, heavy = heavy, from = foe.root.Position, key = foe.model } end
    end
    for _, foe in ipairs(fight.foes) do
        local far = gap(root, foe)
        if foe.kind == "player" then
            local move = far < 100 and moveInfo(foe.model:GetAttribute("Move"))
            local at = tonumber(foe.model:GetAttribute("MoveAt"))
            if move and at and now - at < 2.5 then
                local pace = math.clamp((tonumber(foe.model:GetAttribute("MoveDuration")) or move.duration) / move.duration, 0.5, 2)
                local turned = angleTo(foe.root, root.Position)
                if move.speed then
                    if far <= move.reach and turned <= 12 then add(at + move.delay * pace + far / move.speed, move.heavy, foe, guardExtra) end
                elseif far <= move.reach + 4 and turned <= move.arc / 2 + 30 then
                    add(at + move.delay * pace, move.heavy, foe, guardExtra)
                end
            end
        elseif foe.model:GetAttribute("AIState") == "Windup" and far <= 16 then
            local at = tonumber(foe.model:GetAttribute("WindupEnd"))
            if at and at > 0 then
                local seen = windups[foe.model]
                if not seen or seen.at ~= at then -- slams and charges take the longest to start (measured: 0.9 to 1.2 s, a bite 0.4 to 0.8)
                    seen = { at = at, heavy = at - now > 0.85 or foe.model:GetAttribute("Special") == true or foe.model:GetAttribute("Champion") == true }
                    windups[foe.model] = seen
                end
                add(at, seen.heavy, foe, guardExtra)
            end
        end
    end
    return best, now
end

local guarding = false
local function guard(up)
    if guarding == up then return end
    guarding = up
    if not up and UserInputService:IsKeyDown(Enum.KeyCode.F) then return end -- you are holding it yourself
    outside(Input.pressBound, "combat_block_key", up)
end
-- The dash goes where you are walking, so for a moment the hub steers to the side
local dodging, dodgedAt = nil, -math.huge
local STEER = "GloryBoundSteer"
local function endDodge()
    if not dodging then return end
    dodging = nil
    pcall(function() RunService:UnbindFromRenderStep(STEER) end)
end
local function startDodge(root, hit, way)
    local away = flat(root.Position - hit.from)
    if away.Magnitude < 0.1 then away = -flat(root.CFrame.LookVector) end
    away = away.Unit
    local sideways = Vector3.new(-away.Z, 0, away.X)
    local skip = RaycastParams.new()
    skip.FilterDescendantsInstances, skip.RespectCanCollide = { LocalPlayer.Character }, true
    if workspace:Raycast(root.Position, sideways * 14, skip) then sideways = -sideways end
    if workspace:Raycast(root.Position, sideways * 14, skip) then sideways = away end
    sideways = way or sideways
    dodging, dodgedAt = { dir = sideways, frames = 0 }, os.clock()
    RunService:BindToRenderStep(STEER, Enum.RenderPriority.Input.Value + 1, function()
        local _, hum = body()
        if not hum or not dodging then return end
        hum:Move(dodging.dir, false)
        dodging.frames += 1
    end)
end

local function aimSpot(foe, root, shot) -- where the target will be when the arrow gets there
    if not fight.ranged then return foe.root.Position end
    local spot = foe.aim.Position
    local ping = 0
    pcall(function() ping = math.clamp(LocalPlayer:GetNetworkPing(), 0, 0.3) end)
    return spot + flat(foe.root.AssemblyLinearVelocity) * ((spot - root.Position).Magnitude / (shot or fight.shot) + 0.08 + ping)
end
local function onTarget(spot, foe) -- arrows go where the middle of the screen points
    local cam = workspace.CurrentCamera
    if not cam then return false end
    local to = spot - cam.CFrame.Position
    if to.Magnitude < 1 then return true end
    local off = math.deg(math.acos(math.clamp(to.Unit:Dot(cam.CFrame.LookVector), -1, 1)))
    local size = foe and foe.root.Size
    local wide = size and math.clamp(math.min(size.X, size.Y, size.Z) * 0.65, 1.8, 5) or 1.8 -- a boss is easier to hit than a wolf
    return off <= math.clamp(math.deg(math.atan(wide / to.Magnitude)), 1.2, 10)
end
local function inLine(root, foe) -- another enemy right behind or in front of this one
    local way = flat(foe.root.Position - root.Position)
    if way.Magnitude < 1 then return false end
    for _, other in ipairs(fight.foes) do
        local to = flat(other.root.Position - root.Position)
        if other.model ~= foe.model and to.Magnitude < 90 and to:Dot(way.Unit) > 0 and (to - way.Unit * to:Dot(way.Unit)).Magnitude < 2.5 then return true end
    end
    return false
end
local function anyoneThere(root, skip) -- a full draw is worth more on whoever is in front of it than waiting for the target
    for _, other in ipairs(fight.foes) do
        if other.model ~= skip.model and other.kind == skip.kind and other.root.Parent and not shielded(other.owner, other.model)
            and gap(root, other) <= fight.reach and onTarget(aimSpot(other, root, 210), other) and clearView(root.Position, other) then return true end
    end
    return false
end
local drawAt, fullAt
local function draw() -- hold the bow
    if drawAt or type(Combat.whirlHold) ~= "function" then return end
    drawAt, fullAt = os.clock(), nil
    outside(Combat.whirlHold, true)
end
local function loose()
    if not drawAt then return end
    drawAt = nil
    outside(Combat.whirlHold, false)
end
local function nearest(root)
    local best, bestFar
    for _, foe in ipairs(fight.foes) do
        local far = gap(root, foe)
        if not best or far < bestFar then best, bestFar = foe, far end
    end
    return best, bestFar or math.huge
end
local function hasBoon(...) -- the game keeps yours as "keen_edge:2,vulcans_brand:1"
    local mineNow = "," .. tostring(mine("Boons") or "")
    for _, id in ipairs({ ... }) do
        if mineNow:find("," .. id .. ":", 1, true) then return true end
    end
    return false
end
local function bossFight(foe)
    local model = on.bossy and foe and foe.kind ~= "player" and foe.model
    return model and (model:GetAttribute("ObjectiveBoss") == true or model:GetAttribute("Category") == "Boss") or false
end
local function fastIsBetter(foe) -- burn, lightning and a quicker blessing count hits, not how hard they are
    return bossFight(foe) and hasBoon("vulcans_brand", "jupiters_thunder", "hecates_torch")
end
local function blessingRange()
    if not archerOn() then return spellRange end
    local def = outside(Abilities.get, mine("AbilityEquipped"))
    local p = type(def) == "table" and type(def.p) == "table" and def.p or {}
    return math.max(6, (tonumber(p.range) or tonumber(p.radius) or spellRange) * 0.85)
end

UI:loop(0.05, function()
    if not (on.attack or on.aim or on.spell or on.block or on.dodge or on.archer) then
        fight.foes, fight.target = {}, nil
        return
    end
    safe("Finding enemies", function()
        local _, _, root = body()
        fight.ready = canFight and root ~= nil and outside(Combat.isActive) == true
        if not fight.ready then fight.foes, fight.target = {}, nil return end
        readKit()
        fight.foes = findFoes()
        fight.target = chooseTarget(root)
    end)
end)
UI:track(RunService.Heartbeat:Connect(function()
    if not fight.ready then
        guard(false)
        endDodge()
        loose()
        return
    end
    safe("Combat", function()
        local _, hum, root = body()
        if not root then guard(false) endDodge() loose() return end
        if drawAt and not archerOn() then loose() end
        if dodging then
            if dodging.frames >= 2 and hum.MoveDirection:Dot(dodging.dir) > 0.7 then
                outside(Combat.dash)
                endDodge()
            elseif os.clock() - dodgedAt > 0.2 then
                endDodge()
            end
        end
        local hit, now
        if on.block or want("dodge") then hit, now = incoming(root) end
        local left = hit and hit.at - now
        local wait = outside(Combat.getCooldowns) or {}
        local dodge = hit and want("dodge") and (hit.heavy or dodgeAll or archerOn()) and (wait.dashCharges or 0) > 0
        if dodge and not dodging and left > 0 and left <= 0.22 and os.clock() - dodgedAt > 0.6 then startDodge(root, hit, archerOn() and legs or nil) end
        if drawAt and left and left < 0.25 then loose() end -- better a weak shot than none
        guard(hit ~= nil and on.block and not dodge and left <= 0.4 and canBlock())
        local foe = fight.target
        if not foe or not foe.root.Parent or guarding or dodging then
            if drawAt and os.clock() - drawAt > 3 then loose() end
            return
        end
        local far = gap(root, foe)
        if want("spell") and far <= blessingRange() and (tonumber(mine("AbilityReadyAt")) or 0) <= workspace:GetServerTimeNow()
            and os.clock() - (fight.castAt or 0) > 0.6 and outside(Blessing.canCastNow) == true then
            fight.castAt = os.clock()
            press("ability_cast")
        end
        if fight.ranged then
            if not want("attack") then return end
            if drawAt then
                local held = os.clock() - drawAt
                local ready = (outside(Combat.chargeFraction) or 0) >= 0.999
                if ready and not fullAt then fullAt = os.clock() end
                if ready and onTarget(aimSpot(foe, root, 210), foe) and clearView(root.Position, foe) or held > 4
                    or fullAt and archerOn() and os.clock() - fullAt > 0.15 and anyoneThere(root, foe) then loose() end
                return
            end
            if (wait.attack or 0) > 0 or os.clock() - (fight.hitAt or 0) < 0.08 then return end
            local _, close = nearest(root)
            if archerOn() and on.charge and not fastIsBetter(foe) and close > 10 and (far > 20 or inLine(root, foe)) then
                fight.hitAt = os.clock()
                return draw()
            end
            if far <= fight.reach and onTarget(aimSpot(foe, root), foe) then
                fight.hitAt = os.clock()
                outside(Combat.attack)
            end
            return
        end
        if on.attack and (wait.attack or 0) <= 0 and far <= fight.reach + 0.5
            and angleTo(root, foe.root.Position) <= math.max(fight.arc / 2, 8) and os.clock() - (fight.hitAt or 0) > 0.08 then
            fight.hitAt = os.clock()
            outside(Combat.attack)
        end
    end)
end))
local AIM = "GloryBoundAim"
RunService:BindToRenderStep(AIM, Enum.RenderPriority.Camera.Value + 2, function(dt)
    local foe = want("aim") and fight.ready and not dodging and fight.target
    local _, hum, root = body()
    local cam = workspace.CurrentCamera
    if not (foe and root and foe.root.Parent and cam and cam.CameraType == Enum.CameraType.Custom) then return end
    local goal = aimSpot(foe, root, drawAt and 210 or nil)
    local pace = archerOn() and math.max(aimSpeed, foe.kind == "player" and 14 or 30) or aimSpeed -- slower than this trails behind a running beast
    local look = cam.CFrame.LookVector
    local want = fight.ranged and goal - cam.CFrame.Position or goal - root.Position
    if flat(want).Magnitude < 1 then return end
    if not fight.ranged then want = flat(want).Unit * flat(look).Magnitude + Vector3.yAxis * look.Y end -- keep how far you look up or down
    local turned = CFrame.lookAt(Vector3.zero, look):Lerp(CFrame.lookAt(Vector3.zero, want), 1 - math.exp(-pace * dt)).LookVector
    local focus = cam.Focus.Position
    local back = (cam.CFrame.Position - focus).Magnitude
    if back < 0.6 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + turned)
    else
        cam.CFrame = CFrame.lookAt(focus - turned * back, focus)
    end
    if hum.AutoRotate and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then -- with the camera lock your body turns by itself
        local to = flat(goal - root.Position)
        if to.Magnitude > 1 then
            root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + to), 1 - math.exp(-pace * dt))
        end
    end
end)
UI:onUnload(function()
    pcall(function() RunService:UnbindFromRenderStep(AIM) end)
    endDodge()
    guard(false)
    loose()
end)

-- Auto Archer: where to walk. Looks at 16 ways about ten times a second and takes the one that keeps enemies away,
-- the target at the wanted distance and in sight, and walls out of the way.
local WALK = "GloryBoundWalk"
local lastWay, turnSide, stuck, route, routeAt = nil, 1, { at = 0, spot = nil, avoid = nil, till = 0 }, nil, -math.huge
local function findRoute(from, to) -- only when something is between you and every enemy
    if os.clock() - routeAt < 1 then return end
    routeAt = os.clock()
    task.spawn(function()
        local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
        local ok = pcall(function() path:ComputeAsync(from, to) end)
        route = nil
        if not ok or path.Status ~= Enum.PathStatus.Success then return end
        for _, point in ipairs(path:GetWaypoints()) do
            if flat(point.Position - from).Magnitude > 5 then route = point.Position break end
        end
    end)
end
local function wayRound(root) -- which way to circle, and how much that counts: 0 with four beasts, all of it with ten
    local n = 0
    for _, other in ipairs(fight.foes) do
        if other.kind ~= "player" and gap(root, other) < 50 then n += 1 end
    end
    local arena = workspace:FindFirstChild("Arena")
    local middle = arena and arena:FindFirstChild("FloorCenter")
    local out = middle and flat(root.Position - middle.Position)
    if not on.swarm or n < 5 or not out or out.Magnitude < 1 then return end
    local along = Vector3.new(-out.Z, 0, out.X).Unit
    if lastWay and lastWay:Dot(along) < 0 then along = -along end -- keep going the way you run already
    return (along + out.Unit * math.clamp((45 - out.Magnitude) / 25, -1, 1)).Unit, math.min((n - 4) / 6, 1) * 10
end
function plan.dangerZones() -- the marks bosses put on the ground: a circle, or a strip that starts at the mark
    local list, now = {}, workspace:GetServerTimeNow()
    if not on.zones then return list end
    for _, mark in ipairs(CollectionService:GetTagged("BossMark")) do
        local kind = mark:GetAttribute("Kind")
        local at = tonumber(mark:GetAttribute("ImpactAt"))
        local stays = kind == "puddle"
        if mark:IsA("BasePart") and mark:IsDescendantOf(workspace) and kind ~= "dust" and mark:GetAttribute("Dry") ~= true
            and (stays or mark:GetAttribute("Struck") == nil and at and at > now - 0.3) then
            local dir, long = mark:GetAttribute("Dir"), tonumber(mark:GetAttribute("Length"))
            local strip = long and typeof(dir) == "Vector3" and flat(dir).Magnitude > 0.01
            table.insert(list, {
                from = mark.Position, dir = strip and flat(dir).Unit, long = long,
                wide = strip and (tonumber(mark:GetAttribute("Width")) or 5) / 2 or tonumber(mark:GetAttribute("Radius")) or 6,
                left = stays and 0 or math.max(0, at - now),
            })
        end
    end
    for _, mark in ipairs(CollectionService:GetTagged("VolleyMark")) do -- the rings of an arrow storm
        local at = tonumber(mark:GetAttribute("ImpactAt"))
        local spot = mark:IsDescendantOf(workspace) and (mark:IsA("BasePart") and mark.Position or mark:IsA("Attachment") and mark.WorldPosition or mark:IsA("Model") and mark:GetPivot().Position)
        if at and at < 1e8 then at = now + at - workspace.DistributedGameTime end
        if at and spot and at > now - 0.3 then table.insert(list, { from = spot, wide = tonumber(mark:GetAttribute("Radius")) or 9, left = math.max(0, at - now) }) end
    end
    local things = workspace:FindFirstChild("ChallengeObjects")
    local edge = things and things:FindFirstChild("AscRing") -- the edge of the arena burns in the late rounds
    local starts, stops = edge and tonumber(edge:GetAttribute("StartAt")), edge and tonumber(edge:GetAttribute("EndAt"))
    if starts and stops and edge:IsA("BasePart") and now >= starts and now < stops then
        local band = tonumber(edge:GetAttribute("Band")) or 0
        local a, b = (tonumber(edge:GetAttribute("A")) or 95) - band - 3, (tonumber(edge:GetAttribute("B")) or 70) - band - 3
        if band > 0 and a > 10 and b > 10 then
            table.insert(list, { from = edge.Position, a = a, b = b, left = math.max(0, (tonumber(edge:GetAttribute("ImpactAt")) or starts) - now) })
        end
    end
    return list
end
function plan.depthIn(zone, spot) -- how many studs you are inside it, with some room for your body; 0 is safe
    local to = spot - zone.from
    if math.abs(to.Y) > 14 then return 0 end
    to = flat(to)
    if zone.a then return math.max(0, math.sqrt((to.X / zone.a) ^ 2 + (to.Z / zone.b) ^ 2) - 1) * math.min(zone.a, zone.b) end
    if not zone.dir then return math.max(0, zone.wide + 2.5 - to.Magnitude) end
    local along = to:Dot(zone.dir)
    return math.max(0, math.min(along + 2.5, zone.long + 2.5 - along, zone.wide + 2.5 - (to - zone.dir * along).Magnitude))
end
function plan.deepest(zones, spot)
    local worst, left = 0, math.huge
    for _, zone in ipairs(zones) do
        local deep = plan.depthIn(zone, spot)
        if deep > 0 then worst, left = math.max(worst, deep), math.min(left, zone.left) end
    end
    return worst, left
end
local HOP = Vector3.new(0, 3.2, 0) -- what you can jump onto
local vineAt = -math.huge
function plan.breakVines(root) -- the game's own "break free" prompt on you, held as long as it asks
    if not on.zones or os.clock() - vineAt < 0.3 or LocalPlayer.Character:GetAttribute("Vined") == nil then return end
    local prompt = root:FindFirstChild("BreakVine")
    if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then return end
    vineAt = math.huge
    task.spawn(function()
        pcall(function()
            prompt:InputHoldBegin()
            task.wait(prompt.HoldDuration + 0.1)
            prompt:InputHoldEnd()
        end)
        vineAt = os.clock()
    end)
end
local function chooseWay(root)
    local hide = { LocalPlayer.Character }
    for _, name in ipairs({ "ActiveEnemies", "FX" }) do table.insert(hide, workspace:FindFirstChild(name)) end
    for _, other in ipairs(fight.foes) do table.insert(hide, other.model) end
    solidOnly = RaycastParams.new()
    solidOnly.FilterType, solidOnly.RespectCanCollide, solidOnly.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, true, hide
    local here = root.Position
    local foe = fight.target or nearest(root)
    local zones = plan.dangerZones()
    local taskAt, room
    taskAt, room, fight.task = plan.taskSpot(root)
    local toTask = taskAt and flat(taskAt - here)
    local outsideTask = taskAt and toTask.Magnitude > room
    local eager = 1 -- how much the task counts: little when you are nearly dead
    if taskAt then
        local _, hum = body()
        if hum.Health < hum.MaxHealth * 0.3 then eager = 0.25 end
    end
    if not foe and not taskAt and plan.deepest(zones, here) == 0 then -- between rounds: back to the middle
        local arena = workspace:FindFirstChild("Arena")
        local middle = arena and arena:FindFirstChild("FloorCenter")
        local to = middle and flat(middle.Position - here)
        return to and to.Magnitude > 20 and not wallRay(here, to.Unit * 6) and to.Unit or nil
    end
    if stuck.spot and os.clock() - stuck.at > 0.7 then
        if lastWay and flat(here - stuck.spot).Magnitude < 1.5 then
            stuck.avoid, stuck.till, turnSide = lastWay, os.clock() + 1.2, -turnSide
        end
        stuck.at, stuck.spot = os.clock(), here
    elseif not stuck.spot then
        stuck.at, stuck.spot = os.clock(), here
    end
    local goal = foe and foe.root.Position or here
    local toFoe = flat(goal - here)
    local around = toFoe.Magnitude > 0.1 and Vector3.new(-toFoe.Z, 0, toFoe.X).Unit * turnSide or Vector3.xAxis
    local climb = plan.gaeaGround() ~= nil
    local seen
    if climb and foe then seen = clearView(here, foe) else seen = wallRay(here, goal - here) == nil end
    local taskSeen = not outsideTask or wallRay(here, toTask) == nil
    if outsideTask and not taskSeen then findRoute(here, taskAt) elseif seen or outsideTask then route = nil else findRoute(here, goal) end
    local round, much = wayRound(root)
    local wish = keepAway
    if bossFight(foe) and hasBoon("orions_reach") and blessingRange() >= 38 then wish = math.max(wish, 38) end -- its full 30% starts at 36 studs
    local best, bestScore
    for i = 0, 15 do
        local angle = i * math.pi / 8
        local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
        local open = not wallRay(here, way * 5)
        if not open and climb then open = not wallRay(here + HOP, way * 5) end -- a ledge to jump onto
        if open and wallRay(here + (climb and HOP or Vector3.zero) + way * 5, Vector3.yAxis * -(climb and 16 or 12)) then
            local spot, score = here + way * 8, 0
            local hit = wallRay(here, way * 16)
            if hit then score -= (16 - (hit.Position - here).Magnitude) * 0.6 end -- don't run into a corner
            for _, other in ipairs(fight.foes) do
                local far = flat(other.root.Position + flat(other.root.AssemblyLinearVelocity) * 0.4 - spot).Magnitude
                if far < 20 then score -= (20 - far) ^ 2 / 12 end
            end
            if round and not taskAt then score += way:Dot(round) * much end
            if foe then score -= math.abs(flat(goal - spot).Magnitude - wish) * (taskAt and 0.1 or 0.35) end
            if taskAt then
                score -= math.max(0, flat(taskAt - spot).Magnitude - room) * 1.5 * eager
                if outsideTask then
                    local to = not taskSeen and route and flat(route - here) or toTask
                    if to.Magnitude > 0.1 then score += way:Dot(to.Unit) * 12 * eager end
                end
            end
            for _, zone in ipairs(zones) do
                local deep = plan.depthIn(zone, spot)
                if deep > 0 then score -= (30 + deep * 3) * (zone.left > 2.5 and 0.4 or 1) end
                if zone.left < 0.6 and plan.depthIn(zone, here + way * 4) > 0 then score -= 10 end -- not through one that is about to go off
            end
            if outsideTask then -- the way there is already in the score
            elseif seen then score += way:Dot(around) * 1.5 elseif route then score += way:Dot(flat(route - here).Unit) * 14 end
            if wallRay(spot, goal - spot) then score -= 5 end
            if lastWay then score += way:Dot(lastWay) * 1.5 end
            if stuck.avoid and os.clock() < stuck.till then score -= math.max(0, way:Dot(stuck.avoid)) * 25 end
            if not best or score > bestScore then best, bestScore = way, score end
        end
    end
    return best
end
UI:loop(0.1, function()
    legs = nil
    if not on.archer then return end
    safe("Auto Archer", function()
        local _, _, root = body()
        fight.task = nil
        if not root or not fight.ready or not archerOn() then lastWay, stuck.spot = nil, nil return end
        legs = chooseWay(root)
        if not legs then stuck.spot = nil end
        lastWay = legs
        local _, close = nearest(root)
        local wait = outside(Combat.getCooldowns) or {}
        plan.breakVines(root)
        if legs and not dodging and (wait.dashCharges or 0) > 0 and os.clock() - dodgedAt > 0.6 then
            local _, hum = body()
            local deep, left = plan.deepest(plan.dangerZones(), root.Position)
            if deep > 0 and left > 0.05 and deep / math.max(hum.WalkSpeed, 1) > left - 0.15 and plan.deepest(plan.dangerZones(), root.Position + legs * 18) == 0 then
                startDodge(root, { from = root.Position - legs }, legs) -- too late to walk out
            end
        end
        if legs and close < 6 and not dodging and os.clock() - dodgedAt > 0.8 and (wait.dashCharges or 0) >= (wait.dashMaxCharges or 2) then
            startDodge(root, { from = root.Position - legs }, legs) -- someone got too close
        end
    end)
end)
RunService:BindToRenderStep(WALK, Enum.RenderPriority.Input.Value + 1, function()
    if not legs or dodging or steering() then return end
    local _, hum = body()
    if hum and hum.WalkSpeed > 0 then
        hum:Move(legs, false)
        if solidOnly then -- hop over low things
            local _, _, root = body()
            local low = root.Position - Vector3.new(0, 1.6, 0)
            if wallRay(low, legs * 3.5) and not wallRay(root.Position + HOP, legs * 5) then hum.Jump = true end
        end
    end
end)
UI:onUnload(function()
    legs = nil
    pcall(function() RunService:UnbindFromRenderStep(WALK) end)
end)
UI:loop(0.25, function()
    archerInfo.set("doing", not on.archer and "Off" or not fight.ready and "Waits for a fight" or fight.kit ~= "Archer" and "You are not an Archer"
        or not archerOn() and "Off against players" or steering() and "You are walking" or fight.task or drawAt and "Drawing the bow"
        or fight.target and "Fighting" or #fight.foes > 0 and "Looking for a clear shot" or "Waits for enemies")
end)

-- Boons, best first for a bow. Ones that only help allies or blocking come last.
local BOONS = { "jupiters_thunder", "twin_fates", "hercules_club", "orions_reach", "pantheons_favor", "mars_ascendant", "keen_edge", "neptunes_trident", "nemesis_verdict",
    "fury_of_mars", "dianas_hunt", "plutos_pardon", "charons_toll", "fortunas_wheel", "bloodthirst", "achilles_heel", "vulcans_brand", "minervas_aegis", "saturns_hourglass", "lupas_hunger",
    "sibyls_echo", "hecates_torch", "atlas_burden", "dianas_eye", "janus_gate", "mercurys_sandals", "apollos_light", "mercurys_feint", "windstep", "crowds_favor", "terminus_stand" }
local rank = {}
for i, id in ipairs(BOONS) do rank[id] = i end
local offer
local function boonEvent(event)
    if type(event) ~= "table" or event.userId ~= nil and tonumber(event.userId) ~= LocalPlayer.UserId then return end
    if event.type == "boonPicked" then offer = nil end
    if event.type ~= "boonOffer" then return end
    local cards, best = event.boons or event.choices or event.options or event.offer or event.ids, nil
    for _, card in ipairs(type(cards) == "table" and cards or {}) do
        local id = type(card) == "table" and card.id or card
        if type(id) == "string" and (not best or (rank[id] or 99) < (rank[best] or 99)) then best = id end
    end
    offer = best and { id = best, at = os.clock() } or nil
end
local boonLink = outside(State.onMatchEvent, nil, boonEvent)
UI:onUnload(function()
    offer = nil
    if boonLink then pcall(function() boonLink:Disconnect() end) end
end)
UI:loop(0.5, function()
    if not offer or os.clock() - offer.at < 2 then return end
    local pick = offer
    offer = nil
    if not (on.archer and on.boons and mine("Kit") == "Archer") or outside(BoonMenu.isOpen) ~= true then return end
    outside(State.fire, "BoonPick", pick.id)
    local def = Boons.byId and Boons.byId[pick.id]
    archerInfo.set("boon", def and def.name or pick.id)
    UI:log("Took the boon " .. (def and def.name or pick.id), "info")
end)

UI:loop(0.2, function()
    local foe = fight.target
    local _, _, root = body()
    if not (foe and root and foe.root.Parent) then
        targetInfo.setMany({ name = fight.ready and "Nobody near" or "-", class = "-", health = "-", far = "-" })
        return
    end
    targetInfo.setMany({ name = foe.name, class = CLASS[foe.class] or (foe.kind == "player" and "-" or "Beast"),
        health = ("%d of %d"):format(math.ceil(foe.hp), math.ceil(foe.max)), far = ("%d studs"):format(gap(root, foe)) })
end)

-- === SEE ENEMIES ===
local see = tabSee:addGroup("See Enemies", true)
local tags, holder = {}, nil
local RED, GOLD, BLUE = Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 200, 70), Color3.fromRGB(110, 175, 255)
local function dropTag(key)
    local t = tags[key]
    if not t then return end
    tags[key] = nil
    t.board:Destroy()
    t.glow:Destroy()
end
local function makeTag(key)
    if not holder then
        holder = Instance.new("Folder")
        holder.Name, holder.Parent = "GloryTags", UI.ScreenGui
    end
    local board = Instance.new("BillboardGui")
    board.Size, board.StudsOffset, board.AlwaysOnTop = UDim2.fromOffset(200, 48), Vector3.new(0, 3.4, 0), true
    local text = Instance.new("TextLabel")
    text.Size, text.BackgroundTransparency = UDim2.fromScale(1, 1), 1
    text.Font, text.TextSize, text.TextStrokeTransparency = Enum.Font.GothamBold, 13, 0.4
    text.Parent = board
    local glow = Instance.new("Highlight")
    glow.FillTransparency, glow.OutlineTransparency, glow.DepthMode = 0.75, 0, Enum.HighlightDepthMode.AlwaysOnTop
    board.Parent, glow.Parent = holder, holder
    tags[key] = { board = board, text = text, glow = glow }
    return tags[key]
end
local function wantTags() return on.esp or on.espBeasts end
toggle(see, "Enemy Players", "Name, class, health and distance through walls, in PvP and the sparring pit.", "esp")
toggle(see, "Beasts", "The same for the enemies in survival, raids and trials.", "espBeasts")
toggle(see, "Outline", "A glow around them. Gold carries the flag, blue is blocking.", "espOutline", true)
UI:loop(0.1, function()
    if not wantTags() then
        for key in pairs(tags) do dropTag(key) end
        return
    end
    safe("Enemy names", function()
        local cam, seen = workspace.CurrentCamera, {}
        for _, foe in ipairs(findFoes()) do
            if foe.kind == "player" and on.esp or foe.kind ~= "player" and on.espBeasts then
                seen[foe.model] = true
                local t = tags[foe.model] or makeTag(foe.model)
                local flag, blocks = foe.owner:GetAttribute("PvpCarrier") == true, foe.model:GetAttribute("Blocking") == true
                local color = flag and GOLD or blocks and BLUE or RED
                local note = flag and "Has the flag" or foe.model:GetAttribute("V2Winded") == true and "Out of breath" or blocks and "Blocking"
                    or shielded(foe.owner, foe.model) and "Just spawned" or nil
                t.board.Adornee, t.glow.Adornee, t.glow.Enabled = foe.model:FindFirstChild("Head") or foe.root, foe.model, on.espOutline
                t.text.Text = ("%s%s\n%d / %d   %d studs%s"):format(foe.name, foe.class and "  " .. tostring(foe.class) or "", math.ceil(foe.hp), math.ceil(foe.max),
                    cam and (foe.root.Position - cam.CFrame.Position).Magnitude or 0, note and "\n" .. note or "")
                t.text.TextColor3, t.glow.FillColor, t.glow.OutlineColor = color, color, color
            end
        end
        for key in pairs(tags) do if not seen[key] then dropTag(key) end end
    end)
end)
UI:onUnload(function() for key in pairs(tags) do dropTag(key) end end)

-- === MOVEMENT ===
-- In a match the server checks how fast you go and moves you back, so there these two wait unless you say otherwise.
local walk = tabMove:addGroup("Walk Speed", true)
local function moveAllowed() return not atBarbell() and (on.moveInMatch or inLobby()) end
local speedOn, speed, gameSpeed, speedHum = false, 32, nil, nil
local hubStart = os.clock()
function plan.tellWaiting(what) -- say why nothing happens, but not for switches that come back from your saved settings
    if moveAllowed() or os.clock() - hubStart < 5 then return end
    UI:notify(what .. " is waiting", atBarbell() and "It starts when you leave the barbell." or "It only works in the lobby. In a match the server checks how you move. Speed and Fly in Matches Too, further down, turns it on there at your own risk.", "info", 8)
end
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
walk:addToggle("Walk Speed", "Gets you around the lobby faster. Waits while you are in a match.", false, function(v)
    if not v then normalSpeed() end
    speedOn = v
    if v then plan.tellWaiting("Walk Speed") end
end, "speedOn")
walk:addSlider("Speed", "Normal is 16.", 16, 100, speed, function(v)
    if speedHum and speedHum.WalkSpeed == speed then speedHum.WalkSpeed = v end
    speed = v
end, { flag = "speed", typeMax = 250 })
UI:track(RunService.Heartbeat:Connect(function()
    if not speedOn then return end
    if not moveAllowed() then return normalSpeed() end
    local hum = human()
    if not hum or hum.WalkSpeed == 0 then return end
    if hum ~= speedHum then speedHum, gameSpeed = hum, nil end
    if hum.WalkSpeed ~= speed then gameSpeed, hum.WalkSpeed = hum.WalkSpeed, speed end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    speedOn = false
end)

local air = tabMove:addGroup("Fly", true)
local flyOn, flySpeed, flying = false, 40, nil
local function stopFlying()
    local f = flying
    if not f then return end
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
        if flat(look).Magnitude > 0.01 then ahead = hum.MoveDirection:Dot(flat(look).Unit) end
        side = hum.MoveDirection:Dot(right)
    end
    local dir = look * ahead + right * side + Vector3.yAxis * up
    return dir.Magnitude > 1 and dir.Unit or dir
end
air:addToggle("Fly", "WASD to steer, Space or E up, Ctrl or Q down. Waits while you are in a match.", false, function(on)
    flyOn = on
    if on then plan.tellWaiting("Fly") else stopFlying() end
end, "fly")
air:addSlider("Fly Speed", "Studs per second. Walking is 16.", 10, 150, flySpeed, function(v) flySpeed = v end, { flag = "flySpeed", typeMax = 400 })
UI:track(RunService.RenderStepped:Connect(function()
    if not flyOn or not moveAllowed() then return stopFlying() end
    local _, hum, root = body()
    local cam = workspace.CurrentCamera
    if not (root and cam) then return stopFlying() end
    if flying and (flying.root ~= root or not flying.push.Parent) then stopFlying() end
    if not flying then startFlying(hum, root) end
    hum.PlatformStand = true
    flying.push.VectorVelocity = flyDirection(cam.CFrame, hum) * flySpeed
    flying.turn.CFrame = cam.CFrame.Rotation
end))
UI:onUnload(stopFlying)
local rules = tabMove:addGroup("In Matches", true)
toggle(rules, "Speed and Fly in Matches Too", "Not a good idea: the server watches how players move there, and others can report you.", "moveInMatch")

-- === TOOLS ===
local tools = tabTools:addGroup("Tools", true)
local antiAfk, reload = true, false
tools:addToggle("Anti-AFK", "Roblox won't kick you for standing still, for example at a barbell.", true, function(v) antiAfk = v end, "antiAfk")
UI:track(LocalPlayer.Idled:Connect(function()
    if not antiAfk then return end
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
end))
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

-- === KEEP PLAYING ===
do
    local HttpService = game:GetService("HttpService")
    local FILE = "GloryBound/keep_playing.json" -- the hub starts again in every place, this is how it knows to go on
    local KEEP = { "archer", "keepAway", "swarm", "bossy", "zones", "quests", "charge", "boons", "stopRuns", "stopHours" }
    local canSave = type(env.writefile) == "function" and type(env.readfile) == "function" and type(env.isfile) == "function"
    if not canSave then againToggle.setEnabled(false) end
    local tally, written = { runs = 0, best = 0, last = 0, past = {} }, nil
    local live, goneAt -- the run you are in, also in the file, so one that ends during a trip still counts
    local since = { at = os.time(), runs = 0 } -- for the two limits
    local restoring, loaded = false, false
    local function save()
        if not canSave or not loaded then return end -- never over a file that was not read yet
        local data = { on = on.again == true, runs = tally.runs, best = tally.best, last = tally.last, past = tally.past, live = live, since = since, flags = {} }
        for _, flag in ipairs(KEEP) do data.flags[flag] = UI:getFlag(flag) end
        local text = HttpService:JSONEncode(data)
        if text == written then return end
        written = text
        pcall(function()
            if not env.isfolder("GloryBound") then env.makefolder("GloryBound") end
            env.writefile(FILE, text)
        end)
    end
    local CHESTS = { "Legendary", "Epic", "Rare", "Common" }
    local function showPast()
        local lines = {}
        for _, run in ipairs(tally.past) do
            local won, mins = {}, math.floor((tonumber(run.secs) or 0) / 60)
            for _, kind in ipairs(CHESTS) do
                local n = type(run.chests) == "table" and tonumber(run.chests[kind]) or 0
                if n > 0 then table.insert(won, n .. " " .. kind:lower()) end
            end
            table.insert(lines, ("%s   Round %d   %s%s"):format(os.date("%d %b %H:%M", tonumber(run.at) or 0), tonumber(run.round) or 0,
                mins >= 60 and ("%d h %d min"):format(mins // 60, mins % 60) or mins .. " min", #won > 0 and "\nChests: " .. table.concat(won, ", ") or ""))
        end
        if #lines > 0 then pastRuns.Text = table.concat(lines, "\n") end
    end
    local function chestsNow(run)
        for _, kind in ipairs(CHESTS) do
            local n = tonumber(mine("MatchChests" .. kind)) or 0
            if n > (run.chests[kind] or 0) then run.chests[kind] = n end
        end
    end
    local function finish()
        local run = live
        live, goneAt = nil, nil
        run.at = os.time()
        tally.last, tally.best = run.round, math.max(tally.best, run.round)
        if tally.past[1] and tally.past[1].id == run.id then -- it went on after all
            tally.past[1] = run
        else
            tally.runs, since.runs = tally.runs + 1, since.runs + 1
            table.insert(tally.past, 1, run)
            if #tally.past > 10 then table.remove(tally.past) end
            UI:log(("Run %d ended in round %d"):format(tally.runs, run.round), "info")
        end
        showPast()
        save()
    end
    local function follow(gs) -- keeps count of solo runs, also with Keep Playing off
        local here = gs:GetAttribute("ServerMode") == "Arena"
        local id, me = gs:GetAttribute("MatchId"), mine("CombatState")
        id = type(id) == "string" and id or ""
        local solo = here and id ~= "" and gs:GetAttribute("Mode") == "ArenaPVE" and gs:GetAttribute("SurvivalSolo") == true
        if live and here and (id == live.id or id == "") then
            live.round = math.max(live.round, id == live.id and tonumber(gs:GetAttribute("Round")) or 0, tonumber(gs:GetAttribute("LastRound")) or 0) -- LastRound is what the game itself says at the end
            chestsNow(live)
        end
        if solo and gs:GetAttribute("Phase") == "InMatch" and (me == "Alive" or me == "Downed") then
            goneAt = nil
            if live and live.id ~= id then finish() end
            if not live then live = { id = id, round = tonumber(gs:GetAttribute("Round")) or 0, secs = 0, chests = {} } end
            local began = tonumber(gs:GetAttribute("MatchStart")) or 0
            if began > 0 then live.secs = math.max(0, math.floor((workspace:GetServerTimeNow() - began) / 60) * 60) end -- whole minutes, so the file is not written all the time
        elseif live then
            goneAt = goneAt or os.clock()
            if os.clock() - goneAt >= 4 and (here or mine("Zone") == "Lobby") and not (here and id == "" and gs:GetAttribute("Phase") == "Waiting" and (tonumber(gs:GetAttribute("LastRound")) or 0) == 0 and os.clock() - goneAt < 30) then finish() end
        end
    end
    local function limitHit()
        local most, hours = tonumber(UI:getFlag("stopRuns")) or 0, tonumber(UI:getFlag("stopHours")) or 0
        return most > 0 and since.runs >= most and ("%d run%s done"):format(since.runs, since.runs == 1 and "" or "s")
            or hours > 0 and os.time() - since.at >= hours * 3600 and ("%g hour%s are over"):format(hours, hours == 1 and "" or "s") or nil
    end
    local arrived, tries, triedAt, fought, overAt, warned = os.clock(), 0, -math.huge, false, nil, false
    playAgain = function(v)
        tries, warned = 0, false
        if v and not restoring then since = { at = os.time(), runs = 0 } end
        if v and not on.archer then UI:setFlag("archer", true) end
        save()
        if not v and outside(Matchmaking.isQueued) == true then outside(Matchmaking.leave) end
    end
    local function stopHere(why, inArena)
        UI:setFlag("again", false)
        UI:notify("Keep Playing stopped", why .. ". That is the limit you set.", "info")
        if inArena then outside(State.fire, "LeaveMatch", "continue") end -- to the lobby, nothing starts there now
    end
    local function status(text) runInfo.set("doing", text) end
    local function inLobby()
        fought, overAt = false, nil
        if mine("Kit") ~= "Archer" then return status("You are not an Archer") end
        if mine("Sparring") == true then return status("You are sparring") end
        if (tonumber(mine("PartySize")) or 0) > 0 then return status("You are in a party") end
        local wait = 10 - (os.clock() - arrived)
        local limit = limitHit()
        if limit then return stopHere(limit, false) end
        if wait > 0 or mine("DataLoaded") ~= true then return status("Starts in " .. math.max(1, math.ceil(wait)) .. " s") end
        if outside(Matchmaking.isQueued) == true then return status("Going to the arena") end
        if os.clock() - triedAt < (tries >= 5 and 60 or 15) then return status("Trying again soon") end
        triedAt = os.clock()
        tries += 1
        status("Starting a run")
        outside(Matchmaking.join, "ArenaPVE", "solo")
        if tries == 5 and not warned then
            warned = true
            UI:notify("Could not start a run", "The game did not let you in five times. The hub keeps trying once a minute.", "warning")
        end
    end
    local function inArena(gs)
        local solo = gs:GetAttribute("Mode") == "ArenaPVE" and gs:GetAttribute("SurvivalSolo") == true
        local phase, me = gs:GetAttribute("Phase"), mine("CombatState")
        local round = tonumber(gs:GetAttribute("Round")) or 0
        if solo and phase == "InMatch" and (me == "Alive" or me == "Downed") then
            fought, overAt, tries = true, nil, 0
            return status(me == "Downed" and "Knocked down" or "Round " .. round)
        end
        -- The game wipes the mode a few seconds after the end, so from there on it counts that a run was seen,
        -- or (the hub was opened on the end screen) that you are alone in an arena that is done.
        local lastRound = tonumber(gs:GetAttribute("LastRound")) or 0
        local wiped = (gs:GetAttribute("Mode") or "") == "" and phase ~= "InMatch"
        if not solo and not (wiped and (fought or (lastRound > 0 and gs:GetAttribute("ArenaState") == "Returning" and #Players:GetPlayers() == 1))) then
            return status(wiped and "Waiting for the run" or "Not a solo run")
        end
        if solo and not fought and phase ~= "Ending" and me ~= "Eliminated" then return status("Waiting for the run") end
        if not overAt then overAt, triedAt = os.clock(), -math.huge end
        if os.clock() - overAt < 6 then return status("The run is over") end -- lets the rewards come in
        local limit = limitHit()
        if limit then return stopHere(limit, true) end
        status("Starting a new run")
        if os.clock() - triedAt < 25 then return end
        triedAt = os.clock()
        tries += 1
        if tries > 2 or outside(RetryButton.retry) ~= true then outside(State.fire, "LeaveMatch", "continue") end -- back to the lobby, it starts from there
    end
    UI:loop(0.5, function()
        runInfo.set("runs", tostring(tally.runs))
        runInfo.set("best", tally.best > 0 and tostring(tally.best) or "-")
        runInfo.set("last", tally.last > 0 and "Round " .. tally.last or "-")
        local state = ReplicatedStorage:FindFirstChild("GameState")
        if state and loaded then safe("Run History", follow, state) end
        save()
        if not on.again then status("Off") return end
        safe("Keep Playing", function()
            if not on.archer then return status("Turn on Auto Archer") end
            local gs = ReplicatedStorage:FindFirstChild("GameState")
            if not gs then return end
            if gs:GetAttribute("ServerMode") == "Arena" then inArena(gs) elseif mine("Zone") == "Lobby" then inLobby() else status("Waiting") end
        end)
    end)
    task.defer(function() -- after the settings preset
        local ok, data = pcall(function() return canSave and env.isfile(FILE) and HttpService:JSONDecode(env.readfile(FILE)) end)
        loaded = true
        if not ok or type(data) ~= "table" then return save() end
        for _, key in ipairs({ "runs", "best", "last" }) do tally[key] = tonumber(data[key]) or 0 end
        if type(data.past) == "table" then tally.past = data.past end
        if type(data.since) == "table" and tonumber(data.since.at) then since = { at = tonumber(data.since.at), runs = tonumber(data.since.runs) or 0 } end
        if type(data.live) == "table" and type(data.live.id) == "string" and type(data.live.round) == "number" then
            live = data.live
            if type(live.chests) ~= "table" then live.chests = {} end
        end
        showPast()
        if data.on ~= true then return end
        for _, flag in ipairs(KEEP) do
            local v = type(data.flags) == "table" and data.flags[flag]
            if v ~= nil and UI:getFlag(flag) ~= v then UI:setFlag(flag, v) end
        end
        restoring = true
        UI:setFlag("again", true)
        restoring = false
        UI:notify("Keep Playing is on", "It goes on by itself. Turn it off on the Combat tab.", "info")
    end)
end

UI:onUnload(function() for flag in pairs(on) do on[flag] = false end end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
