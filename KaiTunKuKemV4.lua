-- ==========================================
-- KAITUN AUTO UP RACE V4 - AUTOEXEC EDITION
-- ==========================================

-- Đợi game load hoàn tất trước khi chạy (bắt buộc cho autoexec)
if not game:IsLoaded() then
    game.Loaded:Wait()
end
task.wait(5)

-- BẢNG CẤU HÌNH CHÍNH (Sửa tên tài khoản tại đây)
getgenv().V4Config = {
    -- Phân vai tài khoản (điền chính xác Username Roblox, không phải DisplayName)
    Accounts = {
        MainUpGear = "TenAccChinh_UpV4", -- Acc chính cần nâng Gear V4
        Help1      = "TenAccPhu_1",      -- Acc phụ 1 đi ké Trial
        Help2      = "TenAccPhu_2",      -- Acc phụ 2 đi ké Trial
    },

    -- Thứ tự chọn màu Gear: "a" = Xanh (Blue), "b" = Đỏ (Red)
    -- Ví dụ: {"a", "a", "b"} -> Lần 1 Xanh, Lần 2 Xanh, Lần 3 Đỏ
    GearSequence = {"a", "a", "b"},

    -- Cài đặt tìm Server Full Moon
    HopSettings = {
        MaxPlayers       = 5,    -- Chỉ vào server dưới 5 người
        NearFullMoonMins = 5,    -- Hop server sắp Full Moon trong vòng 5 phút
        HopDelay         = 4,    -- Thời gian chờ giữa các lần hop (giây)
    },

    -- Tự động hóa Trial & Acc phụ
    TrialSettings = {
        AutoDoneTrial    = true, -- Tự động hoàn thành phòng Trial (PvP/Obstacle)
        AutoResetHelp    = true, -- Acc Help1 & Help2 tự Reset ngay khi hoàn thành phần Trial
        AutoTrainV4      = true, -- Acc chính tự bật V4 / cày thanh nộ để mở khóa bậc Gear tiếp theo
    },

    -- Tiện ích Gacha
    Misc = {
        AutoRandomFruit  = true, -- Tự động Random trái ác quỷ khi đủ Beli & hết cooldown
        AutoStoreFruit   = true, -- Tự động cất trái vào rương (Inventory)
    }
}

-- ==========================================
-- HỆ THỐNG HIỂN THỊ HUD & THEO DÕI TIẾN ĐỘ
-- ==========================================
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

-- Tạo giao diện thông báo trạng thái góc màn hình
local function CreateStatusHUD()
    local oldGui = LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("KaitunV4HUD")
    if oldGui then oldGui:Destroy() end

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "KaitunV4HUD"
    ScreenGui.ResetOnSpawn = false
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local Frame = Instance.new("Frame")
    Frame.Size = UDim2.new(0, 310, 0, 125)
    Frame.Position = UDim2.new(0, 15, 0, 15)
    Frame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    Frame.BackgroundTransparency = 0.2
    Frame.BorderSizePixel = 0
    Frame.Parent = ScreenGui

    local UICorner = Instance.new("UICorner")
    UICorner.CornerRadius = UDim.new(0, 8)
    UICorner.Parent = Frame

    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, -16, 0, 26)
    Title.Position = UDim2.new(0, 8, 0, 4)
    Title.BackgroundTransparency = 1
    Title.TextColor3 = Color3.fromRGB(0, 220, 255)
    Title.Font = Enum.Font.GothamBold
    Title.TextSize = 14
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Text = "KAITUN AUTO V4 | Role: Đang nhận diện..."
    Title.Parent = Frame

    local InfoLabel = Instance.new("TextLabel")
    InfoLabel.Name = "InfoLabel"
    InfoLabel.Size = UDim2.new(1, -16, 1, -34)
    InfoLabel.Position = UDim2.new(0, 8, 0, 30)
    InfoLabel.BackgroundTransparency = 1
    InfoLabel.TextColor3 = Color3.fromRGB(240, 240, 240)
    InfoLabel.Font = Enum.Font.Gotham
    InfoLabel.TextSize = 12
    InfoLabel.TextXAlignment = Enum.TextXAlignment.Left
    InfoLabel.TextYAlignment = Enum.TextYAlignment.Top
    InfoLabel.TextWrapped = true
    InfoLabel.Text = "Đang tải dữ liệu..."
    InfoLabel.Parent = Frame

    return Title, InfoLabel
