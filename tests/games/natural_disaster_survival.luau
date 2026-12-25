-- A small copy of the game: the tower, an island with one house, and rounds like the server starts them.
local LP = game:GetService("Players").LocalPlayer
local V = Vector3.new
Enum.RaycastFilterType = Enum.RaycastFilterType or { Include = "Include", Exclude = "Exclude" }
make("Part", "SpawnLocation", make("Model", "Spawns", workspace), { CFrame = CFrame.new(-280, 177, 341) })
local island = make("Model", "Island", workspace)
local ground = make("Part", "Grass", island, { CFrame = CFrame.new(0, 44, 0), Size = V(240, 1, 240) })
local folder = make("Folder", "Structure", workspace)
local house, volcano
local content = make("Folder", "ContentModel", workspace)
local status = make("StringValue", "Status", content, { Value = "Survivers" })
local alive = make("Folder", "Survivers", content)

local signal = make("RemoteEvent", "Round", make("Folder", "Remotes", game:GetService("ReplicatedStorage")))
local event = make("RemoteEvent", "Event", game:GetService("ReplicatedStorage"))
local BOX = { Position = V() }
function M:GetBoundingBox() return BOX, V(240, 1, 240) end
function M:IsDescendantOf(other)
    local at = self.Parent
    while at do if at == other then return true end at = at.Parent end
    return other == game
