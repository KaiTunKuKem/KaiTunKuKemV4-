-- KuKem Premium | Kaitun Blox Fruits UI & Manager (Delta / Mobile Executor)
-- Tự động chạy full ngay khi mở (không cần bật), Auto Farm Level thực tế, Toggle UI gọn, viền cam + trạng thái đỏ/xanh.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local SAVE_FILE = "KuKemPremium_Kaitun_Progress.json"
local CODE_SAVE_FILE = "KuKemPremium_Codes.json"

-- ================= AUTO-START STATE =================
local State = {
	Running = true,
	ActiveMode = "AUTO ALL",
	AutoStats = true,
	AutoFarmLevel = true,
	AutoRedeemCodes = true,
	MaxStatCap = 2800,
	Modules = {
		FarmLevel = true,
		CDK = true,
		SoulGuitar = true,
		PullLeverV4 = true,
		Godhuman = true,
	},
	Checklist = {
		MaxLevel = false,
		CDK = false,
		SoulGuitar = false,
		Godhuman = false,
		RaceV4 = false,
		CompletedAll = false,
	},
	Details = {
		Sea = "Checking...",
		Race = "Checking...",
		Yama = false,
		Tushita = false,
		MirrorFractal = false,
		BlueGear = false,
		PullLever = false,
		QuestStatus = "Auto Farm",
		CodesRedeemed = 0,
		LastCodeStatus = "Auto",
	},
}

local RedeemedCodes = {}

local BL_CODES = {
	"LIGHTNINGABUSE", "KITT_RESET", "SUB2OFFICIALNOOBIE", "AXIORE", "BIGNEWS",
	"BLUXXY", "CHANDLER", "ENYU_IS_PRO", "FUDD10", "FUDD10_V2",
	"GANTZMAS_XP", "JCWK", "KITT_GAMING", "MAGICBUS", "STARCODEHEO",
	"STRAWHATMAINE", "SUB2CAPTAINMAUI", "SUB2DAIGROCK", "SUB2FER999",
	"SUB2GAMERROBOT_EXP1", "SUB2GAMERROBOT_RESET1", "SUB2NOOBMASTER123",
	"SUB2UNCLEKIZARU", "TANTAIGaming", "THEGREATACE",
}

local function safeWriteFile(name, data)
	if typeof(writefile) == "function" then pcall(writefile, name, data) end
end

local function safeReadFile(name)
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local ok, exists = pcall(isfile, name)
		if ok and exists then
			local rOk, content = pcall(readfile, name)
			if rOk and type(content) == "string" then return content end
		end
	end
	return nil
end

local function saveCodes()
	local ok, encoded = pcall(function() return HttpService:JSONEncode(RedeemedCodes) end)
	if ok then safeWriteFile(CODE_SAVE_FILE, encoded) end
end

local function loadCodes()
	local raw = safeReadFile(CODE_SAVE_FILE)
	if not raw then return end
	local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
	if ok and type(decoded) == "table" then RedeemedCodes = decoded end
end

local function saveProgress()
	local payload = {
		Modules = State.Modules,
		Checklist = State.Checklist,
		Details = State.Details,
		AutoStats = State.AutoStats,
		AutoFarmLevel = State.AutoFarmLevel,
		SavedAt = os.date("%Y-%m-%d %H:%M:%S"),
	}
	local ok, encoded = pcall(function() return HttpService:JSONEncode(payload) end)
	if ok then safeWriteFile(SAVE_FILE, encoded) end
	saveCodes()
end

local function loadProgress()
	local raw = safeReadFile(SAVE_FILE)
	if raw then
		local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(decoded) == "table" then
			for k, v in pairs(decoded.Checklist or {}) do
				if State.Checklist[k] ~= nil then State.Checklist[k] = v end
			end
			for k, v in pairs(decoded.Details or {}) do
				if State.Details[k] ~= nil then State.Details[k] = v end
			end
		end
	end
	loadCodes()
end

loadProgress()

-- ================= REMOTES & STATS =================
local function getCommF()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	return remotes and remotes:FindFirstChild("CommF_") or nil
end

local function getRedeemRemote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then return nil end
	for _, name in ipairs({ "Redeem", "RedeemCode", "Codes" }) do
		local r = remotes:FindFirstChild(name)
		if r and r:IsA("RemoteFunction") then return r end
	end
	return nil
