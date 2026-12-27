-- =========================================================
-- KAITUN AUTO UP V4 - COMPACT SWITCH MENU & FULL SCANNER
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

getgenv().V4Config = getgenv().V4Config or {
    Accounts = {
        MainUpGear = LocalPlayer.Name,
        Help1      = "Help1",
        Help2      = "Help2",
    },
    GearSequence = {"a", "a", "b"}, -- a = Blue, b = Red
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
-- QUÉT KHO ĐỒ & TỘC V3 / V4 (ĐA NGUỒN)
-- =========================================================
local KNOWN_MELEES = {
    "Combat", "Black Leg", "Electro", "Fishman Karate", "Dragon Claw",
    "Superhuman", "Death Step", "Sharkman Karate", "Electric Claw",
    "Dragon Talon", "Godhuman", "Sanguine Art"
}

local KNOWN_GUNS = {
    "Slingshot", "Musket", "Flintlock", "Refined Slingshot", "Refined Flintlock",
    "Kabucha", "Bizarre Rifle", "Bazooka", "Cannon", "Acidum Rifle",
    "Venom Bow", "Serpent Bow", "Soul Guitar"
}

local function AddUnique(list, seen, val)
    val = Trim(val)
    if val == "" or seen[val] then return end
    seen[val] = true
    table.insert(list, val)
end

local function ScanInventoryAndRaces()
    local swords, guns, fruits, melees = {}, {}, {}, {}
    local seenS, seenG, seenF, seenM = {}, {}, {}, {}

    local function classify(name, kind)
        local k = string.lower(tostring(kind or ""))
        local n = tostring(name or "")
        if n == "" then return end

        for _, m in ipairs(KNOWN_MELEES) do
            if string.lower(n) == string.lower(m) then
                AddUnique(melees, seenM, m)
                return
            end
        end

        if string.find(k, "sword", 1, true) then
            AddUnique(swords, seenS, n)
        elseif string.find(k, "gun", 1, true) or string.find(k, "rifle", 1, true) then
            AddUnique(guns, seenG, n)
        elseif string.find(k, "fruit", 1, true) then
            AddUnique(fruits, seenF, n)
        elseif string.find(k, "melee", 1, true) or string.find(k, "fight", 1, true) then
            AddUnique(melees, seenM, n)
        else
            for _, g in ipairs(KNOWN_GUNS) do
                if string.lower(n) == string.lower(g) then
                    AddUnique(guns, seenG, g)
                    return
                end
            end
            if string.find(string.lower(n), "fruit", 1, true) then
                AddUnique(fruits, seenF, n)
            end
        end
    end

    -- 1. Remote getInventory (hỗ trợ cả array lẫn dict)
    local inv = InvokeCommF("getInventory")
    if type(inv) == "table" then
        for k, item in pairs(inv) do
            if type(item) == "table" then
                local iName = item.Name or item.name or k
                local iType = item.Type or item.type or ""
                local cnt = tonumber(item.Count or item.count or 1) or 1
                if string.find(string.lower(tostring(iType)), "fruit", 1, true) and cnt > 1 then
                    classify(tostring(iName) .. " x" .. cnt, iType)
                else
                    classify(iName, iType)
                end
            elseif type(k) == "string" and item == true then
                classify(k, "")
            end
        end
    end

    -- 2. Quét Backpack & Character
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    local tType = tostring(tool:GetAttribute("ItemType") or tool.ToolTip or "")
                    classify(tool.Name, tType)
                end
            end
        end
    end

    -- 3. Quét kho trái trong Data / Remotes nếu có
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    local fruitBag = InvokeCommF("getFruitInventory") or InvokeCommF("GetFruits")
    if type(fruitBag) == "table" then
        for _, f in pairs(fruitBag) do
            if type(f) == "table" then
                local fName = f.Name or f.name
                local cnt = tonumber(f.Count or f.count or 1) or 1
                if fName then
                    AddUnique(fruits, seenF, cnt > 1 and (tostring(fName) .. " x" .. cnt) or tostring(fName))
                end
            elseif type(f) == "string" then
                AddUnique(fruits, seenF, f)
            end
        end
    end

    -- 4. Tộc hiện tại & V3 / V4
    local curRace = "Unknown"
    if dataFolder and dataFolder:FindFirstChild("Race") then
        curRace = tostring(dataFolder.Race.Value)
    end

    local v3List, v4List = {}, {}
    local seenV3, seenV4 = {}, {}
    local raceVer = InvokeCommF("Alchemist", "1")
    local v4Check = InvokeCommF("UpgradeRace", "Check")
    local curTier = (type(v4Check) == "table") and (tonumber(v4Check.Tier or v4Check.Completed or 0) or 0) or 0

    local raceHistory = InvokeCommF("RaceHistory") or InvokeCommF("GetRaceInfo")
    if type(raceHistory) == "table" then
        for rName, info in pairs(raceHistory) do
            local label = tostring(rName)
            if type(info) == "table" then
                local v = tonumber(info.Version or info.V or info.Tier or 0) or 0
                if v >= 3 then AddUnique(v3List, seenV3, label) end
                if v >= 4 or (tonumber(info.Gear or 0) or 0) > 0 then
                    AddUnique(v4List, seenV4, label .. (info.Gear and ("(G" .. tostring(info.Gear) .. ")") or ""))
                end
            elseif type(info) == "number" then
                if info >= 3 then AddUnique(v3List, seenV3, label) end
                if info >= 4 then AddUnique(v4List, seenV4, label) end
            end
        end
    end

    if curRace ~= "Unknown" then
        local hasAwk = LocalPlayer.Backpack:FindFirstChild("Awakening")
            or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Awakening"))
        if raceVer == -2 or curTier > 0 or hasAwk then
            AddUnique(v3List, seenV3, curRace)
        end
        if curTier > 0 or hasAwk then
            AddUnique(v4List, seenV4, curRace .. "(G" .. curTier .. ")")
        end
    end

    table.sort(swords)
    table.sort(guns)
    table.sort(fruits)

    return table.concat({
        string.format("• Tộc: %s (V4 Tier %d/3)", curRace, curTier),
        string.format("• V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Chưa có"),
        string.format("• V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Chưa có"),
        string.format("• Võ (%d): %s", #melees, #melees > 0 and table.concat(melees, ", ") or "Trống"),
        string.format("• Kiếm (%d): %s", #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
        string.format("• Súng (%d): %s", #guns, #guns > 0 and table.concat(guns, ", ") or "Trống"),
        string.format("• Trái (%d): %s", #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- TRẠNG THÁI TRĂNG, MIRAGE, GẠT CẦN & V4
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
-- KÉO THẢ MƯỢT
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
-- MENU NHỎ GỌN + SWITCH TOGGLE + SHOW UPGEAR NAME + KHO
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

    -- Nút bật/tắt menu dạng switch pill gọn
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

    -- Khung menu nhỏ gọn (540 x 320)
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
        local sx = (vp.X - 18) / 540
        local sy = (vp.Y - 18) / 320
        bgScale.Scale = math.clamp(math.min(sx, sy), 0.45, 1.0)
    end
    fitMenu()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fitMenu)

    local dragBar = Instance.new("Frame")
    dragBar.Size = UDim2.new(1, 0, 0, 58)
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
    dock.MouseButton1Click:Connect(function()
        setMenuVisible(not bg.Visible)
    end)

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
    upGearTag.Size = UDim2.new(0, 260, 0, 16)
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
    badgeText.Text = "00:00:00 | Lever: ...\nMoon: ... | Mirage: ..."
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

    -- Switch toggle đẹp (viên trượt trái/phải)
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
            TweenService:Create(track, TweenInfo.new(dur), {
                BackgroundColor3 = on and C_SW_ON or C_SW_OFF,
            }):Play()
            TweenService:Create(knob, TweenInfo.new(dur), {
                Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6),
            }):Play()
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

    local function addInfo(parent, label, key, initText)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 22)
        row.BackgroundColor3 = C_ROW_INFO
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.45, -6, 1, 0)
        t.Position = UDim2.new(0, 8, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_MUTE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 9
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local v = Instance.new("TextLabel")
        v.Size = UDim2.new(0.53, -6, 1, 0)
        v.Position = UDim2.new(0.46, 0, 0, 0)
        v.BackgroundTransparency = 1
        v.TextColor3 = C_GOLD
        v.Font = Enum.Font.GothamBlack
        v.TextSize = 9
        v.TextXAlignment = Enum.TextXAlignment.Right
        v.Text = initText
        v.Parent = row
        uiRefs[key] = v
    end

    addSection(leftCol, "GEAR & HELP")
        addGearPicker(leftCol, 1, "Gear 1")
    addGearPicker(leftCol, 2, "Gear 2")
    addGearPicker(leftCol, 3, "Gear 3")
    addInput(leftCol, "UpGear", "MainUpGear", function() return cfg.Accounts.MainUpGear end, function(v) cfg.Accounts.MainUpGear = v end)
    addInput(leftCol, "Help 1", "Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)
    addInfo(leftCol, "Gạt cần", "lever", "Đang kiểm tra...")
    addInfo(leftCol, "Thời gian treo", "uptime", "00:00:00")

    addSection(rightCol, "BẬT / TẮT CHỨC NĂNG")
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
    invLbl.Text = "KHO ĐỒ & TỘC"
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
    invBox.Size = UDim2.new(1, 0, 0, 96)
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
        task.spawn(function()
            invText.Text = ScanInventoryAndRaces()
        end)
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
    footer.Text = "Kéo thanh trên để di chuyển · Bấm switch để bật/tắt · Đổi tên UpGear/Help xong bấm Enter"
    footer.Parent = bg
end

BuildMenu()

-- =========================================================
-- AUTO RANDOM & STORE FRUIT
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
-- VÒNG LẶP CHÍNH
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

        if uiRefs.upGearTag then
            uiRefs.upGearTag.Text = string.format("UpGear: %s (%s)", tostring(cfg.Accounts.MainUpGear), role)
        end
        if uiRefs.uptime then uiRefs.uptime.Text = uptimeStr end
        if uiRefs.lever then uiRefs.lever.Text = leverStatus end
        if uiRefs.badge then
            uiRefs.badge.Text = string.format(
                "%s | Lever: %s\nMoon: %s | Mirage: %s | %s",
                uptimeStr,
                leverStatus,
                isFM and "FULL" or (minsToNight .. "m"),
                hasMirage and "YES" or "NO",
                nextGear
            )
        end

        for _, fn in ipairs(toggleRefreshers) do
            pcall(fn)
        end

        invTick = invTick + 2
        if invTick >= 25 and uiRefs.invText then
            invTick = 0
            task.spawn(function()
                uiRefs.invText.Text = ScanInventoryAndRaces()
            end)
        end

        if role == "MainUpGear" then
            local needHopFull = cfg.HopSettings.AutoHopFullMoon and (
                (not isFM and minsToNight > (cfg.HopSettings.NearFullMoonMins or 5))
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
