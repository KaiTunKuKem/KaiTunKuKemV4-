-- KuKem Premium | Kaitun Blox Fruits (Delta / Mobile Executor)
-- Fix: Lệch nơi nhận Q (tìm NPC thật trong Workspace), Không nhận Q (thử nhiều payload CommF_ + dialogue), Auto Farm Level + Gom + Đánh + OE

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local SAVE_FILE = "KuKemPremium_Kaitun_Progress.json"
local CODE_SAVE_FILE = "KuKemPremium_Codes.json"

-- ================= STATE =================
local State = {
	Running = true,
	AutoStats = true,
	AutoFarm = true,
	AutoGather = true,
	AutoAttack = true,
	AutoOE = true,
	AutoRedeemCodes = true,
	Range = 95,
	MaxLevel = 2800,
	HoverHeight = 11,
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
		PullLever = false,
		QuestState = "Idle",
		MobCount = 0,
		LastCode = "Auto",
		Status = "Ready",
	},
}

local LockedQuest = {
	Active = false,
	Name = nil,
	Num = 1,
	Mob = nil,
	Pos = nil,
	WasVisible = false,
}

local Logs = {}
local function pushLog(msg)
	State.Details.Status = tostring(msg)
	table.insert(Logs, 1, os.date("%H:%M:%S") .. " " .. tostring(msg))
	if #Logs > 5 then table.remove(Logs) end
end

local RangePresets = { 55, 95, 150 }
local rangeIdx = 2
local RedeemedCodes = {}
local ExpandedRoots = {}
local bodyVel = nil
local lastQuestCall = 0
local lastSkillCall = 0
local lastAttackCall = 0

local BL_CODES = {
	"LIGHTNINGABUSE", "KITT_RESET", "SUB2OFFICIALNOOBIE", "AXIORE", "BIGNEWS",
	"BLUXXY", "CHANDLER", "ENYU_IS_PRO", "FUDD10", "FUDD10_V2",
	"GANTZMAS_XP", "JCWK", "KITT_GAMING", "MAGICBUS", "STARCODEHEO",
	"STRAWHATMAINE", "SUB2CAPTAINMAUI", "SUB2DAIGROCK", "SUB2FER999",
	"SUB2GAMERROBOT_EXP1", "SUB2GAMERROBOT_RESET1", "SUB2NOOBMASTER123",
	"SUB2UNCLEKIZARU", "TANTAIGaming", "THEGREATACE",
}

-- ================= FILE IO =================
local function safeWrite(file, data)
	if typeof(writefile) == "function" then pcall(writefile, file, data) end
end

local function safeRead(file)
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local ok, ex = pcall(isfile, file)
		if ok and ex then
			local rOk, txt = pcall(readfile, file)
			if rOk and type(txt) == "string" then return txt end
		end
	end
	return nil
end

local function saveCodes()
	local ok, enc = pcall(function() return HttpService:JSONEncode(RedeemedCodes) end)
	if ok then safeWrite(CODE_SAVE_FILE, enc) end
end

local function loadCodes()
	local raw = safeRead(CODE_SAVE_FILE)
	if not raw then return end
	local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
	if ok and type(dec) == "table" then RedeemedCodes = dec end
end

local function saveProgress()
	local ok, enc = pcall(function()
		return HttpService:JSONEncode({
			Checklist = State.Checklist,
			Range = State.Range,
			SavedAt = os.date("%Y-%m-%d %H:%M:%S"),
		})
	end)
	if ok then safeWrite(SAVE_FILE, enc) end
	saveCodes()
	pushLog("Đã lưu tiến trình")
end

local function loadProgress()
	local raw = safeRead(SAVE_FILE)
	if raw then
		local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(dec) == "table" then
			for k, v in pairs(dec.Checklist or {}) do
				if State.Checklist[k] ~= nil then State.Checklist[k] = v end
			end
			if type(dec.Range) == "number" then State.Range = dec.Range end
		end
	end
	loadCodes()
