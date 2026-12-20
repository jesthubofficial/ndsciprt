--[[
	JestHUB | Natural Disaster Survival  -  v2.6.0
	Single file. The UI library is built in (no external library, no LocalLib.lua needed).
	Not run in Roblox by the author of this file: test in your executor first.

	v2.6.0: Settings > Performance (Low Graphic, Disable 3D Render), lighter Noclip / Part engine / ESP / Home stats,
	UI animations switch to instant writes while a performance mode is on.
]]

if not game:IsLoaded() then game.Loaded:Wait() end

local env = (getgenv and getgenv()) or _G
if type(env.JestHUB_Unload) == "function" then pcall(env.JestHUB_Unload) end

--------------------------------------------------------------------------------
-- Services / config
--------------------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local TextService      = game:GetService("TextService")
local Lighting         = game:GetService("Lighting")
local Workspace        = game:GetService("Workspace")
local TeleportService  = game:GetService("TeleportService")
local VirtualUser      = game:GetService("VirtualUser")
local HttpService      = game:GetService("HttpService")
local StatsService     = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer

local CONFIG = {
	Name        = "JestHUB",
	Version     = "2.6.0",
	Game        = "Natural Disaster Survival",
	Owner       = "jestkidding_",
	Discord     = "https://discord.com/users/1431237450738700412",
	MenuKey     = Enum.KeyCode.RightShift,

	-- Brand logo. Downloaded once, cached in the executor workspace folder.
	-- If you replace the image on GitHub, change LogoFile (e.g. logo_v2.png) so the cache is refreshed.
	LogoUrl     = "https://raw.githubusercontent.com/jesthubofficial/ndsciprt/refs/heads/main/assets/logosaya.png",
	AssetFolder = "JestHUB",
	LogoFile    = "logo_v1.png",

	-- Taken from the original JestHUB script (Auto Win platform position).
	AutoWinPosition = Vector3.new(-281.5, 149, 339),
	AutoWinInterval = 0.1,

	MaxPartsTracked = 300,
	MaxPartSize     = 120,

	-- Shape Parts: more parts may be tracked, but only small ones (largest side in studs) so the outline stays crisp.
	MaxShapeParts   = 500,
	ShapePartMaxDim = 10,
}

local ANIM_ID_PREFIX = "http://www.roblox.com/asset/?id="

