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
end
