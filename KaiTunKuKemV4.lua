-- =========================================================
-- KAITUN AUTO UP V4 - FULL TOGGLE MENU (ALL-IN-ONE)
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

-- Cấu hình chung (giữ nếu đã có trong getgenv)
getgenv().V4Config = getgenv().V4Config or {
    Accounts = {
        MainUpGear = "MainUpGear",
        Help1      = "User Account 1",
        Help2      = "User Account 2",
    },
    GearSequence = {"a", "a", "b"}, -- a = Blue, b = Red
    HopSettings = {
        MaxPlayers      = 5,
        NearFullMoonMin = 5,
        HopDelay        = 5,
        HopCooldown     = 12,
        AutoHopFullMoon = false,
        AutoHopMirage   = false,
    },
    TrialSettings = {
        AutoDoneTrial = false,
        AutoResetHelp = false,
        AutoTrainV4   = false,
    },
    Misc = {
        AutoRandomFruit = false,
        AutoStoreFruit  = false,
    },
}

local cfg = getgenv().V4Config
local lastHopTick = 0
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}

-- Xóa HUD cũ nếu có file cũ chạy chồng
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({ "KaitunV4HUD", "KaitunV4PosterMenu", "KaitunV4PosterUI" }) do
            local old = pg:FindFirstChild(name)
            if old then old:Destroy() end
        end
    end
end)

-- =========================================================
-- TIỆN ÍCH & KIỂM TRA TRẠNG THÁI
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
    local ok, res = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer("CheckTempleDoor")
    end)
    if ok and res == true then return "Đã gạt" end
    return "Chưa gạt"
end

