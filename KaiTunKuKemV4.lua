-- ==========================================
-- KAITUN AUTO UP RACE V4 - FULL MENU EDITION
-- ==========================================
if not game:IsLoaded() then
    game.Loaded:Wait()
end
task.wait(3)

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local StartTime = os.clock()

getgenv().V4Config = getgenv().V4Config or {
    Accounts = {
        MainUpGear = "TenAccChinh_UpV4",
        Help1      = "TenAccPhu_1",
        Help2      = "TenAccPhu_2",
    },
    GearSequence = {"a", "a", "b"},
    HopSettings = {
        MaxPlayers        = 5,
        NearFullMoonMins  = 5,
        HopDelay          = 5,
        HopCooldown       = 12,
        AutoHopFullMoon   = true,
        AutoHopMirage     = true,
    },
    TrialSettings = {
        AutoDoneTrial     = true,
        AutoResetHelp     = true,
        AutoTrainV4       = true,
    },
    Misc = {
        AutoRandomFruit   = true,
        AutoStoreFruit    = true,
    },
}

local cfg = getgenv().V4Config
local lastHopTick = 0
local visitedJobs = { [game.JobId] = true }

local function FormatUptime(sec)
    sec = math.max(0, math.floor(sec))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function GetRole()
    local myName = LocalPlayer.Name
    if myName == cfg.Accounts.MainUpGear then return "MainUpGear" end
    if myName == cfg.Accounts.Help1 then return "Help1" end
    if myName == cfg.Accounts.Help2 then return "Help2" end
    return "Unknown"
end

local function HasMirageIsland()
    local folders = { workspace:FindFirstChild("_WorldOrigin"), workspace:FindFirstChild("Map"), workspace }
    for _, root in ipairs(folders) do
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

    -- Fallback kiểm tra thuộc tính/giá trị moon nếu game đổi texture
    local moonVal = Lighting:FindFirstChild("Moon") or ReplicatedStorage:FindFirstChild("Moon")
    if moonVal and (moonVal:IsA("StringValue") or moonVal:IsA("IntValue")) then
        local v = string.lower(tostring(moonVal.Value))
        if string.find(v, "full", 1, true) or v == "1" then
            isFullMoon = true
        end
    end

    local clockTime = Lighting.ClockTime -- 0..24
    local isNight = (clockTime >= 18 or clockTime < 5)
    local minsUntilNight = 999

    if isNight then
        minsUntilNight = 0
    elseif clockTime < 18 then
        -- Ước lượng phút thực tế tới 18:00 (tùy chu kỳ server)
        minsUntilNight = math.max(0, math.floor((18 - clockTime) * 1.0))
    end

    return isFullMoon, isNight, minsUntilNight
end

local function GetLeverStatus()
    local map = workspace:FindFirstChild("Map")
    local candidates = {}
    if map then
        for _, name in ipairs({ "TempleOfTime", "Lever", "PullLever", "ClockLever" }) do
            local found = map:FindFirstChild(name, true)
            if found then table.insert(candidates, found) end
        end
    end

    for _, inst in ipairs(candidates) do
        if inst:GetAttribute("Pulled") == true or inst:GetAttribute("Activated") == true then
            return "Đã gạt"
        end
        for _, d in ipairs(inst:GetDescendants()) do
            if d:IsA("BoolValue") and d.Value == true then
                return "Đã gạt"
            end
        end
    end

    local ok, res = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer("CheckTempleDoor")
    end)
    if ok and res == true then
        return "Đã gạt"
    end

    return "Chưa gạt"
end

local function GetV4Progress()
    local completedTrials = 0
    local seq = cfg.GearSequence or {"a", "a", "b"}

    local ok, raceData = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer("UpgradeRace", "Check")
    end)
    if ok and type(raceData) == "table" then
        completedTrials = tonumber(raceData.Tier or raceData.Completed or 0) or 0
    end

    local parts = {}
    for i = 1, #seq do
        local color = (seq[i] == "b") and "Red" or "Blue"
        local st = (i <= completedTrials) and "OK" or "WAIT"
        table.insert(parts, string.format("G%d:%s(%s)", i, color, st))
    end
    return completedTrials, table.concat(parts, " ")
