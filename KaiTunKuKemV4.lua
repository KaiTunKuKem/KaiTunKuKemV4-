-- KuKem Premium | Kaitun Blox Fruits UI & Manager (Delta / Mobile Executor)
-- Update: Auto Stats (Melee -> Defense -> Sword) + Auto Redeem All Codes

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local SAVE_FILE = "KuKemPremium_Kaitun_Progress.json"
local CODE_SAVE_FILE = "KuKemPremium_Codes.json"

-- ================= CONFIG & STATE =================
local State = {
	Running = false,
	ActiveMode = "IDLE",
	AutoStats = true,
	AutoRedeemCodes = true,
	MaxStatCap = 2800, -- đổi theo cap hiện hành nếu cần
	Modules = {
		FarmLevel = false,
		CDK = false,
		SoulGuitar = false,
		PullLeverV4 = false,
		Godhuman = false,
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
		Bones = 0,
		DarkFragment = false,
		QuestStatus = "Ready",
		CodesRedeemed = 0,
		LastCodeStatus = "Idle",
	},
}

local RedeemedCodes = {}

local BL_CODES = {
	"LIGHTNINGABUSE", "KITT_RESET", "SUB2OFFICIALNOOBIE", "AXIORE", "BIGNEWS",
	"BLUXXY", "CHANDLER", "ENYU_IS_PRO", "FUDD10", "FUDD10_V2",
	"GANTZMAS_XP", "JCWK", "KITT_GAMING", "MAGICBUS", "STARCODEHEO",
	"STRAWHATMAINE", "SUB2CAPTAINMAUI", "SUB2DAIGROCK", "SUB2FER999",
	"SUB2GAMERROBOT_EXP1", "SUB2GAMERROBOT_RESET1", "SUB2NOOBMASTER123",
	"SUB2UNCLEKIZARU", "TANTAIGaming", "THEGREATACE", "ADMIN_STRENGTH",
	"ADMIN_RESET", "BANEX flip", "NOMOREHACK", "EONT gaming",
}

local function safeWriteFile(name, data)
	if typeof(writefile) == "function" then
		pcall(writefile, name, data)
	end
end

local function safeReadFile(name)
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local ok, exists = pcall(isfile, name)
		if ok and exists then
			local rOk, content = pcall(readfile, name)
			if rOk and type(content) == "string" then
				return content
			end
		end
	end
	return nil
end

local function saveCodes()
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(RedeemedCodes)
	end)
	if ok then
		safeWriteFile(CODE_SAVE_FILE, encoded)
	end
end

local function loadCodes()
	local raw = safeReadFile(CODE_SAVE_FILE)
	if not raw then return end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(decoded) == "table" then
		RedeemedCodes = decoded
	end
end

local function saveProgress()
	local payload = {
		Modules = State.Modules,
		Checklist = State.Checklist,
		Details = State.Details,
		AutoStats = State.AutoStats,
		AutoRedeemCodes = State.AutoRedeemCodes,
		SavedAt = os.date("%Y-%m-%d %H:%M:%S"),
	}
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(payload)
	end)
	if ok then
		safeWriteFile(SAVE_FILE, encoded)
	end
	saveCodes()
end

local function loadProgress()
	local raw = safeReadFile(SAVE_FILE)
	if raw then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if ok and type(decoded) == "table" then
			for k, v in pairs(decoded.Modules or {}) do
				if State.Modules[k] ~= nil then State.Modules[k] = v end
			end
			for k, v in pairs(decoded.Checklist or {}) do
				if State.Checklist[k] ~= nil then State.Checklist[k] = v end
			end
			for k, v in pairs(decoded.Details or {}) do
				if State.Details[k] ~= nil then State.Details[k] = v end
			end
			if type(decoded.AutoStats) == "boolean" then State.AutoStats = decoded.AutoStats end
			if type(decoded.AutoRedeemCodes) == "boolean" then State.AutoRedeemCodes = decoded.AutoRedeemCodes end
		end
	end
	loadCodes()
end

loadProgress()

