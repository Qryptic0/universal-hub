-- Natural Disaster Survival hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (watched live and read from its scripts, 2026-12-25):
--   When a round starts, the server puts a StringValue "SurvivalTag" in every character that plays. Its Value is the disaster.
--     The game itself only warns 42 to 44 seconds later (Remotes.Round, "Warn Disaster"), when the disaster starts.
--   The disaster takes 75 to 90 seconds. Then "Display Survivors", 20 seconds of break, 12 for the new map.
--   Whoever still has a living character with the tag at the end has survived: workspace.ContentModel.Survivers gets their name.
--   Where you are doesn't matter: a whole tornado round on the lobby tower counted as survived (tried live).
--     A blizzard does kill you there (tried live), roof or not. Players in a closed room on the map kept their health.
--   With several disasters at once the tag names only one. ReplicatedStorage.Event ("Multi-Disaster", count, names)
--     tells all of them 5 seconds before the round.
--   MapName, next to the tag, is gone again later in the round.
--   The map is a Model in workspace.Structure. Tornado, lava and so on are put next to it, straight in workspace.Structure
--     or in a Folder there (falling meteors).
--   The RedApple tool (sold by the game) heals 15, one second after a click, and only if you still hold it by then. The server
--     allows a bite every 7.7 seconds: clicking faster or taking the apple out again does not help (tried live). It does nothing at
--     full health, but a bite just below it goes over the top, up to 115. The tool's Event says "EatAnim" when a bite is accepted.
--   Everything here only moves your own character and eats the apple. It listens to Remotes.Round and never sends anything.
-- Left alone on purpose: Remotes.Server, Sandbox and Lab (private server owners and the game's lab), and the weather machine (Robux).

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.13/library.lua"))()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local UI = CoolGUI.new({
    title        = "Natural Disaster Survival",
    subtitle     = "Yoki",
    version      = "v1.1",
    glyph        = "N",
    theme        = "obsidian",
    configFolder = "NaturalDisasterSurvival",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)

