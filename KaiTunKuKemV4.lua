-- KuKem Premium | Kaitun Blox Fruits (Delta / Mobile Executor)
-- Fix: Auto Farm (Quest + Tween/Move + Equip + Skill), Tăng OE (Fast Attack / Combo / No-CD), Gom quái (Bring Mob), Status Box

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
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
	AutoOE = true, -- Tăng OE: Fast Attack + Skill Z/X/C/V + Hitbox
	AutoRedeemCodes = true,
	DamageRange = 110, -- 55 / 110 / 180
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
		QuestName = "None",
		QuestStatus = "Init...",
		StatusLine = "Booting KuKem Premium...",
		OEStatus = "OE: ON",
		GatherStatus = "Gather: 0",
		MobCount = 0,
		LastCodeStatus = "Auto",
	},
}

local Logs = {}
local function pushStatus(msg)
	State.Details.StatusLine = msg
	table.insert(Logs, 1, os.date("%H:%M:%S") .. " | " .. msg)
	if #Logs > 6 then
		table.remove(Logs)
	end
end

local RangePresets = { 55, 110, 180 }
local rangeIndex = 2
local RedeemedCodes = {}
local ExpandedParts = {}
local lastQuestAttempt = 0
local lastSkillTime = 0
local activeTween = nil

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
	pushStatus("Đã lưu tiến trình & code")
end

local function loadProgress()
	local raw = safeReadFile(SAVE_FILE)
	if raw then
		local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(decoded) == "table" then
			for k, v in pairs(decoded.Checklist or {}) do
				if State.Checklist[k] ~= nil then State.Checklist[k] = v end
			end
			if type(decoded.DamageRange) == "number" then State.DamageRange = decoded.DamageRange end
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
	pushStatus("Đang nhập All Code...")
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
				task.wait(0.3)
			end
		end
		saveCodes()
		State.Details.LastCodeStatus = added > 0 and ("+" .. added) or "OK"
		pushStatus("Hoàn tất nhập code (" .. State.Details.LastCodeStatus .. ")")
		isRedeeming = false
	end)
end

-- ================= QUEST & MOVEMENT =================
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
	local main = pg and pg:FindFirstChild("Main")
	if not main then return false end
	for _, name in ipairs({ "Quest", "QuestFrame" }) do
		local q = main:FindFirstChild(name)
		if q and q:IsA("GuiObject") and q.Visible then
			return true
		end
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
	local dist = (hrp.Position - cf.Position).Magnitude
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero

	if dist > 45 then
		if activeTween then
			pcall(function() activeTween:Cancel() end)
		end
		local duration = math.clamp(dist / 320, 0.12, 1.4)
		activeTween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = cf })
		activeTween:Play()
	else
		hrp.CFrame = cf
	end
end

local function equipWeapon()
	local char = LocalPlayer.Character
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if not char or not bp then return nil end
	local equipped = char:FindFirstChildOfClass("Tool")
	if equipped then return equipped end

	for _, tool in ipairs(bp:GetChildren()) do
		if tool:IsA("Tool") and (tool.ToolTip == "Melee" or tool.ToolTip == "Sword" or tool.ToolTip == "Blox Fruit") then
			tool.Parent = char
			return tool
		end
	end
	return nil
end

local function matchesMob(model, mobName)
	if not mobName or mobName == "" then return true end
	return string.find(string.lower(model.Name), string.lower(mobName), 1, true) ~= nil
end

-- ================= TĂNG OE (OE HITBOX + FAST ATTACK + SKILL) =================
local function setSimulationRadius()
	pcall(function()
		if typeof(sethiddenproperty) == "function" then
			sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
			sethiddenproperty(LocalPlayer, "MaxSimulationRadius", math.huge)
		end
	end)
end

local function applyOE(enemy, root)
	if not State.AutoOE or not root then return end
	setSimulationRadius()
	if not ExpandedParts[root] then
		ExpandedParts[root] = root.Size
	end
	local scale = math.clamp(State.DamageRange / 18, 2.0, 10.0)
	local base = ExpandedParts[root]
	pcall(function()
		root.Size = Vector3.new(
			math.clamp(base.X * scale, 24, 80),
			math.clamp(base.Y * scale, 24, 80),
			math.clamp(base.Z * scale, 24, 80)
		)
		root.Transparency = 1
		root.CanCollide = false
	end)
	for _, part in ipairs(enemy:GetChildren()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			pcall(function() part.CanCollide = false end)
		end
	end
end

local function restoreOE()
	for part, origSize in pairs(ExpandedParts) do
		if part and part.Parent then
			pcall(function() part.Size = origSize end)
		end
		ExpandedParts[part] = nil
	end
end

local function triggerSkillsOE()
	if not State.AutoOE then return end
	if (os.clock() - lastSkillTime) < 1.1 then return end
	lastSkillTime = os.clock()
	for _, key in ipairs({ Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C }) do
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, key, false, game)
			task.wait(0.03)
			VirtualInputManager:SendKeyEvent(false, key, false, game)
		end)
	end
