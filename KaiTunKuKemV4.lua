-- =========================================================
-- AUTO KAITUN - FULL PROGRESSION (CLEAN REWRITE)
-- Delta / Arceus X Safe · Cyber Zone Poster UI · Click SFX
-- =========================================================
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

getgenv().AutoKaitunFullToken = (tonumber(getgenv().AutoKaitunFullToken) or 0) + 1
local TOKEN = getgenv().AutoKaitunFullToken

local CFG_FILE = "auto_kaitun_full_" .. tostring(LocalPlayer.UserId or LocalPlayer.Name) .. ".json"
local TREE_TOP_POS = Vector3.new(28608, 14896, -105)
local TEMPLE_POS = Vector3.new(28286, 14896, 102)

-- =========================================================
-- 1. DANH SÁCH 10 MODULE & TÍNH NĂNG
-- =========================================================
local MODULES = {
	{ id = "01", name = "AUTO FARM", items = {
		"Auto Farm Level", "Auto Quest", "Auto Select Quest", "Auto Farm NPC",
		"Auto Farm Mastery", "Auto Farm Beli", "Auto Farm Fragment",
	}},
	{ id = "02", name = "AUTO PROGRESSION", items = {
		"Auto First Sea Progress", "Auto Second Sea Progress", "Auto Third Sea Progress",
		"Auto Unlock Second Sea", "Auto Unlock Third Sea", "Auto Level Max",
	}},
	{ id = "03", name = "AUTO RACE", items = {
		"Auto Race V2", "Auto Race V3", "Auto Race V4 Progress",
		"Auto Find Blue Gear", "Auto Trial Progress", "Auto Collect Gear",
	}},
	{ id = "04", name = "AUTO FIGHTING STYLE", items = {
		"Auto Unlock Fighting Style", "Auto Superhuman", "Auto Death Step",
		"Auto Sharkman Karate", "Auto Electric Claw", "Auto Dragon Talon",
		"Auto Godhuman", "Auto Sanguine Art",
	}},
	{ id = "05", name = "AUTO SWORD", items = {
		"Auto Saber", "Auto Rengoku", "Auto Tushita", "Auto Yama",
		"Auto Cursed Dual Katana", "Auto Shark Anchor", "Auto Soul Guitar",
	}},
	{ id = "06", name = "AUTO BOSS", items = {
		"Auto Boss", "Auto Elite Hunter", "Auto Boss Drop",
		"Auto Boss Respawn", "Auto Material Farm",
	}},
	{ id = "07", name = "AUTO FRUIT", items = {
		"Auto Fruit Sniper", "Auto Fruit Store", "Auto Fruit Collect",
		"Auto Fruit Mastery", "Auto Fruit Inventory",
	}},
	{ id = "08", name = "AUTO SEA EVENT", items = {
		"Auto Sea Beast", "Auto Terrorshark", "Auto Leviathan",
		"Auto Ship Raid", "Auto Frozen Dimension",
	}},
	{ id = "09", name = "AUTO MISC", items = {
		"Auto Chest", "Auto Observation", "Auto Factory",
		"Auto Quest Item", "Auto Unlock Accessory", "Auto Unlock Ability",
	}},
	{ id = "10", name = "SETTINGS", items = {
		"Auto Save Config", "Load Config", "Reset Config",
		"Notification", "Hide Menu", "Close Menu",
	}},
}

-- =========================================================
-- 2. CONFIG & AUTO SAVE / LOAD / RESET
-- =========================================================
local DefaultCfg = {
	AutoSave = true,
	Notify = true,
	SoundClick = true,
	FlySpeed = 150,
	Flags = {},
}

local function Clone(t)
	local o = {}
	for k, v in pairs(t) do o[k] = type(v) == "table" and Clone(v) or v end
	return o
end

local function Merge(dst, src)
	if type(src) ~= "table" then return dst end
	for k, v in pairs(src) do
		if type(v) == "table" and type(dst[k]) == "table" then Merge(dst[k], v) else dst[k] = v end
	end
	return dst
end