--------------------------------------------------------------------------------
-- Janitor
--------------------------------------------------------------------------------
local Janitor = {}
Janitor.__index = Janitor
function Janitor.new() return setmetatable({ items = {} }, Janitor) end
function Janitor:Add(x) self.items[#self.items + 1] = x; return x end
function Janitor:Clean()
	for i = #self.items, 1, -1 do
		local x = self.items[i]
		local t = typeof(x)
		if t == "RBXScriptConnection" then x:Disconnect()
		elseif t == "Instance" then pcall(function() x:Destroy() end)
		elseif t == "function" then pcall(x) end
		self.items[i] = nil
	end
end
local Root = Janitor.new()

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------
local function create(className, props, children)
	local inst = Instance.new(className)
	local parent
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then parent = v else inst[k] = v end
		end
	end
	if children then for _, c in ipairs(children) do c.Parent = inst end end
	if parent then inst.Parent = parent end
	return inst
end

-- Lite mode: owned by Low Graphic / Disable 3D. While on, UI tweens become instant property writes.
local Lite = { on = false, owners = {} }
local WEAK_K = { __mode = "k" }
local function applyProps(inst, props)
	for k, v in pairs(props) do inst[k] = v end
end

local function tw(inst, t, props, style, dir)
	if Lite.on then pcall(applyProps, inst, props); return nil end
	local ok, tween = pcall(function()
		local tr = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
		tr:Play()
		return tr
	end)
	return ok and tween or nil
end

local function corner(r) return create("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function pill() return create("UICorner", { CornerRadius = UDim.new(1, 0) }) end
local function pad(l, t, r, b)
	return create("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b) })
end

local Theme = {
	Bg          = Color3.fromRGB(10, 10, 12),
	Panel       = Color3.fromRGB(16, 16, 19),
	Elevated    = Color3.fromRGB(24, 24, 28),
	Hover       = Color3.fromRGB(32, 32, 37),
	Stroke      = Color3.fromRGB(42, 42, 48),
	StrokeHover = Color3.fromRGB(110, 86, 0),
	Track       = Color3.fromRGB(52, 52, 60),
	Accent      = Color3.fromRGB(255, 196, 0),
	AccentSoft  = Color3.fromRGB(52, 40, 0),
	Text        = Color3.fromRGB(242, 242, 242),
	Muted       = Color3.fromRGB(140, 140, 150),
	Danger      = Color3.fromRGB(235, 87, 87),
}
local FONT = {
	Regular = Enum.Font.Gotham,
	Medium  = Enum.Font.GothamMedium,
	Bold    = Enum.Font.GothamBold,
	Black   = Enum.Font.GothamBlack,
}

local function label(props)
	local base = {
		BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT.Medium, TextSize = 13,
		TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center, Text = "", ZIndex = 2,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}
	for k, v in pairs(props) do base[k] = v end
	return create("TextLabel", base)
end

--------------------------------------------------------------------------------
-- Brand logo: downloaded once, cached on disk, falls back to a "J" badge
--------------------------------------------------------------------------------
local Brand = { asset = nil, done = false, listeners = {} }

local function httpGetBinary(url)
	local req = (syn and syn.request) or request or http_request or (http and http.request)
	if req then
		local ok, res = pcall(req, { Url = url, Method = "GET" })
		if ok and type(res) == "table" and res.StatusCode == 200 and type(res.Body) == "string" then
			return res.Body
		end
	end
	local ok, body = pcall(function() return game:HttpGet(url) end)
	if ok and type(body) == "string" then return body end
	return nil
end

local function isPng(data)
	return type(data) == "string" and #data > 67 and data:sub(1, 4) == "\137PNG"
end

local function fetchLogo()
	local toAsset = getcustomasset or getsynasset
	if not (toAsset and writefile and readfile and isfile) then return nil end
	pcall(function()
		if isfolder and makefolder and not isfolder(CONFIG.AssetFolder) then makefolder(CONFIG.AssetFolder) end
	end)
	local path = CONFIG.AssetFolder .. "/" .. CONFIG.LogoFile
	local data
	if isfile(path) then
		local ok, cached = pcall(readfile, path)
		if ok and isPng(cached) then data = cached end
	end
	if not data then
		local body = httpGetBinary(CONFIG.LogoUrl)
		if isPng(body) then
			data = body
			pcall(writefile, path, body)
		end
	end
	if not data then return nil end
	local ok, asset = pcall(toAsset, path)
	if ok and type(asset) == "string" and asset ~= "" then return asset end
	return nil
end

function Brand.OnReady(fn)
	if Brand.asset then
		pcall(fn, Brand.asset)
	elseif not Brand.done then
		Brand.listeners[#Brand.listeners + 1] = fn
	end
end

function Brand.Load()
	task.spawn(function()
		local ok, asset = pcall(fetchLogo)
		Brand.asset = ok and asset or nil
		Brand.done = true
		local list = Brand.listeners
		Brand.listeners = {}
		if Brand.asset then
			for _, fn in ipairs(list) do pcall(fn, Brand.asset) end
		end
	end)
end

function Brand.Wait(maxSeconds)
	local t0 = os.clock()
	while not Brand.done and os.clock() - t0 < maxSeconds do task.wait(0.05) end
	return Brand.asset
end

-- ImageLabel that shows the logo once it is available. Until then (or if it never loads)
-- an optional "J" badge of the given text size is shown instead.
local function brandImage(props, fallbackTextSize, onShown)
	local base = {
		BackgroundTransparency = 1, BorderSizePixel = 0, Image = "", ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
	}
	for k, v in pairs(props) do base[k] = v end
	local img = create("ImageLabel", base)
	local fb
	if fallbackTextSize then
		fb = label { Text = "J", Font = FONT.Black, TextSize = fallbackTextSize, TextColor3 = Theme.Accent,
			TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = img }
	end
	Brand.OnReady(function(asset)
		if not img.Parent then return end
		img.Image = asset
		tw(img, 0.35, { ImageTransparency = 0 })
		if fb then tw(fb, 0.3, { TextTransparency = 1 }) end
		if onShown then onShown() end
	end)
	return img
end
Brand.Load()

local function getRoot() local c = LocalPlayer.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum() local c = LocalPlayer.Character; return c and c:FindFirstChildOfClass("Humanoid") end

--------------------------------------------------------------------------------
-- Root GUI
--------------------------------------------------------------------------------
local function getGuiParent()
	local okH, h = pcall(function() return gethui and gethui() end)
	if okH and h then return h end
	local okC, cg = pcall(function() return game:GetService("CoreGui") end)
	if okC and cg then
		local probe = Instance.new("Folder")
		local okP = pcall(function() probe.Parent = cg end)
		probe:Destroy()
		if okP then return cg end
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local gui = create("ScreenGui", {
	Name = HttpService:GenerateGUID(false), ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
})
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
gui.Parent = getGuiParent()
Root:Add(gui)

local UI = {
	NotificationsEnabled = true,
	ScaleMul = 1,
	MenuKey = CONFIG.MenuKey,
	Listening = false,
	Open = false,
}

-- Looping UI tweens register a hook here; Lite mode pauses them (they keep redrawing the window every frame).
UI.LiteHooks = {}
function UI.SetLite(owner, on)
	local was = Lite.on
	Lite.owners[owner] = on or nil
	Lite.on = next(Lite.owners) ~= nil
	if Lite.on ~= was then
		for _, h in ipairs(UI.LiteHooks) do pcall(h, Lite.on) end
	end
end

--------------------------------------------------------------------------------
-- Notifications
--------------------------------------------------------------------------------
local Notify
do
	local host = create("Frame", {
		Name = "Notifications", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.fromOffset(290, 400), BackgroundTransparency = 1, Parent = gui,
	}, {
		create("UIListLayout", {
			Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom,
			HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local counter = 0
	Notify = function(title, text, duration, kind)
		if not UI.NotificationsEnabled then return end
		counter += 1
		duration = duration or 3
		local color = (kind == "error") and Theme.Danger or Theme.Accent
		local wrap = create("Frame", { Size = UDim2.fromOffset(290, 60), BackgroundTransparency = 1, LayoutOrder = counter, Parent = host })
		local card = create("Frame", {
			Position = UDim2.new(1.2, 0, 0, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Elevated,
			BorderSizePixel = 0, ClipsDescendants = true, Parent = wrap,
		}, { corner(10), create("UIStroke", { Color = Theme.Stroke, Thickness = 1 }) })
		create("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = color, BorderSizePixel = 0, Parent = card })
		label { Text = tostring(title), Font = FONT.Bold, TextSize = 13, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -24, 0, 18), Parent = card }
		label { Text = tostring(text), Font = FONT.Regular, TextSize = 12, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(14, 28), Size = UDim2.new(1, -24, 0, 18), Parent = card }
		local prog = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = color, BorderSizePixel = 0, Parent = card })
		tw(card, 0.4, { Position = UDim2.new(0, 0, 0, 0) }, Enum.EasingStyle.Back)
		tw(prog, duration, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
		task.delay(duration, function()
			tw(card, 0.3, { Position = UDim2.new(1.2, 0, 0, 0) })
			task.wait(0.32)
			pcall(function() wrap:Destroy() end)
		end)
	end
end

local function safe(fn, ...)
	if not fn then return end
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args, 1, args.n))
		if not ok then
			warn("[JestHUB] " .. tostring(err))
			Notify("Error", tostring(err):sub(1, 60), 4, "error")
		end
	end)
end

--------------------------------------------------------------------------------
-- Shared per-frame loop
--------------------------------------------------------------------------------
local Loop = { fns = {} }
function Loop.Add(name, fn) Loop.fns[name] = fn end
function Loop.Remove(name) Loop.fns[name] = nil end
Root:Add(RunService.Heartbeat:Connect(function(dt)
	for name, fn in pairs(Loop.fns) do
		local ok, err = pcall(fn, dt)
		if not ok then
			Loop.fns[name] = nil
			warn("[JestHUB] loop '" .. name .. "' stopped: " .. tostring(err))
		end
	end
end))

--------------------------------------------------------------------------------
-- Feature modules (logic only, no UI)
--------------------------------------------------------------------------------
-- Noclip with owners, so Auto Win and the Noclip toggle never fight each other.
local Noclip = { owners = {}, conn = nil, saved = setmetatable({}, WEAK_K), parts = {}, n = 0, char = nil, addConn = nil }
local function noclipTrack(d)
	if d:IsA("BasePart") then
		local N = Noclip
		N.n += 1
		N.parts[N.n] = d
	end
end
local function noclipWatch(char)
	local N = Noclip
	if N.addConn then N.addConn:Disconnect(); N.addConn = nil end
	N.char, N.parts, N.n = char, {}, 0
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do noclipTrack(d) end
	N.addConn = char.DescendantAdded:Connect(noclipTrack)
end
function Noclip.Set(owner, on)
	Noclip.owners[owner] = on or nil
	if next(Noclip.owners) then
		if not Noclip.conn then
			-- The character's parts are cached and kept up to date through DescendantAdded: no GetDescendants() table per frame.
			Noclip.conn = RunService.Stepped:Connect(function()
				local N = Noclip
				local char = LocalPlayer.Character
				if char ~= N.char then noclipWatch(char) end
				local parts, saved, i, n = N.parts, N.saved, 1, N.n
				while i <= n do
					local p = parts[i]
					if p.Parent then
						if p.CanCollide then saved[p] = true; p.CanCollide = false end
						i += 1
					else
						parts[i] = parts[n]; parts[n] = nil; n -= 1
					end
				end
				N.n = n
			end)
		end
	else
		if Noclip.conn then Noclip.conn:Disconnect(); Noclip.conn = nil end
		if Noclip.addConn then Noclip.addConn:Disconnect(); Noclip.addConn = nil end
		Noclip.char, Noclip.parts, Noclip.n = nil, {}, 0
		for p in pairs(Noclip.saved) do if p.Parent then p.CanCollide = true end end
		Noclip.saved = setmetatable({}, WEAK_K)
	end
end

local AntiAfk = { owners = {}, conn = nil }
function AntiAfk.Set(owner, on)
	AntiAfk.owners[owner] = on or nil
	if next(AntiAfk.owners) then
		if not AntiAfk.conn then
			AntiAfk.conn = LocalPlayer.Idled:Connect(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
		end
	elseif AntiAfk.conn then
		AntiAfk.conn:Disconnect(); AntiAfk.conn = nil
	end
end

-- Movement ---------------------------------------------------------------
local Move = { Walk = { value = 20 }, Jump = { value = 50 }, Spin = { value = 20, av = nil }, Fly = { speed = 60, bv = nil, bg = nil }, NoFallConn = nil, InfJumpConn = nil }

function Move.SetWalk(on)
	if on then
		Loop.Add("Walk", function() local h = getHum(); if h then h.WalkSpeed = Move.Walk.value end end)
	else
		Loop.Remove("Walk")
		local h = getHum(); if h then h.WalkSpeed = 16 end
	end
end

function Move.SetJump(on)
	if on then
		Loop.Add("Jump", function()
			local h = getHum()
			if h then h.UseJumpPower = true; h.JumpPower = Move.Jump.value end
		end)
	else
		Loop.Remove("Jump")
		local h = getHum(); if h then h.JumpPower = 50 end
	end
end

local function destroySpin()
	if Move.Spin.av then Move.Spin.av:Destroy(); Move.Spin.av = nil end
	local root = getRoot()
	if root then
		local a = root:FindFirstChild("JestSpinAttachment")
		if a then a:Destroy() end
	end
end
function Move.SetSpin(on)
	if on then
		Loop.Add("Spin", function()
			local root, hum = getRoot(), getHum()
			if not (root and hum) then return end
			if not Move.Spin.av or Move.Spin.av.Parent ~= root then
				destroySpin()
				local att = create("Attachment", { Name = "JestSpinAttachment", Parent = root })
				Move.Spin.av = create("AngularVelocity", {
					Name = "JestSpin", Attachment0 = att, MaxTorque = math.huge,
					RelativeTo = Enum.ActuatorRelativeTo.World, Parent = root,
				})
			end
			Move.Spin.av.AngularVelocity = Vector3.new(0, Move.Spin.value, 0)
			hum.AutoRotate = false
		end)
	else
		Loop.Remove("Spin")
		destroySpin()
		local h = getHum(); if h then h.AutoRotate = true end
	end
end

function Move.SetInfJump(on)
	if on then
		if not Move.InfJumpConn then
			Move.InfJumpConn = UserInputService.JumpRequest:Connect(function()
				local h = getHum()
				if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
			end)
		end
	elseif Move.InfJumpConn then
		Move.InfJumpConn:Disconnect(); Move.InfJumpConn = nil
	end
end

function Move.SetNoFall(on)
	if on then
		if Move.NoFallConn then return end
		Move.NoFallConn = RunService.Heartbeat:Connect(function()
			local root = getRoot()
			if not root then return end
			local old = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.zero
			RunService.RenderStepped:Wait()
			if root.Parent then root.AssemblyLinearVelocity = old end
		end)
	elseif Move.NoFallConn then
		Move.NoFallConn:Disconnect(); Move.NoFallConn = nil
	end
end

local function destroyFly()
	if Move.Fly.bv then Move.Fly.bv:Destroy(); Move.Fly.bv = nil end
	if Move.Fly.bg then Move.Fly.bg:Destroy(); Move.Fly.bg = nil end
end
function Move.SetFly(on)
	if on then
		Loop.Add("Fly", function()
			local root, hum, cam = getRoot(), getHum(), Workspace.CurrentCamera
			if not (root and hum and cam) then return end
			local F = Move.Fly
			if not F.bv or F.bv.Parent ~= root then
				destroyFly()
				F.bv = create("BodyVelocity", { MaxForce = Vector3.new(1, 1, 1) * 1e9, Velocity = Vector3.zero, Parent = root })
				F.bg = create("BodyGyro", { MaxTorque = Vector3.new(1, 1, 1) * 1e9, P = 9e4, CFrame = cam.CFrame, Parent = root })
			end
			hum.PlatformStand = true
			local rel = cam.CFrame:VectorToObjectSpace(hum.MoveDirection)
			local fwd, right = -rel.Z, rel.X
			if rel.Magnitude < 0.01 then
				fwd = (UserInputService:IsKeyDown(Enum.KeyCode.W) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.S) and 1 or 0)
				right = (UserInputService:IsKeyDown(Enum.KeyCode.D) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.A) and 1 or 0)
			end
			local up = (UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or 0)
				- ((UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)) and 1 or 0)
			local dir = cam.CFrame.LookVector * fwd + cam.CFrame.RightVector * right + Vector3.new(0, up, 0)
			F.bv.Velocity = dir * F.speed
			F.bg.CFrame = cam.CFrame
		end)
	else
		Loop.Remove("Fly")
		destroyFly()
		local h = getHum(); if h then h.PlatformStand = false end
	end
end

function Move.Respawn()
	local h = getHum()
	if h then h.Health = 0 end
end

-- Auto Win ---------------------------------------------------------------
local AutoWin = { on = false, platform = nil, session = 0 }
function AutoWin.Start()
	if AutoWin.on then return end
	AutoWin.on = true
	AutoWin.session += 1
	local sid = AutoWin.session
	AutoWin.platform = create("Part", {
		Name = "JestHUB_Platform", Size = Vector3.new(5, 1, 5), Position = CONFIG.AutoWinPosition,
		Anchored = true, Material = Enum.Material.Neon, Color = Theme.Accent, Transparency = 0.4, Parent = Workspace,
	})
	Noclip.Set("AutoWin", true)
	AntiAfk.Set("AutoWin", true)
	task.spawn(function()
		while AutoWin.on and AutoWin.session == sid do
			local root = getRoot()
			local plat = AutoWin.platform
			if root and plat and plat.Parent then
				root.CFrame = CFrame.new(plat.Position + Vector3.new(0, 3, 0))
			end
			task.wait(CONFIG.AutoWinInterval)
		end
	end)
end
function AutoWin.Stop(respawn)
	if not AutoWin.on then return end
	AutoWin.on = false
	AutoWin.session += 1
	if AutoWin.platform then AutoWin.platform:Destroy(); AutoWin.platform = nil end
	Noclip.Set("AutoWin", false)
	AntiAfk.Set("AutoWin", false)
	if respawn then Move.Respawn() end
end

-- Green balloon (from original script) -----------------------------------
local function getGreenBalloon()
	local balloon = Workspace:FindFirstChild("GreenBalloon", true)
	if balloon then
		local clone = balloon:Clone()
		clone.Parent = LocalPlayer:WaitForChild("Backpack")
		Notify("Balloon", "Green balloon added to your backpack.", 3)
	else
		Notify("Balloon", "No GreenBalloon found in Workspace.", 3, "error")
	end
end

-- Part engine (Ring / Black Hole / Bring) ---------------------------------
local PartEngine = { mode = nil, items = {}, order = {}, radius = 25, speed = 3, angle = 0, refreshT = 99 }

local function characterList()
	local list, n = {}, 0
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if c then n += 1; list[n] = c end
	end
	return list
end

local function inAnyCharacter(part, chars)
	for i = 1, #chars do
		if part:IsDescendantOf(chars[i]) then return true end
	end
	return false
end

local function partMaxDim(part)
	local s = part.Size
	return math.max(s.X, s.Y, s.Z)
end

local function attachPart(part)
	local att = create("Attachment", { Name = "JestAtt", Parent = part })
	local ap = create("AlignPosition", {
		Name = "JestAlign", Mode = Enum.PositionAlignmentMode.OneAttachment, Attachment0 = att,
		MaxForce = math.huge, MaxVelocity = math.huge, Responsiveness = 200, RigidityEnabled = false,
		ApplyAtCenterOfMass = true, Position = part.Position, Parent = part,
	})
	PartEngine.items[part] = { att = att, ap = ap, canCollide = part.CanCollide }
	part.CanCollide = false
end

function PartEngine.Refresh()
	local items = PartEngine.items
	local count = 0
	for part in pairs(items) do
		if part.Parent then count += 1 else items[part] = nil end
	end
	local cam = Workspace.CurrentCamera
	local shapeMode = PartEngine.mode == "shape"
	local cap = shapeMode and CONFIG.MaxShapeParts or CONFIG.MaxPartsTracked
	local added = 0
	-- Already at the cap: nothing can be added, so the whole-workspace scan is skipped.
	if count < cap then
		local chars = characterList()
		for _, d in ipairs(Workspace:GetDescendants()) do
			if count >= cap then break end
			if d:IsA("BasePart") and not d.Anchored and not items[d] and d.Name ~= "JestHUB_Platform"
				and d.Size.Magnitude <= CONFIG.MaxPartSize
				and (not shapeMode or partMaxDim(d) <= CONFIG.ShapePartMaxDim) then
				local rp = d.AssemblyRootPart
				if not (rp and rp.Anchored) and not inAnyCharacter(d, chars) and not (cam and d:IsDescendantOf(cam)) then
					attachPart(d); count += 1; added += 1
				end
			end
		end
	end
	-- Nothing new found: scan less often.
	PartEngine.refreshEvery = added > 0 and 2 or 4
	local order, n = {}, 0
	for part in pairs(items) do n += 1; order[n] = part end
	PartEngine.order = order
end

function PartEngine.Release()
	if PartEngine.shape then PartEngine.shape.lastList = nil end
	for part, info in pairs(PartEngine.items) do
		pcall(function() info.ap:Destroy(); info.att:Destroy(); if info.ao then info.ao:Destroy() end end)
		if part.Parent then part.CanCollide = info.canCollide end
	end
	PartEngine.items = {}
	PartEngine.order = {}
end

-- Shape parts: the data below is pure geometry (height = 1, centered on 0,0) ---
local ShapeData = {}
do
	local function arc(cx, cy, rx, ry, a0, a1, n)
		local pts = {}
		for i = 0, n do
			local a = math.rad(a0 + (a1 - a0) * i / n)
			pts[#pts + 1] = { cx + math.cos(a) * rx, cy + math.sin(a) * ry }
		end
		return pts
	end
	local function chain(...)
		local out = {}
		for _, list in ipairs({ ... }) do
			for _, p in ipairs(list) do
				local last = out[#out]
				if not last or math.abs(last[1] - p[1]) > 1e-6 or math.abs(last[2] - p[2]) > 1e-6 then out[#out + 1] = p end
			end
		end
		return out
	end
	local function stroke(pts, sharp, closed) return { pts = pts, sharp = sharp or false, closed = closed or false } end
	local function dist(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end

	-- Each glyph returns its width and its strokes (cap height 1, baseline 0).
	local GLYPH = {
		I = function() return 0.3, { stroke({ { 0, 1 }, { 0.3, 1 } }, true), stroke({ { 0.15, 1 }, { 0.15, 0 } }, true), stroke({ { 0, 0 }, { 0.3, 0 } }, true) } end,
		U = function() return 0.6, { stroke(chain({ { 0, 1 } }, arc(0.3, 0.3, 0.3, 0.3, 180, 360, 14), { { 0.6, 1 } })) } end,
		J = function() return 0.5, { stroke(chain({ { 0.5, 1 }, { 0.5, 0.28 } }, arc(0.25, 0.28, 0.25, 0.28, 0, -180, 14))) } end,
		e = function() return 0.5, { stroke(chain({ { 0, 0.31 }, { 0.5, 0.31 } }, arc(0.25, 0.31, 0.25, 0.31, 0, 320, 18))) } end,
		s = function() return 0.5, { stroke(chain(arc(0.25, 0.465, 0.22, 0.155, 35, 270, 12), arc(0.25, 0.155, 0.25, 0.155, 90, -145, 12))) } end,
		t = function() return 0.45, { stroke(chain({ { 0.17, 0.88 }, { 0.17, 0.15 } }, arc(0.32, 0.15, 0.15, 0.15, 180, 270, 6))), stroke({ { 0, 0.62 }, { 0.42, 0.62 } }, true) } end,
		H = function() return 0.6, { stroke({ { 0, 0 }, { 0, 1 } }, true), stroke({ { 0.6, 0 }, { 0.6, 1 } }, true), stroke({ { 0, 0.5 }, { 0.6, 0.5 } }, true) } end,
		B = function() return 0.63, {
			stroke({ { 0, 0 }, { 0, 1 } }, true),
			stroke(chain({ { 0, 1 }, { 0.35, 1 } }, arc(0.35, 0.75, 0.25, 0.25, 90, -90, 10), { { 0, 0.5 } })),
			stroke(chain({ { 0.2, 0.5 }, { 0.38, 0.5 } }, arc(0.38, 0.25, 0.25, 0.25, 90, -90, 10), { { 0, 0 } })),
		} end,
		heart = function()
			local pts, n = {}, 64
			local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
			for i = 0, n - 1 do
				local t = 2 * math.pi * i / n
				local x = 16 * math.sin(t) ^ 3
				local y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
				pts[#pts + 1] = { x, y }
				minX, maxX, minY, maxY = math.min(minX, x), math.max(maxX, x), math.min(minY, y), math.max(maxY, y)
			end
			local sc = 0.9 / (maxY - minY)
			for _, p in ipairs(pts) do p[1] = (p[1] - minX) * sc; p[2] = (p[2] - minY) * sc + 0.05 end
			return (maxX - minX) * sc, { stroke(pts, false, true) }
		end,
	}

	local function text(names, gap)
		local x, strokes = 0, {}
		for _, name in ipairs(names) do
			local w, list = GLYPH[name]()
			for _, s in ipairs(list) do
				local pts = {}
				for i, p in ipairs(s.pts) do pts[i] = { p[1] + x, p[2] } end
				strokes[#strokes + 1] = stroke(pts, s.sharp, s.closed)
			end
			x += w + gap
		end
		return strokes
	end

	local BUILD = {
		love = function() return text({ "I", "heart", "U" }, 0.28) end,
		jesthub = function() return text({ "J", "e", "s", "t", "H", "U", "B" }, 0.16) end,
		star = function()
			local pts = {}
			for i = 0, 9 do
				local a = math.rad(90 + 36 * i)
				local r = (i % 2 == 0) and 0.5 or 0.19
				pts[#pts + 1] = { math.cos(a) * r, math.sin(a) * r }
			end
			return { stroke(pts, true, true) }
		end,
		finger = function()
			local P = {
				{ -0.22, 0 }, { -0.24, 0.16 }, { -0.34, 0.24 }, { -0.36, 0.34 }, { -0.31, 0.42 }, { -0.26, 0.44 }, { -0.26, 0.54 },
				{ -0.24, 0.58 }, { -0.11, 0.58 }, { -0.09, 0.55 }, { -0.08, 0.92 }, { -0.06, 0.98 }, { 0, 1 }, { 0.06, 0.98 },
				{ 0.08, 0.92 }, { 0.09, 0.55 }, { 0.11, 0.58 }, { 0.23, 0.58 }, { 0.25, 0.54 }, { 0.26, 0.5 }, { 0.28, 0.52 },
				{ 0.35, 0.52 }, { 0.38, 0.48 }, { 0.38, 0.38 }, { 0.36, 0.22 }, { 0.3, 0.14 }, { 0.26, 0 },
			}
			return {
				stroke(P, true, true),
				stroke({ { -0.09, 0.55 }, { -0.09, 0.3 } }, true),
				stroke({ { 0.09, 0.55 }, { 0.09, 0.3 } }, true),
				stroke({ { 0.25, 0.54 }, { 0.25, 0.32 } }, true),
			}
		end,
	}

	local cache = {}
	-- Returns { strokes, aspect } with height 1 and the bounding box centered on the origin.
	function ShapeData.Get(id)
		if cache[id] then return cache[id] end
		local strokes = (BUILD[id] or BUILD.love)()
		local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
		for _, s in ipairs(strokes) do
			for _, p in ipairs(s.pts) do
				minX, maxX, minY, maxY = math.min(minX, p[1]), math.max(maxX, p[1]), math.min(minY, p[2]), math.max(maxY, p[2])
			end
		end
		local cx, cy, h = (minX + maxX) / 2, (minY + maxY) / 2, maxY - minY
		for _, s in ipairs(strokes) do
			for _, p in ipairs(s.pts) do p[1] = (p[1] - cx) / h; p[2] = (p[2] - cy) / h end
		end
		cache[id] = { strokes = strokes, aspect = (maxX - minX) / h }
		return cache[id]
	end

	local function segLengths(pts, closed)
		local L = {}
		for i = 1, #pts - 1 do L[i] = dist(pts[i], pts[i + 1]) end
		if closed then L[#pts] = dist(pts[#pts], pts[1]) end
		return L
	end

	-- Dots placed along the strokes, about `sp` apart (in shape units). Sharp strokes always get a dot on every corner.
	function ShapeData.Sample(strokes, sp)
		local out = {}
		for _, s in ipairs(strokes) do
			local pts, n = s.pts, #s.pts
			local L = segLengths(pts, s.closed)
			if s.sharp then
				for i = 1, #L do
					local a, b = pts[i], pts[i % n + 1]
					local k = math.max(1, math.floor(L[i] / sp + 0.5))
					for j = 0, k - 1 do out[#out + 1] = { a[1] + (b[1] - a[1]) * j / k, a[2] + (b[2] - a[2]) * j / k } end
				end
				if not s.closed then out[#out + 1] = pts[n] end
			else
				local total = 0
				for _, l in ipairs(L) do total += l end
				local k = math.max(s.closed and 3 or 2, math.floor(total / sp + 0.5) + (s.closed and 0 or 1))
				local m = s.closed and k or (k - 1)
				for i = 0, k - 1 do
					local d = total * i / m
					for si = 1, #L do
						local l = L[si]
						if d <= l or si == #L then
							local a, b = pts[si], pts[si % n + 1]
							local t = (l == 0) and 0 or math.min(d / l, 1)
							out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t }
							break
						end
						d -= l
					end
				end
			end
		end
		return out
	end

	-- Smallest spacing whose dot count still fits in N parts.
	function ShapeData.SpacingFor(strokes, N)
		local lo, hi = 1e-4, 10
		for _ = 1, 30 do
			local mid = (lo + hi) / 2
			if #ShapeData.Sample(strokes, mid) > N then lo = mid else hi = mid end
		end
		return hi
	end
end

-- Shape mode of the part engine: reuses the same attach/release as Ring / Black Hole / Bring.
PartEngine.shape = {
	options = { "I ❤️ U", "⭐ Star", "🖕 Finger", "JestHUB" },
	ids = { ["I ❤️ U"] = "love", ["⭐ Star"] = "star", ["🖕 Finger"] = "finger", ["JestHUB"] = "jesthub" },
	choice = "I ❤️ U", maxSize = 24, minSize = 5,
	dirty = true, orderRef = nil, list = {}, layout = nil, layoutKey = nil, fwd = nil, nextId = 0, warned = false,
}

function PartEngine.ReleaseOne(part)
	local info = PartEngine.items[part]
	if not info then return end
	pcall(function()
		info.ap:Destroy(); info.att:Destroy()
		if info.ao then info.ao:Destroy() end
	end)
	if part.Parent then part.CanCollide = info.canCollide end
	PartEngine.items[part] = nil
end

function PartEngine.DropOrientation()
	PartEngine.shape.lastList = nil
	for _, info in pairs(PartEngine.items) do
		if info.ao then pcall(function() info.ao:Destroy() end); info.ao = nil end
	end
end

-- N usable parts of typical size d (studs) -> dots, studs per unit of shape height, and number of depth layers.
function PartEngine.ShapeLayout(N, d)
	local Shape = PartEngine.shape
	local def = ShapeData.Get(Shape.ids[Shape.choice] or "love")
	local su = ShapeData.SpacingFor(def.strokes, N)
	local S = d / su
	local layers, dots = 1, nil
	if S > Shape.maxSize then
		-- Plenty of parts: cap the size, keep the part spacing, and stack the extra parts in depth layers behind the shape.
		S = Shape.maxSize
		dots = ShapeData.Sample(def.strokes, d / S)
		layers = math.clamp(math.floor(N / math.max(#dots, 1)), 1, 4)
	else
		S = math.max(S, Shape.minSize)
		dots = ShapeData.Sample(def.strokes, su)
	end
	if #dots > N then
		local sub = {}
		for i = 1, N do sub[i] = dots[math.floor((i - 1) * #dots / N) + 1] end
		dots = sub
	end
	return { dots = dots, scale = S, layers = layers, aspect = def.aspect, gap = math.max(d * 0.9, 0.6) }
end

function PartEngine.ShapePrepare()
	local Shape, items = PartEngine.shape, PartEngine.items
	local list = {}
	for part, info in pairs(items) do
		if not part.Parent then
			items[part] = nil
		elseif partMaxDim(part) > CONFIG.ShapePartMaxDim then
			PartEngine.ReleaseOne(part)
		else
			if not info.sid then Shape.nextId += 1; info.sid = Shape.nextId end
			list[#list + 1] = part
		end
	end
	table.sort(list, function(a, b) return items[a].sid < items[b].sid end)
	local N = #list
	Shape.list, Shape.orderRef, Shape.dirty = list, PartEngine.order, false
	if N == 0 then Shape.layout = nil; Shape.layoutKey = nil; return end
	local dims = {}
	for i, part in ipairs(list) do dims[i] = partMaxDim(part) end
	table.sort(dims)
	local d = math.clamp(dims[math.max(1, math.ceil(N * 0.75))], 0.8, CONFIG.ShapePartMaxDim)
	local key = string.format("%s|%d|%.1f|%d", Shape.choice, N, d, Shape.maxSize)
	if key ~= Shape.layoutKey then
		Shape.layoutKey = key
		Shape.layout = PartEngine.ShapeLayout(N, d)
	end
	if N < 16 and not Shape.warned then
		Shape.warned = true
		Notify("Shape Parts", "Only " .. N .. " small loose parts found; the shape will be tiny or sparse.", 4, "error")
	end
end

function PartEngine.ShapeStep(root, dt)
	local Shape, items = PartEngine.shape, PartEngine.items
	if Shape.orderRef ~= PartEngine.order or Shape.dirty then PartEngine.ShapePrepare() end
	local list, lay = Shape.list, Shape.layout
	if not lay or #list == 0 or #lay.dots == 0 then return end

	-- Horizontal view direction, smoothed so the shape follows the camera without snapping.
	local cam = Workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		local rl = root.CFrame.LookVector
		flat = Vector3.new(rl.X, 0, rl.Z)
	end
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
	flat = flat.Unit
	if not Shape.fwd then Shape.fwd = flat end
	local blended = Shape.fwd:Lerp(flat, 1 - math.exp(-8 * dt))
	if blended.Magnitude > 0.01 then Shape.fwd = blended.Unit end

	local fwd, up = Shape.fwd, Vector3.yAxis
	local right = fwd:Cross(up).Unit
	local S = lay.scale
	-- Farther away for bigger shapes so the whole thing fits on screen; bottom edge sits 5 studs above the character's root.
	local D = math.clamp(math.max((S + 3) / 0.5, S * lay.aspect / 0.9 / 2) - 12, 12, 90)
	local center = root.Position + fwd * D + up * (5 + S * 0.5)
	local orient = CFrame.fromMatrix(Vector3.zero, right, up, -fwd)
	-- Same parts, same layout, same target and orientation as last frame: every constraint already holds these values.
	if Shape.lastList == list and Shape.lastLay == lay and Shape.lastCenter == center and Shape.lastOrient == orient then return end
	Shape.lastList, Shape.lastLay, Shape.lastCenter, Shape.lastOrient = list, lay, center, orient
	local dots, n = lay.dots, #lay.dots
	for k = 1, #list do
		local part = list[k]
		local info = items[part]
		if info and part.Parent then
			local layer = math.min(math.floor((k - 1) / n), lay.layers - 1)
			local dot = dots[(k - 1) % n + 1]
			info.ap.Position = center + right * (dot[1] * S) + up * (dot[2] * S) + fwd * (layer * lay.gap)
			if not info.ao then
				info.ao = create("AlignOrientation", {
					Name = "JestOrient", Mode = Enum.OrientationAlignmentMode.OneAttachment, Attachment0 = info.att,
					MaxTorque = math.huge, MaxAngularVelocity = math.huge, Responsiveness = 100, RigidityEnabled = false,
					CFrame = orient, Parent = part,
				})
			end
			info.ao.CFrame = orient
		end
	end
end

local function partStep(dt)
	local root = getRoot()
	if not root then return end
	if sethiddenproperty then pcall(sethiddenproperty, LocalPlayer, "SimulationRadius", math.huge) end
	PartEngine.refreshT += dt
	if PartEngine.refreshT > (PartEngine.refreshEvery or 2) then PartEngine.refreshT = 0; PartEngine.Refresh() end
	if PartEngine.mode == "shape" then PartEngine.ShapeStep(root, dt); return end
	PartEngine.angle += dt * PartEngine.speed
	local order, n = PartEngine.order, #PartEngine.order
	if n == 0 then return end
	local center, look = root.Position, root.CFrame.LookVector
	local radius, angle, mode = PartEngine.radius, PartEngine.angle, PartEngine.mode
	for i, part in ipairs(order) do
		local info = PartEngine.items[part]
		if info and part.Parent then
			local target
			if mode == "ring" then
				local a = angle + (i / n) * math.pi * 2
				target = center + Vector3.new(math.cos(a) * radius, ((i % 3) - 1) * 2 + 2, math.sin(a) * radius)
			elseif mode == "hole" then
				local hole = center + look * radius + Vector3.new(0, 6, 0)
				local a = angle * (1 + (i % 5) * 0.3) + i
				local r = 3 + (i % 7) * 1.2
				target = hole + Vector3.new(math.cos(a) * r, math.sin(a * 0.7) * r * 0.6, math.sin(a) * r)
			else
				local g = i - 1
				local gx, gy, gz = g % 5 - 2, math.floor(g / 5) % 5, math.floor(g / 25) % 5 - 2
				target = center + look * radius + Vector3.new(gx * 2.5, gy * 2.5 + 1, gz * 2.5)
			end
			info.ap.Position = target
		end
	end
end

function PartEngine.SetMode(mode)
	if PartEngine.mode == mode then return end
	PartEngine.mode = mode
	if mode ~= "shape" then
		PartEngine.DropOrientation()
		PartEngine.shape.warned, PartEngine.shape.fwd = false, nil
	end
	if mode then
		PartEngine.refreshT = 99
		PartEngine.refreshEvery = 2
		Loop.Add("Parts", partStep)
	else
		Loop.Remove("Parts")
		PartEngine.Release()
	end
end

-- Air / Water walk and Wall walk --------------------------------------------
local function footOffset(hum, root)
	if hum.RigType == Enum.HumanoidRigType.R6 then return 2 + root.Size.Y / 2 + hum.HipHeight end
	return hum.HipHeight + root.Size.Y / 2
end

-- Height of the top terrain-water surface within 24 studs of pos, or nil (also nil when the voxel read is unsupported).
local function waterSurfaceY(pos)
	local ok, result = pcall(function()
		local region = Region3.new(pos - Vector3.new(2, 24, 2), pos + Vector3.new(2, 24, 2)):ExpandToGrid(4)
		local mats, occ = Workspace.Terrain:ReadVoxels(region, 4)
		local size = mats.Size
		local cx, cz = math.ceil(size.X / 2), math.ceil(size.Z / 2)
		local minY = region.CFrame.Position.Y - region.Size.Y / 2
		for y = size.Y, 1, -1 do
			local o = occ[cx][y][cz]
			if mats[cx][y][cz] == Enum.Material.Water and o > 0 then return minY + (y - 1) * 4 + o * 4 end
		end
		return nil
	end)
	return ok and result or nil
end

local AirWalk = { on = false, part = nil, level = nil, target = nil, conn = nil, lastRoot = nil, savedSwim = nil, size = 14, climb = 25 }

function AirWalk.Step(_, dt)
	local root, hum, plat = getRoot(), getHum(), AirWalk.part
	if not (root and hum and plat and plat.Parent) then return end
	if AirWalk.lastRoot ~= root then AirWalk.lastRoot = root; AirWalk.level = nil; AirWalk.target = nil end
	if not AirWalk.level then
		local feet = root.Position.Y - footOffset(hum, root)
		AirWalk.level = feet
		local ws = waterSurfaceY(root.Position)
		if ws and ws >= feet - 3 and ws <= feet + 8 then AirWalk.target = ws end
	end
	if AirWalk.target then
		AirWalk.level = math.min(AirWalk.level + 40 * dt, AirWalk.target)
		if AirWalk.level >= AirWalk.target then AirWalk.target = nil end
	end
	if not UserInputService:GetFocusedTextBox() then
		local dir = (UserInputService:IsKeyDown(Enum.KeyCode.E) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.Q) and 1 or 0)
		if dir ~= 0 then AirWalk.level += dir * AirWalk.climb * dt; AirWalk.target = nil end
	end
	-- Swimming would override walking inside terrain water, so keep that state off while the platform is active.
	if hum:GetStateEnabled(Enum.HumanoidStateType.Swimming) then
		pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Swimming, false)
	end
	if hum:GetState() == Enum.HumanoidStateType.Swimming then
		pcall(hum.ChangeState, hum, Enum.HumanoidStateType.Running)
	end
	local v = root.AssemblyLinearVelocity
	plat.CFrame = CFrame.new(root.Position.X + v.X * dt * 2, AirWalk.level - 0.5, root.Position.Z + v.Z * dt * 2)
end

function AirWalk.Set(on)
	on = on and true or false
	if on == AirWalk.on then return end
	AirWalk.on = on
	if on then
		local hum = getHum()
		AirWalk.savedSwim = hum and hum:GetStateEnabled(Enum.HumanoidStateType.Swimming)
		AirWalk.level, AirWalk.target, AirWalk.lastRoot = nil, nil, nil
		AirWalk.part = create("Part", {
			Name = "JestHUB_AirWalk", Anchored = true, CanCollide = true, CanTouch = false, Transparency = 1,
			Size = Vector3.new(AirWalk.size, 1, AirWalk.size), Parent = Workspace,
		})
		AirWalk.conn = RunService.Stepped:Connect(AirWalk.Step)
	else
		if AirWalk.conn then AirWalk.conn:Disconnect(); AirWalk.conn = nil end
		if AirWalk.part then AirWalk.part:Destroy(); AirWalk.part = nil end
		local hum = getHum()
		if hum and AirWalk.savedSwim ~= false then
			pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, true) end)
		end
	end
end

-- Wall walk: PlatformStand + BodyVelocity/BodyGyro (same building blocks as Fly), with the "up" direction following the surface.
local WallWalk = {
	on = false, bv = nil, bg = nil, jumpConn = nil, params = nil, filterT = 0,
	normal = Vector3.yAxis, attached = false, detachUntil = 0, look = nil,
	hum = nil, anim = {},
}

-- PlatformStand keeps movement stable (as in Fly) but stops the Animate script, so Animate is paused and the idle / run / fall
-- animations it uses (custom packs from the Animation tab included) are played from the Animator here instead.
function WallWalk.StopAnim(skipAnimate)
	local A = WallWalk.anim
	for _, key in ipairs({ "idle", "move", "air" }) do
		if A[key] then pcall(function() A[key]:Stop(0.1) end); A[key] = nil end
	end
	if A.animate and not skipAnimate and A.animate.Parent then A.animate.Disabled = false end
	WallWalk.anim = {}
end

local function wallSetupAnim(hum)
	WallWalk.StopAnim(true)
	local A = WallWalk.anim
	local char = hum.Parent
	local animate = char and char:FindFirstChild("Animate")
	local animator = hum:FindFirstChildOfClass("Animator")
	if not (animate and animator) then return end
	local function idOf(folder, name)
		local f = animate:FindFirstChild(folder)
		local a = f and f:FindFirstChild(name)
		return a and a:IsA("Animation") and a.AnimationId or nil
	end
	local ids = { idle = idOf("idle", "Animation1"), move = idOf("run", "RunAnim") or idOf("walk", "WalkAnim"), air = idOf("fall", "FallAnim") }
	animate.Disabled = true
	for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do tr:Stop(0) end
	A.animate = animate
	for key, id in pairs(ids) do
		if id and id ~= "" then
			local a = Instance.new("Animation")
			a.AnimationId = id
			local ok, track = pcall(function() return animator:LoadAnimation(a) end)
			if ok and track then track.Priority = Enum.AnimationPriority.Movement; track.Looped = true; A[key] = track end
			a:Destroy()
		end
	end
end

function WallWalk.Setup(hum)
	if WallWalk.hum == hum then return end
	WallWalk.Teardown()
	WallWalk.hum = hum
	wallSetupAnim(hum)
end

function WallWalk.Teardown()
	local hum = WallWalk.hum
	WallWalk.hum = nil
	WallWalk.StopAnim(false)
	if hum and hum.Parent and not Loop.fns["Fly"] then hum.PlatformStand = false end
end

function WallWalk.UpdateAnim(speed, attached)
	local A = WallWalk.anim
	local want = (not attached) and "air" or (speed > 1 and "move" or "idle")
	if not A[want] then want = (A.idle and "idle") or nil end
	for _, key in ipairs({ "idle", "move", "air" }) do
		local tr = A[key]
		if tr and key ~= want and tr.IsPlaying then tr:Stop(0.15) end
	end
	local tr = want and A[want]
	if tr then
		if not tr.IsPlaying then tr:Play(0.15) end
		if want == "move" then tr:AdjustSpeed(math.clamp(speed / 14.5, 0.4, 3)) end
	end
end

function WallWalk.Destroy()
	if WallWalk.bv then WallWalk.bv:Destroy(); WallWalk.bv = nil end
	if WallWalk.bg then WallWalk.bg:Destroy(); WallWalk.bg = nil end
end

local function wallFilter()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then list[#list + 1] = p.Character end end
	if AirWalk.part then list[#list + 1] = AirWalk.part end
	if AutoWin.platform then list[#list + 1] = AutoWin.platform end
	for part in pairs(PartEngine.items) do list[#list + 1] = part end
	return list
end

local function wallProbe(origin, direction)
	return Workspace:Raycast(origin, direction, WallWalk.params)
end

function WallWalk.Step(dt)
	local root, hum, cam = getRoot(), getHum(), Workspace.CurrentCamera
	if not (root and hum and cam) then return end
	-- Fly owns the same BodyVelocity/PlatformStand slot, so Wall Walk pauses while Fly is on.
	if Loop.fns["Fly"] then WallWalk.Destroy(); WallWalk.Teardown(); return end
	local W, now = WallWalk, os.clock()
	if now - W.filterT > 0.5 then
		W.filterT = now
		W.params.FilterDescendantsInstances = wallFilter()
	end
	if not W.bv or W.bv.Parent ~= root then
		W.Destroy()
		W.bv = create("BodyVelocity", { MaxForce = Vector3.zero, Velocity = Vector3.zero, Parent = root })
		W.bg = create("BodyGyro", { MaxTorque = Vector3.new(1, 1, 1) * 1e9, P = 9e4, CFrame = root.CFrame, Parent = root })
	end
	WallWalk.Setup(hum)
	hum.PlatformStand = true

	local pos = root.Position
	local hover = footOffset(hum, root) - 0.2
	local n = W.normal

	-- Movement input in the camera's frame (thumbstick/gamepad through MoveDirection, WASD as fallback).
	local md = hum.MoveDirection
	local rel = cam.CFrame:VectorToObjectSpace(md)
	local fi, ri, mag = -rel.Z, rel.X, math.min(md.Magnitude, 1)
	if md.Magnitude < 0.01 then
		fi, ri, mag = 0, 0, 0
		if not UserInputService:GetFocusedTextBox() then
			fi = (UserInputService:IsKeyDown(Enum.KeyCode.W) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.S) and 1 or 0)
			ri = (UserInputService:IsKeyDown(Enum.KeyCode.D) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.A) and 1 or 0)
			if fi ~= 0 or ri ~= 0 then mag = 1 end
		end
	end
	local inLen = math.sqrt(fi * fi + ri * ri)
	if inLen > 0.001 then fi, ri = fi / inLen * mag, ri / inLen * mag else fi, ri = 0, 0 end

	-- "Forward" follows the screen: the camera's look direction projected onto the surface, blended with the camera's up
	-- direction depending on how much the camera looks into / away from the surface. On a wall seen head-on, W goes up it;
	-- on flat ground this reduces to the usual camera-relative forward.
	local cl, cu = cam.CFrame.LookVector, cam.CFrame.UpVector
	local into = cl:Dot(n)
	local f = (cl - n * into) - (cu - n * cu:Dot(n)) * into
	if f.Magnitude < 0.01 then f = n:Cross(Vector3.xAxis) end
	if f.Magnitude < 0.01 then f = n:Cross(Vector3.zAxis) end
	f = f.Unit
	local r = f:Cross(n)
	local move = (f * fi + r * ri) * hum.WalkSpeed
	local moving = move.Magnitude > 0.1
	local moveDir = moving and move.Unit or nil

	local vel = Vector3.zero
	if W.attached and W.trans then
		-- Rounding a corner: glide to the point on the new surface instead of falling off the old one.
		local t = W.trans
		local d = t.target - pos
		n = t.normal
		if d.Magnitude < 0.6 or now > t.untilT then W.trans = nil end
		W.bv.MaxForce = Vector3.new(1, 1, 1) * 1e9
		W.bv.Velocity = d.Magnitude > 0.01 and d.Unit * math.min(d.Magnitude * 12, 60) or Vector3.zero
	elseif W.attached then
		local hit = wallProbe(pos, -n * (hover + 3))
		local dir = moveDir or W.lastMove
		local rounded = false
		if moveDir then
			-- Inner corner: a surface in front of us becomes the new floor.
			local ahead = wallProbe(pos, moveDir * (hover + 1.5))
			if ahead and ahead.Normal:Dot(n) < 0.7 then
				n = ahead.Normal
				hit = wallProbe(pos, -n * (hover + 3))
			end
		end
		if not hit and dir then
			-- Outer corner (edge of the wall / top of a block): start above the edge, inside the old surface's footprint,
			-- and cast back toward where we came from to land on the face the edge turns into.
			local len = hover * 2.4 + move.Magnitude * dt * 2
			local c = wallProbe(pos + dir * hover * 1.2 - n * (hover + 0.5), -dir * len)
			if c and c.Normal:Dot(n) < 0.7 then
				W.trans = { target = c.Position + c.Normal * hover, normal = c.Normal, untilT = now + 0.4 }
				n = c.Normal
				rounded = true
				W.bv.MaxForce = Vector3.new(1, 1, 1) * 1e9
				W.bv.Velocity = Vector3.zero
			end
		end
		if rounded then
			-- handled above
		elseif hit then
			if hit.Normal:Dot(n) > 0.7 then n = n:Lerp(hit.Normal, 0.3).Unit end
			local dist = (hit.Position - pos):Dot(-n)
			vel = move + (-n) * math.clamp((dist - hover) * 12, -40, 40)
			W.bv.MaxForce = Vector3.new(1, 1, 1) * 1e9
			W.bv.Velocity = vel
		else
			W.attached = false
			W.bv.MaxForce = Vector3.zero
		end
	else
		W.bv.MaxForce = Vector3.zero
		-- Airborne: ease the up direction back to world up and look for something to land on.
		n = n:Lerp(Vector3.yAxis, 0.1)
		n = n.Magnitude > 0.01 and n.Unit or Vector3.yAxis
		if now >= W.detachUntil then
			local v = root.AssemblyLinearVelocity
			local hit = wallProbe(pos, -n * (hover + 1.5)) or wallProbe(pos, Vector3.new(0, -(hover + 1.5), 0))
				or (v.Magnitude > 5 and wallProbe(pos, v.Unit * (hover + 1.5)) or nil)
			if hit then n = hit.Normal; W.attached = true end
		end
	end
	W.normal = n

	-- Orientation: up = surface normal, facing the walking direction (or the last one).
	if moveDir then W.look = moveDir; W.lastMove = moveDir end
	local lk = W.look or f
	lk = lk - n * lk:Dot(n)
	if lk.Magnitude < 0.01 then lk = f end
	local back = -lk.Unit
	-- Turn smoothly instead of snapping, like a normal humanoid.
	local target = CFrame.fromMatrix(pos, n:Cross(back), n, back)
	W.cf = W.cf or target
	W.cf = W.cf:Lerp(target, 1 - math.exp(-14 * dt))
	W.bg.CFrame = CFrame.new(pos) * W.cf.Rotation
	WallWalk.UpdateAnim(moving and move.Magnitude or 0, W.attached)
end

function WallWalk.Jump()
	local W = WallWalk
	if not (W.on and W.attached) then return end
	local root, hum = getRoot(), getHum()
	if not (root and hum) then return end
	local jp = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * Workspace.Gravity * hum.JumpHeight)
	W.attached, W.trans = false, nil
	W.detachUntil = os.clock() + 0.3
	if W.bv then W.bv.MaxForce = Vector3.zero end
	root.AssemblyLinearVelocity = root.AssemblyLinearVelocity + W.normal * jp
end

function WallWalk.Set(on)
	on = on and true or false
	if on == WallWalk.on then return end
	WallWalk.on = on
	if on then
		WallWalk.params = RaycastParams.new()
		WallWalk.params.FilterType = Enum.RaycastFilterType.Exclude
		WallWalk.params.IgnoreWater = true
		WallWalk.params.RespectCanCollide = true
		WallWalk.normal, WallWalk.attached, WallWalk.look, WallWalk.filterT, WallWalk.cf = Vector3.yAxis, false, nil, 0, nil
		WallWalk.trans, WallWalk.lastMove = nil, nil
		Loop.Add("WallWalk", WallWalk.Step)
		WallWalk.jumpConn = UserInputService.JumpRequest:Connect(WallWalk.Jump)
	else
		Loop.Remove("WallWalk")
		if WallWalk.jumpConn then WallWalk.jumpConn:Disconnect(); WallWalk.jumpConn = nil end
		WallWalk.Destroy()
		WallWalk.Teardown()
		local root = getRoot()
		if root then
			-- Stand the character back up, keeping the direction it was facing.
			local lv = root.CFrame.LookVector
			local flat = Vector3.new(lv.X, 0, lv.Z)
			if flat.Magnitude > 0.01 then root.CFrame = CFrame.lookAt(root.Position, root.Position + flat) end
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

-- Fling -------------------------------------------------------------------
local Fling = { mode = nil, session = 0, target = nil, origin = nil }

local function flingTargets()
	if Fling.mode == "target" then
		local p = Fling.target and Players:FindFirstChild(Fling.target)
		return p and { p } or {}
	end
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then list[#list + 1] = p end end
	return list
end

function Fling.Stop()
	if not Fling.mode then return end
	Fling.mode = nil
	Fling.session += 1
	local root = getRoot()
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if Fling.origin then root.CFrame = Fling.origin end
	end
	Fling.origin = nil
end

function Fling.SetMode(mode)
	if Fling.mode == mode then return end
	Fling.Stop()
	if not mode then return end
	Fling.mode = mode
	Fling.session += 1
	local sid = Fling.session
	local r0 = getRoot()
	Fling.origin = r0 and r0.CFrame
	task.spawn(function()
		while Fling.session == sid and Fling.mode do
			local targets = flingTargets()
			if #targets == 0 then task.wait(0.5) end
			for _, plr in ipairs(targets) do
				if Fling.session ~= sid then break end
				local tchar = plr.Character
				local troot = tchar and tchar:FindFirstChild("HumanoidRootPart")
				local thum = tchar and tchar:FindFirstChildOfClass("Humanoid")
				if troot and thum and thum.Health > 0 then
					local t0 = os.clock()
					while Fling.session == sid and os.clock() - t0 < 0.6 do
						local root = getRoot()
						if not root or not troot.Parent then break end
						if troot.AssemblyLinearVelocity.Magnitude > 300 then break end
						root.CFrame = troot.CFrame
						root.AssemblyAngularVelocity = Vector3.new(0, 1e5, 0)
						root.AssemblyLinearVelocity = Vector3.new(1e5, 1e5, 1e5)
						RunService.Heartbeat:Wait()
					end
					local root = getRoot()
					if root then
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
					end
				end
			end
			task.wait()
		end
	end)
end

-- Walk Fling (touch fling) --------------------------------------------------
-- Each frame the root part gets a huge velocity for the replication step and its real velocity
-- back before rendering/physics, so you keep normal control and players who touch you are flung.
local WalkFling = { on = false, session = 0, power = 1e4, root = nil, savedProps = nil }

local function walkFlingRestoreRoot()
	local r = WalkFling.root
	if r and r.Parent then pcall(function() r.CustomPhysicalProperties = WalkFling.savedProps end) end
	WalkFling.root = nil
	WalkFling.savedProps = nil
end

function WalkFling.Start()
	if WalkFling.on then return end
	WalkFling.on = true
	WalkFling.session += 1
	local sid = WalkFling.session
	task.spawn(function()
		local sign = 0.1
		while WalkFling.on and WalkFling.session == sid do
			RunService.Heartbeat:Wait()
			local root = getRoot()
			if root and root.Parent then
				if WalkFling.root ~= root then
					walkFlingRestoreRoot()
					WalkFling.root = root
					WalkFling.savedProps = root.CustomPhysicalProperties
					root.CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5)
				end
				local vel = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = vel * WalkFling.power + Vector3.new(0, WalkFling.power, 0)
				RunService.RenderStepped:Wait()
				if root.Parent then root.AssemblyLinearVelocity = vel end
				RunService.Stepped:Wait()
				if root.Parent then
					root.AssemblyLinearVelocity = vel + Vector3.new(0, sign, 0)
					sign = -sign
				end
			end
		end
	end)
end

function WalkFling.Stop()
	if not WalkFling.on then return end
	WalkFling.on = false
	WalkFling.session += 1
	walkFlingRestoreRoot()
end

-- Anti Fling ------------------------------------------------------------------
-- Layer 1: other players' character parts stop colliding with you (client-side only), so a
--          touch/walk fling has no contact to push you with.
-- Layer 2: your root's velocity is watched; an implausible spike is zeroed and your last
--          safe position is restored (catches flings through parts, constraints or anything else).
-- Thresholds are uncalibrated starting values, tune them in the game.
local AntiFling = {
	on = false, jan = nil, parts = {}, orig = {}, lastSafe = nil, root = nil, hits = 0, lastNotify = 0,
	maxSpeed = 100, maxUp = 120, maxSpin = 60,
}

local function antiFlingGuard()
	local root = getRoot()
	if not root then AntiFling.lastSafe, AntiFling.root = nil, nil; return end
	if root ~= AntiFling.root then AntiFling.root = root; AntiFling.lastSafe = nil end
	-- Your own flings create these spikes on purpose.
	if Fling.mode or WalkFling.on then AntiFling.lastSafe = nil; return end

	local lin, ang = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	local speedLimit, upLimit = AntiFling.maxSpeed, AntiFling.maxUp
	if Loop.fns.Walk then speedLimit = math.max(speedLimit, Move.Walk.value * 1.5) end
	if Loop.fns.Jump then upLimit = math.max(upLimit, Move.Jump.value * 1.5 + 50) end
	if Loop.fns.Fly then
		speedLimit = math.max(speedLimit, Move.Fly.speed * 1.5 + 20)
		upLimit = math.max(upLimit, Move.Fly.speed * 1.5 + 20)
	end
	local horizontal = Vector3.new(lin.X, 0, lin.Z).Magnitude
	local isNaN = lin.X ~= lin.X or lin.Y ~= lin.Y or lin.Z ~= lin.Z or ang.X ~= ang.X or ang.Y ~= ang.Y or ang.Z ~= ang.Z
	local spinning = Loop.fns.Spin ~= nil
	local bad = isNaN or horizontal > speedLimit or lin.Y > upLimit or (not spinning and ang.Magnitude > AntiFling.maxSpin)

	if bad then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if AntiFling.lastSafe then root.CFrame = AntiFling.lastSafe end
		AntiFling.hits += 1
		if os.clock() - AntiFling.lastNotify > 3 then
			AntiFling.lastNotify = os.clock()
			Notify("Anti Fling", "Fling blocked (" .. AntiFling.hits .. " total)", 2)
		end
	else
		AntiFling.lastSafe = root.CFrame
	end
end

function AntiFling.Start()
	if AntiFling.on then return end
	AntiFling.on = true
	AntiFling.parts, AntiFling.orig = {}, {}
	AntiFling.lastSafe, AntiFling.root = nil, nil
	local jan = Janitor.new()
	AntiFling.jan = jan

	local function addPart(part)
		if part:IsA("BasePart") and not AntiFling.parts[part] then
			AntiFling.parts[part] = true
			AntiFling.orig[part] = part.CanCollide
		end
	end
	local function watchChar(char)
		for _, d in ipairs(char:GetDescendants()) do addPart(d) end
		jan:Add(char.DescendantAdded:Connect(addPart))
	end
	local function watchPlayer(plr)
		if plr == LocalPlayer then return end
		if plr.Character then watchChar(plr.Character) end
		jan:Add(plr.CharacterAdded:Connect(watchChar))
	end
	for _, plr in ipairs(Players:GetPlayers()) do watchPlayer(plr) end
	jan:Add(Players.PlayerAdded:Connect(watchPlayer))

	-- Roblox re-enables character collisions every physics step, so this runs on every Stepped.
	jan:Add(RunService.Stepped:Connect(function()
		for part in pairs(AntiFling.parts) do
			if part.Parent then
				if part.CanCollide then part.CanCollide = false end
			else
				AntiFling.parts[part] = nil
				AntiFling.orig[part] = nil
			end
		end
	end))
	jan:Add(RunService.Heartbeat:Connect(function()
		local ok, err = pcall(antiFlingGuard)
		if not ok then warn("[JestHUB] anti fling guard: " .. tostring(err)) end
	end))
end

function AntiFling.Stop()
	if not AntiFling.on then return end
	AntiFling.on = false
	if AntiFling.jan then AntiFling.jan:Clean(); AntiFling.jan = nil end
	for part, was in pairs(AntiFling.orig) do
		if part.Parent then pcall(function() part.CanCollide = was end) end
	end
	AntiFling.parts, AntiFling.orig = {}, {}
	AntiFling.lastSafe, AntiFling.root = nil, nil
end

-- Performance: Disable 3D Render (AFK) and Low Graphic ---------------------
-- Everything here is client-side. Every change is recorded first and undone when the toggle goes off or the script unloads.
local Render3D = { on = false }

-- Returns true when the requested state is active afterwards.
function Render3D.Set(on)
	on = on and true or false
	if on == Render3D.on then return true end
	if on then
		if not pcall(function() RunService:Set3dRenderingEnabled(false) end) then return false end
		Render3D.on = true
		UI.SetLite("Render3D", true)
	else
		Render3D.on = false
		pcall(function() RunService:Set3dRenderingEnabled(true) end)
		UI.SetLite("Render3D", false)
	end
	return true
end

local LG_OFF_PROP = { -- class -> property that must be false to switch the effect off
	Fire = "Enabled", Smoke = "Enabled", Sparkles = "Enabled", Trail = "Enabled", Beam = "Enabled", Clouds = "Enabled",
	PointLight = "Enabled", SpotLight = "Enabled", SurfaceLight = "Enabled",
	Explosion = "Visible", ForceField = "Visible",
	Highlight = "Enabled", BillboardGui = "Enabled", SurfaceGui = "Enabled",
}
-- Classes JestHUB itself creates inside the world (ESP): instances whose name starts with "Jest" are never touched.
local LG_OWN_CHECK = { Highlight = true, BillboardGui = true }
local LG_POST = {
	BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true, DepthOfFieldEffect = true,
	SunRaysEffect = true, ColorGradingEffect = true,
}
-- class -> properties that hold a texture / image id. They are cleared (freeing the image) and put back on undo.
-- This covers avatars (face decals, Shirt / Pants / ShirtGraphic, accessory mesh textures, PBR maps) and the whole map.
local LG_TEX = {
	Decal = { "Texture" }, Texture = { "Texture" },
	Shirt = { "ShirtTemplate" }, Pants = { "PantsTemplate" }, ShirtGraphic = { "Graphic" },
	CharacterMesh = { "BaseTextureId", "OverlayTextureId" },
	SpecialMesh = { "TextureId" },
	MeshPart = { "TextureID" },
	SurfaceAppearance = { "ColorMap", "NormalMap", "MetalnessMap", "RoughnessMap" },
	Sky = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "MoonTextureId", "SunTextureId" },
}
local LG_TEX_KEY = {} -- "Class.Property" strings, built once (used as keys for unsupported-property reports)
for cn, props in pairs(LG_TEX) do
	local keys = {}
	for i, name in ipairs(props) do keys[i] = cn .. "." .. name end
	LG_TEX_KEY[cn] = keys
end
local LG_ZERO_RANGE = NumberRange.new(0, 0)
local LG_ZERO_SIZE = NumberSequence.new(0)
local LG_PERFORMANCE = Enum.RenderFidelity.Performance
local LG_NO_NAMES = Enum.HumanoidDisplayDistanceType.None
local LG_BUDGET = 0.003        -- seconds of work per frame spent on the queue / restoring
local LG_BUDGET_BULK = 0.005   -- same, while a big backlog (first scan, huge spawns) is being worked off
local LG_SYNC_BUDGET = 0.004   -- seconds per frame in which new instances are handled the moment they appear
local LG_ENFORCE_PER_FRAME = 150
local LG_QUEUE_MAX = 60000

local LowGfx = {
	on = false, jan = nil, dropped = false, pushed = 0, sweepT = 0, syncUsed = 0, failed = {},
	queue = {}, qHead = 1, qTail = 0,
	track = {}, tracked = setmetatable({}, WEAK_K), cursor = 1,
	-- Originals live in weak tables: a destroyed instance never keeps data alive.
	orig = setmetatable({}, WEAK_K),      -- instance -> what is needed to undo the change
	texOrig = setmetatable({}, WEAK_K),   -- instance -> { property = original texture id }
	partState = setmetatable({}, WEAK_K), -- BasePart -> CastShadow (1 bit) + RenderFidelity value * 2
	partRefl = setmetatable({}, WEAK_K),  -- BasePart -> original Reflectance (only stored when it was not 0)
	acc = setmetatable({}, WEAK_K),       -- accessory handles hidden for other players
	globals = nil, restoreList = nil, restoreIdx = 1, restoreN = 0,
}

function LowGfx.OriginalGlobalShadows()
	local r = LowGfx.globals and LowGfx.globals["Lighting.GlobalShadows"]
	if r then return r.old end
	return nil
end

-- Static helpers so reading / writing a property does not allocate a closure per call.
local function lgIndex(obj, name) return obj[name] end
local function lgAssign(obj, name, value) obj[name] = value end

local function lgGet(obj, name)
	local ok, v = pcall(lgIndex, obj, name)
	if ok then return true, v end
	if gethiddenproperty then
		local ok2, v2 = pcall(gethiddenproperty, obj, name)
		if ok2 then return true, v2 end
	end
	return false
end

local function lgPut(obj, name, value)
	if pcall(lgAssign, obj, name, value) then return true end
	if sethiddenproperty and pcall(sethiddenproperty, obj, name, value) then return true end
	return false
end

-- A property that cannot be read or written on this client is reported once and skipped from then on.
local function lgFail(key)
	local LG = LowGfx
	if not LG.failed[key] then
		LG.failed[key] = true
		warn("[JestHUB] Low Graphic: cannot change " .. key .. " on this client/executor, skipped")
	end
end

local RobloxSettings = settings -- the Settings tab below uses the local name `settings`

local function lgEnum(enumName, itemName)
	local ok, v = pcall(function() return Enum[enumName][itemName] end)
	return ok and v or nil
end

local function lgTargets()
	local list = {
		{ "Lighting.GlobalShadows", Lighting, "GlobalShadows", false },
		{ "Lighting.ShadowSoftness", Lighting, "ShadowSoftness", 0 },
		{ "Lighting.EnvironmentSpecularScale", Lighting, "EnvironmentSpecularScale", 0 },
	}
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		list[#list + 1] = { "Terrain.WaterWaveSize", terrain, "WaterWaveSize", 0 }
		list[#list + 1] = { "Terrain.WaterWaveSpeed", terrain, "WaterWaveSpeed", 0 }
		list[#list + 1] = { "Terrain.WaterReflectance", terrain, "WaterReflectance", 0 }
		list[#list + 1] = { "Terrain.Decoration", terrain, "Decoration", false }
	end
	local okM, matService = pcall(function() return game:GetService("MaterialService") end)
	if okM and matService then list[#list + 1] = { "MaterialService.Use2022Materials", matService, "Use2022Materials", false } end
	local okR, rs = pcall(function() return RobloxSettings().Rendering end)
	if okR and rs then
		local q = lgEnum("QualityLevel", "Level01")
		if q then list[#list + 1] = { "Rendering.QualityLevel", rs, "QualityLevel", q } end
		local lod = lgEnum("MeshPartDetailLevel", "Level04")
		if lod then list[#list + 1] = { "Rendering.MeshPartDetailLevel", rs, "MeshPartDetailLevel", lod } end
	end
	return list
end

-- Global settings (lighting, terrain water/grass, render quality). Called on start and then once per second,
-- because the game or the Fullbright toggle may write some of these back. Returns total, list of unsupported names.
function LowGfx.ApplyGlobals()
	local LG = LowGfx
	LG.globals = LG.globals or {}
	local targets = lgTargets()
	local bad = {}
	for _, t in ipairs(targets) do
		local label, obj, name, value = t[1], t[2], t[3], t[4]
		local okGet, cur = lgGet(obj, name)
		if not okGet then
			bad[#bad + 1] = label
		else
			if not LG.globals[label] then LG.globals[label] = { obj = obj, name = name, old = cur } end
			if cur ~= value and not lgPut(obj, name, value) then bad[#bad + 1] = label end
		end
	end
	return #targets, bad
end

local function lgTrack(inst)
	local LG = LowGfx
	if not LG.tracked[inst] then
		LG.tracked[inst] = true
		LG.track[#LG.track + 1] = inst
	end
end

-- Clears every texture property of the instance that is not empty yet and remembers the original value.
-- Used both on first contact and when re-checking (a game that sets a texture again just gets it cleared again,
-- and the newest value is what an undo restores). Returns true when the instance has recorded originals.
local function lgTexApply(inst, cn)
	local LG = LowGfx
	local props, keys = LG_TEX[cn], LG_TEX_KEY[cn]
	local rec = LG.texOrig[inst]
	for i = 1, #props do
		local key = keys[i]
		if not LG.failed[key] then
			local name = props[i]
			local ok, cur = lgGet(inst, name)
			if not ok then
				lgFail(key)
			elseif cur ~= nil and cur ~= "" and cur ~= 0 then
				if lgPut(inst, name, type(cur) == "number" and 0 or "") then
					if not rec then rec = {}; LG.texOrig[inst] = rec end
					rec[name] = cur
				else
					lgFail(key)
				end
			end
		end
	end
	return rec ~= nil
end

local function lgPart(inst, cn)
	local LG = LowGfx
	if cn == "Terrain" then return end
	if LG.partState[inst] == nil then
		local hasFidelity = (cn == "MeshPart" or cn == "UnionOperation")
		local code = inst.CastShadow and 1 or 0
		if hasFidelity then code += inst.RenderFidelity.Value * 2 end
		LG.partState[inst] = code
		if inst.CastShadow then inst.CastShadow = false end
		if hasFidelity and inst.RenderFidelity ~= LG_PERFORMANCE then inst.RenderFidelity = LG_PERFORMANCE end
		local r = inst.Reflectance
		if r ~= 0 then LG.partRefl[inst] = r; inst.Reflectance = 0 end
		if cn == "MeshPart" and lgTexApply(inst, cn) then lgTrack(inst) end
	end
	-- Accessories of other players are not drawn (client-only transparency, no collision or physics change).
	local par = inst.Parent
	if par and par.ClassName == "Accessory" and not LG.acc[inst] and par.Parent ~= LocalPlayer.Character then
		LG.acc[inst] = true
		inst.LocalTransparencyModifier = 1
	end
end

local function lgApply(inst)
	local LG = LowGfx
	local cn = inst.ClassName
	local prop = LG_OFF_PROP[cn]
	if prop then
		if LG_OWN_CHECK[cn] and string.sub(inst.Name, 1, 4) == "Jest" then return end
		if inst[prop] then LG.orig[inst] = true; inst[prop] = false end
		lgTrack(inst)
	elseif cn == "ParticleEmitter" then
		if not LG.orig[inst] then
			LG.orig[inst] = { enabled = inst.Enabled, rate = inst.Rate, life = inst.Lifetime, size = inst.Size }
		end
		-- Emit() ignores Enabled, so lifetime and size are zeroed as well.
		inst.Enabled = false; inst.Rate = 0; inst.Lifetime = LG_ZERO_RANGE; inst.Size = LG_ZERO_SIZE
		lgTrack(inst)
	elseif cn == "Humanoid" then
		if LG.orig[inst] == nil then LG.orig[inst] = inst.DisplayDistanceType end
		inst.DisplayDistanceType = LG_NO_NAMES
	elseif cn == "Atmosphere" then
		if not LG.orig[inst] then LG.orig[inst] = { d = inst.Density, h = inst.Haze, g = inst.Glare } end
		inst.Density = 0; inst.Haze = 0; inst.Glare = 0
		lgTrack(inst)
	elseif cn == "Sky" then
		if not LG.orig[inst] then LG.orig[inst] = { s = inst.StarCount, c = inst.CelestialBodiesShown } end
		inst.StarCount = 0; inst.CelestialBodiesShown = false
		if lgTexApply(inst, cn) then lgTrack(inst) end
	elseif LG_POST[cn] then
		if inst.Enabled then LG.orig[inst] = true; inst.Enabled = false end
		lgTrack(inst)
	elseif LG_TEX[cn] and cn ~= "MeshPart" then
		if lgTexApply(inst, cn) then lgTrack(inst) end
	elseif inst:IsA("BasePart") then
		lgPart(inst, cn)
	end
end

-- Things the game may switch back on or re-texture (emitters, lights, post effects, atmosphere, textures, clothing)
-- are re-checked in slices.
local function lgEnforceOne(inst)
	local LG = LowGfx
	local cn = inst.ClassName
	local prop = LG_OFF_PROP[cn]
	if prop then
		if inst[prop] then LG.orig[inst] = true; inst[prop] = false end
	elseif cn == "ParticleEmitter" then
		if inst.Enabled then
			local o = LG.orig[inst]
			if type(o) == "table" then o.enabled = true end
			inst.Enabled = false
		end
		if inst.Rate ~= 0 then inst.Rate = 0 end
		if inst.Lifetime.Max ~= 0 then inst.Lifetime = LG_ZERO_RANGE end
	elseif cn == "Atmosphere" then
		if inst.Density ~= 0 then inst.Density = 0 end
	elseif LG_POST[cn] then
		if inst.Enabled then LG.orig[inst] = true; inst.Enabled = false end
	end
	if LG_TEX[cn] then lgTexApply(inst, cn) end
end

local function lgEnforce(count)
	local LG = LowGfx
	local tr = LG.track
	local n = #tr
	if n == 0 then return end
	local i = LG.cursor
	for _ = 1, math.min(count, n) do
		if i > n then i = 1 end
		local inst = tr[i]
		if inst.Parent then
			pcall(lgEnforceOne, inst)
			i += 1
		else
			LG.tracked[inst] = nil
			tr[i] = tr[n]; tr[n] = nil; n -= 1
		end
	end
	LG.cursor = i
end

-- Called for every instance that appears in Workspace or Lighting. It is handled right here, before the frame that
-- would draw it, as long as this frame's sync budget lasts; a burst bigger than that (a disaster spawning thousands of
-- parts) overflows into the queue, which is worked off on the following frames.
function LowGfx.Push(inst)
	local LG = LowGfx
	if not LG.on or not inst.Parent then return end
	if LG.syncUsed < LG_SYNC_BUDGET then
		local t0 = os.clock()
		pcall(lgApply, inst)
		LG.syncUsed += os.clock() - t0
		return
	end
	-- More new instances than the cap since the last scan: stop queueing, one rescan follows when the queue is empty.
	if LG.pushed >= LG_QUEUE_MAX then LG.dropped = true; return end
	LG.pushed += 1
	local t = LG.qTail + 1
	LG.qTail = t
	LG.queue[t] = inst
end

function LowGfx.Rescan()
	local list = Workspace:GetDescendants()
	local n = #list
	for _, d in ipairs(Lighting:GetDescendants()) do n += 1; list[n] = d end
	LowGfx.queue, LowGfx.qHead, LowGfx.qTail, LowGfx.dropped, LowGfx.pushed = list, 1, n, false, 0
end

-- Every avatar that is already in the game is processed completely and immediately (one short hitch when the toggle
-- goes on), so nobody keeps their clothes / face / accessories while the big scan is still running.
function LowGfx.ApplyCharacters()
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		if char then
			for _, d in ipairs(char:GetDescendants()) do pcall(lgApply, d) end
		end
	end
end

local function lgStep(dt)
	local LG = LowGfx
	LG.syncUsed = 0
	if LG.qHead <= LG.qTail then
		local q, head, tail = LG.queue, LG.qHead, LG.qTail
		local budget = (tail - head > 4000) and LG_BUDGET_BULK or LG_BUDGET
		local t0, n = os.clock(), 0
		while head <= tail do
			local inst = q[head]
			q[head] = nil
			head += 1
			if inst and inst.Parent then pcall(lgApply, inst) end
			n += 1
			if n % 24 == 0 and os.clock() - t0 > budget then break end
		end
		if head > tail then
			LG.queue, LG.qHead, LG.qTail, LG.pushed = {}, 1, 0, 0
			if LG.dropped then LG.Rescan() end
		else
			LG.qHead = head
		end
	end
	lgEnforce(LG_ENFORCE_PER_FRAME)
	LG.sweepT += dt
	if LG.sweepT >= 1 then LG.sweepT = 0; LG.ApplyGlobals() end
end

local function lgRestoreOne(inst)
	local LG = LowGfx
	local o = LG.orig[inst]
	if o ~= nil then
		LG.orig[inst] = nil
		if inst.Parent then
			local cn = inst.ClassName
			local prop = LG_OFF_PROP[cn]
			if prop then
				inst[prop] = true
			elseif cn == "ParticleEmitter" then
				inst.Lifetime = o.life; inst.Size = o.size; inst.Rate = o.rate; inst.Enabled = o.enabled
			elseif cn == "Humanoid" then
				inst.DisplayDistanceType = o
			elseif cn == "Atmosphere" then
				inst.Density = o.d; inst.Haze = o.h; inst.Glare = o.g
			elseif cn == "Sky" then
				inst.StarCount = o.s; inst.CelestialBodiesShown = o.c
			elseif LG_POST[cn] then
				inst.Enabled = true
			end
		end
	end
	local tex = LG.texOrig[inst]
	if tex ~= nil then
		LG.texOrig[inst] = nil
		if inst.Parent then
			for name, old in pairs(tex) do lgPut(inst, name, old) end
		end
	end
	local code = LG.partState[inst]
	if code ~= nil then
		LG.partState[inst] = nil
		if inst.Parent then
			local shadow = (code % 2 == 1)
			inst.CastShadow = shadow
			local cn = inst.ClassName
			if cn == "MeshPart" or cn == "UnionOperation" then
				inst.RenderFidelity = Enum.RenderFidelity:FromValue((code - (shadow and 1 or 0)) / 2)
			end
			local r = LG.partRefl[inst]
			if r then inst.Reflectance = r end
			if LG.acc[inst] then inst.LocalTransparencyModifier = 0 end
		end
		LG.partRefl[inst] = nil
		LG.acc[inst] = nil
	end
end

function LowGfx.RestoreStep(budget)
	local LG = LowGfx
	local list, i, n = LG.restoreList, LG.restoreIdx, LG.restoreN
	if not list then return end
	local t0, c = os.clock(), 0
	while i <= n do
		local inst = list[i]
		list[i] = nil
		i += 1
		if inst then pcall(lgRestoreOne, inst) end
		c += 1
		if c % 24 == 0 and os.clock() - t0 > budget then break end
	end
	if i > n then LG.restoreList = nil else LG.restoreIdx = i end
end

function LowGfx.FinishRestore()
	while LowGfx.restoreList do LowGfx.RestoreStep(math.huge) end
end

function LowGfx.Start()
	local LG = LowGfx
	if LG.on then return end
	LG.FinishRestore() -- a previous restore must be complete, otherwise recorded originals would be mistaken for applied changes
	LG.on = true
	LG.failed, LG.syncUsed = {}, 0
	local jan = Janitor.new()
	LG.jan = jan
	jan:Add(Workspace.DescendantAdded:Connect(LG.Push))
	jan:Add(Lighting.DescendantAdded:Connect(LG.Push))
	local total, bad = LG.ApplyGlobals()
	LG.ApplyCharacters()
	LG.Rescan()
	Loop.Add("LowGfx", lgStep)
	UI.SetLite("LowGfx", true)
	Notify("Low Graphic", string.format("Enabled: %d/%d global settings applied", total - #bad, total), 3.5)
	if #bad > 0 then
		warn("[JestHUB] Low Graphic: not supported by this executor/client: " .. table.concat(bad, ", "))
	end
end

-- sync = true restores everything before returning (used on unload); otherwise the restore is spread over a few frames.
function LowGfx.Stop(sync)
	local LG = LowGfx
	if not LG.on then return end
	LG.on = false
	Loop.Remove("LowGfx")
	if LG.jan then LG.jan:Clean(); LG.jan = nil end
	if LG.globals then
		for _, rec in pairs(LG.globals) do lgPut(rec.obj, rec.name, rec.old) end
		LG.globals = nil
	end
	local list, n, seen = {}, 0, {}
	for _, map in ipairs({ LG.orig, LG.texOrig, LG.partState }) do
		for inst in pairs(map) do
			if not seen[inst] then seen[inst] = true; n += 1; list[n] = inst end
		end
	end
	LG.restoreList, LG.restoreIdx, LG.restoreN = list, 1, n
	LG.queue, LG.qHead, LG.qTail, LG.dropped, LG.pushed = {}, 1, 0, false, 0
	LG.track, LG.tracked, LG.cursor = {}, setmetatable({}, WEAK_K), 1
	UI.SetLite("LowGfx", false)
	if sync then
		LG.FinishRestore()
	else
		task.spawn(function()
			while LG.restoreList do
				LG.RestoreStep(LG_BUDGET * 1.5)
				if LG.restoreList then RunService.Heartbeat:Wait() end
			end
		end)
	end
end

-- Visuals -----------------------------------------------------------------
local ESP = { entries = {}, acc = 0 }
local function clearEntry(e)
	if not e then return end
	pcall(function() e.hl:Destroy() end)
	pcall(function() e.bb:Destroy() end)
end
function ESP.Start()
	Loop.Add("ESP", function(dt)
		if Render3D.on then return end -- nothing is drawn while 3D rendering is off
		ESP.acc += dt
		if ESP.acc < 0.25 then return end
		ESP.acc = 0
		local myRoot = getRoot()
		local alive = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer then
				alive[p] = true
				local c = p.Character
				local root = c and c:FindFirstChild("HumanoidRootPart")
				local head = c and c:FindFirstChild("Head")
				local e = ESP.entries[p]
				if c and root and head then
					if not e or e.char ~= c or not e.hl.Parent then
						clearEntry(e)
						local hl = create("Highlight", {
							Name = "JestHUB_ESP", FillColor = Theme.Accent, FillTransparency = 0.6, OutlineColor = Color3.new(1, 1, 1),
							DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Parent = c,
						})
						local bb = create("BillboardGui", {
							Name = "JestHUB_ESP", Size = UDim2.fromOffset(160, 26), StudsOffset = Vector3.new(0, 3, 0), AlwaysOnTop = true,
							Adornee = head, Parent = head,
						})
						local lbl = label { Text = p.DisplayName, Font = FONT.Bold, TextSize = 13, TextColor3 = Theme.Accent,
							TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = bb }
						lbl.TextStrokeTransparency = 0.4
						e = { char = c, hl = hl, bb = bb, lbl = lbl }
						ESP.entries[p] = e
					end
					local dist = myRoot and math.floor((root.Position - myRoot.Position).Magnitude) or 0
					if e.dist ~= dist then
						e.dist = dist
						e.lbl.Text = string.format("%s [%dm]", p.DisplayName, dist)
					end
				elseif e then
					clearEntry(e); ESP.entries[p] = nil
				end
			end
		end
		for p, e in pairs(ESP.entries) do
			if not alive[p] then clearEntry(e); ESP.entries[p] = nil end
		end
	end)
end
function ESP.Stop()
	Loop.Remove("ESP")
	for p, e in pairs(ESP.entries) do clearEntry(e); ESP.entries[p] = nil end
end

local Bright = { saved = nil, atmo = {} }
function Bright.Start()
	if Bright.saved then return end
	Bright.saved = {
		Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd,
		GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
	}
	local gs = LowGfx.OriginalGlobalShadows()
	if gs ~= nil then Bright.saved.GlobalShadows = gs end
	for _, a in ipairs(Lighting:GetChildren()) do
		if a:IsA("Atmosphere") then
			local o = LowGfx.orig[a]
			Bright.atmo[a] = (type(o) == "table" and o.d) or a.Density
		end
	end
	Loop.Add("Fullbright", function()
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 1e6
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(178, 178, 178)
		Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
		for a in pairs(Bright.atmo) do if a.Parent then a.Density = 0 end end
	end)
end
function Bright.Stop()
	Loop.Remove("Fullbright")
	if Bright.saved then
		for k, v in pairs(Bright.saved) do pcall(function() Lighting[k] = v end) end
		for a, d in pairs(Bright.atmo) do if a.Parent then a.Density = d end end
	end
	Bright.saved = nil
	Bright.atmo = {}
end

local Fov = { value = 90, conn = nil }
function Fov.Set(on)
	if on then
		if Fov.conn then return end
		Fov.conn = RunService.RenderStepped:Connect(function()
			local cam = Workspace.CurrentCamera
			if cam then cam.FieldOfView = Fov.value end
		end)
	elseif Fov.conn then
		Fov.conn:Disconnect(); Fov.conn = nil
		local cam = Workspace.CurrentCamera
		if cam then cam.FieldOfView = 70 end
	end
end

-- Animations --------------------------------------------------------------
local PackOrder = { "Superhero", "Elder", "Ninja", "Robot", "Toy", "Old School", "Zombie" }
-- All IDs below are copied from the original JestHUB script.
local Packs = {
	["Superhero"] = { Idle1 = 616111295, Idle2 = 616113536, Run = 616117076, Jump = 616115533, Fall = 616108001, Climb = 616104706 },
	["Elder"]     = { Idle1 = 845397899, Idle2 = 845400520, Run = 845386501, Jump = 845386501, Fall = 845396048, Climb = 845392038 },
	["Ninja"]     = { Idle1 = 656117400, Idle2 = 656118341, Run = 656118852, Jump = 656117878, Fall = 656115606, Climb = 656114359 },
	["Robot"]     = { Idle1 = 616088211, Idle2 = 616089559, Run = 616091570, Jump = 616090535, Fall = 616087089, Climb = 616086039 },
	["Toy"]       = { Idle1 = 782841498, Idle2 = 782845736, Run = 782842708, Jump = 782847020, Fall = 782846423, Climb = 782846423 },
	["Old School"] = { Idle1 = 5319828216, Idle2 = 5319831086, Run = 5319847204, Jump = 5319841935, Fall = 5319839762, Climb = 5319816685 },
	["Zombie"]    = { Idle1 = 10921344533, Idle2 = 10921345304, Run = 616163682, Jump = 10921351278, Fall = 10921350320, Climb = 10921343576 },
}
local Slots = {
	Idle  = { { "idle", "Animation1", "Idle1" }, { "idle", "Animation2", "Idle2" } },
	Run   = { { "run", "RunAnim", "Run" }, { "walk", "WalkAnim", "Run" } },
	Jump  = { { "jump", "JumpAnim", "Jump" } },
	Fall  = { { "fall", "FallAnim", "Fall" } },
	Climb = { { "climb", "ClimbAnim", "Climb" } },
}
local SlotOrder = { "Idle", "Run", "Jump", "Fall", "Climb" }

local Anim = { selection = { Idle = "Default", Run = "Default", Jump = "Default", Fall = "Default", Climb = "Default" }, originals = setmetatable({}, { __mode = "k" }), busy = false }

function Anim.AnyCustom()
	for _, s in pairs(Anim.selection) do if s ~= "Default" then return true end end
	return false
end

function Anim.Apply()
	if Anim.busy then return end
	local char = LocalPlayer.Character
	local animate = char and char:FindFirstChild("Animate")
	if not animate then return end
	Anim.busy = true
	for slot, targets in pairs(Slots) do
		local pack = Packs[Anim.selection[slot]]
		for _, t in ipairs(targets) do
			local folder = animate:FindFirstChild(t[1])
			local a = folder and folder:FindFirstChild(t[2])
			if a and a:IsA("Animation") then
				if not Anim.originals[a] then Anim.originals[a] = a.AnimationId end
				a.AnimationId = pack and (ANIM_ID_PREFIX .. pack[t[3]]) or Anim.originals[a]
			end
		end
	end
	-- Reload the Animate script so the new IDs are picked up immediately.
	animate.Disabled = true
	local hum = getHum()
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do tr:Stop(0) end
	end
	task.wait()
	animate.Disabled = false
	Anim.busy = false
end

Root:Add(LocalPlayer.CharacterAdded:Connect(function(char)
	if not Anim.AnyCustom() then return end
	task.spawn(function()
		if char:WaitForChild("Animate", 10) then
			task.wait(0.8)
			Anim.Apply()
		end
	end)
end))

--------------------------------------------------------------------------------
-- UI library
--------------------------------------------------------------------------------
local WIN_W, WIN_H, SIDE_W, TOP_H = 660, 430, 160, 46
local ROW_W = WIN_W - SIDE_W - 14 - 20 -- usable row width inside a page

local Page = {}
Page.__index = Page

function Page:_next() self.order += 1; return self.order end

function Page:_row(height)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Theme.Elevated, BorderSizePixel = 0,
		ClipsDescendants = true, LayoutOrder = self:_next(), Parent = self.Scroll,
	}, { corner(8) })
	local st = create("UIStroke", { Color = Theme.Stroke, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = row })
	return row, st
end

local function hoverFx(btn, row, st)
	btn.MouseEnter:Connect(function()
		tw(st, 0.15, { Color = Theme.StrokeHover })
		tw(row, 0.15, { BackgroundColor3 = Theme.Hover })
	end)
	btn.MouseLeave:Connect(function()
		tw(st, 0.2, { Color = Theme.Stroke })
		tw(row, 0.2, { BackgroundColor3 = Theme.Elevated })
	end)
end

local function ripple(row)
	if Lite.on then return end
	local scale = (UI.scaleObj and UI.scaleObj.Scale) or 1
	local m = UserInputService:GetMouseLocation()
	local x = math.clamp((m.X - row.AbsolutePosition.X) / scale, 0, row.AbsoluteSize.X / scale)
	local y = math.clamp((m.Y - row.AbsolutePosition.Y) / scale, 0, row.AbsoluteSize.Y / scale)
	local c = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Theme.Accent, BackgroundTransparency = 0.65, BorderSizePixel = 0, ZIndex = 1, Parent = row,
	}, { pill() })
	tw(c, 0.45, { Size = UDim2.fromOffset(460, 460), BackgroundTransparency = 1 })
	task.delay(0.5, function() pcall(function() c:Destroy() end) end)
end

function Page:Section(name)
	local f = create("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = self:_next(), Parent = self.Scroll })
	create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 2), Size = UDim2.fromOffset(3, 12),
		BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = f,
	}, { pill() })
	label { Text = string.upper(name), Font = FONT.Bold, TextSize = 11, TextColor3 = Theme.Muted,
		Position = UDim2.fromOffset(12, 2), Size = UDim2.new(1, -12, 1, 0), Parent = f }
end

local LabelRows = {}
local function relayoutLabels()
	local w = (UI.winW or WIN_W) - SIDE_W - 14 - 20 - 28
	for _, e in ipairs(LabelRows) do
		if e.row.Parent then
			local h = TextService:GetTextSize(e.text, 12, FONT.Regular, Vector2.new(math.max(w, 50), 10000)).Y
			e.body.Size = UDim2.new(1, -28, 0, h)
			e.row.Size = UDim2.new(1, 0, 0, math.max(46, 34 + h))
		end
	end
end

function Page:Label(o)
	local textH = TextService:GetTextSize(o.Text or "", 12, FONT.Regular, Vector2.new(ROW_W - 28, 10000)).Y
	local row = self:_row(math.max(46, 34 + textH))
	label { Text = o.Title or "", Font = FONT.Bold, TextSize = 13, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 18), Parent = row }
	local body = label { Text = o.Text or "", Font = FONT.Regular, TextSize = 12, TextColor3 = Theme.Muted, TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(14, 28), Size = UDim2.new(1, -28, 0, textH), Parent = row }
	LabelRows[#LabelRows + 1] = { row = row, body = body, text = o.Text or "" }
end

function Page:Hero(title, subtitle)
	local row = create("Frame", { Size = UDim2.new(1, 0, 0, 92), BackgroundColor3 = Theme.Elevated, BorderSizePixel = 0,
		ClipsDescendants = true, LayoutOrder = self:_next(), Parent = self.Scroll }, { corner(12) })
	create("UIStroke", { Color = Theme.StrokeHover, Thickness = 1, Parent = row })
	create("UIGradient", { Rotation = 20, Color = ColorSequence.new(Color3.fromRGB(58, 44, 0), Color3.fromRGB(16, 16, 19)), Parent = row })
	label { Text = title, Font = FONT.Black, TextSize = 22, Position = UDim2.fromOffset(18, 16), Size = UDim2.new(1, -110, 0, 28), Parent = row }
	label { Text = subtitle, Font = FONT.Regular, TextSize = 12, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(18, 46), Size = UDim2.new(1, -110, 0, 18), Parent = row }
	local tag = create("Frame", { Position = UDim2.fromOffset(18, 66), Size = UDim2.fromOffset(78, 18), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = row }, { pill() })
	label { Text = "ACTIVE", Font = FONT.Black, TextSize = 10, TextColor3 = Theme.Bg, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = tag }
	brandImage({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(68, 68), Parent = row }, 34)
end

function Page:Stats(names)
	local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, LayoutOrder = self:_next(), Parent = self.Scroll }, {
		create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local values = {}
	for i, name in ipairs(names) do
		local tile = create("Frame", { Size = UDim2.new(1 / #names, -8 * (#names - 1) / #names, 1, 0), BackgroundColor3 = Theme.Elevated,
			BorderSizePixel = 0, LayoutOrder = i, Parent = holder }, { corner(8), create("UIStroke", { Color = Theme.Stroke, Thickness = 1 }) })
		label { Text = string.upper(name), Font = FONT.Bold, TextSize = 10, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 14), Parent = tile }
		values[name] = label { Text = "-", Font = FONT.Black, TextSize = 20, TextColor3 = Theme.Accent, Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -24, 0, 26), Parent = tile }
	end
	return values
end

function Page:Button(o)
	local hasDesc = o.Desc and o.Desc ~= ""
	local row, st = self:_row(hasDesc and 52 or 42)
	label { Text = o.Name, TextSize = 14, Position = UDim2.fromOffset(14, hasDesc and 9 or 0), Size = UDim2.new(1, -60, 0, hasDesc and 18 or 42), Parent = row }
	if hasDesc then
		label { Text = o.Desc, Font = FONT.Regular, TextSize = 11, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(14, 28), Size = UDim2.new(1, -60, 0, 16), Parent = row }
	end
	local arrow = label { Text = "›", Font = FONT.Bold, TextSize = 22, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, -1), Size = UDim2.fromOffset(24, 30), Parent = row }
	local btn = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	hoverFx(btn, row, st)
	btn.MouseEnter:Connect(function() tw(arrow, 0.15, { TextColor3 = Theme.Accent, Position = UDim2.new(1, -6, 0.5, -1) }) end)
	btn.MouseLeave:Connect(function() tw(arrow, 0.2, { TextColor3 = Theme.Muted, Position = UDim2.new(1, -10, 0.5, -1) }) end)
	btn.MouseButton1Click:Connect(function()
		ripple(row)
		safe(o.Callback)
	end)
	return row
end

function Page:Toggle(o)
	local hasDesc = o.Desc and o.Desc ~= ""
	local row, st = self:_row(hasDesc and 52 or 42)
	label { Text = o.Name, TextSize = 14, Position = UDim2.fromOffset(14, hasDesc and 9 or 0), Size = UDim2.new(1, -80, 0, hasDesc and 18 or 42), Parent = row }
	if hasDesc then
		label { Text = o.Desc, Font = FONT.Regular, TextSize = 11, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(14, 28), Size = UDim2.new(1, -80, 0, 16), Parent = row }
	end
	local track = create("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(42, 22),
		BackgroundColor3 = Theme.Track, BorderSizePixel = 0, Parent = row }, { pill() })
	local knob = create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Theme.Muted, BorderSizePixel = 0, Parent = track }, { pill() })
	local btn = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	hoverFx(btn, row, st)

	local obj = { Value = o.Default and true or false }
	local function render(instant)
		local t = instant and 0 or 0.2
		tw(track, t, { BackgroundColor3 = obj.Value and Theme.Accent or Theme.Track })
		tw(knob, t, {
			Position = obj.Value and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = obj.Value and Theme.Bg or Theme.Muted,
		}, Enum.EasingStyle.Back)
	end
	function obj:Set(v, silent)
		v = v and true or false
		if v == self.Value then return end
		self.Value = v
		render()
		if not silent then safe(o.Callback, v) end
	end
	function obj:Get() return self.Value end
	btn.MouseButton1Click:Connect(function() obj:Set(not obj.Value) end)
	render(true)
	if obj.Value then safe(o.Callback, true) end
	return obj
end

function Page:Slider(o)
	local row, st = self:_row(58)
	local min, max, step = o.Min, o.Max, o.Step or 1
	local suffix = o.Suffix or ""
	label { Text = o.Name, TextSize = 14, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -110, 0, 18), Parent = row }
	local valLbl = label { Text = "", Font = FONT.Bold, TextSize = 13, TextColor3 = Theme.Accent, TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 8), Size = UDim2.fromOffset(90, 18), Parent = row }
	local track = create("Frame", { Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -28, 0, 6), BackgroundColor3 = Theme.Track, BorderSizePixel = 0, Parent = row }, { pill() })
	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = track }, { pill() })
	local knob = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = track }, { pill(), create("UIStroke", { Color = Theme.Accent, Thickness = 2 }) })
	local hit = create("TextButton", { Position = UDim2.fromOffset(8, 28), Size = UDim2.new(1, -16, 0, 26), BackgroundTransparency = 1, Text = "", ZIndex = 4, Parent = row })
	hoverFx(hit, row, st)

	local obj = { Value = nil }
	local function fmt(v)
		if step < 1 then return string.format("%.2f", v) .. suffix end
		return tostring(math.floor(v + 0.5)) .. suffix
	end
	function obj:Set(v, silent)
		v = math.clamp(v, min, max)
		v = min + math.floor((v - min) / step + 0.5) * step
		v = math.clamp(v, min, max)
		local changed = v ~= self.Value
		self.Value = v
		local a = (v - min) / (max - min)
		tw(fill, 0.08, { Size = UDim2.fromScale(a, 1) })
		tw(knob, 0.08, { Position = UDim2.fromScale(a, 0.5) })
		valLbl.Text = fmt(v)
		if changed and not silent then safe(o.Callback, v) end
	end
	function obj:Get() return self.Value end

	local dragging = false
	local function fromX(x)
		local a = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		obj:Set(min + a * (max - min))
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			self.Scroll.ScrollingEnabled = false
			tw(knob, 0.12, { Size = UDim2.fromOffset(18, 18) })
			fromX(input.Position.X)
		end
	end)
	Root:Add(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end))
	Root:Add(UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			self.Scroll.ScrollingEnabled = true
			tw(knob, 0.15, { Size = UDim2.fromOffset(14, 14) })
		end
	end))
	obj:Set(o.Default or min, true)
	return obj
end

function Page:Dropdown(o)
	local HEAD = 42
	local row, st = self:_row(HEAD)
	label { Text = o.Name, TextSize = 14, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.5, -14, 0, HEAD), Parent = row }
	local valueLbl = label { Text = "", TextSize = 13, TextColor3 = Theme.Accent, TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -36, 0, 0), Size = UDim2.new(0.5, -44, 0, HEAD), Parent = row }
	-- Chevron drawn from two bars: the down-arrow glyph is missing from the Gotham font and shows as a box.
	local chev = create("Frame", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(22, HEAD),
		BackgroundTransparency = 1, BorderSizePixel = 0, Parent = row,
	})
	for _, d in ipairs({ { 45, -3 }, { -45, 3 } }) do
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, d[2], 0.5, 1), Size = UDim2.fromOffset(9, 2),
			Rotation = d[1], BackgroundColor3 = Theme.Muted, BorderSizePixel = 0, Parent = chev,
		}, { pill() })
	end
	local head = create("TextButton", { Size = UDim2.new(1, 0, 0, HEAD), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
	hoverFx(head, row, st)
	local list = create("ScrollingFrame", {
		Position = UDim2.new(0, 8, 0, HEAD + 2), Size = UDim2.new(1, -16, 0, 0), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0,
		ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Accent, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true, Parent = row,
	}, { corner(6), create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }), pad(3, 3, 3, 3) })

	local obj = { Value = nil, Options = {}, Opened = false }
	local buttons = {}
	local function listH() return math.min(#obj.Options * 30 + 6, 156) end
	local function resize()
		tw(row, 0.22, { Size = UDim2.new(1, 0, 0, obj.Opened and (HEAD + 2 + listH() + 8) or HEAD) })
		tw(list, 0.22, { Size = UDim2.new(1, -16, 0, obj.Opened and listH() or 0) })
		tw(chev, 0.22, { Rotation = obj.Opened and 180 or 0 })
	end
	local function recolor()
		for opt, b in pairs(buttons) do
			b.TextColor3 = (opt == obj.Value) and Theme.Accent or Theme.Text
			b.Font = (opt == obj.Value) and FONT.Bold or FONT.Medium
		end
	end
	function obj:Set(v, silent)
		self.Value = v
		valueLbl.Text = v ~= nil and tostring(v) or "-"
		recolor()
		if not silent then safe(o.Callback, v) end
	end
	function obj:Refresh(options)
		self.Options = options
		for _, b in pairs(buttons) do b:Destroy() end
		buttons = {}
		for i, opt in ipairs(options) do
			local b = create("TextButton", {
				Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = Theme.Elevated, BackgroundTransparency = 1, BorderSizePixel = 0,
				Text = tostring(opt), Font = FONT.Medium, TextSize = 13, TextColor3 = Theme.Text, AutoButtonColor = false, LayoutOrder = i, Parent = list,
			}, { corner(5) })
			b.MouseEnter:Connect(function() tw(b, 0.1, { BackgroundTransparency = 0 }) end)
			b.MouseLeave:Connect(function() tw(b, 0.15, { BackgroundTransparency = 1 }) end)
			b.MouseButton1Click:Connect(function()
				obj:Set(opt)
				obj.Opened = false
				resize()
			end)
			buttons[opt] = b
		end
		recolor()
		if self.Opened then resize() end
	end
	head.MouseButton1Click:Connect(function() obj.Opened = not obj.Opened; resize() end)
	obj:Refresh(o.Options or {})
	obj:Set(o.Default, true)
	return obj
end

function Page:Keybind(o)
	local row, st = self:_row(42)
	label { Text = o.Name, TextSize = 14, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -120, 1, 0), Parent = row }
	local key = create("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(92, 26),
		BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Text = o.Default.Name, Font = FONT.Bold, TextSize = 12, TextColor3 = Theme.Accent,
		AutoButtonColor = false, ZIndex = 3, Parent = row }, { corner(6), create("UIStroke", { Color = Theme.Stroke, Thickness = 1 }) })
	hoverFx(key, row, st)
	key.MouseButton1Click:Connect(function()
		if UI.Listening then return end
		UI.Listening = true
		key.Text = "press a key..."
		local conn
		conn = UserInputService.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			conn:Disconnect()
			if input.KeyCode ~= Enum.KeyCode.Escape then
				key.Text = input.KeyCode.Name
				safe(o.Callback, input.KeyCode)
			else
				key.Text = o.Default.Name
			end
			task.delay(0.1, function() UI.Listening = false end)
		end)
	end)
