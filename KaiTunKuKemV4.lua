-- =========================================================
-- KAITUN AUTO UP V4 - ALL OFF DEFAULT + FULL CHECK + TP
-- =========================================================
if not game:IsLoaded() then
    game.Loaded:Wait()
end
task.wait(2)

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local StartTime = os.clock()

-- Mặc định TẮT toàn bộ chức năng khi chạy script
getgenv().V4Config = {
    Accounts = {
        MainUpGear = LocalPlayer.Name,
        Help1      = "Help1",
        Help2      = "Help2",
    },
    GearSequence = {"a", "a", "b"}, -- a = Blue, b = Red
    HopSettings = {
        MaxPlayers       = 10,
        NearFullMoonMins = 1,
        HopDelay         = 1,
        HopCooldown      = 1,
        AutoHopFullMoon  = false,
        AutoHopMirage    = false,
    },
    TrialSettings = {
        AutoDoneTrial = false,
        AutoResetHelp = false,
        AutoTrainV4   = false,
    },
    Misc = {
        AutoRandomFruit = true,
        AutoStoreFruit  = false,
    },
}

local cfg = getgenv().V4Config
local lastHopTick = 0
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}
local toggleRefreshers = {}

-- Xóa GUI cũ nếu còn chạy chồng
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({
            "KaitunV4HUD",
            "KaitunV4PosterMenu",
            "KaitunV4PosterUI",
            "KaitunV4ToggleMenu",
            "KaitunV4CompactUI",
        }) do
            local old = pg:FindFirstChild(name)
            if old then old:Destroy() end
        end
    end
end)

-- =========================================================
-- TIỆN ÍCH CƠ BẢN
-- =========================================================
local function Trim(s)
    return string.match(tostring(s or ""), "^%s*(.-)%s*$")
end

local function FormatUptime(sec)
    sec = math.max(0, math.floor(sec))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function GetRole()
    local name = LocalPlayer.Name
    if name == cfg.Accounts.MainUpGear then return "MainUpGear" end
    if name == cfg.Accounts.Help1 then return "ACC HELP1" end
    if name == cfg.Accounts.Help2 then return "ACC HELP2" end
    return "Unknown"
end

local function InvokeCommF(...)
    local args = { ... }
    local ok, res = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer(unpack(args))
    end)
    return ok and res or nil
end

-- =========================================================
-- DANH SÁCH CHUẨN ĐỂ CHECK FULL & MASTERY
-- =========================================================
local ALL_MELEES = {
    "Combat", "Black Leg", "Electro", "Fishman Karate", "Dragon Claw",
    "Superhuman", "Death Step", "Sharkman Karate", "Electric Claw",
    "Dragon Talon", "Godhuman", "Sanguine Art"
}

local ALL_GUNS = {
    "Slingshot", "Musket", "Flintlock", "Refined Slingshot", "Refined Flintlock",
    "Kabucha", "Bizarre Rifle", "Bazooka", "Cannon", "Acidum Rifle",
    "Venom Bow", "Serpent Bow", "Soul Guitar"
}

local ALL_RACES = { "Human", "Shark", "Angel", "Rabbit", "Cyborg", "Ghoul", "Draco" }
local FRUIT_STORAGE_CAP = 30 -- Ngưỡng ước lượng nếu remote không trả về max slot

local function AddUnique(list, seen, val)
    val = Trim(val)
    if val == "" or seen[val] then return end
    seen[val] = true
    table.insert(list, val)
end

local function ExtractMastery(item, tool)
    local m = 0
    if type(item) == "table" then
        m = tonumber(item.Mastery or item.mastery or item.Level or 0) or 0
    end
    if tool then
        local lv = tool:FindFirstChild("Level")
        if lv and (lv:IsA("IntValue") or lv:IsA("NumberValue")) then
            m = math.max(m, tonumber(lv.Value) or 0)
        end
        m = math.max(m, tonumber(tool:GetAttribute("Mastery") or 0) or 0)
    end
    return m
end