end

local TitleHUD, InfoHUD = CreateStatusHUD()

-- Xác định vai trò của tài khoản hiện tại
local function GetRole()
    local myName = LocalPlayer.Name
    local cfg = getgenv().V4Config.Accounts
    if myName == cfg.MainUpGear then return "MainUpGear" end
    if myName == cfg.Help1 then return "Help1" end
    if myName == cfg.Help2 then return "Help2" end
    return "Unknown"
end

local CurrentRole = GetRole()
TitleHUD.Text = "KAITUN V4 | Acc: " .. CurrentRole

-- ==========================================
-- HÀM KIỂM TRA FULL MOON & HOP SERVER
-- ==========================================
local function GetMoonStatus()
    local Lighting = game:GetService("Lighting")
    local sky = Lighting:FindFirstChildOfClass("Sky")
    local moonId = sky and sky.MoonTextureId or ""
    -- Texture ID chuẩn của Full Moon trong Blox Fruits
    local isFullMoon = string.find(moonId, "9709149431") ~= nil
    local clockTime = Lighting.ClockTime -- 18.0 là bắt đầu tối, 0.0 là nửa đêm, 5.0 là sáng

    -- Tính thời gian ước tính tới lúc trăng mọc (18:00 trong game)
    local minsUntilNight = 999
    if clockTime >= 12 and clockTime < 18 then
        -- 1 giờ trong game ~ 1 phút thực tế
        minsUntilNight = math.floor(18 - clockTime)
    elseif clockTime >= 18 or clockTime < 5 then
        minsUntilNight = 0
    end

    return isFullMoon, minsUntilNight
end

local function HopLowPlayerServer()
    local maxP = getgenv().V4Config.HopSettings.MaxPlayers
    local placeId = game.PlaceId
    local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"

    local ok, res = pcall(function()
        return HttpService:JSONDecode(game:HttpGet(url))
    end)

    if ok and res and res.data then
        for _, srv in ipairs(res.data) do
            if srv.id ~= game.JobId and srv.playing and srv.playing < maxP then
                TeleportService:TeleportToPlaceInstance(placeId, srv.id, LocalPlayer)
                task.wait(getgenv().V4Config.HopSettings.HopDelay)
                return
            end
        end
    end
end

-- ==========================================
-- ĐỌC SỐ LẦN TRIAL & MÀU GEAR ĐÃ LẮP
-- ==========================================
local function GetV4Progress()
    local completedTrials = 0
    local gearColors = {}
    local seq = getgenv().V4Config.GearSequence

    -- Đọc dữ liệu Race V4 từ RemoteFunction của game
    local ok, raceData = pcall(function()
        return ReplicatedStorage.Remotes.CommF_:InvokeServer("UpgradeRace", "Check")
    end)

    if ok and type(raceData) == "table" then
        completedTrials = tonumber(raceData.Tier or raceData.Completed or 0) or 0
    end

    for i = 1, #seq do
        local colorName = (seq[i] == "a") and "Blue" or "Red"
        local status = (i <= completedTrials) and "Đã lắp" or "Chờ"
        table.insert(gearColors, "G" .. i .. ":" .. colorName .. "(" .. status .. ")")
    end

    return completedTrials, table.concat(gearColors, " | ")
end