end

-- Window ------------------------------------------------------------------
local window = create("CanvasGroup", {
	Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIN_W, WIN_H),
	BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, GroupTransparency = 1, Visible = false, Parent = gui,
}, { corner(14) })
create("UIStroke", { Color = Theme.Stroke, Thickness = 1, Parent = window })
UI.winW, UI.winH = WIN_W, WIN_H
UI.scaleObj = create("UIScale", { Scale = 0.9, Parent = window })

local function targetScale()
	local vp = gui.AbsoluteSize
	local s = math.min(1, (vp.X - 20) / UI.winW, (vp.Y - 20) / UI.winH)
	return math.max(0.45, s) * UI.ScaleMul
end
function UI.Rescale() if UI.Open then tw(UI.scaleObj, 0.2, { Scale = targetScale() }) end end
Root:Add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(UI.Rescale))

-- Top bar
local top = create("Frame", { Name = "TopBar", Size = UDim2.new(1, 0, 0, TOP_H), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = window })
label { RichText = true, Text = 'JEST<font color="#FFC400">HUB</font>', Font = FONT.Black, TextSize = 20, TextTruncate = Enum.TextTruncate.None,
	Position = UDim2.fromOffset(52, 0), Size = UDim2.fromOffset(96, TOP_H), Parent = top }
