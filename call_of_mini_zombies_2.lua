-- Call of Mini Zombies 2 hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and a live match:
--   Damage: your game only tells the server which gun hit which body part. The server looks up the damage itself.
--   Gun stats: every gun has a WeaponStatsSnapshot attribute (JSON). The gun reloads its settings when that changes,
--     so the gun mods here change it on your side only. A change by the server is picked up as the new starting point.
--   Shots: all of them go through ProjectileHandler.SimulateProjectile, which is where the aim help turns them.
--   What the server refuses, tried in a live match with an RPG-7 (2026-12-22), so don't build these again:
--     the same hit sent more than once (one bullet hurts a zombie once), an extra bullet in a shot (the whole shot is
--     refused), shots without ammo (no damage), and a faster reload (it takes its own time). Spare ammo is endless already.
--     An explosion of 80 studs instead of 10 hurt a zombie 12 studs away, but none of the 15 at 21 to 56 studs.
--     Shooting faster: with a Gatling the server took about 13.5 hits per second at 1x, 1.5x, 2x, 3x and 5x alike.
--     One bullet through several zombies (PenetrationAmount): never more hits counted than bullets.
--     Bullets through walls (PenetrationType): 0 of 14 counted through glass and pipes, 191 of 197 in the open.
--     Standing on nothing: 15 studs up nothing hurt you, but the server put you down after 6 to 9 seconds.
--   What does count: the head. HeadshotMultiplier is 2 on many guns.
--   Zombies: models with a ZombieId, bosses have IsBoss. You see a copy of them in workspace.ClientZombieVisuals.
-- Against other players (VS) the gun mods and aim help pause: they are for zombies.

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
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Call of Mini Zombies 2",
    subtitle     = "Gun mods, aim and zombie ESP",
    version      = "v1.6",
    glyph        = "Z",
    theme        = "obsidian",
    configFolder = "CallOfMiniZombies2",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabGuns = UI:addTab("Guns", catMain, { icon = "bolt" })
