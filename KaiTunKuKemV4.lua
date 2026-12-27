-- =========================================================
-- KAITUN AUTO UP V4 - COMPACT POSTER & INVENTORY SCANNER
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
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local StartTime = os.clock()

-- Cấu hình mặc định
getgenv().V4Config = getgenv().V4Config or {
    Accounts = {
        MainUpGear = "MainUpGear",
        Help1      = "Help1",
        Help2      = "Help2",
    },
    -- "a" = Blue (Xanh), "b" = Red (Đỏ)
    GearSequence = {"a", "a", "b"},
    HopSettings = {
        MaxPlayers       = 5,
        NearFullMoonMins = 5,
        HopDelay         = 5,
        HopCooldown      = 14,
        AutoHopFullMoon  = true,
        AutoHopMirage    = true,
    },
    TrialSettings = {
        AutoDoneTrial = true,
        AutoResetHelp = true,
        AutoTrainV4   = true,
    },
    Misc = {
        AutoRandomFruit = true,
        AutoStoreFruit  = true,
    },
}

local cfg = getgenv().V4Config
if type(cfg.GearSequence) ~= "table" or #cfg.GearSequence < 3 then
    cfg.GearSequence = {"a", "a", "b"}
end

local lastHopTick = 0
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}
local toggleRefreshers = {}

-- Xóa các GUI cũ nếu còn chạy chồng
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
    if name == cfg.Accounts.Help1 then return "Help1" end
    if name == cfg.Accounts.Help2 then return "Help2" end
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
-- QUÉT KHO ĐỒ & TỘC V3 / V4 DẠNG CHỮ
-- =========================================================
local KNOWN_MELEES = {
    "Combat", "Black Leg", "Electro", "Fishman Karate", "Dragon Claw",
    "Superhuman", "Death Step", "Sharkman Karate", "Electric Claw",
    "Dragon Talon", "Godhuman", "Sanguine Art"
}

local ALL_RACES = { "Human", "Shark", "Angel", "Rabbit", "Cyborg", "Ghoul", "Draco" }