brandImage({ Position = UDim2.fromOffset(14, 6), Size = UDim2.fromOffset(34, 34), Parent = top }, 22)
local verPill = create("Frame", { Position = UDim2.fromOffset(150, 14), Size = UDim2.fromOffset(46, 18), BackgroundColor3 = Theme.AccentSoft, BorderSizePixel = 0, Parent = top }, { pill() })
label { Text = "v" .. CONFIG.Version, Font = FONT.Bold, TextSize = 10, TextColor3 = Theme.Accent, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = verPill }
label { Text = CONFIG.Game, Font = FONT.Medium, TextSize = 12, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(208, 0), Size = UDim2.new(1, -326, 0, TOP_H), Parent = top }
local topLine = create("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = top })
local topGrad = create("UIGradient", {
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
	Offset = Vector2.new(-1, 0), Parent = topLine,
})
do
	local tr = TweenService:Create(topGrad, TweenInfo.new(2.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Offset = Vector2.new(1, 0) })
	tr:Play()
	Root:Add(function() tr:Cancel() end)
	UI.TopTween = tr
	UI.LiteHooks[#UI.LiteHooks + 1] = function(on) if on then tr:Pause() elseif UI.Open then tr:Play() end end
end

local function ctrlButton(text, xOff, hoverBg, cb)
	local b = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOff, 0.5, 0), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = hoverBg,
		BackgroundTransparency = 1, Text = text, TextColor3 = Theme.Muted, Font = FONT.Bold, TextSize = 14, AutoButtonColor = false, Parent = top,
	}, { corner(8) })
	b.MouseEnter:Connect(function() tw(b, 0.15, { BackgroundTransparency = 0, TextColor3 = Theme.Text }) end)
	b.MouseLeave:Connect(function() tw(b, 0.2, { BackgroundTransparency = 1, TextColor3 = Theme.Muted }) end)
	b.MouseButton1Click:Connect(cb)
	return b