end

loadProgress()

-- ================= HELPERS =================
local function getCommF()
	local r = ReplicatedStorage:FindFirstChild("Remotes")
	return r and r:FindFirstChild("CommF_") or nil
end

local function getRedeemRF()
	local r = ReplicatedStorage:FindFirstChild("Remotes")
	if not r then return nil end
	for _, n in ipairs({ "Redeem", "RedeemCode", "Codes" }) do
		local obj = r:FindFirstChild(n)
		if obj and obj:IsA("RemoteFunction") then return obj end
	end
	return nil
end

local function getSeaId()
	local id = game.PlaceId
	if id == 2753915549 then return 1 end
	if id == 4442272183 then return 2 end
	if id == 7449423635 then return 3 end
	return 0
end

local function getSeaName()
	local s = getSeaId()
	return s == 0 and "Sea ?" or ("Sea " .. s)
end

local function getBasicStats()
	local lv, beli, frags = 1, 0, 0
	local d = LocalPlayer:FindFirstChild("Data")
	if d then
		if d:FindFirstChild("Level") then lv = tonumber(d.Level.Value) or 1 end
		if d:FindFirstChild("Beli") then beli = tonumber(d.Beli.Value) or 0 end
		if d:FindFirstChild("Fragments") then frags = tonumber(d.Fragments.Value) or 0 end
	end
	return lv, beli, frags
end

local function getStatPoints()
	local pts, m, d, s = 0, 0, 0, 0
	local data = LocalPlayer:FindFirstChild("Data")
	if data and data:FindFirstChild("Points") then pts = tonumber(data.Points.Value) or 0 end
	local stats = LocalPlayer:FindFirstChild("Stats") or (data and data:FindFirstChild("Stats"))
	if stats then
		if stats:FindFirstChild("Melee") and stats.Melee:FindFirstChild("Level") then m = tonumber(stats.Melee.Level.Value) or 0 end
		if stats:FindFirstChild("Defense") and stats.Defense:FindFirstChild("Level") then d = tonumber(stats.Defense.Level.Value) or 0 end
		if stats:FindFirstChild("Sword") and stats.Sword:FindFirstChild("Level") then s = tonumber(stats.Sword.Level.Value) or 0 end
	end
	return pts, m, d, s
end

local function hasTool(name)
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if bp and bp:FindFirstChild(name) then return true end
	local ch = LocalPlayer.Character
	if ch and ch:FindFirstChild(name) then return true end
	return false
end

local function matchesMob(name, target)
	if not target or target == "" then return true end
	return string.find(string.lower(name), string.lower(target), 1, true) ~= nil
end

-- ================= AUTO STATS (MELEE -> DEFENSE -> SWORD) =================
local function runAutoStatsStep()
	if not State.AutoStats then return end
	local pts, m, d, s = getStatPoints()
	if pts <= 0 then return end
	local cap = State.MaxLevel
	local target = (m < cap and "Melee") or (d < cap and "Defense") or (s < cap and "Sword") or nil
	if not target then return end
	local comm = getCommF()
	if comm then
		pcall(function() comm:InvokeServer("AddPoint", target, math.min(pts, 25)) end)
	end
end

-- ================= AUTO REDEEM CODES =================
local isRedeeming = false
local function redeemAllCodes(force)
	if isRedeeming then return end
	isRedeeming = true
	pushLog("Đang nhập All Code...")
	task.spawn(function()
		local comm, rf = getCommF(), getRedeemRF()
		local added = 0
		for _, code in ipairs(BL_CODES) do
			if force or not RedeemedCodes[code] then
				if rf then pcall(function() rf:InvokeServer(code) end)
				elseif comm then pcall(function() comm:InvokeServer("RedeemCode", code) end) end
				RedeemedCodes[code] = true
				added += 1
				State.Details.LastCode = code
				task.wait(0.28)
			end
		end
		saveCodes()
		State.Details.LastCode = added > 0 and ("+" .. added) or "OK"
		pushLog("Code xong (" .. State.Details.LastCode .. ")")
		isRedeeming = false
	end)