-- ================= REMOTE HELPERS =================
local function getCommF()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes then
		local comm = remotes:FindFirstChild("CommF_")
		if comm then return comm end
	end
	return nil
end

local function getRedeemRemote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes then
		for _, name in ipairs({ "Redeem", "RedeemCode", "Codes" }) do
			local r = remotes:FindFirstChild(name)
			if r and r:IsA("RemoteFunction") then
				return r
			end
		end
	end
	return nil
end

-- ================= AUTO STATS (MELEE -> DEFENSE -> SWORD) =================
local function getStatsFolder()
	local stats = LocalPlayer:FindFirstChild("Stats")
	if stats then return stats end
	local data = LocalPlayer:FindFirstChild("Data")
	if data and data:FindFirstChild("Stats") then return data.Stats end
	return nil
end

local function getStatPoints()
	local points = 0
	local data = LocalPlayer:FindFirstChild("Data")
	if data and data:FindFirstChild("Points") then
		points = tonumber(data.Points.Value) or 0
	end

	local melee, defense, sword = 0, 0, 0
	local stats = getStatsFolder()
	if stats then
		if stats:FindFirstChild("Melee") and stats.Melee:FindFirstChild("Level") then
			melee = tonumber(stats.Melee.Level.Value) or 0
		end
		if stats:FindFirstChild("Defense") and stats.Defense:FindFirstChild("Level") then
			defense = tonumber(stats.Defense.Level.Value) or 0
		end
		if stats:FindFirstChild("Sword") and stats.Sword:FindFirstChild("Level") then
			sword = tonumber(stats.Sword.Level.Value) or 0
		end
	end
	return points, melee, defense, sword
end

local function addStat(statName, amount)
	local comm = getCommF()
	if not comm then return false end
	local ok = pcall(function()
		comm:InvokeServer("AddPoint", statName, amount)
	end)
	return ok
end

local function runAutoStatsStep()
	if not State.AutoStats then return end
	local points, melee, defense, sword = getStatPoints()
	if points <= 0 then return end

	local cap = State.MaxStatCap
	local targetStat = nil
	if melee < cap then
		targetStat = "Melee"
	elseif defense < cap then
		targetStat = "Defense"
	elseif sword < cap then
		targetStat = "Sword"
	end

	if targetStat then
		local batch = math.min(points, 25)
		addStat(targetStat, batch)
	end
end

-- ================= AUTO REDEEM ALL CODES =================
local isRedeemingCodes = false

local function redeemAllCodes(force)
	if isRedeemingCodes then return end
	isRedeemingCodes = true
	State.Details.LastCodeStatus = "Checking..."

	task.spawn(function()
		local comm = getCommF()
		local redeemRF = getRedeemRemote()
		local count = 0

		for _, rawCode in ipairs(BL_CODES) do
			local code = tostring(rawCode):match("^%s*(.-)%s*$")
			if code ~= "" and (force or not RedeemedCodes[code]) then
				local ok = false
				if redeemRF then
					ok = pcall(function()
						redeemRF:InvokeServer(code)
					end)
				elseif comm then
					ok = pcall(function()
						comm:InvokeServer("RedeemCode", code)
					end)
				end
				RedeemedCodes[code] = true
				count += 1
				State.Details.CodesRedeemed += 1
				State.Details.LastCodeStatus = "Code: " .. code
				task.wait(0.45)
			end
		end

		saveCodes()
		State.Details.LastCodeStatus = (count > 0) and ("Done +" .. count) or "Up to date"
		isRedeemingCodes = false
	end)
end

-- ================= GAME DATA CHECKERS =================
local function getSeaName()
	local placeId = game.PlaceId
	if placeId == 2753915549 then return "Sea 1" end
	if placeId == 4442272183 then return "Sea 2" end
	if placeId == 7449423635 then return "Sea 3" end
	return "Unknown Sea"
end

