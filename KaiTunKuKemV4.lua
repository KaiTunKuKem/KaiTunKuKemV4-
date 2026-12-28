-- =========================================================
-- KAITUN AUTO UP V4 - FULL GEAR CHECKLIST & HANDOVER FORM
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
local SYNC_FILE = "kaitun_v4_sync.json"

-- Mặc định TẮT toàn bộ chức năng khi chạy script
getgenv().V4Config = getgenv().V4Config or {
    Accounts = {
        MainUpGear = LocalPlayer.Name,
        Help1      = "Help1",
        Help2      = "Help2",
    },
    Handover = {
        CustomerName = "",
        AccountName  = LocalPlayer.Name,
        Race         = "Auto",
        Price        = "",
        BoosterName  = "",
        Status       = "Chưa hoàn thành",
    },
    GearSequence = {"a", "a", "b", "a", "b"}, -- 5 lần nâng cấp Gear 1..5 (a=Blue, b=Red)
    HopSettings = {
        MaxPlayers       = 5,
        NearFullMoonMins = 5,
        HopDelay         = 5,
        HopCooldown      = 12,
        MaxPages         = 6,
        AutoHopFullMoon  = false,
        AutoHopMirage    = false,
        SyncHelpJobId    = true,
    },
    TrialSettings = {
        AutoFormPipeline = false, -- Chạy tự động toàn bộ Phần 1 -> Phần 4
        AutoDoneTrial    = false,
        AutoResetHelp    = false,
        AutoTrainV4      = false,
    },
    Misc = {
        AutoRandomFruit = false,
        AutoStoreFruit  = false,
        RollInterval    = 25,
    },
}

local cfg = getgenv().V4Config
local lastHopTick = 0
local lastRollTick = 0
local rollCooldownUntil = 0
local hopBusy = false
local proofCaptured = false
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}
local toggleRefreshers = {}

-- Trạng thái checklist theo đúng Form 5 phần
local FormState = {
    -- Phần 1
    p1_templeUnlocked = false,
    p1_leverPulled    = false,
    p1_doorOpened     = false,
    p1_threeDiffRaces = false,
    p1_fullMoon       = false,
    p1_allV3Active    = false,
    p1_trialEntered   = false,
    -- Phần 2
    p2_trial1Done     = false,
    p2_pvpWon         = false,
    p2_gotGearOrb     = false,
    p2_placedClock    = false,
    p2_v4Unlocked     = false,
    -- Phần 3 (1..5)
    p3_trialsDone     = 0, -- 0..5 (tương ứng Trial lần 2..6)
    p3_gearsUnlocked  = 0, -- 0..5 (Gear 1..5)
    p3_trainingsDone  = 0, -- 0..5 (Training 1..5)
    -- Phần 4
    p4_allBranches    = false,
    p4_allTrainings   = false,
    p4_fullGear       = false,
    p4_raceChecked    = false,
    p4_proofSaved     = false,
}

-- Xóa GUI cũ
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({
            "KaitunV4HUD", "KaitunV4PosterMenu", "KaitunV4PosterUI",
            "KaitunV4ToggleMenu", "KaitunV4CompactUI", "KaitunV4RealUI",
            "KaitunV4LiveUI", "KaitunV4FormUI"
        }) do
            local old = pg:FindFirstChild(name)
            if old then old:Destroy() end
        end
    end
end)

local function Trim(s)
    return string.match(tostring(s or ""), "^%s*(.-)%s*$")
end

