-- Checks for the default hub: what it changes in the map and in other players is put back
local Lighting = game:GetService("Lighting")
local other = addPlayer("Friend")
local body = spawnChar(other, 30)

function GAME_TEST(UI, check)
    -- Anti-Fling
    UI:setFlag("antiFling", true)
    run(1)
    local head = body:FindFirstChild("Head")
    check("anti-fling: their body is not solid", not head.CanCollide)
    head.CanCollide = true -- Roblox does this all the time
    run(.1)
    check("anti-fling: also after Roblox makes it solid", not head.CanCollide)
    collectgarbage()
    UI:setFlag("antiFling", false)
    check("anti-fling: solid again", head.CanCollide)

    -- Low Graphics
    local before = make("ParticleEmitter", "Before", workspace)
    UI:setFlag("lowGraphics", true)
    local during = make("ParticleEmitter", "During", workspace)
    workspace.DescendantAdded:Fire(during)
    check("low graphics: old and new particles are off", not before.Enabled and not during.Enabled)
    run(31)
    UI:setFlag("lowGraphics", false)
    local after = make("ParticleEmitter", "After", workspace)
    workspace.DescendantAdded:Fire(after)
    check("low graphics: all of them come back, and new ones stay on", before.Enabled and during.Enabled and after.Enabled)
    for _, obj in ipairs({ before, during, after }) do obj:Destroy() end

    -- Walk speed keeps working through many respawns and is put back
    UI:setFlag("speedOn", true)
    run(.2)
    local _, hum = spawnChar(game:GetService("Players").LocalPlayer, 5)
    run(31)
    check("walk speed after a respawn", hum.WalkSpeed > 16, hum.WalkSpeed)
    UI:setFlag("speedOn", false)
    check("walk speed back", hum.WalkSpeed == 16, hum.WalkSpeed)

    -- Game Speed: speeds times two, gravity times four, and it lives together with the two switches above
    local G = workspace.Gravity
    local function track(priority)
        local tr = { Speed = 1, Priority = priority }
        function tr:AdjustSpeed(v) self.Speed = v end
        return tr
    end
    local swing, walking = track(Enum.AnimationPriority.Action), track(Enum.AnimationPriority.Core)
    CLASS.Animator = {}
    local animator = make("Animator", "Animator", hum)
    rawset(animator, "GetPlayingAnimationTracks", function() return { swing, walking } end)
    UI:setFlag("gameSpeedTimes", 2)
    UI:setFlag("gameSpeed", true)
    run(1)
    check("game speed: everything doubles", hum.WalkSpeed == 32 and hum.JumpPower == 100 and math.abs(workspace.Gravity - 4 * G) < 0.01, hum.WalkSpeed .. " " .. hum.JumpPower .. " " .. workspace.Gravity)
    check("game speed: animations, but not the walking one", swing.Speed == 2 and walking.Speed == 1, swing.Speed .. " " .. walking.Speed)
    hum.WalkSpeed = 24 -- the game lets you sprint
    run(1)
    check("game speed: a sprint too, once", hum.WalkSpeed == 48, hum.WalkSpeed)
    hum.WalkSpeed = 0
    run(1)
    check("game speed: frozen by the game stays frozen", hum.WalkSpeed == 0, hum.WalkSpeed)
    hum.WalkSpeed = 16
    UI:setFlag("speed", 50)
    UI:setFlag("speedOn", true)
    run(1)
    check("game speed: on top of Walk Speed", hum.WalkSpeed == 100, hum.WalkSpeed)
    UI:setFlag("gameSpeed", false)
    check("game speed off: Walk Speed stays", hum.WalkSpeed == 50 and hum.JumpPower == 50 and workspace.Gravity == G and swing.Speed == 1, hum.WalkSpeed .. " " .. hum.JumpPower .. " " .. workspace.Gravity .. " " .. swing.Speed)
    UI:setFlag("gameSpeed", true)
    UI:setFlag("speedOn", false)
    run(1)
    check("Walk Speed off: Game Speed stays", hum.WalkSpeed == 32, hum.WalkSpeed)
    UI:setFlag("gameSpeedTimes", 0.5)
    run(1)
    check("game speed: slow motion", hum.WalkSpeed == 8 and math.abs(workspace.Gravity - G / 4) < 0.01, hum.WalkSpeed)
    _, hum = spawnChar(game:GetService("Players").LocalPlayer, 5)
    run(1)
    check("game speed: after a respawn", hum.WalkSpeed == 8, hum.WalkSpeed)
    UI:setFlag("gameSpeed", false)
    check("game speed: all back", hum.WalkSpeed == 16 and hum.JumpPower == 50 and workspace.Gravity == G, hum.WalkSpeed .. " " .. workspace.Gravity)
end
