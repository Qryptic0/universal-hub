-- GAME NAME hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (say where each fact comes from: its scripts, a recording, or tried live, with the date):
--   ...
-- Left alone on purpose: remotes for admins and developers, everything that costs Robux.
-- Not tried live: everything.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.12/library.lua"))()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = game:GetService("Players").LocalPlayer

local UI = CoolGUI.new({
    title        = "Game Name",
    subtitle     = "Yoki",
    version      = "v1.0",
    glyph        = "G",
    theme        = "obsidian",
    configFolder = "GameName", -- its own name: two hubs with the same one replace each other
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/universal-hub/main/kit.lua"))()(UI)

local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabFarm = UI:addTab("Farm", catMain, { icon = "coin" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
-- Everything that touches the game goes here, so an update of the game breaks one place.
-- Look things up when you need them and expect nil: the game loads late and changes.
local function coins()
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Coins")
    return value and value.Value or 0
end
local function sell()
    local remote = ReplicatedStorage:FindFirstChild("Sell")
    if not remote then error("the Sell remote is gone", 0) end -- kit.auto tells the user and switches itself off
    remote:FireServer()
end

-- === FARM ===
local farm = tabFarm:addGroup("Farm", true)
kit.toggle(farm, "Auto Sell", "Sells what you carry every few seconds.", "autoSell", false)
kit.auto("autoSell", 2, sell)
local grid = farm:addStatGrid({ { id = "coins", label = "Coins", value = "0" } }, 1)
UI:loop(1, function() grid.set("coins", tostring(coins())) end)

-- === MOVEMENT AND TOOLS ===
local move = tabMove:addGroup("Movement", true)
kit.walkSpeed(move)
kit.fly(move)
kit.players(tabMove:addGroup("Players", true))
kit.tools(tabTools:addGroup("Tools", true))

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
