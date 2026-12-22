-- Fish Evolve hub, made with Cool GUI. Loaded by hub.lua when you join the game.
--
-- How the game moves you: there is no Roblox character. FinClient works out your speed as
--   BASE_SPEED * your animal's speed * speedMult
-- moves the fish on your own PC and sends the position to the server about 30 times a second.
-- speedMult asks FinShared.bloodMoonMul("spd") for the Blood Moon speed bonus, and nothing else asks for "spd",
-- so that one function is where the slider goes in. Other players, bites and skills are not touched.

local CoolGUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.11/library.lua"))()
local DEFAULT_HUB = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local env = (type(getgenv) == "function" and getgenv()) or _G

local UI = CoolGUI.new({
    title        = "Fish Evolve",
    subtitle     = "Speed and view",
    version      = "v1.2",
    glyph        = "F",
    theme        = "obsidian",
    configFolder = "FishEvolve",
    toggleKey    = Enum.KeyCode.RightShift,
})
local catMain, catMisc = UI:addCategory("Main"), UI:addCategory("Misc")
local tabFish = UI:addTab("Fish", catMain, { icon = "bolt" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "server" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === SPEED ===
local speedOn, percent = false, 125
local speed = tabFish:addGroup("Speed", true)
local speedSwitch = speed:addToggle("Change Speed", "Right-click this switch to give it a key or mouse button.", false, function(on) speedOn = on end, "speedOn")
local speedSlider = speed:addSlider("Swim Speed", "100% is normal. Start low: a big jump is easier to notice.", 50, 300, percent, function(v) percent = v end, { step = 5, suffix = "%", flag = "speed" })
speed:addLabel("Works for every animal, also after you evolve or respawn. Walking on land stays at normal speed.")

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
view:addSlider("Field of View", "100% is normal. Higher shows more of the sea around you.", 70, 300, viewPercent, function(v) viewPercent = v end, { step = 5, suffix = "%", flag = "fov" })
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
-- Returns your fish and the server's copy (nil until you play)
local function readFish()
    local me, records, ids = nil, {}, {}
    for _, value in pairs(getUpvalues(speedMult)) do
        if type(value) == "number" then
            table.insert(ids, value)
        elseif type(value) == "table" then
            if rawget(value, "animal") and rawget(value, "lastSend") then me = value else table.insert(records, value) end
        end
    end
    for _, id in ipairs(ids) do
        for _, list in ipairs(records) do
            local copy = rawget(list, id)
            if type(copy) == "table" and type(rawget(copy, "tx")) == "number" then return me, copy end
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