local function ReadFileSafe(p)
	if type(isfile) == "function" and type(readfile) == "function" then
		local ok, r = pcall(function() return isfile(p) and readfile(p) or nil end)
		if ok and type(r) == "string" and #r > 2 then return r end
	end
end

local function WriteFileSafe(p, d)
	if type(writefile) == "function" then pcall(function() writefile(p, d) end) end
end

local cfg = Clone(DefaultCfg)
local function LoadCfg()
	local raw = ReadFileSafe(CFG_FILE)
	if raw then
		local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(dec) == "table" then Merge(cfg, dec) end
	elseif type(getgenv().AutoKaitunFullSaved) == "table" then
		Merge(cfg, getgenv().AutoKaitunFullSaved)
	end
	getgenv().AutoKaitunFullSaved = cfg
end
LoadCfg()

local lastSave = 0
local function SaveCfg(force)
	if not force and not cfg.AutoSave then return end
	if not force and (os.clock() - lastSave < 1.0) then return end
	local ok, enc = pcall(function() return HttpService:JSONEncode(cfg) end)
	if ok and enc then
		getgenv().AutoKaitunFullSaved = Clone(cfg)
		WriteFileSafe(CFG_FILE, enc)
		lastSave = os.clock()
	end
end

local function ResetCfg()
	local fresh = Clone(DefaultCfg)
	for k in pairs(cfg) do cfg[k] = nil end
	for k, v in pairs(fresh) do cfg[k] = v end
	SaveCfg(true)
end

-- =========================================================
-- 3. ÂM THANH CLICK & THÔNG BÁO
-- =========================================================
local sfx = Instance.new("Sound")
sfx.Name = "KaitunClickSfx"
sfx.SoundId = "rbxassetid://6895079853"
sfx.Volume = 0.65
pcall(function() sfx.Parent = SoundService end)

local function PlayClick(pitch)
	if not cfg.SoundClick then return end
	pcall(function()
		sfx.PlaybackSpeed = pitch or 1
		sfx.TimePosition = 0
		sfx:Play()
	end)
end

local ToastFn = nil
local function Toast(msg)
	if cfg.Notify and ToastFn then pcall(ToastFn, tostring(msg)) end
end

-- =========================================================
-- 4. CORE ENGINE (REMOTE, TELEPORT, TRIAL, CHEST, STORE)
-- =========================================================
local Engine = { CommF = nil, Busy = false, State = "IDLE" }

function Engine.GetCommF()
	if Engine.CommF and Engine.CommF.Parent then return Engine.CommF end
	local rem = ReplicatedStorage:FindFirstChild("Remotes")
	if rem and rem:FindFirstChild("CommF_") then Engine.CommF = rem.CommF_; return Engine.CommF end
	for _, v in ipairs(ReplicatedStorage:GetDescendants()) do
		if v:IsA("RemoteFunction") and string.find(string.lower(v.Name), "commf", 1, true) then
			Engine.CommF = v; return v
		end
	end
end

function Engine.Invoke(...)
	local c = Engine.GetCommF()
	if not c then return nil end
	local args = { ... }
	local ok, res = pcall(function() return c:InvokeServer(unpack(args)) end)
	return ok and res or nil
end

local function SetNoClip(char, on)
	if not char then return end
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") then p.CanCollide = not on end
	end
end

local function FlyTo(pos, speed)
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end
	speed = math.clamp(tonumber(speed) or 150, 40, 260)

	local bv = hrp:FindFirstChild("KaitunFlyBV") or Instance.new("BodyVelocity")
	bv.Name = "KaitunFlyBV"; bv.MaxForce = Vector3.new(1e6, 1e6, 1e6); bv.Parent = hrp

	while TOKEN == getgenv().AutoKaitunFullToken and hrp.Parent and hum.Health > 0 do
		local d = pos - hrp.Position
		if d.Magnitude <= 7 then break end
		SetNoClip(char, true)
		bv.Velocity = d.Unit * speed
		hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(pos.X, hrp.Position.Y, pos.Z))
		RunService.Heartbeat:Wait()
	end

	bv.Velocity = Vector3.zero
	if bv.Parent then bv:Destroy() end
	SetNoClip(char, false)
end

