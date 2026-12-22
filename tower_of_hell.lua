-- Tower of Hell hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts:
--   Winning: touch the wall behind the red carpet in the top section. The server sees that touch.
--   Kill bricks: a script on your side compares a number (KillPriority) on the brick with one on your hitbox.
--   Gear: complete tools lie in ReplicatedStorage.Assets.Gear. A copy works like a bought one, but only you can see it.
-- This hub calls no remotes at all. The climb moves your character, so the server can see that part.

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
local GameValues = ReplicatedStorage:WaitForChild("GameValues", 15)
local Gear = ReplicatedStorage:WaitForChild("Assets", 15) and ReplicatedStorage.Assets:WaitForChild("Gear", 15)

local UI = CoolGUI.new({
    title        = "Tower of Hell",
    subtitle     = "Goal, gear and movement",
    version      = "v1.0",
    glyph        = "T",
    theme        = "obsidian",
    configFolder = "TowerOfHell",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabGoal = UI:addTab("Goal", catMain, { icon = "flag" })
local tabGear = UI:addTab("Gear", catMain, { icon = "bag" })
local tabTower = UI:addTab("Obstacles", catWorld, { icon = "shield" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "bolt" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === HELPERS ===
local function parts() -- only while you are alive
    local char = LocalPlayer.Character
    local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root) or hum.Health <= 0 then return nil end
    return char, hum, root
end
local function gameValue(name, default)
    local v = GameValues and GameValues:FindFirstChild(name)
    if v then return v.Value end
    return default
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- === THE TOWER ===
local STAND = Vector3.new(0, 3.5, 0) -- from the floor to the middle of your body
-- The floor where each section begins, from the bottom up: { { name, position }, ... }
local function entrances()
    local list = {}
    local tower = workspace:FindFirstChild("tower")
    local sections = tower and tower:FindFirstChild("sections")
    for _, section in ipairs(sections and sections:GetChildren() or {}) do
        local start = section:FindFirstChild("start")
        if start and start:IsA("BasePart") then table.insert(list, { name = section.Name, at = start.Position + STAND }) end
    end
    table.sort(list, function(a, b) return a.at.Y < b.at.Y end)
    return list, tower
end
-- The last steps: along the carpet and into the wall that counts as the goal
local function goalSteps(tower)
    local top = tower and tower:FindFirstChild("sections") and tower.sections:FindFirstChild("finish")
    local finishes = tower and tower:FindFirstChild("finishes")
    local glow = top and top:FindFirstChild("FinishGlow")
    local carpet = top and top:FindFirstChild("exit") and top.exit:FindFirstChild("carpet")
    if not (finishes and glow and carpet) then return nil end
    local goal, best -- 16 walls stand around the tower, the right one is at the glow
    for _, wall in ipairs(finishes:GetChildren()) do
        local away = wall:IsA("BasePart") and (wall.Position - glow.Position).Magnitude
        if away and (not best or away < best) then goal, best = wall, away end
    end
    if not goal then return nil end
    local onCarpet = carpet.Position + STAND
    return onCarpet, Vector3.new(goal.Position.X, onCarpet.Y, goal.Position.Z)
end

-- === OBSTACLES ===
local safeOn, freezeOn, gliding = false, false, nil
local SAFE = 99 -- higher than any kill brick
local hitboxes = {} -- part -> its own number
local function protect()
    if not (safeOn or gliding) then
        for part, was in pairs(hitboxes) do pcall(part.SetAttribute, part, "KillPriority", was) end
        return table.clear(hitboxes)
    end
    local char = LocalPlayer.Character
    for part in pairs(hitboxes) do
        if not (char and part:IsDescendantOf(char)) then hitboxes[part] = nil end
    end
    for _, part in ipairs(char and char:GetChildren() or {}) do
        local was = part:IsA("BasePart") and part:GetAttribute("KillPriority")
        if was and was ~= SAFE then
            hitboxes[part] = was
            part:SetAttribute("KillPriority", SAFE)
        end
    end
end
local kill = tabTower:addGroup("Obstacles", true)
kill:addToggle("Kill Bricks Can't Hurt", "Also the invisible walls around the tower.", false, function(on)
    safeOn = on
    protect()
end, "safe")
local function setFreeze(on)
    local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
    local value = scripts and scripts:FindFirstChild("timefreeze")
    if value and value.Value ~= on then value.Value = on end
    return value ~= nil
end
kill:addToggle("Stop Moving Parts", "Like the Hourglass, without holding it. Only for you.", false, function(on)
    freezeOn = on
    if not setFreeze(on) and on then UI:notify("Not available", "The game has changed how the Hourglass works.", "warning") end
end, "freeze")
UI:loop(0.1, function()
    protect()
    if freezeOn then setFreeze(true) end
end)

-- === MOVING ALONG A PATH ===
-- gliding = { points, speed, tower, clip, done(ok, why) }
local function stopGlide(ok, why)
    local g = gliding
    if not g then return end
    gliding = nil
    for part in pairs(g.clip) do pcall(function() part.CanCollide = true end) end
    protect()
    local _, _, root = parts()
    if root then root.AssemblyLinearVelocity = Vector3.zero end
    g.done(ok, why)
end
local function glide(points, speed, done)
    stopGlide(false, "replaced")
    gliding = { points = points, next = 1, speed = speed, tower = workspace:FindFirstChild("tower"), clip = {}, done = done }
    protect()
end
UI:track(RunService.Stepped:Connect(function()
    local char = gliding and LocalPlayer.Character
    for _, part in ipairs(char and char:GetDescendants() or {}) do
        if part:IsA("BasePart") and part.CanCollide then
            gliding.clip[part] = true
            part.CanCollide = false
        end
    end
end))
UI:track(RunService.Heartbeat:Connect(function(dt)
    local g = gliding
    if not g then return end
    local _, hum, root = parts()
    if not root then return stopGlide(false, "You died.") end
    if gameValue("towerRegenerating", false) or workspace:FindFirstChild("tower") ~= g.tower then
        return stopGlide(false, "A new round started.")
    end
    if hum.SeatPart then hum.Sit = false end
    local left, pos = g.speed * math.min(dt, 0.1), root.Position
    while left > 0 and g.points[g.next] do
        local to = g.points[g.next] - pos
        if to.Magnitude <= left then
            pos, left, g.next = g.points[g.next], left - to.Magnitude, g.next + 1
        else
            pos, left = pos + to.Unit * left, 0
        end
    end
    local target = g.points[g.next]
    local ahead = target and flat(target - pos)
    local look = ahead and ahead.Magnitude > 0.5 and ahead.Unit or flat(root.CFrame.LookVector)
    root.CFrame = look.Magnitude > 0.01 and CFrame.lookAt(pos, pos + look) or CFrame.new(pos)
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    if not target then stopGlide(true) end
end))
UI:onUnload(function() stopGlide(false, "closed") end)

-- === GOAL ===
local goal = tabGoal:addGroup("To the Top", true)
local climbSeconds, wonAt = 60, nil
local climb
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
local wonEvent = remotes and remotes:FindFirstChild("Game") and remotes.Game:FindFirstChild("playerWonEvent")
if wonEvent then
    UI:track(wonEvent.OnClientEvent:Connect(function(who) if who == LocalPlayer then wonAt = os.clock() end end))
end
local function pathLength(points, from)
    local sum = 0
    for _, p in ipairs(points) do
        sum += (p - from).Magnitude
        from = p
    end
    return sum
end
local function startClimb()
    local _, _, root = parts()
    if not root then return "Wait until you have spawned." end
    if root.Anchored or gameValue("towerRegenerating", false) then return "The next tower is still being built. Try again in a moment." end
    local list, tower = entrances()
    local carpet, wall = goalSteps(tower)
    if not carpet then return "The top of the tower isn't there yet. Try again in a moment." end
    local whole, points = {}, {}
    for _, e in ipairs(list) do
        table.insert(whole, e.at)
        if e.at.Y > root.Position.Y + 2 then table.insert(points, e.at) end
    end
    table.insert(whole, carpet) table.insert(whole, wall)
    if root.Position.Y < carpet.Y - 2 or #points > 0 then table.insert(points, carpet) end
    table.insert(points, wall)
    -- The chosen time is for the whole tower, so halfway up it takes about half as long
    local speed = math.max(pathLength(whole, whole[1]) / climbSeconds, 1)
    local need, left = pathLength(points, root.Position) / speed, gameValue("roundTimeout", 480) - gameValue("roundTime", 0)
    if need > left then UI:notify("It will be close", ("This takes %d seconds and the round has %d left."):format(need, math.max(left, 0)), "warning", 6) end
    local started = os.clock()
    glide(points, speed, function(ok, why)
        climb.set(false)
        UI:setStatus("Ready")
        if not ok then
            if why ~= "replaced" and why ~= "closed" and why ~= "stopped" then UI:notify("Climb stopped", why, "warning") end
            return
        end
        task.spawn(function() -- a win shows up as a message from the server
            local from = os.clock()
            while UI:isAlive() and os.clock() - from < 4 and not (wonAt and wonAt >= started) do task.wait(0.1) end
            if not UI:isAlive() then return end
            if wonAt and wonAt >= started then
                UI:notify("You made it", "The game counted your win.", "success", 6)
            elseif wonEvent then
                UI:notify("At the goal", "The game did not confirm the win. Walk against the glowing wall, or try a slower climb next round.", "warning", 10)
            end
        end)
    end)
    UI:setStatus("Climbing")
end
-- No flag on purpose: a saved "on" would start climbing every time the hub opens
climb = goal:addToggle("Climb to the Goal", "Takes you up section by section. Switch it off to stop.", false, function(on)
    if not on then return stopGlide(false, "stopped") end
    local why = startClimb()
    if why then
        UI:notify("Can't climb now", why, "warning")
        task.defer(function() climb.set(false) end)
    end
end)
goal:addSlider("Time to the Top", "Slower looks more like climbing. A few seconds is an easy way to get caught.", 5, 240, climbSeconds, function(v) climbSeconds = v end, { suffix = " s", flag = "climbSeconds" })
local function step(up)
    local _, _, root = parts()
    if not root or root.Anchored then return UI:notify("Not now", "Wait until you have spawned.", "warning") end
    local list = entrances()
    local y, to = root.Position.Y, nil
    if up then
        for _, e in ipairs(list) do
            if e.at.Y > y + 2 then to = e break end
        end
    else
        for i = #list, 1, -1 do
            if list[i].at.Y < y - 6 then to = list[i] break end
        end
    end
    if not to then return UI:notify(up and "This is the last section" or "This is the first section", up and "Use Climb to the Goal for the last bit." or "", "info") end
    if climb.get() then climb.set(false) end
    glide({ to.at }, math.max((to.at - root.Position).Magnitude / 1.5, 20), function(ok, why)
        UI:setStatus("Ready")
        if ok then
            UI:notify(to.name, "You are at the start of this section.", "success", 3)
        elseif why ~= "replaced" and why ~= "closed" then
            UI:notify("Stopped", why, "warning")
        end
    end)
end
goal:addButtonRow("One Section", "Stuck on a hard one? Skip just that.", {
    { text = "Back", callback = function() step(false) end },
    { text = "Next", style = "accent", callback = function() step(true) end },
})
goal:addKeybind("Next Section Key", "Skips one section when you press it.", nil, nil, function() step(true) end, "nextKey")

local now = tabGoal:addGroup("Right Now", true)
local stats = now:addStatGrid({
    { id = "section", label = "Section", value = "-" },
    { id = "height", label = "Height", value = "-" },
    { id = "time", label = "Time Left", value = "-" },
    { id = "coins", label = "Coins", value = "-" },
}, 2)
UI:loop(0.5, function()
    local _, _, root = parts()
    local list, tower = entrances()
    local section, height = "-", "-"
    if root and #list > 0 then
        local at = 0
        for i, e in ipairs(list) do
            if e.at.Y <= root.Position.Y + 2 then at = i end
        end
        section = ("%d of %d"):format(at, #list)
        local low, high = tower:FindFirstChild("bottom"), tower:FindFirstChild("top")
        if low and high and high.Value > low.Value then
            height = ("%d%%"):format(math.clamp((root.Position.Y - low.Value) / (high.Value - low.Value), 0, 1) * 100)
        end
    end
    local left = math.max(gameValue("roundTimeout", 0) - gameValue("roundTime", 0), 0)
    local data = ReplicatedStorage:FindFirstChild("data")
    local mine = data and data:FindFirstChild(tostring(LocalPlayer.UserId))
    local coins = mine and mine:FindFirstChild("coins")
    stats.setMany({ section = section, height = height, time = ("%d:%02d"):format(left // 60, left % 60), coins = coins and tostring(math.floor(coins.Value)) or "-" })
end)

-- === GEAR ===
-- full: what the skill tree gives when every skill of that gear is bought
local GEAR = {
    { id = "speed", title = "Speed Coil", desc = "Run faster while you hold it.", full = { ["Speed.speedMult"] = 3 } },
    { id = "gravity", title = "Gravity Coil", desc = "Jump higher and fall slower while you hold it.", full = { ["Gravity.gravityDecrease"] = 0.6, ["Gravity.jumpPowerIncrease"] = 12, ["MultiJump.multiJumpCount"] = 1 } },
    { id = "fusion", title = "Fusion Coil", desc = "Speed and Gravity Coil in one.", full = { ["Speed.speedMult"] = 2.5, ["Gravity.gravityDecrease"] = 0.55, ["Gravity.jumpPowerIncrease"] = 6 } },
    { id = "jump", title = "Jump Coil", desc = "Jump again in the air as often as you like while you hold it.", full = {} },
    { id = "hook", title = "Hook", desc = "Click a wall to swing to it.", full = { Range = 120, SwingForce = 950 } },
    { id = "trowel", title = "Trowel", desc = "Click to place a platform for a few seconds. Other players can't stand on it.", full = {} },
    { id = "hourglass", title = "Hourglass", desc = "Click to stop the moving parts, click again to let them go.", full = {} },
}
local wanted, copies, fullPower, takingAway = {}, {}, false, {}
local function findTool(id) -- one you have already, bought or copied
    for _, place in ipairs({ LocalPlayer.Character or false, LocalPlayer:FindFirstChildOfClass("Backpack") or false }) do
        local tool = place and place:FindFirstChild(id)
        if tool and tool:IsA("Tool") then return tool end
    end
end
local function takeAway(id)
    local tool = copies[id]
    copies[id] = nil
    if not tool or not tool.Parent then return end
    local _, hum = parts()
    takingAway[id] = true
    if hum and tool:IsDescendantOf(LocalPlayer.Character) then hum:UnequipTools() end -- its scripts put your speed and jump back
    task.delay(0.2, function()
        tool:Destroy()
        takingAway[id] = nil
    end)
end
local function give(item)
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if takingAway[item.id] or not backpack or not parts() or findTool(item.id) then return end
    local original = Gear and Gear:FindFirstChild(item.id)
    if not original then return false end
    local tool = original:Clone()
    if fullPower and next(item.full) then
        local skills = tool:FindFirstChild("activeSkills")
        if skills then skills:Destroy() end -- it would set the numbers back to the skills you own
        for path, value in pairs(item.full) do
            local obj = tool
            for name in path:gmatch("[^%.]+") do obj = obj and obj:FindFirstChild(name) end
            if obj then obj.Value = value end
        end
    end
    copies[item.id] = tool
    tool.Parent = backpack
    return true
end
local box = tabGear:addGroup("Free Gear", true)
box:addLabel("Switch on what you want in your hotbar. You keep it after you die. Only you see it, and it costs no coins.")
for _, item in ipairs(GEAR) do
    box:addToggle(item.title, item.desc, false, function(on)
        wanted[item.id] = on or nil
        if not on then return takeAway(item.id) end
        if give(item) == false then UI:notify("Not in the game", item.title .. " is gone from the game's files.", "warning") end
    end, "gear_" .. item.id)
end
local power = tabGear:addGroup("Strength", true)
power:addToggle("Fully Upgraded", "Coils and Hook as strong as with every skill. Off: as strong as the skills you own.", false, function(on)
    if fullPower == on then return end
    fullPower = on
    for _, item in ipairs(GEAR) do
        if next(item.full) then takeAway(item.id) end -- comes back by itself with the new strength
    end
end, "fullPower")
UI:loop(0.5, function()
    for _, item in ipairs(GEAR) do
        if wanted[item.id] then give(item) end
    end
end)
UI:onUnload(function()
    table.clear(wanted)
    for _, item in ipairs(GEAR) do takeAway(item.id) end
end)

-- === MOVEMENT ===
local walk = tabMove:addGroup("Speed and Jump", true)
local speedOn, speed, jumpsOn, jumps = false, 24, false, 1
local function holdsSpeedCoil(char) -- the coil sets the speed itself and would fight over it
    local tool = char:FindFirstChildOfClass("Tool")
    return tool ~= nil and tool:FindFirstChild("Speed") ~= nil
end
local function normalSpeed()
    local char, hum = parts()
    if hum and not holdsSpeedCoil(char) then hum.WalkSpeed = gameValue("globalSpeed", 16) end
end
walk:addToggle("Walk Speed", "Keeps your speed at the number below. Waits while you hold a Speed or Fusion Coil.", false, function(on)
    speedOn = on
    if not on then normalSpeed() end
end, "speedOn")
walk:addSlider("Speed", "Normal is 16.", 16, 100, speed, function(v) speed = v end, { flag = "speed", typeMax = 300 })
local extra = { value = nil, added = 0 } -- the game's own counter for jumps in the air, and what this hub added to it
local function setJumps()
    local char = LocalPlayer.Character
    local jumper = char and char:FindFirstChild("ExtraJumper")
    local value = jumper and jumper:FindFirstChild("multiJumpCount")
    if value ~= extra.value then extra.value, extra.added = value, 0 end
    local want = jumpsOn and jumps or 0
    if value and want ~= extra.added then
        value.Value += want - extra.added
        extra.added = want
    end
end
walk:addToggle("Jump in the Air", "Extra jumps before you land. Works together with the coils.", false, function(on)
    jumpsOn = on
    setJumps()
end, "jumpsOn")
walk:addSlider("Extra Jumps", "How many before you have to land.", 1, 20, jumps, function(v)
    jumps = v
    setJumps()
end, { flag = "jumps", typeMax = 9999 })
UI:loop(0.2, setJumps)
UI:track(RunService.Heartbeat:Connect(function()
    if not speedOn then return end
    local char, hum = parts()
    if hum and hum.WalkSpeed ~= speed and not holdsSpeedCoil(char) then hum.WalkSpeed = speed end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    speedOn, jumpsOn = false, false
    setJumps()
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
    if not flyOn or gliding then return stopFlying() end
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
    local char = noclip and not gliding and LocalPlayer.Character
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
tabMove:addGroup("Good to Know", true):addLabel("Right-click any switch to give it a key. The server sees where you are, so flying and big jumps upward can get you kicked or banned.")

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
tools:addButton("Default Hub", "Opens next to this one: player names through walls, auto-rejoin, staff alerts, FPS limit.", "Open", function()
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
UI:onUnload(function()
    if freezeOn then setFreeze(false) end
    freezeOn, safeOn = false, false
    protect()
end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
