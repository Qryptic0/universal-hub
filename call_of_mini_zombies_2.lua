-- Call of Mini Zombies 2 hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works, read from its own scripts and a live match:
--   Damage: your game only tells the server which gun hit which body part. The server looks up the damage itself.
--   Gun stats: every gun has a WeaponStatsSnapshot attribute (JSON). The gun reloads its settings when that changes,
--     so the gun mods here change it on your side only. A change by the server is picked up as the new starting point.
--   Shots: all of them go through ProjectileHandler.SimulateProjectile, which is where the aim help turns them.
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
    version      = "v1.0",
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
local mods = { rateOn = false, rate = 1.5, recoil = false, spread = false, blastOn = false, blast = 2, reloadOn = false, reload = 1.5 }
local guns = {} -- settings module -> { orig = what the server gave, mine = what we wrote, key = the mods it was made with }
local function modKey()
    if versus then return "" end
    return (mods.rateOn and "f" .. mods.rate or "") .. (mods.recoil and "r" or "") .. (mods.spread and "s" or "")
        .. (mods.blastOn and "b" .. mods.blast or "") .. (mods.reloadOn and "l" .. mods.reload or "")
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
    if mods.rateOn then
        for _, name in ipairs({ "FireRate", "BurstRate", "MaximumFireRate", "ShotgunPumpinSpeed" }) do scale(name, 1 / mods.rate) end
    end
    if mods.recoil then stats.Recoil, stats.CameraRecoilingEnabled = 0, false end
    if mods.spread then stats.Spread, stats.MaxSpread, stats.IncreaseSpreadOnFire = 0, 0, false end
    if mods.blastOn then scale("ExplosionRadius", mods.blast, 100) end -- Roblox stops at 100
    if mods.reloadOn then
        for _, name in ipairs({ "ReloadTime", "TacticalReloadTime", "ShellClipinSpeed", "PreShotgunReloadSpeed" }) do scale(name, 1 / mods.reload) end
        scale("ReloadAnimationSpeed", mods.reload)
    end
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
fire:addToggle("Fire Rate", "Shoots faster. The server may ignore shots that come too fast.", false, mod("rateOn"), "rateOn")
fire:addSlider("Fire Speed", "1.5 is one and a half times as fast.", 1, 5, mods.rate, mod("rate"), { step = 0.1, suffix = "x", flag = "rate" })
fire:addToggle("Bigger Explosions", "For rocket and grenade guns. Reaches more zombies.", false, mod("blastOn"), "blastOn")
fire:addSlider("Explosion Size", "Most guns reach 8 to 10 studs.", 1, 8, mods.blast, mod("blast"), { step = 0.5, suffix = "x", flag = "blast" })
local risky = tabGuns:addGroup("Risky", true)
risky:addLabel("These are the easiest to notice. Try them on an account you can miss.")

-- Multi Hit: the game's functions keep the hit remote in an upvalue. Ours sends zombie hits again
local hitRemote = ReplicatedStorage:FindFirstChild("Remotes")
hitRemote = hitRemote and hitRemote:FindFirstChild("InflictTarget")
local canSwap = hitRemote ~= nil and type(getgc) == "function" and type(debug.setupvalue) == "function" and type(debug.getupvalues) == "function"
local multiOn, multi, extra, extraFrom, swappedFor = false, 2, 0, 0, nil
local EXTRA_MAX = 40 -- extra hits per second, so a big explosion can't flood the server
local relay = {}
function relay:FireServer(kind, tool, part, ...)
    hitRemote:FireServer(kind, tool, part, ...)
    if not multiOn or versus or typeof(part) ~= "Instance" then return end
    local model = part:FindFirstAncestorOfClass("Model")
    if not isZombie(model) then return end
    local rest = table.pack(...)
    for i = 2, multi do
        if os.clock() - extraFrom >= 1 then extra, extraFrom = 0, os.clock() end
        if extra >= EXTRA_MAX then return end
        extra += 1
        task.delay((i - 1) * 0.03, function()
            if part.Parent then hitRemote:FireServer(kind, tool, part, table.unpack(rest, 1, rest.n)) end
        end)
    end
end
local function swap(from, to)
    local count = 0
    for _, fn in ipairs(getgc(false)) do
        if type(fn) == "function" and islclosure(fn) and not (isexecutorclosure and isexecutorclosure(fn)) then
            for i, v in pairs(debug.getupvalues(fn)) do
                if rawequal(v, from) or (from == hitRemote and v == hitRemote) then
                    if pcall(debug.setupvalue, fn, i, to) then count += 1 end
                end
            end
        end
    end
    return count