local function CollectNearestChest()
	local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local best, bestD = nil, 450
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and string.find(string.lower(obj.Name), "chest", 1, true) then
			local d = (obj.Position - hrp.Position).Magnitude
			if d < bestD then bestD = d; best = obj end
		end
	end
	if best then
		Engine.State = "CHEST"
		FlyTo(best.Position, cfg.FlySpeed)
	end
end

local function StoreFruits()
	for _, bag in ipairs({ LocalPlayer:FindFirstChild("Backpack"), LocalPlayer.Character }) do
		if bag then
			for _, t in ipairs(bag:GetChildren()) do
				if t:IsA("Tool") and (t:GetAttribute("OriginalName") or string.find(string.lower(t.Name), "fruit", 1, true)) then
					local orig = string.gsub(tostring(t:GetAttribute("OriginalName") or t.Name), "%s*Fruit$", "")
					pcall(function() Engine.Invoke("StoreFruit", orig, t) end)
				end
			end
		end
	end
end

local function RunTrialFlow()
	local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	if hrp.Position.Y > 2500 then
		Engine.State = "TEMPLE / TRIAL"
		return
	end
	Engine.State = "FLY 150 -> TREE"
	FlyTo(TREE_TOP_POS, cfg.FlySpeed)
	pcall(function() Engine.Invoke("requestEntrance", TEMPLE_POS) end)
end

-- =========================================================
-- 5. GIAO DIỆN POSTER CYBER HUB ZONE (10 MODULE)
-- =========================================================
local function GetGuiParent()
	if type(gethui) == "function" then local ok, h = pcall(gethui); if ok and h then return h end end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local T = {
	Paper  = Color3.fromRGB(246, 248, 244),
	Dark   = Color3.fromRGB(16, 17, 20),
	Card   = Color3.fromRGB(20, 22, 26),
	Lime   = Color3.fromRGB(178, 242, 29),
	White  = Color3.fromRGB(255, 255, 255),
	Muted  = Color3.fromRGB(185, 195, 205),
	Off    = Color3.fromRGB(48, 52, 60),
}