local tabAim = UI:addTab("Aim", catMain, { icon = "target" })
local tabSee = UI:addTab("Zombies", catWorld, { icon = "eye" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === HELPERS ===
local function parts() -- only while you are alive
    local char = LocalPlayer.Character
    local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root) or hum.Health <= 0 then return nil end
    return char, hum, root
end
local function gunInHand()
    local char = parts()
    local tool = char and char:FindFirstChildOfClass("Tool")
    return tool and tool:FindFirstChild("GunClient") and tool:FindFirstChild("Setting") and tool or nil
end
local function module(...) -- one of the game's own modules
    local at = ReplicatedStorage
    for _, name in ipairs({ ... }) do at = at and at:FindFirstChild(name) end
    local ok, got = pcall(function() return at and require(at) end)
    return ok and type(got) == "table" and got or nil
end
local function short(n)
    if n >= 1e6 then return ("%.1fM"):format(n / 1e6) elseif n >= 1e4 then return ("%.1fK"):format(n / 1e3) end
    return ("%d"):format(n + 0.5)
end
local versus = false -- someone here is on another team
local function checkVersus()
    local was = versus
    versus = false
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Team and LocalPlayer.Team and plr.Team ~= LocalPlayer.Team then versus = true end
    end
    if versus and not was then UI:notify("Playing against people", "Gun mods and aim help are paused in this match.", "info", 6) end
end

-- === ZOMBIES ===
local humans, watched = {}, {}
local function watch(folder)
    if not folder or watched[folder] then return end
    watched[folder] = true
    local function add(obj) if obj:IsA("Humanoid") then humans[obj] = true end end
    for _, obj in ipairs(folder:GetDescendants()) do add(obj) end
    UI:track(folder.DescendantAdded:Connect(add))
    UI:track(folder.DescendantRemoving:Connect(function(obj) humans[obj] = nil end))
end
local function watchAll()
    watch(workspace:FindFirstChild("CURRENT_MAP"))
    watch(workspace:FindFirstChild("ZombiesIngame"))
end
watchAll()
-- Crates have a Humanoid too, but no ZombieId
local function isZombie(model)
    return model ~= nil and (model:GetAttribute("ZombieId") ~= nil or model:GetAttribute("IsBoss") == true or model:GetAttribute("BossId") ~= nil)
end
local zombies = {} -- { model, hum, root, boss }
local function readZombies()
    local list = {}
    for hum in pairs(humans) do
        local model = hum.Parent
        local root = model and hum.Health > 0 and model:FindFirstChild("HumanoidRootPart")
        if root and isZombie(model) and model:GetAttribute("Alive") ~= false then
            table.insert(list, { model = model, hum = hum, root = root, boss = model:GetAttribute("IsBoss") == true or model:GetAttribute("BossId") ~= nil })
        end
    end
    zombies = list
end

-- === GUN MODS ===
local mods = { recoil = false, spread = false, blastOn = false, blast = 2 }
local guns = {} -- settings module -> { orig = what the server gave, mine = what we wrote, key = the mods it was made with }
local function modKey()
    if versus then return "" end
    return (mods.recoil and "r" or "") .. (mods.spread and "s" or "")
        .. (mods.blastOn and "b" .. mods.blast or "")
end
local function changed(setting, orig)
    local ok, stats = pcall(function() return HttpService:JSONDecode(orig or "{}") end)
    local good, base = pcall(require, setting)
    if not (ok and good and type(stats) == "table" and type(base) == "table") then return nil end
    local function scale(name, by, most)
        local v = stats[name]
        if v == nil then v = base[name] end
        if type(v) == "number" and v > 0 and v < math.huge then stats[name] = math.min(v * by, most or math.huge) end
    end
    if mods.recoil then stats.Recoil, stats.CameraRecoilingEnabled = 0, false end
    if mods.spread then stats.Spread, stats.MaxSpread, stats.IncreaseSpreadOnFire = 0, 0, false end
    if mods.blastOn then scale("ExplosionRadius", mods.blast, 100) end -- Roblox stops at 100
    return HttpService:JSONEncode(stats)
end
local ATTR = "WeaponStatsSnapshot"
local function applyTo(setting)
    local gun, now = guns[setting], setting:GetAttribute(ATTR)
    if not gun then
        gun = { orig = now, key = "" }
        guns[setting] = gun
    elseif gun.key ~= "" and now ~= gun.mine then -- the server sent new stats, such as an upgrade
        gun.orig, gun.key = now, ""
    elseif gun.key == "" then
        gun.orig = now
    end
    local key = modKey()
    if key == gun.key then return end
    local text = gun.orig
    if key ~= "" then
        text = changed(setting, gun.orig)
        if not text then return end
    end
    gun.key, gun.mine = key, text
    if text ~= now then setting:SetAttribute(ATTR, text) end
end
local function applyGuns()
    for setting in pairs(guns) do
        if not setting.Parent then guns[setting] = nil end -- destroyed. A gun that is only put away keeps its entry
    end
    for _, place in ipairs({ LocalPlayer.Character or false, LocalPlayer:FindFirstChildOfClass("Backpack") or false }) do
        for _, tool in ipairs(place and place:GetChildren() or {}) do
            local settings = tool:IsA("Tool") and tool:FindFirstChild("Setting")
            for _, setting in ipairs(settings and settings:GetChildren() or {}) do
                if setting:IsA("ModuleScript") and tonumber(setting.Name) then applyTo(setting) end
            end
        end
    end
end
UI:onUnload(function()
    for setting, gun in pairs(guns) do
        if gun.key ~= "" and setting:GetAttribute(ATTR) == gun.mine then pcall(function() setting:SetAttribute(ATTR, gun.orig) end) end
    end
    table.clear(guns)
end)
local function mod(name) return function(v)
    mods[name] = v
    applyGuns()
end end

local info = tabGuns:addGroup("What the Server Says", true)
local stats = info:addStatGrid({
    { id = "hit", label = "Last Hit", value = "-" },
    { id = "dps", label = "Damage per Second", value = "-" },
    { id = "left", label = "Zombies", value = "-" },
    { id = "boss", label = "Boss Health", value = "-" },
}, 2)
info:addLabel("The server sends this damage back, so it is real. If a mod doesn't raise Damage per Second, the server is ignoring it.")
local fire = tabGuns:addGroup("Gun Mods", true)
fire:addToggle("No Recoil", "Your view stays still when you shoot.", false, mod("recoil"), "noRecoil")
fire:addToggle("No Spread", "Every bullet goes where you aim.", false, mod("spread"), "noSpread")
fire:addToggle("Bigger Explosions", "For rocket and grenade guns. A small gain at most.", false, mod("blastOn"), "blastOn")
fire:addSlider("Explosion Size", "More than 2x does nothing: the server skips zombies that far away.", 1, 2, mods.blast, mod("blast"), { step = 0.1, suffix = "x", flag = "blast" })
local hits, lastHit = {}, nil
local feedback = ReplicatedStorage:FindFirstChild("Remotes")
feedback = feedback and feedback:FindFirstChild("DamageFeedback")
if feedback then
    UI:track(feedback.OnClientEvent:Connect(function(_, _, damage)
        damage = tonumber(damage)
        if not damage or damage <= 0 then return end
        lastHit = damage
        table.insert(hits, { os.clock(), damage })
    end))
end
local function perSecond() -- over the last 5 seconds
    local sum, now = 0, os.clock()
    while hits[1] and now - hits[1][1] > 5 do table.remove(hits, 1) end
    for _, hit in ipairs(hits) do sum += hit[2] end
    return sum / 5
end

-- === AIM ===
local aimOn, aimWidth, aimRange, headOn, autoOn, autoRange, pressing = false, 12, 200, true, false, 80, nil
local autoBoss, waitUp, headOnly = false, true, false
local function isUp(zombie) -- it can't be hurt while it climbs out of the ground
    local state = zombie.model:GetAttribute("VisualState")
    return not waitUp or (state ~= "Spawn" and state ~= "Underground")
end
local sight = RaycastParams.new()
sight.FilterType, sight.IgnoreWater = Enum.RaycastFilterType.Exclude, true
-- Can you hit it from here? Also returns the part a bullet would hit first, which may belong to a zombie in front of it
local function canSee(from, zombie, at)
    local skip = { workspace.CurrentCamera }
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then table.insert(skip, plr.Character) end
    end
    for _, name in ipairs({ "ClientZombieVisuals", "ClientZombieProjectiles", "ClientZombieEffects", "ActiveAbilities" }) do
        local folder = workspace:FindFirstChild(name)
        if folder then table.insert(skip, folder) end
    end
    for _ = 1, 6 do
        sight.FilterDescendantsInstances = skip
        local hit = workspace:Raycast(from, at - from, sight)
        if not hit then return true end
        local model = hit.Instance:FindFirstAncestorOfClass("Model")
        if hit.Instance:IsDescendantOf(zombie.model) or isZombie(model) then return true, hit.Instance end
        if hit.Instance.Transparency < 1 then return false end
        table.insert(skip, hit.Instance) -- invisible walls
    end
    return false
end
-- A bit above the middle of a head: the body reaches up into its lower half
local function headSpot(part)
    return part.Name == "Head" and part.Position + Vector3.new(0, part.Size.Y * 0.2, 0) or part.Position
end
-- The best zombie from a point. ahead = only close to this direction, otherwise the nearest one
local function pick(from, range, ahead, head, bossOnly)
    local found = {}
    for _, z in ipairs(zombies) do
        if z.root.Parent and z.hum.Health > 0 and isUp(z) and (z.boss or not bossOnly) then
            local part = head and z.model:FindFirstChild("Head") or z.root
            local way = part.Position - from
            local away = way.Magnitude
            if head and headOnly and part.Name ~= "Head" then away = math.huge end
            if away > 0.5 and away <= range then
                local score = away
                if ahead then
                    score = math.deg(math.acos(math.clamp(way.Unit:Dot(ahead), -1, 1)))
                    if score > aimWidth then score = nil end
                end
                if score then table.insert(found, { z = z, part = part, score = score }) end
            end
        end
    end
    table.sort(found, function(a, b) return a.score < b.score end)
    local second -- no head is free: shoot the first one anyway
    for i = 1, math.min(#found, 6) do
        local f = found[i]
        local seen, first = canSee(from, f.z, headSpot(f.part))
        if seen and (not head or f.part.Name ~= "Head" or first == nil or first == f.part) then return f.z, f.part end
        if seen and not second then second = f end
    end
    if second and not (head and headOnly) then return second.z, second.part end
    return nil
end
local function gunNumbers(tool, name)
    local settings = tool:FindFirstChild("Setting")
    local setting = settings and settings:FindFirstChild(tostring(name or "1"))
    local ok, base = pcall(function() return setting and require(setting) end)
    return ok and type(base) == "table" and base or {}
end
-- Slow rockets and falling grenades need to go where the zombie will be
local function leadTo(from, z, part, gun)
    local at, speed = headSpot(part), tonumber(gun.BulletSpeed) or 2000
    if speed <= 0 or speed >= 1500 then return at end
    local t = math.min((at - from).Magnitude / speed, 1.5)
    at += z.root.AssemblyLinearVelocity * t
    if typeof(gun.Acceleration) == "Vector3" then at -= gun.Acceleration * (0.5 * t * t) end
    return at
end
local function aimShots(tool, shots, muzzle, misc)
    if versus or not (aimOn or pressing) or tool ~= gunInHand() then return shots, misc end
    local from = muzzle.WorldPosition
    local gun = gunNumbers(tool, misc.ModuleName)
    local head = (headOn or headOnly) and not gun.ExplosiveEnabled
    local middle = typeof(misc.MousePosition) == "Vector3" and (misc.MousePosition - from).Unit or shots[1][1]
    local bossFirst = pressing and autoBoss
    if head and aimOn and not bossFirst then -- your own shot already hits a head: leave it
        sight.FilterDescendantsInstances = { LocalPlayer.Character, workspace.CurrentCamera, workspace:FindFirstChild("ClientZombieVisuals") }
        local hit = workspace:Raycast(from, middle * aimRange, sight)
        if hit and hit.Instance.Name == "Head" and isZombie(hit.Instance:FindFirstAncestorOfClass("Model")) then return shots, misc end
    end
    local z, part
    if bossFirst then z, part = pick(from, autoRange, nil, head, true) end
    if not z and aimOn then z, part = pick(from, aimRange, middle, head) end
    if not z and pressing then z, part = pick(from, autoRange, nil, head, autoBoss) end
    if not z then return shots, misc end
    local at = leadTo(from, z, part, gun)
    local dir, turned = (at - from).Unit, {}
    for i, shot in ipairs(shots) do
        turned[i] = table.clone(shot)
        turned[i][1] = (dir + (shot[1] - middle)).Unit -- keeps the spread of a shotgun
    end
    misc = table.clone(misc)
    misc.MousePosition = at
    return turned, misc
end
local handler, realShoot, myShoot = nil, nil, nil
local function hookShots()
    if handler then return true end
    local got = module("Modules", "ProjectileHandler")
    if not got or type(got.SimulateProjectile) ~= "function" or table.isfrozen(got) then return false end
    handler, realShoot = got, got.SimulateProjectile
    myShoot = function(self, tool, handle, shots, muzzle, flash, misc, own, ...)
        if own then
            local ok, newShots, newMisc = pcall(aimShots, tool, shots, muzzle, misc)
            if ok then shots, misc = newShots, newMisc end
        end
        return realShoot(self, tool, handle, shots, muzzle, flash, misc, own, ...)
    end
    handler.SimulateProjectile = myShoot
    return true
end
UI:onUnload(function()
    aimOn, autoOn = false, false
    if handler and handler.SimulateProjectile == myShoot then handler.SimulateProjectile = realShoot end
end)
local function needShots(on)
    if on and not hookShots() then UI:notify("Aim doesn't work here", "The game's shooting code was not found. It may have changed.", "warning") end
end
local aimBox = tabAim:addGroup("Aim at Zombies", true)
local circleOn, circle = false, nil
aimBox:addToggle("Aim at Zombies", "Your shots turn to the zombie closest to your crosshair. Not for beam guns.", false, function(on)
    aimOn = on
    needShots(on)
end, "aim")
aimBox:addSlider("Aim Width", "How far from your crosshair a zombie may be.", 2, 60, aimWidth, function(v) aimWidth = v end, { suffix = "°", flag = "aimWidth" })
aimBox:addToggle("Show Aim Width", "A circle around your crosshair. Zombies outside it are left alone.", false, function(on) circleOn = on end, "aimCircle")
UI:track(RunService.RenderStepped:Connect(function()
    local cam = workspace.CurrentCamera
    if not (circleOn and aimOn and not versus and cam and gunInHand()) then
        if circle then circle.Visible = false end
        return
    end
    if not circle then
        circle = Instance.new("Frame")
        circle.Name, circle.AnchorPoint, circle.BackgroundTransparency, circle.ZIndex = "AimCircle", Vector2.new(0.5, 0.5), 1, 0
        local round, line = Instance.new("UICorner"), Instance.new("UIStroke")
        round.CornerRadius, round.Parent = UDim.new(0.5, 0), circle
        line.Color, line.Thickness, line.Transparency, line.Parent = Color3.new(1, 1, 1), 1.5, 0.4, circle
        circle.Parent = UI.ScreenGui
    end
    -- the angle of Aim Width, as a distance on the screen. The gun hangs beside the camera, so close by it is not exact
    local radius = math.tan(math.rad(aimWidth)) / math.tan(math.rad(cam.FieldOfView / 2)) * cam.ViewportSize.Y / 2
    local at = UserInputService:GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
    circle.Position, circle.Size, circle.Visible = UDim2.fromOffset(at.X, at.Y), UDim2.fromOffset(radius * 2, radius * 2), true
end))
aimBox:addSlider("Aim Distance", "Farther zombies are left alone.", 20, 500, aimRange, function(v) aimRange = v end, { suffix = " studs", flag = "aimRange" })
aimBox:addToggle("Aim for the Head", "Many guns do double damage there. Explosive guns always aim at the body.", true, function(on) headOn = on end, "aimHead")
aimBox:addToggle("Only Headshots", "Never aims at a body, and Auto Shoot waits for a free head. Not for explosive guns.", false, function(on) headOnly = on end, "headOnly")
aimBox:addToggle("Wait Until They Stand", "Skips zombies that are still climbing out of the ground. Also for Auto Shoot.", true, function(on) waitUp = on end, "waitUp")
local autoBox = tabAim:addGroup("Auto Shoot", true)
local function press(signal)
    local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    gui = gui and gui:FindFirstChild("GunGUI")
    local button = gui and gui:FindFirstChild("FireButton", true)
    if button then firesignal(button[signal]) end
    return button ~= nil
end
local pressedAt = 0
local function letGo()
    if not pressing then return end
    pressing = nil
    if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then press("MouseButton1Up") end
end
local function checkAuto()
    local tool = autoOn and not versus and gunInHand()
    local char = tool and parts()
    local head = char and char:FindFirstChild("Head")
    local from, onlyHead = head and head.Position, false
    if from and headOnly and not gunNumbers(tool).ExplosiveEnabled then -- judged from the gun, or the shot could still find no head
        local muzzle = tool:FindFirstChild("GunFirePoint1", true)
        from, onlyHead = muzzle and muzzle:IsA("Attachment") and muzzle.WorldPosition or from, true
    end
    if not (from and pick(from, autoRange, nil, onlyHead, autoBoss)) then return letGo() end
    if pressing == tool and os.clock() - pressedAt < 0.5 then return end -- again now and then, to go on after a reload
    if press("MouseButton1Down") then pressing, pressedAt = tool, os.clock() end
end
autoBox:addToggle("Auto Shoot", "Shoots the nearest zombie you have a clear line to, all around you.", false, function(on)
    if on and type(firesignal) ~= "function" then return UI:notify("Not possible here", "Your executor has no firesignal.", "warning") end
    autoOn = on
    needShots(on)
    if not on then letGo() end
end, "auto")
autoBox:addToggle("Only Bosses", "Leaves the normal zombies alone.", false, function(on) autoBoss = on end, "autoBoss")
autoBox:addSlider("Distance", "Shoots at zombies closer than this.", 10, 300, autoRange, function(v) autoRange = v end, { suffix = " studs", flag = "autoRange" })
UI:onUnload(letGo)

-- === ZOMBIE ESP ===
local espOn, espGlow, espRange, espBossOnly = false, true, 300, false
local RED, GOLD = Color3.fromRGB(255, 90, 80), Color3.fromRGB(255, 200, 60)
local tags, holder = {}, nil
local function dropTag(model)
    local t = tags[model]
    if not t then return end
    tags[model] = nil
    t.board:Destroy()
    t.glow:Destroy()
end
local function makeTag(model)
    if not holder then
        holder = Instance.new("Folder")
        holder.Name, holder.Parent = "ZombieTags", UI.ScreenGui
    end
    local board = Instance.new("BillboardGui")
    board.Size, board.StudsOffset, board.AlwaysOnTop = UDim2.fromOffset(180, 34), Vector3.new(0, 3.2, 0), true
    local text = Instance.new("TextLabel")
    text.Size, text.BackgroundTransparency = UDim2.fromScale(1, 1), 1
    text.Font, text.TextSize, text.TextStrokeTransparency, text.RichText = Enum.Font.GothamBold, 12, 0.4, true
    text.Parent = board
    local glow = Instance.new("Highlight")
    glow.FillTransparency, glow.OutlineTransparency, glow.DepthMode = 0.75, 0, Enum.HighlightDepthMode.AlwaysOnTop
    board.Parent, glow.Parent = holder, holder
    tags[model] = { board = board, text = text, glow = glow }
    return tags[model]
end
local GLOWS = 25 -- Roblox shows about 31 highlights at a time
local function drawZombies()
    local cam, keep, list = workspace.CurrentCamera, {}, {}
    local from = cam and cam.CFrame.Position or Vector3.zero
    for _, z in ipairs(espOn and zombies or {}) do
        if z.root.Parent and (z.boss or not espBossOnly) then
            local away = (z.root.Position - from).Magnitude
            if z.boss or away <= espRange then table.insert(list, { z = z, away = away, order = z.boss and 0 or away }) end
        end
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    local looks, visuals = {}, #list > 0 and workspace:FindFirstChild("ClientZombieVisuals") -- the real zombies are invisible, these are what you see
    for _, v in ipairs(visuals and visuals:GetChildren() or {}) do
        local id = v.Name:match("([^_]+)$")
        if id then looks[id] = v end
    end
    for i, item in ipairs(list) do
        if i > 40 then break end
        local z, model = item.z, item.z.model
        local t, color = tags[model] or makeTag(model), item.z.boss and GOLD or RED
        keep[model] = true
        local id = model:GetAttribute("ZombieId") or model:GetAttribute("BossId")
        local name = z.boss and (model:GetAttribute("BossType") or "Boss") or model:GetAttribute("ZombieType") or model.Name
        t.board.Adornee = model:FindFirstChild("Head") or z.root
        local full = z.hum.MaxHealth > 0 and math.clamp(z.hum.Health / z.hum.MaxHealth, 0, 1) or 0
        local safeName = tostring(name):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
        t.text.Text = ("%s%s\n<font color=\"#%s\">%s HP</font>  %d studs"):format(z.boss and "BOSS: " or "", safeName, Color3.fromHSV(full * 0.33, 0.75, 1):ToHex(), short(z.hum.Health), item.away)
        t.text.TextColor3 = color
        t.glow.Adornee = looks[tostring(id)] or model
        t.glow.Enabled = espGlow and i <= GLOWS
        t.glow.FillColor, t.glow.OutlineColor = color, color
    end
    for model in pairs(tags) do
        if not keep[model] then dropTag(model) end
    end
end
local see = tabSee:addGroup("See Zombies", true)
see:addToggle("See Zombies Through Walls", "Name, health and distance. Bosses are gold, health goes from green to red.", false, function(on)
    espOn = on
    drawZombies()
end, "zombieEsp")
see:addToggle("Outline", "A glow around the closest 25.", true, function(on) espGlow = on end, "zombieGlow")
see:addToggle("Only Bosses", "Hides the normal zombies.", false, function(on) espBossOnly = on end, "bossOnly")
see:addSlider("Distance", "Bosses are always shown.", 50, 1000, espRange, function(v) espRange = v end, { suffix = " studs", flag = "espRange" })
UI:onUnload(function()
    for model in pairs(tags) do dropTag(model) end
end)

-- === KEEPING IT GOING ===
UI:loop(0.1, function()
    readZombies()
    checkAuto()
end)
UI:loop(0.2, drawZombies)
UI:loop(0.5, function()
    watchAll()
    checkVersus()
    applyGuns()
    local boss
    for _, z in ipairs(zombies) do
        if z.boss and (not boss or z.hum.Health > boss.hum.Health) then boss = z end
    end
    stats.setMany({
        hit = lastHit and short(lastHit) or "-",
        dps = lastHit and short(perSecond()) or "-",
        left = tostring(#zombies),
        boss = boss and ("%s of %s"):format(short(boss.hum.Health), short(boss.hum.MaxHealth)) or "-",
    })
end)

-- === SAFE SPOT ===
-- A real ledge of the map, too high for zombies. Not an invisible floor: the server puts you down when nothing is under you
local LEDGE_NEAR, LEDGE_LOW, LEDGE_HIGH = 90, 9, 24
local solid = RaycastParams.new()
solid.FilterType, solid.IgnoreWater, solid.RespectCanCollide = Enum.RaycastFilterType.Exclude, true, true
local function findLedge(root)
    local skip = { workspace.CurrentCamera }
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then table.insert(skip, plr.Character) end
    end
    for _, z in ipairs(zombies) do table.insert(skip, z.model) end
    for _, name in ipairs({ "ClientZombieVisuals", "ClientZombieProjectiles", "ClientZombieEffects", "ActiveAbilities" }) do
        local folder = workspace:FindFirstChild(name)
        if folder then table.insert(skip, folder) end
    end
    solid.FilterDescendantsInstances = skip
    local ground = workspace:Raycast(root.Position, Vector3.new(0, -60, 0), solid)
    if not ground then return nil end
    local floor = ground.Position.Y
    -- the roof is the height most of the room has: right above you could be a door frame
    local count, top, most = {}, floor + 60, 0
    for dx = -48, 48, 12 do
        for dz = -48, 48, 12 do
            local at = Vector3.new(root.Position.X + dx, floor + 3, root.Position.Z + dz)
            if workspace:Raycast(at, Vector3.new(0, -6, 0), solid) then -- inside the map
                local over = workspace:Raycast(at, Vector3.new(0, 200, 0), solid)
                local y = over and math.floor(over.Position.Y) or floor + 61
                count[y] = (count[y] or 0) + 1
                if count[y] > most then top, most = y - 1, count[y] end
            end
        end
    end
    local function down(x, z) return workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, floor - top, 0), solid) end
    local found = {}
    for dx = -LEDGE_NEAR, LEDGE_NEAR, 4 do
        for dz = -LEDGE_NEAR, LEDGE_NEAR, 4 do
            local x, z = root.Position.X + dx, root.Position.Z + dz
            local hit = down(x, z)
            local high = hit and hit.Position.Y - floor or 0
            if high >= LEDGE_LOW and high <= LEDGE_HIGH and hit.Normal.Y > 0.9 and top - hit.Position.Y > 6 then
                local far = math.sqrt(dx * dx + dz * dz)
                table.insert(found, { at = hit.Position, score = far + (high < 12 and 60 or 0) })
            end
        end
    end
    table.sort(found, function(a, b) return a.score < b.score end)
    local best, bestScore
    for i = 1, math.min(#found, 40) do
        local at, firm, open = found[i].at, 0, 0
        local over = workspace:Raycast(at + Vector3.new(0, 0.2, 0), Vector3.new(0, 6, 0), solid)
        for _, way in ipairs({ Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }) do
            local side = down(at.X + way.X, at.Z + way.Z)
            if side and math.abs(side.Position.Y - at.Y) < 0.6 then firm += 1 end
            -- can you see the ground from there? Bullets don't go through walls
            for _, far in ipairs({ 15, 35 }) do
                local eye = at + Vector3.new(0, 4, 0)
                local spot = Vector3.new(at.X + way.X * far, floor + 3, at.Z + way.Z * far)
                if not workspace:Raycast(eye, spot - eye, solid) then open += 1 end
            end
        end
        if not over and firm >= 2 and open >= 2 then
            local score = found[i].score - open * 6
            if not best or score < bestScore then best, bestScore = at, score end
        end
    end
    return best
end
local hide = tabMove:addGroup("Safe Spot", true)
local safe, ready = nil, false -- safe: { root, spot, back, moving }
local function safeOff(why)
    safe = nil
    UI:setFlag("safeSpot", false)
    if why then UI:notify("Safe Spot is off", why, "info", 6) end
end
local function glide(mine, to) -- not in one jump
    local root = mine.root
    local from, began = root.CFrame, os.clock()
    local time = math.clamp((to - from.Position).Magnitude / 60, 0.3, 2)
    while safe == mine and root.Parent and UI:isAlive() do
        local part = math.min((os.clock() - began) / time, 1)
        root.CFrame = CFrame.new(from.Position:Lerp(to, part)) * from.Rotation
        root.AssemblyLinearVelocity = Vector3.zero
        if part >= 1 then break end
        RunService.Heartbeat:Wait()
    end
end
local function goBack()
    local was = safe
    safe = nil
    local _, _, root = parts()
    if was and root and root == was.root then
        root.CFrame = was.back
        root.AssemblyLinearVelocity = Vector3.zero
    end
end
hide:addToggle("Safe Spot", "Puts you on a high ledge where zombies can't reach you. Off puts you back.", false, function(on)
    if not on then return goBack() end
    if safe then return end
    if not ready then return end -- a saved setting: never move you by itself at the start
    task.defer(function()
        local _, hum, root = parts()
        if not root then return safeOff("Wait until you are in a match.") end
        if versus then return safeOff("It is for zombies, not for matches against people.") end
        local ledge = findLedge(root)
        if not ledge then return safeOff("There is no good ledge near you. Try another part of the map.") end
        local legs = hum.HipHeight + root.Size.Y / 2 + (hum.RigType == Enum.HumanoidRigType.R6 and 2 or 0)
        local mine = { root = root, spot = ledge + Vector3.new(0, legs + 0.1, 0), back = root.CFrame, moving = true }
        safe = mine
        glide(mine, mine.spot)
        mine.moving = false
    end)
end, "safeSpot")
hide:addLabel("Bosses that shoot or throw can still hit you. The server can see that you moved, so this is easier to notice than the rest.")
UI:track(RunService.Heartbeat:Connect(function()
    if not safe or safe.moving then return end
    local _, _, root = parts()
    if root ~= safe.root then return safeOff("You died or got a new character.") end
    local off = root.Position - safe.spot
    if off.Y < -5 then return safeOff("The game or a hit put you down.") end -- don't fight it
    if Vector3.new(off.X, 0, off.Z).Magnitude > 1.2 then -- so you don't walk off
        root.CFrame = CFrame.new(safe.spot.X, root.Position.Y, safe.spot.Z) * root.CFrame.Rotation
        root.AssemblyLinearVelocity = Vector3.zero
    end
end))
UI:onUnload(goBack)

-- === MOVEMENT AND CAMERA ===
local walk = tabMove:addGroup("Walk Speed", true)
local speedOn, speed, gameSpeed, speedHum = false, 22, nil, nil
local function normalSpeed()
    local _, hum = parts()
    if hum and hum == speedHum and gameSpeed and hum.WalkSpeed == speed then hum.WalkSpeed = gameSpeed end
    gameSpeed, speedHum = nil, nil
end
walk:addToggle("Walk Speed", "Heavy guns don't slow you down.", false, function(on)
    if not on then normalSpeed() end
    speedOn = on
end, "speedOn")
walk:addSlider("Speed", "You walk at about 14 with a rocket launcher.", 10, 60, speed, function(v)
    if speedHum and speedHum.WalkSpeed == speed then speedHum.WalkSpeed = v end
    speed = v
end, { flag = "speed", typeMax = 150 })
UI:track(RunService.Heartbeat:Connect(function()
    if not speedOn then return end
    local _, hum = parts()
    if not hum or hum.WalkSpeed == 0 then return end -- 0: a cutscene, or something holds you
    if hum ~= speedHum then speedHum, gameSpeed = hum, nil end
    if hum.WalkSpeed ~= speed then gameSpeed, hum.WalkSpeed = hum.WalkSpeed, speed end
end))
UI:onUnload(function()
    if speedOn then normalSpeed() end
    speedOn = false
end)
walk:addLabel("The server can see how fast you move. A little is hard to notice, a lot is not.")

local view = tabMove:addGroup("Field of View", true)
local fovOn, fov, gameFov, limits, oldMax = false, 90, nil, nil, nil
local function fovValue()
    local settings = LocalPlayer:FindFirstChild("UserSettings")
    return settings and settings:FindFirstChild("GameplayFOV")
end
local function setFov() -- the game's own setting, so scopes and zooming still work
    local value = fovOn and fovValue()
    if not value then return end
    if not limits then
        local config = module("Modules", "CameraFOVConfig")
        limits = config and config.GameplayFOV
        oldMax = limits and limits.Max
        gameFov = value.Value
    end
    if limits and not table.isfrozen(limits) then limits.Max = 120 end
    if value.Value ~= fov then value.Value = fov end
end
local function normalFov()
    local value = fovValue()
    if value and gameFov then value.Value = gameFov end
    if limits and oldMax and not table.isfrozen(limits) then limits.Max = oldMax end
    limits, gameFov = nil, nil
end
view:addToggle("Change Field of View", "Shows more around you. The game itself stops at 100.", false, function(on)
    fovOn = on
    if on then setFov() else normalFov() end
end, "fovOn")
view:addSlider("Field of View", "Normal is 60.", 50, 120, fov, function(v)
    fov = v
    setFov()
end, { suffix = "°", flag = "fov" })
UI:loop(1, setFov)
UI:onUnload(function()
    if fovOn then normalFov() end
    fovOn = false
end)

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
    local fn = ok and loadstring(src, "=Yoki")
    if not fn then return UI:notify("Could not open", "The default hub did not download. Try again.", "danger") end
    fn()
end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
if UI:getFlag("safeSpot") then UI:setFlag("safeSpot", false) end
ready = true
return UI
