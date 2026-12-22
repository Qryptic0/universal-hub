-- Murder Mystery 2 hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and a live round:
--   Roles: the game writes Role and Alive on every player, for everyone to read, some seconds before the round starts.
--   Coins: parts named Coin_Server in the map's CoinContainer. You pick them up by touching them.
--   Weapons: tools named Knife and Gun. The murderer gets the knife when the round starts.
-- This hub calls no remotes at all. Coins, the gun and dodging move your character, so the server can see those.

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
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Murder Mystery 2",
    subtitle     = "Roles, coins and staying alive",
    version      = "v1.0",
    glyph        = "M",
    theme        = "obsidian",
    configFolder = "MurderMystery2",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabRoles = UI:addTab("Roles", catMain, { icon = "eye" })
local tabSafe = UI:addTab("Stay Alive", catMain, { icon = "shield" })
local tabItems = UI:addTab("Coins and Gun", catMain, { icon = "bag" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "bolt" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === HELPERS ===
local function parts(plr) -- only while that player is alive
    local char = (plr or LocalPlayer).Character
    local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root) or hum.Health <= 0 then return nil end
    return char, hum, root
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function hasTool(plr, name)
    local bag, char = plr:FindFirstChildOfClass("Backpack"), plr.Character
    local tool = char and char:FindFirstChild(name) or bag and bag:FindFirstChild(name)
    return tool ~= nil and tool:IsA("Tool")
end
local function shortName(plr) return plr == LocalPlayer and "You" or plr.DisplayName end

-- === THE ROUND ===
-- Read a few times a second, everything else uses this copy
local round = { roles = {}, murderer = nil, sheriff = nil, me = nil, alive = 0, total = 0, armed = false, map = nil }
local function readRound()
    local roles, murderer, sheriff, alive, total = {}, nil, nil, 0, 0
    for _, plr in ipairs(Players:GetPlayers()) do
        local role = plr:GetAttribute("Role")
        if role then
            total += 1
            if plr:GetAttribute("Alive") ~= false then
                -- the game lists the sheriff as Innocent until the gun has been out, so look for the gun as well
                if role == "Innocent" and hasTool(plr, "Gun") then role = "Sheriff" end
                alive += 1
                roles[plr] = role
                if role == "Murderer" then murderer = murderer or plr end
                if role == "Sheriff" or role == "Hero" then sheriff = sheriff or plr end
            end
        end
    end
    round.roles, round.murderer, round.sheriff, round.alive, round.total = roles, murderer, sheriff, alive, total
    round.me = roles[LocalPlayer]
    if not murderer then round.armed = false elseif hasTool(murderer, "Knife") then round.armed = true end
    if not (round.map and round.map.Parent == workspace and round.map:FindFirstChild("CoinContainer")) then
        round.map = nil
        for _, child in ipairs(workspace:GetChildren()) do
            if child:FindFirstChild("CoinContainer") then round.map = child break end
        end
    end
end
-- How far the murderer is from a point. nil when there is no danger: no round, no knife yet, or it's you
local function danger(from)
    if not round.armed or not round.murderer or round.murderer == LocalPlayer then return nil end
    local _, _, root = parts(round.murderer)
    return root and (root.Position - from).Magnitude
end

-- === ROLES ===
local LOOK = {
    Murderer = { color = Color3.fromRGB(255, 70, 70), flag = "showMurderer", on = true },
    Sheriff = { color = Color3.fromRGB(80, 150, 255), flag = "showSheriff", on = true },
    Innocent = { color = Color3.fromRGB(90, 220, 120), flag = "showInnocent", on = true },
}
LOOK.Hero = LOOK.Sheriff -- an innocent who picked up the dropped gun
local OTHER = { color = Color3.fromRGB(230, 200, 90), on = true } -- roles from special game modes
local seeOn, outline = true, true
local tags, holder = {}, nil
local function dropTag(plr)
    local t = tags[plr]
    if not t then return end
    tags[plr] = nil
    t.board:Destroy()
    t.glow:Destroy()
end
local function makeTag(key)
    if not holder then
        holder = Instance.new("Folder")
        holder.Name, holder.Parent = "MM2Tags", UI.ScreenGui
    end
    local board = Instance.new("BillboardGui")
    board.Size, board.StudsOffset = UDim2.fromOffset(200, 34), Vector3.new(0, 3.2, 0)
    board.AlwaysOnTop = true
    local text = Instance.new("TextLabel")
    text.Size, text.BackgroundTransparency = UDim2.fromScale(1, 1), 1
    text.Font, text.TextSize, text.TextStrokeTransparency = Enum.Font.GothamBold, 13, 0.4
    text.Parent = board
    local glow = Instance.new("Highlight")
    glow.FillTransparency, glow.OutlineTransparency, glow.DepthMode = 0.7, 0, Enum.HighlightDepthMode.AlwaysOnTop
    board.Parent, glow.Parent = holder, holder
    tags[key] = { board = board, text = text, glow = glow }
    return tags[key]
end
local function drawTags()
    local cam = workspace.CurrentCamera
    for plr in pairs(tags) do
        if not seeOn or not round.roles[plr] then dropTag(plr) end
    end
    for plr, role in pairs(seeOn and round.roles or {}) do
        local look = LOOK[role] or OTHER
        local char, _, root = parts(plr)
        if plr == LocalPlayer or not root or not look.on then
            dropTag(plr)
        else
            local t = tags[plr] or makeTag(plr)
            t.board.Adornee = char:FindFirstChild("Head") or root
            t.text.Text = ("%s\n%s  %d studs"):format(plr.DisplayName, role, cam and (root.Position - cam.CFrame.Position).Magnitude or 0)
            t.text.TextColor3 = look.color
            t.glow.Adornee, t.glow.Enabled = char, outline
            t.glow.FillColor, t.glow.OutlineColor = look.color, look.color
        end
    end
end
local who = tabRoles:addGroup("Who Is Who", true)
local stats = who:addStatGrid({
    { id = "murderer", label = "Murderer", value = "-" },
    { id = "sheriff", label = "Sheriff", value = "-" },
    { id = "me", label = "You Are", value = "-" },
    { id = "alive", label = "Alive", value = "-" },
    { id = "time", label = "Time Left", value = "-" },
    { id = "gun", label = "Gun", value = "-" },
}, 2)
local tellRoles = true
who:addToggle("Tell Me at the Start", "A message with the murderer and sheriff, some seconds before the round begins.", true, function(on) tellRoles = on end, "tellRoles")
local see = tabRoles:addGroup("See Roles", true)
see:addToggle("See Roles Through Walls", "Name, role and distance above everyone still alive.", true, function(on)
    seeOn = on
    drawTags()
end, "seeRoles")
see:addToggle("Outline", "A glow around each player in the color of their role.", true, function(on) outline = on end, "outline")
for _, item in ipairs({ { "Murderer", "Red." }, { "Sheriff", "Blue. Also the Hero, who picked up the dropped gun." }, { "Innocent", "Green." } }) do
    local look = LOOK[item[1]]
    see:addToggle("Show " .. item[1], item[2], true, function(on) look.on = on end, look.flag)
end

-- === STAY ALIVE ===
local alarm = tabSafe:addGroup("Murderer Alarm", true)
local alarmOn, alarmAt, alarmSound, close = true, 40, true, false
alarm:addToggle("Warn Me", "Tells you when the murderer comes close.", true, function(on) alarmOn = on end, "alarm")
alarm:addSlider("Warn at", "Distance to the murderer.", 10, 150, alarmAt, function(v) alarmAt = v end, { suffix = " studs", flag = "alarmAt" })
alarm:addToggle("Sound", "A short ping with the warning.", true, function(on) alarmSound = on end, "alarmSound")
local function checkAlarm()
    local _, _, root = parts()
    local away = alarmOn and round.me and root and danger(root.Position)
    if not away or away > alarmAt * 1.3 then close = false end -- a bit farther to reset, so it doesn't repeat at the edge
    if away and away <= alarmAt and not close then
        close = true
        UI:notify("Murderer close", ("%s is %d studs away."):format(round.murderer.DisplayName, away), "danger", 3)
        if alarmSound then
            local ping = Instance.new("Sound")
            ping.SoundId, ping.Volume = "rbxasset://sounds/electronicpingshort.wav", 0.8
            ping.Parent = SoundService
            ping:Play()
            task.delay(2, function() ping:Destroy() end)
        end
    end
end

-- === MOVING TO THINGS ===
-- One move at a time, straight through walls. safe = the last open spot, to never leave you inside a wall
local moving, clip, safe = nil, {}, nil
local function solidAgain()
    for part in pairs(clip) do pcall(function() part.CanCollide = true end) end
    table.clear(clip)
end
-- The game itself moved you, to the lobby or a new map. Then there is nothing to go back to
local function movedByGame(m, root) return m.at ~= nil and (root.Position - m.at).Magnitude > 15 end
local function stopMoving(arrived)
    local m = moving
    if not m then return end
    moving = nil
    solidAgain()
    local _, _, root = parts()
    if root and not root.Anchored and not movedByGame(m, root) then
        if not arrived and safe and m.root == root then root.CFrame = CFrame.new(safe) end
        root.AssemblyLinearVelocity = Vector3.zero
    end
end
UI:track(RunService.Stepped:Connect(function()
    local char = moving and LocalPlayer.Character
    for _, part in ipairs(char and char:GetDescendants() or {}) do
        if part:IsA("BasePart") and part.CanCollide then
            clip[part] = true
            part.CanCollide = false
        end
    end
end))
UI:track(RunService.Heartbeat:Connect(function(dt)
    local m = moving
    if not m then return end
    local _, _, root = parts()
    if root ~= m.root or root.Anchored or movedByGame(m, root) then return stopMoving() end
    local way = m.to - root.Position
    local reach = m.speed * math.min(dt, 0.1)
    local pos = way.Magnitude <= reach and m.to or root.Position + way.Unit * reach
    local look = flat(way)
    root.CFrame = look.Magnitude > 0.5 and CFrame.lookAt(pos, pos + look.Unit) or CFrame.new(pos)
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    m.at = pos
    if pos == m.to then
        safe = m.to
        stopMoving(true)
    end
end))
UI:onUnload(function() stopMoving() end)
local function jumpTo(pos)
    local _, _, root = parts()
    if not root then return false end
    stopMoving(true)
    root.CFrame = CFrame.new(pos)
    root.AssemblyLinearVelocity = Vector3.zero
    safe = pos
    return true
end

-- === DODGE ===
local dodge = tabSafe:addGroup("Auto Dodge", true)
local dodgeOn, dodgeAt, dodgeSheriff, dodgedAt = false, 15, false, 0
dodge:addToggle("Move Away by Itself", "Puts you far away on the map when the murderer gets too close.", false, function(on) dodgeOn = on end, "dodge")
dodge:addSlider("Move at", "Distance to the murderer. A knife reaches about 7 studs, a thrown one much farther.", 8, 60, dodgeAt, function(v) dodgeAt = v end, { suffix = " studs", flag = "dodgeAt" })
dodge:addToggle("Also With the Gun", "Off: you stay and can shoot.", false, function(on) dodgeSheriff = on end, "dodgeSheriff")
local function farSpot() -- the place players start that is farthest from the murderer
    local best, bestAway
    local spawns = round.map and round.map:FindFirstChild("Spawns")
    for _, part in ipairs(spawns and spawns:GetDescendants() or {}) do
        local away = part:IsA("BasePart") and danger(part.Position)
        if away and (not best or away > bestAway) then best, bestAway = part.Position + Vector3.new(0, 4, 0), away end
    end
    return best, bestAway
end
local function dodgeNow()
    local _, _, root = parts()
    local away = root and danger(root.Position)
    if not away then return UI:notify("No danger", "There is no murderer to get away from right now.", "info") end
    local spot, spotAway = farSpot()
    if not spot or spotAway <= away then return UI:notify("Nowhere to go", "No spot on this map is farther away.", "warning") end
    dodgedAt = os.clock()
    return jumpTo(spot)
end
local function checkDodge()
    if not dodgeOn or not round.me or round.me == "Murderer" or ((round.me == "Sheriff" or round.me == "Hero") and not dodgeSheriff) then return end
    local _, _, root = parts()
    local away = root and danger(root.Position)
    if away and away <= dodgeAt and os.clock() - dodgedAt > 1.5 then dodgeNow() end
end
dodge:addKeybind("Dodge Key", "Moves you away right now, also when the switch is off.", nil, nil, function() dodgeNow() end, "dodgeKey")

-- === THE DROPPED GUN ===
local gunBox = tabItems:addGroup("Dropped Gun", true)
local gunTell, gunShow, gunAuto, gunSeen, grabbing, gunTried = true, true, false, nil, false, 0
local function findGun()
    local gun = round.map and round.map:FindFirstChild("GunDrop", true) or workspace:FindFirstChild("GunDrop")
    if gun and gun:IsA("Model") then gun = gun.PrimaryPart or gun:FindFirstChildWhichIsA("BasePart", true) end
    return gun and gun:IsA("BasePart") and gun or nil
end
local function grabGun(quiet)
    local function no(title, text)
        if not quiet then UI:notify(title, text, "warning") end
    end
    if grabbing then return end
    local gun, _, _, root = findGun(), parts()
    if not gun then return no("No gun to grab", "It lies on the ground only after the sheriff dies.") end
    if not (root and round.me) then return no("Can't grab it", "You are not in this round.") end
    if round.me ~= "Innocent" then return no("Can't grab it", "Only innocents can pick up the gun.") end
    local near = danger(gun.Position)
    if quiet and near and near < 25 then return end -- the murderer is waiting next to it
    grabbing, gunTried = true, os.clock()
    local back = root.CFrame
    stopMoving(true)
    task.spawn(function()
        local from = os.clock()
        while os.clock() - from < 1 and gun.Parent and root.Parent and not hasTool(LocalPlayer, "Gun") do
            root.CFrame = CFrame.new(gun.Position + Vector3.new(0, 1, 0))
            root.AssemblyLinearVelocity = Vector3.zero
            task.wait()
        end
        if root.Parent then
            root.CFrame = back
            root.AssemblyLinearVelocity = Vector3.zero
        end
        task.wait(0.3)
        grabbing = false
        if not UI:isAlive() then return end
        if hasTool(LocalPlayer, "Gun") then
            UI:notify("You have the gun", round.murderer and "The murderer is " .. round.murderer.DisplayName .. "." or "", "success", 5)
        elseif gun.Parent then
            no("Didn't get it", "The game did not give you the gun. Try walking over it.")
        else
            no("Too late", "Someone else took the gun.")
        end
    end)
end
gunBox:addToggle("Tell Me", "A message when the sheriff dies and drops the gun.", true, function(on) gunTell = on end, "gunTell")
gunBox:addToggle("Show It Through Walls", "Yellow, with the distance.", true, function(on) gunShow = on end, "gunShow")
gunBox:addToggle("Grab It by Itself", "Only as innocent, and not while the murderer stands next to it.", false, function(on) gunAuto = on end, "gunAuto")
gunBox:addButton("Grab the Gun", "Takes you there and back again.", "Grab", function() grabGun(false) end)
gunBox:addKeybind("Grab Key", "Does the same as the button.", nil, nil, function() grabGun(false) end, "gunKey")
local function checkGun()
    local gun = findGun()
    if gun ~= gunSeen then
        gunSeen = gun
        if gun and gunTell and round.me then UI:notify("The gun is on the ground", "The sheriff is dead.", "warning", 5) end
    end
    if not (gun and gunShow) then
        dropTag("gun")
    else
        local t, cam = tags.gun or makeTag("gun"), workspace.CurrentCamera
        t.board.Adornee, t.glow.Adornee = gun, gun
        t.text.Text = ("Gun\n%d studs"):format(cam and (gun.Position - cam.CFrame.Position).Magnitude or 0)
        t.text.TextColor3, t.glow.FillColor, t.glow.OutlineColor = OTHER.color, OTHER.color, OTHER.color
    end
    if gun and gunAuto and os.clock() - gunTried > 3 then grabGun(true) end
end

-- === COINS ===
local coinBox = tabItems:addGroup("Auto Coins", true)
local coinsOn, coinSpeed, coinAway = false, 25, 35
local bags, tried = {}, {} -- bags: kind -> { have, max }, tried: coin -> when to try again
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
local gameplay = remotes and remotes:FindFirstChild("Gameplay")
local function listen(name, fn)
    local event = gameplay and gameplay:FindFirstChild(name)
    if event then UI:track(event.OnClientEvent:Connect(fn)) end
end
listen("CoinCollected", function(kind, have, max)
    if type(have) == "number" and type(max) == "number" then bags[tostring(kind)] = { have = have, max = max } end
end)
local function newRound()
    table.clear(bags)
    table.clear(tried)
end
listen("CoinsStarted", newRound)
listen("RoundStart", function() round.armed = true end)
local function bagFull(kind)
    local bag = bags[tostring(kind)]
    return bag ~= nil and bag.have >= bag.max
end
local function nextCoin(root)
    local box = round.map and round.map:FindFirstChild("CoinContainer")
    local best, bestAway, left = nil, nil, 0
    for _, coin in ipairs(box and box:GetChildren() or {}) do
        -- a coin you already have loses its TouchInterest
        if coin:IsA("BasePart") and coin:FindFirstChild("TouchInterest") and not bagFull(coin:GetAttribute("CoinID")) then
            left += 1
            local threat, away = danger(coin.Position), (coin.Position - root.Position).Magnitude
            if not (threat and threat < coinAway) and (tried[coin] or 0) < os.clock() and (not best or away < bestAway) then
                best, bestAway = coin, away
            end
        end
    end
    return best, left
end
coinBox:addToggle("Collect Coins", "Glides from coin to coin, through walls, until your bag is full. Goes on next round.", false, function(on)
    coinsOn = on
    if not on then stopMoving() end
end, "coins")
coinBox:addSlider("Speed", "Studs per second. Walking is 16. Faster is easier to notice.", 10, 60, coinSpeed, function(v) coinSpeed = v end, { flag = "coinSpeed", typeMax = 150 })
coinBox:addSlider("Stay Away From the Murderer", "Skips coins closer to the murderer than this.", 0, 100, coinAway, function(v) coinAway = v end, { suffix = " studs", flag = "coinAway" })
local coinStats = coinBox:addStatGrid({
    { id = "bag", label = "Bag", value = "-" },
    { id = "left", label = "On the Map", value = "-" },
}, 2)
UI:loop(0.05, function()
    if not coinsOn or grabbing then return end
    local _, _, root = parts()
    if not (root and round.me and round.armed) or root.Anchored then return stopMoving() end
    local coin
    if moving then
        if moving.last then return end
        local threat = danger(moving.to)
        local unsafe = threat ~= nil and threat < coinAway
        if not unsafe and moving.coin.Parent and moving.coin:FindFirstChild("TouchInterest") then return end
        coin = nextCoin(root)
        if coin then
            moving.to, moving.coin = coin.Position, coin
        else -- nothing left: end in the open, not inside a wall
            moving.last = true
            if unsafe and safe then moving.to = safe end
        end
        return
    end
    coin = nextCoin(root)
    if not coin then return end
    if (coin.Position - root.Position).Magnitude < 1 then -- standing in it already and nothing happened
        tried[coin] = os.clock() + 5
        return
    end
    safe = safe and (safe - root.Position).Magnitude < 4 and safe or root.Position
    moving = { to = coin.Position, coin = coin, root = root, speed = coinSpeed }
end)

-- === EVERYTHING THAT WATCHES THE ROUND ===
local function timerText() -- the clock in the lobby
    local clock = workspace:FindFirstChild("RoundTimerPart")
    local label = clock and clock:FindFirstChild("Timer", true)
    return label and label:IsA("TextLabel") and label.Text or "-"
end
local toldFor
UI:loop(0.15, function()
    readRound()
    drawTags()
    checkGun()
    checkAlarm()
    checkDodge()
    local killer = round.murderer
    if not killer then
        toldFor = nil
    elseif not toldFor then
        toldFor = killer
        task.delay(2.5, function() -- the roles don't all arrive at once, and Alive is still from the last round at first
            if not (UI:isAlive() and tellRoles and round.murderer) then return end
            UI:notify("Murderer: " .. shortName(round.murderer), "Sheriff: " .. (round.sheriff and shortName(round.sheriff) or "nobody yet"), "warning", 8)
        end)
    end
end)
UI:loop(0.5, function()
    local inRound = round.total > 0
    stats.setMany({
        murderer = round.murderer and shortName(round.murderer) or "-",
        sheriff = round.sheriff and shortName(round.sheriff) or "-",
        me = round.me or (inRound and "Out" or "Waiting"),
        time = round.armed and timerText() or "-",
        gun = findGun() and "On the ground" or round.sheriff and "With " .. shortName(round.sheriff) or "-",
        alive = inRound and ("%d of %d"):format(round.alive, round.total) or "-",
    })
    local text = {}
    for _, bag in pairs(bags) do table.insert(text, bag.have >= bag.max and "Full" or ("%d of %d"):format(bag.have, bag.max)) end
    local _, _, root = parts()
    local _, left = nextCoin(root or { Position = Vector3.zero })
    coinStats.setMany({ bag = #text > 0 and table.concat(text, ", ") or "-", left = round.map and tostring(left) or "-" })
end)
UI:onUnload(function()
    for key in pairs(tags) do dropTag(key) end
end)

-- === MOVEMENT ===
local walk = tabMove:addGroup("Speed and Jump", true)
local speedOn, speed, jumpOn, jump, trapsOn = false, 20, false, 60, true
local function normalSpeed()
    local char, hum = parts()
    if not hum then return end
    local knife = char:FindFirstChild("Knife") -- the game makes you a little faster while you hold it
    hum.WalkSpeed = knife and (LocalPlayer:GetAttribute("EquippedPerk") == "Haste" and 18 or 17) or 16
end
local function normalJump()
    local _, hum = parts()
    if hum then hum.JumpPower = 50 end
end
walk:addToggle("Walk Speed", "Keeps your speed at the number below.", false, function(on)
    speedOn = on
    if not on then normalSpeed() end
end, "speedOn")
walk:addSlider("Speed", "Normal is 16. A little more is hard to notice.", 16, 60, speed, function(v) speed = v end, { flag = "speed", typeMax = 200 })
walk:addToggle("Jump Power", "Keeps your jump at the number below.", false, function(on)
    jumpOn = on
    if not on then normalJump() end
end, "jumpOn")
walk:addSlider("Jump", "Normal is 50.", 50, 150, jump, function(v) jump = v end, { flag = "jump", typeMax = 400 })
walk:addToggle("Traps Can't Hold You", "You keep walking when you step in a trap.", true, function(on) trapsOn = on end, "noTraps")
UI:track(RunService.Heartbeat:Connect(function()
    local _, hum = parts()
    if not hum then return end
    if trapsOn and hum.WalkSpeed > 0 and hum.WalkSpeed < 0.1 then -- a trap sets exactly this for 4 seconds
        normalSpeed()
        normalJump()
    end
    if speedOn and hum.WalkSpeed ~= speed then hum.WalkSpeed = speed end
    if jumpOn and hum.JumpPower ~= jump then hum.JumpPower = jump end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    if jumpOn then normalJump() end
    speedOn, jumpOn = false, false
end)

local air = tabMove:addGroup("Fly and Noclip", true)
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
    if not flyOn or moving then return stopFlying() end
    local _, hum, root = parts()
    local cam = workspace.CurrentCamera
    if not (root and cam) then return stopFlying() end
    if flying and (flying.root ~= root or not flying.push.Parent) then stopFlying() end
    if not flying then startFlying(hum, root) end
    hum.PlatformStand = true
    flying.push.VectorVelocity = flyDirection(cam.CFrame, hum) * flySpeed
    flying.turn.CFrame = cam.CFrame.Rotation
end))
UI:onUnload(stopFlying)
local noclip, solid = false, {}
air:addToggle("Noclip", "Walk through walls.", false, function(on)
    noclip = on
    if on then return end
    for part in pairs(solid) do pcall(function() part.CanCollide = true end) end
    table.clear(solid)
end, "noclip")
UI:track(RunService.Stepped:Connect(function()
    local char = noclip and not moving and LocalPlayer.Character
    for _, part in ipairs(char and char:GetDescendants() or {}) do
        if part:IsA("BasePart") and part.CanCollide then
            solid[part] = true
            part.CanCollide = false
        end
    end
end))
UI:onUnload(function()
    noclip = false
    for part in pairs(solid) do pcall(function() part.CanCollide = true end) end
end)
tabMove:addGroup("Good to Know", true):addLabel("Right-click any switch to give it a key. The server sees where you are, so flying and high speeds can get you reported, kicked or banned.")

-- === TOOLS ===
local tools = tabTools:addGroup("Tools", true)
local antiAfk, reload = true, false
tools:addToggle("Anti-AFK", "Roblox won't kick you for standing still.", true, function(on) antiAfk = on end, "antiAfk")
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

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
