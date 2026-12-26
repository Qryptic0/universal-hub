-- Offline Roblox GUI simulator: strict instances, real layout, tweens, input, HTML snapshots.
SIM = SIM or {}
if SIM.inset == nil then SIM.inset = 58 end
stats = { new = 0, byClass = {}, tweens = 0, sets = 0, errors = {}, warnings = {} }
local rawtype = type

---------------------------------------------------------------- datatypes
local Color3mt = { __t = "Color3" }
Color3mt.__index = Color3mt
Color3mt.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
Color3 = {}
function Color3.new(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3mt) end
function Color3.fromRGB(r, g, b) return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end
function Color3.fromHSV(h, s, v)
    local i = math.floor(h * 6); local f = h * 6 - i
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    i = i % 6
    if i == 0 then return Color3.new(v, t, p) elseif i == 1 then return Color3.new(q, v, p) elseif i == 2 then return Color3.new(p, v, t)
    elseif i == 3 then return Color3.new(p, q, v) elseif i == 4 then return Color3.new(t, p, v) end
    return Color3.new(v, p, q)
end
function Color3mt:Lerp(o, t) return Color3.new(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t) end
function Color3mt:ToHex()
    local function c(x) return math.floor(math.clamp(x, 0, 1) * 255 + 0.5) end
    return string.format("%02x%02x%02x", c(self.R), c(self.G), c(self.B))
end
function Color3mt:ToHSV()
    local r, g, b = self.R, self.G, self.B
    local mx, mn = math.max(r, g, b), math.min(r, g, b); local d = mx - mn
    local h = 0
    if d > 0 then
        if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
        h /= 6
    end
    return h, mx == 0 and 0 or d / mx, mx
end

local V2 = { __t = "Vector2" }
Vector2 = {}
function Vector2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2) end
V2.__index = function(s, k) if k == "Magnitude" then return math.sqrt(s.X ^ 2 + s.Y ^ 2) end; error("Vector2 has no member " .. tostring(k), 2) end
V2.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
V2.__add = function(a, b) return Vector2.new(a.X + b.X, a.Y + b.Y) end
V2.__sub = function(a, b) return Vector2.new(a.X - b.X, a.Y - b.Y) end
V2.__div = function(a, b) return Vector2.new(a.X / b, a.Y / b) end
V2.__mul = function(a, b) return Vector2.new(a.X * b, a.Y * b) end
Vector2.zero = Vector2.new(0, 0)
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, { __t = "Vector3", __sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end }) end }

local UDmt = { __t = "UDim", __eq = function(a, b) return a.Scale == b.Scale and a.Offset == b.Offset end }
UDmt.__index = UDmt
local function trunc(n) return n >= 0 and math.floor(n) or math.ceil(n) end
-- Real UDim offsets are integers
UDim = { new = function(s, o) return setmetatable({ Scale = s or 0, Offset = trunc(o or 0) }, UDmt) end }
local UD2 = { __t = "UDim2", __eq = function(a, b) return a.X == b.X and a.Y == b.Y end }
UD2.__index = UD2
UDim2 = {}
function UDim2.new(a, b, c, d) return setmetatable({ X = UDim.new(a, b), Y = UDim.new(c, d) }, UD2) end
function UDim2.fromOffset(x, y) return UDim2.new(0, x, 0, y) end
function UDim2.fromScale(x, y) return UDim2.new(x, 0, y, 0) end

local function lerpUD(a, b, t) return UDim.new(a.Scale + (b.Scale - a.Scale) * t, a.Offset + (b.Offset - a.Offset) * t) end
local function lerpAny(a, b, t)
    local k = typeof(b)
    if k == "number" then return a + (b - a) * t
    elseif k == "Color3" then return a:Lerp(b, t)
    elseif k == "UDim2" then return setmetatable({ X = lerpUD(a.X, b.X, t), Y = lerpUD(a.Y, b.Y, t) }, UD2)
    elseif k == "UDim" then return lerpUD(a, b, t)
    elseif k == "Vector2" then return Vector2.new(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t) end
    error("cannot tween " .. k)
end

local function seqtype(name, kp)
    return { new = function(a, b)
        local s = { Keypoints = {} }
        if rawtype(a) == "table" and getmetatable(a) == nil then s.Keypoints = a
        else s.Keypoints = { { Time = 0, Value = a }, { Time = 1, Value = b == nil and a or b } } end
        return setmetatable(s, { __t = name })
    end }, { new = function(t, v) return setmetatable({ Time = t, Value = v }, { __t = kp }) end }
end
NumberSequence, NumberSequenceKeypoint = seqtype("NumberSequence", "NumberSequenceKeypoint")
ColorSequence, ColorSequenceKeypoint = seqtype("ColorSequence", "ColorSequenceKeypoint")
TweenInfo = { new = function(t, style, dir, rep, rev, delay) return setmetatable({ Time = t or 1, Style = style, Dir = dir, Delay = delay or 0 }, { __t = "TweenInfo" }) end }

local ENUMS = {
    ApplyStrokeMode = "Contextual Border", AutomaticSize = "None X Y XY", EasingDirection = "In Out InOut",
    EasingStyle = "Linear Sine Back Quad Quart Quint Bounce Elastic Exponential Circular Cubic",
    FillDirection = "Horizontal Vertical", Font = "Legacy BuilderSans BuilderSansMedium BuilderSansBold BuilderSansExtraBold Merriweather SourceSans Gotham GothamMedium GothamBold",
    HorizontalAlignment = "Center Left Right", VerticalAlignment = "Center Top Bottom", SortOrder = "Name Custom LayoutOrder",
    TextTruncate = "None AtEnd SplitWord", TextXAlignment = "Left Right Center", TextYAlignment = "Top Center Bottom",
    UserInputType = "MouseButton1 MouseButton2 MouseButton3 MouseWheel MouseMovement Touch Keyboard Focus Accelerometer Gyro Gamepad1 TextInput None",
    UserInputState = "Begin Change End Cancel None", ZIndexBehavior = "Global Sibling", LineJoinMode = "Round Bevel Miter",
    ScrollingDirection = "X Y XY", ScrollBarInset = "None ScrollBar Always", ElasticBehavior = "WhenScrollable Always Never", PlaybackState = "Begin Delayed Playing Paused Completed Cancelled",
    KeyCode = "Unknown Backspace Tab Return Escape Space Slash Up Down Left Right RightShift LeftShift RightControl LeftControl RightAlt LeftAlt Insert Delete Home End PageUp PageDown KeypadEnter F1 F2 F3 F4 F5 F6 A B C D E F G H I J K L M N O P Q R S T U V W X Y Z Zero One Two Three",
}
Enum = {}
for name, list in pairs(ENUMS) do
    local e = {}
    local i = 0
    for w in string.gmatch(list, "%S+") do e[w] = setmetatable({ Name = w, Value = i, EnumType = name }, { __t = "EnumItem", __tostring = function(s) return "Enum." .. name .. "." .. s.Name end }); i += 1 end
    Enum[name] = setmetatable(e, { __index = function(_, k) error(tostring(k) .. " is not a valid member of Enum." .. name, 2) end })