end

local function FetchPublicServers(cursor)
    local placeId = game.PlaceId
    local url = string.format(
        "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
        placeId,
        cursor and cursor ~= "" and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
    )
    local ok, raw = pcall(function()
        return game:HttpGet(url)
    end)
    if not ok then return nil end
    local okJson, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    return okJson and decoded or nil
end

local function HopServer(reason)
    local now = os.clock()
    if now - lastHopTick < (cfg.HopSettings.HopCooldown or 12) then
        return
    end
    lastHopTick = now

    local maxP = cfg.HopSettings.MaxPlayers or 5
    local cursor = ""
    for _ = 1, 3 do
        local page = FetchPublicServers(cursor)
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

TeleportService.TeleportInitFailed:Connect(function(_, _, _)
    lastHopTick = 0
    task.wait(2)
    if cfg.HopSettings.AutoHopFullMoon or cfg.HopSettings.AutoHopMirage then
        HopServer("Retry")
    end
end)

-- ==========================================
-- MENU POSTER 2 CỘT (CHỈNH HELP, TOGGLE, HUD)
-- ==========================================
local uiRefs = {}

local function BuildMenu()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local old = pg:FindFirstChild("KaitunV4PosterUI")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4PosterUI"
    gui.ResetOnSpawn = false
    gui.Parent = pg

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 780, 0, 470)
    bg.Position = UDim2.new(0.5, -390, 0.5, -235)
    bg.BackgroundColor3 = Color3.fromRGB(11, 18, 42)
    bg.BorderSizePixel = 0
    bg.Active = true
    bg.Draggable = true
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 204, 0)
    stroke.Thickness = 1.6
    stroke.Transparency = 0.25
    stroke.Parent = bg

    local tag = Instance.new("TextLabel")
    tag.Size = UDim2.new(0, 105, 0, 22)
    tag.Position = UDim2.new(0, 22, 0, 14)
    tag.BackgroundColor3 = Color3.fromRGB(255, 196, 0)
    tag.TextColor3 = Color3.fromRGB(12, 18, 40)
    tag.Font = Enum.Font.GothamBlack
    tag.TextSize = 11
    tag.Text = "KAITUN V4"
    tag.Parent = bg
    Instance.new("UICorner", tag).CornerRadius = UDim.new(0, 4)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 450, 0, 38)
    title.Position = UDim2.new(0, 22, 0, 38)
    title.BackgroundTransparency = 1
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 28
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "AUTO UP V4 · CONTROL"
    title.Parent = bg

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.new(0, 480, 0, 20)
    sub.Position = UDim2.new(0, 22, 0, 76)
    sub.BackgroundTransparency = 1
    sub.TextColor3 = Color3.fromRGB(115, 215, 255)
    sub.Font = Enum.Font.GothamMedium
    sub.TextSize = 12
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Text = "Gear: a,a,b  |  Full Moon <5p  |  Mirage Hop  |  Lever HUD"
    sub.Parent = bg

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 228, 0, 82)
    badge.Position = UDim2.new(1, -250, 0, 18)
    badge.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
    badge.BorderSizePixel = 0
    badge.Parent = bg
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)

    local badgeText = Instance.new("TextLabel")
    badgeText.Size = UDim2.new(1, -10, 1, -10)
    badgeText.Position = UDim2.new(0, 5, 0, 5)
    badgeText.BackgroundTransparency = 1
    badgeText.TextColor3 = Color3.fromRGB(12, 18, 40)
    badgeText.Font = Enum.Font.GothamBold
    badgeText.TextSize = 11
    badgeText.TextWrapped = true
    badgeText.Text = "UPTIME: 00:00:00\nLEVER: ...\nMOON: ..."
    badgeText.Parent = badge
    uiRefs.badge = badgeText

    local function makeCol(x)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, 360, 0, 290)
        col.Position = UDim2.new(0, x, 0, 108)
        col.BackgroundTransparency = 1
        col.ScrollBarThickness = 3
        col.CanvasSize = UDim2.new(0, 0, 0, 0)
        col.AutomaticCanvasSize = Enum.AutomaticSize.Y
        col.Parent = bg

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.Parent = col
        return col
    end

    local leftCol = makeCol(22)
    local rightCol = makeCol(398)

    local function addSection(parent, txt)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 20)
        l.BackgroundTransparency = 1
        l.TextColor3 = Color3.fromRGB(255, 204, 0)
        l.Font = Enum.Font.GothamBold
        l.TextSize = 12
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = txt
        l.Parent = parent
    end

    local function addToggle(parent, label, desc, getter, setter, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 42)
        row.BackgroundColor3 = Color3.fromRGB(22, 35, 76)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 4, 1, -10)
        bar.Position = UDim2.new(0, 6, 0, 5)
        bar.BackgroundColor3 = Color3.fromRGB(0, 220, 255)
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.68, -16, 0, 18)
        t.Position = UDim2.new(0, 16, 0, 4)
        t.BackgroundTransparency = 1
        t.TextColor3 = Color3.fromRGB(255, 255, 255)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 12
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local d = Instance.new("TextLabel")
        d.Size = UDim2.new(0.7, -16, 0, 14)
        d.Position = UDim2.new(0, 16, 0, 23)
        d.BackgroundTransparency = 1
        d.TextColor3 = Color3.fromRGB(165, 188, 228)
        d.Font = Enum.Font.Gotham
        d.TextSize = 10
        d.TextXAlignment = Enum.TextXAlignment.Left
        d.Text = desc
        d.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 74, 0, 26)
        btn.Position = UDim2.new(1, -82, 0.5, -13)
        btn.BackgroundColor3 = Color3.fromRGB(14, 23, 52)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 11
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        local function refreshBtn()
            local on = getter()
            btn.Text = on and "ON" or "OFF"
            btn.TextColor3 = on and Color3.fromRGB(80, 255, 160) or Color3.fromRGB(255, 110, 110)
        end
        refreshBtn()

        btn.MouseButton1Click:Connect(function()
            setter(not getter())
            refreshBtn()
        end)
        if key then uiRefs[key] = btn end
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 42)
        row.BackgroundColor3 = Color3.fromRGB(22, 35, 76)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 4, 1, -10)
        bar.Position = UDim2.new(0, 6, 0, 5)
        bar.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
        bar.BorderSizePixel = 0
        bar.Parent = row

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.42, -16, 1, 0)
        t.Position = UDim2.new(0, 16, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = Color3.fromRGB(255, 255, 255)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(0.56, -12, 0, 28)
        box.Position = UDim2.new(0.44, 0, 0.5, -14)
        box.BackgroundColor3 = Color3.fromRGB(12, 20, 46)
        box.TextColor3 = Color3.fromRGB(255, 225, 110)
        box.PlaceholderText = placeholder
        box.Font = Enum.Font.GothamMedium
        box.TextSize = 11
        box.ClearTextOnFocus = false
        box.Text = tostring(getter() or "")
        box.Parent = row
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

        box.FocusLost:Connect(function()
            local val = string.match(box.Text, "^%s*(.-)%s*$")
            if val ~= "" then
                setter(val)
            else
                box.Text = tostring(getter() or "")
            end
        end)
    end

    local function addInfo(parent, label, key, initText)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 36)
        row.BackgroundColor3 = Color3.fromRGB(18, 29, 64)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.52, -12, 1, 0)
        t.Position = UDim2.new(0, 12, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = Color3.fromRGB(205, 220, 248)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local v = Instance.new("TextLabel")
        v.Size = UDim2.new(0.46, -12, 1, 0)
        v.Position = UDim2.new(0.53, 0, 0, 0)
        v.BackgroundTransparency = 1
        v.TextColor3 = Color3.fromRGB(255, 204, 0)
        v.Font = Enum.Font.GothamBold
        v.TextSize = 11
        v.TextXAlignment = Enum.TextXAlignment.Right
        v.Text = initText
        v.Parent = row
        uiRefs[key] = v
    end

    -- Cột trái: Chỉnh Help + Hop Full Moon & Mirage + Show Gạt cần & Thời gian treo
    addSection(leftCol, "CHỈNH ACCOUNT HELP")
    addInput(leftCol, "Help 1", "Username Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Username Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)

    addSection(leftCol, "HOP SERVER & TRẠNG THÁI")
    addToggle(leftCol, "Hop Full Moon (<5p)", "Tự hop khi không phải Full Moon", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addToggle(leftCol, "Hop Đảo Bí Ẩn", "Tự hop tìm Mirage / Mystic Island", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addInfo(leftCol, "Gạt cần (Lever)", "lever", "Đang kiểm tra...")
    addInfo(leftCol, "Thời gian treo", "uptime", "00:00:00")

    -- Cột phải: Auto Trail, Auto Train, Random/Store Fruit, Trial/Gear HUD
    addSection(rightCol, "TRIAL & TRAIN V4")
    addToggle(rightCol, "Auto Trail", "Tự vượt ải & reset Help khi xong", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addToggle(rightCol, "Auto Train V4", "Tự bật V4 / cày nộ acc UpV4", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addToggle(rightCol, "Auto Reset Help", "Reset Help1/2 khi xong Trial", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)

    addSection(rightCol, "FRUITS & TIẾN ĐỘ")
    addToggle(rightCol, "Auto Random Fruit", "Tự quay trái khi đủ điều kiện", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v end)
    addToggle(rightCol, "Auto Store Fruit", "Tự cất trái vào rương", function() return cfg.Misc.AutoStoreFruit end, function(v) cfg.Misc.AutoStoreFruit = v end)
    addInfo(rightCol, "Trial / Gear", "gear", "0/3")

    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -44, 0, 32)
    footer.Position = UDim2.new(0, 22, 1, -40)
    footer.BackgroundTransparency = 1
    footer.TextColor3 = Color3.fromRGB(255, 225, 130)
    footer.Font = Enum.Font.GothamBold
    footer.TextSize = 11
    footer.Text = "SỬA TÊN HELP RỒI BẤM ENTER/RA KHỎI Ô ĐỂ LƯU · KÉO THANH TRÊN ĐỂ DI CHUYỂN MENU"
    footer.Parent = bg
end

BuildMenu()

-- ==========================================
-- VÒNG LẶP AUTO RANDOM & AUTO STORE FRUIT
-- ==========================================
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

-- ==========================================
-- VÒNG LẶP CHÍNH: HOP, TRIAL, TRAIN & HUD
-- ==========================================
task.spawn(function()
    while task.wait(2) do
        local role = GetRole()
        local isFM, isNight, minsToNight = GetMoonStatus()
        local hasMirage = HasMirageIsland()
        local leverStatus = GetLeverStatus()
        local trialsDone, gearText = GetV4Progress()
        local playerCount = #Players:GetPlayers()
        local maxP = cfg.HopSettings.MaxPlayers or 5
        local uptimeStr = FormatUptime(os.clock() - StartTime)

        if uiRefs.uptime then uiRefs.uptime.Text = uptimeStr end
        if uiRefs.lever then uiRefs.lever.Text = leverStatus end
        if uiRefs.gear then uiRefs.gear.Text = string.format("%d/3 (%s)", trialsDone, gearText) end
        if uiRefs.badge then
            uiRefs.badge.Text = string.format(
                "TIME: %s\nLEVER: %s\nMOON: %s | MIRAGE: %s",
                uptimeStr,
                leverStatus,
                isFM and "FULL" or (minsToNight .. "m"),
                hasMirage and "YES" or "NO"
            )
        end

        -- Hop server Full Moon / Mirage (sửa lỗi không hop)
        if role == "MainUpGear" then
            local needHopFull = cfg.HopSettings.AutoHopFullMoon and (
                (not isFM and minsToNight > (cfg.HopSettings.NearFullMoonMins or 5))
                or playerCount >= maxP
            )
            local needHopMirage = cfg.HopSettings.AutoHopMirage and (not hasMirage)

            if needHopFull or (not cfg.HopSettings.AutoHopFullMoon and needHopMirage) then
                HopServer("AutoHop")
            end
        end

        -- Auto Trail & Auto Reset Help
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

        -- Auto Train V4
        if role == "MainUpGear" and not inTrial and cfg.TrialSettings.AutoTrainV4 then
            pcall(function()
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                task.wait(0.08)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
            end)
        end
    end
end)
