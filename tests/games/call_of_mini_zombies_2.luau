-- The imitation has no firesignal, like some executors
function GAME_TEST(UI, check)
    UI:setFlag("auto", true)
    run(1)
    check("Auto Shoot goes off by itself without firesignal", UI:getFlag("auto") == false, tostring(UI:getFlag("auto")))
end