local function ScanInventoryAndRaces()
    local swords, guns, fruits, melees = {}, {}, {}, {}
    local seenMelee = {}

    -- 1. Đọc từ Remote GetInventory của Blox Fruits
    local inv = InvokeCommF("getInventory")
    if type(inv) == "table" then
        for _, item in ipairs(inv) do
            if type(item) == "table" then
                local iType = tostring(item.Type or "")
                local iName = tostring(item.Name or "")
                if iName ~= "" then
                    if iType == "Sword" then
                        table.insert(swords, iName)
                    elseif iType == "Gun" then
                        table.insert(guns, iName)
                    elseif iType == "Blox Fruit" then
                        local cnt = tonumber(item.Count or 1) or 1
                        table.insert(fruits, cnt > 1 and (iName .. " x" .. cnt) or iName)
                    elseif iType == "FightingStyle" or iType == "Melee" then
                        if not seenMelee[iName] then
                            seenMelee[iName] = true
                            table.insert(melees, iName)
                        end
                    end
                end
            end
        end
    end

    -- 2. Quét thêm võ đang trang bị trong Backpack / Character
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    for _, mName in ipairs(KNOWN_MELEES) do
                        if tool.Name == mName and not seenMelee[mName] then
                            seenMelee[mName] = true
                            table.insert(melees, mName)
                        end
                    end
                end
            end
        end
    end

    -- 3. Kiểm tra Tộc hiện tại & danh sách Tộc V3 / V4
    local curRace = "Unknown"
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    if dataFolder and dataFolder:FindFirstChild("Race") then
        curRace = tostring(dataFolder.Race.Value)
    end

    local v3List, v4List = {}, {}
    local raceVer = InvokeCommF("Alchemist", "1")
    local v4Check = InvokeCommF("UpgradeRace", "Check")
    local curTier = (type(v4Check) == "table") and (tonumber(v4Check.Tier or v4Check.Completed or 0) or 0) or 0

    -- Kiểm tra các tộc đã mở V3/V4 nếu game lưu trong Inventory / RaceHistory / Attributes
    local raceHistory = InvokeCommF("RaceHistory") or InvokeCommF("GetRaceInfo")
    if type(raceHistory) == "table" then
        for rName, info in pairs(raceHistory) do
            local label = tostring(rName)
            if type(info) == "table" then
                local v = tonumber(info.Version or info.V or info.Tier or 0) or 0
                if v >= 3 then table.insert(v3List, label) end
                if v >= 4 or (tonumber(info.Gear or 0) or 0) > 0 then
                    table.insert(v4List, label .. (info.Gear and ("(G" .. tostring(info.Gear) .. ")") or ""))
                end
            elseif type(info) == "number" then
                if info >= 3 then table.insert(v3List, label) end
                if info >= 4 then table.insert(v4List, label) end
            end
        end
    end

    -- Bổ sung tộc hiện tại dựa theo trạng thái thực tế
    if curRace ~= "Unknown" then
        local hasCurV3 = false
        for _, v in ipairs(v3List) do
            if string.find(v, curRace, 1, true) then hasCurV3 = true end
        end
        if not hasCurV3 and (raceVer == -2 or curTier > 0 or LocalPlayer.Backpack:FindFirstChild("Awakening") or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Awakening"))) then
            table.insert(v3List, curRace)
        end

        local hasCurV4 = false
        for _, v in ipairs(v4List) do
            if string.find(v, curRace, 1, true) then hasCurV4 = true end
        end
        if not hasCurV4 and (curTier > 0 or LocalPlayer.Backpack:FindFirstChild("Awakening") or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Awakening"))) then
            table.insert(v4List, curRace .. "(G" .. curTier .. ")")
        end
    end

    table.sort(swords)
    table.sort(guns)
    table.sort(fruits)

    local lines = {
        string.format("• Tộc đang dùng: %s (Tier V4: %d/3)", curRace, curTier),
        string.format("• Tộc V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Chưa có"),
        string.format("• Tộc V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Chưa có"),
        string.format("• Võ (%d): %s", #melees, #melees > 0 and table.concat(melees, ", ") or "Không rõ"),
        string.format("• Kiếm (%d): %s", #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
        string.format("• Súng (%d): %s", #guns, #guns > 0 and table.concat(guns, ", ") or "Trống"),
        string.format("• Trái (%d): %s", #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }
    return table.concat(lines, "\n")
end

-- =========================================================
-- KIỂM TRA TRĂNG, MIRAGE, GẠT CẦN & TIẾN ĐỘ V4
-- =========================================================
local function HasMirageIsland()
    local roots = {
        workspace:FindFirstChild("_WorldOrigin"),
        workspace:FindFirstChild("Map"),
        workspace,
    }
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
    if string.find(moonId, "9709149431", 1, true) then
        isFullMoon = true
    end

    local moonVal = Lighting:FindFirstChild("Moon") or ReplicatedStorage:FindFirstChild("Moon")
    if moonVal and (moonVal:IsA("StringValue") or moonVal:IsA("IntValue")) then
        local v = string.lower(tostring(moonVal.Value))
        if string.find(v, "full", 1, true) or v == "1" then
            isFullMoon = true
        end
    end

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
                if found:GetAttribute("Pulled") == true or found:GetAttribute("Activated") == true then
                    return "Đã gạt"
                end
                for _, d in ipairs(found:GetDescendants()) do
                    if d:IsA("BoolValue") and d.Value == true then
                        return "Đã gạt"
                    end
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

    local parts = {}
    for i = 1, 3 do
        local c = (seq[i] == "b") and "Red" or "Blue"
        local st = (i <= done) and "OK" or "WAIT"
        table.insert(parts, string.format("G%d:%s(%s)", i, c, st))
    end

    local nextCode = seq[math.min(done + 1, 3)] or "a"
    return done, (nextCode == "b") and "Red" or "Blue", table.concat(parts, " ")
end

-- =========================================================
-- HOP SERVER
-- =========================================================
local function FetchServers(cursor)
    local q = (cursor and cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
    local url = string.format(
        "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
        game.PlaceId,
        q
    )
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
-- KÉO THẢ MƯỢT (TOUCH + MOUSE)
-- =========================================================
local function EnableDrag(frame, handle)
    local dragging = false
    local dragInput, startPos, startFramePos

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startPos = input.Position
            startFramePos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    handle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local delta = input.Position - startPos
            frame.Position = UDim2.new(
                startFramePos.X.Scale,
                startFramePos.X.Offset + delta.X,
                startFramePos.Y.Scale,
                startFramePos.Y.Offset + delta.Y
            )
        end
    end)
end

-- =========================================================
-- MENU COMPACT 2 CỘT + CHỌN GEAR + SHOW KHO DẠNG CHỮ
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
    local C_OK       = Color3.fromRGB(85, 255, 165)
    local C_OFF      = Color3.fromRGB(255, 95, 95)
    local C_BLUE_G   = Color3.fromRGB(65, 195, 255)
    local C_RED_G    = Color3.fromRGB(255, 85, 95)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4CompactUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = pg

    -- Nút bật/tắt menu đẹp (pill badge có đèn trạng thái + kéo thả được)
    local toggleDock = Instance.new("TextButton")
    toggleDock.Size = UDim2.new(0, 136, 0, 32)
    toggleDock.Position = UDim2.new(0, 14, 0, 14)
    toggleDock.BackgroundColor3 = C_BG
    toggleDock.Text = ""
    toggleDock.AutoButtonColor = false
    toggleDock.Parent = gui
    Instance.new("UICorner", toggleDock).CornerRadius = UDim.new(1, 0)

    local dockStroke = Instance.new("UIStroke")
    dockStroke.Color = C_GOLD
    dockStroke.Thickness = 1.6
    dockStroke.Parent = toggleDock

    local statusDot = Instance.new("Frame")
    statusDot.Size = UDim2.new(0, 10, 0, 10)
    statusDot.Position = UDim2.new(0, 11, 0.5, -5)
    statusDot.BackgroundColor3 = C_OK
    statusDot.BorderSizePixel = 0
    statusDot.Parent = toggleDock
    Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

    local dockLabel = Instance.new("TextLabel")
    dockLabel.Size = UDim2.new(1, -28, 1, 0)
    dockLabel.Position = UDim2.new(0, 25, 0, 0)
    dockLabel.BackgroundTransparency = 1
    dockLabel.TextColor3 = C_GOLD
    dockLabel.Font = Enum.Font.GothamBlack
    dockLabel.TextSize = 11
    dockLabel.TextXAlignment = Enum.TextXAlignment.Left
    dockLabel.Text = "KAITUN V4 · MỞ"
    dockLabel.Parent = toggleDock

    EnableDrag(toggleDock, toggleDock)

    -- Khung menu chính nhỏ gọn (660 x 390)
    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 660, 0, 390)
    bg.Position = UDim2.new(0.5, -330, 0.5, -195)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 10)

    local bgStroke = Instance.new("UIStroke")
    bgStroke.Color = C_GOLD
    bgStroke.Thickness = 1.4
    bgStroke.Transparency = 0.25
    bgStroke.Parent = bg

    local bgScale = Instance.new("UIScale")
    bgScale.Parent = bg

    local function fitMenu()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        bgScale.Scale = math.clamp(math.min((vp.X - 20) / 660, (vp.Y - 20) / 390), 0.48, 1.08)
    end
    fitMenu()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fitMenu)

    local dragBar = Instance.new("Frame")
    dragBar.Size = UDim2.new(1, 0, 0, 74)
    dragBar.BackgroundTransparency = 1
    dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setMenuVisible(vis)
        bg.Visible = vis
        statusDot.BackgroundColor3 = vis and C_OK or C_OFF
        dockLabel.Text = vis and "KAITUN V4 · MỞ" or "KAITUN V4 · TẮT"
    end
    toggleDock.MouseButton1Click:Connect(function()
        setMenuVisible(not bg.Visible)
    end)

    -- Header gọn
        local namePill = Instance.new("Frame")
    namePill.Size = UDim2.new(0, 104, 0, 18)
    namePill.Position = UDim2.new(0, 16, 0, 10)
    namePill.BackgroundColor3 = C_GOLD
    namePill.BorderSizePixel = 0
    namePill.Parent = bg
    Instance.new("UICorner", namePill).CornerRadius = UDim.new(0, 4)

    local namePillTxt = Instance.new("TextLabel")
    namePillTxt.Size = UDim2.new(1, -6, 1, 0)
    namePillTxt.Position = UDim2.new(0, 3, 0, 0)
    namePillTxt.BackgroundTransparency = 1
    namePillTxt.TextColor3 = C_BG
    namePillTxt.Font = Enum.Font.GothamBlack
    namePillTxt.TextSize = 10
    namePillTxt.Text = "Ng Tuấn Kiệt"
    namePillTxt.Parent = namePill

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 270, 0, 32)
    title.Position = UDim2.new(0, 16, 0, 29)
    title.BackgroundTransparency = 1
    title.TextColor3 = C_GOLD
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 24
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "AUTO UP V4"
    title.Parent = bg

    local subLine = Instance.new("TextLabel")
    subLine.Size = UDim2.new(0, 375, 0, 16)
    subLine.Position = UDim2.new(0, 16, 0, 60)
    subLine.BackgroundTransparency = 1
    subLine.TextColor3 = C_MUTE
    subLine.Font = Enum.Font.GothamMedium
    subLine.TextSize = 10
    subLine.TextXAlignment = Enum.TextXAlignment.Left
    subLine.Text = "Gear Picker · Full Moon <5p · Mirage · Inventory Text"
    subLine.Parent = bg

    -- Badge vàng góc phải
    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 212, 0, 58)
    badge.Position = UDim2.new(1, -252, 0, 14)
    badge.BackgroundColor3 = C_GOLD
    badge.BorderSizePixel = 0
    badge.Parent = bg
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)

    local badgeText = Instance.new("TextLabel")
    badgeText.Size = UDim2.new(1, -10, 1, -8)
    badgeText.Position = UDim2.new(0, 5, 0, 4)
    badgeText.BackgroundTransparency = 1
    badgeText.TextColor3 = C_BG
    badgeText.Font = Enum.Font.GothamBold
    badgeText.TextSize = 10
    badgeText.TextWrapped = true
    badgeText.Text = "ROLE: ... | TIME: 00:00:00\nMOON: ... | MIRAGE: ..."
    badgeText.Parent = badge
    uiRefs.badge = badgeText

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 24, 0, 24)
    closeBtn.Position = UDim2.new(1, -32, 0, 14)
    closeBtn.BackgroundColor3 = C_ROW
    closeBtn.TextColor3 = C_GOLD
    closeBtn.Font = Enum.Font.GothamBlack
    closeBtn.TextSize = 12
    closeBtn.Text = "✕"
    closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)
    closeBtn.MouseButton1Click:Connect(function() setMenuVisible(false) end)

    -- 2 cột gọn (308px mỗi cột)
    local function makeCol(x)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, 308, 0, 272)
        col.Position = UDim2.new(0, x, 0, 82)
        col.BackgroundTransparency = 1
        col.ScrollBarThickness = 2
        col.ScrollBarImageColor3 = C_GOLD
        col.CanvasSize = UDim2.new(0, 0, 0, 0)
        col.AutomaticCanvasSize = Enum.AutomaticSize.Y
        col.Parent = bg

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 4)
        layout.Parent = col
        return col
    end

    local leftCol  = makeCol(16)
    local rightCol = makeCol(336)

    local function addSection(parent, txt)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 18)
        l.BackgroundTransparency = 1
        l.TextColor3 = C_GOLD
        l.Font = Enum.Font.GothamBlack
        l.TextSize = 11
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = txt
        l.Parent = parent
    end

    local function addToggle(parent, label, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 28)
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
        t.Position = UDim2.new(0, 10, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 58, 0, 20)
        btn.Position = UDim2.new(1, -64, 0.5, -10)
        btn.BackgroundColor3 = C_ROW_INFO
        btn.Font = Enum.Font.GothamBlack
        btn.TextSize = 10
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local function refresh()
            local on = getter()
            btn.Text = on and "ON" or "OFF"
            btn.TextColor3 = on and C_OK or C_OFF
        end
        refresh()
        table.insert(toggleRefreshers, refresh)

        btn.MouseButton1Click:Connect(function()
            setter(not getter())
            refresh()
        end)
    end

    local function addGearPicker(parent, slotIndex, label)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 28)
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
        t.Size = UDim2.new(0.62, -10, 1, 0)
        t.Position = UDim2.new(0, 10, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 82, 0, 20)
        btn.Position = UDim2.new(1, -88, 0.5, -10)
        btn.BackgroundColor3 = C_ROW_INFO
        btn.Font = Enum.Font.GothamBlack
        btn.TextSize = 10
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local function refreshGearBtn()
            local isRed = (cfg.GearSequence[slotIndex] == "b")
            btn.Text = isRed and "RED (Đỏ)" or "BLUE (Xanh)"
            btn.TextColor3 = isRed and C_RED_G or C_BLUE_G
        end
        refreshGearBtn()
        table.insert(toggleRefreshers, refreshGearBtn)

        btn.MouseButton1Click:Connect(function()
            cfg.GearSequence[slotIndex] = (cfg.GearSequence[slotIndex] == "b") and "a" or "b"
            refreshGearBtn()
        end)
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 28)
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
        t.Size = UDim2.new(0.34, -10, 1, 0)
        t.Position = UDim2.new(0, 10, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 10
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(0.64, -8, 0, 20)
        box.Position = UDim2.new(0.36, 0, 0.5, -10)
        box.BackgroundColor3 = C_BG
        box.TextColor3 = C_GOLD
        box.PlaceholderText = placeholder
        box.Font = Enum.Font.GothamBold
        box.TextSize = 10
        box.ClearTextOnFocus = false
        box.Text = tostring(getter() or "")
        box.Parent = row
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

        box.FocusLost:Connect(function()
            local val = Trim(box.Text)
            if val ~= "" then setter(val) else box.Text = tostring(getter() or "") end
        end)
    end

    local function addInfo(parent, label, key, initText)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 26)
        row.BackgroundColor3 = C_ROW_INFO
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.42, -8, 1, 0)
        t.Position = UDim2.new(0, 8, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_MUTE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 10
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local v = Instance.new("TextLabel")
        v.Size = UDim2.new(0.56, -8, 1, 0)
        v.Position = UDim2.new(0.43, 0, 0, 0)
        v.BackgroundTransparency = 1
        v.TextColor3 = C_GOLD
        v.Font = Enum.Font.GothamBlack
        v.TextSize = 10
        v.TextXAlignment = Enum.TextXAlignment.Right
        v.Text = initText
        v.Parent = row
        uiRefs[key] = v
    end

    -- CỘT TRÁI: CHỌN GEAR + HELP + HOP + GẠT CẦN + THỜI GIAN TREO
    addSection(leftCol, "CHỌN MÀU GEAR (BẤM ĐỔI)")
    addGearPicker(leftCol, 1, "Gear 1")
    addGearPicker(leftCol, 2, "Gear 2")
    addGearPicker(leftCol, 3, "Gear 3")

    addSection(leftCol, "ACCOUNT HELP & HOP")
    addInput(leftCol, "Help 1", "Username Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Username Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)
    addToggle(leftCol, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addToggle(leftCol, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addInfo(leftCol, "Gạt cần (Lever)", "lever", "Đang kiểm tra...")
    addInfo(leftCol, "Thời gian treo", "uptime", "00:00:00")

    -- CỘT PHẢI: AUTO TRIAL/TRAIN/FRUIT + SHOW KHO DẠNG CHỮ
    addSection(rightCol, "V4 - TRIAL & FRUITS")
    addToggle(rightCol, "Auto Trail", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addToggle(rightCol, "Auto Train V4", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addToggle(rightCol, "Auto Reset Help", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addToggle(rightCol, "Auto Random Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v end)
    addToggle(rightCol, "Auto Store Fruit", function() return cfg.Misc.AutoStoreFruit end, function(v) cfg.Misc.AutoStoreFruit = v end)
    addInfo(rightCol, "Trial / Gear", "gear", "0/3")

    -- Khung Show Kho Đồ & Tộc V3/V4 dạng chữ
    local invHeader = Instance.new("Frame")
    invHeader.Size = UDim2.new(1, 0, 0, 22)
    invHeader.BackgroundTransparency = 1
    invHeader.Parent = rightCol

    local invTitle = Instance.new("TextLabel")
    invTitle.Size = UDim2.new(0.65, 0, 1, 0)
    invTitle.BackgroundTransparency = 1
    invTitle.TextColor3 = C_GOLD
    invTitle.Font = Enum.Font.GothamBlack
    invTitle.TextSize = 11
    invTitle.TextXAlignment = Enum.TextXAlignment.Left
    invTitle.Text = "KHO ĐỒ & TỘC V3 / V4"
    invTitle.Parent = invHeader

    local scanBtn = Instance.new("TextButton")
    scanBtn.Size = UDim2.new(0, 74, 0, 19)
    scanBtn.Position = UDim2.new(1, -74, 0.5, -9)
    scanBtn.BackgroundColor3 = C_GOLD
    scanBtn.TextColor3 = C_BG
    scanBtn.Font = Enum.Font.GothamBlack
    scanBtn.TextSize = 9
    scanBtn.Text = "QUÉT KHO"
    scanBtn.Parent = invHeader
    Instance.new("UICorner", scanBtn).CornerRadius = UDim.new(0, 4)

    local invBox = Instance.new("Frame")
    invBox.Size = UDim2.new(1, 0, 0, 130)
    invBox.BackgroundColor3 = C_ROW_INFO
    invBox.BorderSizePixel = 0
    invBox.Parent = rightCol
    Instance.new("UICorner", invBox).CornerRadius = UDim.new(0, 5)

    local invStroke = Instance.new("UIStroke")
    invStroke.Color = C_AMBER
    invStroke.Thickness = 1
    invStroke.Transparency = 0.4
    invStroke.Parent = invBox

    local invScroll = Instance.new("ScrollingFrame")
    invScroll.Size = UDim2.new(1, -10, 1, -8)
    invScroll.Position = UDim2.new(0, 5, 0, 4)
    invScroll.BackgroundTransparency = 1
    invScroll.ScrollBarThickness = 2
    invScroll.ScrollBarImageColor3 = C_GOLD
    invScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    invScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    invScroll.Parent = invBox

    local invText = Instance.new("TextLabel")
    invText.Size = UDim2.new(1, -4, 0, 0)
    invText.AutomaticSize = Enum.AutomaticSize.Y
    invText.BackgroundTransparency = 1
    invText.TextColor3 = C_WHITE
    invText.Font = Enum.Font.GothamMedium
    invText.TextSize = 10
    invText.TextXAlignment = Enum.TextXAlignment.Left
        invText.TextYAlignment = Enum.TextYAlignment.Top
    invText.TextWrapped = true
    invText.Text = "Đang tải dữ liệu kho & tộc..."
    invText.Parent = invScroll
    uiRefs.invText = invText

    local function refreshInv()
        invText.Text = "Đang quét kho..."
        task.spawn(function()
            invText.Text = ScanInventoryAndRaces()
        end)
    end
    scanBtn.MouseButton1Click:Connect(refreshInv)
    refreshInv()

    -- Footer gọn dưới cùng
    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -32, 0, 22)
    footer.Position = UDim2.new(0, 16, 1, -28)
    footer.BackgroundTransparency = 1
    footer.TextColor3 = C_MUTE
    footer.Font = Enum.Font.GothamBold
    footer.TextSize = 10
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Text = "Bấm nút [KAITUN V4 · MỞ/TẮT] góc màn hình để ẩn/hiện menu · Bấm trực tiếp Gear 1/2/3 để đổi Blue/Red"
    footer.Parent = bg
end

BuildMenu()

-- =========================================================
-- VÒNG LẶP AUTO RANDOM & STORE FRUIT
-- =========================================================
task.spawn(function()
    while task.wait(12) do
        if cfg.Misc.AutoRandomFruit then
            InvokeCommF("Cousin", "Buy")
        end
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
-- VÒNG LẶP CHÍNH: HOP, TRIAL, TRAIN & CẬP NHẬT HUD
-- =========================================================
task.spawn(function()
    local invTick = 0
    while task.wait(2) do
        local role = GetRole()
        local isFM, _, minsToNight = GetMoonStatus()
        local hasMirage = HasMirageIsland()
        local leverStatus = GetLeverStatus()
        local trialsDone, nextGear, gearSummary = GetV4Progress()
        local playerCount = #Players:GetPlayers()
        local maxP = cfg.HopSettings.MaxPlayers or 5
        local uptimeStr = FormatUptime(os.clock() - StartTime)

        if uiRefs.uptime then uiRefs.uptime.Text = uptimeStr end
        if uiRefs.lever then uiRefs.lever.Text = leverStatus end
        if uiRefs.gear then uiRefs.gear.Text = string.format("%d/3 (%s)", trialsDone, nextGear) end
        if uiRefs.badge then
            uiRefs.badge.Text = string.format(
                "ROLE: %s | TIME: %s\nMOON: %s | MIRAGE: %s | %s",
                role,
                uptimeStr,
                isFM and "FULL" or (minsToNight .. "m"),
                hasMirage and "YES" or "NO",
                gearSummary
            )
        end

        for _, fn in ipairs(toggleRefreshers) do
            pcall(fn)
        end

        -- Tự làm mới kho mỗi 30 giây
        invTick = invTick + 2
        if invTick >= 30 and uiRefs.invText then
            invTick = 0
            task.spawn(function()
                uiRefs.invText.Text = ScanInventoryAndRaces()
            end)
        end

        if role == "MainUpGear" then
            local needHopFull = cfg.HopSettings.AutoHopFullMoon and (
                (not isFM and minsToNight > (cfg.HopSettings.NearFullMoonMin or 5))
                or playerCount >= maxP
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
                local slot = (nextCode == "b") and "Red" or "Blue"
                InvokeCommF("UpgradeRace", "Buy", slot)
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
