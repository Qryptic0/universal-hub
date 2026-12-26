do -- a small 3D world for the simulator
    local V = { __t = "Vector3" }
    local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
    V.__index = function(s, k) if k == "Magnitude" then return math.sqrt(s.X ^ 2 + s.Y ^ 2 + s.Z ^ 2) elseif k == "Unit" then return s / s.Magnitude elseif k == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end error("Vector3 has no " .. tostring(k), 2) end
    V.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end; V.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
    V.__mul = function(a, b) if type(a) == "number" then a, b = b, a end; return v3(a.X * b, a.Y * b, a.Z * b) end; V.__div = function(a, b) return v3(a.X / b, a.Y / b, a.Z / b) end
    V.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
    Vector3 = { new = v3, zero = v3(), yAxis = v3(0, 1, 0) }
    local C = { __t = "CFrame" }
    local function cf(p) return setmetatable({ Position = p }, C) end
    C.__index = function(s, k) if k == "LookVector" then return LOOK or v3(0, 0, -1) elseif k == "RightVector" then return v3(1, 0, 0) elseif k == "ToObjectSpace" then return function(a, b) return cf(b.Position - a.Position) end elseif k == "Rotation" then return cf(v3()) elseif k == "GetComponents" then return function(c) local p = c.Position; return p.X, p.Y, p.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1 end elseif k == "ToOrientation" then return function() return 0, 0, 0 end end error("CFrame has no " .. tostring(k), 2) end
    C.__mul = function(a, b) return cf(a.Position + b.Position) end; C.__add = function(a, b) return cf(a.Position + b) end
    C.__eq = function(a, b) return a.Position == b.Position end; CFrame = { fromOrientation = function(p, y) YAW = y; return cf(v3()) end, new = function(x, y, z) return cf(v3(x, y, z)) end }
    local function enum(n, l) local e = {}; for w in l:gmatch("%S+") do e[w] = setmetatable({ Name = w, Value = 0, EnumType = n }, { __t = "EnumItem", __tostring = function() return n .. "." .. w end }) end; rawset(Enum, n, e) end
    enum("Material", "Air Grass Plastic")
    enum("HumanoidStateType", "Jumping"); enum("OrientationAlignmentMode", "OneAttachment TwoAttachment"); enum("HighlightDepthMode", "AlwaysOnTop Occluded"); enum("RaycastFilterType", "Exclude Include")
    CLASS.Humanoid = { WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, UseJumpPower = true, Health = 80, MaxHealth = 100, PlatformStand = false, MoveDirection = v3(), Sit = false, FloorMaterial = Enum.Material.Grass }
    enum("MouseBehavior", "Default LockCurrentPosition"); enum("CameraType", "Custom Scriptable"); enum("CreatorType", "User Group"); enum("AnimationPriority", "Core Idle Movement Action"); enum("CameraMode", "Classic LockFirstPerson"); enum("QualityLevel", "Automatic Level01"); enum("ConnectionError", "OK DisconnectLuaKick DisconnectEvicted DisconnectDuplicatePlayer TeleportFailure"); CLASS.Part = { Anchored = false, CanCollide = true, CFrame = CFrame.new(), AssemblyLinearVelocity = v3() }; CLASS.Model = {}; CLASS.Attachment = {}
    CLASS.LinearVelocity = { MaxForce = 0, VectorVelocity = v3() }; CLASS.AlignOrientation = { Mode = Enum.OrientationAlignmentMode.TwoAttachment, RigidityEnabled = false, CFrame = CFrame.new() }
    CLASS.Highlight = { FillTransparency = .5, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = true, FillColor = Color3.new(), OutlineColor = Color3.new() }
    CLASS.BillboardGui = { AlwaysOnTop = false, Size = UDim2.new(), StudsOffset = v3() }
    CLASS.Lighting = { Brightness = 3, ClockTime = 2, GlobalShadows = true, OutdoorAmbient = Color3.new(), Ambient = Color3.new(), FogEnd = 500, FogStart = 0, FogColor = Color3.new(), ExposureCompensation = 0, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1 }; CLASS.Atmosphere = { Density = .4 }
    CLASS.Camera.CFrame, CLASS.Camera.FieldOfView = CFrame.new(), 70; CLASS.Workspace.Gravity = 196.2; CLASS.DataModel.GameId = 99
    for _, c in ipairs({ "Backpack", "Tool", "RemoteEvent", "RemoteFunction", "ClickDetector" }) do CLASS[c] = {} end; CLASS.IntValue = { Value = 0 }; CLASS.ProximityPrompt = { HoldDuration = 2, ActionText = "", ObjectText = "" }
    ISA.ValueBase = { IntValue = 1 }; function M:GetAttributes() return rawget(self, "_a") or {} end
    -- properties that may be nil
    local loose = { Attachment0 = 1, Adornee = 1, Character = 1, Team = 1, SeatPart = 1, CameraSubject = 1, TeamColor = 1 }
    local oi, on = IM.__index, IM.__newindex
    IM.__index = function(s, k) if loose[k] then return rawget(s, "_p")[k] end; if k == "Position" and rawget(s, "_c") == "Part" then return s.CFrame.Position end; return oi(s, k) end
    IM.__newindex = function(s, k, v) if loose[k] then rawget(s, "_p")[k] = v else on(s, k, v) end end
    ISA.BasePart = { Part = 1 }; ISA.PostEffect = { BlurEffect = 1 }; CLASS.BlurEffect = { Enabled = true }; CLASS.ParticleEmitter = { Enabled = true }
    CLASS.Camera.CameraType = Enum.CameraType.Custom; CLASS.Player.CameraMode = Enum.CameraMode.LockFirstPerson; CLASS.Player.CameraMaxZoomDistance = 128; CLASS.Workspace.Terrain = 1; CLASS.UserInputService = CLASS.UserInputService or {}; CLASS.UserInputService.MouseBehavior = Enum.MouseBehavior.Default
    EVENTS.ProximityPromptService = { PromptTriggered = true, PromptShown = true, PromptHidden = true }; EVENTS.GuiService = EVENTS.GuiService or {}; EVENTS.GuiService.ErrorMessageChanged = true
    GLOBAL_EVENTS.DescendantAdded = true; ERR = Enum.ConnectionError.OK; function M:GetErrorCode() return ERR end; TP = 0; CLICKS = {}; ACT = 0
    function M:SendKeyEvent() end; function M:IsFriendsWith() return false end; function M:GetRankInGroup() return 0 end; function M:GetRoleInGroup() return "Guest" end; rawget(game, "_p").CreatorType = Enum.CreatorType.Group; rawget(game, "_p").CreatorId = 7; function M:Activate() ACT += 1 end; function M:SendMouseButtonEvent(x, y, b, d) if d then table.insert(CLICKS, { x, y }) end end; function M:GetMouseDelta() return Vector2.new(10, 0) end
    function M:GetPivot() local q = self:FindFirstChildWhichIsA("BasePart", true); return q and q.CFrame or CFrame.new() end
    local ff = M.FindFirstChildWhichIsA; function M:FindFirstChildWhichIsA(c, deep) if not deep then return ff(self, c) end for _, d in ipairs(self:GetDescendants()) do if d:IsA(c) then return d end end return nil end
    local ido = M.IsDescendantOf; function M:IsDescendantOf(o) return ido(self, o == game and workspace or o) or (o == game and ido(self, game:GetService("Lighting"))) end
    CLASS.RenderSettings = { QualityLevel = Enum.QualityLevel.Automatic }; local rs = inst("RenderSettings"); RENDER = rs; settings = function() return { Rendering = rs } end
    SENT = {}; HOOKS = 0; NC = nil; OWN = false; NAMECALL = function(self, ...) table.insert(SENT, { self, NC, select("#", ...), ... }); return "answer", nil end
    genv.getnamecallmethod = function() return NC end; genv.checkcaller = function() return OWN end; genv.newcclosure = function(f) return f end
    genv.hookmetamethod = function(o, n, f) assert(o == game and n == "__namecall"); HOOKS += 1; local b = NAMECALL; NAMECALL = f; return b end
    function M:FireServer(...) NC = "FireServer"; return NAMECALL(self, ...) end; function M:InvokeServer(...) NC = "InvokeServer"; return NAMECALL(self, ...) end
    M.GetPlayerFromCharacter = M.GetPlayerFromCharacter or function(self, c) for _, p in ipairs(self:GetPlayers()) do if p.Character == c then return p end end return nil end
    CAP = 165; genv.setfpscap = function(n) CAP = n end; genv.getfpscap = function() return CAP end
    EVENTS.UserInputService.JumpRequest = true; EVENTS.TeleportService = { TeleportInitFailed = true }
    function M:PivotTo(c) local h = self:FindFirstChild("HumanoidRootPart"); if self.Name == "UniversalHubGhost" then rawset(self, "_piv", c) elseif h then h.CFrame = c end end; CLASS.Model = CLASS.Model or {}; CLASS.Model.WorldPivot = CFrame.new()
    function M:ChangeState(s) JUMPS = (JUMPS or 0) + 1 end
    function M:ViewportPointToRay() return { Origin = v3(0, 50, 0), Direction = v3(0, -1, 0) } end
    function M:Raycast() return { Position = v3(70, 0, 7) } end
    function M:CaptureController() AFK = (AFK or 0) + 1 end; function M:ClickButton2() end; function M:IsLoaded() return true end
    function M:TeleportToPlaceInstance(p, id) TELEPORT = id end; function M:Teleport() TELEPORT = "place"; TP += 1 end
    function M:SetCore(_, t) table.insert(NOTES, t.Text) end; function M:GetProductInfo() return { Name = "Cool \"Game\"\n!" } end
    RaycastParams = { new = function() return {} end }; NOTES = {}
    function spawnChar(plr, x)
        local m = inst("Model"); m.Name = plr.Name; m.Parent = workspace
        for _, n in ipairs({ "HumanoidRootPart", "Head" }) do local p = Instance.new("Part"); p.Name = n; p.CFrame = CFrame.new(x, 3, 0); p.Parent = m end
        local h = Instance.new("Humanoid"); h.Parent = m; if plr.Character then plr.Character:Destroy() end; plr.Character = m; return m, h, m:FindFirstChild("HumanoidRootPart")
    end
    CLASS.BillboardGui.Enabled = true; BINDS = {}; function M:BindToRenderStep(n, p, f) BINDS[n] = f end; function M:UnbindFromRenderStep(n) BINDS[n] = nil end
    CLASS.Workspace.FallenPartsDestroyHeight = -500; CLASS.Workspace.AuthorityMode = "x"; CLASS.Part.AssemblyAngularVelocity = v3(); CLASS.Part.CastShadow = true; CLASS.Part.CanTouch = true; CLASS.Part.CanQuery = true; CLASS.Part.Color = Color3.new(1, 1, 1); CLASS.Part.Transparency = 0; CLASS.Part.AssemblyLinearVelocity = v3()
    OWNER = true; genv.isnetworkowner = function() return OWNER end
    function M:Clone() local c = Instance.new(self.ClassName); c.Name = self.Name; c.CFrame = self.CFrame; return c end
    local st = step; function step(dt) if not MINIMIZED then for _, f in pairs(BINDS) do f(dt or 1 / 60) end end; if DRAWN then DRAWN() end; game:GetService("RunService").Stepped:Fire(now, dt or 1 / 60); st(dt) end
end
