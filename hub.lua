-- Universal Hub: run this one script everywhere. It loads the right hub for the game you are in,
-- and the default hub (universal.lua) in every other game.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/universal-hub/main/hub.lua", true))()
--
-- The "true" matters: without it Roblox hands out the first copy it downloaded until you close the game, so you miss updates.

-- === YOUR GAMES ===
-- To add one: join the game, open the default hub > New Hub > "Copy Line for hub.lua", paste it here and fill in the url.
-- The number is the GameId. It is the same in every place of a game, unlike the PlaceId.
local GAMES = {
    [767752328] = { name = "SPTS", url = "https://raw.githubusercontent.com/Qryptic0/spts-testing/main/spts_utility.lua" },
    [10775510971] = { name = "Fish Evolve", url = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/fish_evolve.lua" },
    [10768172922] = { name = "RoWorld [World PvP]", url = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/roworld.lua" },
}
local DEFAULT = { name = "Universal Hub", url = "https://raw.githubusercontent.com/Qryptic0/universal-hub/main/universal.lua" }

-- AutoExec and a queued teleport script can both start this in the same second
local env = (type(getgenv) == "function" and getgenv()) or _G
if env._UniversalHubStart and os.clock() - env._UniversalHubStart < 5 then return end
env._UniversalHubStart = os.clock()

if not game:IsLoaded() then game.Loaded:Wait() end
while not game:GetService("Players").LocalPlayer do task.wait() end

local function say(text)
    warn("[Universal Hub] " .. text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Universal Hub", Text = text, Duration = 8 })
    end)
end

-- Returns the hub ready to run, or nil and why not
local function fetch(hub)
    local why
    for try = 1, 3 do
        local ok, src = pcall(function() return game:HttpGet(hub.url, true) end)
        if ok and type(src) == "string" and #src > 0 and not src:find("^%d%d%d: ") then
            local fn, err = loadstring(src, "=" .. hub.name)
            if fn then return fn end
            return nil, "has an error: " .. tostring(err)
        end
        why = "could not be downloaded (" .. tostring(src):sub(1, 80) .. ")"
        if try < 3 then task.wait(try) end
    end
    return nil, why
end

local hub = GAMES[game.GameId] or DEFAULT
local run, why = fetch(hub)
if not run and hub ~= DEFAULT then
    say(hub.name .. " " .. why .. ". Loading the default hub instead.")
    hub = DEFAULT
    run, why = fetch(hub)
end
if not run then return say(hub.name .. " " .. why) end

-- A hub that stops halfway may already be on screen, so the default hub is not put on top of it
local ok, err = xpcall(run, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
if not ok then
    say(hub.name .. " stopped while starting. Press F9 for details.")
    warn(err)
end
