-- A small copy of the game: a camp, trees, loose things, a kid behind a locked door, and a server with its rules.
local LP = game:GetService("Players").LocalPlayer
local RS = game:GetService("ReplicatedStorage")
local V, at = Vector3.new, function(x, y, z) return CFrame.new(x, y, z) end
Enum.RaycastFilterType = Enum.RaycastFilterType or { Include = "Include", Exclude = "Exclude" }
LP.UserId = 77
local function attrs(obj, list) for k, v in pairs(list) do obj:SetAttribute(k, v) end return obj end
local function tag(obj, ...)
    for _, t in ipairs({ ... }) do
        TAGS[t] = TAGS[t] or {}
        table.insert(TAGS[t], obj)
    end
    return obj
end
local function thing(name, parent, cf, list, ...) -- a model with one part
    local m = make("Model", name, parent)
    make("Part", "HumanoidRootPart", m, { CFrame = cf })
    return tag(attrs(m, list or {}), ...)
end
local farThing, asked -- something far away that has no parts until the game is asked for its area
local pivot = M.GetPivot
function M:GetPivot() return self == farThing and not self:FindFirstChildWhichIsA("BasePart", true) and at(900, 1, 0) or pivot(self) end
function M:RequestStreamAroundAsync(spot)
    if spot.X == 900 then asked = spot end
    if farThing and (farThing:GetPivot().Position - spot).Magnitude < 200 then make("Part", "HumanoidRootPart", farThing, { CFrame = farThing:GetPivot() }) end
end

attrs(workspace, { State = "Day", SecondsLeft = 170, StoryDayCounter = 1, Progress = 1, MapRange = 145 })
local map = make("Folder", "Map", workspace)
local ground = make("Folder", "Ground", map)
local grass, path = make("Part", "Grass", ground, { CFrame = at(0, 0, 0) }), make("Part", "Path", ground, { CFrame = at(0, 0, 0) })
function M:Raycast(from) -- a building on one side
    local house = from.X < 0 and math.abs(from.Z) < 4 and from.X > -47
    return { Position = V(from.X, house and 12 or 0, from.Z), Instance = house and path or grass }
end
local camp = attrs(make("Folder", "Campground", map), { TotalWood = 0, TotalScrap = 0, TotalGems = 0 })
local fire = thing("MainFire", camp, at(0, 1, 0), { FuelRemaining = 0, FuelTarget = 75 })
local bench = thing("CraftingBench", camp, at(20, 1, 0), {}, "CraftingBench")
make("Folder", "Structures", workspace)
local items, chars, foliage = make("Folder", "Items", workspace), make("Folder", "Characters", workspace), make("Folder", "Foliage", map)
local marks = make("Folder", "Landmarks", map)
attrs(make("Folder", "MissingKids", map), { DinoKid = V(120, 0, 0), KoalaKid = V(0, 0, -1160) })

local list = attrs(make("Folder", "Crafting Table", RS), { CraftingTableTier = 1 })
for name, p in pairs({ ["Old Bed"] = { 20 }, ["Crafting Bench 2"] = { 5, 1 }, ["Regular Bed"] = { 0, 5, 0, 2 }, ["Giant Bed"] = { 20, 30, 1, 4 }, ["Farm Plot"] = { 10, nil, nil, 2 }, ["Bear Trap"] = { 0, 3, nil, 2 }, Torch = { 6, 6, nil, 3 } }) do
    attrs(make("Folder", name, list), { WoodPrice = p[1] > 0 and p[1] or nil, ScrapPrice = p[2], GemPrice = p[3], Tier = p[4] or 1 })
end

local inv, bag = make("Folder", "Inventory", LP), make("Folder", "ItemBag", LP)
local axe = attrs(make("Model", "Old Axe", inv), { ToolName = "GenericAxe", WeaponDamage = 7, WeaponResourceDamage = 5, ToolCooldown = .5 })
local sack = tag(attrs(make("Model", "Old Sack", inv), { ToolName = "Item Bag", Capacity = 5 }), "ItemBag")
local events = make("Folder", "RemoteEvents", RS)
for _, name in ipairs({ "ToolDamageObject", "RequestBagStoreItem", "RequestScrapItem", "CraftItem", "RequestPlaceStructure", "RequestConsumeItem", "RequestPlantItem", "KeyUsed", "RequestHotbarItem", "RequestEquipArmour" }) do
    make("RemoteFunction", name, events)