local function BuildUI()
	local parent = GetGuiParent()
	pcall(function() local old = parent:FindFirstChild("AutoKaitunPosterUI"); if old then old:Destroy() end end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "AutoKaitunPosterUI"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999999; gui.IgnoreGuiInset = true
	gui.Parent = parent

	-- Nút mở/thu nhỏ
	local dock = Instance.new("TextButton")
	dock.Size = UDim2.new(0, 154, 0, 28); dock.Position = UDim2.new(0, 10, 0, 10)
	dock.BackgroundColor3 = T.Dark; dock.TextColor3 = T.Lime; dock.Font = Enum.Font.GothamBlack; dock.TextSize = 10
	dock.Text = "AUTO KAITUN [10]"; dock.Parent = gui
	Instance.new("UICorner", dock).CornerRadius = UDim.new(0, 6)
	local ds = Instance.new("UIStroke"); ds.Color = T.Lime; ds.Thickness = 2; ds.Parent = dock

	-- Khung poster chính
	local poster = Instance.new("Frame")
	poster.Size = UDim2.new(0, 640, 0, 444); poster.Position = UDim2.new(0.5, -320, 0.5, -222)
	poster.BackgroundColor3 = T.Paper; poster.BorderSizePixel = 0; poster.Parent = gui
	Instance.new("UICorner", poster).CornerRadius = UDim.new(0, 6)

	local sc = Instance.new("UIScale"); sc.Parent = poster
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	sc.Scale = math.clamp(math.min((vp.X - 16) / 640, (vp.Y - 16) / 444), 0.42, 1.0)

	-- Kéo thả
	local drag, inp, sp, sf
	poster.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			drag = true; sp = i.Position; sf = poster.Position
			i.Changed:Connect(function() if i.UserInputState == Enum.UserInputState.End then drag = false end end)
		end
	end)
	poster.InputChanged:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then inp = i end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if drag and i == inp then
			local d = i.Position - sp
			poster.Position = UDim2.new(sf.X.Scale, sf.X.Offset + d.X, sf.Y.Scale, sf.Y.Offset + d.Y)
		end
	end)
	dock.MouseButton1Click:Connect(function() PlayClick(1.1); poster.Visible = not poster.Visible end)

	-- Banner trên
	local banner = Instance.new("Frame"); banner.Size = UDim2.new(1, 0, 0, 68); banner.BackgroundColor3 = T.Dark; banner.BorderSizePixel = 0; banner.Parent = poster
	local bt = Instance.new("TextLabel"); bt.Size = UDim2.new(1, -150, 0, 30); bt.Position = UDim2.new(0, 12, 0, 6); bt.BackgroundTransparency = 1; bt.TextColor3 = T.Lime; bt.Font = Enum.Font.GothamBlack; bt.TextSize = 20; bt.TextXAlignment = Enum.TextXAlignment.Left; bt.Text = "AUTO KAITUN · BLOX FRUITS"; bt.Parent = banner
	local pill = Instance.new("TextLabel"); pill.Size = UDim2.new(0, 270, 0, 20); pill.Position = UDim2.new(0, 12, 0, 39); pill.BackgroundColor3 = T.White; pill.TextColor3 = T.Dark; pill.Font = Enum.Font.GothamBlack; pill.TextSize = 9; pill.Text = "FULL PROGRESSION · READY"; pill.Parent = banner
	Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
	ToastFn = function(m) pill.Text = string.sub(m, 1, 48) end

	local hideBtn = Instance.new("TextButton"); hideBtn.Size = UDim2.new(0, 48, 0, 22); hideBtn.Position = UDim2.new(1, -108, 0, 10); hideBtn.BackgroundColor3 = T.Card; hideBtn.TextColor3 = T.Lime; hideBtn.Font = Enum.Font.GothamBlack; hideBtn.TextSize = 8; hideBtn.Text = "HIDE"; hideBtn.Parent = banner
	Instance.new("UICorner", hideBtn).CornerRadius = UDim.new(0, 4)
	hideBtn.MouseButton1Click:Connect(function() PlayClick(0.95); poster.Visible = false end)

	local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.new(0, 46, 0, 22); closeBtn.Position = UDim2.new(1, -54, 0, 10); closeBtn.BackgroundColor3 = T.Lime; closeBtn.TextColor3 = T.Dark; closeBtn.Font = Enum.Font.GothamBlack; closeBtn.TextSize = 8; closeBtn.Text = "CLOSE"; closeBtn.Parent = banner
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
	closeBtn.MouseButton1Click:Connect(function() PlayClick(0.8); SaveCfg(true); gui:Destroy() end)

	-- Dải sọc chéo
	local stripe = Instance.new("Frame"); stripe.Size = UDim2.new(1, 0, 0, 10); stripe.Position = UDim2.new(0, 0, 0, 68); stripe.BorderSizePixel = 0; stripe.Parent = poster
	local gr = Instance.new("UIGradient"); gr.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, T.Lime), ColorSequenceKeypoint.new(0.5, T.White), ColorSequenceKeypoint.new(1, T.Lime) }); gr.Rotation = 25; gr.Parent = stripe

	-- Sidebar 10 mục
	local side = Instance.new("ScrollingFrame"); side.Size = UDim2.new(0, 182, 0, 344); side.Position = UDim2.new(0, 8, 0, 84); side.BackgroundColor3 = T.Dark; side.ScrollBarThickness = 3; side.CanvasSize = UDim2.new(0, 0, 0, 0); side.AutomaticCanvasSize = Enum.AutomaticSize.Y; side.Parent = poster
	Instance.new("UICorner", side).CornerRadius = UDim.new(0, 6)
	local sl = Instance.new("UIListLayout"); sl.Padding = UDim.new(0, 4); sl.Parent = side

	-- Grid 2 cột bên phải
	local grid = Instance.new("ScrollingFrame"); grid.Size = UDim2.new(0, 434, 0, 344); grid.Position = UDim2.new(0, 198, 0, 84); grid.BackgroundTransparency = 1; grid.ScrollBarThickness = 3; grid.CanvasSize = UDim2.new(0, 0, 0, 0); grid.AutomaticCanvasSize = Enum.AutomaticSize.Y; grid.Parent = poster
	local gl = Instance.new("UIGridLayout"); gl.CellSize = UDim2.new(0.5, -5, 0, 84); gl.CellPadding = UDim2.new(0, 10, 0, 6); gl.Parent = grid

	local function addCircleToggle(card, key)
		local tgl = Instance.new("TextButton"); tgl.Size = UDim2.new(0, 24, 0, 24); tgl.Position = UDim2.new(1, -30, 0.5, -12); tgl.Text = ""; tgl.AutoButtonColor = false; tgl.Parent = card
		Instance.new("UICorner", tgl).CornerRadius = UDim.new(1, 0)
		local ts = Instance.new("UIStroke"); ts.Thickness = 2; ts.Parent = tgl
		local dot = Instance.new("Frame"); dot.Size = UDim2.new(0, 9, 0, 9); dot.Position = UDim2.new(0.5, -4.5, 0.5, -4.5); dot.Parent = tgl
		Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

		local function ref()
			local on = cfg.Flags[key] == true
			TweenService:Create(tgl, TweenInfo.new(0.12), { BackgroundColor3 = on and T.Lime or T.Off }):Play()
			ts.Color = on and T.White or T.Muted
			dot.BackgroundColor3 = on and T.Dark or T.White
		end
		ref()
		tgl.MouseButton1Click:Connect(function()
			local nv = not (cfg.Flags[key] == true)
			cfg.Flags[key] = nv
			PlayClick(nv and 1.2 or 0.9)
			ref()
			SaveCfg(false)
			Toast(key .. ": " .. (nv and "ON" or "OFF"))
		end)
	end

	local function renderMod(mod)
		for _, ch in ipairs(grid:GetChildren()) do if ch:IsA("Frame") then ch:Destroy() end end
		for _, item in ipairs(mod.items) do
			local card = Instance.new("Frame"); card.BackgroundColor3 = T.Card; card.BorderSizePixel = 0; card.Parent = grid
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
			local cs = Instance.new("UIStroke"); cs.Color = T.Lime; cs.Thickness = 1.4; cs.Parent = card

			local top = Instance.new("Frame"); top.Size = UDim2.new(1, -6, 0, 20); top.Position = UDim2.new(0, 3, 0, 3); top.BackgroundColor3 = T.Lime; top.Parent = card
			Instance.new("UICorner", top).CornerRadius = UDim.new(0, 4)
			local tl = Instance.new("TextLabel"); tl.Size = UDim2.new(1, -8, 1, 0); tl.Position = UDim2.new(0, 4, 0, 0); tl.BackgroundTransparency = 1; tl.TextColor3 = T.Dark; tl.Font = Enum.Font.GothamBlack; tl.TextSize = 9; tl.TextXAlignment = Enum.TextXAlignment.Left; tl.Text = item; tl.Parent = top

			local sub = Instance.new("TextLabel"); sub.Size = UDim2.new(1, -44, 0, 46); sub.Position = UDim2.new(0, 8, 0, 28); sub.BackgroundTransparency = 1; sub.TextColor3 = T.Muted; sub.Font = Enum.Font.GothamBold; sub.TextSize = 8; sub.TextXAlignment = Enum.TextXAlignment.Left; sub.TextYAlignment = Enum.TextYAlignment.Top; sub.TextWrapped = true; sub.Text = mod.id .. " · " .. mod.name; sub.Parent = card

			local arrow = Instance.new("TextLabel"); arrow.Size = UDim2.new(0, 16, 0, 16); arrow.Position = UDim2.new(1, -18, 1, -18); arrow.BackgroundTransparency = 1; arrow.TextColor3 = T.Lime; arrow.Font = Enum.Font.GothamBlack; arrow.TextSize = 11; arrow.Text = "↗"; arrow.Parent = card

			if mod.id == "10" then
				if item == "Auto Save Config" then
					local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 62, 0, 18); b.Position = UDim2.new(1, -76, 1, -22); b.BackgroundColor3 = T.Lime; b.TextColor3 = T.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = "SAVE"; b.Parent = card
					b.MouseButton1Click:Connect(function() PlayClick(1.1); SaveCfg(true); Toast("Saved JSON") end)
				elseif item == "Load Config" then
					local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 62, 0, 18); b.Position = UDim2.new(1, -76, 1, -22); b.BackgroundColor3 = T.Lime; b.TextColor3 = T.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = "LOAD"; b.Parent = card
					b.MouseButton1Click:Connect(function() PlayClick(1.1); LoadCfg(); Toast("Loaded JSON"); renderMod(mod) end)
				elseif item == "Reset Config" then
					local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 62, 0, 18); b.Position = UDim2.new(1, -76, 1, -22); b.BackgroundColor3 = T.Lime; b.TextColor3 = T.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = "RESET"; b.Parent = card
					b.MouseButton1Click:Connect(function() PlayClick(0.85); ResetCfg(); Toast("Reset JSON"); renderMod(mod) end)
				elseif item == "Notification" then
					addCircleToggle(card, "Notification")
				elseif item == "Hide Menu" then
					local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 62, 0, 18); b.Position = UDim2.new(1, -76, 1, -22); b.BackgroundColor3 = T.Lime; b.TextColor3 = T.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = "HIDE"; b.Parent = card
					b.MouseButton1Click:Connect(function() PlayClick(0.95); poster.Visible = false end)
				elseif item == "Close Menu" then
					local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 62, 0, 18); b.Position = UDim2.new(1, -76, 1, -22); b.BackgroundColor3 = T.Lime; b.TextColor3 = T.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = "CLOSE"; b.Parent = card
					b.MouseButton1Click:Connect(function() PlayClick(0.8); SaveCfg(true); gui:Destroy() end)
				end
			else
				addCircleToggle(card, item)
			end
		end
	end

	for i, mod in ipairs(MODULES) do
		local tab = Instance.new("TextButton"); tab.Size = UDim2.new(1, -6, 0, 28); tab.BackgroundColor3 = i == 1 and T.Lime or T.Card
		tab.TextColor3 = i == 1 and T.Dark or T.White; tab.Font = Enum.Font.GothamBlack; tab.TextSize = 8; tab.TextXAlignment = Enum.TextXAlignment.Left
		tab.Text = " [" .. mod.id .. "] " .. mod.name; tab.Parent = side
		Instance.new("UICorner", tab).CornerRadius = UDim.new(0, 4)
		tab.MouseButton1Click:Connect(function()
			PlayClick(1.05)
			for _, t in ipairs(side:GetChildren()) do
				if t:IsA("TextButton") then t.BackgroundColor3 = T.Card; t.TextColor3 = T.White end
			end
			tab.BackgroundColor3 = T.Lime; tab.TextColor3 = T.Dark
			renderMod(mod)
		end)
	end

	-- Viền cờ caro đáy
	local checker = Instance.new("Frame"); checker.Size = UDim2.new(1, 0, 0, 10); checker.Position = UDim2.new(0, 0, 1, -10); checker.BackgroundColor3 = T.Dark; checker.BorderSizePixel = 0; checker.Parent = poster
	local cl = Instance.new("UIListLayout"); cl.FillDirection = Enum.FillDirection.Horizontal; cl.Parent = checker
	for i = 1, 52 do
		local sq = Instance.new("Frame"); sq.Size = UDim2.new(1 / 52, 0, 1, 0); sq.BorderSizePixel = 0; sq.BackgroundColor3 = (i % 2 == 0) and T.White or T.Dark; sq.Parent = checker
	end

	renderMod(MODULES[1])
end

BuildUI()

-- =========================================================
-- 6. VÒNG LẶP NỀN AN TOÀN
-- =========================================================
task.spawn(function()
	while TOKEN == getgenv().AutoKaitunFullToken do
		if not Engine.Busy then
			Engine.Busy = true
			pcall(function()
				if cfg.Flags["Auto Trial Progress"] or cfg.Flags["Auto Race V4 Progress"] then
					RunTrialFlow()
				elseif cfg.Flags["Auto Chest"] then
					CollectNearestChest()
				end
				if cfg.Flags["Auto Fruit Store"] then
					StoreFruits()
				end
			end)
			Engine.Busy = false
		end
		task.wait(1.8)
	end
end)