end

-- Dragging (top bar)
do
	local dragging, dragStart, startPos = false, nil, nil
	top.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, input.Position, window.Position
		end
	end)
	Root:Add(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			window.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end))
	Root:Add(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
end

-- Manual resize (bottom-right grip) ------------------------------------------
local MIN_W, MIN_H = 480, 370

local function applyWindowSize(w, h)
	UI.winW, UI.winH = w, h
	window.Size = UDim2.fromOffset(w, h)
	relayoutLabels()
	-- The user card would overlap the tab list on short windows.
	if UI.userCard then UI.userCard.Visible = (h - TOP_H) >= 372 end
end

function UI.SetSize(w, h)
	window.Position = UDim2.fromScale(0.5, 0.5)
	applyWindowSize(w, h)
	UI.Rescale()
end

do
	local grip = create("TextButton", {
		Name = "ResizeGrip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -2, 1, -2), Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 50, Parent = window,
	})
	local dots = {}
	for i = 0, 2 do
		for j = 0, 2 - i do
			dots[#dots + 1] = create("Frame", {
				AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -(4 + i * 5), 1, -(4 + j * 5)), Size = UDim2.fromOffset(2, 2),
				BackgroundColor3 = Theme.Muted, BorderSizePixel = 0, ZIndex = 51, Parent = grip,
			})
		end
	end
	local function tint(c) for _, d in ipairs(dots) do tw(d, 0.15, { BackgroundColor3 = c }) end end
	grip.MouseEnter:Connect(function() tint(Theme.Accent) end)
	grip.MouseLeave:Connect(function() tint(Theme.Muted) end)

	local resizing, startMouse, startW, startH, startPos, startScale = false, nil, 0, 0, nil, 1
	grip.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			resizing = true
			startMouse = input.Position
			startW, startH, startPos = UI.winW, UI.winH, window.Position
			startScale = math.max(UI.scaleObj.Scale, 0.01)
		end
	end)
	Root:Add(UserInputService.InputChanged:Connect(function(input)
		if not resizing then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local vp = gui.AbsoluteSize
		local maxW = math.max(MIN_W, (vp.X - 20) / startScale)
		local maxH = math.max(MIN_H, (vp.Y - 20) / startScale)
		local w = math.floor(math.clamp(startW + (input.Position.X - startMouse.X) / startScale, MIN_W, maxW))
		local h = math.floor(math.clamp(startH + (input.Position.Y - startMouse.Y) / startScale, MIN_H, maxH))
		applyWindowSize(w, h)
		-- The window is center-anchored: shift it by half the growth so the top-left corner stays put.
		window.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + (w - startW) * startScale / 2,
			startPos.Y.Scale, startPos.Y.Offset + (h - startH) * startScale / 2)
	end))
	Root:Add(UserInputService.InputEnded:Connect(function(input)
		if resizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			resizing = false
		end
	end))
