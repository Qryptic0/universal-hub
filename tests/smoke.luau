-- Opens one hub, uses every switch and closes it again. Started by run.py, after sim.luau, world.luau and more.luau
local LP = game:GetService("Players").LocalPlayer
local env = getgenv()
local failed = 0
local function check(name, good, why)
    if not good then failed += 1 end
    print((good and "ok   " or "FAIL ") .. name .. (not good and why ~= nil and ": " .. tostring(why) or ""))
end
local function errors() -- what went wrong since the last time
    local all = {}
    for _, e in ipairs(stats.errors) do table.insert(all, e) end
    for _, e in ipairs(stats.warnings) do table.insert(all, e) end
    stats.errors, stats.warnings = {}, {}
    return all[1]
end

local get = IM.__index
IM.__index = function(self, key)
    if key == "HttpGet" then
        return function(_, url)
            if FILES[url] then return url end
            error("HTTP 404 (" .. tostring(url) .. ")")
        end
    end
    return get(self, key)
end
loadstring = function(source) return FILES[source] end

-- For tests/games/<file>.luau
function make(class, name, parent, props)
    local obj = Instance.new(class)
    obj.Name = name
    for key, value in pairs(props or {}) do obj[key] = value end
    obj.Parent = parent
    return obj
end
local _, hum = spawnChar(LP, 0)
START_GAME()
errors()

local before = #workspace:GetChildren()
local UI
task.spawn(function() UI = START_HUB() end)
for _ = 1, 80 do -- some hubs wait up to a minute for their game
    run(1)
    if UI or #stats.errors > 0 then break end
end
run(2)
check("opens", type(UI) == "table" and UI.isAlive ~= nil and UI:isAlive(), stats.errors[1] or "the script did not return UI within 80 seconds")
if type(UI) ~= "table" then
    print("RESULT " .. failed .. " failed")
    return
end
local why = errors()
check("opens without errors", not why, why)
if GAME_TEST then -- the checks of tests/games/<file>.luau
    GAME_TEST(UI, check)
    why = errors()
    check("no errors in the copy of the game", not why, why)
end

local names = {}
for flag, value in pairs(UI:getFlags()) do
    if type(value) == "boolean" then table.insert(names, flag) end
end
table.sort(names)
local start = {}
for _, flag in ipairs(names) do start[flag] = UI:getFlag(flag) end
for _, flag in ipairs(names) do
    UI:setFlag(flag, not start[flag])
    run(1.2)
    UI:setFlag(flag, start[flag])
    run(.2)
    why = errors()
    check("switch " .. flag, not why, why)
end
for _, flag in ipairs(names) do UI:setFlag(flag, true) end
run(2)
why = errors()
check("everything on together", not why, why)
local _, new = spawnChar(LP, 5)
run(3)
why = errors()
check("respawn", not why, why)
UI:destroy()
run(2)
why = errors()
check("closes without errors", not why, why)
check("window is gone", not UI:isAlive())
check("walk speed is back", new.WalkSpeed == 16, new.WalkSpeed)
check("not flying", new.PlatformStand == false)
local loose = 0
for _, part in ipairs(LP.Character:GetDescendants()) do
    if part.ClassName == "LinearVelocity" or part.ClassName == "AlignOrientation" then loose += 1 end
    if part.ClassName == "Part" and not part.CanCollide then loose += 1 end
end
check("character is back to normal", loose == 0, loose .. " parts changed")
check("nothing left in the map", #workspace:GetChildren() <= before, #workspace:GetChildren() - before .. " extra")
local sent = #SENT
run(10)
check("nothing sent after closing", #SENT == sent, #SENT - sent .. " calls")
why = errors()
check("quiet after closing", not why, why)
print("RESULT " .. failed .. " failed")