end
setmetatable(Enum, { __index = function(_, k) error("unknown Enum." .. tostring(k), 2) end })
-- Typing keys have the value of their character on a US keyboard, all others are out of that range
do
    local US = { Slash = "/", Space = " ", Zero = "0", One = "1", Two = "2", Three = "3" }
    for name, kc in pairs(Enum.KeyCode) do kc.Value = US[name] and US[name]:byte() or (#name == 1 and name:lower():byte()) or 256 + kc.Value end
end

typeof = function(v)
    if rawtype(v) == "table" then local mt = getmetatable(v); if mt and mt.__t then return mt.__t end end
    return rawtype(v)
end

---------------------------------------------------------------- scheduler
now = 1000
local timers, deferred = {}, {}
local function report(kind, e) table.insert(stats.errors, kind .. ": " .. tostring(e)); print("SIM-ERROR " .. kind .. ": " .. tostring(e)) end
local function resume(co, ...)
    local ok, e = coroutine.resume(co, ...)
    if not ok then report("thread", tostring(e) .. "\n" .. debug.traceback(co)) end
end
task = {
    spawn = function(f, ...) local co = rawtype(f) == "thread" and f or coroutine.create(f); resume(co, ...); return co end,
    defer = function(f, ...) local co = coroutine.create(f); table.insert(deferred, { co, table.pack(...) }); return co end,
    delay = function(t, f, ...) local co = coroutine.create(f); table.insert(timers, { at = now + (t or 0), co = co, args = table.pack(...), start = now }); return co end,
    wait = function(t) table.insert(timers, { at = now + (t or 0), co = coroutine.running(), start = now, isWait = true }); return coroutine.yield() end,
    cancel = function(co) for i = #timers, 1, -1 do if timers[i].co == co then table.remove(timers, i) end end; for i = #deferred, 1, -1 do if deferred[i][1] == co then table.remove(deferred, i) end end end,
}
function pendingTimers() return #timers end
function flush()
    for _ = 1, 10 do
        local d = deferred; deferred = {}
        for _, x in ipairs(d) do resume(x[1], table.unpack(x[2], 1, x[2].n)) end
        if #deferred == 0 then return end
    end
    if SIM.deferred then report("deferred", "signals keep re-triggering each other (more than 10 levels)"); deferred = {} end
end
tick = function() return now end
realclock = os.clock
os = setmetatable({ clock = function() return now end, time = function() return math.floor(now) end }, { __index = os })

---------------------------------------------------------------- signals
connCount = {}
local function newSignal(label)
    local s = { list = {}, waiters = {}, label = label }
    function s:Connect(f)
        assert(rawtype(f) == "function", "Connect expects a function")
        local c = setmetatable({ Connected = true }, { __t = "RBXScriptConnection" })
        function c:Disconnect() if c.Connected then c.Connected = false; connCount[label] -= 1; local i = table.find(s.list, c); if i then table.remove(s.list, i) end end end
        c.f = f
        table.insert(s.list, c); connCount[label] = (connCount[label] or 0) + 1
        return c
    end
    function s:Once(f) local c; c = s:Connect(function(...) c:Disconnect(); f(...) end); return c end
    function s:Wait() table.insert(s.waiters, coroutine.running()); return coroutine.yield() end
    function s:Fire(...)
        if SIM.deferred then
            local args, always = table.pack(...), label:find("Destroying", 1, true) ~= nil
            for _, c in ipairs(s.list) do
                table.insert(deferred, { coroutine.create(function() if c.Connected or always then c.f(table.unpack(args, 1, args.n)) end end), table.pack() })
            end
            local w = s.waiters; s.waiters = {}
            for _, co in ipairs(w) do table.insert(deferred, { co, args }) end
            return
        end
        -- Newest connection first, like immediate-mode Roblox signals
        local l = table.clone(s.list)
        for i = #l, 1, -1 do
            local c = l[i]
            if c.Connected then
                local args = table.pack(...)
                local co = coroutine.create(function() c.f(table.unpack(args, 1, args.n)) end)
                resume(co)
            end
        end
        local w = s.waiters; s.waiters = {}
        for _, co in ipairs(w) do resume(co, ...) end
    end
    function s:DisconnectAll() for _, c in ipairs(table.clone(s.list)) do c:Disconnect() end end
    return setmetatable(s, { __t = "RBXScriptSignal" })
end

---------------------------------------------------------------- instances
local GUI = {
    Active = false, AnchorPoint = Vector2.zero, AutomaticSize = Enum.AutomaticSize.None, BackgroundColor3 = Color3.fromRGB(163, 162, 165), BackgroundTransparency = 0,
    BorderSizePixel = 1, BorderColor3 = Color3.fromRGB(27, 42, 53), ClipsDescendants = false, LayoutOrder = 0, Position = UDim2.new(), Rotation = 0, Size = UDim2.new(),
    Visible = true, ZIndex = 1, Selectable = false, Interactable = true,
}
local TEXT = {
    Font = Enum.Font.Legacy, Text = "Label", TextColor3 = Color3.fromRGB(27, 42, 53), TextSize = 8, TextTransparency = 0, TextTruncate = Enum.TextTruncate.None, TextWrapped = false,
    TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextScaled = false, RichText = false, LineHeight = 1, TextStrokeTransparency = 1,
}
local function merge(...) local o = {}; for _, t in ipairs({ ... }) do for k, v in pairs(t) do o[k] = v end end; return o end
local CLASS = {
    Frame = merge(GUI), CanvasGroup = merge(GUI, { GroupTransparency = 0, GroupColor3 = Color3.new(1, 1, 1) }),
    TextLabel = merge(GUI, TEXT), TextButton = merge(GUI, TEXT, { AutoButtonColor = true, Modal = false, Active = true, Text = "Button", Selectable = true }),
    TextBox = merge(GUI, TEXT, { ClearTextOnFocus = true, PlaceholderText = "", PlaceholderColor3 = Color3.fromRGB(178, 178, 178), MultiLine = false, TextEditable = true, Active = true, Text = "TextBox", CursorPosition = 1 }),
    ScrollingFrame = merge(GUI, { Active = true, CanvasSize = UDim2.new(0, 0, 2, 0), CanvasPosition = Vector2.zero, AutomaticCanvasSize = Enum.AutomaticSize.None, ScrollBarThickness = 12, ScrollBarImageColor3 = Color3.new(), ScrollBarImageTransparency = 0, ScrollingEnabled = true, ScrollingDirection = Enum.ScrollingDirection.XY, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable, VerticalScrollBarInset = Enum.ScrollBarInset.None, ClipsDescendants = true }),
    ImageLabel = merge(GUI, { Image = "", ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0 }),
    UICorner = { CornerRadius = UDim.new(0, 8) }, UIScale = { Scale = 1 },
    UIStroke = { Color = Color3.new(), Thickness = 1, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round, Enabled = true },
    UIPadding = { PaddingTop = UDim.new(), PaddingBottom = UDim.new(), PaddingLeft = UDim.new(), PaddingRight = UDim.new() },
    UIListLayout = { Padding = UDim.new(), FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Top, SortOrder = Enum.SortOrder.LayoutOrder },
    UIGradient = { Color = ColorSequence.new(Color3.new(1, 1, 1)), Transparency = NumberSequence.new(0), Rotation = 0, Offset = Vector2.zero, Enabled = true },
    UISizeConstraint = { MinSize = Vector2.zero, MaxSize = Vector2.new(math.huge, math.huge) },
    ScreenGui = { ResetOnSpawn = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = true, IgnoreGuiInset = false, DisplayOrder = 0 },
    NumberValue = { Value = 0 },
    Player = { DisplayName = "", UserId = 1 }, PlayerGui = {}, Folder = {}, Camera = { ViewportSize = Vector2.new(1280, 720) }, Workspace = { CurrentCamera = nil, DistributedGameTime = 754 }, DataModel = { PlaceId = 1, JobId = "" },
}
local READONLY = { AbsoluteSize = 1, AbsolutePosition = 1, AbsoluteContentSize = 1, AbsoluteCanvasSize = 1, AbsoluteWindowSize = 1, TextFits = 1, TextBounds = 1, ClassName = 1 }
local GUI_EVENTS = "MouseEnter MouseLeave MouseMoved InputBegan InputEnded InputChanged MouseWheelForward MouseWheelBackward"
local EVENTS = {}
for _, c in ipairs({ "Frame", "CanvasGroup", "TextLabel", "TextButton", "TextBox", "ScrollingFrame", "ImageLabel" }) do EVENTS[c] = GUI_EVENTS end
EVENTS.TextButton ..= " Activated MouseButton1Click MouseButton1Down MouseButton1Up MouseButton2Click"
EVENTS.TextBox ..= " Focused FocusLost ReturnPressedFromOnScreenKeyboard"
for c, l in pairs(EVENTS) do local s = {}; for w in string.gmatch(l, "%S+") do s[w] = true end; EVENTS[c] = s end
local GLOBAL_EVENTS = { Destroying = true, Changed = true, ChildAdded = true, ChildRemoved = true, AncestryChanged = true }
local SERVICE_EVENTS = {
    UserInputService = "InputBegan InputEnded InputChanged TouchStarted TouchMoved TouchEnded WindowFocusReleased WindowFocused TextBoxFocused TextBoxFocusReleased",
    RunService = "RenderStepped Heartbeat Stepped", Players = "PlayerAdded PlayerRemoving", DataModel = "Loaded", Player = "Idled CharacterAdded CharacterRemoving", Humanoid = "Died",
}
for c, l in pairs(SERVICE_EVENTS) do local s = {}; for w in string.gmatch(l, "%S+") do s[w] = true end; EVENTS[c] = s end

dirty = true
local M, IM = {}, { __t = "Instance" }
local ensureLayout
local function isGui(o) return GUI_EVENTS and EVENTS[o._c] ~= nil and CLASS[o._c] ~= nil and CLASS[o._c].BackgroundColor3 ~= nil end
IM.__index = function(s, k)
    if M[k] then return M[k] end
    local c = rawget(s, "_c")
    if k == "ClassName" then return c end
    local p = rawget(s, "_p")
    if k == "Parent" then return rawget(s, "_parent") end
    if k == "Name" then return p.Name end
    if p[k] ~= nil then return p[k] end
    local def = CLASS[c]
    if def and def[k] ~= nil then return def[k] end
    if READONLY[k] then ensureLayout(); local v = rawget(s, "_abs")[k]
        if v == nil then
            if k == "AbsoluteSize" or k == "AbsolutePosition" or k == "AbsoluteContentSize" or k == "AbsoluteCanvasSize" or k == "AbsoluteWindowSize" or k == "TextBounds" then return Vector2.zero end
            if k == "TextFits" then return true end
        end
        return v
    end
    if (EVENTS[c] and EVENTS[c][k]) or GLOBAL_EVENTS[k] then
        local e = rawget(s, "_e"); if not e[k] then e[k] = newSignal(c .. "." .. k) end; return e[k]
    end
    if c == "Workspace" and k == "CurrentCamera" then return p.CurrentCamera end
    error(tostring(k) .. " is not a valid member of " .. c .. " \"" .. tostring(p.Name) .. "\"", 2)
end
local function detach(s)
    local par = rawget(s, "_parent")
    if par then local kids = rawget(par, "_k"); local i = table.find(kids, s); if i then table.remove(kids, i) end end
end
IM.__newindex = function(s, k, v)
    local c, p = rawget(s, "_c"), rawget(s, "_p")
    stats.sets += 1
    if k == "Parent" then
        if rawget(s, "_dead") and v ~= nil then error("The Parent property of " .. tostring(p.Name) .. " is locked", 2) end
        if rawget(s, "_parent") == v then return end
        detach(s); rawset(s, "_parent", v); if v then table.insert(rawget(v, "_k"), s) end
        dirty = true; return
    end
    if READONLY[k] then error("Unable to assign property " .. k .. ". Property is read only", 2) end
    if k == "Name" then assert(rawtype(v) == "string", "Name expects string"); p.Name = v; return end
    local def = CLASS[c]
    if not def or (def[k] == nil and not (c == "Workspace" and k == "CurrentCamera")) then error(tostring(k) .. " is not a valid member of " .. c, 2) end
    if def[k] ~= nil then
        local want, got = typeof(def[k]), typeof(v)
        if want ~= got and not (want == "string" and got == "number") then error("invalid value for " .. c .. "." .. k .. " (" .. want .. " expected, got " .. got .. ")", 2) end
        if want == "EnumItem" and def[k].EnumType ~= v.EnumType then error("wrong enum for " .. c .. "." .. k .. ": " .. tostring(v), 2) end
        if want == "string" then v = tostring(v) end
        if k == "ZIndex" or k == "LayoutOrder" then assert(v == math.floor(v), k .. " must be an integer") end
        if want == "number" and v ~= v then error(c .. "." .. k .. " set to NaN", 2) end
    end
    local old = p[k]; if old == nil and def[k] ~= nil then old = def[k] end
    if old == v then return end
    if k == "CanvasPosition" then
        ensureLayout()
        local a = rawget(s, "_abs"); local maxY = math.max(0, (a.AbsoluteCanvasSize and a.AbsoluteCanvasSize.Y or 0) - (a.AbsoluteSize and a.AbsoluteSize.Y or 0))
        v = Vector2.new(0, math.clamp(v.Y, 0, maxY / (SIM.canvasUnits and a.scale or 1))); if old == v then return end
    end
    p[k] = v; dirty = true
    local ps = rawget(s, "_ps"); if ps and ps[k] then ps[k]:Fire() end
end
local function inst(c)
    if not CLASS[c] then CLASS[c] = {} end
    return setmetatable({ _c = c, _p = { Name = c }, _k = {}, _e = {}, _abs = {} }, IM)
end
Instance = { new = function(c, parent)
    if not CLASS[c] or c == "Player" then error("Unable to create an Instance of type " .. tostring(c), 2) end
    stats.new += 1; stats.byClass[c] = (stats.byClass[c] or 0) + 1
    local i = inst(c); if parent then i.Parent = parent end; return i
end }

local ISA = { GuiObject = { Frame = 1, CanvasGroup = 1, TextLabel = 1, TextButton = 1, TextBox = 1, ScrollingFrame = 1 }, GuiButton = { TextButton = 1 }, UIComponent = {} }
function M:IsA(c) return self.ClassName == c or c == "Instance" or (ISA[c] ~= nil and ISA[c][self.ClassName] ~= nil) end
function M:GetChildren() return table.clone(rawget(self, "_k")) end
function M:GetDescendants() local o = {}; local function w(i) for _, k in ipairs(rawget(i, "_k")) do table.insert(o, k); w(k) end end; w(self); return o end
function M:FindFirstChild(n) for _, k in ipairs(rawget(self, "_k")) do if k.Name == n then return k end end return nil end
function M:FindFirstChildOfClass(n) for _, k in ipairs(rawget(self, "_k")) do if k.ClassName == n then return k end end return nil end
function M:FindFirstChildWhichIsA(n) for _, k in ipairs(rawget(self, "_k")) do if k:IsA(n) then return k end end return nil end
function M:FindFirstAncestorOfClass(n) local a = self.Parent; while a do if a.ClassName == n then return a end; a = a.Parent end return nil end
function M:WaitForChild(n) return self:FindFirstChild(n) end
function M:IsDescendantOf(o) local a = self.Parent; while a do if a == o then return true end; a = a.Parent end return false end
function M:Destroy()
    if rawget(self, "_dead") then return end
    if rawget(self, "_e").Destroying then rawget(self, "_e").Destroying:Fire() end
    for _, k in ipairs(table.clone(rawget(self, "_k"))) do k:Destroy() end
    for _, e in pairs(rawget(self, "_e")) do e:DisconnectAll() end
    if rawget(self, "_ps") then for _, e in pairs(rawget(self, "_ps")) do e:DisconnectAll() end end
    self.Parent = nil; rawset(self, "_dead", true)
end
function M:ClearAllChildren() for _, k in ipairs(self:GetChildren()) do k:Destroy() end end
function M:GetPropertyChangedSignal(k)
    local ps = rawget(self, "_ps"); if not ps then ps = {}; rawset(self, "_ps", ps) end
    if not ps[k] then ps[k] = newSignal(self.ClassName .. ":" .. k) end
    return ps[k]
end
function M:SetAttribute(k, v) local a = rawget(self, "_a"); if not a then a = {}; rawset(self, "_a", a) end; a[k] = v end
function M:GetAttribute(k) local a = rawget(self, "_a"); return a and a[k] or nil end

---------------------------------------------------------------- text
-- Widths are remembered: a hub shows the same texts frame after frame, and measuring them again took half of the test time
local units, wrapped = {}, {} -- font name -> text -> width in font units; font name -> text -> size and room -> lines
local function known(all, font)
    local mine = all[font.Name]
    if not mine then mine = {}; all[font.Name] = mine end
    return mine
end
local function textW(s, font, size)
    local f, mine = WIDTHS[font.Name] or WIDTHS.BuilderSans, known(units, font)
    local w = mine[s]
    if not w then
        w = 0
        for _, c in utf8.codes(s) do w += f[c] or 550 end
        mine[s] = w
    end
    return w / f.line * size
end
local function wrapLines(s, font, size, maxW)
    local mine, key = known(wrapped, font), size * 1e5 + maxW
    local seen = mine[s]
    if not seen then seen = {}; mine[s] = seen end
    if seen[key] then return seen[key] end
    local n = 0
    for _, para in ipairs(string.split(s, "\n")) do
        local cur = ""
        n += 1
        for _, word in ipairs(string.split(para, " ")) do
            local try = cur == "" and word or (cur .. " " .. word)
            if cur ~= "" and textW(try, font, size) > maxW + 0.01 then n += 1; cur = word else cur = try end
        end
    end
    seen[key] = n
    return n
end
measureText = textW

---------------------------------------------------------------- layout
local function first(g, class) for _, k in ipairs(rawget(g, "_k")) do if rawget(k, "_c") == class then return k end end return nil end
local function kidsOf(g)
    local o = {}
    for i, k in ipairs(rawget(g, "_k")) do if isGui(k) and k.Visible then table.insert(o, { k, i }) end end
    return o
end
local function padOf(g, s) local p = first(g, "UIPadding"); if not p then return 0, 0, 0, 0 end
    return p.PaddingLeft.Offset * s, p.PaddingTop.Offset * s, p.PaddingRight.Offset * s, p.PaddingBottom.Offset * s end
local function isText(g) return rawget(g, "_c") == "TextLabel" or rawget(g, "_c") == "TextButton" or rawget(g, "_c") == "TextBox" end
local sizeOf
local function contentOf(g, iw, ih, s, axis)
    local kids = kidsOf(g); local l = first(g, "UIListLayout"); local tot, mx, n = 0, 0, 0
    for _, e in ipairs(kids) do
        local k = e[1]; local w, h = sizeOf(k, iw, ih, s)
        local v = axis == "Y" and h or w
        if l then tot += v; mx = math.max(mx, v); n += 1
        else
            local pos = axis == "Y" and k.Position.Y or k.Position.X; local an = axis == "Y" and k.AnchorPoint.Y or k.AnchorPoint.X
            mx = math.max(mx, pos.Offset * s - an * v + v)
        end
    end
    if l and ((l.FillDirection == Enum.FillDirection.Vertical) == (axis == "Y")) then return tot + math.max(0, n - 1) * l.Padding.Offset * s end
    return mx
end
sizeOf = function(g, cw, ch, s)
    local us = first(g, "UIScale"); local u = us and us.Scale or 1; local s2 = s * u
    local w = (cw * g.Size.X.Scale + g.Size.X.Offset * s) * u
    local h = (ch * g.Size.Y.Scale + g.Size.Y.Offset * s) * u
    local con = first(g, "UISizeConstraint")
    local function clampIt() if con then w = math.clamp(w, con.MinSize.X * s2, math.max(con.MinSize.X * s2, con.MaxSize.X * s2)); h = math.clamp(h, con.MinSize.Y * s2, math.max(con.MinSize.Y * s2, con.MaxSize.Y * s2)) end end
    clampIt()
    local a = g.AutomaticSize.Name
    if a ~= "None" then
        local pl, pt, pr, pb = padOf(g, s2)
        if a == "X" or a == "XY" then
            local need = 0
            if isText(g) then need = math.ceil(textW(g.Text, g.Font, g.TextSize * s2)) end
            need = math.max(need, contentOf(g, 0, h - pt - pb, s2, "X"))
            w = math.max(w, need + pl + pr); clampIt()
        end
        if a == "Y" or a == "XY" then
            local iw, need = w - pl - pr, 0
            if isText(g) and g.Text ~= "" then need = (g.TextWrapped and wrapLines(g.Text, g.Font, g.TextSize * s2, iw) or 1) * g.TextSize * s2 end
            need = math.max(need, contentOf(g, iw, 0, s2, "Y"))
            h = math.max(h, need + pt + pb); clampIt()
        end
    end
    return w, h, s2
end
local function place(g, x, y, w, h, s)
    local a = rawget(g, "_abs")
    a.AbsolutePosition, a.AbsoluteSize, a.scale = Vector2.new(x, y), Vector2.new(w, h), s
    local pl, pt, pr, pb = padOf(g, s)
    local ix, iy, iw, ih = x + pl, y + pt, w - pl - pr, h - pt - pb
    a.inner = { ix, iy, iw, ih }
    if isText(g) then
        local tw = textW(g.Text, g.Font, g.TextSize * s); local lines = g.TextWrapped and wrapLines(g.Text, g.Font, g.TextSize * s, iw) or 1
        a.TextFits = (g.TextWrapped or tw <= iw + 0.5) and lines * g.TextSize * s <= ih + 0.5
        a.TextBounds = Vector2.new(math.min(tw, g.TextWrapped and iw or tw), lines * g.TextSize * s)
    end
    if g.ClassName == "ScrollingFrame" then
        local ch = g.CanvasSize.Y.Scale * h + g.CanvasSize.Y.Offset * s
        if g.AutomaticCanvasSize == Enum.AutomaticSize.Y then ch = math.max(ch, contentOf(g, iw, 0, s, "Y") + pt + pb) end
        a.AbsoluteCanvasSize = Vector2.new(w, math.max(ch, h)); a.AbsoluteWindowSize = Vector2.new(w, h)
        iy -= math.clamp(g.CanvasPosition.Y * (SIM.canvasUnits and s or 1), 0, math.max(0, ch - h))
    end
    local kids = kidsOf(g); local l = first(g, "UIListLayout")
    if l then
        table.sort(kids, function(p, q) if p[1].LayoutOrder ~= q[1].LayoutOrder then return p[1].LayoutOrder < q[1].LayoutOrder end; return p[2] < q[2] end)
        local vert, gap, tot = l.FillDirection == Enum.FillDirection.Vertical, l.Padding.Offset * s, 0
        local sz, mx = {}, 0
        for i, e in ipairs(kids) do local kw, kh, ks = sizeOf(e[1], iw, ih, s); sz[i] = { kw, kh, ks }; tot += (vert and kh or kw) + (i > 1 and gap or 0); mx = math.max(mx, vert and kw or kh) end
        rawget(l, "_abs").AbsoluteContentSize = vert and Vector2.new(mx, tot) or Vector2.new(tot, mx)
        local ha, va = l.HorizontalAlignment.Name, l.VerticalAlignment.Name
        local cx = vert and 0 or (ha == "Center" and (iw - tot) / 2 or ha == "Right" and iw - tot or 0)
        local cy = vert and (va == "Center" and (ih - tot) / 2 or va == "Bottom" and ih - tot or 0) or 0
        if g.ClassName == "ScrollingFrame" and vert then cy = 0 end
        for i, e in ipairs(kids) do
            local kw, kh, ks = sz[i][1], sz[i][2], sz[i][3]
            local kx, ky
            if vert then kx = ha == "Center" and (iw - kw) / 2 or ha == "Right" and iw - kw or 0; ky = cy; cy += kh + gap
            else ky = va == "Center" and (ih - kh) / 2 or va == "Bottom" and ih - kh or 0; kx = cx; cx += kw + gap end
            place(e[1], ix + kx, iy + ky, kw, kh, ks)
        end
    else
        local bw, bh = iw, ih -- measured in the live engine: with an automatic canvas and no layout, padding isn't taken off the children's size
        if g.ClassName == "ScrollingFrame" and g.AutomaticCanvasSize ~= Enum.AutomaticSize.None then bw, bh = w, h end
        for _, e in ipairs(kids) do
            local k = e[1]; local kw, kh, ks = sizeOf(k, bw, bh, s)
            place(k, ix + iw * k.Position.X.Scale + k.Position.X.Offset * s - k.AnchorPoint.X * kw, iy + ih * k.Position.Y.Scale + k.Position.Y.Offset * s - k.AnchorPoint.Y * kh, kw, kh, ks)
        end
    end
end
SCREEN = Vector2.new(1280, 720)
local inLayout, tracked = false, {}
ensureLayout = function()
    if not dirty or inLayout then return end
    inLayout = true; dirty = false
    for _, root in ipairs({ game:GetService("CoreGui"), game:GetService("Players").LocalPlayer:FindFirstChildOfClass("PlayerGui") }) do
        for _, sg in ipairs(root:GetChildren()) do
            if sg.ClassName == "ScreenGui" then
                local a = rawget(sg, "_abs"); a.AbsoluteSize, a.AbsolutePosition = SCREEN, Vector2.zero
                for _, e in ipairs(kidsOf(sg)) do
                    local k = e[1]; local w, h, s = sizeOf(k, SCREEN.X, SCREEN.Y, 1)
                    place(k, SCREEN.X * k.Position.X.Scale + k.Position.X.Offset - k.AnchorPoint.X * w, SCREEN.Y * k.Position.Y.Scale + k.Position.Y.Offset - k.AnchorPoint.Y * h, w, h, s)
                end
            end
        end
    end
    inLayout = false
end
local function fireAbs()
    ensureLayout()
    for _, svc in ipairs({ "CoreGui" }) do
        for _, d in ipairs(game:GetService(svc):GetDescendants()) do
            local ps = rawget(d, "_ps")
            if ps then for _, k in ipairs({ "AbsoluteSize", "AbsolutePosition", "AbsoluteContentSize", "AbsoluteCanvasSize" }) do
                if ps[k] then local a = rawget(d, "_abs"); local v = a[k]; local last = rawget(d, "_last" .. k); if v and v ~= last then rawset(d, "_last" .. k, v); ps[k]:Fire() end end
            end end
        end
    end
end

---------------------------------------------------------------- services
local running = {}
local services = {}
game = inst("DataModel")
function M:GetService(n) if not services[n] then services[n] = inst(n); services[n].Name = n end; return services[n] end
function M:IsLoaded() return true end
function M:GetNetworkPing() return 0.048 end
function M:GetProductInfo() return { Name = "Super Power Training Simulator" } end
-- TweenService
function M:Create(o, info, props)
    stats.tweens += 1
    for k, v in pairs(props) do
        local def = CLASS[o.ClassName]; if not def or def[k] == nil then error("TweenService:Create no property named '" .. tostring(k) .. "' for object '" .. o.Name .. "'", 2) end
        if typeof(def[k]) ~= typeof(v) then error("TweenService:Create property named '" .. k .. "' cannot be tweened due to type mismatch (" .. typeof(def[k]) .. " vs " .. typeof(v) .. ")", 2) end
    end
    local t = { Completed = newSignal("Tween.Completed"), o = o, props = props, info = info, PlaybackState = Enum.PlaybackState.Begin }
    local function stop(state) local i = table.find(running, t); if i then table.remove(running, i); t.PlaybackState = state; t.Completed:Fire(state) end end
    function t:Play()
        for i = #running, 1, -1 do local r = running[i]; if r.o == o and r ~= t then for k in pairs(props) do if r.props[k] ~= nil then r.stop(Enum.PlaybackState.Cancelled); break end end end end
        t.from = {}; for k in pairs(props) do t.from[k] = o[k] end
        t.t0 = now + info.Delay; t.PlaybackState = Enum.PlaybackState.Playing; table.insert(running, t)
    end
    function t:Cancel() stop(Enum.PlaybackState.Cancelled) end
    t.stop = stop
    return t
end
function M:GetValue(a) return 1 - (1 - a) ^ 5 end
local function stepTweens()
    for _, t in ipairs(table.clone(running)) do
        if table.find(running, t) then
            local a = math.clamp((now - t.t0) / math.max(1e-6, t.info.Time), 0, 1)
            local e = (t.info.Style and t.info.Style.Name == "Linear") and a or 1 - (1 - a) ^ 5
            for k, v in pairs(t.props) do t.o[k] = a >= 1 and v or lerpAny(t.from[k], v, e) end
            if a >= 1 then t.stop(Enum.PlaybackState.Completed) end
        end
    end
end
function runningTweens() return #running end
-- Players
local pls = game:GetService("Players")
local function mkPlayer(n) local p = inst("Player"); p.Name = n; p.DisplayName = n; return p end
local plist = {}
local lp = mkPlayer("LocalUser"); rawget(pls, "_p").LocalPlayer = lp; plist[1] = lp
local pg = inst("PlayerGui"); pg.Parent = lp
function M:GetPlayers() return table.clone(plist) end
function addPlayer(n) local p = mkPlayer(n); table.insert(plist, p); pls.PlayerAdded:Fire(p); return p end
function removePlayer(p) pls.PlayerRemoving:Fire(p); table.remove(plist, table.find(plist, p)) end
workspace = inst("Workspace"); rawget(workspace, "_p").CurrentCamera = inst("Camera")
-- Input
local UIS = game:GetService("UserInputService")
rawget(UIS, "_p").TouchEnabled = false; rawget(UIS, "_p").MouseEnabled = true
function setTouchOnly(v) rawget(UIS, "_p").TouchEnabled = v; rawget(UIS, "_p").MouseEnabled = not v end
local mouse, buttons, keys, focused = Vector2.new(0, 0), {}, {}, nil
function M:GetMouseLocation() return Vector2.new(mouse.X, mouse.Y + SIM.inset) end
function M:IsMouseButtonPressed(b) return buttons[b.Name] == true end
function M:IsKeyDown(k) return keys[k.Name] == true end
SIM.layout = SIM.layout or {} -- characters that differ from a US keyboard, by key name
function M:GetStringForKeyCode(kc) return SIM.layout[kc.Name] or (kc.Value > 31 and kc.Value < 127 and string.char(kc.Value):upper()) or "" end
function M:GetGuiInset() return Vector2.new(0, SIM.inset), Vector2.zero end
function M:GetFocusedTextBox() return focused end
function M:CaptureFocus()
    if focused == self then return end
    if focused then focused:ReleaseFocus() end
    focused = self; if self.ClearTextOnFocus then self.Text = "" end; self.Focused:Fire()
end
function M:ReleaseFocus(enter, cause) if focused == self then focused = nil; self.FocusLost:Fire(enter == true, cause) end end
function M:IsFocused() return focused == self end
-- JSON
local function enc(v)
    local t = typeof(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then local o = {}; for _, x in ipairs(v) do table.insert(o, enc(x)) end; return "[" .. table.concat(o, ",") .. "]" end
        local ks = {}; for k in pairs(v) do table.insert(ks, tostring(k)) end; table.sort(ks)
        local o = {}; for _, k in ipairs(ks) do table.insert(o, enc(k) .. ":" .. enc(v[k])) end; return "{" .. table.concat(o, ",") .. "}"
    elseif t == "string" then return '"' .. v:gsub('[\\"]', "\\%0"):gsub("\n", "\\n") .. '"'
    elseif t == "number" then if v ~= v or math.abs(v) == math.huge then error("Can't convert to JSON") end; return (string.format("%.17g", v))
    elseif t == "boolean" then return tostring(v) end
    error("Can't convert to JSON: " .. t)
end
local function dec(s)
    local i = 1
    local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
    local val
    local function str() local o = ""; i += 1; while true do local c = s:sub(i, i); if c == "" then error("Can't parse JSON") elseif c == '"' then i += 1; return o elseif c == "\\" then local n = s:sub(i + 1, i + 1); o ..= n == "n" and "\n" or n; i += 2 else o ..= c; i += 1 end end end
    val = function()
        ws(); local c = s:sub(i, i)
        if c == "{" then local o = {}; i += 1; ws(); if s:sub(i, i) == "}" then i += 1; return o end
            while true do ws(); if s:sub(i, i) ~= '"' then error("Can't parse JSON") end; local k = str(); ws(); if s:sub(i, i) ~= ":" then error("Can't parse JSON") end; i += 1; o[k] = val(); ws(); local d = s:sub(i, i); i += 1; if d == "}" then return o elseif d ~= "," then error("Can't parse JSON") end end
        elseif c == "[" then local o = {}; i += 1; ws(); if s:sub(i, i) == "]" then i += 1; return o end
            while true do table.insert(o, val()); ws(); local d = s:sub(i, i); i += 1; if d == "]" then return o elseif d ~= "," then error("Can't parse JSON") end end
        elseif c == '"' then return str()
        elseif s:sub(i, i + 3) == "true" then i += 4; return true elseif s:sub(i, i + 4) == "false" then i += 5; return false elseif s:sub(i, i + 3) == "null" then i += 4; return nil end
        local n = s:match("^-?[%d%.eE%+%-]+", i); if not n or not tonumber(n) then error("Can't parse JSON") end; i += #n; return tonumber(n)
    end
    local r = val(); ws(); if i <= #s then error("Can't parse JSON") end; return r
end
function M:JSONEncode(v) return enc(v) end
function M:JSONDecode(s) return dec(s) end

---------------------------------------------------------------- executor env
fs, fsWrites, clipboard = {}, 0, nil
genv = {}
getgenv = function() return genv end
genv.writefile = function(p, d) fs[p] = d; fsWrites += 1 end
genv.readfile = function(p) if not fs[p] then error("no file") end; return fs[p] end
genv.isfile = function(p) return rawtype(fs[p]) == "string" end
genv.delfile = function(p) fs[p] = nil end
genv.isfolder = function(p) return fs[p] == true end
genv.makefolder = function(p) fs[p] = true end
genv.listfiles = function(p) local o = {}; for k, v in pairs(fs) do if v ~= true and k:sub(1, #p + 1) == p .. "/" then table.insert(o, k) end end; table.sort(o); return o end
genv.setclipboard = function(s) clipboard = s end
warn = function(...) local t = {}; for _, v in ipairs({ ... }) do table.insert(t, tostring(v)) end; table.insert(stats.warnings, table.concat(t, " ")) end

---------------------------------------------------------------- frame loop + input driving
function step(dt)
    now += dt or 1 / 60
    local due = {}
    for i = #timers, 1, -1 do if timers[i].at <= now then table.insert(due, 1, table.remove(timers, i)) end end
    table.sort(due, function(a, b) return a.at < b.at end)
    for _, t in ipairs(due) do if t.isWait then resume(t.co, now - t.start) else resume(t.co, table.unpack(t.args, 1, t.args.n)) end end
    stepTweens()
    game:GetService("RunService").RenderStepped:Fire(dt or 1 / 60)
    game:GetService("RunService").Heartbeat:Fire(dt or 1 / 60)
    flush()
    fireAbs()
    if SIM.deferred then flush() end
end
function run(sec) local n = math.ceil(sec * 60); for _ = 1, n do step() end end

local function visibleChain(o) while o and o.ClassName ~= "ScreenGui" do if not o.Visible then return false end; o = o.Parent end; return o ~= nil end
local function stack(x, y) -- objects under a point, topmost first, honoring clipping
    ensureLayout()
    local out = {}
    local function walk(g, cx0, cy0, cx1, cy1)
        local kids = {}
        for i, k in ipairs(rawget(g, "_k")) do if isGui(k) and k.Visible then table.insert(kids, { k, i }) end end
        table.sort(kids, function(p, q) if p[1].ZIndex ~= q[1].ZIndex then return p[1].ZIndex < q[1].ZIndex end; return p[2] < q[2] end)
        for _, e in ipairs(kids) do
            local k = e[1]; local p, s = rawget(k, "_abs").AbsolutePosition, rawget(k, "_abs").AbsoluteSize
            if p then
                if x >= math.max(p.X, cx0) and x < math.min(p.X + s.X, cx1) and y >= math.max(p.Y, cy0) and y < math.min(p.Y + s.Y, cy1) then table.insert(out, 1, k) end
                if k.ClipsDescendants then walk(k, math.max(cx0, p.X), math.max(cy0, p.Y), math.min(cx1, p.X + s.X), math.min(cy1, p.Y + s.Y)) else walk(k, cx0, cy0, cx1, cy1) end
            end
        end
    end
    for _, sg in ipairs(game:GetService("CoreGui"):GetChildren()) do walk(sg, -1e9, -1e9, 1e9, 1e9) end
    return out
end
function topAt(x, y) return stack(x, y)[1] end
local hovered = {}
local function mkInput(t, pos, key) return { UserInputType = Enum.UserInputType[t], Position = Vector3.new(pos.X, pos.Y, 0), KeyCode = key or Enum.KeyCode.Unknown, UserInputState = Enum.UserInputState.Begin } end
function mouseMove(x, y)
    mouse = Vector2.new(x, y)
    local st, set = stack(x, y), {}
    -- MouseEnter/Leave go to every object under the pointer down to the first Active one
    for _, o in ipairs(st) do set[o] = true; if o.Active then break end end
    for o in pairs(hovered) do if not set[o] then hovered[o] = nil; if not rawget(o, "_dead") then o.MouseLeave:Fire(x, y) end end end
    for o in pairs(set) do if not hovered[o] then hovered[o] = true; o.MouseEnter:Fire(x, y) end end
    UIS.InputChanged:Fire(mkInput("MouseMovement", mouse), false)
    flush()
end
local pressed = nil
function mouseDown(btn)
    btn = btn or "MouseButton1"; buttons[btn] = true
    local st = stack(mouse.X, mouse.Y); local inp = mkInput(btn, mouse); local sunk = false
    if focused and st[1] ~= focused then focused:ReleaseFocus(false, inp) end
    pressed = nil
    for _, o in ipairs(st) do
        o.InputBegan:Fire(inp)
        if o.Active then sunk = true; pressed = o; if o.ClassName == "TextButton" and btn == "MouseButton1" then o.MouseButton1Down:Fire(mouse.X, mouse.Y) end; if o.ClassName == "TextBox" and btn == "MouseButton1" then o:CaptureFocus() end; break end
    end
    UIS.InputBegan:Fire(inp, sunk)
    flush()
    return sunk
end
function mouseUp(btn)
    btn = btn or "MouseButton1"; buttons[btn] = nil
    local inp = mkInput(btn, mouse); inp.UserInputState = Enum.UserInputState.End
    local st = stack(mouse.X, mouse.Y); local over = false
    for _, o in ipairs(st) do if o == pressed then over = true end; o.InputEnded:Fire(inp); if o.Active then break end end
    if over and btn == "MouseButton1" and pressed.ClassName == "TextButton" and not rawget(pressed, "_dead") then pressed.MouseButton1Up:Fire(mouse.X, mouse.Y); pressed.Activated:Fire(inp, 1) end
    UIS.InputEnded:Fire(inp, false)
    flush()
end
function centerOf(o) local p, s = o.AbsolutePosition, o.AbsoluteSize; return p.X + s.X / 2, p.Y + s.Y / 2 end
function click(o, btn)
    local x, y = centerOf(o); mouseMove(x, y); step()
    local st = stack(x, y); local ok = false
    for _, k in ipairs(st) do if k == o then ok = true; break end; if k.Active then break end end
    if not ok then report("click", "target " .. o.ClassName .. " '" .. tostring(o.Name) .. "' is covered by " .. (st[1] and (st[1].ClassName .. " '" .. st[1].Name .. "'") or "nothing") .. " at " .. x .. "," .. y); print(debug.traceback()) end
    mouseDown(btn); step(); mouseUp(btn); step()
end
function key(k, gp)
    local kc = Enum.KeyCode[k]; keys[k] = true
    local inp = mkInput("Keyboard", mouse, kc)
    local processed = gp or focused ~= nil or (k == "Slash" and SIM.chat ~= nil)
    if k == "Slash" and SIM.chat and not focused then local box = SIM.chat; task.delay(0, function() box:CaptureFocus() end) end
    if focused and (k == "Return" or k == "Escape") then focused:ReleaseFocus(k == "Return", inp) end
    UIS.InputBegan:Fire(inp, processed); flush(); step() -- also with deferred signals, handlers run in the frame of the key press
    keys[k] = nil; inp.UserInputState = Enum.UserInputState.End; UIS.InputEnded:Fire(inp, processed); step()
end
function keyDown(k) local kc = Enum.KeyCode[k]; keys[k] = true; UIS.InputBegan:Fire(mkInput("Keyboard", mouse, kc), false); step() end
function altTab() keys = {}; UIS.WindowFocusReleased:Fire(); step() end
function typeText(s) assert(focused, "no focused TextBox"); for ch in s:gmatch(utf8.charpattern) do focused.Text ..= ch; step() end end
-- Touch: one InputObject lives for the whole gesture
function touchBegin(x, y)
    local inp = mkInput("Touch", Vector2.new(x, y)); inp.moves = 0
    local st = stack(x, y)
    for _, o in ipairs(st) do o.InputBegan:Fire(inp); if o.Active then break end end
    UIS.InputBegan:Fire(inp, true); flush(); return inp
end
function touchMove(inp, x, y) inp.Position = Vector3.new(x, y, 0); inp.UserInputState = Enum.UserInputState.Change; UIS.InputChanged:Fire(inp, true); flush() end
function touchEnd(inp) inp.UserInputState = Enum.UserInputState.End; UIS.InputEnded:Fire(inp, true); flush() end
function setViewport(w, h) SCREEN = Vector2.new(w, h); dirty = true; workspace.CurrentCamera.ViewportSize = Vector2.new(w, h + SIM.inset); step() end
function resetWorld()
    for _, c in ipairs(game:GetService("CoreGui"):GetChildren()) do c:Destroy() end
    flush()
    timers, deferred, running, hovered, focused, pressed, buttons, keys = {}, {}, {}, {}, nil, nil, {}, {}
    genv._CoolGUI_Teardown = nil; dirty = true
    stats.errors, stats.warnings = {}, {}
end
function wheel(obj, px) -- scroll the ScrollingFrame under obj by a number of pixels
    local o = obj; while o and o.ClassName ~= "ScrollingFrame" do o = o.Parent end
    o.CanvasPosition = o.CanvasPosition + Vector2.new(0, px / (SIM.canvasUnits and rawget(o, "_abs").scale or 1)); step()
end
function findText(txt, class, visibleOnly)
    for _, d in ipairs(game:GetService("CoreGui"):GetDescendants()) do
        if (d.ClassName == (class or "TextLabel")) and d.Text == txt and (visibleOnly == false or visibleChain(d)) then return d end
    end
    return nil
end
isShown = visibleChain

---------------------------------------------------------------- HTML snapshot
local function px(n) return (string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")) .. "px" end
local function rgba(c, a) return string.format("rgba(%d,%d,%d,%.3f)", math.floor(c.R * 255 + .5), math.floor(c.G * 255 + .5), math.floor(c.B * 255 + .5), math.clamp(a, 0, 1)) end
local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
local FAM = { BuilderSans = "BS", BuilderSansMedium = "BSM", BuilderSansBold = "BSB", Merriweather = "MW" }
function snapshot(name, x0, y0, w, h)
    ensureLayout()
    local out = {}
    local function draw(g, ox, oy)
        local a = rawget(g, "_abs"); local p, s = a.AbsolutePosition, a.AbsoluteSize
        if not p or s.X < 0 or s.Y < 0 then return end
        local st = { "left:" .. px(p.X - ox), "top:" .. px(p.Y - oy), "width:" .. px(s.X), "height:" .. px(s.Y) }
        local cr = first(g, "UICorner"); local r = 0
        if cr then r = math.min(cr.CornerRadius.Offset * a.scale + cr.CornerRadius.Scale * math.min(s.X, s.Y), math.min(s.X, s.Y) / 2); table.insert(st, "border-radius:" .. px(r)) end
        if g.Rotation ~= 0 then table.insert(st, "transform:rotate(" .. g.Rotation .. "deg)") end
        local gr = first(g, "UIGradient"); local ba = 1 - g.BackgroundTransparency
        if gr then
            local stops = {}
            local tk, ck = gr.Transparency.Keypoints, gr.Color.Keypoints
            local function at(ks, t, f) for i = 2, #ks do if t <= ks[i].Time then local u = (t - ks[i - 1].Time) / math.max(1e-6, ks[i].Time - ks[i - 1].Time); return f(ks[i - 1].Value, ks[i].Value, u) end end; return ks[#ks].Value end
            local times = {}; for _, k in ipairs(tk) do times[k.Time] = true end; for _, k in ipairs(ck) do times[k.Time] = true end
            local l = {}; for t in pairs(times) do table.insert(l, t) end; table.sort(l)
            for _, t in ipairs(l) do
                local tr = at(tk, t, function(m, n, u) return m + (n - m) * u end); local c = at(ck, t, function(m, n, u) return m:Lerp(n, u) end)
                table.insert(stops, rgba(Color3.new(c.R * g.BackgroundColor3.R, c.G * g.BackgroundColor3.G, c.B * g.BackgroundColor3.B), ba * (1 - tr)) .. " " .. t * 100 .. "%")
            end
            table.insert(st, "background:linear-gradient(" .. (90 + gr.Rotation) .. "deg," .. table.concat(stops, ",") .. ")")
        elseif ba > 0 then table.insert(st, "background:" .. rgba(g.BackgroundColor3, ba)) end
        for _, k in ipairs(rawget(g, "_k")) do
            if k.ClassName == "UIStroke" and k.Enabled and k.Transparency < 1 then table.insert(st, "box-shadow:0 0 0 " .. px(k.Thickness) .. " " .. rgba(k.Color, 1 - k.Transparency)) end
        end
        table.insert(out, "<div style=\"" .. table.concat(st, ";") .. "\">")
        if isText(g) then
            local txt, col, al = g.Text, g.TextColor3, 1 - g.TextTransparency
            if g.ClassName == "TextBox" and txt == "" then txt, col = g.PlaceholderText, g.PlaceholderColor3 end
            if txt ~= "" and al > 0 then
                local f = WIDTHS[g.Font.Name] or WIDTHS.BuilderSans; local size = g.TextSize * a.scale
                local ax, ay = g.TextXAlignment.Name, g.TextYAlignment.Name
                table.insert(out, string.format("<span style=\"left:%s;top:%s;width:%s;height:%s;font:%s %s;line-height:%s;color:%s;align-items:%s;justify-content:%s;text-align:%s\"><i style=\"%s\">%s</i></span>",
                    px(a.inner[1] - p.X), px(a.inner[2] - p.Y), px(a.inner[3]), px(a.inner[4]), px(size / (f.line / 1000)), FAM[g.Font.Name] or "BS", px(size), rgba(col, al),
                    ay == "Top" and "flex-start" or ay == "Bottom" and "flex-end" or "center", ax == "Left" and "flex-start" or ax == "Right" and "flex-end" or "center", ax:lower(),
                    g.TextWrapped and "white-space:pre-wrap" or (g.TextTruncate.Name == "AtEnd" and "white-space:pre;overflow:hidden;text-overflow:ellipsis;max-width:100%" or "white-space:pre"), esc(txt)))
            end
        end
        local kids = {}
        for i, k in ipairs(rawget(g, "_k")) do if isGui(k) and k.Visible then table.insert(kids, { k, i }) end end
        table.sort(kids, function(m, n) if m[1].ZIndex ~= n[1].ZIndex then return m[1].ZIndex < n[1].ZIndex end; return m[2] < n[2] end)
        if g.ClipsDescendants then table.insert(out, "<div style=\"left:0;top:0;width:100%;height:100%;overflow:hidden\">") end
        for _, e in ipairs(kids) do draw(e[1], p.X, p.Y) end
        if g.ClassName == "ScrollingFrame" and a.AbsoluteCanvasSize and a.AbsoluteCanvasSize.Y > s.Y + 0.5 then
            local bh = s.Y * s.Y / a.AbsoluteCanvasSize.Y; local by = g.CanvasPosition.Y / a.AbsoluteCanvasSize.Y * s.Y
            table.insert(out, string.format("<div style=\"right:0;top:%s;width:%s;height:%s;border-radius:9px;background:%s\"></div>", px(by), px(g.ScrollBarThickness), px(bh), rgba(g.ScrollBarImageColor3, 1 - g.ScrollBarImageTransparency)))
        end
        if g.ClipsDescendants then table.insert(out, "</div>") end
        table.insert(out, "</div>")
    end
    for _, sg in ipairs(game:GetService("CoreGui"):GetChildren()) do
        if sg.ClassName == "ScreenGui" then
            local kids = {}
            for i, k in ipairs(rawget(sg, "_k")) do if isGui(k) and k.Visible then table.insert(kids, { k, i }) end end
            table.sort(kids, function(m, n) if m[1].ZIndex ~= n[1].ZIndex then return m[1].ZIndex < n[1].ZIndex end; return m[2] < n[2] end)
            for _, e in ipairs(kids) do draw(e[1], x0 or 0, y0 or 0) end
        end
    end
    print("@@SNAP " .. name .. " " .. (w or SCREEN.X) .. " " .. (h or SCREEN.Y))
    print(table.concat(out))
    print("@@END")
end