local function getBasicStats()
	local level, beli, frags = 1, 0, 0
	local data = LocalPlayer:FindFirstChild("Data")
	if data then
		if data:FindFirstChild("Level") then level = data.Level.Value end
		if data:FindFirstChild("Beli") then beli = data.Beli.Value end
		if data:FindFirstChild("Fragments") then frags = data.Fragments.Value end
	end
	return level, beli, frags
end

local function hasTool(toolName)
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp and bp:FindFirstChild(toolName) then return true end
	local char = LocalPlayer.Character
	if char and char:FindFirstChild(toolName) then return true end
	return false
end

local function refreshRequirements()
	local level = getBasicStats()
	State.Details.Sea = getSeaName()

	local raceVal = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("Race")
	State.Details.Race = raceVal and tostring(raceVal.Value) or "Human"

	State.Details.Yama = hasTool("Yama") or State.Details.Yama
	State.Details.Tushita = hasTool("Tushita") or State.Details.Tushita

	State.Checklist.MaxLevel = (tonumber(level) or 0) >= State.MaxStatCap or State.Checklist.MaxLevel
	State.Checklist.CDK = hasTool("Cursed Dual Katana") or State.Checklist.CDK
	State.Checklist.SoulGuitar = hasTool("Soul Guitar") or State.Checklist.SoulGuitar
	State.Checklist.Godhuman = hasTool("Godhuman") or State.Checklist.Godhuman
	State.Checklist.RaceV4 = State.Details.PullLever and State.Checklist.RaceV4
	State.Checklist.CompletedAll = (
		State.Checklist.MaxLevel
		and State.Checklist.CDK
		and State.Checklist.SoulGuitar
		and State.Checklist.Godhuman
		and State.Checklist.RaceV4
	)
end

-- ================= UI BUILDER (ORANGE FRAME + RED/GREEN STATUS) =================
local COLORS = {
	Bg = Color3.fromRGB(16, 18, 24),
	Panel = Color3.fromRGB(24, 27, 36),
	Card = Color3.fromRGB(32, 36, 48),
	Orange = Color3.fromRGB(255, 138, 0),
	OrangeSoft = Color3.fromRGB(255, 180, 70),
	Text = Color3.fromRGB(245, 247, 250),
	Muted = Color3.fromRGB(165, 173, 189),
	Red = Color3.fromRGB(235, 64, 52),
	Green = Color3.fromRGB(46, 204, 113),
	Btn = Color3.fromRGB(40, 45, 60),
}

local function destroyOldUI()
	local targetParent = (typeof(gethui) == "function" and gethui()) or CoreGui
	local old = targetParent:FindFirstChild("KuKemPremium_KaitunUI")
	if old then old:Destroy() end
	return targetParent
end

local parentGui = destroyOldUI()

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "KuKemPremium_KaitunUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = parentGui

local function addCorner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = obj
end

local function addStroke(obj, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
end

local Main = Instance.new("Frame")
Main.Name = "MainFrame"
Main.Size = UDim2.new(0, 740, 0, 445)
Main.Position = UDim2.new(0.5, -370, 0.5, -222)
Main.BackgroundColor3 = COLORS.Bg
Main.BorderSizePixel = 0
Main.Active = true
Main.Draggable = true
Main.Parent = ScreenGui
addCorner(Main, 12)
addStroke(Main, COLORS.Orange, 2.5)

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, -16, 0, 52)
Header.Position = UDim2.new(0, 8, 0, 8)
Header.BackgroundColor3 = COLORS.Panel
Header.BorderSizePixel = 0
Header.Parent = Main
addCorner(Header, 8)
addStroke(Header, COLORS.OrangeSoft, 1.2)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(0.72, -12, 1, 0)
Title.Position = UDim2.new(0, 12, 0, 0)
Title.BackgroundTransparency = 1
Title.Font = Enum.Font.GothamBold
Title.TextSize = 15
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.TextColor3 = COLORS.OrangeSoft
Title.Text = "✦ KuKem Premium • KAITUN BLOX FRUITS (STATS M→D→S + CODES) ✦"
Title.Parent = Header