end

-- Sidebar / content
local sidebar = create("Frame", { Position = UDim2.fromOffset(0, TOP_H), Size = UDim2.new(0, SIDE_W, 1, -TOP_H), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = window })
create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = sidebar })
local tabHolder = create("Frame", { Position = UDim2.fromOffset(10, 12), Size = UDim2.new(1, -20, 1, -90), BackgroundTransparency = 1, Parent = sidebar })
local ITEM_H, ITEM_GAP = 34, 4
local activeBg = create("Frame", { Size = UDim2.new(1, 0, 0, ITEM_H), BackgroundColor3 = Theme.Elevated, BorderSizePixel = 0, Visible = false, Parent = tabHolder }, { corner(8) })
create("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = activeBg }, { pill() })

-- User card
do
	local card = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 50),
		BackgroundColor3 = Theme.Elevated, BorderSizePixel = 0, Parent = sidebar }, { corner(10), create("UIStroke", { Color = Theme.Stroke, Thickness = 1 }) })
	UI.userCard = card
	local avatar = create("ImageLabel", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Image = "", ZIndex = 2, Parent = card }, { pill() })
	task.spawn(function()
		local ok, img = pcall(function()
			return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if ok and avatar.Parent then avatar.Image = img end
	end)
	label { Text = LocalPlayer.DisplayName, Font = FONT.Bold, TextSize = 12, Position = UDim2.fromOffset(50, 8), Size = UDim2.new(1, -56, 0, 16), Parent = card }
	label { Text = "@" .. LocalPlayer.Name, Font = FONT.Regular, TextSize = 10, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(50, 25), Size = UDim2.new(1, -56, 0, 14), Parent = card }
end

local content = create("Frame", { Position = UDim2.fromOffset(SIDE_W, TOP_H), Size = UDim2.new(1, -SIDE_W, 1, -TOP_H), BackgroundTransparency = 1, ClipsDescendants = true, Parent = window })

local tabs, currentTab = {}, nil
local function selectTab(index)
	if currentTab == index then return end
	local old = currentTab and tabs[currentTab]
	currentTab = index
	local new = tabs[index]
	if old then
		tw(old.group, 0.12, { GroupTransparency = 1 })
		task.delay(0.13, function() if currentTab ~= old.index then old.group.Visible = false end end)
		tw(old.label, 0.2, { TextColor3 = Theme.Muted })
	end
	tw(new.label, 0.2, { TextColor3 = Theme.Text })
	activeBg.Visible = true
	tw(activeBg, 0.3, { Position = UDim2.fromOffset(0, (index - 1) * (ITEM_H + ITEM_GAP)) }, Enum.EasingStyle.Quint)
	new.group.Visible = true
	new.group.Position = UDim2.fromOffset(0, 14)
	new.group.GroupTransparency = 1
	tw(new.group, 0.3, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
end

local Window = {}
function Window:Tab(name, icon, subtitle)
	local index = #tabs + 1
	local y = (index - 1) * (ITEM_H + ITEM_GAP)
	local btn = create("TextButton", { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, ITEM_H), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 3, Parent = tabHolder })
	label { Text = icon, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(26, ITEM_H), ZIndex = 4, Parent = btn }
	local lbl = label { Text = name, Font = FONT.Bold, TextSize = 13, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -44, 1, 0), ZIndex = 4, Parent = btn }
	btn.MouseEnter:Connect(function() if currentTab ~= index then tw(lbl, 0.15, { TextColor3 = Theme.Text }) end end)
	btn.MouseLeave:Connect(function() if currentTab ~= index then tw(lbl, 0.2, { TextColor3 = Theme.Muted }) end end)
	btn.MouseButton1Click:Connect(function() selectTab(index) end)

	local group = create("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, Parent = content })
	local scroll = create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Accent,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = group,
	}, { create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }), pad(14, 12, 20, 16) })

	local page = setmetatable({ Scroll = scroll, order = 0 }, Page)
	local head = create("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = page:_next(), Parent = scroll })
	label { Text = name, Font = FONT.Black, TextSize = 20, Size = UDim2.new(1, 0, 0, 24), Parent = head }
	label { Text = subtitle or "", Font = FONT.Regular, TextSize = 12, TextColor3 = Theme.Muted, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 16), Parent = head }

	tabs[index] = { index = index, group = group, label = lbl }
	return page
