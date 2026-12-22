-- Universal Hub, the default hub: general tools that work in most games. Made with Cool GUI.

local CoolGUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.10/library.lua"))()
local HUB_URL = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua"

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Universal Hub",
    subtitle     = "Any game",
    version      = "v1.0",
    glyph        = "U",
    configFolder = "UniversalHub",
    perPlace     = true, -- a speed that is fine in one game can get you kicked in another
})

-- === HELPERS ===
local function parts()
    local char = LocalPlayer.Character
    if not char then return nil end
    return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

local function moveTo(cf)
    local char, hum, root = parts()
    if not root then
        UI:notify("No character", "Wait until you have spawned.", "warning")
        return false
    end
    if hum and hum.SeatPart then hum.Sit = false end
    root.AssemblyLinearVelocity = Vector3.zero
    char:PivotTo(cf)
    return true
end

-- Changes properties while a switch is on and puts the old values back when it goes off
local function override()
    local old = {}
    local o = {}
    function o.set(obj, prop, value)
        if obj[prop] == value then return end
        old[obj] = old[obj] or {}
        if old[obj][prop] == nil then old[obj][prop] = obj[prop] end
        obj[prop] = value
    end
    function o.restore()
        for obj, props in pairs(old) do
            for prop, value in pairs(props) do pcall(function() obj[prop] = value end) end
        end
        table.clear(old)
    end
    UI:onUnload(o.restore)
    return o
end

