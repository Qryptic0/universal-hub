-- More of Roblox than world.luau has: directions, attributes, tags, paths. Behaviour is simple, not exact.
do
    local v3 = Vector3.new
    Vector3.xAxis, Vector3.zAxis, Vector3.one = v3(1, 0, 0), v3(0, 0, 1), v3(1, 1, 1)
    local vm = getmetatable(v3())
    vm.__unm = function(a) return a * -1 end
    local vget = vm.__index
    vm.__index = function(s, k)
        if k == "Unit" and s.X == 0 and s.Y == 0 and s.Z == 0 then return v3() end
        if k == "Lerp" then return function(a, b, t) return a + (b - a) * t end end
        if k == "Cross" then return function(a, b) return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end end
        return vget(s, k)
    end
    local cm = getmetatable(CFrame.new())
    local plain, cget = CFrame.new, cm.__index
    local function pointed(p, look)
        local c = plain(p.X, p.Y, p.Z)
        rawset(c, "_look", look)
        return c
    end
    CFrame.new = function(x, y, z)
        if type(x) == "table" then return y and pointed(x, (y - x).Unit) or plain(x.X, x.Y, x.Z) end
        return plain(x, y, z)
    end
    CFrame.lookAt = function(a, b) return pointed(a, (b - a).Unit) end
    CFrame.Angles = function() return plain() end
    CFrame.identity = plain()
    cm.__eq = function(a, b) return a.Position == b.Position and a.LookVector == b.LookVector end -- or a part could not turn on the spot
    cm.__index = function(s, k)
        local look = rawget(s, "_look") or LOOK or v3(0, 0, -1)
        if k == "LookVector" then return look
        elseif k == "RightVector" then return v3(-look.Z, 0, look.X)
        elseif k == "UpVector" then return v3(0, 1, 0)
        elseif k == "X" or k == "Y" or k == "Z" then return s.Position[k]
        elseif k == "Rotation" then return pointed(v3(), look)
        elseif k == "Lerp" then return function(a, b, t) return pointed(a.Position + (b.Position - a.Position) * t, look) end
        elseif k == "PointToWorldSpace" then return function(a, p) return a.Position + p end
        elseif k == "PointToObjectSpace" then return function(a, p) return p - a.Position end end
        return cget(s, k)
    end

    local function enum(name, words)
        local e, n = {}, 0
        for w in words:gmatch("%S+") do
            n += 100
            e[w] = setmetatable({ Name = w, Value = n, EnumType = name }, { __t = "EnumItem", __tostring = function() return "Enum." .. name .. "." .. w end })
        end
        rawset(Enum, name, e)
    end
    enum("RenderPriority", "Input Camera Character Last")
    enum("PathStatus", "Success NoPath")
    enum("PathWaypointAction", "Walk Jump")
    enum("HumanoidRigType", "R6 R15")
    enum("MouseBehavior", "Default LockCenter LockCurrentPosition")
    enum("Material", "Air Plastic Neon Sand Water Grass")
    OverlapParams = { new = function() return {} end }
    CLASS.UserInputService.MouseBehavior = Enum.MouseBehavior.Default

    for class, props in pairs({
        ModuleScript = {}, LocalScript = {}, Folder = {}, StringValue = { Value = "" }, NumberValue = { Value = 0 }, BoolValue = { Value = false },
        UnreliableRemoteEvent = {}, BindableEvent = {}, SurfaceGui = {}, Sound = { Volume = 1, SoundId = "" }, MeshPart = { CFrame = CFrame.new() },
    }) do CLASS[class] = CLASS[class] or props end
    ISA.ValueBase = { IntValue = 1, StringValue = 1, NumberValue = 1, BoolValue = 1 }
    ISA.BasePart = { Part = 1, MeshPart = 1 }
    for key, value in pairs({ Size = v3(2, 2, 1), Material = Enum.Material.Plastic, LocalTransparencyModifier = 0 }) do CLASS.Part[key] = value end
    for key, value in pairs({ AutoRotate = true, Jump = false, HipHeight = 2, RigType = Enum.HumanoidRigType.R15 }) do CLASS.Humanoid[key] = value end
    CLASS.ProximityPrompt.Enabled, CLASS.ProximityPrompt.MaxActivationDistance = true, 10
    CLASS.Camera.Focus = CFrame.new()

    function M:GetAttribute(name) return (rawget(self, "_a") or {})[name] end
    function M:SetAttribute(name, value)
        rawset(self, "_a", rawget(self, "_a") or {})
        rawget(self, "_a")[name] = value
    end
    function M:FindFirstChild(name, deep)
        for _, c in ipairs(self:GetChildren()) do if c.Name == name then return c end end
        if deep then for _, c in ipairs(self:GetDescendants()) do if c.Name == name then return c end end end
        return nil
    end
    function M:FindFirstChildOfClass(class)
        for _, c in ipairs(self:GetChildren()) do if c.ClassName == class then return c end end
        return nil
    end
    function M:FindFirstAncestorOfClass(class)
        local at = self.Parent
        while at do
            if at.ClassName == class then return at end
            at = at.Parent
        end
        return nil
    end
    function M:WaitForChild(name, seconds)
        local from = os.clock()
        while os.clock() - from < (seconds or 1e6) do
            local c = self:FindFirstChild(name)
            if c then return c end
            task.wait()
        end
        return nil
    end
    TAGS = {} -- tag -> objects
    function M:GetTagged(tag) return table.clone(TAGS[tag] or {}) end
    function M:HasTag(tag) return table.find(TAGS[tag] or {}, self) ~= nil end
    local signal = function() return { Connect = function() return { Disconnect = function() end, Connected = true } end } end
    function M:GetInstanceAddedSignal() return signal() end
    function M:GetInstanceRemovedSignal() return signal() end
    function M:GetServerTimeNow() return 1800000000 + os.clock() end
    function M:GetPartBoundsInRadius() return {} end
    function M:GetPartBoundsInBox() return {} end
    function M:IsMouseButtonPressed() return false end
    function M:Move() end
    function M:MoveTo() end
    function M:EquipTool(tool) tool.Parent = self.Parent end
    function M:UnequipTools() end
    function M:WorldToViewportPoint(p) return v3(640 + p.X, 360 - p.Y, 1), true end
    M.WorldToScreenPoint = M.WorldToViewportPoint
    function M:CreatePath()
        local path = { Status = Enum.PathStatus.NoPath }
        local points = {}
        function path:ComputeAsync(a, b)
            task.wait(0.05)
            path.Status = Enum.PathStatus.Success
            points = { { Position = a, Action = Enum.PathWaypointAction.Walk }, { Position = b, Action = Enum.PathWaypointAction.Walk } }
        end
        function path:GetWaypoints() return points end
        return path
    end

    -- workspace.Map.Door as well as workspace:FindFirstChild("Map"), and what the server sends
    local EVENTS_FROM_SERVER = {}
    local get = IM.__index
    IM.__index = function(self, key)
        if key == "OnClientEvent" then
            local e = EVENTS_FROM_SERVER[self]
            if not e then
                e = { list = {} }
                function e:Connect(fn)
                    table.insert(e.list, fn)
                    return { Connected = true, Disconnect = function()
                        local at = table.find(e.list, fn)
                        if at then table.remove(e.list, at) end
                    end }
                end
                function e:Fire(...) for _, fn in ipairs(table.clone(e.list)) do task.spawn(fn, ...) end end
                EVENTS_FROM_SERVER[self] = e
            end
            return e
        end
        for _, c in ipairs(rawget(self, "_k") or {}) do
            if rawget(c, "_p").Name == key then return c end
        end
        return get(self, key)
    end
    function fromServer(remote, ...) remote.OnClientEvent:Fire(...) end

    MODULES = {} -- ModuleScript -> what require gives
    require = function(module) return MODULES[module] or error("this module is not in tests/games") end
end
