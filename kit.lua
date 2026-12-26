-- Yoki kit: the parts most game hubs need, so a new hub only holds what is special about its game.
-- How to use it: AGENTS.md, "The kit". A full example: template.lua. Existing hubs may have their own copy of this code.
--
--   local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)
--
-- Every hub downloads the newest version of this file: only add to it, never change what a function takes or returns.

local env = (type(getgenv) == "function" and getgenv()) or _G
local RAW = "https://raw.githubusercontent.com/Qryptic0/"
local HUB_URL, DEFAULT_URL = RAW .. "yoki/main/hub.lua", RAW .. "yoki/main/universal.lua"
local HOP_URL = RAW .. "cool-gui/refs/tags/v3.14/addons/serverhop.lua"

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

return function(UI)
    local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
    local kit = { on = {} } -- on: flag -> whether that kit.toggle is on

    function kit.download(url) return shared and shared.get(url) or game:HttpGet(url, true) end

    -- === CHARACTER ===
    -- Your character, its Humanoid and its HumanoidRootPart, or nil while you are dead or spawning
    function kit.parts()
        local char = LocalPlayer.Character
        local hum, root = char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
        if not (hum and root) or hum.Health <= 0 then return nil end
        return char, hum, root
    end
    -- Puts you at a CFrame. Returns whether it could
    function kit.moveTo(cf)
        local char, hum, root = kit.parts()
        if not char then
            UI:notify("No character", "Wait until you have spawned.", "warning")
            return false
        end
        if hum.SeatPart then hum.Sit = false end
        root.AssemblyLinearVelocity = Vector3.zero
        char:PivotTo(cf)
        return true
    end

    -- === SWITCHES ===
    -- Changes properties while a switch is on and puts the old values back: o.set(obj, "WalkSpeed", 50), o.restore()
    function kit.override()
        local old, o, count, limit = {}, {}, 0, 500
        local function forgetGone() -- bodies you had before you respawned
            count = 0
            for obj in pairs(old) do
                if (obj:IsA("BasePart") or obj:IsA("Humanoid")) and not obj:IsDescendantOf(game) then old[obj] = nil else count += 1 end
            end
            limit = math.max(500, count * 2)
        end
        function o.set(obj, prop, value)
            if obj[prop] == value then return end
            if not old[obj] then
                if count >= limit then forgetGone() end
                old[obj] = {}
                count += 1
            end
            if old[obj][prop] == nil then old[obj][prop] = obj[prop] end
            obj[prop] = value
        end
        function o.restore()
            for obj, props in pairs(old) do
                for prop, value in pairs(props) do pcall(function() obj[prop] = value end) end
            end
            table.clear(old)
            count = 0
        end
        UI:onUnload(o.restore)
        return o
    end
    -- A toggle whose state is in kit.on[flag]. changed(on) is optional
    function kit.toggle(group, title, desc, flag, default, changed)
        kit.on[flag] = default == true
        return group:addToggle(title, desc, default == true, function(on)
            kit.on[flag] = on
            if changed then changed(on) end
        end, flag)
    end
    -- Runs fn every so many seconds while the switch is on. What fn returns doesn't matter.
    -- When it stops with an error three times in a row, you get one message and the switch goes off.
    function kit.auto(flag, seconds, fn)
        local failed = 0
        UI:loop(seconds, function()
            if not kit.on[flag] then
                failed = 0
                return
            end
            local ok, err = pcall(fn)
            failed = ok and 0 or failed + 1
            if not ok then UI:log(flag .. ": " .. tostring(err), "danger") end
            if failed >= 3 and UI:isAlive() then
                failed = 0
                UI:setFlag(flag, false)
                UI:notify("Switched off", ("Something changed in the game, so \"%s\" stopped: %s"):format(flag, tostring(err):sub(1, 120)), "danger", 12)
            end
        end)
    end
    UI:onUnload(function() -- a loop that is waiting for the server stops too
        for flag in pairs(kit.on) do kit.on[flag] = false end
    end)

    -- === MOVEMENT === flags: speedOn, speed, fly, flySpeed, noclip
    function kit.walkSpeed(group, opts)
        opts = opts or {}
        local keep, speed = kit.override(), opts.default or 32
        local row = kit.toggle(group, "Walk Speed", opts.desc or "Keeps your speed at the number below.", "speedOn", false, function(on)
            if not on then keep.restore() end
        end)
        local slider = group:addSlider("Speed", ("Normal is %d."):format(opts.normal or 16), opts.normal or 16, opts.max or 100, speed, function(v) speed = v end, { flag = "speed" })
        if UI.foldUnder then UI:foldUnder(row, slider) end -- since cool-gui v3.13
        UI:track(RunService.Heartbeat:Connect(function()
            if not kit.on.speedOn then return end
            local _, hum = kit.parts()
            if hum and hum.WalkSpeed ~= 0 then keep.set(hum, "WalkSpeed", speed) end -- 0: the game holds you still
        end))
        return row
    end

    function kit.fly(group, opts)
        opts = opts or {}
        local flySpeed, flying = opts.default or 60, nil
        local function stop()
            if not flying then return end
            local f = flying
            flying = nil
            for _, obj in ipairs(f.made) do obj:Destroy() end
            pcall(function() f.hum.PlatformStand = false end)
        end
        local function start(hum, root)
            local at, push, turn = Instance.new("Attachment"), Instance.new("LinearVelocity"), Instance.new("AlignOrientation")
            push.Attachment0, push.MaxForce, push.VectorVelocity = at, math.huge, Vector3.zero
            turn.Mode, turn.Attachment0, turn.RigidityEnabled = Enum.OrientationAlignmentMode.OneAttachment, at, true
            at.Parent, push.Parent, turn.Parent = root, root, root
            flying = { hum = hum, root = root, push = push, turn = turn, made = { push, turn, at } }
        end
        local function down(key) return UserInputService:IsKeyDown(Enum.KeyCode[key]) end
        local function direction(facing, hum)
            local ahead, side, up = 0, 0, 0
            if not UserInputService:GetFocusedTextBox() then
                ahead = (down("W") and 1 or 0) - (down("S") and 1 or 0)
                side = (down("D") and 1 or 0) - (down("A") and 1 or 0)
                up = ((down("Space") or down("E")) and 1 or 0) - ((down("LeftControl") or down("Q")) and 1 or 0)
            end
            local look, right = facing.LookVector, facing.RightVector
            if ahead == 0 and side == 0 and hum.MoveDirection.Magnitude > 0.05 then -- thumbstick on a phone or controller
                local flat = Vector3.new(look.X, 0, look.Z)
                if flat.Magnitude > 0.01 then ahead = hum.MoveDirection:Dot(flat.Unit) end
                side = hum.MoveDirection:Dot(right)
            end
            local dir = look * ahead + right * side + Vector3.yAxis * up
            return dir.Magnitude > 1 and dir.Unit or dir
        end
        local row = kit.toggle(group, "Fly", opts.desc or "WASD to steer, Space or E up, Ctrl or Q down.", "fly", false, function(on)
            if not on then stop() end
        end)
        local slider = group:addSlider("Fly Speed", "Studs per second.", 10, opts.max or 400, flySpeed, function(v) flySpeed = v end, { flag = "flySpeed" })
        if UI.foldUnder then UI:foldUnder(row, slider) end
        UI:track(RunService.RenderStepped:Connect(function()
            if not kit.on.fly then return stop() end
            local _, hum, root = kit.parts()
            local cam = workspace.CurrentCamera
            if not (hum and cam) then return stop() end
            if flying and (flying.root ~= root or not flying.push.Parent) then stop() end
            if not flying then start(hum, root) end
            hum.PlatformStand = true
            flying.push.VectorVelocity = direction(cam.CFrame, hum) * flySpeed
            flying.turn.CFrame = cam.CFrame.Rotation
        end))
        UI:onUnload(stop)
        return row
    end

    function kit.noclip(group)
        local keep = kit.override()
        local row = kit.toggle(group, "Noclip", "Walk through walls.", "noclip", false, function(on)
            if not on then keep.restore() end
        end)
        UI:track(RunService.Stepped:Connect(function()
            local char = kit.on.noclip and LocalPlayer.Character
            if not char then return end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then keep.set(part, "CanCollide", false) end
            end
        end))
        return row
    end

    -- === SEEING THINGS THROUGH WALLS ===
    -- For anything in the map: m.set(object, part, text, color, health?), m.drop(object), m.clear(), m.keep({ [object] = true }) drops the rest
    -- health is optional, from 0 to 1. It is added as a percentage that goes from green to red.
    local GLOWS = 25 -- Roblox shows about 31 glows at a time and drops the rest at random, so only the closest get one
    local all, watching = {}, false -- every marker of this hub -> true
    local function shareGlows()
        local cam, list = workspace.CurrentCamera, {}
        local from = cam and cam.CFrame.Position or Vector3.zero
        for t in pairs(all) do
            local ok, at = pcall(function() return t.part:IsA("BasePart") and t.part.Position or t.part:GetPivot().Position end)
            table.insert(list, { t = t, away = ok and (at - from).Magnitude or math.huge })
        end
        table.sort(list, function(a, b) return a.away < b.away end)
        for i, item in ipairs(list) do item.t.glow.Enabled = i <= GLOWS end
    end
    function kit.markers()
        if not watching then
            watching = true
            UI:loop(0.3, function() if next(all) then shareGlows() end end)
        end
        local tags, holder, m = {}, nil, {}
        function m.drop(obj)
            local t = tags[obj]
            if not t then return end
            tags[obj], all[t] = nil, nil
            t.board:Destroy()
            t.glow:Destroy()
        end
        function m.clear()
            for obj in pairs(tags) do m.drop(obj) end
        end
        function m.keep(wanted)
            for obj in pairs(tags) do
                if not wanted[obj] then m.drop(obj) end
            end
        end
        function m.set(obj, part, text, color, health)
            local t = tags[obj]
            if not t then
                if not holder then
                    holder = Instance.new("Folder")
                    holder.Name, holder.Parent = "YokiMarkers", UI.ScreenGui
                end
                local board, label, glow = Instance.new("BillboardGui"), Instance.new("TextLabel"), Instance.new("Highlight")
                board.AlwaysOnTop, board.Size, board.StudsOffset = true, UDim2.fromOffset(200, 34), Vector3.new(0, 3.2, 0)
                label.BackgroundTransparency, label.Size, label.Font, label.TextSize = 1, UDim2.fromScale(1, 1), Enum.Font.GothamMedium, 13
                label.TextStrokeTransparency, label.TextYAlignment, label.Parent = 0.4, Enum.TextYAlignment.Bottom, board
                label.RichText = true
                glow.FillTransparency, glow.OutlineTransparency, glow.DepthMode, glow.Enabled = 0.75, 0, Enum.HighlightDepthMode.AlwaysOnTop, false
                board.Parent, glow.Parent = holder, holder
                t = { board = board, label = label, glow = glow }
                tags[obj], all[t] = t, true
            end
            t.part, t.board.Adornee, t.glow.Adornee = part, part, obj
            text = tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
            if health then
                health = math.clamp(health, 0, 1)
                text ..= (" · <font color=\"#%s\">%d%%</font>"):format(Color3.fromHSV(health * 0.33, 0.75, 1):ToHex(), health * 100 + 0.5)
            end
            t.label.Text, t.label.TextColor3 = text, color
            t.glow.FillColor, t.glow.OutlineColor = color, color
        end
        UI:onUnload(m.clear)
        return m
    end

    -- Flag: esp. color(player) is optional and may return nil to leave a player out
    function kit.players(group, opts)
        opts = opts or {}
        local marks = kit.markers()
        local function draw()
            local seen = {}
            local _, _, me = kit.parts()
            for _, plr in ipairs(Players:GetPlayers()) do
                local char = plr ~= LocalPlayer and plr.Character
                local root, hum = char and char:FindFirstChild("HumanoidRootPart"), char and char:FindFirstChildOfClass("Humanoid")
                local color = Color3.fromRGB(110, 162, 255)
                if opts.color then color = opts.color(plr) end
                if root and hum and color then
                    seen[char] = true
                    local away = me and ("%d studs"):format((root.Position - me.Position).Magnitude) or ""
                    marks.set(char, root, plr.DisplayName .. "\n" .. away, color, hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 0)
                end
            end
            marks.keep(seen)
        end
        local row = kit.toggle(group, "Show Players", "Name, health and distance through walls.", "esp", false, function(on)
            if on then draw() else marks.clear() end
        end)
        UI:loop(0.2, function() if kit.on.esp then draw() end end)
        return row
    end

    -- === TOOLS === flags: antiAfk, reload
    function kit.travel(how, opts) -- "hop" with { sort = "smallest" | "random" }, or "rejoin" with {}
        local ok, src = pcall(kit.download, HOP_URL)
        local fn = ok and loadstring(src)
        if not fn then return UI:notify("Could not hop", "The hop helper did not download. Try again.", "danger") end
        opts.autoExecUrl = kit.on.reload and HUB_URL or nil
        UI:notify("Leaving", how == "rejoin" and "Joining this server again..." or "Looking for a server...", "info")
        local went, why = fn()[how](opts)
        if not went then UI:notify("Could not hop", tostring(why), "danger") end
    end
    function kit.wiggle() -- Roblox counts this as a key press
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton2(Vector2.new())
    end
    -- Anti-AFK, server hop, rejoin and the button for the default hub. opts.afk: another description for Anti-AFK
    function kit.tools(group, opts)
        kit.toggle(group, "Anti-AFK", opts and opts.afk or "Roblox disconnects you after 20 minutes without a key press. This stops that.", "antiAfk", true)
        UI:track(LocalPlayer.Idled:Connect(function() if kit.on.antiAfk then kit.wiggle() end end))
        kit.toggle(group, "Start Again After a Hop", "Turn on if this hub is not in your executor's AutoExec folder.", "reload", false)
        group:addButtonRow("Join Another Server", "Quiet has the fewest players.", {
            { text = "Quiet", style = "accent", callback = function() kit.travel("hop", { sort = "smallest" }) end },
            { text = "Random", callback = function() kit.travel("hop", { sort = "random" }) end },
        })
        group:addButton("Join This Server Again", "Fixes most stuck games.", "Rejoin", function() kit.travel("rejoin", {}) end)
        group:addButton("Default Hub", "Opens next to this one: auto-rejoin, staff alerts, FPS limit and more.", "Open", function()
            if shared then
                local opened, why = shared.openDefault()
                if not opened then UI:notify("Could not open", "The default hub " .. tostring(why), "danger") end
                return
            end
            local ok, src = pcall(kit.download, DEFAULT_URL)
            local fn = ok and loadstring(src, "=Yoki")
            if not fn then return UI:notify("Could not open", "The default hub did not download. Try again.", "danger") end
            fn()
        end)
    end

    return kit
end