UI:addHomeTab()
local catPlayer, catGame, catMisc = UI:addCategory("Player"), UI:addCategory("Game"), UI:addCategory("Misc")
local tabMove    = UI:addTab("Movement", catPlayer, { icon = "bolt" })
local tabPlayers = UI:addTab("Players", catGame, { icon = "users" })
local tabWorld   = UI:addTab("World", catGame, { icon = "globe" })
local tabServer  = UI:addTab("Server", catMisc, { icon = "server" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === MOVEMENT ===
local walk = tabMove:addGroup("Speed and Jump", true)
local speedOn, speed, jumpOn, jump, airJump = false, 32, false, 100, false
local speedKeep, jumpKeep = override(), override()
walk:addToggle("Walk Speed", "Keeps your speed at the number below.", false, function(on)
    speedOn = on
    if not on then speedKeep.restore() end
end, "speedOn")
walk:addSlider("Speed", "Most games start at 16.", 16, 300, speed, function(v) speed = v end, { flag = "speed" })
walk:addToggle("Jump Power", "Keeps your jump at the number below.", false, function(on)
    jumpOn = on
    if not on then jumpKeep.restore() end
end, "jumpOn")
walk:addSlider("Power", "Most games start at 50.", 50, 500, jump, function(v) jump = v end, { flag = "jump" })
walk:addToggle("Jump in the Air", "Jump again as often as you like.", false, function(on) airJump = on end, "airJump")

UI:track(RunService.Heartbeat:Connect(function()
    if not (speedOn or jumpOn) then return end
    local _, hum = parts()
    if not hum then return end
    if speedOn then speedKeep.set(hum, "WalkSpeed", speed) end
    if jumpOn then
        if hum.UseJumpPower then
            jumpKeep.set(hum, "JumpPower", jump)
        else -- the same jump, written as a height
            jumpKeep.set(hum, "JumpHeight", jump * jump / (2 * math.max(workspace.Gravity, 1)))
        end
    end
end))
UI:track(UserInputService.JumpRequest:Connect(function()
    if not airJump then return end
    local _, hum = parts()
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end))

local air = tabMove:addGroup("Fly and Noclip", true)
local flyOn, flySpeed, flying = false, 60, nil
local function stopFlying()
    if not flying then return end
    local f = flying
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
local function flyDirection(cam, hum)
    local ahead, side, up = 0, 0, 0
    if not UserInputService:GetFocusedTextBox() then
        ahead = (down("W") and 1 or 0) - (down("S") and 1 or 0)
        side = (down("D") and 1 or 0) - (down("A") and 1 or 0)
        up = ((down("Space") or down("E")) and 1 or 0) - ((down("LeftControl") or down("Q")) and 1 or 0)
    end
    local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
    if ahead == 0 and side == 0 and hum.MoveDirection.Magnitude > 0.05 then -- thumbstick on a phone or controller
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude > 0.01 then ahead = hum.MoveDirection:Dot(flat.Unit) end
        side = hum.MoveDirection:Dot(right)
    end
    local dir = look * ahead + right * side + Vector3.yAxis * up
    return dir.Magnitude > 1 and dir.Unit or dir
end
air:addToggle("Fly", "WASD to steer, Space or E up, Ctrl or Q down.", false, function(on)
    flyOn = on
    if not on then stopFlying() end
end, "fly")
air:addSlider("Fly Speed", "Studs per second.", 10, 400, flySpeed, function(v) flySpeed = v end, { flag = "flySpeed" })
UI:track(RunService.RenderStepped:Connect(function()
    if not flyOn then return end
    local _, hum, root = parts()
    local cam = workspace.CurrentCamera
    if not (hum and root and cam) or hum.Health <= 0 then return stopFlying() end
    if flying and (flying.root ~= root or not flying.push.Parent) then stopFlying() end
    if not flying then startFlying(hum, root) end
    hum.PlatformStand = true
    flying.push.VectorVelocity = flyDirection(cam, hum) * flySpeed
    flying.turn.CFrame = cam.CFrame.Rotation
end))
UI:onUnload(stopFlying)

local noclip, clipKeep = false, override()
air:addToggle("Noclip", "Walk through walls.", false, function(on)
    noclip = on
    if not on then clipKeep.restore() end
end, "noclip")
UI:track(RunService.Stepped:Connect(function()
    local char = noclip and LocalPlayer.Character
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then clipKeep.set(part, "CanCollide", false) end
    end
end))
tabMove:addGroup("Good to Know", true):addLabel("Right-click any switch to give it a key. Some games check for speed and flying, and can kick or ban you for it.")

-- === PLAYERS ===
local esp = tabPlayers:addGroup("See Players", true)
local espOn, espOutline, espTeam, espRange, espColor = false, true, true, 2000, Color3.fromRGB(110, 162, 255)
local tags, espHolder = {}, nil
local function dropTag(plr)
    local t = tags[plr]
    if not t then return end
    tags[plr] = nil
    t.board:Destroy()
    t.glow:Destroy()
end
local function clearTags()
    for plr in pairs(tags) do dropTag(plr) end
end
local function makeTag(plr)
    espHolder = espHolder or Instance.new("Folder")
    espHolder.Name, espHolder.Parent = "UniversalHubESP", UI.ScreenGui
    local board = Instance.new("BillboardGui")
    board.AlwaysOnTop, board.Size, board.StudsOffset = true, UDim2.fromOffset(200, 34), Vector3.new(0, 3.2, 0)
    local text = Instance.new("TextLabel")
    text.BackgroundTransparency, text.Size, text.Font, text.TextSize = 1, UDim2.fromScale(1, 1), Enum.Font.GothamMedium, 13
    text.TextStrokeTransparency, text.TextYAlignment = 0.4, Enum.TextYAlignment.Bottom
    text.Parent = board
    local glow = Instance.new("Highlight")
    glow.FillTransparency, glow.OutlineTransparency, glow.DepthMode = 0.75, 0, Enum.HighlightDepthMode.AlwaysOnTop
    board.Parent, glow.Parent = espHolder, espHolder
    tags[plr] = { board = board, text = text, glow = glow }
    return tags[plr]
end
local function drawTags()
    local _, _, me = parts()
    local cam = workspace.CurrentCamera
    local from = me and me.Position or (cam and cam.CFrame.Position)
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr ~= LocalPlayer and plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local away = root and from and (root.Position - from).Magnitude
        if away and away <= espRange then
            local hum = char:FindFirstChildOfClass("Humanoid")
            local t = tags[plr] or makeTag(plr)
            local color = espTeam and plr.Team and plr.TeamColor.Color or espColor
            local health = hum and hum.MaxHealth > 0 and math.floor(hum.Health / hum.MaxHealth * 100 + 0.5) or 0
            t.board.Adornee, t.text.TextColor3 = root, color
            t.text.Text = ("%s\n%d studs · %d%%"):format(plr.DisplayName, away, health)
            t.glow.Adornee, t.glow.Enabled = char, espOutline
            t.glow.FillColor, t.glow.OutlineColor = color, color
        else
            dropTag(plr)
        end
    end
end
esp:addToggle("Show Players", "Name, distance and health through walls.", false, function(on)
    espOn = on
    if on then drawTags() else clearTags() end
end, "esp")
esp:addToggle("Outline", "Glow around each player.", true, function(on) espOutline = on end, "espOutline")
esp:addToggle("Team Colors", "Uses your color below when a game has no teams.", true, function(on) espTeam = on end, "espTeam")
esp:addColorPicker("Color", "For players without a team.", espColor, function(c) espColor = c end, "espColor")
esp:addSlider("Range", "Hides players farther away.", 100, 10000, espRange, function(v) espRange = v end, { step = 100, suffix = " studs", flag = "espRange" })
UI:loop(0.15, function() if espOn then drawTags() end end)
UI:track(Players.PlayerRemoving:Connect(dropTag))
UI:onUnload(clearTags)

local pick = tabPlayers:addGroup("One Player", true)
local target, watching
pick:addPlayerDropdown("Player", "Choose who the buttons below are for.", { excludeSelf = true, includeNone = true }, function(plr) target = plr end)
local function targetPart()
    local char = target and target.Parent and target.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then UI:notify("No player", target and "That player has no character right now." or "Choose a player first.", "warning") end
    return root, char
end
pick:addButton("Go to Player", "Puts you right behind them.", "Go", function()
    local root = targetPart()
    if root then moveTo(root.CFrame * CFrame.new(0, 0, 4)) end
end, "accent")
local function stopWatching()
    if not watching then return end
    watching = nil
    local _, hum = parts()
    if hum and workspace.CurrentCamera then workspace.CurrentCamera.CameraSubject = hum end
end
pick:addButtonRow("Watch", "Your camera follows them. You stay where you are.", {
    { text = "Watch", style = "accent", callback = function() if targetPart() then watching = target end end },
    { text = "Stop", callback = stopWatching },
})
UI:loop(0.5, function()
    if not watching then return end
    if not watching.Parent then return stopWatching() end
    local hum = watching.Character and watching.Character:FindFirstChildOfClass("Humanoid")
    local cam = workspace.CurrentCamera
    if hum and cam and cam.CameraSubject ~= hum then cam.CameraSubject = hum end
end)
UI:onUnload(stopWatching)

-- === WORLD ===
local places = tabWorld:addGroup("Places", true)
local spots, spotNames, spotList = {}, { "No places saved" }, nil
local function chosenSpot() return spots[spotList.get()] end
spotList = places:addDropdown("Saved Place", "Kept until you leave the game.", spotNames, 1, function() end)
places:addButtonRow("Places", "Save where you stand and go back later.", {
    { text = "Save", style = "success", callback = function()
        local _, _, root = parts()
        if not root then return UI:notify("No character", "Wait until you have spawned.", "warning") end
        local here = root.CFrame
        UI:prompt("Name this place", "Name", function(name)
            name = name:match("^%s*(.-)%s*$")
            if name == "" then return end
            if not next(spots) then table.clear(spotNames) end
            if not spots[name] then table.insert(spotNames, name) end
            spots[name] = here
            spotList.setOptions(spotNames, table.find(spotNames, name))
        end, { defaultText = "Place " .. (next(spots) and #spotNames + 1 or 1) })
    end },
    { text = "Go", style = "accent", callback = function()
        local cf = chosenSpot()
        if cf then moveTo(cf) else UI:notify("No place saved", "Press Save first.", "warning") end
    end },
})
local clickGo = false
places:addToggle("Ctrl + Click to Go", "Hold Ctrl and click where you want to be.", false, function(on) clickGo = on end, "clickGo")
UI:track(UserInputService.InputBegan:Connect(function(input, used)
    if used or not clickGo or input.UserInputType ~= Enum.UserInputType.MouseButton1 or not down("LeftControl") then return end
    local cam, char = workspace.CurrentCamera, LocalPlayer.Character
    local pos = UserInputService:GetMouseLocation()
    local ray = cam:ViewportPointToRay(pos.X, pos.Y)
    local params = RaycastParams.new()
    params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { char }
    local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
    local _, _, root = parts()
    if hit and root then moveTo(root.CFrame.Rotation + hit.Position + Vector3.new(0, 3.5, 0)) end
end))

local view = tabWorld:addGroup("View", true)
local bright, noFog, fovOn, fov = false, false, false, 90
local lightKeep, fogKeep, fovKeep = override(), override(), override()
view:addToggle("Full Bright", "No shadows, always daylight.", false, function(on)
    bright = on
    if not on then lightKeep.restore() end
end, "fullBright")
view:addToggle("No Fog", "See all the way to the edge of the map.", false, function(on)
    noFog = on
    if not on then fogKeep.restore() end
end, "noFog")
view:addToggle("Field of View", "Keeps your view as wide as the number below.", false, function(on)
    fovOn = on
    if not on then fovKeep.restore() end
end, "fovOn")
view:addSlider("Width", "Roblox starts at 70.", 40, 120, fov, function(v) fov = v end, { flag = "fov" })
UI:track(RunService.RenderStepped:Connect(function()
    if bright then
        lightKeep.set(Lighting, "Brightness", 2)
        lightKeep.set(Lighting, "ClockTime", 14)
        lightKeep.set(Lighting, "GlobalShadows", false)
        lightKeep.set(Lighting, "OutdoorAmbient", Color3.fromRGB(150, 150, 150))
        lightKeep.set(Lighting, "Ambient", Color3.fromRGB(150, 150, 150))
    end
    if noFog then
        fogKeep.set(Lighting, "FogEnd", 1e6)
        local haze = Lighting:FindFirstChildOfClass("Atmosphere")
        if haze then fogKeep.set(haze, "Density", 0) end
    end
    local cam = workspace.CurrentCamera
    if fovOn and cam then fovKeep.set(cam, "FieldOfView", fov) end
end))

-- === SERVER ===
local stay = tabServer:addGroup("Stay Connected", true)
local antiAfk = true
stay:addToggle("Anti-AFK", "Roblox won't kick you for standing still.", true, function(on) antiAfk = on end, "antiAfk")
UI:track(LocalPlayer.Idled:Connect(function()
    if not antiAfk then return end
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
end))
local reload = false
stay:addToggle("Start Again After a Hop", "Turn on if this hub is not in your executor's AutoExec folder.", false, function(on) reload = on end, "reload")

local servers = tabServer:addGroup("Servers", true)
local function travel(how, opts)
    local ok, src = pcall(function() return game:HttpGet("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.10/addons/serverhop.lua") end)
    local fn = ok and loadstring(src)
    if not fn then return UI:notify("Could not hop", "The hop helper did not download. Try again.", "danger") end
    opts.autoExecUrl = reload and HUB_URL or nil
    UI:notify("Leaving", how == "rejoin" and "Joining this server again..." or "Looking for a server...", "info")
    local went, why = fn()[how](opts)
    if not went then UI:notify("Could not hop", tostring(why), "danger") end
end
servers:addButtonRow("Join Another Server", "Quiet has the fewest players.", {
    { text = "Quiet", style = "accent", callback = function() travel("hop", { sort = "smallest" }) end },
    { text = "Random", callback = function() travel("hop", { sort = "random" }) end },
})
servers:addButton("Join This Server Again", "Fixes most stuck games.", "Rejoin", function() travel("rejoin", {}) end)
UI:track(TeleportService.TeleportInitFailed:Connect(function(plr, _, message)
    if plr == LocalPlayer then UI:notify("Could not hop", tostring(message), "danger") end
end))

local about = tabServer:addGroup("This Game", true)
local gameName
local function lineForHub()
    if not gameName then
        local ok, info = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end)
        gameName = ok and type(info) == "table" and info.Name or "Game " .. game.GameId
    end
    return ("[%d] = { name = %q, url = \"\" },"):format(game.GameId, (gameName:gsub("[%c]", " ")))
end
about:addCopyRow("Copy Line for hub.lua", "Paste it into the list of games to give this game its own hub.", lineForHub, "Copy")
about:addCopyRow("Copy Server ID", "Lets a friend find this exact server.", function() return game.JobId end, "Copy")

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