end

local function getBasicStats()
	local level, beli, frags = 1, 0, 0
	local data = LocalPlayer:FindFirstChild("Data")
	if data then
		if data:FindFirstChild("Level") then level = tonumber(data.Level.Value) or 1 end
		if data:FindFirstChild("Beli") then beli = tonumber(data.Beli.Value) or 0 end
		if data:FindFirstChild("Fragments") then frags = tonumber(data.Fragments.Value) or 0 end
	end
	return level, beli, frags
end

local function getStatPoints()
	local points, melee, defense, sword = 0, 0, 0, 0
	local data = LocalPlayer:FindFirstChild("Data")
	if data and data:FindFirstChild("Points") then points = tonumber(data.Points.Value) or 0 end
	local stats = LocalPlayer:FindFirstChild("Stats") or (data and data:FindFirstChild("Stats"))
	if stats then
		if stats:FindFirstChild("Melee") and stats.Melee:FindFirstChild("Level") then melee = tonumber(stats.Melee.Level.Value) or 0 end
		if stats:FindFirstChild("Defense") and stats.Defense:FindFirstChild("Level") then defense = tonumber(stats.Defense.Level.Value) or 0 end
		if stats:FindFirstChild("Sword") and stats.Sword:FindFirstChild("Level") then sword = tonumber(stats.Sword.Level.Value) or 0 end
	end
	return points, melee, defense, sword
end

local function hasTool(name)
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp and bp:FindFirstChild(name) then return true end
	local char = LocalPlayer.Character
	if char and char:FindFirstChild(name) then return true end
	return false
end

local function getSeaName()
	local id = game.PlaceId
	if id == 2753915549 then return "Sea 1" end
	if id == 4442272183 then return "Sea 2" end
	if id == 7449423635 then return "Sea 3" end
	return "Sea ?"
end

-- ================= AUTO STATS (MELEE -> DEFENSE -> SWORD) =================
local function runAutoStatsStep()
	if not State.AutoStats then return end
	local points, melee, defense, sword = getStatPoints()
	if points <= 0 then return end
	local cap = State.MaxStatCap
	local target = (melee < cap and "Melee") or (defense < cap and "Defense") or (sword < cap and "Sword") or nil
	if not target then return end
	local comm = getCommF()
	if comm then
		pcall(function() comm:InvokeServer("AddPoint", target, math.min(points, 25)) end)
	end
end

-- ================= AUTO REDEEM CODES =================
local isRedeeming = false
local function redeemAllCodes(force)
	if isRedeeming then return end
	isRedeeming = true
	task.spawn(function()
		local comm = getCommF()
		local rf = getRedeemRemote()
		local added = 0
		for _, code in ipairs(BL_CODES) do
			if force or not RedeemedCodes[code] then
				if rf then pcall(function() rf:InvokeServer(code) end)
				elseif comm then pcall(function() comm:InvokeServer("RedeemCode", code) end) end
				RedeemedCodes[code] = true
				added += 1
				State.Details.CodesRedeemed += 1
				State.Details.LastCodeStatus = code
				task.wait(0.4)
			end
		end
		saveCodes()
		State.Details.LastCodeStatus = added > 0 and ("+" .. added) or "OK"
		isRedeeming = false
	end)
end

-- ================= AUTO FARM LEVEL (THỰC TẾ) =================
local function getQuestByLevel(level)
	local sea = getSeaName()
	if sea == "Sea 1" then
		if level < 10 then return "BanditQuestLv1", 1, "Bandit", CFrame.new(1059, 17, 1544) end
		if level < 15 then return "JungleQuest", 1, "Monkey", CFrame.new(-1598, 37, 153) end
		if level < 30 then return "BuggyQuest1", 1, "Pirate", CFrame.new(-1141, 4, 3828) end
		return "DesertQuest", 1, "Desert Bandit", CFrame.new(894, 6, 4390)
	elseif sea == "Sea 2" then
		if level < 725 then return "Area1Quest", 1, "Raider", CFrame.new(-427, 73, 1835) end
		return "Area2Quest", 1, "Mercenary", CFrame.new(635, 73, 918)
	else
		if level < 1525 then return "PiratePortQuest", 1, "Pirate Millionaire", CFrame.new(-290, 43, 5580) end
		return "AmazonQuest", 1, "Amazon Warrior", CFrame.new(5832, 51, -1105)
	end
