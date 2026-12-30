-- KuKem Premium | Kaitun Blox Fruits (Delta / Mobile Executor)
-- Fix: Auto Quest, Gom quái (Gather), Đánh quái (Fast Attack), Tăng phạm vi sát thương

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local SAVE_FILE = "KuKemPremium_Kaitun_Progress.json"
local CODE_SAVE_FILE = "KuKemPremium_Codes.json"

-- ================= AUTO-START STATE =================
local State = {
	Running = true,
	AutoStats = true,
	AutoFarmLevel = true,
	AutoGather = true,
	AutoAttack = true,
	AutoRedeemCodes = true,
	DamageRangeEnabled = true,
	DamageRange = 85, -- 45 / 85 / 140 studs
	MaxStatCap = 2800,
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
		PullLever = false,
		QuestStatus = "Init...",
		MobCount = 0,
		LastCodeStatus = "Auto",
	},
}

local RangePresets = { 45, 85, 140 }
local rangeIndex = 2
local RedeemedCodes = {}
local ExpandedParts = {} -- [BasePart] = Vector3 originalSize
local lastQuestAttempt = 0

local BL_CODES = {
	"LIGHTNINGABUSE", "KITT_RESET", "SUB2OFFICIALNOOBIE", "AXIORE", "BIGNEWS",
	"BLUXXY", "CHANDLER", "ENYU_IS_PRO", "FUDD10", "FUDD10_V2",
	"GANTZMAS_XP", "JCWK", "KITT_GAMING", "MAGICBUS", "STARCODEHEO",
	"STRAWHATMAINE", "SUB2CAPTAINMAUI", "SUB2DAIGROCK", "SUB2FER999",
	"SUB2GAMERROBOT_EXP1", "SUB2GAMERROBOT_RESET1", "SUB2NOOBMASTER123",
	"SUB2UNCLEKIZARU", "TANTAIGaming", "THEGREATACE",
}

-- ================= FILE IO =================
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
		Checklist = State.Checklist,
		Details = State.Details,
		DamageRange = State.DamageRange,
		SavedAt = os.date("%Y-%m-%d %H:%M:%S"),
	}
	local ok, encoded = pcall(function() return HttpService:JSONEncode(payload) end)
	if ok then safeWriteFile(SAVE_FILE, encoded) end
	saveCodes()
	State.Details.QuestStatus = "Đã lưu!"
end

local function loadProgress()
	local raw = safeReadFile(SAVE_FILE)
	if raw then
		local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(decoded) == "table" then
			for k, v in pairs(decoded.Checklist or {}) do
				if State.Checklist[k] ~= nil then State.Checklist[k] = v end
			end
			if type(decoded.DamageRange) == "number" then
				State.DamageRange = decoded.DamageRange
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

local function getSeaName()
	local id = game.PlaceId
	if id == 2753915549 then return "Sea 1" end
	if id == 4442272183 then return "Sea 2" end
	if id == 7449423635 then return "Sea 3" end
	return "Sea ?"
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
				State.Details.LastCodeStatus = code
				task.wait(0.35)
			end
		end
		saveCodes()
		State.Details.LastCodeStatus = added > 0 and ("+" .. added) or "OK"
		isRedeeming = false
	end)
end

-- ================= QUEST & FARM HELPERS =================
local function getQuestByLevel(level)
	local sea = getSeaName()
	if sea == "Sea 1" then
		if level < 10 then return "BanditQuestLv1", 1, "Bandit", CFrame.new(1059, 17, 1544) end
		if level < 15 then return "JungleQuest", 1, "Monkey", CFrame.new(-1598, 37, 153) end
		if level < 30 then return "BuggyQuest1", 1, "Pirate", CFrame.new(-1141, 4, 3828) end
		if level < 60 then return "DesertQuest", 1, "Desert Bandit", CFrame.new(894, 6, 4390) end
		if level < 90 then return "SnowQuest", 1, "Snow Bandit", CFrame.new(1389, 87, -1298) end
		return "MarineQuest2", 1, "Chief Petty Officer", CFrame.new(-4840, 43, 4295)
	elseif sea == "Sea 2" then
		if level < 725 then return "Area1Quest", 1, "Raider", CFrame.new(-427, 73, 1835) end
		if level < 775 then return "Area2Quest", 1, "Mercenary", CFrame.new(635, 73, 918) end
		return "MarineQuest3", 1, "Marine Lieutenant", CFrame.new(-2440, 73, -3217)
	else
		if level < 1525 then return "PiratePortQuest", 1, "Pirate Millionaire", CFrame.new(-290, 43, 5580) end
		if level < 1575 then return "AmazonQuest", 1, "Amazon Warrior", CFrame.new(5832, 51, -1105) end
		return "MarineTreeIsland", 1, "Marine Commodore", CFrame.new(2179, 123, -6740)
	end
