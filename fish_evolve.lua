-- Fish Evolve hub, made with Cool GUI. Loaded by hub.lua when you join the game.
--
-- How the game moves you: there is no Roblox character. FinClient works out your speed as
--   BASE_SPEED * your animal's speed * speedMult
-- moves the fish on your own PC and sends the position to the server about 30 times a second.
-- speedMult asks FinShared.bloodMoonMul("spd") for the Blood Moon speed bonus, and nothing else asks for "spd",
-- so that one function is where the slider goes in. Other players, bites and skills are not touched.

local CoolGUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/library.lua"))()
local DEFAULT_HUB = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local env = (type(getgenv) == "function" and getgenv()) or _G

local UI = CoolGUI.new({
    title        = "Fish Evolve",
    subtitle     = "Speed, view and food",
    version      = "v1.5",
    glyph        = "F",
    theme        = "obsidian",
    configFolder = "FishEvolve",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catMisc = UI:addCategory("Main"), UI:addCategory("Misc")
local tabFish = UI:addTab("Fish", catMain, { icon = "bolt" })
local tabFood = UI:addTab("Food", catMain, { icon = "target" })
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

-- === ABILITY ===
-- Holding boost charges the ability: the game notes when you started (chargeStart), and on release sends how much of a second
-- that was. Half a second is enough for the ability. Moving the start back makes the charge fill faster.
-- Boosts refill by eating, and the server counts them, so the most this can do is use each one the moment it is there.
local quickOn, quickPercent, repeatOn, myFish = false, 50, false, nil
local finGame, readState -- the game's own table of functions, and your numbers; both found further down
local ability = tabFish:addGroup("Ability", true)
ability:addToggle("Faster Ability", "Charges your ability sooner while you hold boost.", false, function(on) quickOn = on end, "quickOn")
ability:addSlider("Charge Time", "100% is normal. Double-click the number to type 5 to 100.", 20, 100, quickPercent, function(v) quickPercent = v end, { step = 5, suffix = "%", flag = "quick", typeMin = 5, typeMax = 100, typeStep = 1 })
ability:addToggle("Repeat While Held", "Keep holding boost: it goes off again as soon as you have one ready.", false, function(on) repeatOn = on end, "repeatOn")
ability:addLabel("Boosts refill when you eat, not with time, and the server counts them. More food means more abilities, so Auto Eat helps. With a charge time below 20% almost every quick tap becomes the ability.")
do
    local began, set -- when you really started to hold, and what this made of it
    UI:track(RunService.Heartbeat:Connect(function()
        local me = myFish
        if not (me and rawget(me, "charging") and type(me.chargeStart) == "number") then set = nil; return end
        if me.chargeStart ~= set then began = me.chargeStart end -- a new hold
        if not quickOn then
            if set then me.chargeStart = began end
            set = nil
            return
        end
        local now = os.clock()
        set = now - (now - began) * 100 / quickPercent
        me.chargeStart = set
    end))

    -- Repeat: lets go and presses again for you, through the function the game made for gamepads
    local Input = game:GetService("UserInputService")
    local heldSince, nextPress = nil, 0
    local function isBoost(input) return input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.Space end
    UI:track(Input.InputBegan:Connect(function(input, taken)
        if isBoost(input) and not taken then heldSince = os.clock()
        elseif input.UserInputType == Enum.UserInputType.MouseButton2 then heldSince = nil end -- the game's own way to call it off
    end))
    UI:track(Input.InputEnded:Connect(function(input) if isBoost(input) then heldSince = nil end end))
    UI:track(Input.WindowFocusReleased:Connect(function() heldSince = nil end))
    UI:track(RunService.Heartbeat:Connect(function()
        local me, now = myFish, os.clock()
        if not (repeatOn and heldSince and me and finGame and readState and Shared) then return end
        local animal = Shared.Animals[me.animal]
        if not animal then return end
        if me.charging then
            local need = math.max(tonumber(me.chargeNeed) or 0.5, animal.yawn and animal.yawn.charge or 0) + 0.03
            if (me.bars or 0) >= 1 and now - me.chargeStart >= need then
                nextPress = now + 0.32 -- the game ignores a boost within 0.3 seconds of the last one
                pcall(finGame.padBoost, false)
            end
            return
        end
        -- For these, pressing again would stop or drop what they are doing
        if animal.ball or animal.jet or animal.inflate or animal.spray or animal.megaBar then return end
        if now < nextPress or now - heldSince < 0.35 or (me.bars or 0) < 1 or now < (me.yawnLock or 0) then return end
        local state = readState()
        if not state or state.grabbing or state.grabbedBy or state.swallowed or state.orcaGrab or state.net or me.ride or me.grabHold then return end
        nextPress = now + 0.32
        pcall(finGame.padBoost, true)
    end))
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

readState = function()
    local ok, _, _, _, state = pcall(readFish)
    return ok and state or nil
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
    myFish = ok and copy and me or nil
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

-- === FOOD ===
-- FinFood keeps every piece of food near you in one table, and FinShared knows what each is worth. The server gives the XP when
-- your mouth touches food, so all this can do is swim there. It steers with the game's own gamepad input: the "Joy" (a direction)
-- and "PadOn" attributes on the FinHUD screen, which FinClient reads instead of the mouse.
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
                if type(rawget(value, "padBoost")) == "function" then finGame = value end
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
    local function biggerNear(me, list, copy)
        local out, mine = {}, Shared.Animals[me.animal].tier or 1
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
        if not (autoEat and goal and fish) then return letGo() end
        local x, y = goal.x, goal.y
        if goal.food then
            local ok, fx, fy = pcall(foodAt, goal.food, workspace:GetServerTimeNow())
            if ok and fx then x, y = fx, fy end
        end
        local dx, dy = x - fish.x, y - fish.y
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
        local dangers = careful and biggerNear(me, list, copy) or {}
        best = (autoEat or marks or UI.Root.Visible) and rank(me, dangers) or {}
        local target = best[1]
        if goal and goal.food then -- don't keep changing between two that are about as good
            for _, it in ipairs(best) do if it.id == goal.id and target.score < it.score * 1.5 then target = it end end
        end
        goal = forAir(me, state) or awayFrom(me, dangers) or target
        -- Not getting any closer? Then something is in the way: leave this one for a while
        local clock = os.clock()
        if not (autoEat and goal and goal.food) then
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
    local ok, src = pcall(function() return game:HttpGet(DEFAULT_HUB, true) end)
    local fn = ok and loadstring(src, "=Universal Hub")
    if not fn then return UI:notify("Could not open", "The default hub did not download. Try again.", "danger") end
    fn()
end)

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