local function GetV4Progress()
    local done = 0
    local seq = cfg.GearSequence or {"a", "a", "b"}
    local ok, raceData = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer("UpgradeRace", "Check")
    end)
    if ok and type(raceData) == "table" then
        done = tonumber(raceData.Tier or raceData.Completed or 0) or 0
    end
    local parts = {}
    for i = 1, #seq do
        local c = (seq[i] == "b") and "Red" or "Blue"
        local st = (i <= done) and "OK" or "WAIT"
        table.insert(parts, string.format("G%d:%s(%s)", i, c, st))
    end
    local nextCode = seq[math.min(done + 1, #seq)] or "a"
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
    if now - lastHopTick < (cfg.HopSettings.HopCooldown or 12) then return end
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
-- MENU BẬT/TẮT POSTER 2 CỘT
-- =========================================================
local function BuildToggleMenu()
    local pg = LocalPlayer:WaitForChild("PlayerGui")

    local C_BG       = Color3.fromRGB(7, 13, 34)
    local C_ROW      = Color3.fromRGB(13, 27, 62)
    local C_ROW_INFO = Color3.fromRGB(10, 20, 48)
    local C_GOLD     = Color3.fromRGB(255, 200, 0)
    local C_AMBER    = Color3.fromRGB(235, 118, 22)
    local C_RED_TXT  = Color3.fromRGB(255, 68, 68)
    local C_WHITE    = Color3.fromRGB(246, 248, 255)
    local C_MUTE     = Color3.fromRGB(170, 192, 232)
    local C_OK       = Color3.fromRGB(95, 255, 175)
    local C_OFF      = Color3.fromRGB(255, 95, 95)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4ToggleMenu"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = pg

    -- Nút nổi bật/tắt menu luôn có sẵn
    local floatToggle = Instance.new("TextButton")
    floatToggle.Size = UDim2.new(0, 148, 0, 34)
    floatToggle.Position = UDim2.new(0, 14, 0, 14)
    floatToggle.BackgroundColor3 = C_GOLD
    floatToggle.TextColor3 = C_BG
    floatToggle.Font = Enum.Font.GothamBlack
    floatToggle.TextSize = 11
    floatToggle.Text = "MENU V4: MỞ"
    floatToggle.Parent = gui
    Instance.new("UICorner", floatToggle).CornerRadius = UDim.new(0, 6)

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 860, 0, 500)
    bg.Position = UDim2.new(0.5, -430, 0.5, -250)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 10)

    local bgScale = Instance.new("UIScale")
    bgScale.Parent = bg

    local function fitMenu()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        bgScale.Scale = math.clamp(math.min((vp.X - 24) / 860, (vp.Y - 24) / 500), 0.42, 1.15)
    end
    fitMenu()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fitMenu)

    -- Thanh kéo đầu menu
    local dragBar = Instance.new("Frame")
    dragBar.Size = UDim2.new(1, 0, 0, 104)
    dragBar.BackgroundTransparency = 1
    dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setMenuVisible(vis)
        bg.Visible = vis
        floatToggle.Text = vis and "MENU V4: MỞ" or "MENU V4: TẮT"
    end

    floatToggle.MouseButton1Click:Connect(function()
        setMenuVisible(not bg.Visible)
    end)

    -- Header
    local namePill = Instance.new("Frame")
    namePill.Size = UDim2.new(0, 132, 0, 22)
    namePill.Position = UDim2.new(0, 24, 0, 14)
    namePill.BackgroundColor3 = C_GOLD
    namePill.BorderSizePixel = 0
    namePill.Parent = bg
    Instance.new("UICorner", namePill).CornerRadius = UDim.new(0, 4)

    local namePillTxt = Instance.new("TextLabel")
    namePillTxt.Size = UDim2.new(1, -8, 1, 0)
    namePillTxt.Position = UDim2.new(0, 4, 0, 0)
    namePillTxt.BackgroundTransparency = 1
    namePillTxt.TextColor3 = C_BG
    namePillTxt.Font = Enum.Font.GothamBlack
    namePillTxt.TextSize = 11
    namePillTxt.Text = "Ng Tuấn Kiệt"
    namePillTxt.Parent = namePill

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 395, 0, 44)
    title.Position = UDim2.new(0, 24, 0, 37)
    title.BackgroundTransparency = 1
    title.TextColor3 = C_GOLD
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 34
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "AUTO UP V4"
    title.Parent = bg

    local subPill = Instance.new("Frame")
    subPill.Size = UDim2.new(0, 148, 0, 30)
    subPill.Position = UDim2.new(0, 424, 0, 45)
    subPill.BackgroundColor3 = C_ROW_INFO
    subPill.BorderSizePixel = 0
    subPill.Parent = bg
    Instance.new("UICorner", subPill).CornerRadius = UDim.new(0, 4)
    local subStroke = Instance.new("UIStroke")
    subStroke.Color = C_AMBER
    subStroke.Thickness = 1.2
    subStroke.Parent = subPill

    local subPillTxt = Instance.new("TextLabel")
    subPillTxt.Size = UDim2.new(1, -6, 1, 0)
    subPillTxt.Position = UDim2.new(0, 3, 0, 0)
    subPillTxt.BackgroundTransparency = 1
    subPillTxt.TextColor3 = C_GOLD
    subPillTxt.Font = Enum.Font.GothamBold
    subPillTxt.TextSize = 12
    subPillTxt.Text = "Gear a,a,b · Sync"
    subPillTxt.Parent = subPill

    local subLine = Instance.new("TextLabel")
    subLine.Size = UDim2.new(0, 560, 0, 20)
    subLine.Position = UDim2.new(0, 24, 0, 81)
    subLine.BackgroundTransparency = 1
    subLine.TextColor3 = C_MUTE
    subLine.Font = Enum.Font.GothamMedium
    subLine.TextSize = 12
    subLine.TextXAlignment = Enum.TextXAlignment.Left
    subLine.Text = "Toggle Control  ·  Full Moon <5p  ·  Mirage Hop  ·  Lever HUD"
    subLine.Parent = bg

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 232, 0, 74)
    badge.Position = UDim2.new(1, -276, 0, 22)
    badge.BackgroundColor3 = C_GOLD
    badge.BorderSizePixel = 0
    badge.Parent = bg
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)

    local badgeTitle = Instance.new("TextLabel")
    badgeTitle.Size = UDim2.new(1, -10, 0, 20)
    badgeTitle.Position = UDim2.new(0, 5, 0, 4)
    badgeTitle.BackgroundTransparency = 1
    badgeTitle.TextColor3 = C_BG
    badgeTitle.Font = Enum.Font.GothamBlack
    badgeTitle.TextSize = 13
    badgeTitle.Text = "Ng Tuan Kiet"
    badgeTitle.Parent = badge

    local badgeText = Instance.new("TextLabel")
    badgeText.Size = UDim2.new(1, -10, 1, -26)
    badgeText.Position = UDim2.new(0, 5, 0, 24)
    badgeText.BackgroundTransparency = 1
    badgeText.TextColor3 = C_BG
    badgeText.Font = Enum.Font.GothamBold
    badgeText.TextSize = 10
    badgeText.TextWrapped = true
    badgeText.Text = "TIME: 00:00:00 | LEVER: ...\nMOON: ... | MIRAGE: ..."
    badgeText.Parent = badge
    uiRefs.badge = badgeText

    local minBtn = Instance.new("TextButton")
    minBtn.Size = UDim2.new(0, 26, 0, 26)
    minBtn.Position = UDim2.new(1, -38, 0, 22)
    minBtn.BackgroundColor3 = C_ROW
    minBtn.TextColor3 = C_GOLD
    minBtn.Font = Enum.Font.GothamBlack
    minBtn.TextSize = 13
    minBtn.Text = "—"
    minBtn.Parent = bg
    Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 5)
    local minStroke = Instance.new("UIStroke")
    minStroke.Color = C_GOLD
    minStroke.Thickness = 1
    minStroke.Parent = minBtn

    minBtn.MouseButton1Click:Connect(function()
        setMenuVisible(false)
    end)

    local function makeCol(x)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, 396, 0, 304)
        col.Position = UDim2.new(0, x, 0, 110)
        col.BackgroundTransparency = 1
        col.ScrollBarThickness = 3
        col.ScrollBarImageColor3 = C_GOLD
        col.CanvasSize = UDim2.new(0, 0, 0, 0)
        col.AutomaticCanvasSize = Enum.AutomaticSize.Y
        col.Parent = bg

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 5)
        layout.Parent = col
        return col
    end

    local leftCol  = makeCol(24)
    local rightCol = makeCol(440)

    local function addSection(parent, txt)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 22)
        l.BackgroundTransparency = 1
        l.TextColor3 = C_GOLD
        l.Font = Enum.Font.GothamBlack
        l.TextSize = 13
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = txt
        l.Parent = parent
    end

    local function addToggle(parent, label, desc, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 38)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 4, 1, 0)
        bar.BackgroundColor3 = C_GOLD
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.72, -16, 0, 18)
        t.Position = UDim2.new(0, 14, 0, 3)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 12
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local d = Instance.new("TextLabel")
        d.Size = UDim2.new(0.72, -16, 0, 14)
        d.Position = UDim2.new(0, 14, 0, 21)
        d.BackgroundTransparency = 1
        d.TextColor3 = C_MUTE
        d.Font = Enum.Font.Gotham
        d.TextSize = 10
        d.TextXAlignment = Enum.TextXAlignment.Left
        d.Text = desc
        d.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 74, 0, 26)
        btn.Position = UDim2.new(1, -82, 0.5, -13)
        btn.BackgroundColor3 = C_ROW_INFO
        btn.Font = Enum.Font.GothamBlack
        btn.TextSize = 11
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local function refresh()
            local on = getter()
            btn.Text = on and "ON" or "OFF"
            btn.TextColor3 = on and C_OK or C_OFF
        end
        refresh()

        btn.MouseButton1Click:Connect(function()
            setter(not getter())
            refresh()
        end)
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 38)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 4, 1, 0)
        bar.BackgroundColor3 = C_GOLD
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.36, -14, 1, 0)
        t.Position = UDim2.new(0, 14, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 12
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(0.62, -10, 0, 26)
        box.Position = UDim2.new(0.38, 0, 0.5, -13)
        box.BackgroundColor3 = C_BG
        box.TextColor3 = C_GOLD
        box.PlaceholderText = placeholder
        box.Font = Enum.Font.GothamBold
        box.TextSize = 11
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
        row.Size = UDim2.new(1, 0, 0, 34)
        row.BackgroundColor3 = C_ROW_INFO
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 4, 1, 0)
        bar.BackgroundColor3 = C_AMBER
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.42, -14, 1, 0)
        t.Position = UDim2.new(0, 14, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local v = Instance.new("TextLabel")
        v.Size = UDim2.new(0.56, -12, 1, 0)
        v.Position = UDim2.new(0.43, 0, 0, 0)
        v.BackgroundTransparency = 1
        v.TextColor3 = C_GOLD
        v.Font = Enum.Font.GothamBlack
        v.TextSize = 11
        v.TextXAlignment = Enum.TextXAlignment.Right
        v.Text = initText
        v.Parent = row
        uiRefs[key] = v
    end

    addSection(leftCol, "ACCOUNT HELP & HOP")
    addInput(leftCol, "Help 1", "Username Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Username Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)
    addToggle(leftCol, "Hop Full Moon (<5p)", "Bật/tắt hop Full Moon", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addToggle(leftCol, "Hop Đảo Bí Ẩn", "Bật/tắt hop Mirage / Mystic", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addInfo(leftCol, "Gạt cần (Lever)", "lever", "Đang kiểm tra...")
    addInfo(leftCol, "Thời gian treo", "uptime", "00:00:00")

    addSection(rightCol, "V4 - GEAR & FRUITS")
    addToggle(rightCol, "Auto Trail", "Bật/tắt auto Trial", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addToggle(rightCol, "Auto Train V4", "Bật/tắt auto train V4", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addToggle(rightCol, "Auto Reset Help", "Bật/tắt reset Help", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addToggle(rightCol, "Auto Random Fruit", "Bật/tắt random trái", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v end)
    addToggle(rightCol, "Auto Store Fruit", "Bật/tắt cất trái", function() return cfg.Misc.AutoStoreFruit end, function(v) cfg.Misc.AutoStoreFruit = v end)
    addInfo(rightCol, "Trial / Gear", "gear", "0/3")

    local footerLeft = Instance.new("TextLabel")
    footerLeft.Size = UDim2.new(0, 560, 0, 44)
    footerLeft.Position = UDim2.new(0, 24, 1, -56)
    footerLeft.BackgroundTransparency = 1
    footerLeft.TextColor3 = C_RED_TXT
    footerLeft.Font = Enum.Font.GothamBlack
    footerLeft.TextSize = 11
    footerLeft.TextXAlignment = Enum.TextXAlignment.Left
    footerLeft.TextWrapped = true
    footerLeft.Text = "SỬA XONG TÊN HELP NHỚ BẤM ENTER/RA KHỎI Ô · KÉO THANH TRÊN ĐỂ DI CHUYỂN\nDÙNG NÚT MENU V4: MỞ/TẮT ĐỂ BẬT TẮT NHANH · ĐÚNG JOBID KHI HELP VÀO TRIAL"
    footerLeft.Parent = bg

    local footerPill = Instance.new("Frame")
    footerPill.Size = UDim2.new(0, 232, 0, 34)
    footerPill.Position = UDim2.new(1, -256, 1, -50)
    footerPill.BackgroundColor3 = C_GOLD
    footerPill.BorderSizePixel = 0
    footerPill.Parent = bg
    Instance.new("UICorner", footerPill).CornerRadius = UDim.new(0, 16)

    local footerPillTxt = Instance.new("TextLabel")
    footerPillTxt.Size = UDim2.new(1, -12, 1, 0)
    footerPillTxt.Position = UDim2.new(0, 6, 0, 0)
    footerPillTxt.BackgroundTransparency = 1
    footerPillTxt.TextColor3 = C_BG
    footerPillTxt.Font = Enum.Font.GothamBlack
    footerPillTxt.TextSize = 11
    footerPillTxt.Text = "Hoa Rơi Cửa Phật🍚👕🌾💵"
    footerPillTxt.Parent = footerPill
end

BuildToggleMenu()

-- =========================================================
-- VÒNG LẶP AUTO RANDOM & STORE FRUIT
-- =========================================================
task.spawn(function()
    while task.wait(12) do
        if cfg.Misc.AutoRandomFruit then
            pcall(function()
                ReplicatedStorage.Remotes.CommF_:InvokeServer("Cousin", "Buy")
            end)
        end
        if cfg.Misc.AutoStoreFruit then
            pcall(function()
                for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
                    if container then
                        for _, tool in ipairs(container:GetChildren()) do
                            if tool:IsA("Tool") and string.find(tool.Name, "Fruit", 1, true) then
                                local orig = tool:GetAttribute("OriginalName") or tool.Name
                                ReplicatedStorage.Remotes.CommF_:InvokeServer("StoreFruit", orig, tool)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- =========================================================
-- VÒNG LẶP CHÍNH: HOP, TRIAL, TRAIN & HUD
-- =========================================================
task.spawn(function()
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
                "TIME: %s | LEVER: %s\nMOON: %s | MIRAGE: %s | %s",
                uptimeStr,
                leverStatus,
                isFM and "FULL" or (minsToNight .. "m"),
                hasMirage and "YES" or "NO",
                gearSummary
            )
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
                local nextCode = seq[math.min(trialsDone + 1, #seq)] or "a"
                local slot = (nextCode == "b") and "Red" or "Blue"
                pcall(function()
                    ReplicatedStorage.Remotes.CommF_:InvokeServer("UpgradeRace", "Buy", slot)
                end)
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