end

local function moveTo(cf)
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = cf
end

local function equipWeapon()
	local char = LocalPlayer.Character
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if not char or not bp then return end
	if char:FindFirstChildOfClass("Tool") then return end
	for _, tool in ipairs(bp:GetChildren()) do
		if tool:IsA("Tool") and (tool.ToolTip == "Melee" or tool.ToolTip == "Sword" or tool.Name:find("Combat") or tool.Name:find("Katana")) then
			tool.Parent = char
			break
		end
	end
end

local function getQuestGui()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	local q = main and main:FindFirstChild("Quest")
	return q and q.Visible or false
end

local function findNearestEnemy(mobName)
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return nil end
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local best, bestDist = nil, math.huge
	for _, m in ipairs(enemies:GetChildren()) do
		local hum = m:FindFirstChildOfClass("Humanoid")
		local root = m:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 and (not mobName or m.Name:find(mobName, 1, true)) then
			local d = (root.Position - hrp.Position).Magnitude
			if d < bestDist then best, bestDist = m, d end
		end
	end
	return best
end

local function runAutoFarmLevelStep()
	if not (State.Running and State.AutoFarmLevel) then return end
	local level = getBasicStats()
	if level >= State.MaxStatCap then
		State.Checklist.MaxLevel = true
		State.Details.QuestStatus = "MAX LV"
		return
	end

	local qName, qNum, mobName, qPos = getQuestByLevel(level)
	local comm = getCommF()

	if not getQuestGui() then
		State.Details.QuestStatus = "Nhận Q: " .. qName
		moveTo(qPos)
		if comm then
			pcall(function() comm:InvokeServer("StartQuest", qName, qNum) end)
		end
		return
	end

	local enemy = findNearestEnemy(mobName)
	if enemy and enemy:FindFirstChild("HumanoidRootPart") then
		State.Details.QuestStatus = "Farm: " .. enemy.Name
		equipWeapon()
		local targetPos = enemy.HumanoidRootPart.CFrame * CFrame.new(0, 12, 0) * CFrame.Angles(math.rad(-90), 0, 0)
		moveTo(targetPos)
		pcall(function()
			local char = LocalPlayer.Character
			local tool = char and char:FindFirstChildOfClass("Tool")
			if tool then tool:Activate() end
		end)
	else
		State.Details.QuestStatus = "Tìm: " .. mobName
		moveTo(qPos * CFrame.new(0, 25, 0))
	end
end

-- ================= CHECKLIST UPDATE =================
local function refreshChecklist()
	local level = getBasicStats()
	State.Details.Sea = getSeaName()
	local race = LocalPlayer:FindFirstChild("Data") and LocalPlayer:FindFirstChild("Data"):FindFirstChild("Race")
	State.Details.Race = race and tostring(race.Value) or "Human"
	State.Details.Yama = hasTool("Yama") or State.Details.Yama
	State.Details.Tushita = hasTool("Tushita") or State.Details.Tushita

	State.Checklist.MaxLevel = (level >= State.MaxStatCap) or State.Checklist.MaxLevel
	State.Checklist.CDK = hasTool("Cursed Dual Katana") or State.Checklist.CDK
	State.Checklist.SoulGuitar = hasTool("Soul Guitar") or State.Checklist.SoulGuitar
	State.Checklist.Godhuman = hasTool("Godhuman") or State.Checklist.Godhuman
	State.Checklist.RaceV4 = State.Details.PullLever and State.Checklist.RaceV4
	State.Checklist.CompletedAll = State.Checklist.MaxLevel and State.Checklist.CDK and State.Checklist.SoulGuitar and State.Checklist.Godhuman and State.Checklist.RaceV4
end

-- ================= COMPACT UI + TOGGLE =================
local COLORS = {
	Bg = Color3.fromRGB(16, 18, 24),
	Panel = Color3.fromRGB(24, 27, 36),
	Card = Color3.fromRGB(32, 36, 48),
	Orange = Color3.fromRGB(255, 138, 0),
	OrangeSoft = Color3.fromRGB(255, 185, 75),
	Text = Color3.fromRGB(245, 247, 250),
	Red = Color3.fromRGB(235, 64, 52),
	Green = Color3.fromRGB(46, 204, 113),
	Btn = Color3.fromRGB(40, 45, 60),
}