local catMain, catMisc = UI:addCategory("Main"), UI:addCategory("Misc")
local tabSurvive = UI:addTab("Survive", catMain, { icon = "shield" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- === THE GAME ===
local WARNING, DISASTER = 43, 90 -- seconds from the start of a round until the disaster, and how long that takes

local warned = {} -- names the game itself gave for this round
local function disaster() -- its name, or nil when you are not in a round
    local char, names = LocalPlayer.Character, {}
    if not char then return nil end
    for _, v in ipairs(char:GetChildren()) do
        if v.Name == "SurvivalTag" and v:IsA("StringValue") then table.insert(names, v.Value ~= "" and v.Value or "Unknown") end
    end
    if not names[1] then return nil end
    for _, name in ipairs(warned) do
        if not table.find(names, name) then table.insert(names, name) end
    end
    return table.concat(names, " + ")
end

local function towerSpot()
    local spawns = workspace:FindFirstChild("Spawns")
    local pad = spawns and spawns:FindFirstChildWhichIsA("BasePart")
    return pad and pad.Position + Vector3.new(0, 4, 0) or nil
end
local function onTower(at)
    local spot = towerSpot()
    if not spot then return false end
    return at.Y > spot.Y - 20 and (Vector3.new(at.X, 0, at.Z) - Vector3.new(spot.X, 0, spot.Z)).Magnitude < 110
end

local SCENERY = { Cloud = true, Volcano = true, Mountain = true }
local mapName
local function map() -- the map's model and the folder it is in
    local folder = workspace:FindFirstChild("Structure")
    if not folder then return nil end
    local char = LocalPlayer.Character
    local name = char and char:FindFirstChild("MapName") -- the game puts it next to the tag
    if name then mapName = name.Value end
    local model = mapName and folder:FindFirstChild(mapName)
    if model then return model, folder end
    for _, obj in ipairs(folder:GetChildren()) do -- between rounds there is only the map
        if obj:IsA("Model") and not SCENERY[obj.Name] and obj.Name ~= "TsunamiWave" then return obj, folder end
    end
    return nil, folder
end
local function landing(part) -- where a falling part comes down. Meteors fall 500 studs in about 2 seconds
    local at, speed = part.Position, part.AssemblyLinearVelocity
    local high = at.Y - 45
    if high < 20 or speed.Y > -5 then return at end
    local g = workspace.Gravity
    local time = (speed.Y + math.sqrt(speed.Y ^ 2 + 2 * g * high)) / g
    return Vector3.new(at.X + speed.X * time, 45, at.Z + speed.Z * time)
end
local function dangers() -- what the disaster itself puts on the map: { obj, part, at = where to stay away from }
    local model, folder = map()
    local list = {}
    local function add(from)
        for _, obj in ipairs(from:GetChildren()) do
            if obj:IsA("Folder") then
                add(obj) -- falling meteors have a folder of their own
            elseif obj ~= model and not SCENERY[obj.Name] then
                local part = obj:IsA("BasePart") and obj or obj:IsA("Model") and obj:FindFirstChildWhichIsA("BasePart", true) -- the tsunami is a model
                if part and part.Position.Y > 10 then table.insert(list, { obj = obj, part = part, at = landing(part) }) end -- lower is in the sea
            end
        end
    end
    if folder then add(folder) end
    return list
end

-- === THE BEST SPOT ON THE MAP ===
-- What helps against each disaster. "high": the highest roof. "cover": a closed room, low. "alone": far from others. "open": far from buildings and danger
local PLANS = {
    { "blizzard", "cover", "Get into a closed room, or you freeze." }, -- first: with a flood as well it takes a high room
    { "flood", "high", "Get as high as you can." },
    { "tsunami", "high", "Get as high as you can." },
    { "avalanche", "high", "Get as high as you can." },
    { "acid", "cover", "Get under a strong roof and stay low." },
    { "thunder", "cover", "Stay low and indoors: lightning hits high places." },
    { "sand", "cover", "Get indoors." },
    { "virus", "alone", "Stay away from other players." },
    { "tornado", "open", "Stay out of its path and away from loose buildings." },
    { "meteor", "open", "Stay out of buildings and watch the sky." },
    { "volcan", "open", "Stay away from the volcano and falling lava." },
    { "earthquake", "open", "Stay out of buildings." },
    { "fire", "open", "Stay out of buildings." },
}
local function plan(name)
    name = name:lower()
    for _, p in ipairs(PLANS) do
        if name:find(p[1], 1, true) then return p[2], p[3] end
    end
    return "open", "Stay in the open."
end

local STEP = 12
local moved = {} -- buildings that carried you off this round, like the rocket of Launch Land
local function building(part, model) -- the piece of the map a part belongs to
    while part.Parent and part.Parent ~= model do part = part.Parent end
    return part
end
local function scan() -- looks straight down on a grid over the island. Returns places to stand: { at, ground, roof, wide, on }
    local model = map()
    local island = workspace:FindFirstChild("Island")
    if not (model and island) then return {} end
    local look = RaycastParams.new()
    look.FilterType, look.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { model, island }
    local middle, size = island:GetBoundingBox()
    local spots = {}
    for x = -size.X / 2 + 10, size.X / 2 - 10, STEP do
        for z = -size.Z / 2 + 10, size.Z / 2 - 10, STEP do
            local from, above = Vector3.new(middle.Position.X + x, 400, middle.Position.Z + z), nil
            for _ = 1, 8 do -- roof, floors, ground
                local hit = workspace:Raycast(from, Vector3.new(0, 20 - from.Y, 0), look)
                if not hit or hit.Position.Y < 43 then break end -- below that are the rocks and the sea
                local ground = hit.Instance:IsDescendantOf(island)
                if hit.Normal.Y > 0.9 and (not above or above - hit.Position.Y > 7) then
                    local s = hit.Instance.Size
                    table.insert(spots, { at = hit.Position, ground = ground, roof = above ~= nil, wide = math.min(s.X, s.Z) >= 4, on = building(hit.Instance, model) })
                end
                if ground then break end
                above, from = hit.Position.Y, hit.Position - Vector3.new(0, 0.2, 0)
            end
        end
    end
    return spots
end

local function walls(at) -- on how many of 8 sides there is a wall
    local model = map()
    if not model then return 0 end
    local look = RaycastParams.new()
    look.FilterType, look.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { model }
    local n = 0
    for i = 0, 7 do
        local a = i * math.pi / 4
        if workspace:Raycast(at, Vector3.new(math.cos(a) * 40, 0, math.sin(a) * 40), look) then n += 1 end
    end
    return n
end
local function roofed(at)
    local model = map()
    if not model then return false end
    local look = RaycastParams.new()
    look.FilterType, look.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { model }
    return workspace:Raycast(at, Vector3.new(0, 200, 0), look) ~= nil
end

local function nearest(at, list)
    local best = 200
    for _, p in ipairs(list) do best = math.min(best, (Vector3.new(p.X, at.Y, p.Z) - at).Magnitude) end
    return best
end
local function bestSpot(name, me)
    local kind, spots = plan(name), scan()
    local lower = name:lower()
    local wet = lower:find("flood", 1, true) or lower:find("tsunami", 1, true)
    local danger, people, buildings = {}, {}, {}
    for _, d in ipairs(dangers()) do table.insert(danger, d.at) end
    for _, plr in ipairs(Players:GetPlayers()) do
        local root = plr ~= LocalPlayer and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if root then table.insert(people, root.Position) end
    end
    for _, s in ipairs(spots) do if not s.ground then table.insert(buildings, s.at) end end
    local best, most
    for _, s in ipairs(spots) do
        local score
        if moved[s.on] then -- never again
        elseif kind == "high" then
            score = s.wide and s.at.Y or nil
        elseif kind == "cover" then
            -- a wall more counts for more than any height
            score = s.roof and walls(s.at + Vector3.new(0, 4, 0)) * 1000 + (wet and s.at.Y or -s.at.Y) - (s.at - me).Magnitude / 50 or nil
        elseif s.ground and not s.roof then
            if kind == "alone" then score = nearest(s.at, people) else score = nearest(s.at, danger) * 2 + math.min(nearest(s.at, buildings), 40) end
        end
        if score and (not most or score > most) then best, most = s, score end
    end
    if not best then return nil, kind end
    return best.at + Vector3.new(0, 4, 0), kind, not best.ground and best.on or nil
end

-- === SURVIVE ===
local where = "Lobby Tower"
local back -- where you were on the map before this hub moved you
local spot, spotKind, spotOn, lookedAt = nil, nil, nil, 0

local function go(to)
    local _, _, root = kit.parts()
    if root and not onTower(root.Position) then back = root.CFrame end
    return kit.moveTo(CFrame.new(to.X, to.Y, to.Z))
end
local function goTower()
    local to = towerSpot()
    if not to then return UI:notify("No tower", "The lobby is not loaded yet.", "warning") end
    go(to)
end
local function goMap()
    local _, _, root = kit.parts()
    if not root then return UI:notify("No character", "Wait until you have spawned.", "warning") end
    local to = bestSpot(disaster() or "", root.Position)
    if not to then return UI:notify("No map yet", "Wait until the next map is there.", "warning") end
    go(to)
end

local hurts, towerHealth = false, 0 -- the tower turned out not to be safe this round, and your most health there
local function survive(name)
    local _, hum, root = kit.parts()
    if not root then return end
    if where == "Lobby Tower" and not hurts then
        local there = onTower(root.Position)
        if there then towerHealth = math.max(towerHealth, hum.Health) end
        if name:find("Blizzard", 1, true) or there and hum.Health < towerHealth - 15 then
            hurts = true -- from here on the best spot on the map
        else
            if not there then goTower() end
            return
        end
    end
    local off = spot and (root.Position - spot).Magnitude or math.huge
    local close = false
    if spotKind == "open" then
        local list = {}
        for _, d in ipairs(dangers()) do table.insert(list, d.at) end
        close = nearest(root.Position, list) < 45
    end
    -- a new spot when you were swept away, when danger comes close, and now and then because the map falls apart
    if os.clock() - lookedAt < (close and 0.2 or off < 25 and 10 or 0) then return end
    lookedAt = os.clock()
    if spot and off >= 25 and spotOn then moved[spotOn] = true end
    local to, kind, on = bestSpot(name, root.Position)
    if not to then return end
    if spot and off < 25 and not close then
        if kind == "high" and to.Y - spot.Y < 8 then return end
        if kind == "cover" and spotKind == kind and roofed(root.Position) and walls(root.Position) >= 7 then return end
        if kind == spotKind and kind ~= "high" and kind ~= "cover" then return end
    end
    spot, spotKind, spotOn = to, kind, on
    go(to)
end

local group = tabSurvive:addGroup("Auto Survive", true)
kit.toggle(group, "Auto Survive", "Every round, takes you to a safe place as soon as the round starts.", "autoSurvive", false)
group:addDropdown("Where to Wait", "The tower is the safest. When it is not safe there, like in a blizzard, you go to the best spot on the map.",
    { "Lobby Tower", "Best Spot on the Map" }, 1, function(opt) where, spot = opt, nil end, "surviveWhere")
group:addButtonRow("Go There Now", "Once, without Auto Survive.", {
    { text = "Tower", style = "accent", callback = goTower },
    { text = "Best Spot", callback = goMap },
    { text = "Back", callback = function()
        if not back then return UI:notify("Nowhere to go back to", "This hub has not moved you yet this round.", "info") end
        kit.moveTo(back)
    end },
})

-- === APPLE ===
local BITE, AGAIN = 1, 7.7 -- seconds from the click until it heals, and between two bites
local lastBite, eating = -math.huge, false
local function eat()
    local char, hum = kit.parts()
    if eating or not hum or hum.Health >= hum.MaxHealth or os.clock() - lastBite < AGAIN then return end
    local bag = LocalPlayer:FindFirstChild("Backpack")
    local apple = char:FindFirstChild("RedApple") or bag and bag:FindFirstChild("RedApple")
    local event = apple and apple:FindFirstChild("Event")
    if not event then return end
    eating = true
    local before = char:FindFirstChildOfClass("Tool") -- what you were holding
    local started
    local con = event.OnClientEvent:Connect(function(what) if what == "EatAnim" then started = started or os.clock() end end)
    local function usable() return UI:isAlive() and kit.on.autoHeal and hum.Health > 0 and apple.Parent == char end
    pcall(function()
        if apple.Parent ~= char then hum:EquipTool(apple) end
        local from = os.clock()
        while not started and usable() and os.clock() - from < 1.5 do
            apple:Activate()
            task.wait(0.1)
        end
        if started then
            lastBite = started
            while usable() and os.clock() - started < BITE + 0.15 do task.wait(0.05) end
        else
            lastBite = os.clock() - AGAIN + 1 -- eaten just before the hub started, or by you: try again in a second
        end
    end)
    con:Disconnect()
    if before ~= apple and apple.Parent == char then
        if before and bag and before.Parent == bag then hum:EquipTool(before) else hum:UnequipTools() end
    end
    eating = false
end
local heal = tabSurvive:addGroup("Heal", true)
kit.toggle(heal, "Auto Heal", "Eats your apple as soon as you are hurt: 15 health every 8 seconds, the most the game allows. You need the Red Apple.",
    "autoHeal", false, function(on)
        if not on then return end
        local char, bag = LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack")
        if not (char and char:FindFirstChild("RedApple") or bag and bag:FindFirstChild("RedApple")) then
            UI:notify("No apple", "You need the game's Red Apple in your backpack for this.", "warning")
        end
    end)
kit.auto("autoHeal", 0.1, eat)

-- === DISASTER ===
local info = tabSurvive:addGroup("This Round", true)
kit.toggle(info, "Early Warning", "Tells you the disaster when the round starts, about 40 seconds before the game does.", "warn", true)
local grid = info:addStatGrid({
    { id = "name", label = "Disaster", value = "No round" },
    { id = "time", label = "Next", value = "-" },
    { id = "alive", label = "Still Alive", value = "-" },
    { id = "wins", label = "Survived Since Start", value = "0" },
}, 2)

local began -- when the game gave its own warning this round
task.spawn(function()
    local storage = game:GetService("ReplicatedStorage")
    local function add(name)
        if type(name) == "string" and not table.find(warned, name) then table.insert(warned, name) end
    end
    local event = storage:WaitForChild("Event", 60)
    if event and UI:isAlive() then
        UI:track(event.OnClientEvent:Connect(function(what, _, names)
            if what ~= "Multi-Disaster" or type(names) ~= "table" then return end
            for _, name in pairs(names) do add(name) end
        end))
    end
    local remotes = storage:WaitForChild("Remotes", 60)
    local remote = remotes and remotes:WaitForChild("Round", 60)
    if not remote or not UI:isAlive() then return end
    UI:track(remote.OnClientEvent:Connect(function(what, text)
        if what == "Display Survivors" then return table.clear(warned) end -- the round is over
        if what ~= "Warn Disaster" then return end
        began = began or os.clock()
        if type(text) == "string" then add(text:match("^([%a ]+)!")) end -- "Tornado! Stay clear of its path!"
    end))
end)
local round, since, late, wins, counted = nil, 0, disaster() ~= nil, 0, true
UI:loop(0.5, function()
    local name = disaster()
    if name and name ~= round then
        if not round then since, began, back, spot, lookedAt = os.clock(), nil, nil, nil, 0 hurts = false towerHealth = 0 table.clear(moved) end
        round, counted = name, false
        if kit.on.warn then
            local _, tip = plan(name)
            UI:notify(name, tip, "warning", 10)
        end
    elseif not name and round then
        round, late = nil, false
    end
    local content = workspace:FindFirstChild("ContentModel")
    local status, list = content and content:FindFirstChild("Status"), content and content:FindFirstChild("Survivers")
    if not counted and status and list and status.Value == "Survivers" then
        counted = true
        if list:FindFirstChild(LocalPlayer.Name) then wins += 1 end
    end
    local text = "Waiting for the next round"
    if round then
        local gone = os.clock() - since
        if began then text = ("Over in about %d s"):format(math.max(0, math.ceil(DISASTER - (os.clock() - began))))
        elseif late then text = "Known from the next round on" -- the hub started in the middle of this one
        elseif gone < WARNING then text = ("Starts in %d s"):format(math.ceil(WARNING - gone))
        else text = "Starts any second" end
    end
    local alive = 0
    for _, plr in ipairs(Players:GetPlayers()) do
        local hum = plr.Character and plr.Character:FindFirstChild("SurvivalTag") and plr.Character:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then alive += 1 end
    end
    grid.setMany({ name = round or "No round", time = text, alive = round and tostring(alive) or "-", wins = tostring(wins) })
end)
kit.auto("autoSurvive", 0.2, function()
    local name = disaster()
    local _, _, root = kit.parts()
    if not (name and root) then return end
    -- the game brings you to the map a moment after the tag: wait for that, or it takes you off the tower again
    if name ~= round or onTower(root.Position) and os.clock() - since < 6 then return end
    survive(name)
end)

-- === DANGER ===
local seeing = tabSurvive:addGroup("Danger", true)
local marks = kit.markers()
local RED = Color3.fromRGB(255, 92, 80)
kit.toggle(seeing, "Show Danger", "Marks the tornado, lava, meteors and so on through walls, with the distance.", "showDanger", false, function(on)
    if not on then marks.clear() end
end)
UI:loop(0.2, function()
    if not kit.on.showDanger then return end
    local _, _, root = kit.parts()
    local cam = workspace.CurrentCamera
    local from = root and root.Position or cam and cam.CFrame.Position
    if not from then return end
    local list, keep = {}, {}
    for _, d in ipairs(dangers()) do
        d.away = (d.part.Position - from).Magnitude
        table.insert(list, d)
    end
    table.sort(list, function(a, b) return a.away < b.away end)
    for i = 1, math.min(#list, 20) do -- a volcano throws hundreds of pieces: only the closest matter
        local d = list[i]
        keep[d.obj] = true
        local name = d.obj.Name:gsub("Part$", ""):gsub("Template$", ""):gsub("^Tsunami", ""):gsub("(%l)(%u)", "%1 %2")
        marks.set(d.obj, d.part, ("%s\n%d studs"):format(name ~= "" and name or "Danger", d.away), RED)
    end
    marks.keep(keep)
end)

-- === TOOLS ===
kit.tools(tabTools:addGroup("Tools", true))

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