end

-- ================= GOM QUÁI (BRING MOB) =================
local function gatherMobs(centerPos, mobName)
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return nil, 0 end

	local radius = State.DamageRange
	local list = {}
	for _, mob in ipairs(enemies:GetChildren()) do
		local hum = mob:FindFirstChildOfClass("Humanoid")
		local root = mob:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 and matchesMob(mob, mobName) then
			local dist = (root.Position - centerPos).Magnitude
			if dist <= radius then
				table.insert(list, { mob = mob, hum = hum, root = root, dist = dist })
			end
		end
	end

	table.sort(list, function(a, b) return a.dist < b.dist end)

	if State.AutoGather and #list > 0 then
		setSimulationRadius()
		local anchor = centerPos + Vector3.new(0, -3, -5)
		for i, item in ipairs(list) do
			local slot = CFrame.new(anchor + Vector3.new(((i % 4) - 1.5) * 2.5, 0, -math.floor(i / 4) * 2.5))
			pcall(function()
				item.root.AssemblyLinearVelocity = Vector3.zero
				item.root.AssemblyAngularVelocity = Vector3.zero
				item.root.CanCollide = false
				item.root.CFrame = slot
			end)
			applyOE(item.mob, item.root)
		end
		State.Details.GatherStatus = "Gom " .. #list .. " quái"
	else
		State.Details.GatherStatus = "0 quái"
	end

	return list[1] and list[1].mob or nil, #list
end

-- ================= AUTO ĐÁNH QUÁI =================
local function attackEnemy(tool)
	if not State.AutoAttack then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:Button1Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
		task.wait(0.02)
		VirtualUser:Button1Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
	end)
	if tool then
		pcall(function() tool:Activate() end)
	end
	triggerSkillsOE()
end

-- ================= AUTO FARM LEVEL LOOP =================
local function runAutoFarmLevelStep()
	if not (State.Running and State.AutoFarmLevel) then
		restoreOE()
		return
	end

	local _, _, hrp = ensureHRP()
	if not hrp then
		State.Details.QuestStatus = "Chờ nhân vật"
		pushStatus("Chờ nhân vật hồi sinh...")
		return
	end

	local level = getBasicStats()
	if level >= State.MaxStatCap then
		State.Checklist.MaxLevel = true
		State.Details.QuestStatus = "MAX LV"
		pushStatus("Đã đạt Max Level")
		restoreOE()
		return
	end

	local qName, qNum, mobName, qPos = getQuestByLevel(level)
	State.Details.QuestName = qName
	local comm = getCommF()

	if not hasActiveQuest() then
		State.Details.QuestStatus = "Nhận Q"
		pushStatus("Di chuyển nhận nhiệm vụ: " .. qName)
		moveTo(qPos * CFrame.new(0, 3, 0))
		if comm and (os.clock() - lastQuestAttempt) >= 1.1 then
			lastQuestAttempt = os.clock()
			pcall(function() comm:InvokeServer("StartQuest", qName, qNum) end)
		end
		return
	end

	local anchorPos = qPos.Position
	local enemies = Workspace:FindFirstChild("Enemies")
	if enemies then
		for _, mob in ipairs(enemies:GetChildren()) do
			local mHum = mob:FindFirstChildOfClass("Humanoid")
			local mRoot = mob:FindFirstChild("HumanoidRootPart")
			if mHum and mRoot and mHum.Health > 0 and matchesMob(mob, mobName) then
				anchorPos = mRoot.Position
				break
			end
		end
	end

	local targetMob, count = gatherMobs(anchorPos, mobName)
	State.Details.MobCount = count

	if targetMob and targetMob:FindFirstChild("HumanoidRootPart") then
		local tRoot = targetMob.HumanoidRootPart
		State.Details.QuestStatus = "Đánh " .. count
		pushStatus(string.format("Farm %s | Gom %d | OE %d", targetMob.Name, count, State.DamageRange))
		local tool = equipWeapon()
		moveTo(CFrame.lookAt(tRoot.Position + Vector3.new(0, 13, 0), tRoot.Position))
		attackEnemy(tool)
	else
		State.Details.QuestStatus = "Tìm quái"
		pushStatus("Đang tìm quái: " .. mobName)
		moveTo(qPos * CFrame.new(0, 22, 0))
	end
end

local noclipConn = RunService.Stepped:Connect(function()
	if not (State.Running and State.AutoFarmLevel) then return end
	local char = LocalPlayer.Character
	if not char then return end
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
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

-- ================= COMPACT UI + STATUS + TOGGLE =================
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
Main.Size = UDim2.new(0, 580, 0, 385)
Main.Position = UDim2.new(0.5, -290, 0.5, -192)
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
	restoreOE()
end)