end

local function hasActiveQuest()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	if not pg then return false end
	local main = pg:FindFirstChild("Main")
	if not main then return false end
	local quest = main:FindFirstChild("Quest")
	if quest and quest:IsA("GuiObject") and quest.Visible then
		return true
	end
	local qFrame = main:FindFirstChild("QuestFrame")
	if qFrame and qFrame:IsA("GuiObject") and qFrame.Visible then
		return true
	end
	return false
end

local function ensureHRP()
	local char = LocalPlayer.Character
	if not char then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not hrp then return nil end
	return char, hum, hrp
end

local function moveTo(cf)
	local _, _, hrp = ensureHRP()
	if not hrp then return end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = cf
end

local function equipWeapon()
	local char = LocalPlayer.Character
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if not char or not bp then return end
	local equipped = char:FindFirstChildOfClass("Tool")
	if equipped then return equipped end

	local priority = { "Melee", "Sword", "Blox Fruit" }
	for _, kind in ipairs(priority) do
		for _, tool in ipairs(bp:GetChildren()) do
			if tool:IsA("Tool") and (tool.ToolTip == kind or kind == "Melee") then
				tool.Parent = char
				return tool
			end
		end
	end
	return nil
end

local function matchesMob(model, mobName)
	if not mobName or mobName == "" then return true end
	local lowerName = string.lower(model.Name)
	local lowerTarget = string.lower(mobName)
	return string.find(lowerName, lowerTarget, 1, true) ~= nil
end

-- ================= TĂNG PHẠM VI SÁT THƯƠNG & GOM QUÁI =================
local function applyDamageRange(enemy, hrp)
	if not State.DamageRangeEnabled or not hrp then return end
	local scale = math.clamp(State.DamageRange / 20, 1.5, 8.5)
	if not ExpandedParts[hrp] then
		ExpandedParts[hrp] = hrp.Size
	end
	local base = ExpandedParts[hrp]
	local targetSize = Vector3.new(
		math.clamp(base.X * scale, 18, 65),
		math.clamp(base.Y * scale, 18, 65),
		math.clamp(base.Z * scale, 18, 65)
	)
	pcall(function()
		hrp.Size = targetSize
		hrp.Transparency = 1
		hrp.CanCollide = false
	end)
	for _, part in ipairs(enemy:GetChildren()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			pcall(function() part.CanCollide = false end)
		end
	end
end

local function restoreExpandedParts()
	for part, origSize in pairs(ExpandedParts) do
		if part and part.Parent then
			pcall(function()
				part.Size = origSize
			end)
		end
		ExpandedParts[part] = nil
	end
end

local function setSimulationRadius()
	pcall(function()
		if typeof(sethiddenproperty) == "function" then
			sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
			sethiddenproperty(LocalPlayer, "MaxSimulationRadius", math.huge)
		end
	end)
end

local function gatherAndFindEnemies(centerPos, mobName)
	local enemiesFolder = Workspace:FindFirstChild("Enemies")
	if not enemiesFolder then return nil, 0 end

	local radius = State.DamageRangeEnabled and State.DamageRange or 35
	local gatherSpot = centerPos + Vector3.new(0, -4, -6)
	local valid = {}

	for _, mob in ipairs(enemiesFolder:GetChildren()) do
		local hum = mob:FindFirstChildOfClass("Humanoid")
		local root = mob:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 and matchesMob(mob, mobName) then
			local dist = (root.Position - centerPos).Magnitude
			if dist <= radius then
				table.insert(valid, { mob = mob, hum = hum, root = root, dist = dist })
			end
		end
	end

	table.sort(valid, function(a, b) return a.dist < b.dist end)

	if State.AutoGather and #valid > 0 then
		setSimulationRadius()
		for i, entry in ipairs(valid) do
			local offset = Vector3.new(((i % 3) - 1) * 2.2, 0, -math.floor(i / 3) * 2.2)
			pcall(function()
				entry.root.AssemblyLinearVelocity = Vector3.zero
				entry.root.AssemblyAngularVelocity = Vector3.zero
				entry.root.CanCollide = false
				entry.root.CFrame = CFrame.new(gatherSpot + offset)
			end)
			applyDamageRange(entry.mob, entry.root)
		end
	end

	return valid[1] and valid[1].mob or nil, #valid
end

-- ================= AUTO ĐÁNH QUÁI =================
local function performAttack(tool)
	if not State.AutoAttack then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
		task.wait(0.02)
		VirtualUser:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
	end)
	if tool then
		pcall(function() tool:Activate() end)
	end