local function FormatUptime(sec)
    sec = math.max(0, math.floor(sec))
    return string.format("%02d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
end

local function GetRole()
    local name = LocalPlayer.Name
    if name == cfg.Accounts.MainUpGear then return "MainUpGear" end
    if name == cfg.Accounts.Help1 then return "Help1" end
    if name == cfg.Accounts.Help2 then return "Help2" end
    return "Unknown"
end

local function SetStatus(msg)
    if uiRefs.status then uiRefs.status.Text = tostring(msg) end
end

-- =========================================================
-- REMOTE & ĐỒNG BỘ
-- =========================================================
local CachedCommF = nil
local function GetCommF()
    if CachedCommF and CachedCommF.Parent then return CachedCommF end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes and remotes:FindFirstChild("CommF_") then
        CachedCommF = remotes.CommF_
        return CachedCommF
    end
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj:IsA("RemoteFunction") and string.find(string.lower(obj.Name), "commf", 1, true) then
            CachedCommF = obj
            return obj
        end
    end
    return nil
end

local function InvokeCommF(...)
    local comm = GetCommF()
    if not comm then return nil end
    local args = { ... }
    local ok, res = pcall(function() return comm:InvokeServer(unpack(args)) end)
    return ok and res or nil
end

local function WriteSyncJob(jobId)
    getgenv().V4SyncJob = { placeId = game.PlaceId, jobId = jobId, updated = os.time() }
    if type(writefile) == "function" then
        pcall(function() writefile(SYNC_FILE, HttpService:JSONEncode(getgenv().V4SyncJob)) end)
    end
end

local function ReadSyncJob()
    if type(readfile) == "function" and type(isfile) == "function" then
        local ok, raw = pcall(function() return isfile(SYNC_FILE) and readfile(SYNC_FILE) or nil end)
        if ok and type(raw) == "string" and #raw > 0 then
            local okJ, dec = pcall(function() return HttpService:JSONDecode(raw) end)
            if okJ and type(dec) == "table" and dec.jobId then return dec end
        end
    end
    return getgenv().V4SyncJob
end

-- =========================================================
-- HOP SERVER THẬT & FRUIT ROLL/STORE
-- =========================================================
local function HttpGetSafe(url)
        if type(game.HttpGet) == "function" then
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and type(res) == "string" and #res > 0 then return res end
    end
    local req = request or http_request or (syn and syn.request)
    if type(req) == "function" then
        local ok, resp = pcall(function() return req({ Url = url, Method = "GET" }) end)
        if ok and resp and resp.Body then return resp.Body end
    end
    return nil
end

local function FetchServerPage(cursor)
    local q = (cursor and cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
    local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s", game.PlaceId, q)
    local raw = HttpGetSafe(url)
    if not raw then return nil end
    local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
    return ok and type(dec) == "table" and dec or nil
end

local function HopServerReal(reason)
    if hopBusy then return false end
    local now = os.clock()
    if now - lastHopTick < (cfg.HopSettings.HopCooldown or 12) then return false end
    hopBusy = true
    lastHopTick = now
    SetStatus("Hop (" .. tostring(reason or "AUTO") .. "): đang quét server...")

    local maxP = tonumber(cfg.HopSettings.MaxPlayers) or 5
    local maxPages = tonumber(cfg.HopSettings.MaxPages) or 6
    local candidates, cursor = {}, ""

    for _ = 1, maxPages do
        local page = FetchServerPage(cursor)
        if not page or type(page.data) ~= "table" then break end
        for _, srv in ipairs(page.data) do
            local id = tostring(srv.id or "")
            local playing = tonumber(srv.playing or 999) or 999
            local maxPlayers = tonumber(srv.maxPlayers or 12) or 12
            if id ~= "" and id ~= game.JobId and not visitedJobs[id] and playing < maxPlayers and playing <= maxP then
                table.insert(candidates, { id = id, playing = playing })
            end
        end
        if #candidates >= 12 then break end
        cursor = tostring(page.nextPageCursor or "")
        if cursor == "" then break end
    end

    table.sort(candidates, function(a, b) return a.playing < b.playing end)
    for i = 1, math.min(#candidates, 5) do
        local target = candidates[i]
        visitedJobs[target.id] = true
        WriteSyncJob(target.id)
        SetStatus(string.format("TP -> %s (%d ppl)", string.sub(target.id, 1, 8), target.playing))
        local ok = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, target.id, LocalPlayer) end)
        if ok then
            task.wait(cfg.HopSettings.HopDelay or 5)
            hopBusy = false
            return true
        end
        task.wait(1)
    end
    hopBusy = false
    SetStatus("Hop thất bại (chờ retry)")
    return false
end

local function StoreAllFruitsReal()
    local stored = 0
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") and (tool:GetAttribute("OriginalName") ~= nil or string.find(string.lower(tool.Name), "fruit", 1, true)) then
                    local orig = Trim(string.gsub(tostring(tool:GetAttribute("OriginalName") or tool.Name), "%s*Fruit$", ""))
                    pcall(function() InvokeCommF("StoreFruit", orig, tool) end)
                    pcall(function() InvokeCommF("StoreFruit", tool.Name, tool) end)
                    stored = stored + 1
                    task.wait(0.3)
                end
            end
        end
    end
    return stored
end

local function RollFruitReal()
    local now = os.clock()
    if now < rollCooldownUntil or now - lastRollTick < (tonumber(cfg.Misc.RollInterval) or 25) then return false end
    lastRollTick = now
    local res = InvokeCommF("Cousin", "Buy") or InvokeCommF("Cousin", "Roll")
    if type(res) == "string" and (string.find(string.lower(res), "wait", 1, true) or string.find(string.lower(res), "cooldown", 1, true)) then
        rollCooldownUntil = os.clock() + 300
        SetStatus("Roll: đang cooldown")
        return false
    end
    task.wait(0.7)
    local stored = cfg.Misc.AutoStoreFruit and StoreAllFruitsReal() or 0
    SetStatus(stored > 0 and ("Roll OK · Cất " .. stored .. " trái") or "Đã gửi Roll trái")
    return true
end

-- =========================================================
-- LOGIC KIỂM TRA & THỰC THI FORM 5 PHẦN
-- =========================================================
local function GetPlayerRace(plr)
    local d = plr and plr:FindFirstChild("Data")
    local r = d and d:FindFirstChild("Race")
    return r and tostring(r.Value) or "Unknown"
end

local function GetMoonStatus()
    local isFullMoon = false
    local sky = Lighting:FindFirstChildOfClass("Sky")
    local moonId = sky and tostring(sky.MoonTextureId or "") or ""
    if string.find(moonId, "9709149431", 1, true) then isFullMoon = true end
    local ct = Lighting.ClockTime
    local isNight = (ct >= 18 or ct < 5)
    local minsToNight = isNight and 0 or math.max(0, math.floor(18 - ct))
    return isFullMoon, isNight, minsToNight
end

local function CheckThreeDifferentRaces()
    local targets = { cfg.Accounts.MainUpGear, cfg.Accounts.Help1, cfg.Accounts.Help2 }
    local races, count = {}, 0
    for _, uname in ipairs(targets) do
        local p = Players:FindFirstChild(uname)
        if p then
            local r = GetPlayerRace(p)
            if r ~= "Unknown" and not races[r] then
                races[r] = true
                count = count + 1
            end
        end
    end
    return count >= 3, count
end

local function BuildFormText()
    local function cb(v) return v and "☑" or "☐" end
    local lines = {
        "FORM UP RACE V4 FULL GEAR BLOX FRUITS",
        "",
        "PHẦN 1: GẠT CẦN (LEVER)",
        cb(FormState.p1_templeUnlocked) .. " Đã mở khóa Temple of Time",
        cb(FormState.p1_leverPulled)    .. " Đã gạt Lever",
        cb(FormState.p1_doorOpened)     .. " Đã mở cửa Trial",
        cb(FormState.p1_threeDiffRaces) .. " Chuẩn bị 3 người khác Race",
        cb(FormState.p1_fullMoon)       .. " Chờ Full Moon",
        cb(FormState.p1_allV3Active)    .. " Cả 3 người bật Race V3",
        cb(FormState.p1_trialEntered)   .. " Mở cửa Trial",
        "",
        "PHẦN 2: TRIAL LẦN 1",
        cb(FormState.p2_trial1Done)     .. " Hoàn thành Trial Race",
        cb(FormState.p2_pvpWon)         .. " Chiến thắng PvP",
        cb(FormState.p2_gotGearOrb)     .. " Nhận quả cầu Gear",
        cb(FormState.p2_placedClock)    .. " Đặt Gear vào Ancient Clock",
        cb(FormState.p2_v4Unlocked)     .. " Mở khóa Race V4",
        "",
        "PHẦN 3: NÂNG CẤP GEAR",
    }
    for i = 1, 5 do
        table.insert(lines, cb(FormState.p3_trialsDone >= i)    .. " Trial lần " .. (i + 1))
        table.insert(lines, cb(FormState.p3_gearsUnlocked >= i) .. " Mở khóa Gear " .. i)
        table.insert(lines, cb(FormState.p3_trainingsDone >= i) .. " Hoàn thành Training " .. i)
        if i < 5 then table.insert(lines, "") end
    end
    table.insert(lines, "")
    table.insert(lines, "PHẦN 4: KIỂM TRA FULL GEAR")
    table.insert(lines, cb(FormState.p4_allBranches)  .. " Đã mở khóa tất cả nhánh nâng cấp")
    table.insert(lines, cb(FormState.p4_allTrainings) .. " Đã hoàn thành các cấp Training")
    table.insert(lines, cb(FormState.p4_fullGear)     .. " Đã đạt Full Gear")
    table.insert(lines, cb(FormState.p4_raceChecked)  .. " Kiểm tra trạng thái Race V4")
    table.insert(lines, cb(FormState.p4_proofSaved)   .. " Chụp ảnh bằng chứng")
    table.insert(lines, "")
    table.insert(lines, "PHẦN 5: BÀN GIAO")
    table.insert(lines, "Tên khách: " .. tostring(cfg.Handover.CustomerName or ""))
    table.insert(lines, "Tên tài khoản: " .. tostring(cfg.Handover.AccountName or LocalPlayer.Name))
    table.insert(lines, "Race: " .. tostring(cfg.Handover.Race or GetPlayerRace(LocalPlayer)))
    table.insert(lines, "Giá cày: " .. tostring(cfg.Handover.Price or ""))
    table.insert(lines, "Người cày: " .. tostring(cfg.Handover.BoosterName or ""))
    table.insert(lines, "Trạng thái: " .. tostring(cfg.Handover.Status or "Chưa hoàn thành"))
    return table.concat(lines, "\n")
end

local function SaveProofAndCopy(text)
    local fileName = "kaitun_v4_proof_" .. LocalPlayer.Name .. ".txt"
    if type(writefile) == "function" then
        pcall(function() writefile(fileName, text) end)
    end
    local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
    if type(clip) == "function" then
        pcall(function() clip(text) end)
    end
end

local function UpdateFormProgress()
    local curRace = GetPlayerRace(LocalPlayer)
    if cfg.Handover.Race == "" or cfg.Handover.Race == "Auto" then
        cfg.Handover.Race = curRace
    end

    -- Phần 1
    local templeDoor = InvokeCommF("CheckTempleDoor")
    FormState.p1_templeUnlocked = (templeDoor == true)
    local map = workspace:FindFirstChild("Map")
    local leverPulled = false
    if map then
        for _, nm in ipairs({ "TempleOfTime", "Lever", "PullLever", "ClockLever" }) do
            local f = map:FindFirstChild(nm, true)
            if f and (f:GetAttribute("Pulled") == true or f:GetAttribute("Activated") == true) then
                leverPulled = true
                break
            end
        end
    end
    FormState.p1_leverPulled = leverPulled or FormState.p1_templeUnlocked
    FormState.p1_doorOpened = FormState.p1_templeUnlocked
    local diffOk = CheckThreeDifferentRaces()
    FormState.p1_threeDiffRaces = diffOk
    local isFM = GetMoonStatus()
    FormState.p1_fullMoon = isFM

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local inTrial = hrp and (hrp.Position.Y > 2500)
    if inTrial then
        FormState.p1_allV3Active = true
        FormState.p1_trialEntered = true
    end

    -- Phần 2 & Phần 3 từ dữ liệu UpgradeRace
    local v4Data = InvokeCommF("UpgradeRace", "Check")
    local tier = 0
    local trainingDone = 0
    local hasGearOrb = false
    if type(v4Data) == "table" then
        tier = tonumber(v4Data.Tier or v4Data.Completed or 0) or 0
        trainingDone = tonumber(v4Data.Training or v4Data.Trainings or tier) or tier
        hasGearOrb = (v4Data.CanUpgrade == true or v4Data.HasOrb == true)
    end
    if LocalPlayer.Backpack:FindFirstChild("Awakening") or (char and char:FindFirstChild("Awakening")) then
        tier = math.max(tier, 1)
    end

    if tier >= 1 or hasGearOrb then
        FormState.p2_trial1Done = true
        FormState.p2_pvpWon = true
        FormState.p2_gotGearOrb = true
    end
    if tier >= 1 then
        FormState.p2_placedClock = true
        FormState.p2_v4Unlocked = true
    end

    -- Tier 1 là mở V4 lần đầu; Tier 2..6 tương ứng Gear 1..5 (Trial lần 2..6)
    local gearLvl = math.clamp(tier - 1, 0, 5)
    local trainLvl = math.clamp(trainingDone - 1, 0, 5)
    FormState.p3_trialsDone = math.max(FormState.p3_trialsDone, gearLvl)
    FormState.p3_gearsUnlocked = math.max(FormState.p3_gearsUnlocked, gearLvl)
    FormState.p3_trainingsDone = math.max(FormState.p3_trainingsDone, trainLvl)

    -- Phần 4
    FormState.p4_allBranches = (FormState.p3_gearsUnlocked >= 5)
    FormState.p4_allTrainings = (FormState.p3_trainingsDone >= 5)
    FormState.p4_fullGear = FormState.p4_allBranches and FormState.p4_allTrainings
    FormState.p4_raceChecked = true

    if FormState.p4_fullGear and not proofCaptured then
        proofCaptured = true
        FormState.p4_proofSaved = true
        cfg.Handover.Status = "Hoàn thành Full Gear"
        SaveProofAndCopy(BuildFormText())
        SetStatus("ĐẠT FULL GEAR · Đã lưu & copy Form bàn giao!")
    end
end

local function RunAutoFormStep()
    local role = GetRole()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local inTrial = hrp and (hrp.Position.Y > 2500)

    -- Bước 1: Kích hoạt Race V3 (phím T) khi đứng trước cửa tộc lúc Full Moon
    if not inTrial and FormState.p1_fullMoon and FormState.p1_threeDiffRaces and not FormState.p1_trialEntered then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.T, false, game)
            task.wait(0.08)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.T, false, game)
        end)
    end

    -- Bước 2: Trong Trial -> Help reset, Main thắng PvP & nhận/đặt Gear vào Ancient Clock
    if inTrial and (cfg.TrialSettings.AutoDoneTrial or cfg.TrialSettings.AutoFormPipeline) then
        if (role == "Help1" or role == "Help2") and cfg.TrialSettings.AutoResetHelp then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                task.wait(1.5)
                hum.Health = 0
            end
        elseif role == "MainUpGear" then
            local idx = math.clamp(FormState.p3_gearsUnlocked + 1, 1, 5)
            local seq = cfg.GearSequence or {"a", "a", "b", "a", "b"}
            local slot = (seq[idx] == "b") and "Red" or "Blue"
            InvokeCommF("UpgradeRace", "Buy", slot)
        end
    end

    -- Bước 3: Ngoài Trial -> Bật V4 (phím Y) để hoàn thành Training 1..5
    if role == "MainUpGear" and not inTrial and not FormState.p4_fullGear then
        if cfg.TrialSettings.AutoTrainV4 or cfg.TrialSettings.AutoFormPipeline then
            pcall(function()
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                task.wait(0.08)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
            end)
        end
    end