end

-- ================= QUEST TABLE + TÌM NPC THẬT TRONG MAP =================
local QUEST_TABLE = {
	Sea1 = {
		{ min = 0,   max = 9,    q = "BanditQuestLv1",  n = 1, mob = "Bandit",               npc = "Bandit Quest Giver", fallback = CFrame.new(1059, 17, 1544) },
		{ min = 10,  max = 14,   q = "JungleQuest",     n = 1, mob = "Monkey",               npc = "Adventurer",         fallback = CFrame.new(-1598, 37, 153) },
		{ min = 15,  max = 29,   q = "BuggyQuest1",     n = 1, mob = "Pirate",               npc = "Pirate Quest Giver", fallback = CFrame.new(-1141, 4, 3828) },
		{ min = 30,  max = 59,   q = "DesertQuest",     n = 1, mob = "Desert Bandit",        npc = "Desert Adventurer",  fallback = CFrame.new(894, 6, 4390) },
		{ min = 60,  max = 89,   q = "SnowQuest",       n = 1, mob = "Snow Bandit",          npc = "Villager",           fallback = CFrame.new(1389, 87, -1298) },
		{ min = 90,  max = 119,  q = "MarineQuest2",    n = 1, mob = "Chief Petty Officer",  npc = "Marine",             fallback = CFrame.new(-4840, 43, 4295) },
		{ min = 120, max = 149,  q = "SkyQuest",        n = 1, mob = "Sky Bandit",           npc = "Sky Adventurer",     fallback = CFrame.new(-4839, 717, -2619) },
		{ min = 150, max = 189,  q = "PrisonQuest",     n = 1, mob = "Prisoner",             npc = "Warden",             fallback = CFrame.new(4854, 6, 738) },
		{ min = 190, max = 249,  q = "ColosseumQuest",  n = 1, mob = "Toga Warrior",         npc = "Colosseum Quest",    fallback = CFrame.new(-1577, 8, -2985) },
		{ min = 250, max = 9999, q = "MagmaQuest",      n = 1, mob = "Military Soldier",     npc = "Magma Quest Giver",  fallback = CFrame.new(-5313, 12, 8515) },
	},
	Sea2 = {
		{ min = 0,   max = 724,  q = "Area1Quest",      n = 1, mob = "Raider",               npc = "Area 1 Quest Giver", fallback = CFrame.new(-427, 73, 1835) },
		{ min = 725, max = 774,  q = "Area2Quest",      n = 1, mob = "Mercenary",            npc = "Area 2 Quest Giver", fallback = CFrame.new(635, 73, 918) },
		{ min = 775, max = 874,  q = "MarineQuest3",    n = 1, mob = "Marine Lieutenant",    npc = "Marine Quest",       fallback = CFrame.new(-2440, 73, -3217) },
		{ min = 875, max = 9999, q = "ZombieQuest",     n = 1, mob = "Zombie",               npc = "Graveyard Quest",    fallback = CFrame.new(-5494, 49, -794) },
	},
	Sea3 = {
		{ min = 0,    max = 1524, q = "PiratePortQuest", n = 1, mob = "Pirate Millionaire", npc = "Port Quest Giver",   fallback = CFrame.new(-290, 43, 5580) },
		{ min = 1525, max = 1574, q = "AmazonQuest",     n = 1, mob = "Amazon Warrior",     npc = "Amazon Quest",       fallback = CFrame.new(5832, 51, -1105) },
		{ min = 1575, max = 9999, q = "MarineTreeIsland",n = 1, mob = "Marine Commodore",   npc = "Tree Quest Giver",   fallback = CFrame.new(2179, 123, -6740) },
	},
}