local Top = Instance.new("Frame")
Top.Size = UDim2.new(1, -12, 0, 36)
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
TopTitle.Text = "KuKem Premium • Kaitun + OE + Gom Quái"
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
Left.Size = UDim2.new(0.54, -9, 1, -108)
Left.Position = UDim2.new(0, 6, 0, 48)
Left.BackgroundColor3 = COLORS.Panel
Left.Parent = Main
corner(Left, 8)
stroke(Left, COLORS.Orange, 1.2)

local StatsBox = Instance.new("TextLabel")
StatsBox.Size = UDim2.new(1, -12, 0, 72)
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

local Grid = Instance.new("Frame")
Grid.Size = UDim2.new(1, -12, 1, -86)
Grid.Position = UDim2.new(0, 6, 0, 84)
Grid.BackgroundTransparency = 1
Grid.Parent = Left

local gl = Instance.new("UIGridLayout")
gl.CellSize = UDim2.new(0.5, -3, 0, 28)
gl.CellPadding = UDim2.new(0, 6, 0, 5)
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

addBtn("FARM: ON/OFF", function() State.AutoFarmLevel = not State.AutoFarmLevel; pushStatus("Farm: " .. tostring(State.AutoFarmLevel)) end)
addBtn("GOM QUÁI: ON/OFF", function() State.AutoGather = not State.AutoGather; pushStatus("Gom: " .. tostring(State.AutoGather)) end)
local oeBtn = addBtn("OE: ON", function() State.AutoOE = not State.AutoOE; if not State.AutoOE then restoreOE() end; pushStatus("OE: " .. tostring(State.AutoOE)) end)
local rangeBtn = addBtn("RANGE: 110", function()
	rangeIndex = (rangeIndex % #RangePresets) + 1
	State.DamageRange = RangePresets[rangeIndex]
	pushStatus("Range OE: " .. State.DamageRange)
end)
addBtn("STATS M→D→S", function() State.AutoStats = not State.AutoStats end)
addBtn("ALL CODES", function() redeemAllCodes(true) end)
addBtn("SAVE PROG", function() saveProgress() end)
addBtn("PAUSE / RUN", function()
	State.Running = not State.Running
	if not State.Running then restoreOE() end
	pushStatus(State.Running and "Tiếp tục chạy" or "Đã tạm dừng")
end)

local Right = Instance.new("Frame")
Right.Size = UDim2.new(0.46, -9, 1, -108)
Right.Position = UDim2.new(0.54, 3, 0, 48)
Right.BackgroundColor3 = COLORS.Panel
Right.Parent = Main
corner(Right, 8)
stroke(Right, COLORS.Orange, 1.2)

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
	row.Size = UDim2.new(1, -12, 0, 31)
	row.Position = UDim2.new(0, 6, 0, 6 + (i - 1) * 35)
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

-- Status Log Box dưới cùng
local StatusBox = Instance.new("TextLabel")
StatusBox.Size = UDim2.new(1, -12, 0, 52)
StatusBox.Position = UDim2.new(0, 6, 1, -58)
StatusBox.BackgroundColor3 = COLORS.Panel
StatusBox.Font = Enum.Font.Code
StatusBox.TextSize = 10
StatusBox.TextXAlignment = Enum.TextXAlignment.Left
StatusBox.TextYAlignment = Enum.TextYAlignment.Top
StatusBox.TextColor3 = COLORS.OrangeSoft
StatusBox.Text = "STATUS | Ready"
StatusBox.Parent = Main
corner(StatusBox, 7)
stroke(StatusBox, COLORS.Orange, 1.2)

-- ================= LOOPS =================
if State.AutoRedeemCodes then
	task.delay(1, function() redeemAllCodes(false) end)
end

task.spawn(function()
	while ScreenGui.Parent do
		runAutoStatsStep()
		runAutoFarmLevelStep()
		task.wait(0.15)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		refreshChecklist()
		local lv = getBasicStats()
		local pts, m, d, s = getStatPoints()

		Pill.Text = State.Running and "AUTO ON" or "PAUSED"
		Pill.BackgroundColor3 = State.Running and COLORS.Green or COLORS.Red
		oeBtn.Text = State.AutoOE and "OE: ON" or "OE: OFF"
		rangeBtn.Text = "RANGE: " .. State.DamageRange

		StatsBox.Text = string.format(
			" Lv:%d | %s | %s\n M:%d D:%d S:%d (Pts:%d)\n %s | %s",
			lv, State.Details.Sea, State.Details.Race,
			m, d, s, pts,
			State.Details.QuestStatus, State.Details.GatherStatus
		)

		local logPreview = table.concat(Logs, "\n")
		StatusBox.Text = " STATUS LOG:\n " .. (logPreview ~= "" and logPreview or State.Details.StatusLine)

		for key, r in pairs(Rows) do
			local ok = State.Checklist[key] == true
			local col = ok and COLORS.Green or COLORS.Red
			r.dot.BackgroundColor3 = col
			r.lbl.TextColor3 = col
		end

		task.wait(0.45)
	end
end)