local StatusPill = Instance.new("TextLabel")
StatusPill.Size = UDim2.new(0.26, -8, 0, 30)
StatusPill.Position = UDim2.new(0.73, 0, 0.5, -15)
StatusPill.BackgroundColor3 = COLORS.Red
StatusPill.Font = Enum.Font.GothamBold
StatusPill.TextSize = 11
StatusPill.TextColor3 = Color3.new(1, 1, 1)
StatusPill.Text = "STOPPED"
StatusPill.Parent = Header
addCorner(StatusPill, 6)

local LeftScroll = Instance.new("ScrollingFrame")
LeftScroll.Size = UDim2.new(0.56, -12, 1, -74)
LeftScroll.Position = UDim2.new(0, 8, 0, 66)
LeftScroll.BackgroundColor3 = COLORS.Panel
LeftScroll.BorderSizePixel = 0
LeftScroll.ScrollBarThickness = 4
LeftScroll.CanvasSize = UDim2.new(0, 0, 0, 760)
LeftScroll.Parent = Main
addCorner(LeftScroll, 8)
addStroke(LeftScroll, COLORS.Orange, 1.2)

local LeftLayout = Instance.new("UIListLayout")
LeftLayout.Padding = UDim.new(0, 8)
LeftLayout.Parent = LeftScroll

local LeftPad = Instance.new("UIPadding")
LeftPad.PaddingTop = UDim.new(0, 8)
LeftPad.PaddingLeft = UDim.new(0, 8)
LeftPad.PaddingRight = UDim.new(0, 8)
LeftPad.PaddingBottom = UDim.new(0, 8)
LeftPad.Parent = LeftScroll

local RightPanel = Instance.new("Frame")
RightPanel.Size = UDim2.new(0.44, -8, 1, -74)
RightPanel.Position = UDim2.new(0.56, 0, 0, 66)
RightPanel.BackgroundColor3 = COLORS.Panel
RightPanel.BorderSizePixel = 0
RightPanel.Parent = Main
addCorner(RightPanel, 8)
addStroke(RightPanel, COLORS.Orange, 1.2)

local StatsLabel = Instance.new("TextLabel")
StatsLabel.Size = UDim2.new(1, -16, 0, 92)
StatsLabel.Position = UDim2.new(0, 8, 0, 8)
StatsLabel.BackgroundColor3 = COLORS.Card
StatsLabel.Font = Enum.Font.Code
StatsLabel.TextSize = 11
StatsLabel.TextXAlignment = Enum.TextXAlignment.Left
StatsLabel.TextYAlignment = Enum.TextYAlignment.Top
StatsLabel.TextColor3 = COLORS.Text
StatsLabel.Text = "Loading stats..."
StatsLabel.Parent = RightPanel
addCorner(StatsLabel, 6)
addStroke(StatsLabel, COLORS.OrangeSoft, 1)

local StatsPad = Instance.new("UIPadding")
StatsPad.PaddingTop = UDim.new(0, 6)
StatsPad.PaddingLeft = UDim.new(0, 8)
StatsPad.Parent = StatsLabel

local ManagerGrid = Instance.new("Frame")
ManagerGrid.Size = UDim2.new(1, -16, 0, 158)
ManagerGrid.Position = UDim2.new(0, 8, 0, 106)
ManagerGrid.BackgroundTransparency = 1
ManagerGrid.Parent = RightPanel

local GridLayout = Instance.new("UIGridLayout")
GridLayout.CellSize = UDim2.new(0.5, -4, 0, 27)
GridLayout.CellPadding = UDim2.new(0, 8, 0, 4)
GridLayout.Parent = ManagerGrid

local GoalBox = Instance.new("Frame")
GoalBox.Size = UDim2.new(1, -16, 1, -274)
GoalBox.Position = UDim2.new(0, 8, 0, 270)
GoalBox.BackgroundColor3 = COLORS.Card
GoalBox.BorderSizePixel = 0
GoalBox.Parent = RightPanel
addCorner(GoalBox, 6)
addStroke(GoalBox, COLORS.Orange, 1)