local function findNpcCFrame(npcHint, fallback)
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, obj in ipairs(npcs:GetDescendants()) do
			if obj:IsA("BasePart") and (obj.Name == "HumanoidRootPart" or obj.Name == "Head") then
				local parentName = obj.Parent and string.lower(obj.Parent.Name) or ""
				if npcHint and string.find(parentName, string.lower(npcHint), 1, true) then
					return obj.CFrame * CFrame.new(0, 0, 3.5)
				end
			end
		end
	end
	return fallback
end

local function getQuestByLevel(level)
	local seaId = getSeaId()
	local list = (seaId == 2 and QUEST_TABLE.Sea2) or (seaId == 3 and QUEST_TABLE.Sea3) or QUEST_TABLE.Sea1
	local chosen = list[#list]
	for _, entry in ipairs(list) do
		if level >= entry.min and level <= entry.max then
			chosen = entry
			break
		end
	end
	local npcCF = findNpcCFrame(chosen.npc, chosen.fallback)
	return chosen.q, chosen.n, chosen.mob, npcCF
end

local function isQuestGuiVisible()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	if not main then return false end
	for _, n in ipairs({ "Quest", "QuestFrame" }) do
		local q = main:FindFirstChild(n)
		if q and q:IsA("GuiObject") and q.Visible then return true end
	end
	return false
end

local function ensureHRP()
	local ch = LocalPlayer.Character
	if not ch then return nil end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not hrp then return nil end
	return ch, hum, hrp
end

local function ensureAnchor(hrp)
	if not bodyVel or not bodyVel.Parent then
		bodyVel = Instance.new("BodyVelocity")
		bodyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bodyVel.Velocity = Vector3.zero
	end
	if bodyVel.Parent ~= hrp then bodyVel.Parent = hrp end
end

local function clearAnchor()
	if bodyVel then pcall(function() bodyVel:Destroy() end); bodyVel = nil end
end

local function moveTo(cf)
	local _, _, hrp = ensureHRP()
	if not hrp then return end
	ensureAnchor(hrp)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	local d = (hrp.Position - cf.Position).Magnitude
	if d > 260 then
		hrp.CFrame = CFrame.new(hrp.Position:Lerp(cf.Position, 0.35))
	else
		hrp.CFrame = cf
	end
end

local function tryStartQuest(qName, qNum, npcCF)
	local _, _, hrp = ensureHRP()
	if not hrp then return false end

	-- Di chuyển đúng tới NPC trước khi gọi remote
	if (hrp.Position - npcCF.Position).Magnitude > 14 then
		moveTo(npcCF)
		return false
	end

	local comm = getCommF()
	if comm and (os.clock() - lastQuestCall) >= 0.9 then
		lastQuestCall = os.clock()
		local attempts = {
			function() return comm:InvokeServer("StartQuest", qName, qNum) end,
			function() return comm:InvokeServer("StartQuest", qName) end,
		}
		for _, fn in ipairs(attempts) do
			pcall(fn)
			if isQuestGuiVisible() then return true end
		end
	end
	return isQuestGuiVisible()
end

local function equipWeapon()
	local ch = LocalPlayer.Character
	local bp = LocalPlayer:FindFirstChild("Backpack")
	if not ch or not bp then return nil end
	local cur = ch:FindFirstChildOfClass("Tool")
	if cur then return cur end
	for _, pref in ipairs({ "Melee", "Sword", "Blox Fruit" }) do
		for _, t in ipairs(bp:GetChildren()) do
			if t:IsA("Tool") and t.ToolTip == pref then
				t.Parent = ch
				return t
			end
		end
	end
	return nil
end

-- ================= OE + GOM QUÁI + ĐÁNH QUÁI =================
local function restoreOE()
	for root, orig in pairs(ExpandedRoots) do
		if root and root.Parent then pcall(function() root.Size = orig end) end
		ExpandedRoots[root] = nil
	end
end

local function applyOE(mob, root)
	if not State.AutoOE or not root then return end
	pcall(function()
		if typeof(sethiddenproperty) == "function" then
			sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
		end
	end)
	if not ExpandedRoots[root] then ExpandedRoots[root] = root.Size end
	local sz = math.clamp(State.Range * 0.45, 22, 62)
	pcall(function()
		root.Size = Vector3.new(sz, sz, sz)
		root.Transparency = 1
		root.CanCollide = false
	end)
	for _, p in ipairs(mob:GetChildren()) do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then p.CanCollide = false end
	end
end

local function gatherAndPickMob(anchorPos, mobName)
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return nil, 0 end
	local list = {}
	for _, mob in ipairs(enemies:GetChildren()) do
		local hum = mob:FindFirstChildOfClass("Humanoid")
		local root = mob:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 and matchesMob(mob.Name, mobName) then
			local d = (root.Position - anchorPos).Magnitude
			if d <= State.Range then
				table.insert(list, { mob = mob, root = root, dist = d })
			end
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)

	if State.AutoGather and #list > 0 then
		local center = anchorPos + Vector3.new(0, -2, -4)
		for i, item in ipairs(list) do
			local off = Vector3.new(((i % 3) - 1) * 2.2, 0, -math.floor(i / 3) * 2.2)
			pcall(function()
				item.root.AssemblyLinearVelocity = Vector3.zero
				item.root.AssemblyAngularVelocity = Vector3.zero
				item.root.CanCollide = false
				item.root.CFrame = CFrame.new(center + off)
			end)
			applyOE(item.mob, item.root)
		end
	end
	return list[1] and list[1].mob or nil, #list