local parentGui = (typeof(gethui) == "function" and gethui()) or CoreGui
local old = parentGui:FindFirstChild("KuKemPremium_UI")
if old then old:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "KuKemPremium_UI"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = parentGui

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = obj
end

local function stroke(obj, col, t)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = t or 1.5
	s.Parent = obj
end

-- Nút Toggle UI nổi (góc trên trái, kéo được)
local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(0, 118, 0, 34)
ToggleBtn.Position = UDim2.new(0, 12, 0, 12)
ToggleBtn.BackgroundColor3 = COLORS.Panel
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.TextSize = 12
ToggleBtn.TextColor3 = COLORS.OrangeSoft
ToggleBtn.Text = "✦ KuKem UI"
ToggleBtn.Active = true
ToggleBtn.Draggable = true
ToggleBtn.Parent = ScreenGui
corner(ToggleBtn, 8)
stroke(ToggleBtn, COLORS.Orange, 2)

-- Khung chính gọn (540x320)
local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 540, 0, 320)
Main.Position = UDim2.new(0.5, -270, 0.5, -160)
Main.BackgroundColor3 = COLORS.Bg
Main.BorderSizePixel = 0
Main.Active = true
Main.Draggable = true
Main.Parent = ScreenGui
corner(Main, 10)
stroke(Main, COLORS.Orange, 2.2)

ToggleBtn.MouseButton1Click:Connect(function()
	Main.Visible = not Main.Visible
end)

local Top = Instance.new("Frame")
Top.Size = UDim2.new(1, -12, 0, 38)
Top.Position = UDim2.new(0, 6, 0, 6)
Top.BackgroundColor3 = COLORS.Panel
Top.Parent = Main
corner(Top, 7)
stroke(Top, COLORS.OrangeSoft, 1)

local TopTitle = Instance.new("TextLabel")
TopTitle.Size = UDim2.new(0.7, -8, 1, 0)
TopTitle.Position = UDim2.new(0, 10, 0, 0)
TopTitle.BackgroundTransparency = 1
TopTitle.Font = Enum.Font.GothamBold
TopTitle.TextSize = 13
TopTitle.TextXAlignment = Enum.TextXAlignment.Left
TopTitle.TextColor3 = COLORS.OrangeSoft
TopTitle.Text = "KuKem Premium • Kaitun Full A-Z"
TopTitle.Parent = Top

local Pill = Instance.new("TextLabel")
Pill.Size = UDim2.new(0.28, -4, 0, 24)
Pill.Position = UDim2.new(0.71, 0, 0.5, -12)
Pill.BackgroundColor3 = COLORS.Green
Pill.Font = Enum.Font.GothamBold
Pill.TextSize = 11
Pill.TextColor3 = Color3.new(1, 1, 1)
Pill.Text = "AUTO ON"
Pill.Parent = Top
corner(Pill, 6)

-- Cột trái: Stats + Nút nhanh
local Left = Instance.new("Frame")
Left.Size = UDim2.new(0.52, -9, 1, -56)
Left.Position = UDim2.new(0, 6, 0, 50)
Left.BackgroundColor3 = COLORS.Panel
Left.Parent = Main
corner(Left, 8)
stroke(Left, COLORS.Orange, 1.2)

local StatsBox = Instance.new("TextLabel")
StatsBox.Size = UDim2.new(1, -12, 0, 74)
StatsBox.Position = UDim2.new(0, 6, 0, 6)
StatsBox.BackgroundColor3 = COLORS.Card
StatsBox.Font = Enum.Font.Code
StatsBox.TextSize = 11
StatsBox.TextXAlignment = Enum.TextXAlignment.Left
StatsBox.TextYAlignment = Enum.TextYAlignment.Top
StatsBox.TextColor3 = COLORS.Text
StatsBox.Text = "Loading..."
StatsBox.Parent = Left
corner(StatsBox, 6)
stroke(StatsBox, COLORS.OrangeSoft, 1)

local Grid = Instance.new("Frame")
Grid.Size = UDim2.new(1, -12, 1, -90)
Grid.Position = UDim2.new(0, 6, 0, 86)
Grid.BackgroundTransparency = 1
Grid.Parent = Left