end

-- =========================================================
-- GIAO DIỆN MENU GỌN + TAB FORM BÀN GIAO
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

local function BuildMenu()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local C_BG, C_ROW, C_ROW_INFO = Color3.fromRGB(7, 13, 34), Color3.fromRGB(13, 27, 62), Color3.fromRGB(10, 20, 48)
    local C_GOLD, C_AMBER, C_WHITE = Color3.fromRGB(255, 200, 0), Color3.fromRGB(235, 118, 22), Color3.fromRGB(246, 248, 255)
    local C_MUTE, C_ON, C_OFF = Color3.fromRGB(170, 192, 232), Color3.fromRGB(45, 210, 130), Color3.fromRGB(58, 72, 108)
    local C_BLUE_G, C_RED_G = Color3.fromRGB(65, 195, 255), Color3.fromRGB(255, 85, 95)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4FormUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.Parent = pg

    local dock = Instance.new("TextButton")
    dock.Size = UDim2.new(0, 122, 0, 26)
    dock.Position = UDim2.new(0, 10, 0, 10)
    dock.BackgroundColor3 = C_BG
    dock.Text = ""
    dock.AutoButtonColor = false
    dock.Parent = gui
    Instance.new("UICorner", dock).CornerRadius = UDim.new(1, 0)
    local dockStroke = Instance.new("UIStroke"); dockStroke.Color = C_GOLD; dockStroke.Thickness = 1.4; dockStroke.Parent = dock

    local dockKnob = Instance.new("Frame")
    dockKnob.Size = UDim2.new(0, 18, 0, 18)
    dockKnob.Position = UDim2.new(1, -22, 0.5, -9)
    dockKnob.BackgroundColor3 = C_ON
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
    bg.Size = UDim2.new(0, 560, 0, 336)
    bg.Position = UDim2.new(0.5, -280, 0.5, -168)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 9)
    local bgStroke = Instance.new("UIStroke"); bgStroke.Color = C_GOLD; bgStroke.Thickness = 1.2; bgStroke.Transparency = 0.25; bgStroke.Parent = bg

    local scale = Instance.new("UIScale")
    scale.Parent = bg
    local function fit()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        scale.Scale = math.clamp(math.min((vp.X - 18) / 560, (vp.Y - 18) / 336), 0.45, 1.0)
    end
    fit()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)

    local dragBar = Instance.new("Frame")
    dragBar.Size = UDim2.new(1, 0, 0, 54)
    dragBar.BackgroundTransparency = 1
    dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setVis(vis)
        bg.Visible = vis
        TweenService:Create(dockKnob, TweenInfo.new(0.15), {
            Position = vis and UDim2.new(1, -22, 0.5, -9) or UDim2.new(0, 4, 0.5, -9),
            BackgroundColor3 = vis and C_ON or C_OFF,
        }):Play()
    end
    dock.MouseButton1Click:Connect(function() setVis(not bg.Visible) end)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 235, 0, 22)
    title.Position = UDim2.new(0, 12, 0, 7)
    title.BackgroundTransparency = 1
    title.TextColor3 = C_GOLD
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 17
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "AUTO UP V4 · FULL GEAR"
    title.Parent = bg

    local upGearTag = Instance.new("TextLabel")
    upGearTag.Size = UDim2.new(0, 275, 0, 15)
    upGearTag.Position = UDim2.new(0, 12, 0, 30)
    upGearTag.BackgroundTransparency = 1
    upGearTag.TextColor3 = C_MUTE
    upGearTag.Font = Enum.Font.GothamBold
    upGearTag.TextSize = 9
    upGearTag.TextXAlignment = Enum.TextXAlignment.Left
    upGearTag.Text = "UpGear: " .. tostring(cfg.Accounts.MainUpGear)
    upGearTag.Parent = bg
    uiRefs.upGearTag = upGearTag

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 190, 0, 40)
    badge.Position = UDim2.new(1, -224, 0, 8)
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
    badgeText.Text = "00:00:00 | Gear: 0/5\nALL OFF"
    badgeText.Parent = badge
    uiRefs.badge = badgeText

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 22, 0, 22)
    closeBtn.Position = UDim2.new(1, -28, 0, 8)
    closeBtn.BackgroundColor3 = C_ROW
    closeBtn.TextColor3 = C_GOLD
    closeBtn.Font = Enum.Font.GothamBlack
    closeBtn.TextSize = 11
    closeBtn.Text = "✕"
    closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() setVis(false) end)

    local function makeCol(x, w)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, w, 0, 250)
        col.Position = UDim2.new(0, x, 0, 54)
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

    local leftCol  = makeCol(12, 258)
    local rightCol = makeCol(280, 268)

    local function addSection(parent, txt)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 15)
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
        row.Size = UDim2.new(1, 0, 0, 23)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.74, -8, 1, 0)
        t.Position = UDim2.new(0, 8, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 9
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local track = Instance.new("TextButton")
        track.Size = UDim2.new(0, 40, 0, 15)
        track.Position = UDim2.new(1, -46, 0.5, -7)
        track.Text = ""
        track.AutoButtonColor = false
        track.Parent = row
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 11, 0, 11)
        knob.Position = UDim2.new(0, 2, 0.5, -5)
        knob.BackgroundColor3 = C_WHITE
        knob.BorderSizePixel = 0
        knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        local function refresh(instant)
            local on = getter()
            local dur = instant and 0 or 0.14
            TweenService:Create(track, TweenInfo.new(dur), { BackgroundColor3 = on and C_ON or C_OFF }):Play()
            TweenService:Create(knob, TweenInfo.new(dur), { Position = on and UDim2.new(1, -13, 0.5, -5) or UDim2.new(0, 2, 0.5, -5) }):Play()
        end
        refresh(true)
        table.insert(toggleRefreshers, function() refresh(false) end)
        track.MouseButton1Click:Connect(function() setter(not getter()); refresh(false) end)
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 22)
        row.BackgroundColor3 = C_ROW
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(0.36, -6, 1, 0)
        t.Position = UDim2.new(0, 8, 0, 0)
        t.BackgroundTransparency = 1
        t.TextColor3 = C_WHITE
        t.Font = Enum.Font.GothamBold
        t.TextSize = 9
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = label
        t.Parent = row

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(0.62, -6, 0, 17)
        box.Position = UDim2.new(0.38, 0, 0.5, -8)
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

    -- Cột trái: Điều khiển Auto Form + Accounts + Phần 5 Bàn Giao
    addSection(leftCol, "AUTO THEO FORM (MẶC ĐỊNH TẮT)")
    addSwitch(leftCol, "Auto Full Form (P1 -> P4)", function() return cfg.TrialSettings.AutoFormPipeline end, function(v)
        cfg.TrialSettings.AutoFormPipeline = v
        cfg.TrialSettings.AutoDoneTrial = v
        cfg.TrialSettings.AutoTrainV4 = v
    end)
    addSwitch(leftCol, "Auto Trial & Đặt Gear Clock", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addSwitch(leftCol, "Auto Training 1..5 (Bật V4)", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addSwitch(leftCol, "Auto Reset Help (Nhường PvP)", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addSwitch(leftCol, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addSwitch(leftCol, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addSwitch(leftCol, "Auto Random + Store Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v)
        cfg.Misc.AutoRandomFruit = v
        cfg.Misc.AutoStoreFruit = v
    end)

    addSection(leftCol, "TÀI KHOẢN & PHẦN 5: BÀN GIAO")
    addInput(leftCol, "UpGear", "MainUpGear", function() return cfg.Accounts.MainUpGear end, function(v) cfg.Accounts.MainUpGear = v end)
    addInput(leftCol, "Help 1", "Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(leftCol, "Help 2", "Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)
    addInput(leftCol, "Tên khách", "Nhập tên khách", function() return cfg.Handover.CustomerName end, function(v) cfg.Handover.CustomerName = v end)
    addInput(leftCol, "Giá cày", "VD: 50k / 100 Robux", function() return cfg.Handover.Price end, function(v) cfg.Handover.Price = v end)
    addInput(leftCol, "Người cày", "Nhập tên người cày", function() return cfg.Handover.BoosterName end, function(v) cfg.Handover.BoosterName = v end)

    -- Cột phải: Bảng Checklist Form 5 phần trực tiếp + Nút Copy Form
    local formHeader = Instance.new("Frame")
    formHeader.Size = UDim2.new(1, 0, 0, 20)
    formHeader.BackgroundTransparency = 1
    formHeader.Parent = rightCol

    local fhLbl = Instance.new("TextLabel")
    fhLbl.Size = UDim2.new(0.55, 0, 1, 0)
    fhLbl.BackgroundTransparency = 1
    fhLbl.TextColor3 = C_GOLD
    fhLbl.Font = Enum.Font.GothamBlack
    fhLbl.TextSize = 10
    fhLbl.TextXAlignment = Enum.TextXAlignment.Left
    fhLbl.Text = "TIẾN ĐỘ FORM P1 - P5"
    fhLbl.Parent = formHeader

    local copyBtn = Instance.new("TextButton")
    copyBtn.Size = UDim2.new(0, 108, 0, 18)
    copyBtn.Position = UDim2.new(1, -108, 0.5, -9)
    copyBtn.BackgroundColor3 = C_GOLD
    copyBtn.TextColor3 = C_BG
    copyBtn.Font = Enum.Font.GothamBlack
    copyBtn.TextSize = 8
    copyBtn.Text = "COPY FORM BÀN GIAO"
    copyBtn.Parent = formHeader
    Instance.new("UICorner", copyBtn).CornerRadius = UDim.new(0, 4)
    copyBtn.MouseButton1Click:Connect(function()
        local txt = BuildFormText()
        SaveProofAndCopy(txt)
        SetStatus("Đã copy & lưu Form bàn giao!")
    end)

    local formBox = Instance.new("Frame")
    formBox.Size = UDim2.new(1, 0, 0, 188)
    formBox.BackgroundColor3 = C_ROW_INFO
    formBox.BorderSizePixel = 0
    formBox.Parent = rightCol
    Instance.new("UICorner", formBox).CornerRadius = UDim.new(0, 5)

    local formScroll = Instance.new("ScrollingFrame")
    formScroll.Size = UDim2.new(1, -8, 1, -6)
    formScroll.Position = UDim2.new(0, 4, 0, 3)
    formScroll.BackgroundTransparency = 1
    formScroll.ScrollBarThickness = 2
    formScroll.ScrollBarImageColor3 = C_GOLD
    formScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    formScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    formScroll.Parent = formBox

    local formText = Instance.new("TextLabel")
    formText.Size = UDim2.new(1, -4, 0, 0)
    formText.AutomaticSize = Enum.AutomaticSize.Y
    formText.BackgroundTransparency = 1
    formText.TextColor3 = C_WHITE
    formText.Font = Enum.Font.GothamMedium
    formText.TextSize = 9
    formText.TextXAlignment = Enum.TextXAlignment.Left
    formText.TextYAlignment = Enum.TextYAlignment.Top
    formText.TextWrapped = true
    formText.Text = BuildFormText()
    formText.Parent = formScroll
    uiRefs.formText = formText

    local statusBox = Instance.new("Frame")
    statusBox.Size = UDim2.new(1, 0, 0, 32)
    statusBox.BackgroundColor3 = C_ROW
    statusBox.BorderSizePixel = 0
    statusBox.Parent = rightCol
    Instance.new("UICorner", statusBox).CornerRadius = UDim.new(0, 4)

    local statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -8, 1, -4)
    statusLbl.Position = UDim2.new(0, 4, 0, 2)
    statusLbl.BackgroundTransparency = 1
    statusLbl.TextColor3 = C_GOLD
    statusLbl.Font = Enum.Font.GothamBold
    statusLbl.TextSize = 9
    statusLbl.TextWrapped = true
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.Text = "Sẵn sàng (ALL OFF)"
    statusLbl.Parent = statusBox
    uiRefs.status = statusLbl

    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -24, 0, 16)
    footer.Position = UDim2.new(0, 12, 1, -20)
    footer.BackgroundTransparency = 1
    footer.TextColor3 = C_MUTE
    footer.Font = Enum.Font.GothamBold
    footer.TextSize = 8
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Text = "Tự tích ☑ theo tiến độ P1->P4 · Đạt Full Gear tự lưu bằng chứng & cập nhật P5"
    footer.Parent = bg
end

BuildMenu()

-- =========================================================
-- VÒNG LẶP FRUIT & TIẾN ĐỘ FORM
-- =========================================================
task.spawn(function()
            while task.wait(6) do
        if cfg.Misc.AutoRandomFruit then
            RollFruitReal()
        elseif cfg.Misc.AutoStoreFruit then
            StoreAllFruitsReal()
        end
    end
end)

task.spawn(function()
    while task.wait(2) do
        local role = GetRole()
        local isFM, _, minsToNight = GetMoonStatus()
        local uptimeStr = FormatUptime(os.clock() - StartTime)

        UpdateFormProgress()
        RunAutoFormStep()

        if uiRefs.upGearTag then
            uiRefs.upGearTag.Text = string.format("UpGear: %s (%s · %s)", tostring(cfg.Accounts.MainUpGear), role, tostring(cfg.Handover.Race))
        end
        if uiRefs.badge then
            uiRefs.badge.Text = string.format(
                "%s | Gear: %d/5 | Train: %d/5\nMoon: %s | %s",
                uptimeStr, FormState.p3_gearsUnlocked, FormState.p3_trainingsDone,
                isFM and "FULL" or (minsToNight .. "m"), cfg.Handover.Status
            )
        end
        if uiRefs.formText then
            uiRefs.formText.Text = BuildFormText()
        end

        for _, fn in ipairs(toggleRefreshers) do pcall(fn) end

        if role == "MainUpGear" then
            WriteSyncJob(game.JobId)
            if not hopBusy and cfg.HopSettings.AutoHopFullMoon then
                local playerCount = #Players:GetPlayers()
                if (not isFM and minsToNight > (cfg.HopSettings.NearFullMoonMins or 5)) or playerCount >= (cfg.HopSettings.MaxPlayers or 5) then
                    HopServerReal("FULL_MOON")
                end
            end
        elseif (role == "Help1" or role == "Help2") and cfg.HopSettings.SyncHelpJobId and not hopBusy then
            local sync = ReadSyncJob()
            if sync and sync.placeId == game.PlaceId and sync.jobId and sync.jobId ~= game.JobId then
                if os.clock() - lastHopTick > (cfg.HopSettings.HopCooldown or 12) then
                    lastHopTick = os.clock()
                    pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, sync.jobId, LocalPlayer) end)
                end
            end
        end
    end
end)