end

local function autoAttack(tool)
	if not State.AutoAttack then return end
	if (os.clock() - lastAttackCall) < 0.08 then return end
	lastAttackCall = os.clock()
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton1(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
	end)
	if tool then pcall(function() tool:Activate() end) end
	if State.AutoOE and (os.clock() - lastSkillCall) >= 1.2 then
		lastSkillCall = os.clock()
		for _, k in ipairs({ Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C }) do
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, k, false, game)
				task.wait(0.02)
				VirtualInputManager:SendKeyEvent(false, k, false, game)
			end)
		end
	end
end

local function stepFarm()
	if not (State.Running and State.AutoFarm) then
		clearAnchor()
		restoreOE()
		return
	end
	local _, _, hrp = ensureHRP()
	if not hrp then return end

	local level = getBasicStats()
	if level >= State.MaxLevel then
		State.Checklist.MaxLevel = true
		State.Details.QuestState = "MAX LV"
		clearAnchor()
		restoreOE()
		return
	end

	local visible = isQuestGuiVisible()
	if LockedQuest.WasVisible and not visible then
		LockedQuest.Active = false
		pushLog("Done Q -> nhận Q mới")
	end
	LockedQuest.WasVisible = visible

	local qName, qNum, mobName, npcCF = getQuestByLevel(level)

	if not LockedQuest.Active and not visible then
		State.Details.QuestState = "Tới NPC Q"
		local ok = tryStartQuest(qName, qNum, npcCF)
		if ok or isQuestGuiVisible() then
			LockedQuest = {
				Active = true,
				Name = qName,
				Num = qNum,
				Mob = mobName,
				Pos = npcCF,
				WasVisible = true,
			}
			pushLog("Đã nhận Q: " .. qName)
		end
		return
	end

	if not LockedQuest.Active and visible then
		LockedQuest = { Active = true, Name = qName, Num = qNum, Mob = mobName, Pos = npcCF, WasVisible = true }
	end

	local targetMobName = LockedQuest.Mob or mobName
	local anchor = (LockedQuest.Pos or npcCF).Position

	local enemies = Workspace:FindFirstChild("Enemies")
	if enemies then
		for _, m in ipairs(enemies:GetChildren()) do
			local hum = m:FindFirstChildOfClass("Humanoid")
			local root = m:FindFirstChild("HumanoidRootPart")
			if hum and root and hum.Health > 0 and matchesMob(m.Name, targetMobName) then
				anchor = root.Position
				break
			end
		end
	end

	local target, count = gatherAndPickMob(anchor, targetMobName)
	State.Details.MobCount = count

	if target and target:FindFirstChild("HumanoidRootPart") then
		local tRoot = target.HumanoidRootPart
		State.Details.QuestState = "Farm " .. count
		local tool = equipWeapon()
		moveTo(CFrame.lookAt(tRoot.Position + Vector3.new(0, State.HoverHeight, 0), tRoot.Position))
		autoAttack(tool)
	else
		State.Details.QuestState = "Tìm " .. tostring(targetMobName)
		moveTo(CFrame.new(anchor + Vector3.new(0, 22, 0)))
	end