end
-- The house is at x and z from 20 to 60: a roof at 80 and a floor at 50. Walls stand around the half with x over 40
local function closed(at) return house and at.X > 40 and at.X < 60 and at.Z > 20 and at.Z < 60 and at.Y > 50 and at.Y < 80 end
function M:Raycast(from, way, look)
    if way.Y >= 0 then -- up for a roof, sideways for a wall
        assert(#look.FilterDescendantsInstances == 1, "only the map")
        if way.Y > 0 then return house and from.X > 20 and from.X < 60 and from.Z > 20 and from.Z < 60 and from.Y < 80 and {} or nil end
        return closed(from) and {} or nil
    end
    assert(#look.FilterDescendantsInstances == 2, "the map and the island")
    local best
    for _, part in ipairs({ ground, house and house:FindFirstChild("Roof"), house and house:FindFirstChild("Floor") }) do
        local p, s = part.CFrame.Position, part.Size
        if math.abs(from.X - p.X) <= s.X / 2 and math.abs(from.Z - p.Z) <= s.Z / 2 and p.Y < from.Y and (not best or p.Y > best.Position.Y) then
            best = { Position = V(from.X, p.Y, from.Z), Normal = V(0, 1, 0), Instance = part }
        end
    end
    return best
end

local function me() return LP.Character:FindFirstChild("HumanoidRootPart") end
local function round(name)
    if house then house:Destroy() end
    make("Model", "Volcano", folder) -- must not be taken for the map
    house = make("Model", "Happy Home", folder)
    make("Part", "Roof", house, { CFrame = CFrame.new(40, 80, 40), Size = V(40, 1, 40) })
    make("Part", "Floor", house, { CFrame = CFrame.new(40, 50, 40), Size = V(40, 1, 40) })
    status.Value = "New Map"
    make("StringValue", "SurvivalTag", LP.Character, { Value = name })
    make("StringValue", "MapName", LP.Character, { Value = "Happy Home" })
    run(1)
    me().CFrame = CFrame.new(0, 47, 0)
end
local function over(survived)
    for _, n in ipairs({ "SurvivalTag", "MapName" }) do LP.Character:FindFirstChild(n):Destroy() end
    alive:ClearAllChildren()
    if survived then make("StringValue", LP.Name, alive) end
    status.Value = "Survivers"
    fromServer(signal, "Display Survivors", {})
    for _, obj in ipairs(folder:GetChildren()) do obj:Destroy() end
    house = nil
    me().CFrame = CFrame.new(-280, 180, 341)
    run(2)
end

function GAME_TEST(UI, check)
    local function shown(text)
        for _, d in ipairs(UI.ScreenGui:GetDescendants()) do
            if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and tostring(d.Text):find(text, 1, true) then return true end
        end
        return false
    end
    local function at() local p = me().CFrame.Position return ("%d %d %d"):format(p.X, p.Y, p.Z) end
    me().CFrame = CFrame.new(-280, 180, 341)
    run(2)
    round("Tornado")
    run(3)
    check("early warning names the disaster", shown("Tornado"))
    check("counts down", shown("Starts in 4") or shown("Starts in 3"))
    check("off: does not move you", at() == "0 47 0", at())
    run(45)
    check("waits for the game's own warning", shown("Starts any second"))
    fromServer(signal, "Warn Disaster", "Tornado! Stay clear of its path!")
    run(4)
    check("counts down to the end", shown("Over in about 8"))
    over(true)
    check("counts a survived round", shown("Waiting for the next round"))

    UI:setFlag("autoSurvive", true)
    run(5)
    check("no round: does not move you", at() == "-280 180 341", at())
    round("Tornado")
    run(3)
    check("takes you to the tower", me().CFrame.Position.Y > 170, at())
    me().CFrame = CFrame.new(-250, 180, 360)
    run(3)
    check("lets you walk on the tower", at() == "-250 180 360", at())
    over(true)

    UI:setFlag("surviveWhere", "Best Spot on the Map")
    for name, want in pairs({
        ["Flash Flood"] = function(p) return p.Y > 80 end,
        ["Tsunami"] = function(p) return p.Y > 80 end,
        ["Acid Rain"] = function(p) return p.Y > 50 and p.Y < 60 and p.X > 20 and p.Z > 20 end,
        ["Earthquake"] = function(p) return p.Y < 50 and (p.X < 0 or p.Z < 0) end,
        ["Something New"] = function(p) return p.Y < 50 end,
    }) do
        round(name)
        run(4)
        check(name .. ": a fitting spot", want(me().CFrame.Position), at())
        over(true)
    end

    UI:setFlag("surviveWhere", "Lobby Tower")
    round("Blizzard")
    run(4)
    check("blizzard: a closed room, not the tower", closed(me().CFrame.Position), at())
    local room = at()
    LP.Character:FindFirstChild("MapName"):Destroy() -- the game does this too
    run(15)
    check("blizzard: stays in that room", at() == room, at())
    make("StringValue", "MapName", LP.Character, { Value = "Happy Home" })
    over(true)
    fromServer(event, "Multi-Disaster", 2, { "Thunder Storm", "Blizzard" })
    round("Thunder Storm")
    run(4)
    check("two disasters: names both", shown("Thunder Storm + Blizzard"))
    check("two disasters: a closed room", closed(me().CFrame.Position), at())
    over(true)
    round("Sandstorm")
    run(8)
    check("forgets the old names", not shown("Sandstorm + "))
    check("on the tower", me().CFrame.Position.Y > 170, at())
    local hum = LP.Character:FindFirstChildOfClass("Humanoid")
    hum.Health = 40
    run(3)
    check("hurt on the tower: leaves it", me().CFrame.Position.Y < 100, at())
    hum.Health = 100
    over(true)
    UI:setFlag("surviveWhere", "Best Spot on the Map")

    round("Tsunami")
    run(4)
    me().CFrame = CFrame.new(40, 150, 40) -- the building takes off with you on it
    house:FindFirstChild("Roof").CFrame = CFrame.new(40, 146, 40)
    run(1)
    check("jumps off a rocket", me().CFrame.Position.Y < 100, at())
    run(12)
    check("and stays off it", me().CFrame.Position.Y < 100, at())
    local wave = make("Model", "TsunamiWave", folder)
    make("Part", "Water", wave, { CFrame = CFrame.new(100, 60, 0) })
    UI:setFlag("showDanger", true)
    run(1)
    check("marks the wave", shown("Wave\n") and not shown("Happy Home\n"))
    UI:setFlag("showDanger", false)
    over(true)

    round("Tornado")
    run(4)
    local p = me().CFrame.Position
    local storm = make("Part", "TornadoPart", folder, { CFrame = CFrame.new(p.X + 10, 44, p.Z + 10) })
    run(3)
    local away = (me().CFrame.Position - storm.CFrame.Position).Magnitude
    check("runs from the tornado", away > 60, away)
    UI:setFlag("showDanger", true)
    run(1)
    check("marks the tornado", shown("Tornado\n"))
    storm:Destroy()
    run(2)
    p = me().CFrame.Position
    make("Part", "MeteorTemplate", make("Folder", "MeteorFolder", folder), -- comes in from the side, straight at you
        { CFrame = CFrame.new(p.X + 100, 445, p.Z), AssemblyLinearVelocity = V(-60, -141.76, 0) })
    run(.5)
    away = (me().CFrame.Position - p).Magnitude
    check("steps away from where a meteor lands", away > 40, away)
    UI:setFlag("showDanger", true)
    make("Part", "Lava", folder, { CFrame = CFrame.new(0, -5, 0) })
    run(1)
    check("marks falling meteors, not what is in the sea", shown("Meteor\n") and not shown("Lava\n"))
    UI:setFlag("showDanger", false)
    run(.5)
    check("marks are gone again", not shown("Tornado\n"))
    -- the apple, with the server's rules
    local hum = LP.Character:FindFirstChildOfClass("Humanoid")
    local bag = LP:FindFirstChild("Backpack") or make("Backpack", "Backpack", LP)
    local other = make("Tool", "Compass", LP.Character)
    local apple = make("Tool", "RedApple", bag)
    local bite = make("RemoteEvent", "Event", apple)
    local ready, bites, clicks = 0, 0, 0
    function M:EquipTool(tool)
        for _, t in ipairs(self.Parent:GetChildren()) do if t.ClassName == "Tool" then t.Parent = bag end end
        tool.Parent = self.Parent
    end
    function M:UnequipTools() for _, t in ipairs(self.Parent:GetChildren()) do if t.ClassName == "Tool" then t.Parent = bag end end end
    function M:Activate()
        clicks += 1
        if self ~= apple or apple.Parent ~= LP.Character or os.clock() < ready then return end
        ready = os.clock() + 7.6
        fromServer(bite, "EatAnim")
        task.delay(1, function() if apple.Parent == LP.Character and hum.Health < 100 then hum.Health += 15 bites += 1 end end)
    end
    hum.Health = 100
    UI:setFlag("autoHeal", true)
    run(3)
    check("full health: does not eat", clicks == 0, clicks)
    hum.Health = 60
    run(1.5)
    check("hurt: eats", hum.Health == 75, hum.Health)
    check("gives back what you held", other.Parent == LP.Character and apple.Parent == bag)
    run(16)
    check("every bite the server allows, none wasted", bites == 3 and hum.Health == 105, bites .. " bites, health " .. hum.Health)
    local n = clicks
    run(10)
    check("stops at full health", clicks == n)
    UI:setFlag("autoHeal", false)
    hum.Health = 50
    run(9)
    check("off: does not eat", hum.Health == 50, hum.Health)
    hum.Health = 100
    apple:Destroy()
    other:Destroy()

    local sent = #SENT
    spawnChar(LP, 0)
    me().CFrame = CFrame.new(-280, 180, 341)
    run(5)
    check("dead: leaves you in the lobby", at() == "-280 180 341", at())
    check("sends nothing", #SENT == sent and sent == 0, #SENT)
    UI:setFlag("autoSurvive", false)
    for _, obj in ipairs(folder:GetChildren()) do obj:Destroy() end
    house = nil
end
