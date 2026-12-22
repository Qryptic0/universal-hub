-- Fish Evolve hub, made with Cool GUI. Loaded by hub.lua when you join the game.
--
-- How the game moves you: there is no Roblox character. FinClient works out your speed as
--   BASE_SPEED * your animal's speed * speedMult
-- moves the fish on your own PC and sends the position to the server about 30 times a second.
-- speedMult asks FinShared.bloodMoonMul("spd") for the Blood Moon speed bonus, and nothing else asks for "spd",
-- so that one function is where the slider goes in. Other players, bites and skills are not touched.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/library.lua"))()
local DEFAULT_HUB = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Fish Evolve",
    subtitle     = "Speed, food, combat and evolving",
    version      = "v1.10",
    glyph        = "F",
    theme        = "obsidian",
    configFolder = "FishEvolve",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catMisc = UI:addCategory("Main"), UI:addCategory("Misc")
local tabFish = UI:addTab("Fish", catMain, { icon = "bolt" })
local tabFood = UI:addTab("Food", catMain, { icon = "target" })
local tabCombat = UI:addTab("Combat", catMain, { icon = "swords" })
local tabRadar = UI:addTab("Radar", catMain, { icon = "shield" })
local tabEvolve = UI:addTab("Evolve", catMain, { icon = "star" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "server" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === SPEED ===
local speedOn, percent = false, 125
local speed = tabFish:addGroup("Speed", true)
local speedSwitch = speed:addToggle("Change Speed", "Right-click this switch to give it a key or mouse button.", false, function(on) speedOn = on end, "speedOn")
local speedSlider = speed:addSlider("Swim Speed", "100% is normal. Double-click the number to type 10 to 1000.", 50, 300, percent, function(v) percent = v end, { step = 5, suffix = "%", flag = "speed", typeMin = 10, typeMax = 1000, typeStep = 0.5 })
speed:addLabel("Works for every animal, also after you evolve or respawn. Walking on land stays at normal speed. Start low: a big jump is easier to notice, and the server may not accept it.")

local Shared
do
    local module = ReplicatedStorage:WaitForChild("FinShared", 20)
    local ok, result = pcall(function() return require(module) end)
    if ok and type(result) == "table" and type(result.bloodMoonMul) == "function" and not table.isfrozen(result) then
        Shared = result
        local normal = Shared.bloodMoonMul
        local function mine(kind, ...)
            local mul = normal(kind, ...)
            if kind == "spd" and speedOn and type(mul) == "number" then return mul * percent / 100 end
            return mul
        end
        Shared.bloodMoonMul = mine
        UI:onUnload(function()
            speedOn = false
            if Shared.bloodMoonMul == mine then Shared.bloodMoonMul = normal end
        end)
    else
        speedSwitch.setEnabled(false)
        speedSlider.setEnabled(false)
        UI:notify("Speed doesn't work", "The game has changed, so this hub needs an update.", "danger", 15)
    end
end

-- === VIEW ===
-- Every frame the game works out a field of view that fits your animal (step Camera + 1) and then draws the sky with it
-- (Camera + 3). This goes in between, so the sky and the hiding of far away fish follow along.
local viewOn, viewPercent, playing = false, 150, true
local view = tabFish:addGroup("View", true)
view:addToggle("Change Field of View", "Right-click this switch to give it a key or mouse button.", false, function(on) viewOn = on end, "fovOn")
view:addSlider("Field of View", "Higher shows more sea. Double-click the number to type 10 to 1000.", 70, 300, viewPercent, function(v) viewPercent = v end, { step = 5, suffix = "%", flag = "fov", typeMin = 10, typeMax = 1000, typeStep = 0.5 })
do
    local STEP = "FishEvolveView"
    local gameFov, myFov -- what the game wanted, and what this made of it
    RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 2, function()
        local cam = workspace.CurrentCamera
        if not cam then return end
        if cam.FieldOfView ~= myFov then gameFov = cam.FieldOfView end -- else the game skipped a frame: don't widen it twice
        if not viewOn or viewPercent == 100 or not playing then
            if myFov and cam.FieldOfView == myFov then cam.FieldOfView = gameFov end
            myFov = nil
            return
        end
        local wide = math.deg(math.atan(math.tan(math.rad(gameFov / 2)) * viewPercent / 100)) * 2
        cam.FieldOfView = math.clamp(wide, 1, 120)
        myFov = cam.FieldOfView
    end)
    UI:onUnload(function()
        pcall(function() RunService:UnbindFromRenderStep(STEP) end)
        local cam = workspace.CurrentCamera
        if myFov and cam and cam.FieldOfView == myFov then cam.FieldOfView = gameFov end
    end)
end

-- === LIVE ===
-- Your own fish and the server's copy of it, read from the game's speedMult function. Only looks.
local live = tabFish:addGroup("Right Now", true)
local stats = live:addStatGrid({
    { id = "fish", label = "Animal", value = "-" },
    { id = "speed", label = "Speed", value = "-" },
    { id = "gap", label = "Server Behind", value = "-" },
}, 3)
live:addLabel("Server Behind is how far the server's copy of your fish trails you, in studs. A few is normal. If it keeps growing, the server is not accepting your speed, so go lower.")

local getUpvalues = (debug and debug.getupvalues) or env.getupvalues
local speedMult
local function findFish()
    if not (getUpvalues and env.getgc) then return nil end
    for _, fn in ipairs(env.getgc()) do
        if type(fn) == "function" and debug.info(fn, "n") == "speedMult" and tostring(debug.info(fn, "s")):find("FinClient", 1, true) then return fn end
    end
    return nil
end
-- Returns your fish, the server's copy (nil until you play), the list with every animal near you, and your numbers (XP, air...)
local function readFish()
    local me, state, records, ids = nil, nil, {}, {}
    for _, value in pairs(getUpvalues(speedMult)) do
        if type(value) == "number" then
            table.insert(ids, value)
        elseif type(value) == "table" then
            if rawget(value, "animal") and rawget(value, "lastSend") then me = value
            elseif rawget(value, "xp") and rawget(value, "tier") then state = value
            else table.insert(records, value) end
        end
    end
    for _, id in ipairs(ids) do
        for _, list in ipairs(records) do
            local copy = rawget(list, id)
            if type(copy) == "table" and type(rawget(copy, "tx")) == "number" then return me, copy, list, state end
        end
    end
    return me, nil
end

local lastX, lastY, lastCopy, tries, farFor, warned = nil, nil, nil, 0, 0, false
UI:loop(0.5, function(dt)
    if not speedMult then
        if tries >= 20 then return end -- the rest of the hub works without this
        tries += 1
        local ok, fn = pcall(findFish)
        speedMult = ok and fn or nil
        if not speedMult then return end
    end
    local ok, me, copy = pcall(readFish)
    playing = not ok or (me and copy) ~= nil -- in the menu the game tells the server how wide your view is, so leave it alone there
    if not (ok and me and copy) then
        lastX, lastCopy, farFor = nil, nil, 0
        return stats.setMany({ fish = "-", speed = "-", gap = "-" })
    end
    local gap = math.sqrt((copy.tx - me.x) ^ 2 + (copy.ty - me.y) ^ 2)
    local now = lastX and lastCopy == copy and math.sqrt((me.x - lastX) ^ 2 + (me.y - lastY) ^ 2) / math.max(dt or 0.5, 0.1) or 0
    lastX, lastY, lastCopy = me.x, me.y, copy
    local name = tostring(me.animal)
    stats.setMany({ fish = name:sub(1, 1):upper() .. name:sub(2), speed = ("%.0f"):format(now), gap = ("%.0f"):format(gap) })
    -- The server is always a moment behind, so being far apart only counts when it lasts
    farFor = gap > 15 + now * 0.4 and farFor + 1 or 0
    if farFor >= 4 and speedOn and percent > 100 and not warned then
        warned = true
        UI:notify("The server is not keeping up", "Your real position is behind what you see. Lower your speed.", "warning", 10)
    elseif farFor == 0 then
        warned = false
    end
end)

-- === NAMES ===
-- The game's own name for an animal, in the player's language
local Lang
pcall(function() Lang = require(ReplicatedStorage:FindFirstChild("FinLang")) end)
local niceNames = {}
local function animalName(id)
    if niceNames[id] then return niceNames[id] end
    local animal, name = Shared and Shared.Animals[id], nil
    if animal and type(animal.name) == "string" and Lang and type(Lang.t) == "function" then
        local ok, text = pcall(Lang.t, animal.name)
        name = ok and type(text) == "string" and text ~= "" and text or nil
    end
    name = name or (id:sub(1, 1):upper() .. id:sub(2))
    niceNames[id] = name
    return name
end

-- === DANGER RADAR ===
-- The game sends every animal with its tier. This points at the ones above yours. Animals that are hiding stay hidden.
do
    local radarOn, warnOn, reach, count = true, true, 250, 5
    local radar = tabRadar:addGroup("Danger Radar", true)
    radar:addToggle("Show Bigger Animals", "Arrows at the edge of the screen, with their tier and distance.", true, function(on) radarOn = on end, "radarOn")
    radar:addToggle("Close Warning", "Tells you at the top of the screen when one gets near.", true, function(on) warnOn = on end, "radarWarn")
    radar:addSlider("Radar Range", "How far away they may be.", 50, 600, reach, function(v) reach = v end, { step = 10, suffix = " studs", flag = "radarRange" })
    radar:addSlider("Arrows", "How many to show at once, closest first.", 1, 10, count, function(v) count = v end, { step = 1, flag = "radarCount" })
    radar:addLabel("Animals of your own tier or lower can still bite, but they are not shown. Neither are hidden ones.")

    local layer = Instance.new("Frame")
    layer.Name, layer.Size, layer.BackgroundTransparency, layer.ZIndex = "DangerRadar", UDim2.fromScale(1, 1), 1, 0
    layer.Parent = UI.ScreenGui
    local function label(parent, size, props)
        local l = Instance.new("TextLabel")
        l.AnchorPoint, l.Size, l.BackgroundTransparency, l.ZIndex = Vector2.new(0.5, 0.5), size, 1, 0
        l.Font, l.TextStrokeTransparency = Enum.Font.BuilderSansBold, 0.4
        for k, v in pairs(props) do l[k] = v end
        l.Parent = parent
        return l
    end
    local RED, ORANGE = Color3.fromRGB(255, 92, 92), Color3.fromRGB(255, 176, 84)
    local arrows = {}
    local function arrow(i)
        if not arrows[i] then
            local holder = Instance.new("Frame")
            holder.AnchorPoint, holder.Size, holder.BackgroundTransparency, holder.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromOffset(30, 30), 1, 0
            holder.Parent = layer
            arrows[i] = {
                frame = holder,
                tip = label(holder, UDim2.fromOffset(30, 30), { Position = UDim2.fromScale(0.5, 0.5), Text = "▲", TextSize = 24 }),
                text = label(holder, UDim2.fromOffset(160, 16), { Position = UDim2.new(0.5, 0, 1, 6), TextSize = 14 }),
            }
        end
        return arrows[i]
    end
    local banner = label(layer, UDim2.fromOffset(420, 26), { Name = "Warning", Position = UDim2.new(0.5, 0, 0, 84), TextSize = 20, TextColor3 = RED, Visible = false })

    local me, copy, list, state
    UI:loop(0.2, function()
        local ok, a, b, c, d = false, nil, nil, nil, nil
        if speedMult and Shared and (radarOn or warnOn) then ok, a, b, c, d = pcall(readFish) end
        if ok and a and b then me, copy, list, state = a, b, c, d else me, copy, list, state = nil, nil, nil, nil end
    end)
    local function scan()
        local out, mine = {}, tonumber(state and state.tier) or (Shared.Animals[me.animal] or {}).tier or 1
        for _, other in pairs(list) do
            local id = other ~= copy and type(other) == "table" and (other.real or other.animal)
            local animal = id and Shared.Animals[id]
            if animal and (animal.tier or 0) > mine and type(other.tx) == "number" and bit32.band(other.flags or 0, 1 + 16) == 0 then -- 1 hidden, 16 ghost
                local dist = math.sqrt((other.tx - me.x) ^ 2 + (other.ty - me.y) ^ 2)
                if dist <= reach then table.insert(out, { id = id, tier = animal.tier, x = other.tx, y = other.ty, dist = dist, near = dist < 55 + 8 * (animal.size or 1) }) end
            end
        end
        table.sort(out, function(x, y) return x.dist < y.dist end)
        return out
    end
    UI:track(RunService.RenderStepped:Connect(function()
        local cam, shown, closest = workspace.CurrentCamera, 0, nil
        if me and cam then
            local ok, found = pcall(scan)
            found = ok and found or {}
            closest = found[1]
            if radarOn then
                local size = layer.AbsoluteSize
                local from = cam:WorldToScreenPoint(Vector3.new(me.x, me.y, 0))
                for i = 1, math.min(count, #found) do
                    local d = found[i]
                    local at = cam:WorldToScreenPoint(Vector3.new(d.x, d.y, 0))
                    local sx, sy = math.clamp(at.X, 50, size.X - 50), math.clamp(at.Y, 50, size.Y - 50)
                    local inView = sx == at.X and sy == at.Y
                    shown += 1
                    local a = arrow(shown)
                    a.frame.Position, a.frame.Visible = UDim2.fromOffset(sx, inView and math.max(sy - 40, 30) or sy), true
                    a.tip.Rotation = inView and 180 or math.deg(math.atan2(at.Y - from.Y, at.X - from.X)) + 90 -- above it and pointing down, or at the edge
                    a.tip.TextColor3, a.text.TextColor3 = d.near and RED or ORANGE, d.near and RED or ORANGE
                    a.text.Position = inView and UDim2.new(0.5, 0, 0, -6) or UDim2.new(0.5, 0, 1, 6)
                    a.text.Text = ("%s %d · %d"):format(animalName(d.id), d.tier, d.dist)
                end
            end
        end
        for i = shown + 1, #arrows do arrows[i].frame.Visible = false end
        banner.Visible = warnOn and closest ~= nil and closest.near
        if banner.Visible then banner.Text = ("%s is close! Tier %d"):format(animalName(closest.id), closest.tier) end
    end))
    UI:onUnload(function() layer:Destroy() end)
end

-- === FOOD ===
-- FinFood keeps every piece of food near you in one table, and FinShared knows what each is worth. The server gives the XP when
-- your mouth touches food, so all this can do is swim there. It steers with the game's own gamepad input: the "Joy" (a direction)
-- and "PadOn" attributes on the FinHUD screen, which FinClient reads instead of the mouse.
local finGame, foodWorth -- the game's own table of functions; and what the food around you is worth to an animal
local swim = {} -- the ways of swimming that eating and fighting share
do
    local autoEat, careful, marks, range, markCount = false, true, true, 200, 5
    local auto = tabFood:addGroup("Eating", true)
    local autoSwitch = auto:addToggle("Auto Eat", "Swims to the best food. Your mouse doesn't steer meanwhile.", false, function(on) autoEat = on end)
    auto:addToggle("Avoid Bigger Animals", "Swims away from higher tiers and skips the food near them.", true, function(on) careful = on end, "careful")
    auto:addSlider("Search Range", "How far away food may be.", 50, 400, range, function(v) range = v end, { step = 10, suffix = " studs", flag = "foodRange" })
    auto:addLabel("Goes up for air in time if your animal needs it. It is always off when the hub starts. Biting, boosting and evolving stay up to you.")
    local show = tabFood:addGroup("Best Food", true)
    show:addToggle("Show Best Food", "Marks the food that gives you the most for the shortest swim.", true, function(on) marks = on end, "foodMarks")
    show:addSlider("Markers", "How many to show at once.", 1, 10, markCount, function(v) markCount = v end, { step = 1, flag = "foodCount" })
    local numbers = tabFood:addGroup("Experience", true)
    local grid = numbers:addStatGrid({
        { id = "best", label = "Best Food", value = "-" },
        { id = "rate", label = "XP a Minute", value = "-" },
        { id = "next", label = "Next Tier", value = "-" },
    }, 3)

    local foods, foodTries, nextTry
    local function findFoods()
        if not (Shared and getUpvalues and env.getgc) then return nil end
        for _, value in ipairs(env.getgc(true)) do
            if type(value) == "table" and type(rawget(value, "foodPos")) == "function" and rawget(value, "foodN") then
                finGame = value
                for _, list in pairs(getUpvalues(value.foodPos)) do if type(list) == "table" then return list end end
            end
        end
        return nil
    end
    -- Where a piece of food is right now: some lie still, others drift, fall, fly or come out of a vent
    local function foodAt(f, now)
        if f.gi then return Shared.geyserPos(f.gi, f.t0, f.ph, now) end
        if f.kind then return Shared.birdPos(f, now) end
        if f.stopY then return Shared.fallPos(f, now) end
        if f.dvx then return Shared.driftPos(f, now) end
        return f.x, f.y
    end

    local skip = {} -- food that could not be reached, and until when to leave it alone
    -- Asks the game's own collision whether the fish fits all the way there
    local function clearPath(me, x, y)
        local dx, dy = x - me.x, y - me.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local far = dist - Shared.radius(me.animal) - 2 -- the mouth gets there before the middle does
        local angle = math.atan2(dy, dx)
        for d = 6, far, 6 do
            local px, py = me.x + dx / dist * d, me.y + dy / dist * d
            local cx, cy = Shared.collide(me.animal, px, py, angle)
            if (cx - px) ^ 2 + (cy - py) ^ 2 > 2.25 then return false end
        end
        return true
    end
    local function rank(me, dangers)
        local animal, now, clock = Shared.Animals[me.animal], workspace:GetServerTimeNow(), os.clock()
        local bonus, worth, near, cells = animal.foodBonus or {}, {}, {}, {}
        for id, f in pairs(foods) do
            local value = worth[f.t]
            if value == nil then
                local info = Shared.Food[f.t]
                value = info and info.xp and Shared.canEat(me.animal, f.t) and info.xp * (bonus[f.t] or 1) * (animal.xpMult or 1) or false
                worth[f.t] = value
            end
            if value and not f.pe and (skip[id] or 0) < clock then -- pe: eaten a moment ago
                local x, y = foodAt(f, now)
                local dist = x and math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2)
                if dist and dist <= range and (y < -0.5 or animal.fly) then
                    local cell = math.floor(x / 30) * 10000 + math.floor(y / 30)
                    cells[cell] = (cells[cell] or 0) + value
                    table.insert(near, { id = id, food = f, x = x, y = y, dist = dist, value = value, cell = cell })
                end
            end
        end
        -- Worth more when there is other food right next to it
        for _, it in ipairs(near) do it.score = (it.value + 0.35 * (cells[it.cell] - it.value)) / (it.dist + 12) end
        table.sort(near, function(a, b) return a.score > b.score end)
        local out = {}
        for i = 1, math.min(#near, 40) do
            local it = near[i]
            local fine = Shared.homeOk(me.animal, Shared.biomeAt(it.x, it.y))
            for _, d in ipairs(dangers) do if (d.x - it.x) ^ 2 + (d.y - it.y) ^ 2 < d.reach ^ 2 then fine = false end end
            if fine and clearPath(me, it.x, it.y) then
                table.insert(out, it)
                if #out >= 10 then break end
            end
        end
        return out
    end
    function foodWorth(me, id)
        local animal, now, worth, total = Shared.Animals[id], workspace:GetServerTimeNow(), {}, 0
        if not (foods and animal) then return 0 end
        for _, f in pairs(foods) do
            if worth[f.t] == nil then
                local info = Shared.Food[f.t]
                worth[f.t] = info and info.xp and Shared.canEat(id, f.t) and info.xp * ((animal.foodBonus or {})[f.t] or 1) * (animal.xpMult or 1) or 0
            end
            if worth[f.t] > 0 then
                local x, y = foodAt(f, now)
                if x and (x - me.x) ^ 2 + (y - me.y) ^ 2 < 300 ^ 2 and (y < -0.5 or animal.fly) then total += worth[f.t] end
            end
        end
        return total
    end
    local function biggerNear(me, list, copy, state)
        local out, mine = {}, tonumber(state and state.tier) or Shared.Animals[me.animal].tier or 1
        for _, other in pairs(list) do
            local animal = other ~= copy and type(other) == "table" and Shared.Animals[other.real or other.animal]
            if animal and (animal.tier or 0) > mine and other.tx then
                table.insert(out, { x = other.tx, y = other.ty, reach = 35 + 8 * (animal.size or 1) })
            end
        end
        return out
    end

    -- Steering
    local hud, steering, goal
    local function letGo()
        if not steering then return end
        steering = false
        if hud then
            hud:SetAttribute("Joy", nil)
            hud:SetAttribute("PadOn", nil)
        end
    end
    local fish
    UI:track(RunService.Heartbeat:Connect(function()
        local x, y, self = nil, nil, nil
        if swim.fight then x, y, self = swim.fight() end
        if not x then
            if not (autoEat and goal and fish) then return letGo() end
            x, y, self = goal.x, goal.y, fish
        end
        if self == fish and goal and goal.food and x == goal.x and y == goal.y then
            local ok, fx, fy = pcall(foodAt, goal.food, workspace:GetServerTimeNow())
            if ok and fx then x, y = fx, fy end
        end
        local dx, dy = x - self.x, y - self.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist < 0.05 then return end
        if not steering then
            if not (hud and hud.Parent) then
                local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                hud = gui and gui:FindFirstChild("FinHUD")
            end
            if not hud or hud:GetAttribute("PadOn") then return end -- a real gamepad is steering
            steering = true
            hud:SetAttribute("PadOn", true)
        end
        hud:SetAttribute("Joy", Vector3.new(dx / dist, -dy / dist, 1)) -- on the screen, down is positive
    end))
    UI:onUnload(function() autoEat = false; letGo() end)

    -- Markers
    local layer = Instance.new("Frame")
    layer.Name, layer.Size, layer.BackgroundTransparency, layer.ZIndex = "FoodMarkers", UDim2.fromScale(1, 1), 1, 0
    layer.Parent = UI.ScreenGui
    local best, dots = {}, {}
    local function dot(i)
        if dots[i] then return dots[i] end
        local d = Instance.new("Frame")
        d.AnchorPoint, d.Size, d.BackgroundTransparency, d.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromOffset(26, 26), 1, 0
        local round, ring, text = Instance.new("UICorner"), Instance.new("UIStroke"), Instance.new("TextLabel")
        round.CornerRadius = UDim.new(1, 0)
        ring.Thickness = 2
        text.Size, text.Position, text.BackgroundTransparency, text.ZIndex = UDim2.fromOffset(80, 16), UDim2.new(0.5, -40, 0, -18), 1, 0
        text.Font, text.TextSize, text.TextStrokeTransparency = Enum.Font.BuilderSansBold, 14, 0.4
        round.Parent, ring.Parent, text.Parent = d, d, d
        d.Parent = layer
        dots[i] = { frame = d, ring = ring, text = text }
        return dots[i]
    end
    local GREEN, WHITE = Color3.fromRGB(80, 220, 130), Color3.fromRGB(235, 238, 245)
    UI:track(RunService.RenderStepped:Connect(function()
        local cam, shown = workspace.CurrentCamera, 0
        if marks and cam and Shared then
            local now, size = workspace:GetServerTimeNow(), layer.AbsoluteSize
            for i = 1, math.min(markCount, #best) do
                local it = best[i]
                local ok, x, y = pcall(foodAt, it.food, now)
                if ok and x and foods[it.id] and not it.food.pe then
                    local at = cam:WorldToScreenPoint(Vector3.new(x, y, 0))
                    local sx, sy = math.clamp(at.X, 20, size.X - 20), math.clamp(at.Y, 34, size.Y - 20)
                    if i == 1 or (sx == at.X and sy == at.Y) then -- the best one waits at the edge while it is out of view
                        shown += 1
                        local d = dot(shown)
                        d.frame.Position, d.frame.Visible = UDim2.fromOffset(sx, sy), true
                        d.ring.Color, d.text.TextColor3 = i == 1 and GREEN or WHITE, i == 1 and GREEN or WHITE
                        d.text.Text = ("+%d"):format(it.value + 0.5)
                    end
                end
            end
        end
        for i = shown + 1, #dots do dots[i].frame.Visible = false end
    end))
    UI:onUnload(function() layer:Destroy() end)

    swim.clearPath = clearPath
    -- Five times a second: what is the best food, and is there something more urgent than eating?
    local NAMES = { bigplankton = "Big Plankton", babyjelly = "Baby Jelly", glowjelly = "Glow Jelly", glowplankton = "Glow Plankton", iceplankton = "Ice Plankton", reefplankton = "Reef Plankton", swampplankton = "Swamp Plankton", pinkalgae = "Pink Algae", yellowalgae = "Yellow Algae", fisheggs = "Fish Eggs", cavemush = "Cave Mushroom", deepfish = "Abyss Fish", damfood = "Dam Food", icefood = "Ice", seedpod = "Seed Pod" }
    local surfacing, tried, closest, closestAt, samples, told = false, nil, nil, 0, {}, false
    local function awayFrom(me, dangers)
        local closestOne, gap
        for _, d in ipairs(dangers) do
            local dist = math.sqrt((d.x - me.x) ^ 2 + (d.y - me.y) ^ 2)
            if dist < d.reach and (not gap or dist < gap) then closestOne, gap = d, dist end
        end
        if not closestOne then return nil end
        local angle = math.atan2(me.y - closestOne.y, me.x - closestOne.x)
        for _, turn in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
            local x, y = me.x + math.cos(angle + turn) * 50, math.min(me.y + math.sin(angle + turn) * 50, -2)
            if clearPath(me, x, y) and Shared.homeOk(me.animal, Shared.biomeAt(x, y)) then return { x = x, y = y } end
        end
        return nil
    end
    local function forAir(me, state)
        local breath = Shared.Animals[me.animal].breath
        local left, most = state and state.oxy, state and state.oxyMax -- in seconds
        if not (left and most and most > 0) or breath == "none" then surfacing = false; return nil end
        if breath == "air" then
            if left < math.max(0, -me.y) / 20 + 12 then surfacing = true elseif left > most * 0.95 then surfacing = false end
            if not surfacing then return nil end
            for _, side in ipairs({ 0, 40, -40, 90, -90, 160, -160 }) do -- there may be an island or ice above
                if clearPath(me, me.x + side, 2) then return { x = me.x + side, y = 2 } end
            end
            return { x = me.x, y = 2 }
        end
        surfacing = false
        return me.y > -1 and left < most * 0.6 and { x = me.x, y = -15 } or nil
    end
    swim.forAir, swim.awayFrom = forAir, awayFrom
    local function short(n) return n >= 10000 and ("%.1fk"):format(n / 1000) or ("%d"):format(n) end
    local function experience(state)
        local xp, now = state and tonumber(state.xp), os.clock()
        if not xp then samples = {}; return "-", "-" end
        if #samples > 0 and xp < samples[#samples].xp then samples = {} end -- a new life
        table.insert(samples, { t = now, xp = xp })
        while now - samples[1].t > 60 do table.remove(samples, 1) end
        local time = now - samples[1].t
        local left = state.nextXP and state.nextXP - xp
        return time >= 10 and short((xp - samples[1].xp) / time * 60) or "...", left and (left <= 0 and "Ready!" or short(left) .. " XP") or "-"
    end
    local function plan()
        local me, copy, list, state = readFish()
        if not (me and copy and Shared.Animals[me.animal]) then
            fish, goal, best, tried, surfacing = nil, nil, {}, nil, false
            experience(nil)
            return grid.setMany({ best = "-", rate = "-", next = "-" })
        end
        fish = me
        local dangers = careful and biggerNear(me, list, copy, state) or {}
        best = (autoEat or marks or UI.Root.Visible) and rank(me, dangers) or {}
        local target = best[1]
        if goal and goal.food then -- don't keep changing between two that are about as good
            for _, it in ipairs(best) do if it.id == goal.id and target.score < it.score * 1.5 then target = it end end
        end
        goal = forAir(me, state) or awayFrom(me, dangers) or target
        -- Not getting any closer? Then something is in the way: leave this one for a while
        local clock = os.clock()
        if not (autoEat and goal and goal.food) or (swim.fight and swim.fight()) then -- no progress is fine while fighting
            tried = nil
        elseif tried ~= goal.id or goal.dist < closest - 1 then
            tried, closest, closestAt = goal.id, goal.dist, clock
        elseif clock - closestAt > 1.5 then
            skip[goal.id], tried, goal = clock + 10, nil, nil
        end
        for id, untilT in pairs(skip) do if untilT < clock then skip[id] = nil end end
        local rate, left = experience(state)
        local top = best[1] and best[1].food.t
        grid.setMany({ best = top and (NAMES[top] or top:sub(1, 1):upper() .. top:sub(2)) or "None near", rate = rate, next = left })
    end
    foodTries, nextTry = 0, 0
    UI:loop(0.2, function()
        if not foods then
            if foodTries >= 8 or os.clock() < nextTry or not speedMult then return end
            foodTries, nextTry = foodTries + 1, os.clock() + 3
            local ok, list = pcall(findFoods)
            foods = ok and list or nil
            if not foods then
                if foodTries >= 8 then autoSwitch.set(false); autoEat = false; autoSwitch.setEnabled(false) end
                return
            end
        end
        local ok, problem = pcall(plan)
        if ok then return end
        goal, best = nil, {}
        if not told then
            told = true
            warn("[Fish Evolve] Food: " .. tostring(problem))
            UI:notify("Food finder stopped", "The game has changed, so this hub needs an update.", "danger", 10)
        end
    end)
end

-- === COMBAT ===
-- A bite lands when your mouth touches somebody, and the server decides the damage. So this only shows who would win, and steers.
-- The numbers come from the same sum the game uses to predict a bite.
do
    local hunting, onlyWins, who, reach, diving = false, true, "Everyone", 150, true
    local info, escape, escapeAt = true, false, 35
    local hunt = tabCombat:addGroup("Hunt", true)
    local grid = hunt:addStatGrid({
        { id = "target", label = "Target", value = "-" },
        { id = "you", label = "Your Bites", value = "-" },
        { id = "them", label = "Their Bites", value = "-" },
    }, 3)
    hunt:addToggle("Hunt", "Swims mouth first at the best target. Your mouse doesn't steer meanwhile.", false, function(on) hunting = on end)
    hunt:addToggle("Only Fights I Win", "Skips anyone who needs fewer bites than you do.", true, function(on) onlyWins = on end, "huntWins")
    hunt:addToggle("Dive Strike", "Birds with a dive bonus drop on the target from the air. Other animals hunt as usual.", true, function(on) diving = on end, "diveStrike")
    hunt:addDropdown("Go After", nil, { "Everyone", "Players", "Not players" }, 1, function(v) who = v end, "huntWho")
    hunt:addSlider("Hunt Range", "How far away a target may be.", 40, 400, reach, function(v) reach = v end, { step = 10, suffix = " studs", flag = "huntRange" })
    hunt:addLabel("Boosting stays up to you. With Auto Eat on as well, it eats while there is nobody to hunt. Friends in your group are left alone.")
    local safe = tabCombat:addGroup("Escape", true)
    safe:addToggle("Escape When Hurt", "Swims away from whoever can bite you, and stops hunting until you have healed.", false, function(on) escape = on end, "escape")
    safe:addSlider("Escape Below", "Your health when it starts.", 10, 80, escapeAt, function(v) escapeAt = v end, { step = 5, suffix = "%", flag = "escapeAt" })
    local show = tabCombat:addGroup("Fight Info", true)
    show:addToggle("Show Fight Info", "Under animals near you: bites you need, and bites they need.", true, function(on) info = on end, "fightInfo")
    show:addLabel("Green: you win. Orange: close. Red: you lose. It counts health, damage and armor, not poison, grabs or other abilities.")

    -- How much of its full health one bite takes
    local function bite(from, to, inflated)
        local armor = math.min((to.armor or 0) + (inflated and (to.inflateArmor or 0.4) or 0), 0.8)
        return (from.dmg or 0) * (from.biteMul or 1) * (1 - armor * (1 - (from.ap or 0))) / math.max(to.hp or 1, 1)
    end
    swim.bite = bite
    local function bites(health, each) return each > 0 and math.max(1, math.ceil(health / each - 0.001)) or 99 end
    local group, players -- the game's list of friends in your group, and which animals are players
    local function findGroup()
        for _, value in ipairs(env.getgc(true)) do
            if type(value) == "table" and type(rawget(value, "allyU")) == "table" and type(rawget(value, "who")) == "function" then
                group = value
                for _, list in pairs(getUpvalues(value.who)) do
                    if type(list) == "table" then
                        local _, first = next(list)
                        if type(first) == "number" then players = list end
                    end
                end
                return
            end
        end
    end

    local me, near, target, hurt = nil, {}, nil, false
    local strike -- a dive on the target: { id, phase = "climb" / "dive" / "bite", since, fell }
    local left, bestDist, bestAt = {}, nil, 0 -- targets that got away, and until when to leave them alone
    local function look(fish, copy, list, state)
        local mine, out = Shared.Animals[fish.animal], {}
        local health = state and tonumber(state.hp) and tonumber(state.maxhp) and state.hp / math.max(state.maxhp, 1) or copy.hp or 1
        for id, other in pairs(list) do
            local kind = other ~= copy and type(other) == "table" and (other.real or other.animal)
            local animal = kind and Shared.Animals[kind]
            if animal and type(other.tx) == "number" and bit32.band(other.flags or 0, 1 + 16) == 0 and not Shared.immune(fish.animal, kind, fish.school, other.school) then
                local user = players and players[id]
                local friend = other.ally or (group and ((group.ally and group.ally[id]) or (user and group.allyU[user])))
                local dist = math.sqrt((other.tx - fish.x) ^ 2 + (other.ty - fish.y) ^ 2)
                if not friend and dist < 400 then
                    local you = bites(other.hp or 1, bite(mine, animal, bit32.band(other.flags or 0, 8) ~= 0))
                    local them = bites(health, bite(animal, mine, state and state.inflated))
                    table.insert(out, { id = id, rec = other, kind = kind, tier = animal.tier or 1, player = user ~= nil, dist = dist, you = you, them = them, wins = you < them, fly = animal.fly })
                end
            end
        end
        table.sort(out, function(a, b) return a.dist < b.dist end)
        return out, health
    end
    local function allowed(it, fish)
        local far = strike and strike.id == it.id and strike.phase ~= "bite" and reach + 90 or reach -- climbing for a dive takes it further away
        if it.dist > far or (left[it.id] or 0) > os.clock() or (onlyWins and not it.wins) then return false end
        if (who == "Players" and not it.player) or (who == "Not players" and it.player) then return false end
        local x, y = it.rec.tx, it.rec.ty
        return (y < 0 or Shared.Animals[fish.animal].fly) and Shared.homeOk(fish.animal, Shared.biomeAt(x, y)) and true or false
    end
    local function choose(fish)
        local best, score, checked = nil, 0, 0
        for _, it in ipairs(near) do
            if allowed(it, fish) then
                local s = (it.tier + 2) / (it.you + 1) / (it.dist + 25)
                if target and target.id == it.id then s *= 1.6 end -- don't keep changing
                if s > score and checked < 15 then
                    checked += 1
                    if it.dist < 20 or swim.clearPath(fish, it.rec.tx, it.rec.ty) then best, score = it, s end
                end
            end
        end
        return best
    end

    -- Dive Strike. The game starts a dive by itself when a bird above the water aims steeply down, lets you steer it, and makes
    -- the first bite count for more the faster you fall. After that hit, plain biting does more than climbing up again would.
    local HEIGHT = 50
    local function diveStep(fish, it, clock)
        local animal = Shared.Animals[fish.animal]
        local dive = animal.picado
        if not (diving and animal.fly and type(dive) == "table" and ((dive.bite or 0) > 0 or (dive.dmg or 0) > 0)) then strike = nil; return end
        local function go(phase) strike = { id = it.id, phase = phase, since = clock }; bestAt = clock end
        local x, y = it.rec.tx, it.rec.ty
        local function canDive()
            return y > -60 and y < 10 and swim.clearPath(fish, x, HEIGHT) and swim.clearPath({ animal = fish.animal, x = x, y = HEIGHT }, x, y)
        end
        if not strike or strike.id ~= it.id then go(it.dist > 25 and canDive() and "climb" or "bite") end
        if strike.phase == "climb" then
            local drop = fish.y - y
            if fish.y >= HEIGHT * 0.8 and math.abs(x - fish.x) < drop * 0.8 then go("dive")
            elseif clock - strike.since > 7 or y <= -60 then go("bite") end
        elseif strike.phase == "dive" then
            if fish.dive then strike.fell = true end
            if (strike.fell and not fish.dive) or (not strike.fell and clock - strike.since > 1.5) or clock - strike.since > 6 then go("bite") end
        elseif it.dist > 40 and clock - strike.since > 1.5 and canDive() then
            go("climb")
        end
    end

    local goal
    local function reset() me, near, target, goal, hurt, strike = nil, {}, nil, nil, false, nil end
    local function plan()
        local fish, copy, list, state = readFish()
        if not (fish and copy and Shared.Animals[fish.animal]) or (state and state.ghost) then
            reset()
            return grid.setMany({ target = "-", you = "-", them = "-" })
        end
        me = fish
        local health
        near, health = look(fish, copy, list, state)
        if health * 100 < escapeAt then hurt = true elseif health * 100 >= math.min(escapeAt + 35, 95) then hurt = false end

        local clock, before = os.clock(), target
        target = hunting and not (escape and hurt) and choose(fish) or nil
        if target then
            if not before or before.id ~= target.id or target.dist < bestDist - 2 or target.dist < 15 then
                bestDist, bestAt = target.dist, clock
            elseif clock - bestAt > 5 then -- too fast, or something is in the way
                left[target.id], target = clock + 10, nil
            end
        end
        if target then diveStep(fish, target, clock) else strike = nil end
        for id, untilT in pairs(left) do if untilT < clock then left[id] = nil end end

        goal = nil
        if target or (escape and hurt) then
            local away
            if escape and hurt then
                local dangers = {}
                for _, it in ipairs(near) do if it.dist < 110 then table.insert(dangers, { x = it.rec.tx, y = it.rec.ty, reach = 110 }) end end
                away = swim.awayFrom(fish, dangers)
            end
            if away or target then goal = not (strike and strike.phase == "dive") and swim.forAir(fish, state) or away or { target = target } end
        end
        local first = target or near[1]
        grid.setMany({
            target = target and animalName(target.kind) .. " " .. target.tier or goal and "Escaping" or "-",
            you = first and tostring(first.you) or "-", them = first and tostring(first.them) or "-",
        })
    end
    -- Where to swim right now. Auto Eat's steering asks this first.
    function swim.fight()
        if not (goal and me) then return nil end
        if not goal.target then return goal.x, goal.y, me end
        local rec = goal.target.rec
        local x, y = rec.x or rec.tx, rec.y or rec.ty
        local phase = strike and strike.phase
        if phase == "climb" then return x + (tonumber(rec.vX) or 0), HEIGHT + 5, me end
        local time = math.min(math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2) / (phase == "dive" and 75 or 40), phase == "dive" and 1.5 or 0.8) -- aim where it is going to be
        x, y = x + (tonumber(rec.vX) or 0) * time, y + (tonumber(rec.vY) or 0) * time
        return x, Shared.Animals[me.animal].fly and y or math.min(y, -1), me
    end

    local layer = Instance.new("Frame")
    layer.Name, layer.Size, layer.BackgroundTransparency, layer.ZIndex = "FightInfo", UDim2.fromScale(1, 1), 1, 0
    layer.Parent = UI.ScreenGui
    local GREEN, ORANGE, RED = Color3.fromRGB(80, 220, 130), Color3.fromRGB(255, 176, 84), Color3.fromRGB(255, 92, 92)
    local tags = {}
    local ring, line = Instance.new("Frame"), Instance.new("UIStroke")
    ring.Name, ring.AnchorPoint, ring.Size, ring.BackgroundTransparency, ring.Visible = "Target", Vector2.new(0.5, 0.5), UDim2.fromOffset(46, 46), 1, false
    local round = Instance.new("UICorner")
    round.CornerRadius = UDim.new(1, 0)
    line.Thickness, line.Color = 2, RED
    round.Parent, line.Parent, ring.Parent = ring, ring, layer
    UI:track(RunService.RenderStepped:Connect(function()
        local cam, shown, ringed = workspace.CurrentCamera, 0, false
        if me and cam then
            local size = layer.AbsoluteSize
            for _, it in ipairs(near) do
                local wanted = target and it.id == target.id
                if (info and shown < 8 and it.dist < 250) or wanted then
                    local at = cam:WorldToScreenPoint(Vector3.new(it.rec.x or it.rec.tx, it.rec.y or it.rec.ty, 0))
                    if at.X > 0 and at.Y > 0 and at.X < size.X and at.Y < size.Y then
                        if wanted then ring.Position, ringed = UDim2.fromOffset(at.X, at.Y), true end
                        if info then
                            shown += 1
                            local t = tags[shown]
                            if not t then
                                t = Instance.new("TextLabel")
                                t.AnchorPoint, t.Size, t.BackgroundTransparency, t.ZIndex = Vector2.new(0.5, 0), UDim2.fromOffset(160, 16), 1, 0
                                t.Font, t.TextSize, t.TextStrokeTransparency = Enum.Font.BuilderSansBold, 14, 0.4
                                t.Parent = layer
                                tags[shown] = t
                            end
                            t.Position, t.Visible = UDim2.fromOffset(at.X, at.Y + 28), true
                            t.TextColor3 = it.you > it.them and RED or it.you * 1.3 > it.them and ORANGE or GREEN
                            t.Text = ("You %d · Them %d"):format(it.you, it.them)
                        end
                    end
                end
            end
        end
        for i = shown + 1, #tags do tags[i].Visible = false end
        ring.Visible = ringed
    end))
    UI:onUnload(function() hunting, escape, goal = false, false, nil; layer:Destroy() end)

    local told, tries, nextTry = false, 0, 0
    UI:loop(0.1, function()
        if not (speedMult and Shared and getUpvalues) or told then return end
        if not players and tries < 5 and os.clock() >= nextTry and env.getgc then
            tries, nextTry = tries + 1, os.clock() + 4
            pcall(findGroup)
        end
        local ok, problem = pcall(plan)
        if ok then return end
        reset()
        told = true
        warn("[Fish Evolve] Combat: " .. tostring(problem))
        UI:notify("Combat stopped", "The game has changed, so this hub needs an update.", "danger", 10)
    end)
end

-- === EVOLVE HELPER ===
-- state.evolve is the list on the game's own evolution menu, state.locked what you haven't discovered yet, and
-- state.evolveOk[id] is false for what can't live where you are now
do
    local tellMe, autoEvolve, byDamage = true, false, false
    local group = tabEvolve:addGroup("Evolve Helper", true)
    local grid = group:addStatGrid({
        { id = "now", label = "Now", value = "-" },
        { id = "left", label = "Next Tier", value = "-" },
        { id = "best", label = "Best Choice", value = "-" },
    }, 3)
    local choices = group:addLabel("Your choices show up here when you can evolve.")
    local button = group:addButton("Evolve", "Picks the best choice, the same as clicking it in the game's menu.", "Evolve", nil)
    local settings = tabEvolve:addGroup("Options", true)
    settings:addToggle("Tell Me", "A message when you can evolve, with the best choice.", true, function(on) tellMe = on end, "evolveTell")
    settings:addToggle("Evolve For Me", "Takes the best choice after 2 seconds.", false, function(on) autoEvolve = on end, "evolveAuto")
    settings:addDropdown("Best Means", nil, { "Most XP", "Most damage" }, 1, function(v) byDamage = v == "Most damage" end, "evolveBy")
    settings:addLabel("XP: from the food around you right now, counting each animal's bonuses. Damage: one bite on animals of the next tier, counting their armor, without special abilities.")

    local ranked, since, lastTry, tries, triedTier, toldFor = {}, nil, 0, 0, nil, nil
    local function special(id) -- these open a menu of their own
        return (Shared.isT11B and Shared.isT11B(id)) or (Shared.mosaLine and Shared.mosaLine(id)) or false
    end
    -- One bite, averaged over everybody of that tier
    local function damage(id, tier)
        local sum, n = 0, 0
        for _, other in pairs(Shared.Animals) do
            if type(other) == "table" and other.tier == tier and other.hp then sum, n = sum + swim.bite(Shared.Animals[id], other) * other.hp, n + 1 end
        end
        return n > 0 and sum / n or Shared.Animals[id].dmg or 0
    end
    local function evolve()
        local pick = ranked[1]
        if not pick then return UI:notify("Not yet", "You can't evolve right now.", "info") end
        if not pick.ok then return UI:notify("Not here", "None of your choices can live here. Swim to another area first.", "warning", 6) end
        if special(pick.id) then return UI:notify("Choose it in the game", animalName(pick.id) .. " has a menu of its own.", "info", 6) end
        local remote = finGame and rawget(finGame, "Evolve")
        if remote then remote:FireServer(pick.id) end
    end
    UI:track(button.Activated:Connect(evolve))
    UI:loop(0.5, function()
        local ok, me, copy, _, state
        if speedMult and Shared then ok, me, copy, _, state = pcall(readFish) end
        if not (ok and me and copy and state and Shared.Animals[me.animal]) then
            ranked, since, toldFor = {}, nil, nil
            return grid.setMany({ now = "-", left = "-", best = "-" })
        end
        local xp, need, open = tonumber(state.xp) or 0, tonumber(state.nextXP), {}
        local tier = tonumber(state.tier) or Shared.Animals[me.animal].tier
        local function worthOf(id)
            if byDamage then return damage(id, math.min(tier + 1, 11)) end
            return foodWorth and foodWorth(me, id) or 0
        end
        for _, id in ipairs(type(state.evolve) == "table" and state.evolve or {}) do
            if Shared.Animals[id] and not (state.locked and state.locked[id]) then
                table.insert(open, { id = id, ok = not (state.evolveOk and state.evolveOk[id] == false), worth = worthOf(id) })
            end
        end
        table.sort(open, function(a, b)
            if a.ok ~= b.ok then return a.ok end
            if a.worth ~= b.worth then return a.worth > b.worth end
            return a.id < b.id
        end)
        ranked = open
        local text
        if #open == 0 then
            since = nil
            text = need and "Your choices show up here when you can evolve." or "This is the highest tier for this animal."
        else
            local base, lines = worthOf(me.animal), {}
            for i, it in ipairs(open) do
                local note = not it.ok and "can't live here, swim to another area" or nil
                if not note then
                    local change = base > 0 and math.floor((it.worth / base - 1) * 100 + 0.5) or nil
                    note = change and (change == 0 and "the same " or ("%+d%% "):format(change)) .. (byDamage and "bite damage" or "XP from this food") or "no food near to compare"
                end
                table.insert(lines, ("%d. %s: %s"):format(i, animalName(it.id), note))
            end
            text = table.concat(lines, "\n")
        end
        if choices.Text ~= text then choices.Text = text end
        grid.setMany({
            now = animalName(me.animal) .. " " .. tostring(tier),
            left = need and (xp >= need and "Ready!" or tostring(math.ceil(need - xp)) .. " XP") or "Highest",
            best = open[1] and open[1].ok and animalName(open[1].id) or "-",
        })
        if #open == 0 or not open[1].ok then return end
        local clock = os.clock()
        since = since or clock
        local key = me.animal .. tier
        if triedTier ~= key then triedTier, tries = key, 0 end
        if autoEvolve then
            if clock - since >= 2 and clock - lastTry >= 4 and tries < 3 and not special(open[1].id) then
                lastTry, tries = clock, tries + 1
                evolve()
            end
        elseif tellMe and toldFor ~= key and clock - since >= 1 then
            toldFor = key
            UI:notify("You can evolve", "Best here: " .. animalName(open[1].id) .. ".", "success", 8, { actionText = "Evolve", onAction = evolve })
        end
    end)
end

-- === TOOLS ===
local tools = tabTools:addGroup("Tools", true)
local antiAfk = true
tools:addToggle("Anti-AFK", "Roblox won't kick you for standing still.", true, function(on) antiAfk = on end, "antiAfk")
UI:track(LocalPlayer.Idled:Connect(function()
    if not antiAfk then return end
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
end))
tools:addButton("Default Hub", "Opens next to this one: auto-rejoin, server hop, FPS limit, Record Actions and Copy Prompt.", "Open", function()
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