end

local noclipConn = RunService.Stepped:Connect(function()
	if not (State.Running and State.AutoFarm) then return end
	local ch = LocalPlayer.Character
	if not ch then return end
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
	end
end)

-- ================= UI NHỎ GỌN + STATUS SCROLL =================
local C = {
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

local function corner(o, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = o end
local function stroke(o, col, t) local s = Instance.new("UIStroke"); s.Color = col; s.Thickness = t or 1.4; s.Parent = o end

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(0, 104, 0, 30)
ToggleBtn.Position = UDim2.new(0, 10, 0, 10)
ToggleBtn.BackgroundColor3 = C.Panel
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.TextSize = 11
ToggleBtn.TextColor3 = C.OrangeSoft
ToggleBtn.Text = "✦ KuKem UI"
ToggleBtn.Active = true
ToggleBtn.Draggable = true
ToggleBtn.Parent = ScreenGui
corner(ToggleBtn, 7)
stroke(ToggleBtn, C.Orange, 1.8)

local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 470, 0, 290)
Main.Position = UDim2.new(0.5, -235, 0.5, -145)
Main.BackgroundColor3 = C.Bg
Main.ClipsDescendants = true
Main.Active = true
Main.Draggable = true
Main.Parent = ScreenGui
corner(Main, 9)
stroke(Main, C.Orange, 2)

ToggleBtn.MouseButton1Click:Connect(function() Main.Visible = not Main.Visible end)
ScreenGui.Destroying:Connect(function()
	if noclipConn then noclipConn:Disconnect() end
	clearAnchor()
	restoreOE()
end)

local Top = Instance.new("Frame")
Top.Size = UDim2.new(1, -10, 0, 30)
Top.Position = UDim2.new(0, 5, 0, 5)
Top.BackgroundColor3 = C.Panel
Top.ClipsDescendants = true
Top.Parent = Main
corner(Top, 6)
stroke(Top, C.OrangeSoft, 1)

local TopTitle = Instance.new("TextLabel")
TopTitle.Size = UDim2.new(0.72, -6, 1, 0)
TopTitle.Position = UDim2.new(0, 8, 0, 0)
TopTitle.BackgroundTransparency = 1
TopTitle.Font = Enum.Font.GothamBold
TopTitle.TextSize = 12
TopTitle.TextXAlignment = Enum.TextXAlignment.Left
TopTitle.TextTruncate = Enum.TextTruncate.AtEnd
TopTitle.TextColor3 = C.OrangeSoft
TopTitle.Text = "KuKem Premium • Kaitun"
TopTitle.Parent = Top

local Pill = Instance.new("TextLabel")
Pill.Size = UDim2.new(0.25, 0, 0, 20)
Pill.Position = UDim2.new(0.74, 0, 0.5, -10)
Pill.BackgroundColor3 = C.Green
Pill.Font = Enum.Font.GothamBold
Pill.TextSize = 10
Pill.TextColor3 = Color3.new(1, 1, 1)
Pill.Text = "AUTO ON"
Pill.Parent = Top
corner(Pill, 5)

local Body = Instance.new("Frame")
Body.Size = UDim2.new(1, -10, 1, -98)
Body.Position = UDim2.new(0, 5, 0, 40)
Body.BackgroundTransparency = 1
Body.ClipsDescendants = true
Body.Parent = Main

local Left = Instance.new("Frame")
Left.Size = UDim2.new(0.55, -3, 1, 0)
Left.BackgroundColor3 = C.Panel
Left.ClipsDescendants = true
Left.Parent = Body
corner(Left, 7)
stroke(Left, C.Orange, 1)

local StatsBox = Instance.new("TextLabel")
StatsBox.Size = UDim2.new(1, -8, 0, 54)
StatsBox.Position = UDim2.new(0, 4, 0, 4)
StatsBox.BackgroundColor3 = C.Card
StatsBox.Font = Enum.Font.Code
StatsBox.TextSize = 10
StatsBox.TextXAlignment = Enum.TextXAlignment.Left
StatsBox.TextYAlignment = Enum.TextYAlignment.Top
StatsBox.TextWrapped = true
StatsBox.TextTruncate = Enum.TextTruncate.AtEnd
StatsBox.TextColor3 = C.Text
StatsBox.Text = "Loading..."
StatsBox.Parent = Left
corner(StatsBox, 5)

local Grid = Instance.new("Frame")
Grid.Size = UDim2.new(1, -8, 1, -64)
Grid.Position = UDim2.new(0, 4, 0, 62)
Grid.BackgroundTransparency = 1
Grid.Parent = Left

local gl = Instance.new("UIGridLayout")
gl.CellSize = UDim2.new(0.5, -3, 0, 24)
gl.CellPadding = UDim2.new(0, 6, 0, 4)
gl.Parent = Grid

local function addBtn(txt, fn)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = C.Btn
	b.Font = Enum.Font.GothamBold
	b.TextSize = 9
	b.TextTruncate = Enum.TextTruncate.AtEnd
	b.TextColor3 = C.Text
	b.Text = txt
	b.Parent = Grid
	corner(b, 5)
	stroke(b, C.Orange, 1)
	b.MouseButton1Click:Connect(fn)
	return b
end

addBtn("FARM: ON/OFF", function() State.AutoFarm = not State.AutoFarm end)
addBtn("GOM: ON/OFF", function() State.AutoGather = not State.AutoGather end)
local oeBtn = addBtn("OE: ON", function() State.AutoOE = not State.AutoOE; if not State.AutoOE then restoreOE() end end)
local rngBtn = addBtn("RNG: 95", function() rangeIdx = (rangeIdx % #RangePresets) + 1; State.Range = RangePresets[rangeIdx] end)
addBtn("STATS M>D>S", function() State.AutoStats = not State.AutoStats end)
addBtn("ALL CODES", function() redeemAllCodes(true) end)
addBtn("SAVE", function() saveProgress() end)
addBtn("RUN/STOP", function() State.Running = not State.Running; if not State.Running then clearAnchor(); restoreOE() end end)

local Right = Instance.new("Frame")
Right.Size = UDim2.new(0.45, -3, 1, 0)
Right.Position = UDim2.new(0.55, 3, 0, 0)
Right.BackgroundColor3 = C.Panel
Right.ClipsDescendants = true
Right.Parent = Body
corner(Right, 7)
stroke(Right, C.Orange, 1)

local Rows = {}
local Goals = {
	{ "MaxLevel", "MAX LEVEL" },
	{ "CDK", "CDK" },
	{ "SoulGuitar", "SOUL GUITAR" },
	{ "Godhuman", "GODHUMAN" },
	{ "RaceV4", "RACE V4" },
	{ "CompletedAll", "HOÀN THÀNH" },
}

for i, g in ipairs(Goals) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 22)
	row.Position = UDim2.new(0, 4, 0, 4 + (i - 1) * 25)
	row.BackgroundColor3 = C.Card
	row.Parent = Right
	corner(row, 5)

	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, 8, 0, 8)
	dot.Position = UDim2.new(0, 8, 0.5, -4)
	dot.BackgroundColor3 = C.Red
	dot.Parent = row
	corner(dot, 999)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -22, 1, 0)
	lbl.Position = UDim2.new(0, 20, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 10
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.TextColor3 = C.Red
	lbl.Text = "✓ " .. g[2]
	lbl.Parent = row
	Rows[g[1]] = { dot = dot, lbl = lbl }
end

local StatusScroll = Instance.new("ScrollingFrame")
StatusScroll.Size = UDim2.new(1, -10, 0, 50)
StatusScroll.Position = UDim2.new(0, 5, 1, -55)
StatusScroll.BackgroundColor3 = C.Panel
StatusScroll.ScrollBarThickness = 2
StatusScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
StatusScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
StatusScroll.ClipsDescendants = true
StatusScroll.Parent = Main
corner(StatusScroll, 6)
stroke(StatusScroll, C.Orange, 1)

local StatusText = Instance.new("TextLabel")
StatusText.Size = UDim2.new(1, -8, 0, 0)
StatusText.Position = UDim2.new(0, 4, 0, 2)
StatusText.AutomaticSize = Enum.AutomaticSize.Y
StatusText.BackgroundTransparency = 1
StatusText.Font = Enum.Font.Code
StatusText.TextSize = 9
StatusText.TextXAlignment = Enum.TextXAlignment.Left
StatusText.TextYAlignment = Enum.TextYAlignment.Top
StatusText.TextWrapped = true
StatusText.TextColor3 = C.OrangeSoft
StatusText.Text = "STATUS | Ready"
StatusText.Parent = StatusScroll

-- ================= LOOPS =================
if State.AutoRedeemCodes then
	task.delay(1, function() redeemAllCodes(false) end)
end

task.spawn(function()
	while ScreenGui.Parent do
		runAutoStatsStep()
		stepFarm()
		task.wait(0.14)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		local lv = getBasicStats()
		local pts, m, d, s = getStatPoints()
		State.Details.Sea = getSeaName()
		local race = LocalPlayer:FindFirstChild("Data") and LocalPlayer:FindFirstChild("Data"):FindFirstChild("Race")
		State.Details.Race = race and tostring(race.Value) or "Human"

		State.Checklist.MaxLevel = (lv >= State.MaxLevel) or State.Checklist.MaxLevel
		State.Checklist.CDK = hasTool("Cursed Dual Katana") or State.Checklist.CDK
		State.Checklist.SoulGuitar = hasTool("Soul Guitar") or State.Checklist.SoulGuitar
		State.Checklist.Godhuman = hasTool("Godhuman") or State.Checklist.Godhuman
		State.Checklist.RaceV4 = State.Details.PullLever and State.Checklist.RaceV4
		State.Checklist.CompletedAll = State.Checklist.MaxLevel and State.Checklist.CDK and State.Checklist.SoulGuitar and State.Checklist.Godhuman and State.Checklist.RaceV4

		Pill.Text = State.Running and "AUTO ON" or "STOP"
		Pill.BackgroundColor3 = State.Running and C.Green or C.Red
		oeBtn.Text = State.AutoOE and "OE: ON" or "OE: OFF"
		rngBtn.Text = "RNG: " .. State.Range

		StatsBox.Text = string.format(
			"Lv:%d %s %s\nM:%d D:%d S:%d P:%d\n%s | Code:%s",
			lv, State.Details.Sea, State.Details.Race,
			m, d, s, pts, State.Details.QuestState, State.Details.LastCode
		)

		StatusText.Text = "STATUS:\n" .. (#Logs > 0 and table.concat(Logs, "\n") or State.Details.Status)

		for k, r in pairs(Rows) do
			local ok = State.Checklist[k] == true
			local col = ok and C.Green or C.Red
			r.dot.BackgroundColor3 = col
			r.lbl.TextColor3 = col
		end

		task.wait(0.45)
	end
end)