end

-- ================= AUTO FARM LEVEL + QUEST LOOP =================
local function runAutoFarmLevelStep()
	if not (State.Running and State.AutoFarmLevel) then
		restoreExpandedParts()
		return
	end

	local char, hum, hrp = ensureHRP()
	if not hrp then
		State.Details.QuestStatus = "Chờ nhân vật..."
		return
	end

	local level = getBasicStats()
	if level >= State.MaxStatCap then
		State.Checklist.MaxLevel = true
		State.Details.QuestStatus = "MAX LEVEL"
		restoreExpandedParts()
		return
	end

	local qName, qNum, mobName, qPos = getQuestByLevel(level)
	local comm = getCommF()

	-- 1. Tự nhận nhiệm vụ
	if not hasActiveQuest() then
		State.Details.QuestStatus = "Nhận Q: " .. qName
		moveTo(qPos * CFrame.new(0, 3, 0))
		if comm and (os.clock() - lastQuestAttempt) >= 1.2 then
			lastQuestAttempt = os.clock()
			pcall(function() comm:InvokeServer("StartQuest", qName, qNum) end)
		end
		return
	end

	-- 2. Gom quái & mở rộng phạm vi sát thương quanh vị trí farm
	local farmAnchor = qPos
	local enemiesFolder = Workspace:FindFirstChild("Enemies")
	if enemiesFolder then
		for _, mob in ipairs(enemiesFolder:GetChildren()) do
			local mHum = mob:FindFirstChildOfClass("Humanoid")
			local mRoot = mob:FindFirstChild("HumanoidRootPart")
			if mHum and mRoot and mHum.Health > 0 and matchesMob(mob, mobName) then
				farmAnchor = mRoot.Position
				break
			end
		end
	end

	local targetMob, count = gatherAndFindEnemies(farmAnchor, mobName)
	State.Details.MobCount = count

	if targetMob and targetMob:FindFirstChild("HumanoidRootPart") then
		local tRoot = targetMob.HumanoidRootPart
		State.Details.QuestStatus = string.format("Đánh %s (%d)", targetMob.Name, count)
		local tool = equipWeapon()
		local hoverCF = CFrame.lookAt(tRoot.Position + Vector3.new(0, 14, 0), tRoot.Position)
		moveTo(hoverCF)
		performAttack(tool)
	else
		State.Details.QuestStatus = "Tìm quái: " .. mobName
		moveTo(qPos * CFrame.new(0, 22, 0))
	end
end

-- Noclip khi đang farm
local noclipConn = RunService.Stepped:Connect(function()
	if not State.Running or not State.AutoFarmLevel then return end
	local char = LocalPlayer.Character
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			part.CanCollide = false
		end
	end
end)

-- ================= CHECKLIST =================
local function refreshChecklist()
	local level = getBasicStats()
	State.Details.Sea = getSeaName()
	local race = LocalPlayer:FindFirstChild("Data") and LocalPlayer:FindFirstChild("Data"):FindFirstChild("Race")
	State.Details.Race = race and tostring(race.Value) or "Human"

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

local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 560, 0, 345)
Main.Position = UDim2.new(0.5, -280, 0.5, -172)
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

ScreenGui.Destroying:Connect(function()
	if noclipConn then noclipConn:Disconnect() end
	restoreExpandedParts()
end)

local Top = Instance.new("Frame")
Top.Size = UDim2.new(1, -12, 0, 38)
Top.Position = UDim2.new(0, 6, 0, 6)
Top.BackgroundColor3 = COLORS.Panel
Top.Parent = Main
corner(Top, 7)
stroke(Top, COLORS.OrangeSoft, 1)