end

local closeBtn = ctrlButton("", -10, Theme.Danger, function() if env.JestHUB_Unload then env.JestHUB_Unload() end end)
-- The X is drawn with two rotated bars: the "✕" glyph is missing from the Gotham font and shows as a box.
for _, rot in ipairs({ 45, -45 }) do
	local bar = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 2),
		Rotation = rot, BackgroundColor3 = Theme.Muted, BorderSizePixel = 0, ZIndex = 2, Parent = closeBtn,
	}, { pill() })
	closeBtn.MouseEnter:Connect(function() tw(bar, 0.15, { BackgroundColor3 = Theme.Text }) end)
	closeBtn.MouseLeave:Connect(function() tw(bar, 0.2, { BackgroundColor3 = Theme.Muted }) end)
end
local minBtn = ctrlButton("–", -46, Theme.Hover, function() UI.SetOpen(false) end)

function UI.SetOpen(open)
	UI.Open = open
	if UI.TopTween and not Lite.on then if open then UI.TopTween:Play() else UI.TopTween:Pause() end end
	if open then
		window.Visible = true
		tw(window, 0.35, { GroupTransparency = 0 })
		tw(UI.scaleObj, 0.45, { Scale = targetScale() }, Enum.EasingStyle.Back)
	else
		tw(window, 0.22, { GroupTransparency = 1 })
		tw(UI.scaleObj, 0.25, { Scale = targetScale() * 0.92 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		task.delay(0.27, function() if not UI.Open then window.Visible = false end end)
	end
end

Root:Add(UserInputService.InputBegan:Connect(function(input, processed)
	if UI.Listening or processed then return end
	if input.KeyCode == UI.MenuKey then UI.SetOpen(not UI.Open) end
end))

-- Floating toggle button (draggable)
local floatBtn
do
	floatBtn = create("Frame", { Name = "Float", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 38, 0.5, 0), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Visible = false, Parent = gui })
	local ring = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Parent = floatBtn }, { pill() })
	local ringStroke = create("UIStroke", { Color = Theme.Accent, Thickness = 2, Parent = ring })
	local pulse1 = TweenService:Create(ring, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Size = UDim2.fromOffset(70, 70) })
	local pulse2 = TweenService:Create(ringStroke, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Transparency = 1 })
	pulse1:Play(); pulse2:Play()
	Root:Add(function() pulse1:Cancel(); pulse2:Cancel() end)
	UI.LiteHooks[#UI.LiteHooks + 1] = function(on)
		if on then
			pulse1:Pause(); pulse2:Pause()
			ring.Size = UDim2.fromOffset(44, 44); ringStroke.Transparency = 0
		else
			pulse1:Play(); pulse2:Play()
		end
	end
	local b = create("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Accent,
		Text = "J", Font = FONT.Black, TextSize = 22, TextColor3 = Theme.Bg, AutoButtonColor = false, Parent = floatBtn }, { pill(), create("UIStroke", { Color = Theme.Bg, Thickness = 2 }) })
	local bubble = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -6, 1, -6),
		BackgroundColor3 = Theme.Panel, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2, Parent = b,
	}, { pill() })
	brandImage({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.78, 0.78), ZIndex = 3, Parent = bubble }, nil, function()
		b.Text = ""
		tw(bubble, 0.3, { BackgroundTransparency = 0 })
	end)
	local dragging, moved, startIn, startPos = false, false, nil, nil
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, input.Position, floatBtn.Position
			tw(b, 0.1, { Size = UDim2.fromScale(0.9, 0.9) })
		end
	end)
	Root:Add(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - startIn
			if d.Magnitude > 6 then moved = true end
			if moved then floatBtn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y) end
		end
	end))
	Root:Add(UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			tw(b, 0.15, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Back)
			if not moved then
				UI.SetOpen(not UI.Open)
			else
				local vp = gui.AbsoluteSize
				local c = floatBtn.AbsolutePosition + floatBtn.AbsoluteSize / 2
				local x = (c.X < vp.X / 2) and 38 or (vp.X - 38)
				local y = math.clamp(c.Y, 38, vp.Y - 38)
				tw(floatBtn, 0.3, { Position = UDim2.fromOffset(x, y) }, Enum.EasingStyle.Back)
			end
		end
	end))
end