end
local function checkMulti()
    local tool = multiOn and gunInHand()
    if not tool or tool == swappedFor or tool:GetAttribute("GunClientReady") == false then return end
    swappedFor = tool
    swap(hitRemote, relay)
end
local function multiOff()
    if swappedFor then swap(relay, hitRemote) end
    swappedFor = nil
end
risky:addToggle("Multi Hit", "Reports each zombie hit more than once. The closest thing to more damage.", false, function(on)
    multiOn = on and canSwap
    if on and not canSwap then return UI:notify("Not possible here", "Your executor can't do this, or the game has changed.", "warning") end
    if on then checkMulti() else multiOff() end
end, "multiOn")
risky:addSlider("Hits", "How many times each hit counts, if the server allows it.", 2, 5, multi, function(v) multi = v end, { suffix = "x", flag = "multi" })
UI:onUnload(function()
    multiOn = false
    multiOff()
end)
risky:addToggle("Fast Reload", "If the server says no, reloading gets slower instead, up to 5 seconds. Then turn this off.", false, mod("reloadOn"), "reloadOn")
risky:addSlider("Reload Speed", "1.5 is one and a half times as fast.", 1, 5, mods.reload, mod("reload"), { step = 0.1, suffix = "x", flag = "reloadSpeed" })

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
local sight = RaycastParams.new()
sight.FilterType, sight.IgnoreWater = Enum.RaycastFilterType.Exclude, true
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
        if hit.Instance:IsDescendantOf(zombie.model) or isZombie(model) then return true end
        if hit.Instance.Transparency < 1 then return false end
        table.insert(skip, hit.Instance) -- invisible walls
    end
    return false
end
-- The best zombie from a point. ahead = only close to this direction, otherwise the nearest one
local function pick(from, range, ahead, head)
    local found = {}
    for _, z in ipairs(zombies) do
        if z.root.Parent and z.hum.Health > 0 then
            local part = head and z.model:FindFirstChild("Head") or z.root
            local way = part.Position - from
            local away = way.Magnitude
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
    for i = 1, math.min(#found, 6) do
        if canSee(from, found[i].z, found[i].part.Position) then return found[i].z, found[i].part end
    end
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
    local at, speed = part.Position, tonumber(gun.BulletSpeed) or 2000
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
    local head = headOn and not gun.ExplosiveEnabled
    local middle = typeof(misc.MousePosition) == "Vector3" and (misc.MousePosition - from).Unit or shots[1][1]
    local z, part
    if aimOn then z, part = pick(from, aimRange, middle, head) end
    if not z and pressing then z, part = pick(from, autoRange, nil, head) end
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
aimBox:addToggle("Aim at Zombies", "Your shots turn to the zombie closest to your crosshair. Not for beam guns.", false, function(on)
    aimOn = on
    needShots(on)
end, "aim")
aimBox:addSlider("Aim Width", "How far from your crosshair a zombie may be.", 2, 60, aimWidth, function(v) aimWidth = v end, { suffix = "°", flag = "aimWidth" })
aimBox:addSlider("Aim Distance", "Farther zombies are left alone.", 20, 500, aimRange, function(v) aimRange = v end, { suffix = " studs", flag = "aimRange" })
aimBox:addToggle("Aim for the Head", "Many guns do double damage there. Explosive guns always aim at the body.", true, function(on) headOn = on end, "aimHead")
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
    if not (head and pick(head.Position, autoRange, nil, false)) then return letGo() end
    if pressing == tool and os.clock() - pressedAt < 0.5 then return end -- again now and then, to go on after a reload
    if press("MouseButton1Down") then pressing, pressedAt = tool, os.clock() end
end
autoBox:addToggle("Auto Shoot", "Shoots the nearest zombie you have a clear line to, all around you.", false, function(on)
    if on and type(firesignal) ~= "function" then return UI:notify("Not possible here", "Your executor has no firesignal.", "warning") end
    autoOn = on
    needShots(on)
    if not on then letGo() end
end, "auto")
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
    text.Font, text.TextSize, text.TextStrokeTransparency = Enum.Font.GothamBold, 12, 0.4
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
        t.text.Text = ("%s%s\n%s HP  %d studs"):format(z.boss and "BOSS: " or "", tostring(name), short(z.hum.Health), item.away)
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
see:addToggle("See Zombies Through Walls", "Name, health and distance. Bosses are gold.", false, function(on)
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
    checkMulti()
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
    local fn = ok and loadstring(src, "=Universal Hub")
    if not fn then return UI:notify("Could not open", "The default hub did not download. Try again.", "danger") end
    fn()
end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
