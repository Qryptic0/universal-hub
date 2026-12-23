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

local UI = CoolGUI.new({
    title        = "GloryBound",
    subtitle     = "Training and combat",
    version      = "v1.1",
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
    local got
    task.spawn(function() -- in its own thread, see outside()
        local ok, value = pcall(function() return at and require(at) end)
        got = ok and type(value) == "table" and value or nil
    end)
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
local gameShared = ReplicatedStorage:FindFirstChild("Shared")
local Kits = module(gameShared, "Defs", "Kits") or {}
local NewMoves = module(gameShared, "Defs", "CombatMoves") or {}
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
local function addModel(list, model, kind)
    local root = model:IsA("Model") and model:IsDescendantOf(workspace) and rootOf(model)
    local hp = tonumber(model:GetAttribute("Health")) or 1
    if not root or hp <= 0 or model:GetAttribute("AIState") == "Dead" then return end
    table.insert(list, { model = model, root = root, hp = hp, max = tonumber(model:GetAttribute("MaxHealth")) or hp, kind = kind, owner = model,
        name = model:GetAttribute("DisplayName") or model.Name, class = model:GetAttribute("PvpKit") or model:GetAttribute("Kit") })
end
local function findFoes()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = isFoe(plr) and plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root and hum and hum.Health > 0 and char:GetAttribute("Downed") ~= true then
            table.insert(list, { model = char, root = root, hp = hum.Health, max = hum.MaxHealth, kind = "player", owner = plr, name = plr.DisplayName,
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
local function clearView(from, foe)
    local skip = RaycastParams.new()
    skip.FilterType = Enum.RaycastFilterType.Exclude
    skip.RespectCanCollide = true
    local hide = { LocalPlayer.Character }
    for _, other in ipairs(fight.foes) do table.insert(hide, other.model) end
    skip.FilterDescendantsInstances = hide
    return workspace:Raycast(from, foe.root.Position - from, skip) == nil
end
local function chooseTarget(root)
    local range = fight.ranged and fight.reach or aimRange
    local best, bestScore
    for _, foe in ipairs(fight.foes) do
        local far = gap(root, foe)
        local keep = fight.target and foe.model == fight.target.model
        if far <= range * (keep and 1.3 or 1) and math.abs(foe.root.Position.Y - root.Position.Y) < (fight.ranged and 60 or 12)
            and not (on.playersOnly and foe.kind ~= "player") and not shielded(foe.owner, foe.model) and clearView(root.Position, foe) then
            local score = pickBy == "Lowest health" and foe.hp or pickBy == "In front of you" and angleTo(root, foe.root.Position) or far
            if keep then score = -math.huge end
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
local function startDodge(root, hit)
    local away = flat(root.Position - hit.from)
    if away.Magnitude < 0.1 then away = -flat(root.CFrame.LookVector) end
    away = away.Unit
    local sideways = Vector3.new(-away.Z, 0, away.X)
    local skip = RaycastParams.new()
    skip.FilterDescendantsInstances, skip.RespectCanCollide = { LocalPlayer.Character }, true
    if workspace:Raycast(root.Position, sideways * 14, skip) then sideways = -sideways end
    if workspace:Raycast(root.Position, sideways * 14, skip) then sideways = away end
    dodging, dodgedAt = { dir = sideways, frames = 0 }, os.clock()
    RunService:BindToRenderStep(STEER, Enum.RenderPriority.Input.Value + 1, function()
        local _, hum = body()
        if not hum or not dodging then return end
        hum:Move(dodging.dir, false)
        dodging.frames += 1
    end)
end

UI:loop(0.05, function()
    if not (on.attack or on.aim or on.spell or on.block or on.dodge) then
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
        return
    end
    safe("Combat", function()
        local _, hum, root = body()
        if not root then guard(false) endDodge() return end
        if dodging then
            if dodging.frames >= 2 and hum.MoveDirection:Dot(dodging.dir) > 0.7 then
                outside(Combat.dash)
                endDodge()
            elseif os.clock() - dodgedAt > 0.2 then
                endDodge()
            end
        end
        local hit, now
        if on.block or on.dodge then hit, now = incoming(root) end
        local left = hit and hit.at - now
        local wait = outside(Combat.getCooldowns) or {}
        local dodge = hit and on.dodge and (hit.heavy or dodgeAll) and (wait.dashCharges or 0) > 0
        if dodge and not dodging and left > 0 and left <= 0.22 and os.clock() - dodgedAt > 0.6 then startDodge(root, hit) end
        guard(hit ~= nil and on.block and not dodge and left <= 0.4 and canBlock())
        local foe = fight.target
        if not foe or not foe.root.Parent or guarding or dodging then return end
        local far = gap(root, foe)
        if on.spell and far <= spellRange and (tonumber(mine("AbilityReadyAt")) or 0) <= workspace:GetServerTimeNow()
            and os.clock() - (fight.castAt or 0) > 0.6 and outside(Blessing.canCastNow) == true then
            fight.castAt = os.clock()
            press("ability_cast")
        end
        if on.attack and (wait.attack or 0) <= 0 and far <= fight.reach + (fight.ranged and 0 or 0.5)
            and angleTo(root, foe.root.Position) <= math.max(fight.arc / 2, 8) and os.clock() - (fight.hitAt or 0) > 0.08 then
            fight.hitAt = os.clock()
            outside(Combat.attack)
        end
    end)
end))
local AIM = "GloryBoundAim"
RunService:BindToRenderStep(AIM, Enum.RenderPriority.Camera.Value + 2, function(dt)
    local foe = on.aim and fight.ready and not dodging and fight.target
    local _, hum, root = body()
    local cam = workspace.CurrentCamera
    if not (foe and root and foe.root.Parent and cam and cam.CameraType == Enum.CameraType.Custom) then return end
    local goal = foe.root.Position
    if fight.ranged then goal += foe.root.AssemblyLinearVelocity * ((goal - root.Position).Magnitude / fight.shot) end
    local look = cam.CFrame.LookVector
    local want = fight.ranged and goal - cam.CFrame.Position or goal - root.Position
    if flat(want).Magnitude < 1 then return end
    if not fight.ranged then want = flat(want).Unit * flat(look).Magnitude + Vector3.yAxis * look.Y end -- keep how far you look up or down
    local turned = CFrame.lookAt(Vector3.zero, look):Lerp(CFrame.lookAt(Vector3.zero, want), 1 - math.exp(-aimSpeed * dt)).LookVector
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
            root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + to), 1 - math.exp(-aimSpeed * dt))
        end
    end
end)
UI:onUnload(function()
    pcall(function() RunService:UnbindFromRenderStep(AIM) end)
    endDodge()
    guard(false)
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
walk:addToggle("Walk Speed", "Gets you around the lobby faster.", false, function(v)
    if not v then normalSpeed() end
    speedOn = v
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
air:addToggle("Fly", "WASD to steer, Space or E up, Ctrl or Q down.", false, function(on)
    flyOn = on
    if not on then stopFlying() end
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

UI:onUnload(function() for flag in pairs(on) do on[flag] = false end end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