--------------------------------------------------------------------------------
-- Tabs
--------------------------------------------------------------------------------
-- HOME
local home = Window:Tab("Home", "🏠", "Overview and live stats")
home:Hero("Welcome, " .. LocalPlayer.DisplayName, CONFIG.Game .. "  •  JestHUB v" .. CONFIG.Version)
local statLabels = home:Stats({ "FPS", "Ping", "Players", "Uptime" })
do
	local t0, frames, acc = os.clock(), 0, 0
	Loop.Add("HomeStats", function(dt)
		if not UI.Open then frames, acc = 0, 0; return end
		frames += 1; acc += dt
		if acc < 0.5 then return end
		statLabels.FPS.Text = tostring(math.floor(frames / acc + 0.5))
		local ok, ping = pcall(function() return StatsService.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		statLabels.Ping.Text = ok and (math.floor(ping) .. " ms") or "n/a"
		statLabels.Players.Text = tostring(#Players:GetPlayers())
		local up = math.floor(os.clock() - t0)
		statLabels.Uptime.Text = string.format("%02d:%02d", math.floor(up / 60), up % 60)
		frames, acc = 0, 0
	end)
end
home:Section("About")
home:Label { Title = "Script Owner", Text = CONFIG.Owner }
home:Label { Title = "Features", Text = "Every feature is an on/off toggle and is fully cleaned up when switched off or when the script is unloaded. The script will be updated gradually." }
home:Button { Name = "Copy Discord contact", Desc = "Owner / credits", Callback = function()
	if setclipboard then setclipboard(CONFIG.Discord); Notify("Copied", "Discord link copied to clipboard.", 3)
	else Notify("Discord", "setclipboard is not supported by your executor.", 4, "error") end
end }

-- PLAYER
local player = Window:Tab("Player", "👤", "Movement and character")
player:Section("Movement")
player:Toggle { Name = "Custom WalkSpeed", Desc = "Re-applied every frame; off restores 16", Callback = function(v) Move.SetWalk(v) end }
player:Slider { Name = "WalkSpeed", Min = 0, Max = 300, Default = 20, Callback = function(v) Move.Walk.value = v end }
player:Toggle { Name = "Custom JumpPower", Desc = "Off restores 50", Callback = function(v) Move.SetJump(v) end }
player:Slider { Name = "JumpPower", Min = 0, Max = 300, Default = 50, Callback = function(v) Move.Jump.value = v end }
player:Toggle { Name = "Infinite Jump", Callback = function(v) Move.SetInfJump(v) end }
player:Toggle { Name = "Noclip", Desc = "Walk through walls", Callback = function(v) Noclip.Set("User", v) end }
player:Toggle { Name = "Wall Walk", Desc = "Walk on walls and ceilings with normal animations; Space jumps off", Callback = function(v)
	WallWalk.Set(v)
	if v then Notify("Wall Walk", "Enabled, walk into a wall.", 2.5) end
end }
player:Toggle { Name = "Air / Water Walk", Desc = "Walk on thin air or water; E raises, Q lowers", Callback = function(v)
	AirWalk.Set(v)
	if v then Notify("Air / Water Walk", "Enabled. E up, Q down.", 2.5) end
end }
player:Toggle { Name = "Fly", Desc = "Move with your normal controls, Space up, Shift/Ctrl down", Callback = function(v) Move.SetFly(v) end }
player:Slider { Name = "Fly Speed", Min = 10, Max = 250, Default = 60, Callback = function(v) Move.Fly.speed = v end }
player:Section("Character")
player:Toggle { Name = "Spin", Callback = function(v) Move.SetSpin(v) end }
player:Slider { Name = "Spin Speed", Min = 1, Max = 200, Default = 20, Callback = function(v) Move.Spin.value = v end }
player:Button { Name = "Respawn", Desc = "Reset your character", Callback = Move.Respawn }

-- AUTO
local auto = Window:Tab("Auto", "⚡", "Automation and tools")
auto:Section("Auto Win")
local autoWinToggle = auto:Toggle { Name = "Auto Win", Desc = "Off = stops and respawns your character", Callback = function(v)
	if v then AutoWin.Start(); Notify("Auto Win", "Enabled", 2.5)
	else AutoWin.Stop(true); Notify("Auto Win", "Disabled, respawning...", 2.5) end
end }
auto:Section("Tools")
auto:Button { Name = "Get Green Balloon 🟢", Desc = "Clones the balloon into your backpack", Callback = getGreenBalloon }

-- TROLL
local troll = Window:Tab("Trolling", "😈", "Part control and fling")
troll:Section("Part control")
local partToggles = {}
local function addPartToggle(mode, name, desc)
	partToggles[mode] = troll:Toggle { Name = name, Desc = desc, Callback = function(v)
		if v then
			for m, t in pairs(partToggles) do if m ~= mode then t:Set(false, true) end end
			PartEngine.SetMode(mode)
			Notify(name, "Enabled", 2)
		elseif PartEngine.mode == mode then
			PartEngine.SetMode(nil)
		end
	end }
end
addPartToggle("ring", "Super Ring Parts", "Unanchored parts orbit around you")
addPartToggle("hole", "Black Hole", "Parts swirl around a point in front of you")
addPartToggle("bring", "Bring Parts", "Stacks parts in front of you")
troll:Slider { Name = "Radius / Distance", Min = 5, Max = 120, Default = 25, Suffix = " st", Callback = function(v) PartEngine.radius = v end }
troll:Slider { Name = "Orbit Speed", Min = 1, Max = 15, Default = 3, Callback = function(v) PartEngine.speed = v end }
troll:Section("Shape Parts")
addPartToggle("shape", "Shape Parts", "Loose parts form the chosen shape in front of and above you")
troll:Dropdown { Name = "Shape", Options = PartEngine.shape.options, Default = PartEngine.shape.choice, Callback = function(v)
	PartEngine.shape.choice = v
	PartEngine.shape.dirty = true
end }
troll:Slider { Name = "Shape Max Size", Min = 6, Max = 60, Default = 24, Suffix = " st", Callback = function(v)
	PartEngine.shape.maxSize = v
	PartEngine.shape.dirty = true
end }
troll:Section("Fling")
local flingToggles = {}
local targetDrop
local function playerNames()
	local names = {}
	for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then names[#names + 1] = p.Name end end
	table.sort(names)
	return names
end
flingToggles.all = troll:Toggle { Name = "Fling All", Desc = "Teleports through every player and flings them", Callback = function(v)
	if v then flingToggles.target:Set(false, true); Fling.SetMode("all"); Notify("Fling All", "Enabled", 2)
	elseif Fling.mode == "all" then Fling.SetMode(nil) end
end }
targetDrop = troll:Dropdown { Name = "Fling Target", Options = playerNames(), Callback = function(v) Fling.target = v end }
flingToggles.target = troll:Toggle { Name = "Fling Target", Desc = "Only flings the player selected above", Callback = function(v)
	if v then
		if not Fling.target then flingToggles.target:Set(false, true); Notify("Fling Target", "Select a target first.", 3, "error"); return end
		flingToggles.all:Set(false, true); Fling.SetMode("target"); Notify("Fling Target", Fling.target, 2)
	elseif Fling.mode == "target" then Fling.SetMode(nil) end
end }
troll:Section("Walk Fling")
troll:Toggle { Name = "Walk Fling (Touch)", Desc = "Players who touch you get flung; you keep control", Callback = function(v)
	if v then WalkFling.Start(); Notify("Walk Fling", "Enabled, walk into players.", 2.5)
	else WalkFling.Stop() end
end }
troll:Slider { Name = "Walk Fling Power", Min = 1, Max = 50, Default = 10, Suffix = "k", Callback = function(v) WalkFling.power = v * 1000 end }
local function refreshTargets()
	local names = playerNames()
	targetDrop:Refresh(names)
	if Fling.target and not table.find(names, Fling.target) then
		Fling.target = nil
		targetDrop:Set(nil, true)
	end
end
Root:Add(Players.PlayerAdded:Connect(refreshTargets))
Root:Add(Players.PlayerRemoving:Connect(function() task.defer(refreshTargets) end))

-- GUARD
local guard = Window:Tab("Guard", "🔒", "Protection and anti features")
guard:Section("Fling")
guard:Toggle { Name = "Anti Fling", Desc = "Players pass through you and fling spikes are cancelled", Callback = function(v)
	if v then AntiFling.Start(); Notify("Anti Fling", "Enabled", 2.5)
	else AntiFling.Stop() end
end }
guard:Section("Fall")
guard:Toggle { Name = "Anti Fall Damage", Desc = "Zeroes velocity for physics, restores it for rendering", Callback = function(v) Move.SetNoFall(v) end }
guard:Section("Idle")
guard:Toggle { Name = "Anti AFK", Desc = "Prevents the idle kick", Callback = function(v) AntiAfk.Set("User", v) end }

-- ANIMATION
local anim = Window:Tab("Animation", "🏃", "Mix and match animation packs")
anim:Section("Per-slot packs")
local slotDrops = {}
local packOptions = { "Default" }
for _, n in ipairs(PackOrder) do packOptions[#packOptions + 1] = n end
local slotInfo = {
	Idle = "Idle", Run = "Walk / Run", Jump = "Jump", Fall = "Fall", Climb = "Climb",
}
for _, slot in ipairs(SlotOrder) do
	slotDrops[slot] = anim:Dropdown { Name = slotInfo[slot], Options = packOptions, Default = "Default", Callback = function(v)
		Anim.selection[slot] = v or "Default"
		Anim.Apply()
	end }
end
anim:Section("Quick actions")
local presetDrop = anim:Dropdown { Name = "Apply pack to all slots", Options = PackOrder, Callback = function(v)
	for _, slot in ipairs(SlotOrder) do Anim.selection[slot] = v; slotDrops[slot]:Set(v, true) end
	Anim.Apply()
end }
anim:Button { Name = "Random mix", Desc = "Random pack for every slot", Callback = function()
	for _, slot in ipairs(SlotOrder) do
		local pick = PackOrder[math.random(#PackOrder)]
		Anim.selection[slot] = pick
		slotDrops[slot]:Set(pick, true)
	end
	Anim.Apply()
end }
anim:Button { Name = "Reset all to default", Callback = function()
	for _, slot in ipairs(SlotOrder) do Anim.selection[slot] = "Default"; slotDrops[slot]:Set("Default", true) end
	presetDrop:Set(nil, true)
	Anim.Apply()
end }

-- VISUALS
local vis = Window:Tab("Visuals", "👁", "ESP and camera")
vis:Section("ESP")
vis:Toggle { Name = "Player ESP", Desc = "Highlight, name and distance", Callback = function(v) if v then ESP.Start() else ESP.Stop() end end }
vis:Section("World")
vis:Toggle { Name = "Fullbright", Desc = "Removes darkness and fog; off restores lighting", Callback = function(v) if v then Bright.Start() else Bright.Stop() end end }
vis:Section("Camera")
vis:Toggle { Name = "Custom FOV", Desc = "Off restores 70", Callback = function(v) Fov.Set(v) end }
vis:Slider { Name = "Field of View", Min = 30, Max = 120, Default = 90, Callback = function(v) Fov.value = v end }

-- SETTINGS
local settings = Window:Tab("Settings", "⚙", "Interface and script")
settings:Section("Interface")
settings:Keybind { Name = "Toggle menu key", Default = CONFIG.MenuKey, Callback = function(k) UI.MenuKey = k end }
settings:Toggle { Name = "Notifications", Default = true, Callback = function(v) UI.NotificationsEnabled = v end }
settings:Slider { Name = "UI Scale", Min = 0.7, Max = 1.3, Step = 0.05, Default = 1, Callback = function(v) UI.ScaleMul = v; UI.Rescale() end }
settings:Button { Name = "Reset window size", Desc = "Back to the default size and position", Callback = function() UI.SetSize(WIN_W, WIN_H) end }
settings:Section("Performance")
settings:Toggle { Name = "Low Graphic (Potato)", Desc = "No effects, shadows or textures (avatars too); lowest quality", Callback = function(v)
	if v then LowGfx.Start()
	else LowGfx.Stop(); Notify("Low Graphic", "Disabled, original settings restored.", 2.5) end
end }
local render3dToggle
render3dToggle = settings:Toggle { Name = "Disable 3D Render (AFK)", Desc = "Blank screen, UI stays; use while AFK", Callback = function(v)
	if Render3D.Set(v) then
		Notify("3D Render", v and "Disabled (AFK mode)." or "Enabled again.", 2.5)
	else
		if render3dToggle then render3dToggle:Set(false, true) end
		Notify("3D Render", "Not supported by this client.", 3, "error")
	end
end }
settings:Section("Script")
settings:Button { Name = "Rejoin server", Callback = function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end }
settings:Button { Name = "Unload JestHUB", Desc = "Stops every feature and removes the UI", Callback = function() if env.JestHUB_Unload then env.JestHUB_Unload() end end }

--------------------------------------------------------------------------------
-- Unload
--------------------------------------------------------------------------------
local unloaded = false
env.JestHUB_Unload = function()
	if unloaded then return end
	unloaded = true
	pcall(AutoWin.Stop, true)
	pcall(PartEngine.SetMode, nil)
	pcall(Fling.Stop)
	pcall(WalkFling.Stop)
	pcall(AntiFling.Stop)
	pcall(Move.SetFly, false)
	pcall(Move.SetSpin, false)
	pcall(Move.SetWalk, false)
	pcall(Move.SetJump, false)
	pcall(Move.SetInfJump, false)
	pcall(Move.SetNoFall, false)
	pcall(WallWalk.Set, false)
	pcall(AirWalk.Set, false)
	pcall(ESP.Stop)
	pcall(Bright.Stop)
	pcall(Fov.Set, false)
	pcall(Render3D.Set, false)
	pcall(LowGfx.Stop, true)
	pcall(Noclip.Set, "User", false)
	pcall(AntiAfk.Set, "User", false)
	-- Put animations back before the UI goes away.
	for _, slot in ipairs(SlotOrder) do Anim.selection[slot] = "Default" end
	pcall(Anim.Apply)
	tw(window, 0.25, { GroupTransparency = 1 })
	task.wait(0.3)
	Root:Clean()
	env.JestHUB_Unload = nil
end

--------------------------------------------------------------------------------
-- Splash screen
--------------------------------------------------------------------------------
local function playSplash()
	local splash = create("Frame", { Name = "Splash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, ZIndex = 100, Parent = gui })
	create("UIGradient", { Rotation = 90, Color = ColorSequence.new(Theme.Bg, Color3.fromRGB(30, 23, 0)), Parent = splash })

	local logo = label { RichText = true, Text = 'JEST<font color="#FFC400">HUB</font>', Font = FONT.Black, TextSize = 64, TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -20), Size = UDim2.fromOffset(420, 80), ZIndex = 101, Parent = splash }
	local line = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 28), Size = UDim2.fromOffset(0, 2),
		BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, ZIndex = 101, Parent = splash })
	local sub = label { Text = string.upper(CONFIG.Game), Font = FONT.Bold, TextSize = 13, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 52), Size = UDim2.fromOffset(420, 20), ZIndex = 101, Parent = splash }
	local barBg = create("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 104), Size = UDim2.fromOffset(260, 4),
		BackgroundColor3 = Theme.Track, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 101, Parent = splash }, { pill() })
	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, ZIndex = 102, Parent = barBg }, { pill() })
	local shimmer = create("UIGradient", {
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0.5) }),
		Offset = Vector2.new(-1, 0), Parent = fill,
	})
	local shimmerTween = TweenService:Create(shimmer, TweenInfo.new(0.9, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Offset = Vector2.new(1, 0) })
	shimmerTween:Play()
	local status = label { Text = "", Font = FONT.Regular, TextSize = 12, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, -130, 0.5, 122), Size = UDim2.fromOffset(200, 16), TextTransparency = 1, ZIndex = 101, Parent = splash }
	local pct = label { Text = "0%", Font = FONT.Bold, TextSize = 12, TextColor3 = Theme.Accent, TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, 130, 0.5, 122), Size = UDim2.fromOffset(60, 16), TextTransparency = 1, ZIndex = 101, Parent = splash }
	local ver = label { Text = "v" .. CONFIG.Version, Font = FONT.Regular, TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -22), Size = UDim2.fromOffset(200, 14), TextTransparency = 1, ZIndex = 101, Parent = splash }
	local splashLogo = create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -135), Size = UDim2.fromOffset(100, 100),
		BackgroundTransparency = 1, BorderSizePixel = 0, Image = Brand.asset or "", ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit, ZIndex = 101, Parent = splash,
	})

	tw(logo, 0.8, { TextTransparency = 0, Position = UDim2.new(0.5, 0, 0.5, -40) }, Enum.EasingStyle.Back)
	if Brand.asset then
		splashLogo.Size = UDim2.fromOffset(70, 70)
		tw(splashLogo, 0.8, { ImageTransparency = 0, Size = UDim2.fromOffset(100, 100) }, Enum.EasingStyle.Back)
	end
	task.wait(0.35)
	tw(line, 0.6, { Size = UDim2.fromOffset(240, 2) })
	task.wait(0.25)
	tw(sub, 0.5, { TextTransparency = 0 })
	tw(ver, 0.5, { TextTransparency = 0 })
	tw(barBg, 0.4, { BackgroundTransparency = 0 })
	tw(status, 0.4, { TextTransparency = 0 })
	tw(pct, 0.4, { TextTransparency = 0 })

	local steps = { { "Initializing...", 0.25 }, { "Loading modules...", 0.55 }, { "Building interface...", 0.85 }, { "Ready", 1 } }
	for _, s in ipairs(steps) do
		status.Text = s[1]
		pct.Text = math.floor(s[2] * 100) .. "%"
		tw(fill, 0.4, { Size = UDim2.fromScale(s[2], 1) })
		task.wait(0.45)
	end
	task.wait(0.25)

	shimmerTween:Cancel()
	for _, l in ipairs({ logo, sub, status, pct, ver }) do tw(l, 0.4, { TextTransparency = 1 }) end
	tw(logo, 0.5, { Position = UDim2.new(0.5, 0, 0.5, -60) })
	tw(splashLogo, 0.5, { ImageTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, -155) })
	tw(line, 0.4, { BackgroundTransparency = 1 })
	tw(barBg, 0.4, { BackgroundTransparency = 1 })
	tw(fill, 0.4, { BackgroundTransparency = 1 })
	tw(splash, 0.5, { BackgroundTransparency = 1 })
	task.wait(0.55)
	splash:Destroy()
end

--------------------------------------------------------------------------------
-- Start
--------------------------------------------------------------------------------
Brand.Wait(4)
playSplash()
if unloaded or not gui.Parent then return end
floatBtn.Visible = true
selectTab(1)
UI.SetOpen(true)
Notify("JestHUB", "Loaded. Press " .. UI.MenuKey.Name .. " to hide/show the menu.", 4)
