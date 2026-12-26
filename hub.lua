-- Yoki: run this one script everywhere. It loads the right hub for the game you are in,
-- and the default hub (universal.lua) in every other game.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/yoki/main/hub.lua", true))()
--
-- The "true" matters: without it Roblox hands out the first copy it downloaded until you close the game, so you miss updates.

-- === YOUR GAMES ===
-- To add one: join the game, open the default hub > New Hub > "Copy Line for hub.lua", paste it here. The url in it is where the script must be uploaded.
-- The number is the GameId. It is the same in every place of a game, unlike the PlaceId.
-- "has" is optional: switches of the default hub (their flag names) that this hub has too. They stay off while both are open.
local GAMES = {
    [767752328] = { name = "SPTS", url = "https://raw.githubusercontent.com/Qryptic0/spts-testing/main/spts_utility.lua",
        has = { "noclip", "zoom", "clickGo", "fullBright", "noFog", "lowGraphics", "fpsOn", "esp" } },
    [10775510971] = { name = "Fish Evolve", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/fish_evolve.lua",
        has = { "fovOn" } },
    [10768172922] = { name = "RoWorld [World PvP]", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/roworld.lua" },
    [66654135] = { name = "Murder Mystery 2", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/murder_mystery_2.lua",
        has = { "speedOn", "fly", "noclip", "esp" } },
    [5497606909] = { name = "Call of Mini Zombies 2", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/call_of_mini_zombies_2.lua",
        has = { "speedOn", "fovOn" } },
    [10209534490] = { name = "Chicken Farm", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/chicken_farm.lua",
        has = { "speedOn" } },
    [10768652372] = { name = "GloryBound", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/glorybound.lua",
        has = { "speedOn", "fly", "esp" } },
    [540856839] = { name = "Treasure Hunt Simulator", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/treasurehunt.lua",
        has = { "speedOn", "fly" } },
    [703124385] = { name = "Tower of Hell", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/tower_of_hell.lua",
        has = { "speedOn", "airJump", "fly", "noclip" } },
    [10766845655] = { name = "Piano Rhythm Tiles", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/piano_rhythm_tiles.lua" },
    [65241] = { name = "Natural Disaster Survival", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/natural_disaster_survival.lua" },
    [9965411707] = { name = "Noob Incremental", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/noob_incremental.lua" },
    [7326934954] = { name = "Survive 99 Nights", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/survive_99_nights.lua",
        has = { "speedOn", "fly", "noclip", "esp" } },
    [10766075166] = { name = "Ascendia Online", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/ascendia_online.lua",
        has = { "esp" } },
}
local HUB_URL = "https://raw.githubusercontent.com/Qryptic0/yoki/main/hub.lua"
local DEFAULT = { name = "Yoki", url = "https://raw.githubusercontent.com/Qryptic0/yoki/main/universal.lua" }

-- AutoExec and a queued teleport script can both start this in the same second
local env = (type(getgenv) == "function" and getgenv()) or _G
if env._UniversalHubStart and os.clock() - env._UniversalHubStart < 5 then return end
env._UniversalHubStart = os.clock()

if not game:IsLoaded() then game.Loaded:Wait() end
while not game:GetService("Players").LocalPlayer do task.wait() end

local function say(text)
    warn("[Yoki] " .. text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Yoki", Text = text, Duration = 8 })
    end)
end

-- === BACKUP ===
-- Everything that worked is kept in the executor's workspace folder, so hubs also start when GitHub is down
local FOLDER = "UniversalHub_Backup"
local function fileOf(url)
    return FOLDER .. "/" .. url:gsub("^https://raw%.githubusercontent%.com/", ""):gsub("%.lua$", ""):gsub("[^%w%-]", "_") .. ".lua"
end
local function kept(url)
    local ok, src = pcall(function() return env.isfile(fileOf(url)) and env.readfile(fileOf(url)) end)
    return ok and type(src) == "string" and src ~= "" and loadstring(src) and src or nil
end
local function keep(url, src)
    pcall(function()
        if env.isfile(fileOf(url)) and env.readfile(fileOf(url)) == src then return end
        if not env.isfolder(FOLDER) then env.makefolder(FOLDER) end
        env.writefile(fileOf(url), src)
    end)
end

-- === DOWNLOAD ===
-- Returns the text, or nil and why not
local function download(url, tries)
    local why
    for try = 1, tries do
        local ok, src
        task.spawn(function()
            local good, got = pcall(function() return game:HttpGet(url, true) end)
            ok, src = good, got
        end)
        local from = os.clock()
        while ok == nil and os.clock() - from < 20 do task.wait() end
        if ok and type(src) == "string" and #src > 0 and not src:find("^%d%d%d: ") then return src end
        why = "could not be downloaded (" .. (ok == nil and "no answer" or tostring(src):sub(1, 80)) .. ")"
        if try < tries then task.wait(try) end
    end
    return nil, why
end

-- For files a hub needs, like the library. Hubs call it through env._UniversalHub.get
local function get(url)
    local old = kept(url)
    if old and url:find("/refs/tags/", 1, true) then return old end -- a released version never changes: no need to wait for it again
    local src = download(url, old and 1 or 3)
    if src and loadstring(src) then
        keep(url, src)
        return src
    end
    return old
end

-- === START ===
local old = env._UniversalHub
local api = { get = get, running = old and old.running or {} } -- running: hub name -> { hub, src, ui }
env._UniversalHub = api

-- The key that shows and hides the window: Settings > Toggle UI Key in any hub. One choice for all hubs, kept for next time
local KEY_FILE = FOLDER .. "/toggle_key.txt"
local function savedKey() -- true and the key (nil when cleared), or false when you never changed it
    local ok, text = pcall(function() return env.isfile(KEY_FILE) and env.readfile(KEY_FILE) end)
    if not ok or type(text) ~= "string" then return false end
    if text == "none" then return true, nil end
    local kind, name = text:match("^(%w+)%.(%w+)$")
    local found, key = pcall(function() return Enum[kind][name] end)
    if found and key then return true, key end
    return false
end
local function shareKey(hub, ui)
    if type(ui.setToggleKey) ~= "function" then return end
    if hub == DEFAULT and api.gameHub() then return end -- next to a game's hub it keeps its own key, or one key would move both windows
    local set = ui.setToggleKey
    local have, key = savedKey()
    if have then pcall(set, ui, key) end
    function ui:setToggleKey(new)
        set(ui, new)
        pcall(function()
            if not env.isfolder(FOLDER) then env.makefolder(FOLDER) end
            env.writefile(KEY_FILE, new and tostring(new):gsub("^Enum%.", "") or "none")
        end)
    end
end

-- Runs a hub. If it stops halfway, its window is closed again
local function run(hub, src)
    local fn, err = loadstring(src, "=" .. hub.name)
    if not fn then return false, "has an error: " .. tostring(err) end
    local before = {}
    for name, window in pairs(env._CoolGUI_Hubs or {}) do before[name] = window end
    local ok, ui = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
    if not ok then
        warn(ui)
        for name, window in pairs(env._CoolGUI_Hubs or {}) do
            if before[name] ~= window then pcall(window.close) end
        end
        return false, "stopped while starting"
    end
    ui = type(ui) == "table" and ui.isAlive and ui or nil
    api.running[hub.name] = { hub = hub, src = src, ui = ui }
    if ui then shareKey(hub, ui) end
    return true
end

-- Runs the newest version, or the last one that worked. Returns whether a hub is open, and what went wrong
local function start(hub, src)
    local backup = kept(hub.url)
    local why, ok
    if not src then src, why = download(hub.url, backup and 2 or 3) end
    if src then
        ok, why = run(hub, src)
        if ok then
            keep(hub.url, src)
            return true
        end
    end
    if backup and backup ~= src and run(hub, backup) then
        api.running[hub.name].skip = src -- don't offer the broken version as an update
        say(hub.name .. " " .. why .. ". Using the last version that worked.")
        return true
    end
    return false, why
end

local function isOpen(hub)
    local r = api.running[hub.name]
    return r ~= nil and r.ui ~= nil and r.ui:isAlive()
end

-- Opens the default hub next to a game's own hub
function api.openDefault()
    if isOpen(DEFAULT) then
        api.running[DEFAULT.name].ui:setVisible(true)
        return true
    end
    return start(DEFAULT)
end
-- The window of the game's own hub, or nil
function api.gameHub()
    local own = GAMES[game.GameId]
    return own and isOpen(own) and api.running[own.name].ui or nil
end
-- Should the default hub open by itself next to this game's hub? Pass true or false to change it; returns the answer
local OPEN_FILE = FOLDER .. "/open_with_" .. game.GameId .. ".txt"
function api.openWith(on)
    if on ~= nil then
        pcall(function()
            if not env.isfolder(FOLDER) then env.makefolder(FOLDER) end
            env.writefile(OPEN_FILE, on and "yes" or "no")
        end)
    end
    local ok, text = pcall(function() return env.isfile(OPEN_FILE) and env.readfile(OPEN_FILE) end)
    return ok and text == "yes"
end
-- Does the game's own hub already do this? The default hub then turns its own switch off, so they don't fight over it
function api.has(flag)
    local own = GAMES[game.GameId]
    return own ~= nil and own.has ~= nil and table.find(own.has, flag) ~= nil and isOpen(own)
end

local hub = GAMES[game.GameId] or DEFAULT
local ok, why = start(hub)
if not ok then
    say(hub.name .. " " .. why .. (hub ~= DEFAULT and ". Loading the default hub instead." or ""))
    if hub ~= DEFAULT then
        ok, why = start(DEFAULT)
        if not ok then say(DEFAULT.name .. " " .. why) end
    end
end

if ok and hub ~= DEFAULT and api.openWith() and not isOpen(DEFAULT) then
    api.quiet = true -- it starts hidden, so it doesn't cover the game's hub
    local fine, err = start(DEFAULT)
    api.quiet = nil
    if not fine then say(DEFAULT.name .. " " .. err) end
end

-- The line in AutoExec runs this copy when GitHub is down
if ok and env.writefile then
    local src = download(HUB_URL, 1)
    if src and loadstring(src) then
        pcall(function()
            if not env.isfolder(FOLDER) then env.makefolder(FOLDER) end
            env.writefile(FOLDER .. "/hub.lua", src)
        end)
    end
end

-- === UPDATES ===
-- Looks for new versions of the open hubs. It only tells you: nothing restarts until you press Reload.
-- GitHub can mix old and new copies for 5 minutes after a change, so a new version counts once two checks in a row see it.
local EVERY, AGAIN = 15 * 60, 6 * 60
local function check(r)
    local src = download(r.hub.url, 1)
    if not src or src == r.src or src == r.skip then
        r.seen = nil
        return false
    end
    if src == r.offered then return false end
    if src ~= r.seen then
        r.seen = src
        return true -- look again soon
    end
    r.seen = nil
    if not loadstring(src) then return false end
    local told = r.offered ~= nil
    r.offered = src
    if told then return false end -- the message is still there, and Reload takes the newest
    r.ui:notify("Update ready", r.hub.name .. " has a new version. Reload when it suits you: it starts with the settings you saved.", "info", math.huge, {
        actionText = "Reload",
        onAction = function()
            task.defer(function()
                local fine, err = start(r.hub, r.offered)
                if not fine then say(r.hub.name .. " " .. err) end
            end)
        end,
    })
    return false
end
while env._UniversalHub == api do
    local soon = false
    for name, r in pairs(table.clone(api.running)) do
        if not (r.ui and r.ui:isAlive()) then
            api.running[name] = nil
        elseif r.checked and check(r) then
            soon = true
        end
        r.checked = true -- it was just downloaded, so the first look can wait
    end
    task.wait(soon and AGAIN or EVERY)
end
