-- =========================================================
-- KAITUN AUTO UP V4 - RACE TRIAL + FAST ATTACK + RARITY SCAN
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
    GearSequence = {"a", "a", "b", "a", "b"},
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
        AutoDoneTrial  = false, -- Lên cây cổ thụ -> vào đúng cửa Trial theo tộc -> Fast Attack
        AutoResetHelp  = false,
        AutoTrainV4    = false,
        FastAttackCPS  = 12,
    },
    Scanner = {
        RarityFilter = "Mythical", -- All | Mythical | Legendary | Rare | Uncommon | Common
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
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}
local toggleRefreshers = {}

local RARITY_ORDER = { "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
local RARITY_MAP = {
    -- Mythical
    ["kitsune"] = "Mythical", ["dragon"] = "Mythical", ["leopard"] = "Mythical",
    ["dough"] = "Mythical", ["mammoth"] = "Mythical", ["t-rex"] = "Mythical",
    ["trex"] = "Mythical", ["spirit"] = "Mythical", ["control"] = "Mythical",
    ["venom"] = "Mythical", ["shadow"] = "Mythical", ["gas"] = "Mythical",
    ["yeti"] = "Mythical", ["cursed dual katana"] = "Mythical", ["cdk"] = "Mythical",
    ["true triple katana"] = "Mythical", ["ttk"] = "Mythical", ["dark blade"] = "Mythical",
    ["hallow scythe"] = "Mythical", ["soul guitar"] = "Mythical",
    -- Legendary
    ["buddha"] = "Legendary", ["portal"] = "Legendary", ["rumble"] = "Legendary",
    ["blizzard"] = "Legendary", ["sound"] = "Legendary", ["pain"] = "Legendary",
    ["phoenix"] = "Legendary", ["love"] = "Legendary", ["spider"] = "Legendary",
    ["quake"] = "Legendary", ["magma"] = "Legendary", ["light"] = "Legendary",
    ["tushita"] = "Legendary", ["yaru"] = "Legendary", ["yama"] = "Legendary",
    ["buddy sword"] = "Legendary", ["midnight blade"] = "Legendary", ["spikey trident"] = "Legendary",
    ["kabucha"] = "Legendary", ["bizarre rifle"] = "Legendary", ["acidum rifle"] = "Legendary",
    ["venom bow"] = "Legendary", ["serpent bow"] = "Legendary",
    -- Rare
    ["ice"] = "Rare", ["sand"] = "Rare", ["dark"] = "Rare", ["diamond"] = "Rare",
    ["rubber"] = "Rare", ["barrier"] = "Rare", ["ghost"] = "Rare", ["falcon"] = "Rare",
    ["dragon trident"] = "Rare", ["bisento"] = "Rare", ["pole"] = "Rare",
    ["bazooka"] = "Rare", ["cannon"] = "Rare",
    -- Uncommon
    ["flame"] = "Uncommon", ["falcon"] = "Uncommon", ["revive"] = "Uncommon",
    ["dual katana"] = "Uncommon", ["pipe"] = "Uncommon", ["flintlock"] = "Uncommon",
    ["refined flintlock"] = "Uncommon", ["slingshot"] = "Uncommon",
}

-- Tọa độ tham chiếu cửa/bệ Trial theo tộc (dùng khi map không có Part tên riêng)
local RACE_TRIAL_OFFSETS = {
    Human  = Vector3.new(28232, 14899, -211),
    Shark  = Vector3.new(28232, 14899, -150),
    Angel  = Vector3.new(28232, 14899, -90),
    Rabbit = Vector3.new(28232, 14899, -30),
    Cyborg = Vector3.new(28232, 14899, 30),
    Ghoul  = Vector3.new(28232, 14899, 90),
    Draco  = Vector3.new(28232, 14899, 150),
}

-- Xóa GUI cũ
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({
            "KaitunV4HUD", "KaitunV4PosterMenu", "KaitunV4PosterUI",
            "KaitunV4ToggleMenu", "KaitunV4CompactUI", "KaitunV4RealUI",
            "KaitunV4LiveUI", "KaitunV4FormUI", "KaitunV4TrailUI"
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

local function GetPlayerRace(plr)
    local d = plr and plr:FindFirstChild("Data")
    local r = d and d:FindFirstChild("Race")
    return r and tostring(r.Value) or "Unknown"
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
-- CHECK KHO KIẾM / SÚNG / TRÁI (LỌC ĐỘ HIẾM) & TỘC V3 / V4
-- =========================================================
local function DetectRarity(name, rawRarity)
    local r = Trim(tostring(rawRarity or ""))
    if r ~= "" then
        local lowR = string.lower(r)
        for _, orderR in ipairs(RARITY_ORDER) do
            if string.lower(orderR) == lowR then return orderR end
        end
    end
    local lowN = string.lower(tostring(name or ""))
    for key, rar in pairs(RARITY_MAP) do
        if string.find(lowN, key, 1, true) then
            return rar
        end
    end
    return "Common"
end

local function ScanInventoryAndRaces()
    local filter = cfg.Scanner.RarityFilter or "All"
    local swords, guns, fruits = {}, {}, {}
    local seenS, seenG, seenF = {}, {}, {}

    local function addItem(list, seen, name, rarity)
        local n = Trim(name)
        if n == "" then return end
        local rar = DetectRarity(n, rarity)
        if filter ~= "All" and rar ~= filter then return end
        local key = string.lower(n)
        if seen[key] then return end
        seen[key] = true
        table.insert(list, filter == "All" and (n .. " [" .. rar .. "]") or n)
    end

    local function classify(name, kind, rarity, count)
        local n = Trim(name)
        if n == "" then return end
        local k = string.lower(tostring(kind or ""))
        local c = tonumber(count) or 1
        local label = c > 1 and (n .. " x" .. c) or n
        if string.find(k, "sword", 1, true) then
            addItem(swords, seenS, label, rarity)
        elseif string.find(k, "gun", 1, true) or string.find(k, "rifle", 1, true) or string.find(k, "bow", 1, true) then
            addItem(guns, seenG, label, rarity)
        elseif string.find(k, "fruit", 1, true) then
            addItem(fruits, seenF, label, rarity)
        end
    end

    local inv = InvokeCommF("getInventory")
    if type(inv) == "table" then
        for key, item in pairs(inv) do
            if type(item) == "table" then
                classify(
                    item.Name or item.name or key,
                    item.Type or item.type or "",
                    item.Rarity or item.rarity or "",
                    item.Count or item.count or 1
                )
            elseif type(key) == "string" and item == true then
                classify(key, "", "", 1)
            end
        end
    end

    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    local tType = tostring(tool:GetAttribute("ItemType") or tool.ToolTip or "")
                    if tool:GetAttribute("OriginalName") ~= nil or string.find(string.lower(tool.Name), "fruit", 1, true) then
                        tType = "Fruit"
                    end
                    classify(tool.Name, tType, tool:GetAttribute("Rarity") or "", 1)
                end
            end
        end
    end

    local fruitBag = InvokeCommF("getFruitInventory") or InvokeCommF("GetFruits")
    if type(fruitBag) == "table" then
        for _, f in pairs(fruitBag) do
            if type(f) == "table" and (f.Name or f.name) then
                classify(f.Name or f.name, "Fruit", f.Rarity or "", f.Count or f.count or 1)
            end
        end
    end

    -- Check số lượng & danh sách Tộc V3 / V4
    local curRace = GetPlayerRace(LocalPlayer)
    local v4Check = InvokeCommF("UpgradeRace", "Check")
    local curTier = (type(v4Check) == "table") and (tonumber(v4Check.Tier or v4Check.Completed or 0) or 0) or 0
    local raceVer = InvokeCommF("Alchemist", "1")
    local raceHistory = InvokeCommF("RaceHistory") or InvokeCommF("GetRaceInfo")

    local v3List, v4List = {}, {}
    local seenV3, seenV4 = {}, {}

    local function addRace(list, seen, rName, suffix)
        local rn = Trim(rName)
        if rn == "" or rn == "Unknown" then return end
        local key = string.lower(rn)
        if seen[key] then return end
        seen[key] = true
        table.insert(list, suffix and (rn .. suffix) or rn)
    end

    if type(raceHistory) == "table" then
        for rName, info in pairs(raceHistory) do
            if type(info) == "table" then
                local v = tonumber(info.Version or info.V or info.Tier or 0) or 0
                local g = tonumber(info.Gear or 0) or 0
                if v >= 3 then addRace(v3List, seenV3, rName, nil) end
                if v >= 4 or g > 0 then addRace(v4List, seenV4, rName, g > 0 and ("(G" .. g .. ")") or nil) end
            elseif type(info) == "number" then
                if info >= 3 then addRace(v3List, seenV3, rName, nil) end
                if info >= 4 then addRace(v4List, seenV4, rName, nil) end
            end
        end
    end

    local char = LocalPlayer.Character
    local hasAwk = LocalPlayer.Backpack:FindFirstChild("Awakening") or (char and char:FindFirstChild("Awakening"))
    if curRace ~= "Unknown" then
        if raceVer == -2 or curTier > 0 or hasAwk then addRace(v3List, seenV3, curRace, nil) end
        if curTier > 0 or hasAwk then addRace(v4List, seenV4, curRace, "(T" .. curTier .. ")") end
    end

    table.sort(swords)
    table.sort(guns)
    table.sort(fruits)
    table.sort(v3List)
    table.sort(v4List)

    return table.concat({
        string.format("• Tộc V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Không có"),
        string.format("• Tộc V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Không có"),
        string.format("• Kiếm [%s] (%d): %s", filter, #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
        string.format("• Súng [%s] (%d): %s", filter, #guns, #guns > 0 and table.concat(guns, ", ") or "Trống"),
        string.format("• Trái [%s] (%d): %s", filter, #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- AUTO TRIAL: LÊN CÂY CỔ THỤ -> VÀO ĐÚNG TỘC -> FAST ATTACK
-- =========================================================
local function TeleportToCFrame(cf)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    pcall(function() InvokeCommF("requestEntrance", cf.Position) end)
    task.wait(0.2)
    pcall(function() hrp.CFrame = cf end)
end

local function FindRaceTrialPart(raceName)
    local lowRace = string.lower(tostring(raceName or ""))
    local roots = { workspace:FindFirstChild("Map"), workspace:FindFirstChild("_WorldOrigin"), workspace }
    for _, root in ipairs(roots) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                if obj:IsA("BasePart") then
                    local lowN = string.lower(obj.Name)
                    if string.find(lowN, lowRace, 1, true) and (string.find(lowN, "trial", 1, true) or string.find(lowN, "door", 1, true) or string.find(lowN, "pad", 1, true)) then
                        return obj
                    end
                end
            end
        end
    end
    return nil
end

local function EquipBestWeapon()
    local char = LocalPlayer.Character
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if not char or not bp then return end
    local currentTool = char:FindFirstChildOfClass("Tool")
    if currentTool and currentTool.ToolTip ~= "Fruit" then return end

    local preferred = nil
    for _, t in ipairs(bp:GetChildren()) do
        if t:IsA("Tool") then
            local tip = string.lower(tostring(t.ToolTip or ""))
            if tip == "melee" or tip == "sword" then
                preferred = t
                break
            end
        end
    end
    if preferred then
        pcall(function() LocalPlayer.Character.Humanoid:EquipTool(preferred) end)
    end
end

local function FastAttackOnce()
    EquipBestWeapon()
    pcall(function()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(640, 360)
        local x, y = vp.X * 0.5, vp.Y * 0.5
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.02)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
end

task.spawn(function()
    while true do
        local cps = math.clamp(tonumber(cfg.TrialSettings.FastAttackCPS) or 12, 1, 25)
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local inTrial = hrp and (hrp.Position.Y > 2500)
        if cfg.TrialSettings.AutoDoneTrial and GetRole() == "MainUpGear" and inTrial then
            FastAttackOnce()
            task.wait(1 / cps)
        else
            task.wait(0.4)
        end
    end
end)

local function RunAutoTrialRace()
    local role = GetRole()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp then return end

    local inTrial = hrp.Position.Y > 2500
    if (role == "Help1" or role == "Help2") and inTrial and cfg.TrialSettings.AutoResetHelp then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            task.wait(1.5)
            hum.Health = 0
        end
        return
    end

    if role ~= "MainUpGear" or not cfg.TrialSettings.AutoDoneTrial then return end

    local race = GetPlayerRace(LocalPlayer)
    if not inTrial then
        -- Bước 1: Lên Cây cổ thụ / Temple of Time
        local treePos = Vector3.new(28608, 14896, -105)
        if (hrp.Position - treePos).Magnitude > 140 then
            SetStatus("Trial: di chuyển lên Cây cổ thụ...")
            TeleportToCFrame(CFrame.new(treePos))
            task.wait(0.6)
        end

        -- Bước 2: Vào đúng cửa/bệ Trial theo tộc đang dùng
        local part = FindRaceTrialPart(race)
        if part then
            SetStatus("Trial: vào cửa tộc " .. race)
            TeleportToCFrame(part.CFrame + Vector3.new(0, 4, 0))
        else
            local fallback = RACE_TRIAL_OFFSETS[race]
            if fallback then
                SetStatus("Trial: vào vị trí tộc " .. race)
                TeleportToCFrame(CFrame.new(fallback))
            end
        end
    else
        -- Bước 3: Hoàn thành Trial -> Fast Attack đang chạy ở luồng riêng + mua Gear nếu đủ
        SetStatus("Trial (" .. race .. "): đang Fast Attack...")
        local seq = cfg.GearSequence or {"a", "a", "b", "a", "b"}
        local slot = (seq[1] == "b") and "Red" or "Blue"
        pcall(function() InvokeCommF("UpgradeRace", "Buy", slot) end)
    end
end

-- =========================================================
-- HOP SERVER & FRUIT ROLL/STORE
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
    SetStatus("Hop (" .. tostring(reason or "AUTO") .. ")...")

    local maxP = tonumber(cfg.HopSettings.MaxPlayers) or 5
    local candidates, cursor = {}, ""
    for _ = 1, (tonumber(cfg.HopSettings.MaxPages) or 6) do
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
        local ok = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, target.id, LocalPlayer) end)
        if ok then
            task.wait(cfg.HopSettings.HopDelay or 5)
            hopBusy = false
            return true
        end
    end
    hopBusy = false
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
                    stored = stored + 1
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
        return false
    end
    task.wait(0.7)
    if cfg.Misc.AutoStoreFruit then StoreAllFruitsReal() end
    return true
end

-- =========================================================
-- MENU NHỎ GỌN + LỌC ĐỘ HIẾM + CHECK TỘC V3/V4
-- =========================================================
local function EnableDrag(frame, handle)
    local dragging, dragInput, startPos, startFramePos
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; startPos = input.Position; startFramePos = frame.Position
            input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then dragging = false end end)
        end
    end)
    handle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local d = input.Position - startPos
            frame.Position = UDim2.new(startFramePos.X.Scale, startFramePos.X.Offset + d.X, startFramePos.Y.Scale, startFramePos.Y.Offset + d.Y)
        end
    end)
end

local function BuildMenu()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local C_BG, C_ROW, C_ROW_INFO = Color3.fromRGB(7, 13, 34), Color3.fromRGB(13, 27, 62), Color3.fromRGB(10, 20, 48)
    local C_GOLD, C_AMBER, C_WHITE = Color3.fromRGB(255, 200, 0), Color3.fromRGB(235, 118, 22), Color3.fromRGB(246, 248, 255)
    local C_MUTE, C_ON, C_OFF = Color3.fromRGB(170, 192, 232), Color3.fromRGB(45, 210, 130), Color3.fromRGB(58, 72, 108)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4TrailUI"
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
    local ds = Instance.new("UIStroke"); ds.Color = C_GOLD; ds.Thickness = 1.4; ds.Parent = dock
    local dk = Instance.new("Frame"); dk.Size = UDim2.new(0, 18, 0, 18); dk.Position = UDim2.new(1, -22, 0.5, -9); dk.BackgroundColor3 = C_ON; dk.BorderSizePixel = 0; dk.Parent = dock
    Instance.new("UICorner", dk).CornerRadius = UDim.new(1, 0)
    local dt = Instance.new("TextLabel"); dt.Size = UDim2.new(1, -30, 1, 0); dt.Position = UDim2.new(0, 9, 0, 0); dt.BackgroundTransparency = 1; dt.TextColor3 = C_GOLD; dt.Font = Enum.Font.GothamBlack; dt.TextSize = 10; dt.TextXAlignment = Enum.TextXAlignment.Left; dt.Text = "MENU V4"; dt.Parent = dock
    EnableDrag(dock, dock)

    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 560, 0, 336)
    bg.Position = UDim2.new(0.5, -280, 0.5, -168)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 9)
    local bs = Instance.new("UIStroke"); bs.Color = C_GOLD; bs.Thickness = 1.2; bs.Transparency = 0.25; bs.Parent = bg

    local scale = Instance.new("UIScale"); scale.Parent = bg
    local function fit()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        scale.Scale = math.clamp(math.min((vp.X - 18) / 560, (vp.Y - 18) / 336), 0.45, 1.0)
    end
    fit()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)

    local dragBar = Instance.new("Frame"); dragBar.Size = UDim2.new(1, 0, 0, 52); dragBar.BackgroundTransparency = 1; dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setVis(vis)
        bg.Visible = vis
        TweenService:Create(dk, TweenInfo.new(0.15), {
            Position = vis and UDim2.new(1, -22, 0.5, -9) or UDim2.new(0, 4, 0.5, -9),
            BackgroundColor3 = vis and C_ON or C_OFF,
        }):Play()
    end
    dock.MouseButton1Click:Connect(function() setVis(not bg.Visible) end)

    local title = Instance.new("TextLabel"); title.Size = UDim2.new(0, 260, 0, 22); title.Position = UDim2.new(0, 12, 0, 7); title.BackgroundTransparency = 1; title.TextColor3 = C_GOLD; title.Font = Enum.Font.GothamBlack; title.TextSize = 17; title.TextXAlignment = Enum.TextXAlignment.Left; title.Text = "AUTO UP V4 · TRIAL + SCAN"; title.Parent = bg
    local upTag = Instance.new("TextLabel"); upTag.Size = UDim2.new(0, 290, 0, 15); upTag.Position = UDim2.new(0, 12, 0, 30); upTag.BackgroundTransparency = 1; upTag.TextColor3 = C_MUTE; upTag.Font = Enum.Font.GothamBold; upTag.TextSize = 9; upTag.TextXAlignment = Enum.TextXAlignment.Left; upTag.Text = "UpGear: " .. tostring(cfg.Accounts.MainUpGear); upTag.Parent = bg
    uiRefs.upGearTag = upTag

    local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.new(0, 22, 0, 22); closeBtn.Position = UDim2.new(1, -30, 0, 9); closeBtn.BackgroundColor3 = C_ROW; closeBtn.TextColor3 = C_GOLD; closeBtn.Font = Enum.Font.GothamBlack; closeBtn.TextSize = 11; closeBtn.Text = "✕"; closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() setVis(false) end)

    local function makeCol(x, w)
        local col = Instance.new("ScrollingFrame"); col.Size = UDim2.new(0, w, 0, 250); col.Position = UDim2.new(0, x, 0, 54); col.BackgroundTransparency = 1; col.ScrollBarThickness = 2; col.ScrollBarImageColor3 = C_GOLD; col.CanvasSize = UDim2.new(0, 0, 0, 0); col.AutomaticCanvasSize = Enum.AutomaticSize.Y; col.Parent = bg
        local l = Instance.new("UIListLayout"); l.Padding = UDim.new(0, 3); l.Parent = col
        return col
    end
    local leftCol, rightCol = makeCol(12, 258), makeCol(280, 268)

    local function addSwitch(parent, label, getter, setter)
        local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 24); row.BackgroundColor3 = C_ROW; row.BorderSizePixel = 0; row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        local t = Instance.new("TextLabel"); t.Size = UDim2.new(0.74, -8, 1, 0); t.Position = UDim2.new(0, 8, 0, 0); t.BackgroundTransparency = 1; t.TextColor3 = C_WHITE; t.Font = Enum.Font.GothamBold; t.TextSize = 9; t.TextXAlignment = Enum.TextXAlignment.Left; t.Text = label; t.Parent = row
        local track = Instance.new("TextButton"); track.Size = UDim2.new(0, 40, 0, 15); track.Position = UDim2.new(1, -46, 0.5, -7); track.Text = ""; track.AutoButtonColor = false; track.Parent = row
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
        local knob = Instance.new("Frame"); knob.Size = UDim2.new(0, 11, 0, 11); knob.Position = UDim2.new(0, 2, 0.5, -5); knob.BackgroundColor3 = C_WHITE; knob.BorderSizePixel = 0; knob.Parent = track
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

    addSwitch(leftCol, "Auto Trial (Cây cổ thụ + Fast Attack)", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addSwitch(leftCol, "Auto Reset Help (PvP)", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addSwitch(leftCol, "Auto Train V4 (Y)", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addSwitch(leftCol, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addSwitch(leftCol, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addSwitch(leftCol, "Auto Random + Store Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v; cfg.Misc.AutoStoreFruit = v end)

    local filterBtn = Instance.new("TextButton")
    filterBtn.Size = UDim2.new(1, 0, 0, 24)
    filterBtn.BackgroundColor3 = C_ROW_INFO
    filterBtn.TextColor3 = C_GOLD
    filterBtn.Font = Enum.Font.GothamBlack
    filterBtn.TextSize = 9
    filterBtn.Text = "Lọc độ hiếm: " .. cfg.Scanner.RarityFilter
    filterBtn.Parent = leftCol
    Instance.new("UICorner", filterBtn).CornerRadius = UDim.new(0, 4)
    local fs = Instance.new("UIStroke"); fs.Color = C_AMBER; fs.Thickness = 1; fs.Parent = filterBtn

    local scanBox = Instance.new("Frame"); scanBox.Size = UDim2.new(1, 0, 0, 184); scanBox.BackgroundColor3 = C_ROW_INFO; scanBox.BorderSizePixel = 0; scanBox.Parent = rightCol
    Instance.new("UICorner", scanBox).CornerRadius = UDim.new(0, 5)
    local scanScroll = Instance.new("ScrollingFrame"); scanScroll.Size = UDim2.new(1, -8, 1, -6); scanScroll.Position = UDim2.new(0, 4, 0, 3); scanScroll.BackgroundTransparency = 1; scanScroll.ScrollBarThickness = 2; scanScroll.ScrollBarImageColor3 = C_GOLD; scanScroll.CanvasSize = UDim2.new(0, 0, 0, 0); scanScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scanScroll.Parent = scanBox
    local scanLbl = Instance.new("TextLabel"); scanLbl.Size = UDim2.new(1, -4, 0, 0); scanLbl.AutomaticSize = Enum.AutomaticSize.Y; scanLbl.BackgroundTransparency = 1; scanLbl.TextColor3 = C_WHITE; scanLbl.Font = Enum.Font.GothamMedium; scanLbl.TextSize = 9; scanLbl.TextXAlignment = Enum.TextXAlignment.Left; scanLbl.TextYAlignment = Enum.TextYAlignment.Top; scanLbl.TextWrapped = true; scanLbl.Text = "Đang quét..."; scanLbl.Parent = scanScroll
    uiRefs.scanLbl = scanLbl

    local function refreshScan()
        task.spawn(function() scanLbl.Text = ScanInventoryAndRaces() end)
    end

    local filters = { "All", "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
    local fIdx = 2
    filterBtn.MouseButton1Click:Connect(function()
        fIdx = (fIdx % #filters) + 1
        cfg.Scanner.RarityFilter = filters[fIdx]
        filterBtn.Text = "Lọc độ hiếm: " .. cfg.Scanner.RarityFilter
        refreshScan()
    end)

    local hopNowBtn = Instance.new("TextButton"); hopNowBtn.Size = UDim2.new(1, 0, 0, 24); hopNowBtn.BackgroundColor3 = C_GOLD; hopNowBtn.TextColor3 = C_BG; hopNowBtn.Font = Enum.Font.GothamBlack; hopNowBtn.TextSize = 9; hopNowBtn.Text = "QUÉT LẠI KHO & TỘC V3/V4"; hopNowBtn.Parent = rightCol
    Instance.new("UICorner", hopNowBtn).CornerRadius = UDim.new(0, 4)
    hopNowBtn.MouseButton1Click:Connect(refreshScan)

    local statusBox = Instance.new("Frame"); statusBox.Size = UDim2.new(1, 0, 0, 32); statusBox.BackgroundColor3 = C_ROW; statusBox.BorderSizePixel = 0; statusBox.Parent = rightCol
    Instance.new("UICorner", statusBox).CornerRadius = UDim.new(0, 4)
    local statusLbl = Instance.new("TextLabel"); statusLbl.Size = UDim2.new(1, -8, 1, -4); statusLbl.Position = UDim2.new(0, 4, 0, 2); statusLbl.BackgroundTransparency = 1; statusLbl.TextColor3 = C_GOLD; statusLbl.Font = Enum.Font.GothamBold; statusLbl.TextSize = 9; statusLbl.TextWrapped = true; statusLbl.TextXAlignment = Enum.TextXAlignment.Left; statusLbl.Text = "Sẵn sàng (ALL OFF)"; statusLbl.Parent = statusBox
    uiRefs.status = statusLbl

    refreshScan()
end

BuildMenu()

-- =========================================================
-- VÒNG LẶP CHÍNH
-- =========================================================
task.spawn(function()
            while task.wait(6) do
        if cfg.Misc.AutoRandomFruit then RollFruitReal() elseif cfg.Misc.AutoStoreFruit then StoreAllFruitsReal() end
    end
end)

task.spawn(function()
    local scanTick = 0
    while task.wait(2) do
        local role = GetRole()
        local race = GetPlayerRace(LocalPlayer)
        if uiRefs.upGearTag then
            uiRefs.upGearTag.Text = string.format("UpGear: %s (%s · %s · %s)", tostring(cfg.Accounts.MainUpGear), role, race, FormatUptime(os.clock() - StartTime))
        end
        for _, fn in ipairs(toggleRefreshers) do pcall(fn) end

        RunAutoTrialRace()

        scanTick = scanTick + 2
        if scanTick >= 20 and uiRefs.scanLbl then
            scanTick = 0
            task.spawn(function() uiRefs.scanLbl.Text = ScanInventoryAndRaces() end)
        end

        if role == "MainUpGear" then
            WriteSyncJob(game.JobId)
            if not hopBusy and (cfg.HopSettings.AutoHopFullMoon or cfg.HopSettings.AutoHopMirage) then
                local sky = Lighting:FindFirstChildOfClass("Sky")
                local isFM = sky and string.find(tostring(sky.MoonTextureId or ""), "9709149431", 1, true) ~= nil
                local mins = (Lighting.ClockTime >= 18 or Lighting.ClockTime < 5) and 0 or math.max(0, math.floor(18 - Lighting.ClockTime))
                if (cfg.HopSettings.AutoHopFullMoon and not isFM and mins > (cfg.HopSettings.NearFullMoonMins or 5)) or #Players:GetPlayers() >= (cfg.HopSettings.MaxPlayers or 5) then
                    HopServerReal("FULL_MOON")
                end
            end
        elseif (role == "Help1" or role == "Help2") and cfg.HopSettings.SyncHelpJobId and not hopBusy then
            local sync = ReadSyncJob()
            if sync and sync.placeId == game.PlaceId and sync.jobId and sync.jobId ~= game.JobId and os.clock() - lastHopTick > (cfg.HopSettings.HopCooldown or 12) then
                lastHopTick = os.clock()
                pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, sync.jobId, LocalPlayer) end)
            end
        end
    end
end)