local gl = Instance.new("UIGridLayout")
gl.CellSize = UDim2.new(0.5, -3, 0, 30)
gl.CellPadding = UDim2.new(0, 6, 0, 6)
gl.Parent = Grid

local function addBtn(text, fn)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = COLORS.Btn
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = COLORS.Text
	b.Text = text
	b.Parent = Grid
	corner(b, 5)
	stroke(b, COLORS.Orange, 1)
	b.MouseButton1Click:Connect(fn)
end

addBtn("AUTO FARM: ON/OFF", function() State.AutoFarmLevel = not State.AutoFarmLevel end)
addBtn("STATS M→D→S", function() State.AutoStats = not State.AutoStats end)
addBtn("ALL CODES", function() redeemAllCodes(true) end)
addBtn("SAVE PROG", function() saveProgress() end)
addBtn("PAUSE / RUN", function() State.Running = not State.Running end)
addBtn("HIDE UI", function() Main.Visible = false end)

-- Cột phải: Checklist đỏ/xanh (giống mẫu ảnh)
local Right = Instance.new("Frame")
Right.Size = UDim2.new(0.48, -9, 1, -56)
Right.Position = UDim2.new(0.52, 3, 0, 50)
Right.BackgroundColor3 = COLORS.Panel
Right.Parent = Main
corner(Right, 8)
stroke(Right, COLORS.Orange, 1.2)

local RightTitle = Instance.new("TextLabel")
RightTitle.Size = UDim2.new(1, -12, 0, 24)
RightTitle.Position = UDim2.new(0, 6, 0, 6)
RightTitle.BackgroundTransparency = 1
RightTitle.Font = Enum.Font.GothamBold
RightTitle.TextSize = 12
RightTitle.TextXAlignment = Enum.TextXAlignment.Left
RightTitle.TextColor3 = COLORS.OrangeSoft
RightTitle.Text = "MỤC TIÊU (ĐỎ = CHƯA | XANH = ĐẠT)"
RightTitle.Parent = Right

local Rows = {}
local Goals = {
	{ "MaxLevel", "MAX LEVEL" },
	{ "CDK", "CURSED DUAL KATANA" },
	{ "SoulGuitar", "SOUL GUITAR" },
	{ "Godhuman", "GODHUMAN" },
	{ "RaceV4", "RACE V4" },
	{ "CompletedAll", "HOÀN THÀNH TOÀN BỘ" },
}

for i, g in ipairs(Goals) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -12, 0, 30)
	row.Position = UDim2.new(0, 6, 0, 32 + (i - 1) * 34)
	row.BackgroundColor3 = COLORS.Card
	row.Parent = Right
	corner(row, 6)

	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, 10, 0, 10)
	dot.Position = UDim2.new(0, 10, 0.5, -5)
	dot.BackgroundColor3 = COLORS.Red
	dot.Parent = row
	corner(dot, 999)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -30, 1, 0)
	lbl.Position = UDim2.new(0, 26, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = COLORS.Red
	lbl.Text = "✓ " .. g[2]
	lbl.Parent = row

	Rows[g[1]] = { dot = dot, lbl = lbl }
end

-- ================= AUTO LOOPS (CHẠY NGAY KHÔNG CẦN BẬT) =================
if State.AutoRedeemCodes then
	task.delay(1, function() redeemAllCodes(false) end)
end

task.spawn(function()
	while ScreenGui.Parent do
		runAutoStatsStep()
		runAutoFarmLevelStep()
		task.wait(0.25)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		refreshChecklist()
		local lv, beli, frags = getBasicStats()
		local pts, m, d, s = getStatPoints()

		Pill.Text = State.Running and "AUTO ON" or "PAUSED"
		Pill.BackgroundColor3 = State.Running and COLORS.Green or COLORS.Red

		StatsBox.Text = string.format(
			" Lv:%d | %s | %s\n M:%d D:%d S:%d (Pts:%d)\n %s | Code:%s",
			lv, State.Details.Sea, State.Details.Race,
			m, d, s, pts,
			State.Details.QuestStatus, State.Details.LastCodeStatus
		)

		for key, r in pairs(Rows) do
			local ok = State.Checklist[key] == true
			local col = ok and COLORS.Green or COLORS.Red
			r.dot.BackgroundColor3 = col
			r.lbl.TextColor3 = col
		end

		task.wait(0.6)
	end
end)
