-- What the parts in kit.lua do. Started by run.py, after sim.luau, world.luau and more.luau
local Players = game:GetService("Players")
local LP = Players.LocalPlayer
local failed = 0
local function check(name, good, why)
    if not good then failed += 1 end
    print((good and "ok   " or "FAIL ") .. name .. (not good and why ~= nil and ": " .. tostring(why) or ""))
end
local char, hum, root = spawnChar(LP, 0)
local lib = LIB()
local UI = lib.new({ title = "Kit", configFolder = "KitTest" })
local kit = KIT()(UI)
local tab = UI:addTab("A", UI:addCategory("Main"))
local g = tab:addGroup("G", true)
run(.5)

-- switches and safe loops
local runs, broken, told = 0, false, {}
local notify = UI.notify
function UI:notify(title, ...) table.insert(told, title) return notify(self, title, ...) end
kit.toggle(g, "Work", "", "work", false)
kit.auto("work", 0.5, function()
    runs += 1
    if broken then error("gone", 0) end
    return false
end)
run(2)
check("off: does nothing", runs == 0, runs)
UI:setFlag("work", true)
run(3)
check("on: keeps running, also when it returns false", runs >= 4, runs)
broken = true
run(.6)
broken = false
run(1)
check("one error: stays on", UI:getFlag("work") == true and #told == 0)
broken = true
run(3)
check("three errors in a row: off, one message", UI:getFlag("work") == false and #told == 1 and told[1] == "Switched off", #told)

-- movement
kit.walkSpeed(g, { max = 60 })
UI:setFlag("speed", 50)
UI:setFlag("speedOn", true)
run(.2)
check("walk speed", hum.WalkSpeed == 50, hum.WalkSpeed)
hum.WalkSpeed = 0
UI:setFlag("speedOn", false)
UI:setFlag("speedOn", true)
hum.WalkSpeed = 0
run(.2)
check("frozen by the game: stays frozen", hum.WalkSpeed == 0, hum.WalkSpeed)
hum.WalkSpeed = 16
run(.2)
UI:setFlag("speedOn", false)
check("walk speed back", hum.WalkSpeed == 16, hum.WalkSpeed)
kit.fly(g)
kit.noclip(g)
UI:setFlag("fly", true)
UI:setFlag("noclip", true)
run(.2)
check("flying", hum.PlatformStand and root:FindFirstChildOfClass("LinearVelocity") ~= nil)
check("noclip", root.CanCollide == false)
UI:setFlag("fly", false)
UI:setFlag("noclip", false)
run(.2)
check("landed", not hum.PlatformStand and root:FindFirstChildOfClass("LinearVelocity") == nil and root.CanCollide == true)
check("moves you", kit.moveTo(CFrame.new(9, 3, 9)) and root.Position.X == 9)
hum.Health = 0
told = {}
check("dead: does not move you and says so", kit.parts() == nil and not kit.moveTo(CFrame.new(1, 1, 1)) and #told == 1)
hum.Health = 100

-- changes that are put back, also after many respawns
local keep = kit.override()
local first = Instance.new("Part")
first.Parent = workspace
keep.set(first, "CanCollide", false)
for _ = 1, 1300 do
    local old = Instance.new("Part")
    old.Parent = workspace
    keep.set(old, "CanCollide", false)
    old:Destroy()
end
local last = Instance.new("Part")
last.Parent = workspace
keep.set(last, "CanCollide", false)
keep.restore()
check("puts back everything that still exists", first.CanCollide and last.CanCollide)
first:Destroy()
last:Destroy()

-- seeing players
local other = addPlayer("Friend")
local theirs = spawnChar(other, 30)
kit.players(g)
UI:setFlag("esp", true)
run(.5)
local function marks()
    local f = UI.ScreenGui:FindFirstChild("YokiMarkers")
    local n, text = 0, nil
    for _, d in ipairs(f and f:GetDescendants() or {}) do
        if d.ClassName == "TextLabel" then n, text = n + 1, d.Text end
    end
    return n, text
end
local n, text = marks()
check("shows the other player", n == 1 and text:find("studs") ~= nil, text)
check("health goes to red", text:find("80%%</font>") ~= nil, text)
other.DisplayName = "<b>&"
run(.5)
check("odd names stay readable", select(2, marks()):find("&lt;b&gt;&amp;", 1, true) ~= nil, select(2, marks()))
local crowd, many = kit.markers(), {}
for i = 1, 40 do
    many[i] = Instance.new("Part")
    many[i].Parent = workspace
    many[i].CFrame = CFrame.new(1000 - i * 10, 0, 0) -- the last one is closest
    crowd.set(many[i], many[i], "Part " .. i, Color3.new(1, 1, 1))
end
run(1)
local glowing, closest, farthest = 0, false, false
for _, d in ipairs(UI.ScreenGui:GetDescendants()) do
    if d.ClassName == "Highlight" and d.Enabled then
        glowing += 1
        if d.Adornee == many[40] then closest = true end
        if d.Adornee == many[1] then farthest = true end
    end
end
check("25 glows in total, the closest ones", glowing == 25 and closest and not farthest, glowing)
crowd.clear()
for _, part in ipairs(many) do part:Destroy() end
theirs:Destroy()
other.Character = nil
run(.5)
check("gone when they are gone", marks() == 0, marks())
UI:setFlag("esp", false)

kit.tools(tab:addGroup("Tools", true))
run(.2)
check("anti-AFK is on by itself", UI:getFlag("antiAfk") == true)
AFK = 0
LP.Idled:Fire()
UI:setFlag("antiAfk", false)
LP.Idled:Fire()
check("anti-AFK works, and only while it is on", AFK == 1, AFK)
UI:setFlag("speedOn", true)
run(.2)
UI:destroy()
run(1)
check("closing puts speed back", hum.WalkSpeed == 16, hum.WalkSpeed)
check("closing switches loops off", kit.on.speedOn == false)
check("no errors", #stats.errors == 0, stats.errors[1])
print("RESULT " .. failed .. " failed")