local TopTitle = Instance.new("TextLabel")
TopTitle.Size = UDim2.new(0.72, -8, 1, 0)
TopTitle.Position = UDim2.new(0, 10, 0, 0)
TopTitle.BackgroundTransparency = 1
TopTitle.Font = Enum.Font.GothamBold
TopTitle.TextSize = 13
TopTitle.TextXAlignment = Enum.TextXAlignment.Left
TopTitle.TextColor3 = COLORS.OrangeSoft
TopTitle.Text = "KuKem Premium • Kaitun Full A-Z"
TopTitle.Parent = Top

local Pill = Instance.new("TextLabel")
Pill.Size = UDim2.new(0.26, -4, 0, 24)
Pill.Position = UDim2.new(0.73, 0, 0.5, -12)
Pill.BackgroundColor3 = COLORS.Green
Pill.Font = Enum.Font.GothamBold
Pill.TextSize = 11
Pill.TextColor3 = Color3.new(1, 1, 1)
Pill.Text = "AUTO ON"
Pill.Parent = Top
corner(Pill, 6)

local Left = Instance.new("Frame")
Left.Size = UDim2.new(0.54, -9, 1, -56)
Left.Position = UDim2.new(0, 6, 0, 50)
Left.BackgroundColor3 = COLORS.Panel
Left.Parent = Main
corner(Left, 8)
stroke(Left, COLORS.Orange, 1.2)

local StatsBox = Instance.new("TextLabel")
StatsBox.Size = UDim2.new(1, -12, 0, 82)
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
Grid.Size = UDim2.new(1, -12, 1, -98)
Grid.Position = UDim2.new(0, 6, 0, 94)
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
	return b
end

addBtn("FARM: ON/OFF", function() State.AutoFarmLevel = not State.AutoFarmLevel end)
addBtn("GOM QUÁI: ON/OFF", function() State.AutoGather = not State.AutoGather end)
addBtn("ĐÁNH: ON/OFF", function() State.AutoAttack = not State.AutoAttack end)
local rangeBtn = addBtn("RANGE: 85", function()
	rangeIndex = (rangeIndex % #RangePresets) + 1
	State.DamageRange = RangePresets[rangeIndex]
	State.DamageRangeEnabled = true
end)
addBtn("STATS M→D→S", function() State.AutoStats = not State.AutoStats end)
addBtn("ALL CODES", function() redeemAllCodes(true) end)
addBtn("SAVE PROG", function() saveProgress() end)
addBtn("PAUSE / RUN", function()
	State.Running = not State.Running
	if not State.Running then restoreExpandedParts() end
end)

local Right = Instance.new("Frame")
Right.Size = UDim2.new(0.46, -9, 1, -56)
Right.Position = UDim2.new(0.54, 3, 0, 50)
Right.BackgroundColor3 = COLORS.Panel
Right.Parent = Main
corner(Right, 8)
stroke(Right, COLORS.Orange, 1.2)

local RightTitle = Instance.new("TextLabel")
RightTitle.Size = UDim2.new(1, -12, 0, 24)
RightTitle.Position = UDim2.new(0, 6, 0, 6)
RightTitle.BackgroundTransparency = 1
RightTitle.Font = Enum.Font.GothamBold
RightTitle.TextSize = 11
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
	row.Size = UDim2.new(1, -12, 0, 32)
	row.Position = UDim2.new(0, 6, 0, 34 + (i - 1) * 38)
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

-- ================= AUTO LOOPS =================
if State.AutoRedeemCodes then
	task.delay(1, function() redeemAllCodes(false) end)
end

task.spawn(function()
	while ScreenGui.Parent do
		runAutoStatsStep()
		runAutoFarmLevelStep()
		task.wait(0.18)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		refreshChecklist()
		local lv = getBasicStats()
		local pts, m, d, s = getStatPoints()

		Pill.Text = State.Running and "AUTO ON" or "PAUSED"
		Pill.BackgroundColor3 = State.Running and COLORS.Green or COLORS.Red
		rangeBtn.Text = string.format("RANGE: %d", State.DamageRange)

		StatsBox.Text = string.format(
			" Lv:%d | %s | %s | Mobs:%d\n M:%d D:%d S:%d (Pts:%d)\n %s | Code:%s",
			lv, State.Details.Sea, State.Details.Race, State.Details.MobCount,
			m, d, s, pts,
			State.Details.QuestStatus, State.Details.LastCodeStatus
		)

		for key, r in pairs(Rows) do
			local ok = State.Checklist[key] == true
			local col = ok and COLORS.Green or COLORS.Red
			r.dot.BackgroundColor3 = col
			r.lbl.TextColor3 = col
		end

		task.wait(0.5)
	end
end)