-- ==========================================
-- AUTO RANDOM & AUTO STORE TRÁI ÁC QUỶ
-- ==========================================
task.spawn(function()
    while task.wait(15) do
        local misc = getgenv().V4Config.Misc
        if misc.AutoRandomFruit then
            pcall(function()
                ReplicatedStorage.Remotes.CommF_:InvokeServer("Cousin", "Buy")
            end)
        end
        if misc.AutoStoreFruit then
            pcall(function()
                local containers = {LocalPlayer.Backpack, LocalPlayer.Character}
                for _, container in ipairs(containers) do
                    if container then
                        for _, tool in ipairs(container:GetChildren()) do
                            if tool:IsA("Tool") and string.find(tool.Name, "Fruit") then
                                local fruitOrigName = tool:GetAttribute("OriginalName") or tool.Name
                                ReplicatedStorage.Remotes.CommF_:InvokeServer("StoreFruit", fruitOrigName, tool)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- ==========================================
-- VÒNG LẶP CHÍNH: TRIAL, RESET HELP, TRAIN & HUD
-- ==========================================
task.spawn(function()
    while task.wait(2) do
        local isFM, minsToFM = GetMoonStatus()
        local trialsDone, gearSummary = GetV4Progress()
        local playerCount = #Players:GetPlayers()
        local nextGearIdx = math.min(trialsDone + 1, #getgenv().V4Config.GearSequence)
        local nextGearCode = getgenv().V4Config.GearSequence[nextGearIdx] or "a"
        local nextGearLabel = (nextGearCode == "a") and "Xanh (Blue)" or "Đỏ (Red)"

        -- Cập nhật bảng thông số lên màn hình
        InfoHUD.Text = string.format(
            "Trial đã xong: %d / %d lần\nGear: %s\nKế tiếp: %s | Server: %d/%d người\nTrăng: %s",
            trialsDone,
            #getgenv().V4Config.GearSequence,
            gearSummary,
            nextGearLabel,
            playerCount,
            getgenv().V4Config.HopSettings.MaxPlayers,
            isFM and "FULL MOON" or ("Còn ~" .. minsToFM .. "p tối")
        )

        -- 1. Kiểm tra điều kiện Server (Full Moon hoặc sắp FM <= 5p, dưới 5 người)
        if CurrentRole == "MainUpGear" then
            local validMoon = isFM or (minsToFM <= getgenv().V4Config.HopSettings.NearFullMoonMins)
            if not validMoon or playerCount >= getgenv().V4Config.HopSettings.MaxPlayers then
                HopLowPlayerServer()
            end
        end

        -- 2. Xử lý trong phòng Trial
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local inTrialArea = hrp and (hrp.Position.Y > 2500) -- Khu vực Temple of Time / Phòng Trial

        if inTrialArea and getgenv().V4Config.TrialSettings.AutoDoneTrial then
            if CurrentRole == "Help1" or CurrentRole == "Help2" then
                -- Acc phụ tự reset ngay khi hoàn thành phần vượt ải để nhường win cho Acc chính
                if getgenv().V4Config.TrialSettings.AutoResetHelp then
                    local humanoid = char:FindFirstChildOfClass("Humanoid")
                    if humanoid and humanoid.Health > 0 then
                        task.wait(1.5)
                        humanoid.Health = 0
                    end
                end
            elseif CurrentRole == "MainUpGear" then
                -- Tự chọn màu Gear (a = Blue / b = Red) sau khi thắng Trial
                pcall(function()
                    local slotType = (nextGearCode == "a") and "Blue" or "Red"
                    ReplicatedStorage.Remotes.CommF_:InvokeServer("UpgradeRace", "Buy", slotType)
                end)
            end
        end

        -- 3. Auto Train V4 cho Acc chính khi ở ngoài phòng Trial
        if CurrentRole == "MainUpGear" and not inTrialArea and getgenv().V4Config.TrialSettings.AutoTrainV4 then
            pcall(function()
                -- Tự kích hoạt tộc V4 (phím Y) khi đầy thanh Awakening
                local vim = game:GetService("VirtualInputManager")
                vim:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                task.wait(0.1)
                vim:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
            end)
        end
    end
end)