local GoalTitle = Instance.new("TextLabel")
GoalTitle.Size = UDim2.new(1, -12, 0, 22)
GoalTitle.Position = UDim2.new(0, 8, 0, 4)
GoalTitle.BackgroundTransparency = 1
GoalTitle.Font = Enum.Font.GothamBold
GoalTitle.TextSize = 11
GoalTitle.TextXAlignment = Enum.TextXAlignment.Left
GoalTitle.TextColor3 = COLORS.OrangeSoft
GoalTitle.Text = "MỤC TIÊU CUỐI (ĐỎ = CHƯA CÓ | XANH = ĐẠT)"
GoalTitle.Parent = GoalBox

local GoalList = Instance.new("Frame")
GoalList.Size = UDim2.new(1, -12, 1, -28)
GoalList.Position = UDim2.new(0, 6, 0, 26)
GoalList.BackgroundTransparency = 1
GoalList.Parent = GoalBox

local GoalLayout = Instance.new("UIListLayout")
GoalLayout.Padding = UDim.new(0, 3)
GoalLayout.Parent = GoalList

local function createModuleCard(code, title, bullets)
	local Card = Instance.new("Frame")
	Card.Size = UDim2.new(1, 0, 0, 134)
	Card.BackgroundColor3 = COLORS.Card
	Card.BorderSizePixel = 0
	Card.Parent = LeftScroll
	addCorner(Card, 6)
	addStroke(Card, COLORS.Orange, 1)

	local T = Instance.new("TextLabel")
	T.Size = UDim2.new(1, -12, 0, 22)
	T.Position = UDim2.new(0, 8, 0, 4)
	T.BackgroundTransparency = 1
	T.Font = Enum.Font.GothamBold
	T.TextSize = 12
	T.TextXAlignment = Enum.TextXAlignment.Left
	T.TextColor3 = COLORS.OrangeSoft
	T.Text = code .. ". " .. title
	T.Parent = Card

	local B = Instance.new("TextLabel")
	B.Size = UDim2.new(1, -14, 1, -28)
	B.Position = UDim2.new(0, 8, 0, 25)
	B.BackgroundTransparency = 1
	B.Font = Enum.Font.Gotham
	B.TextSize = 10
	B.TextXAlignment = Enum.TextXAlignment.Left
	B.TextYAlignment = Enum.TextYAlignment.Top
	B.TextColor3 = COLORS.Muted
	B.Text = table.concat(bullets, " • ")
	B.TextWrapped = true
	B.Parent = Card
end

createModuleCard("01", "AUTO FARM LEVEL", { "Check Level", "Sea 1→2→3", "Max Level", "Lưu" })
createModuleCard("02", "AUTO SONG KIẾM (CDK)", { "Yama", "Tushita", "Mastery", "Check CDK" })
createModuleCard("03", "AUTO SOUL GUITAR", { "Level", "Bones", "Fragments", "Dark Fragment" })
createModuleCard("04", "AUTO GẠT CẦN V4", { "Race", "Mirror Fractal", "Blue Gear", "Lever/Trial" })
createModuleCard("05", "AUTO GODHUMAN", { "Fighting Style", "Mastery", "Beli", "Fragments" })

local GoalRows = {}
local GoalDefs = {
	{ key = "MaxLevel", label = "MAX LEVEL" },
	{ key = "CDK", label = "CURSED DUAL KATANA" },
	{ key = "SoulGuitar", label = "SOUL GUITAR" },
	{ key = "Godhuman", label = "GODHUMAN" },
	{ key = "RaceV4", label = "RACE V4" },
	{ key = "CompletedAll", label = "HOÀN THÀNH TOÀN BỘ" },
}