local function ScanFullStatus()
    local swords, guns, fruits, melees = {}, {}, {}, {}
    local seenS, seenG, seenF, seenM = {}, {}, {}, {}
    local masteryMap = {}
    local totalFruitCount = 0

    local toolByName = {}
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    toolByName[string.lower(tool.Name)] = tool
                end
            end
        end
    end

    local function setMas(name, val)
        local k = string.lower(Trim(name))
        if k == "" then return end
        masteryMap[k] = math.max(masteryMap[k] or 0, tonumber(val) or 0)
    end

    local function classify(name, kind, cnt, mas)
        local n = Trim(name)
        if n == "" then return end
        local k = string.lower(tostring(kind or ""))
        local tool = toolByName[string.lower(n)]
        local m = math.max(tonumber(mas) or 0, ExtractMastery(nil, tool))
        setMas(n, m)

        for _, me in ipairs(ALL_MELEES) do
            if string.lower(n) == string.lower(me) then
                AddUnique(melees, seenM, me)
                return
            end
        end

        if string.find(k, "sword", 1, true) then
            AddUnique(swords, seenS, n)
        elseif string.find(k, "gun", 1, true) or string.find(k, "rifle", 1, true) or string.find(k, "bow", 1, true) then
            AddUnique(guns, seenG, n)
        elseif string.find(k, "fruit", 1, true) then
            local c = math.max(1, tonumber(cnt) or 1)
            totalFruitCount = totalFruitCount + c
            AddUnique(fruits, seenF, c > 1 and (n .. " x" .. c) or n)
        else
            for _, g in ipairs(ALL_GUNS) do
                if string.lower(n) == string.lower(g) then
                    AddUnique(guns, seenG, g)
                    return
                end
            end
            if string.find(string.lower(n), "fruit", 1, true) then
                local c = math.max(1, tonumber(cnt) or 1)
                totalFruitCount = totalFruitCount + c
                AddUnique(fruits, seenF, c > 1 and (n .. " x" .. c) or n)
            end
        end
    end

    -- 1. Quét getInventory
    local inv = InvokeCommF("getInventory")
    if type(inv) == "table" then
        for key, item in pairs(inv) do
            if type(item) == "table" then
                classify(
                    item.Name or item.name or key,
                    item.Type or item.type or "",
                    item.Count or item.count or 1,
                    item.Mastery or item.mastery or item.Level or 0
                )
            elseif type(key) == "string" and item == true then
                classify(key, "", 1, 0)
            end
        end
    end

    -- 2. Quét Backpack & Character
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    classify(tool.Name, tool:GetAttribute("ItemType") or tool.ToolTip or "", 1, ExtractMastery(nil, tool))
                end
            end
        end
    end

    -- 3. Quét kho trái riêng nếu có
    local fruitBag = InvokeCommF("getFruitInventory") or InvokeCommF("GetFruits")
    if type(fruitBag) == "table" then
        for _, f in pairs(fruitBag) do
            if type(f) == "table" and (f.Name or f.name) then
                classify(f.Name or f.name, "Fruit", f.Count or f.count or 1, 0)
            end
        end
    end

    -- 4. Tộc V3 / V4
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    local curRace = (dataFolder and dataFolder:FindFirstChild("Race")) and tostring(dataFolder.Race.Value) or "Unknown"
    local v4Check = InvokeCommF("UpgradeRace", "Check")
    local curTier = (type(v4Check) == "table") and (tonumber(v4Check.Tier or v4Check.Completed or 0) or 0) or 0
    local raceVer = InvokeCommF("Alchemist", "1")
    local raceHistory = InvokeCommF("RaceHistory") or InvokeCommF("GetRaceInfo")

    local v3Set, v4Set = {}, {}
    if type(raceHistory) == "table" then
        for rName, info in pairs(raceHistory) do
            local rn = tostring(rName)
            if type(info) == "table" then
                local v = tonumber(info.Version or info.V or info.Tier or 0) or 0
                if v >= 3 then v3Set[rn] = true end
                if v >= 4 or (tonumber(info.Gear or 0) or 0) > 0 then v4Set[rn] = true end
            elseif type(info) == "number" then
                if info >= 3 then v3Set[rn] = true end
                if info >= 4 then v4Set[rn] = true end
            end
        end
    end

    local hasAwk = LocalPlayer.Backpack:FindFirstChild("Awakening")
        or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Awakening"))
    if curRace ~= "Unknown" then
        if raceVer == -2 or curTier > 0 or hasAwk then v3Set[curRace] = true end
        if curTier > 0 or hasAwk then v4Set[curRace] = true end
    end

    local v3Count, v4Count = 0, 0
    for _ in pairs(v3Set) do v3Count = v3Count + 1 end
    for _ in pairs(v4Set) do v4Count = v4Count + 1 end

    -- 5. Tính Mastery FULL (>= 600 Mas)
    local function countMasFull(list)
        local full = 0
        for _, name in ipairs(list) do
            if (masteryMap[string.lower(name)] or 0) >= 600 then
                full = full + 1
            end
        end
        return full
    end

    local meleeMasFull = countMasFull(melees)
    local swordMasFull = countMasFull(swords)
    local gunMasFull   = countMasFull(guns)

    local function fmtFull(cur, target)
        return (cur >= target) and string.format("FULL (%d/%d)", cur, target) or string.format("%d/%d", cur, target)
    end

    return table.concat({
        string.format("• Võ rương: %s | Mas 600: %s", fmtFull(#melees, #ALL_MELEES), fmtFull(meleeMasFull, math.max(1, #melees))),
        string.format("• Kiếm rương: %s | Mas 600: %s", fmtFull(#swords, math.max(1, #swords)), fmtFull(swordMasFull, math.max(1, #swords))),
        string.format("• Súng rương: %s | Mas 600: %s", fmtFull(#guns, #ALL_GUNS), fmtFull(gunMasFull, math.max(1, #guns))),
        string.format("• Trái rương: %s", fmtFull(totalFruitCount, FRUIT_STORAGE_CAP)),
        string.format("• Tộc V3: %s | Tộc V4: %s", fmtFull(v3Count, #ALL_RACES), fmtFull(v4Count, #ALL_RACES)),
        string.format("• Trái: %s", #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- TELEPORT NHANH QUA CỔNG TIKI / HYDRA / MISSION
-- =========================================================
local function SafeTeleportTo(pos, entranceArg)
    pcall(function()
        if entranceArg then
            InvokeCommF("requestEntrance", entranceArg)
        end
    end)
    task.wait(0.25)
    pcall(function()
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            hrp.CFrame = CFrame.new(pos)
        end
    end)
end

local function TeleportGate(target)
    if target == "Tiki" then
        SafeTeleportTo(Vector3.new(-16547, 55, 1052), Vector3.new(-16547, 55, 1052))
    elseif target == "Hydra" then
        SafeTeleportTo(Vector3.new(5746, 611, -276), Vector3.new(5746, 611, -276))
    elseif target == "Mission" then
        local map = workspace:FindFirstChild("Map")
        local questPart = map and (map:FindFirstChild("Quest", true) or map:FindFirstChild("Mission", true))
        if questPart and questPart:IsA("BasePart") then
            SafeTeleportTo(questPart.Position + Vector3.new(0, 6, 0), nil)
        else
            SafeTeleportTo(Vector3.new(-16218, 9, 439), nil)
        end
    end
end

-- =========================================================
-- TRẠNG THÁI TRĂNG, MIRAGE, GẠT CẦN & V4
-- =========================================================
local function HasMirageIsland()
    local roots = { workspace:FindFirstChild("_WorldOrigin"), workspace:FindFirstChild("Map"), workspace }
    for _, root in ipairs(roots) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                local n = string.lower(obj.Name)
                if string.find(n, "mystic", 1, true) or string.find(n, "mirage", 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function GetMoonStatus()
    local isFullMoon = false
    local sky = Lighting:FindFirstChildOfClass("Sky")
    local moonId = sky and tostring(sky.MoonTextureId or "") or ""
    if string.find(moonId, "9709149431", 1, true) then isFullMoon = true end
    local clockTime = Lighting.ClockTime
    local isNight = (clockTime >= 18 or clockTime < 5)
    local minsToNight = isNight and 0 or math.max(0, math.floor(18 - clockTime))
    return isFullMoon, isNight, minsToNight
end

local function GetLeverStatus()
    local map = workspace:FindFirstChild("Map")
    if map then
        for _, name in ipairs({ "TempleOfTime", "Lever", "PullLever", "ClockLever" }) do
            local found = map:FindFirstChild(name, true)
            if found then
                if found:GetAttribute("Pulled") == true or found:GetAttribute("Activated") == true then return "Đã gạt" end
                for _, d in ipairs(found:GetDescendants()) do
                    if d:IsA("BoolValue") and d.Value == true then return "Đã gạt" end
                end
            end
        end
    end
    if InvokeCommF("CheckTempleDoor") == true then return "Đã gạt" end
    return "Chưa gạt"
end

local function GetV4Progress()
    local done = 0
    local seq = cfg.GearSequence or {"a", "a", "b"}
    local raceData = InvokeCommF("UpgradeRace", "Check")
    if type(raceData) == "table" then
        done = tonumber(raceData.Tier or raceData.Completed or 0) or 0
    end
    local nextCode = seq[math.min(done + 1, 3)] or "a"
    return done, (nextCode == "b") and "Red" or "Blue"
end

-- =========================================================
-- HOP SERVER
-- =========================================================
local function FetchServers(cursor)
    local q = (cursor and cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
    local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s", game.PlaceId, q)
    local ok, raw = pcall(function() return game:HttpGet(url) end)
    if not ok then return nil end
    local okJ, dec = pcall(function() return HttpService:JSONDecode(raw) end)
    return okJ and dec or nil
end

local function HopServer()
    local now = os.clock()
    if now - lastHopTick < (cfg.HopSettings.HopCooldown or 14) then return end
    lastHopTick = now

    local maxP = cfg.HopSettings.MaxPlayers or 5
    local cursor = ""
    for _ = 1, 3 do
        local page = FetchServers(cursor)
        if not page or type(page.data) ~= "table" then break end
        for _, srv in ipairs(page.data) do
            local id = tostring(srv.id or "")
            local playing = tonumber(srv.playing or 999) or 999
            if id ~= "" and id ~= game.JobId and not visitedJobs[id] and playing < maxP then
                visitedJobs[id] = true
                pcall(function()
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LocalPlayer)
                end)
                task.wait(cfg.HopSettings.HopDelay or 5)
                return
            end
        end
        cursor = tostring(page.nextPageCursor or "")
        if cursor == "" then break end
    end
end

TeleportService.TeleportInitFailed:Connect(function()
    lastHopTick = 0
    task.wait(2)
    if cfg.HopSettings.AutoHopFullMoon or cfg.HopSettings.AutoHopMirage then
        HopServer()
    end
end)

-- =========================================================
-- KÉO THẢ MƯỢT
-- =========================================================
local function EnableDrag(frame, handle)
    local dragging = false
    local dragInput, startPos, startFramePos

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startPos = input.Position
            startFramePos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)

    handle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local delta = input.Position - startPos
            frame.Position = UDim2.new(startFramePos.X.Scale, startFramePos.X.Offset + delta.X, startFramePos.Y.Scale, startFramePos.Y.Offset + delta.Y)
        end
    end)
end

-- =========================================================
-- MENU NHỎ GỌN + SWITCH TOGGLE + TP TIKI/HYDRA/MISSION
-- =========================================================
local function BuildMenu()
    local pg = LocalPlayer:WaitForChild("PlayerGui")

    local C_BG       = Color3.fromRGB(7, 13, 34)
    local C_ROW      = Color3.fromRGB(13, 27, 62)
    local C_ROW_INFO = Color3.fromRGB(10, 20, 48)
    local C_GOLD     = Color3.fromRGB(255, 200, 0)
    local C_AMBER    = Color3.fromRGB(235, 118, 22)
    local C_WHITE    = Color3.fromRGB(246, 248, 255)
    local C_MUTE     = Color3.fromRGB(170, 192, 232)
    local C_SW_ON    = Color3.fromRGB(45, 210, 130)
    local C_SW_OFF   = Color3.fromRGB(58, 72, 108)
    local C_BLUE_G   = Color3.fromRGB(65, 195, 255)
    local C_RED_G    = Color3.fromRGB(255, 85, 95)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4CompactUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = pg

    local dock = Instance.new("TextButton")
    dock.Size = UDim2.new(0, 118, 0, 26)
    dock.Position = UDim2.new(0, 10, 0, 10)
    dock.BackgroundColor3 = C_BG
    dock.Text = ""
    dock.AutoButtonColor = false
    dock.Parent = gui
    Instance.new("UICorner", dock).CornerRadius = UDim.new(1, 0)
    local dockStroke = Instance.new("UIStroke")
    dockStroke.Color = C_GOLD
    dockStroke.Thickness = 1.4
    dockStroke.Parent = dock

    local dockKnob = Instance.new("Frame")
    dockKnob.Size = UDim2.new(0, 18, 0, 18)
    dockKnob.Position = UDim2.new(1, -22, 0.5, -9)
    dockKnob.BackgroundColor3 = C_SW_ON
    dockKnob.BorderSizePixel = 0
    dockKnob.Parent = dock
    Instance.new("UICorner", dockKnob).CornerRadius = UDim.new(1, 0)

    local dockTxt = Instance.new("TextLabel")
    dockTxt.Size = UDim2.new(1, -30, 1, 0)
    dockTxt.Position = UDim2.new(0, 9, 0, 0)
    dockTxt.BackgroundTransparency = 1
    dockTxt.TextColor3 = C_GOLD
    dockTxt.Font = Enum.Font.GothamBlack
    dockTxt.TextSize = 10
    dockTxt.TextXAlignment = Enum.TextXAlignment.Left
    dockTxt.Text = "MENU V4"
    dockTxt.Parent = dock
    EnableDrag(dock, dock)

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 540, 0, 320)
    bg.Position = UDim2.new(0.5, -270, 0.5, -160)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 9)
    local bgStroke = Instance.new("UIStroke")
    bgStroke.Color = C_GOLD
    bgStroke.Thickness = 1.2
    bgStroke.Transparency = 0.25
    bgStroke.Parent = bg

    local bgScale = Instance.new("UIScale")
    bgScale.Parent = bg
    local function fitMenu()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        bgScale.Scale = math.clamp(math.min((vp.X - 18) / 540, (vp.Y - 18) / 320), 0.45, 1.0)
    end
    fitMenu()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fitMenu)

    local dragBar = Instance.new("Frame")
    dragBar.Size = UDim2.new(1, 0, 0, 56)
    dragBar.BackgroundTransparency = 1
    dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setMenuVisible(vis)
        bg.Visible = vis
        TweenService:Create(dockKnob, TweenInfo.new(0.16), {
            Position = vis and UDim2.new(1, -22, 0.5, -9) or UDim2.new(0, 4, 0.5, -9),
            BackgroundColor3 = vis and C_SW_ON or C_SW_OFF,
        }):Play()
    end
    dock.MouseButton1Click:Connect(function() setMenuVisible(not bg.Visible) end)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 210, 0, 24)
    title.Position = UDim2.new(0, 12, 0, 8)
    title.BackgroundTransparency = 1
    title.TextColor3 = C_GOLD
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 18
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "AUTO UP V4"
    title.Parent = bg

    local upGearTag = Instance.new("TextLabel")
    upGearTag.Size = UDim2.new(0, 265, 0, 16)
    upGearTag.Position = UDim2.new(0, 12, 0, 32)
    upGearTag.BackgroundTransparency = 1
    upGearTag.TextColor3 = C_MUTE
    upGearTag.Font = Enum.Font.GothamBold
    upGearTag.TextSize = 9
    upGearTag.TextXAlignment = Enum.TextXAlignment.Left
    upGearTag.Text = "UpGear: " .. tostring(cfg.Accounts.MainUpGear)
    upGearTag.Parent = bg
    uiRefs.upGearTag = upGearTag

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 178, 0, 42)
    badge.Position = UDim2.new(1, -214, 0, 9)
    badge.BackgroundColor3 = C_GOLD
    badge.BorderSizePixel = 0
    badge.Parent = bg
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)

    local badgeText = Instance.new("TextLabel")
    badgeText.Size = UDim2.new(1, -8, 1, -6)
    badgeText.Position = UDim2.new(0, 4, 0, 3)
    badgeText.BackgroundTransparency = 1
    badgeText.TextColor3 = C_BG
    badgeText.Font = Enum.Font.GothamBold
    badgeText.TextSize = 9
    badgeText.TextWrapped = true
    badgeText.Text = "00:00:00 | Lever: ...\nALL OFF | Mirage: ..."
    badgeText.Parent = badge
    uiRefs.badge = badgeText

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 22, 0, 22)
    closeBtn.Position = UDim2.new(1, -30, 0, 9)
    closeBtn.BackgroundColor3 = C_ROW
    closeBtn.TextColor3 = C_GOLD
    closeBtn.Font = Enum.Font.GothamBlack
    closeBtn.TextSize = 11
    closeBtn.Text = "✕"
    closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() setMenuVisible(false) end)

    local function makeCol(x)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, 252, 0, 232)
        col.Position = UDim2.new(0, x, 0, 58)
        col.BackgroundTransparency = 1
        col.ScrollBarThickness = 2
        col.ScrollBarImageColor3 = C_GOLD
        col.CanvasSize = UDim2.new(0, 0, 0, 0)
        col.AutomaticCanvasSize = Enum.AutomaticSize.Y
        col.Parent = bg

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 3)
        layout.Parent = col
        return col
    end

    local leftCol  = makeCol(12)
    local rightCol = makeCol(276)

    local function addSection(parent, txt)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 16)
        l.BackgroundTransparency = 1
        l.TextColor3 = C_GOLD
        l.Font = Enum.Font.GothamBlack
        l.TextSize = 10
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = txt
        l.Parent = parent
    end

    local function addSwitch(parent, label, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 3, 1, 0)
        bar.BackgroundColor3 = C_GOLD
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.72, -10, 1, 0)
        t.Position = UDim2.new(0, 9, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 10
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local track = Instance.new("TextButton")
        track.Size = UDim2.new(0, 42, 0, 16)
        track.Position = UDim2.new(1, -48, 0.5, -8)
        track.Text = ""
        track.AutoButtonColor = false
        track.Parent = row
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 12, 0, 12)
        knob.Position = UDim2.new(0, 2, 0.5, -6)
        knob.BackgroundColor3 = C_WHITE
        knob.BorderSizePixel = 0
        knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        local function refresh(instant)
            local on = getter()
            local dur = instant and 0 or 0.14
            TweenService:Create(track, TweenInfo.new(dur), { BackgroundColor3 = on and C_SW_ON or C_SW_OFF }):Play()
            TweenService:Create(knob, TweenInfo.new(dur), { Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6) }):Play()
        end
        refresh(true)
        table.insert(toggleRefreshers, function() refresh(false) end)

        track.MouseButton1Click:Connect(function()
            setter(not getter())
            refresh(false)
        end)
    end

    local function addGearPicker(parent, idx, label)
        local row = Instance.new("Frame")
                row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 3, 1, 0)
        bar.BackgroundColor3 = C_AMBER
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.55, -10, 1, 0)
        t.Position = UDim2.new(0, 9, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 10
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 74, 0, 16)
        btn.Position = UDim2.new(1, -80, 0.5, -8)
        btn.BackgroundColor3 = C_ROW_INFO
        btn.Font = Enum.Font.GothamBlack
        btn.TextSize = 9
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local function refreshGear()
            local isRed = (cfg.GearSequence[idx] == "b")
            btn.Text = isRed and "RED (Đỏ)" or "BLUE (Xanh)"
            btn.TextColor3 = isRed and C_RED_G or C_BLUE_G
        end
        refreshGear()
        table.insert(toggleRefreshers, refreshGear)

        btn.MouseButton1Click:Connect(function()
            cfg.GearSequence[idx] = (cfg.GearSequence[idx] == "b") and "a" or "b"
            refreshGear()
        end)
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.32, -6, 1, 0)
        t.Position = UDim2.new(0, 8, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 9
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(0.66, -6, 0, 18)
        box.Position = UDim2.new(0.34, 0, 0.5, -9)
        box.BackgroundColor3 = C_BG
        box.TextColor3 = C_GOLD
        box.PlaceholderText = placeholder
        box.Font = Enum.Font.GothamBold
        box.TextSize = 9
        box.ClearTextOnFocus = false
        box.Text = tostring(getter() or "")
        box.Parent = row
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

        box.FocusLost:Connect(function()
            local val = Trim(box.Text)
            if val ~= "" then setter(val) else box.Text = tostring(getter() or "") end
        end)
    end

    -- Hàng nút Teleport nhanh Tiki / Hydra / Mission
    local tpRow = Instance.new("Frame")
    tpRow.Size = UDim2.new(1, 0, 0, 24)
    tpRow.BackgroundTransparency = 1
    tpRow.Parent = leftCol

    local function makeTpBtn(txt, xScale, wScale, target)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(wScale, -2, 1, 0)
        b.Position = UDim2.new(xScale, 0, 0, 0)
        b.BackgroundColor3 = C_ROW
        b.TextColor3 = C_GOLD
        b.Font = Enum.Font.GothamBlack
        b.TextSize = 9
        b.Text = txt
        b.Parent = tpRow
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
        local st = Instance.new("UIStroke")
        st.Color = C_AMBER
        st.Thickness = 1
        st.Parent = b
        b.MouseButton1Click:Connect(function() TeleportGate(target) end)
    end
    makeTpBtn("TP Tiki", 0, 0.34, "Tiki")
    makeTpBtn("TP Hydra", 0.34, 0.33, "Hydra")
    makeTpBtn("TP Mission", 0.67, 0.33, "Mission")

    addSection(leftCol, "GEAR & HELP")
    addGearPicker(leftCol, 1, "Gear 1")
    addGearPicker(leftCol, 2, "Gear 2")
    addGearPicker(leftCol, 3, "Gear 3")
    addInput(leftCol, "UpGear", "MainUpGear", function() return cfg.Accounts.MainUpGear end, function(v) cfg.Accounts.MainUpGear = v end)
    addInput(leftCol, "Help 1", "Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)

    addSection(rightCol, "BẬT / TẮT (MẶC ĐỊNH TẮT)")
    addSwitch(rightCol, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addSwitch(rightCol, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addSwitch(rightCol, "Auto Trail", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addSwitch(rightCol, "Auto Train V4", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addSwitch(rightCol, "Auto Reset Help", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addSwitch(rightCol, "Auto Random Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v end)
    addSwitch(rightCol, "Auto Store Fruit", function() return cfg.Misc.AutoStoreFruit end, function(v) cfg.Misc.AutoStoreFruit = v end)

    local invBar = Instance.new("Frame")
    invBar.Size = UDim2.new(1, 0, 0, 18)
    invBar.BackgroundTransparency = 1
    invBar.Parent = rightCol

    local invLbl = Instance.new("TextLabel")
    invLbl.Size = UDim2.new(0.65, 0, 1, 0)
    invLbl.BackgroundTransparency = 1
    invLbl.TextColor3 = C_GOLD
    invLbl.Font = Enum.Font.GothamBlack
    invLbl.TextSize = 10
    invLbl.TextXAlignment = Enum.TextXAlignment.Left
    invLbl.Text = "CHECK FULL & MAS 600"
    invLbl.Parent = invBar

    local scanBtn = Instance.new("TextButton")
    scanBtn.Size = UDim2.new(0, 62, 0, 16)
    scanBtn.Position = UDim2.new(1, -62, 0.5, -8)
    scanBtn.BackgroundColor3 = C_GOLD
    scanBtn.TextColor3 = C_BG
    scanBtn.Font = Enum.Font.GothamBlack
    scanBtn.TextSize = 8
    scanBtn.Text = "QUÉT"
    scanBtn.Parent = invBar
    Instance.new("UICorner", scanBtn).CornerRadius = UDim.new(0, 3)

    local invBox = Instance.new("Frame")
    invBox.Size = UDim2.new(1, 0, 0, 102)
    invBox.BackgroundColor3 = C_ROW_INFO
    invBox.BorderSizePixel = 0
    invBox.Parent = rightCol
    Instance.new("UICorner", invBox).CornerRadius = UDim.new(0, 4)

    local invScroll = Instance.new("ScrollingFrame")
    invScroll.Size = UDim2.new(1, -8, 1, -6)
    invScroll.Position = UDim2.new(0, 4, 0, 3)
    invScroll.BackgroundTransparency = 1
    invScroll.ScrollBarThickness = 2
    invScroll.ScrollBarImageColor3 = C_GOLD
    invScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    invScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    invScroll.Parent = invBox

    local invText = Instance.new("TextLabel")
    invText.Size = UDim2.new(1, -2, 0, 0)
    invText.AutomaticSize = Enum.AutomaticSize.Y
    invText.BackgroundTransparency = 1
    invText.TextColor3 = C_WHITE
    invText.Font = Enum.Font.GothamMedium
    invText.TextSize = 9
    invText.TextXAlignment = Enum.TextXAlignment.Left
    invText.TextYAlignment = Enum.TextYAlignment.Top
    invText.TextWrapped = true
    invText.Text = "Đang quét..."
    invText.Parent = invScroll
    uiRefs.invText = invText

    local function refreshInv()
        task.spawn(function() invText.Text = ScanFullStatus() end)
    end
    scanBtn.MouseButton1Click:Connect(refreshInv)
    refreshInv()

    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -24, 0, 18)
    footer.Position = UDim2.new(0, 12, 1, -22)
    footer.BackgroundTransparency = 1
    footer.TextColor3 = C_MUTE
    footer.Font = Enum.Font.GothamBold
    footer.TextSize = 9
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Text = "Mặc định TẮT tất cả khi vào game · Bấm TP Tiki/Hydra/Mission để dịch chuyển nhanh"
    footer.Parent = bg
end

BuildMenu()

-- =========================================================
-- AUTO RANDOM & STORE FRUIT
-- =========================================================
task.spawn(function()
    while task.wait(12) do
        if cfg.Misc.AutoRandomFruit then InvokeCommF("Cousin", "Buy") end
        if cfg.Misc.AutoStoreFruit then
            pcall(function()
                for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
                    if container then
                        for _, tool in ipairs(container:GetChildren()) do
                            if tool:IsA("Tool") and string.find(tool.Name, "Fruit", 1, true) then
                                local orig = tool:GetAttribute("OriginalName") or tool.Name
                                InvokeCommF("StoreFruit", orig, tool)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- =========================================================
-- VÒNG LẶP CHÍNH
-- =========================================================
task.spawn(function()
    local invTick = 0
    while task.wait(2) do
        local role = GetRole()
        local isFM, _, minsToNight = GetMoonStatus()
        local hasMirage = HasMirageIsland()
        local leverStatus = GetLeverStatus()
        local trialsDone, nextGear = GetV4Progress()
        local playerCount = #Players:GetPlayers()
        local maxP = cfg.HopSettings.MaxPlayers or 5
        local uptimeStr = FormatUptime(os.clock() - StartTime)

        if uiRefs.upGearTag then
            uiRefs.upGearTag.Text = string.format("UpGear: %s (%s)", tostring(cfg.Accounts.MainUpGear), role)
        end
        if uiRefs.badge then
            uiRefs.badge.Text = string.format(
                "%s | Lever: %s\nMoon: %s | Mirage: %s | %d/3 %s",
                uptimeStr, leverStatus, isFM and "FULL" or (minsToNight .. "m"),
                hasMirage and "YES" or "NO", trialsDone, nextGear
            )
        end

        for _, fn in ipairs(toggleRefreshers) do pcall(fn) end

        invTick = invTick + 2
        if invTick >= 25 and uiRefs.invText then
            invTick = 0
            task.spawn(function() uiRefs.invText.Text = ScanFullStatus() end)
        end

        if role == "MainUpGear" then
            local needHopFull = cfg.HopSettings.AutoHopFullMoon and (
                (not isFM and minsToNight > (cfg.HopSettings.NearFullMoonMins or 5)) or playerCount >= maxP
            )
            local needHopMirage = cfg.HopSettings.AutoHopMirage and (not hasMirage)
            if needHopFull or (not cfg.HopSettings.AutoHopFullMoon and needHopMirage) then
                HopServer()
            end
        end

        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local inTrial = hrp and (hrp.Position.Y > 2500)

        if inTrial and cfg.TrialSettings.AutoDoneTrial then
            if (role == "Help1" or role == "Help2") and cfg.TrialSettings.AutoResetHelp then
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    task.wait(1.5)
                    hum.Health = 0
                end
            elseif role == "MainUpGear" then
                local seq = cfg.GearSequence or {"a", "a", "b"}
                local nextCode = seq[math.min(trialsDone + 1, 3)] or "a"
                InvokeCommF("UpgradeRace", "Buy", (nextCode == "b") and "Red" or "Blue")
            end
        end

        if role == "MainUpGear" and not inTrial and cfg.TrialSettings.AutoTrainV4 then
            pcall(function()
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                task.wait(0.08)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
            end)
        end
    end
end)