end
for _, name in ipairs({ "EquipItemHandle", "RequestStartDraggingItem", "StopDraggingItem", "RequestBagDropItem", "RequestBurnItem", "RequestCookItem", "RequestOpenItemChest", "RequestTakeDiamonds", "RequestDropItem", "CreateLightning" }) do
    make("RemoteEvent", name, events)
end

-- the server
local function me() return LP.Character:FindFirstChild("HumanoidRootPart").CFrame.Position end
local function close(obj, studs) return (obj:GetPivot().Position - me()).Magnitude <= studs end
local function beside(item, place) return (item:GetPivot().Position - place:GetPivot().Position).Magnitude <= 15 end -- dragged there
local function log(x, z) return thing("Log", items, at(x, 1, z), { BurnFuel = 20, Interaction = "Item" }, "CanBeGrinded") end
local function wolf(x, z, key)
    local w = thing("Wolf", chars, at(x, 1, z), { AttackRange = 4 }, "NPC")
    local h = make("Humanoid", "NPC", w)
    h.MaxHealth, h.Health = 45, 45
    w:SetAttribute("Key", key)
    return w
end
local ids, badHits, fed, broken = {}, 0, 0, false
local SERVER = {}
function SERVER.ToolDamageObject(obj, tool, id, cf)
    if tool.Parent ~= inv or ids[id] or not id:find("_77$") or not close(obj, 64) then badHits += 1 return { Success = false } end
    ids[id] = true
    local hum = obj:FindFirstChild("NPC")
    if hum then
        hum.Health = math.max(0, hum.Health - tool:GetAttribute("WeaponDamage"))
        if hum.Health <= 0 then
            local p = obj:GetPivot().Position
            if obj:GetAttribute("Key") then thing("Key", items, at(p.X, 1, p.Z), { UnlocksDoor = 1, Interaction = "Key" }, "KeyModel") end
            obj:Destroy()
        end
    else
        obj:SetAttribute("Health", obj:GetAttribute("Health") - tool:GetAttribute("WeaponResourceDamage"))
        if obj:GetAttribute("Health") <= 0 then
            local p = obj:GetPivot().Position
            obj:Destroy()
            for i = 1, 3 do log(p.X + i, p.Z) end
        end
    end
    return { Success = true }
end
function SERVER.RequestBagStoreItem(s, item)
    if s ~= sack or #bag:GetChildren() >= 5 or not close(item, 40) then return { Success = false } end
    if item:GetAttribute("KidId") and marks:FindFirstChild("LockedDoor", true) and not marks:FindFirstChild("LockedDoor", true):GetAttribute("DoorOpen") then return { Success = false } end
    item.Parent = bag
    return { Success = true }
end
function SERVER.RequestBagDropItem(s, item)
    if item.Parent ~= bag then return end
    local p = me()
    item:PivotTo(at(p.X, 1, p.Z + 2))
    if item:GetAttribute("KidId") then
        item.Parent = chars
        if p.Magnitude < 30 then item:SetAttribute("Lost", false) end
    else item.Parent = items end
end
function SERVER.RequestBurnItem(f, item)
    if f ~= fire or item.Parent ~= items or not beside(item, fire) then return end
    if broken then return end
    for _, part in ipairs(item:GetDescendants()) do -- the game's own script grabs it too early
        if part:IsA("BasePart") and part.CanTouch ~= false then item:Destroy() return end
    end
    fed += 1
    local fuel = fire:GetAttribute("FuelRemaining") + item:GetAttribute("BurnFuel")
    item:Destroy()
    if fuel >= fire:GetAttribute("FuelTarget") then
        workspace:SetAttribute("Progress", workspace:GetAttribute("Progress") + 1)
        fire:SetAttribute("FuelTarget", 400)
    end
    fire:SetAttribute("FuelRemaining", fuel)
end
function SERVER.RequestScrapItem(b, item)
    if b ~= bench or item.Parent ~= items or not beside(item, bench) then return { Success = false } end
    local what = item:GetAttribute("Scrappable") and "TotalScrap" or "TotalWood"
    camp:SetAttribute(what, camp:GetAttribute(what) + (item:GetAttribute("Scrappable") or 1))
    item:Destroy()
    return { Success = true }