for _, def in ipairs(GoalDefs) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 18)
	row.BackgroundTransparency = 1
	row.Parent = GoalList

	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, 10, 0, 10)
	dot.Position = UDim2.new(0, 2, 0.5, -5)
	dot.BackgroundColor3 = COLORS.Red
	dot.Parent = row
	addCorner(dot, 999)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -20, 1, 0)
	lbl.Position = UDim2.new(0, 18, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = COLORS.Red
	lbl.Text = "✓ " .. def.label
	lbl.Parent = row

	GoalRows[def.key] = { dot = dot, lbl = lbl }
end

local function setAllModules(enabled)
	State.Running = enabled
	for k in pairs(State.Modules) do
		State.Modules[k] = enabled
	end
	State.ActiveMode = enabled and "START ALL" or "STOP ALL"
end

local Actions = {
	{ text = "[1] START ALL", fn = function() setAllModules(true) end },
	{ text = "[2] FARM LEVEL", fn = function() State.Running = true; State.Modules.FarmLevel = not State.Modules.FarmLevel; State.ActiveMode = "FARM LEVEL" end },
	{ text = "[3] SONG KIẾM", fn = function() State.Running = true; State.Modules.CDK = not State.Modules.CDK; State.ActiveMode = "CDK" end },
	{ text = "[4] SOUL GUITAR", fn = function() State.Running = true; State.Modules.SoulGuitar = not State.Modules.SoulGuitar; State.ActiveMode = "SOUL GUITAR" end },
	{ text = "[5] GẠT CẦN V4", fn = function() State.Running = true; State.Modules.PullLeverV4 = not State.Modules.PullLeverV4; State.ActiveMode = "V4 LEVER" end },
	{ text = "[6] GODHUMAN", fn = function() State.Running = true; State.Modules.Godhuman = not State.Modules.Godhuman; State.ActiveMode = "GODHUMAN" end },
	{ text = "[7] CHECK REQ", fn = function() refreshRequirements(); State.ActiveMode = "CHECKED" end },
	{ text = "[8] SAVE PROG", fn = function() saveProgress(); State.ActiveMode = "SAVED" end },
	{ text = "[9] STOP ALL", fn = function() setAllModules(false) end },
	{ text = "[10] STATS M→D→S", fn = function() State.AutoStats = not State.AutoStats; State.ActiveMode = State.AutoStats and "STATS ON" or "STATS OFF" end },
	{ text = "[11] ALL CODES", fn = function() redeemAllCodes(true) end },
	{ text = "HIDE / SHOW", fn = function() Main.Visible = not Main.Visible end },
}

for _, act in ipairs(Actions) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 1, 0)
	btn.BackgroundColor3 = COLORS.Btn
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	btn.TextColor3 = COLORS.Text
	btn.Text = act.text
	btn.Parent = ManagerGrid
	addCorner(btn, 5)
	addStroke(btn, COLORS.Orange, 1)

	btn.MouseButton1Click:Connect(function()
		act.fn()
		refreshRequirements()
	end)
end

-- Tự động nhập all code 1 lần khi mở script
if State.AutoRedeemCodes then
	task.delay(1.5, function()
		redeemAllCodes(false)
	end)
end

-- ================= LIVE UI + AUTO STATS LOOP =================
task.spawn(function()
	while ScreenGui.Parent do
		runAutoStatsStep()

		local level, beli, frags = getBasicStats()
		local points, melee, defense, sword = getStatPoints()
		refreshRequirements()

		StatusPill.Text = State.Running and ("RUN: " .. State.ActiveMode) or (State.AutoStats and "STATS: M→D→S" or "STOPPED")
		StatusPill.BackgroundColor3 = (State.Running or State.AutoStats) and COLORS.Green or COLORS.Red

		StatsLabel.Text = string.format(
			"Lv:%d | %s | Race:%s | Pts:%d\nM:%d D:%d S:%d | %s\nBeli:%s | Frags:%s | Code:%s",
			level,
			State.Details.Sea,
			State.Details.Race,
			points,
			melee, defense, sword,
			State.AutoStats and "AutoStat:ON" or "AutoStat:OFF",
			tostring(beli),
			tostring(frags),
			State.Details.LastCodeStatus
		)

		for key, row in pairs(GoalRows) do
			local ok = State.Checklist[key] == true
			local color = ok and COLORS.Green or COLORS.Red
			row.dot.BackgroundColor3 = color
			row.lbl.TextColor3 = color
		end

		task.wait(0.6)
	end
end)