end
function SERVER.CraftItem(name)
    local e = list:FindFirstChild(name)
    if e:GetAttribute("SoldOut") or (e:GetAttribute("Tier") or 1) > list:GetAttribute("CraftingTableTier") then return { Success = false } end
    for price, total in pairs({ WoodPrice = "TotalWood", ScrapPrice = "TotalScrap", GemPrice = "TotalGems" }) do
        if camp:GetAttribute(total) < (e:GetAttribute(price) or 0) then return { Success = false } end
    end
    for price, total in pairs({ WoodPrice = "TotalWood", ScrapPrice = "TotalScrap", GemPrice = "TotalGems" }) do
        camp:SetAttribute(total, camp:GetAttribute(total) - (e:GetAttribute(price) or 0))
    end
    if name:find("Be[dn]") then e:SetAttribute("SoldOut", true) end
    if name:find("Bench") then list:SetAttribute("CraftingTableTier", 2)
    else attrs(make("Model", name, inv), { ToolName = "Blueprint", StructureName = "Gingerbread " .. name }) end
    return { Success = true }
end
local placed = {}
function SERVER.RequestPlaceStructure(tool, where, turn)
    local away = where.Position.Magnitude
    local name = tool:GetAttribute("StructureName"):gsub("Gingerbread ", "")
    if away < 8 or away > 32 and name:find("Bed") or not turn then return { Success = false } end
    for _, other in ipairs(workspace:FindFirstChild("Structures"):GetChildren()) do -- only farm plots fit inside each other
        if name ~= "Farm Plot" and (other:GetPivot().Position - where.Position).Magnitude < 3 then return { Success = false } end
    end
    table.insert(placed, where.Position)
    attrs(thing(tool:GetAttribute("StructureName"), workspace:FindFirstChild("Structures"), where.CFrame), { CraftedFrom = name, TrapSet = name == "Bear Trap" or nil })
    if name == "Torch" then camp:SetAttribute("OuterZoneSize", (camp:GetAttribute("OuterZoneSize") or 70) + 10) end
    tool:Destroy()
    return { Success = true }
end
function SERVER.RequestConsumeItem(item)
    LP:SetAttribute("Hunger", LP:GetAttribute("Hunger") + (item:GetAttribute("RestoreHunger") or 0))
    item:Destroy()
    return { Success = true }
end
local function G2(p) return math.sqrt(p.X ^ 2 + p.Z ^ 2) end
local plantedAt, seeds = nil, {}
function SERVER.RequestPlantItem(item, spot)
    if spot.Magnitude < 40 or spot.Magnitude > 80 then return { Success = false } end
    plantedAt = spot
    table.insert(seeds, spot)
    item:Destroy()
    return { Success = true }
end
function SERVER.KeyUsed(key, door)
    if key:GetAttribute("UnlocksDoor") ~= door:GetAttribute("LockNumber") then return { Success = false } end
    door:SetAttribute("DoorOpen", true)
    key:Destroy()
    return { Success = true }
end
local opened = 0
function SERVER.RequestTakeDiamonds(item)
    if not beside(item, LP.Character) then return end
    LP:SetAttribute("Diamonds", (LP:GetAttribute("Diamonds") or 0) + item:GetAttribute("Diamonds"))
    item:Destroy()
end
function SERVER.RequestOpenItemChest(chest)
    opened += 1
    chest:SetAttribute("77Opened", true)
    attrs(thing("Good Axe", items, chest:GetPivot(), { Interaction = "Tool", ToolName = "GenericAxe" }), { WeaponDamage = 12, WeaponResourceDamage = 10, ToolCooldown = .5 })
    attrs(thing("Worse Axe", items, chest:GetPivot(), { Interaction = "Tool", ToolName = "GenericAxe" }), { WeaponDamage = 1, WeaponResourceDamage = 1 })
end
local took = {}
function SERVER.RequestHotbarItem(item)
    table.insert(took, item.Name)
    item.Parent = inv
    if item:GetAttribute("ToolName") == "GenericAxe" then
        axe:Destroy()
        axe = item
    end
    return { Success = true }
end
function M:FireServer(...)
    table.insert(SENT, { self, "FireServer", select("#", ...), ... })
    if self.Name == "RequestDropItem" then (...).Parent = items end
    if SERVER[self.Name] then SERVER[self.Name](...) end
end
function M:InvokeServer(...)
    table.insert(SENT, { self, "InvokeServer", select("#", ...), ... })
    task.wait(0.05)
    return SERVER[self.Name] and SERVER[self.Name](...)
end

function GAME_TEST(UI, check)
    local function shown(text)
        for _, d in ipairs(UI.ScreenGui:GetDescendants()) do
            if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and tostring(d.Text):find(text, 1, true) then return true end
        end
        return false
    end
    local function clean()
        for _, f in ipairs({ items, chars, foliage, bag }) do for _, o in ipairs(f:GetChildren()) do o:Destroy() end end
        LP.Character:FindFirstChildOfClass("Humanoid").Health = 100
        LP.Character:FindFirstChild("HumanoidRootPart").CFrame = at(5, 3, 0)
    end
    local function away() return me().Magnitude end
    clean()
    run(3)
    check("does nothing by itself", #SENT == 0, #SENT)
    check("shows the day", shown("1 · day"))
    check("shows what the next bed needs", shown("Old Bed: needs 20 wood"))

    -- hitting
    local near, far = wolf(12, 0), wolf(150, 0)
    local deer = thing("Deer", chars, at(8, 1, 0), { NotAttackable = true }, "NPC")
    make("Humanoid", "NPC", deer).Health = 100
    UI:setFlag("autoKill", true)
    run(1.9)
    local n = #SENT
    check("keeps to the weapon's speed", n >= 4 and n <= 6, n)
    run(3)
    check("kills what is near, leaves the rest", near.Parent == nil and far.Parent == chars and deer:FindFirstChild("NPC").Health == 100)
    check("every hit is a good one", badHits == 0, badHits)
    check("does not move you", (me() - V(5, 3, 0)).Magnitude < 1)
    UI:setFlag("autoKill", false)
    UI:setFlag("hunt", true)
    run(14)
    check("hunt goes to them", far.Parent == nil, badHits)
    UI:setFlag("hunt", false)
    run(1)
    check("off: back on the ground at the camp", me().Y < 7 and me().Magnitude < 20, me().Y)
    clean()

    -- chopping, only what the axe can do
    local small = attrs(thing("Small Tree", foliage, at(60, 1, 0)), { Resource = "Tree", Health = 50, AllowTool_GenericAxe = true })
    local big = attrs(thing("TreeBig1", foliage, at(70, 1, 0)), { Resource = "Tree", Health = 1750, ToolTier = 3, AllowTool_GenericAxe = true })
    UI:setFlag("autoChop", true)
    run(8)
    check("chops the small tree only", small.Parent == nil and big:GetAttribute("Health") == 1750)
    UI:setFlag("autoChop", false)
    run(1)

    -- fire
    UI:setFlag("autoFire", true)
    run(8)
    check("feeds the fire", fed == 3 and #items:GetChildren() == 0, fed)
    farThing = attrs(make("Model", "Oil Barrel", items), { BurnFuel = 25, Interaction = "Item" })
    local fedBefore = fed
    run(5)
    check("asks the game to load far fuel, then burns it", asked and asked.X == 900 and fed == fedBefore + 1, fed)
    farThing = nil
    UI:setFlag("autoFire", false)
    clean()

    -- beds
    fire:SetAttribute("FuelRemaining", 400)
    for i = 1, 27 do log(50 + i, 5) end
    for i = 1, 6 do thing("Bolt", items, at(-60 - i, 1, 0), { Scrappable = 1, Interaction = "Item" }) end
    UI:setFlag("autoCraft", true)
    run(80)
    check("makes and places the beds it can pay", #placed == 2, #placed .. " wood " .. camp:GetAttribute("TotalWood") .. " scrap " .. camp:GetAttribute("TotalScrap"))
    check("beds are apart", #placed < 2 or (placed[1] - placed[2]).Magnitude >= 10)
    check("shows what is missing", shown("1 Cultist Gems"))
    UI:setFlag("autoCraft", false)
    clean()

    -- the kid behind a door
    local cave = attrs(make("Model", "Jail Cellar1", marks), { KidId = "DinoKid" })
    local door = thing("LockedDoor", cave, at(110, 1, 0), { LockNumber = 1, DoorOpen = false })
    local kid = attrs(thing("Lost Child", chars, at(120, 1, 0)), { KidId = "DinoKid", Lost = true })
    wolf(112, 8)
    wolf(108, 8, true)
    UI:setFlag("autoKids", true)
    run(30)
    check("gets the key and opens the door", door:GetAttribute("DoorOpen") == true)
    check("brings the kid home", kid.Parent == chars and kid:GetAttribute("Lost") == false and kid:GetPivot().Position.Magnitude < 30)
    check("stays away from kids it can't reach yet", shown("Koala Kid: still lost") and away() < 20, away())
    check("counts it", shown("Dino Kid: home") and shown("1 of 4"))
    UI:setFlag("autoKids", false)
    run(.5)

    -- the campfire does not answer
    broken = true
    for i = 1, 14 do log(50 + i, 5) end
    UI:setFlag("autoFire", true)
    run(9)
    check("stops when the fire takes nothing", #items:GetChildren() == 14 and shown("The campfire takes no fuel"))
    UI:setFlag("autoFire", false)
    broken = false
    clean()

    -- food, chests, saplings
    LP:SetAttribute("Hunger", 60)
    thing("Carrot", items, at(40, 1, 0), { RestoreHunger = 10, Interaction = "Item" })
    thing("Raw Meat", items, at(41, 1, 0), { RestoreHunger = 10, Cookable = true, Interaction = "Item" })
    UI:setFlag("autoEat", true)
    run(3)
    check("eats what lies far away, but nothing raw", LP:GetAttribute("Hunger") == 70, LP:GetAttribute("Hunger"))
    UI:setFlag("autoEat", false)
    LP:SetAttribute("Hunger", 200)
    thing("Item Chest", items, at(900, 1, 0), { Interaction = "ItemChest" })
    UI:setFlag("autoChests", true)
    run(6)
    check("opens a far chest once", opened == 1, opened)
    check("takes only the better axe", #took == 1 and took[1] == "Good Axe", table.concat(took, ","))
    thing("Diamond", items, at(200, 1, 0), { Diamonds = 1 })
    run(6)
    check("takes a loose Diamond", LP:GetAttribute("Diamonds") == 1, LP:GetAttribute("Diamonds"))
    UI:setFlag("autoChests", false)
    clean()
    local inv = LP:FindFirstChild("Inventory")
    thing("Rifle Ammo", items, at(300, 1, 0), { Interaction = "Item", RifleAmmo = 6 })
    thing("Revolver Ammo", items, at(310, 1, 0), { Interaction = "Item", AmmoType = "RevolverAmmo", RevolverAmmo = 6 })
    for i = 1, 5 do thing("Bandage", items, at(50 + i, 1, 0), { Interaction = "Tool", ToolName = "Consumable", RestoreHealth = 50 }) end
    thing("Revolver", items, at(60, 1, 0), { Interaction = "Tool", ToolName = "Firearm", ProjectileDamage = 15 })
    thing("Rifle", items, at(61, 1, 0), { Interaction = "Tool", ToolName = "Firearm", ProjectileDamage = 35 })
    UI:setFlag("loot", true)
    run(20)
    local bag, left = {}, {}
    for _, t in ipairs(inv:GetChildren()) do bag[t.Name] = (bag[t.Name] or 0) + 1 end
    for _, t in ipairs(items:GetChildren()) do left[t.Name] = (left[t.Name] or 0) + 1 end
    check("takes all ammo", not left["Rifle Ammo"] and not left["Revolver Ammo"])
    check("takes three bandages, not five", bag.Bandage == 3 and left.Bandage == 2, bag.Bandage)
    check("goes straight for the best gun", not table.find(took, "Revolver"))
    check("keeps only the best gun", bag.Rifle == 1 and not bag.Revolver, bag.Revolver)
    UI:setFlag("loot", false)
    for _, t in ipairs(inv:GetChildren()) do if t.Name == "Bandage" or t.Name == "Rifle" then t:Destroy() end end
    clean()
    thing("Snowy Sapling", items, at(20, 1, 0), { Interaction = "Item" }, "Plantable")
    UI:setFlag("autoPlant", true)
    run(3)
    check("plants far enough from the fire", plantedAt ~= nil and plantedAt.Magnitude >= 40, plantedAt and plantedAt.Magnitude)
    UI:setFlag("autoPlant", false)
    clean()

    -- lightning
    LP.Character:FindFirstChild("HumanoidRootPart").CFrame = at(5, 3, 0)
    run(1.2)
    local bolt = events:FindFirstChild("CreateLightning")
    bolt.OnClientEvent:Fire(V(8, 50, 0), 3, false)
    run(2)
    check("lightning: waits until just before", me().Y < 10, me().Y)
    run(.8)
    check("lightning: out of the way when it hits", me().Y > 40, me().Y)
    run(2)
    check("lightning: back where you stood", me().Y < 10 and math.abs(me().X - 5) < 1, me().Y)
    bolt.OnClientEvent:Fire(V(8, 50, 0), 1, true)
    run(.8)
    check("lightning: a rod caught it, stay", me().Y < 10, me().Y)

    -- the raid
    clean()
    function M:GetServerTimeNow() return 5000 end
    local hold = tag(thing("Stronghold", marks, at(300, 1, 0), {}), "Stronghold")
    local inside = attrs(make("Folder", "Functional", hold), { OpenTime = 5060, Level = 1 })
    local start = make("Part", "TriggerZone", inside, { CFrame = at(290, 8, 0) })
    LP:SetAttribute("Diamonds", 10)
    local wave, alive = 0, {}
    local function nextWave()
        wave += 1
        alive = {}
        if wave <= 3 then
            for i = 1, 2 do
                local w = wolf(295 + i * 4, 0)
                w.Name = "Cultist"
                alive[i] = w
            end
        elseif wave == 4 then
            inside:SetAttribute("Level", 2)
            thing("Diamond", items, at(300, 50, 0), { Diamonds = 5 })
        end
    end
    UI:setFlag("raid", true)
    run(4)
    check("raid: stays away while it is closed", away() < 60 and shown("opens in 1:00"), away())
    inside:SetAttribute("OpenTime", 4990)
    workspace:SetAttribute("SecondsLeft", 40)
    run(4)
    check("raid: waits for the morning", away() < 60 and shown("waits for the morning"), away())
    workspace:SetAttribute("SecondsLeft", 170)
    local deer = attrs(thing("Deer", chars, at(292, 70, 0)), { IsMonster = true, NotAttackable = true })
    local closest = 999
    for _ = 1, 120 do
        run(.5)
        if wave == 0 and (me() - start.CFrame.Position).Magnitude < 9 then nextWave() end
        if wave > 0 and wave < 4 then
            local n = 0
            for _, w in ipairs(alive) do if w.Parent then n += 1 end end
            if n == 0 then nextWave() end
        end
        if wave > 0 and wave < 4 then closest = math.min(closest, (me() - deer:GetPivot().Position).Magnitude) end
        if LP:GetAttribute("Diamonds") == 15 and away() < 60 then break end
    end
    check("raid: wakes them and beats every wave", wave == 4, wave)
    check("raid: takes the Diamonds", LP:GetAttribute("Diamonds") == 15, LP:GetAttribute("Diamonds"))
    check("raid: keeps away from the Deer", closest > 20, closest)
    deer:Destroy()
    check("raid: comes home", away() < 60, away())
    UI:setFlag("raid", false)
    run(1)
    hold:Destroy()
    TAGS.Stronghold = {}
    clean()

    -- performance
    local light = game:GetService("Lighting")
    UI:setFlag("ultra", true)
    run(1)
    check("ultra: shadows off", light.GlobalShadows == false)
    UI:setFlag("ultra", false)
    run(.5)
    check("ultra: shadows back", light.GlobalShadows == true)

    -- the fortress
    local wood, scrap, tier = camp:GetAttribute("TotalWood"), camp:GetAttribute("TotalScrap"), list:GetAttribute("CraftingTableTier")
    attrs(camp, { TotalWood = 60, TotalScrap = 40 })
    list:SetAttribute("CraftingTableTier", 3)
    UI:setFlag("plotCount", 3)
    UI:setFlag("farm", true)
    run(8)
    local plots = {}
    for _, obj in ipairs(workspace:FindFirstChild("Structures"):GetChildren()) do if obj:GetAttribute("CraftedFrom") == "Farm Plot" then table.insert(plots, obj:GetPivot().Position) end end
    check("three farm plots on one spot", #plots == 3 and (plots[1] - plots[3]).Magnitude < 1, #plots)
    check("counts the plots", shown("Plots: 3 of 3"))
    UI:setFlag("farm", false)
    seeds = {}
    UI:setFlag("wallLayers", 1)
    UI:setFlag("torchCount", 1)
    UI:setFlag("torches", true)
    UI:setFlag("trapGate", true)
    UI:setFlag("fortress", true)
    for i = 1, 60 do thing("Sapling", items, at(200 + i, 1, 0), { Interaction = "Item" }, "Plantable") end
    run(35)
    local traps, wrong = 0, 0
    for _, obj in ipairs(workspace:FindFirstChild("Structures"):GetChildren()) do if obj:GetAttribute("CraftedFrom") == "Bear Trap" then traps += 1 end end
    for i, spot in ipairs(seeds) do
        if spot.X < 0 and math.abs(spot.Z) < 4 and spot.X > -47 then wrong += 100 end
        if (G2(spot) < 43 or G2(spot) > 57) or spot.X > 0 and math.abs(spot.Z) < 6 then wrong += 1 end
        for k = 1, i - 1 do if (seeds[k] - spot).Magnitude < 1 then wrong += 1 end end
    end
    check("the torch makes the zone wider", camp:GetAttribute("OuterZoneSize") == 80)
    check("all traps in the gate", traps == 8, traps)
    check("wall: right distance, gate open, no spot twice", #seeds == 60 and wrong == 0, #seeds .. " wrong " .. wrong)
    local wall = {}
    for _, spot in ipairs(seeds) do table.insert(wall, attrs(thing("Small Tree", foliage, at(spot.X, 1, spot.Z)), { Resource = "Tree", Health = 50, AllowTool_GenericAxe = true })) end
    workspace:SetAttribute("RealDayCounter", 2)
    run(6)
    check("sees the grown trees", shown("Wall: 60 of"))
    UI:setFlag("autoChop", true)
    run(5)
    check("never chops its own wall", wall[1].Parent ~= nil and wall[1]:GetAttribute("Health") == 50)
    for _, flag in ipairs({ "autoChop", "fortress", "trapGate", "torches" }) do UI:setFlag(flag, false) end
    attrs(camp, { TotalWood = wood, TotalScrap = scrap })
    list:SetAttribute("CraftingTableTier", tier)
    clean()

    -- the night
    local late = attrs(thing("Small Tree", foliage, at(90, 1, 0)), { Resource = "Tree", Health = 50, AllowTool_GenericAxe = true })
    LP.Character:FindFirstChild("HumanoidRootPart").CFrame = at(100, 3, 0)
    attrs(workspace, { State = "Night", SecondsLeft = 80 })
    UI:setFlag("route", true)
    run(5)
    check("night: floats above the fire", me().Y > 40 and G2(me()) < 20 and late:GetAttribute("Health") == 50, away())
    check("says why", shown("The night ends in"))
    attrs(workspace, { State = "Day", SecondsLeft = 180, StoryDayCounter = 5 })
    run(20)
    check("morning: goes on", late.Parent == nil)
    check("sees that a night was worth 4 days", shown("4"))
    LP.Character:FindFirstChildOfClass("Humanoid").Health = 20
    run(2)
    check("low health: rests above the fire", me().Y > 40 and shown("Resting above the fire"), away())
    UI:setFlag("route", false)
    run(1)
    n = #SENT
    run(4)
    check("off: sends nothing more", #SENT == n, #SENT - n)
    UI:setFlag("showEnemies", true)
    wolf(30, 30)
    run(1)
    check("marks enemies", shown("Wolf\n"))
    UI:setFlag("showEnemies", false)
    run(.5)
    check("marks are gone again", not shown("Wolf\n"))
    clean()
end
