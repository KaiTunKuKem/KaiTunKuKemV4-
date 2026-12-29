-- =========================================================
-- KAITUN AUTO UP V4 - FULL COMPLETE EDITION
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
local TREE_POS = Vector3.new(28608, 14896, -105)

-- Mặc định TẮT toàn bộ chức năng khi mới vào game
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
    GearSequence = {"a", "a", "b", "a", "b"}, -- a = Blue, b = Red (Gear 1..5)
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
        AutoDoneTrial = false, -- Bay 150 lên Cây đại thụ -> ấn NPC lên Trial
        TweenSpeed    = 150,
        AutoResetHelp = false,
        AutoTrainV4   = false,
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
local lastNpcInteractTick = 0
local rollCooldownUntil = 0
local hopBusy = false
local proofCaptured = false
local activeTween = nil
local activeTab = "MAIN" -- MAIN | SCAN | FORM
local visitedJobs = { [game.JobId] = true }
local uiRefs = {}
local toggleRefreshers = {}

local FormState = {
    p1_templeUnlocked = false,
    p1_leverPulled    = false,
    p1_doorOpened     = false,
    p1_threeDiffRaces = false,
    p1_fullMoon       = false,
    p1_allV3Active    = false,
    p1_trialEntered   = false,
    p2_trial1Done     = false,
    p2_pvpWon         = false,
    p2_gotGearOrb     = false,
    p2_placedClock    = false,
    p2_v4Unlocked     = false,
    p3_trialsDone     = 0,
    p3_gearsUnlocked  = 0,
    p3_trainingsDone  = 0,
    p4_allBranches    = false,
    p4_allTrainings   = false,
    p4_fullGear       = false,
    p4_raceChecked    = false,
    p4_proofSaved     = false,
}

local RARITY_ORDER = { "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
local RARITY_MAP = {
    ["kitsune"] = "Mythical", ["dragon"] = "Mythical", ["leopard"] = "Mythical",
    ["dough"] = "Mythical", ["mammoth"] = "Mythical", ["t-rex"] = "Mythical",
    ["trex"] = "Mythical", ["spirit"] = "Mythical", ["control"] = "Mythical",
    ["venom"] = "Mythical", ["shadow"] = "Mythical", ["gas"] = "Mythical",
    ["yeti"] = "Mythical", ["cursed dual katana"] = "Mythical", ["cdk"] = "Mythical",
    ["true triple katana"] = "Mythical", ["ttk"] = "Mythical", ["dark blade"] = "Mythical",
    ["hallow scythe"] = "Mythical", ["soul guitar"] = "Mythical",
    ["buddha"] = "Legendary", ["portal"] = "Legendary", ["rumble"] = "Legendary",
    ["blizzard"] = "Legendary", ["sound"] = "Legendary", ["pain"] = "Legendary",
    ["phoenix"] = "Legendary", ["love"] = "Legendary", ["spider"] = "Legendary",
    ["quake"] = "Legendary", ["magma"] = "Legendary", ["light"] = "Legendary",
    ["tushita"] = "Legendary", ["yama"] = "Legendary", ["buddy sword"] = "Legendary",
    ["midnight blade"] = "Legendary", ["spikey trident"] = "Legendary",
    ["kabucha"] = "Legendary", ["bizarre rifle"] = "Legendary", ["acidum rifle"] = "Legendary",
    ["venom bow"] = "Legendary", ["serpent bow"] = "Legendary",
    ["ice"] = "Rare", ["sand"] = "Rare", ["dark"] = "Rare", ["diamond"] = "Rare",
    ["rubber"] = "Rare", ["barrier"] = "Rare", ["ghost"] = "Rare",
    ["dragon trident"] = "Rare", ["bisento"] = "Rare", ["pole"] = "Rare",
    ["bazooka"] = "Rare", ["cannon"] = "Rare",
    ["flame"] = "Uncommon", ["falcon"] = "Uncommon", ["revive"] = "Uncommon",
    ["dual katana"] = "Uncommon", ["pipe"] = "Uncommon", ["flintlock"] = "Uncommon",
    ["refined flintlock"] = "Uncommon", ["slingshot"] = "Uncommon",
}

-- Xóa GUI cũ nếu còn chạy chồng
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, name in ipairs({
            "KaitunV4HUD", "KaitunV4PosterMenu", "KaitunV4PosterUI",
            "KaitunV4ToggleMenu", "KaitunV4CompactUI", "KaitunV4RealUI",
            "KaitunV4LiveUI", "KaitunV4FormUI", "KaitunV4TrailUI",
            "KaitunV4TweenUI", "KaitunV4AllInOneUI"
        }) do
            local old = pg:FindFirstChild(name)
            if old then old:Destroy() end
        end
    end
end)

-- =========================================================
-- TIỆN ÍCH & REMOTE
-- =========================================================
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

-- =========================================================
-- ĐỒNG BỘ JOBID CHO 3 ACC
-- =========================================================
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
-- BAY CHẬM TWEEN 150 LÊN CÂY ĐẠI THỤ -> ẤN NPC LÊN TRIAL
-- =========================================================
local function StopTween()
    if activeTween then
        pcall(function() activeTween:Cancel() end)
        activeTween = nil
    end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        local bv = hrp:FindFirstChild("KaitunV4Hover")
        if bv then bv:Destroy() end
    end
end

local function FlyToPosition(targetPos)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    local dist = (hrp.Position - targetPos).Magnitude
    if dist <= 6 then
        StopTween()
        return true
    end

    local speed = tonumber(cfg.TrialSettings.TweenSpeed) or 150
    local duration = math.max(0.1, dist / speed)

    if activeTween then
        pcall(function() activeTween:Cancel() end)
        activeTween = nil
    end

    local bv = hrp:FindFirstChild("KaitunV4Hover") or Instance.new("BodyVelocity")
    bv.Name = "KaitunV4Hover"
    bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
    bv.Velocity = Vector3.new(0, 0, 0)
    bv.Parent = hrp

    activeTween = TweenService:Create(
        hrp,
        TweenInfo.new(duration, Enum.EasingStyle.Linear),
        { CFrame = CFrame.new(targetPos) }
    )
    activeTween:Play()
    return false
end

local function FindTreeTrialNPC()
    local roots = {
        workspace:FindFirstChild("NPCs"),
        workspace:FindFirstChild("Map"),
        workspace,
    }
    local keywords = { "ancient", "clock", "temple", "trial", "race", "tree" }
    local bestObj, bestDist = nil, 220

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local refPos = hrp and hrp.Position or TREE_POS

    for _, root in ipairs(roots) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                local low = string.lower(obj.Name)
                local matched = false
                for _, kw in ipairs(keywords) do
                    if string.find(low, kw, 1, true) then
                        matched = true
                        break
                    end
                end
                if matched then
                    local part = nil
                    if obj:IsA("BasePart") then
                        part = obj
                    elseif obj:IsA("Model") then
                        part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
                    end
                    if part then
                        local d = (part.Position - refPos).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestObj = { instance = obj, part = part }
                        end
                    end
                end
            end
        end
    end
    return bestObj
end

local function InteractTrialNPC(npcInfo)
    if not npcInfo or not npcInfo.part then return false end
    local now = os.clock()
    if now - lastNpcInteractTick < 2.2 then return false end
    lastNpcInteractTick = now

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and (hrp.Position - npcInfo.part.Position).Magnitude > 10 then
        FlyToPosition(npcInfo.part.Position + Vector3.new(0, 0, 5))
        return false
    end

    local prompt = npcInfo.instance:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        pcall(function()
            if type(fireproximityprompt) == "function" then
                fireproximityprompt(prompt)
            else
                prompt:InputHoldBegin()
                task.wait(0.15)
                prompt:InputHoldEnd()
            end
        end)
        return true
    end

    local click = npcInfo.instance:FindFirstChildWhichIsA("ClickDetector", true)
    if click then
        pcall(function()
            if type(fireclickdetector) == "function" then
                fireclickdetector(click)
            end
        end)
        return true
    end

    pcall(function()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(640, 360)
        VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, true, game, 1)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, false, game, 1)
    end)
    pcall(function()
        InvokeCommF("RaceTrial", "Enter")
        InvokeCommF("UpgradeRace", "Enter")
    end)
    return true
end

local function RunAutoTrialFly()
    local role = GetRole()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp then return end

    local inTrial = hrp.Position.Y > 2500
    if (role == "Help1" or role == "Help2") and inTrial and cfg.TrialSettings.AutoResetHelp then
        StopTween()
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            task.wait(1.5)
            hum.Health = 0
        end
        return
    end

    if role ~= "MainUpGear" or not cfg.TrialSettings.AutoDoneTrial then
        StopTween()
        return
    end

    local race = GetPlayerRace(LocalPlayer)
    if inTrial then
        StopTween()
        SetStatus("Đang trong Trial (" .. race .. ")")
        local idx = math.clamp(FormState.p3_gearsUnlocked + 1, 1, 5)
        local seq = cfg.GearSequence or {"a", "a", "b", "a", "b"}
        local slot = (seq[idx] == "b") and "Red" or "Blue"
        pcall(function() InvokeCommF("UpgradeRace", "Buy", slot) end)
        return
    end

    -- Chặng 1: Bay chậm 150 lên Cây đại thụ
    if (hrp.Position - TREE_POS).Magnitude > 65 then
        SetStatus("Bay 150 -> Cây đại thụ...")
        FlyToPosition(TREE_POS)
        return
    end

    -- Chặng 2: Đã lên Cây đại thụ -> ấn NPC lên chỗ Trial
    local npcInfo = FindTreeTrialNPC()
    if npcInfo then
        SetStatus("Đã lên cây -> ấn NPC: " .. npcInfo.instance.Name)
        InteractTrialNPC(npcInfo)
    else
        SetStatus("Đã lên cây -> chờ NPC Trial (" .. race .. ")")
    end
end

-- =========================================================
-- CHECK KHO ĐỒ BLOX FRUITS (KHÔNG QUÉT BALO / NHÂN VẬT)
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

local function ScanBloxFruitsStorageOnly()
    local filter = cfg.Scanner.RarityFilter or "All"
    local swords, guns, fruits = {}, {}, {}
    local seenS, seenG, seenF = {}, {}, {}

    local function addItem(list, seen, rawName, rarity, count)
        local n = Trim(rawName)
        if n == "" then return end
        local rar = DetectRarity(n, rarity)
        if filter ~= "All" and rar ~= filter then return end
        local key = string.lower(n)
        if seen[key] then return end
        seen[key] = true
        local cnt = tonumber(count) or 1
        local label = cnt > 1 and (n .. " x" .. cnt) or n
        table.insert(list, filter == "All" and (label .. " [" .. rar .. "]") or label)
    end

    local inv = InvokeCommF("getInventory")
    if type(inv) == "table" then
        for key, item in pairs(inv) do
            if type(item) == "table" then
                local iName = item.Name or item.name or key
                local iType = string.lower(tostring(item.Type or item.type or ""))
                local iRar  = item.Rarity or item.rarity or ""
                local iCnt  = item.Count or item.count or 1

                if string.find(iType, "sword", 1, true) then
                    addItem(swords, seenS, iName, iRar, iCnt)
                elseif string.find(iType, "gun", 1, true) or string.find(iType, "rifle", 1, true) or string.find(iType, "bow", 1, true) then
                    addItem(guns, seenG, iName, iRar, iCnt)
                elseif string.find(iType, "fruit", 1, true) then
                    addItem(fruits, seenF, iName, iRar, iCnt)
                end
            end
        end
    end

    local fruitBag = InvokeCommF("getFruitInventory") or InvokeCommF("GetFruits")
    if type(fruitBag) == "table" then
        for _, f in pairs(fruitBag) do
            if type(f) == "table" and (f.Name or f.name) then
                addItem(fruits, seenF, f.Name or f.name, f.Rarity or "", f.Count or f.count or 1)
            end
        end
    end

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

    if curRace ~= "Unknown" then
        if raceVer == -2 or curTier > 0 then addRace(v3List, seenV3, curRace, nil) end
        if curTier > 0 then addRace(v4List, seenV4, curRace, "(T" .. curTier .. ")") end
    end

    table.sort(swords)
    table.sort(guns)
    table.sort(fruits)
    table.sort(v3List)
    table.sort(v4List)

    return table.concat({
        string.format("• Tộc V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Không có"),
        string.format("• Tộc V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Không có"),
        string.format("• Kiếm kho [%s] (%d): %s", filter, #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
        string.format("• Súng kho [%s] (%d): %s", filter, #guns, #guns > 0 and table.concat(guns, ", ") or "Trống"),
        string.format("• Trái kho [%s] (%d): %s", filter, #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- HOP SERVER THẬT, FRUIT ROLL/STORE & TELEPORT CỔNG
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

TeleportService.TeleportInitFailed:Connect(function()
    hopBusy = false
    lastHopTick = 0
    task.wait(2)
    if GetRole() == "MainUpGear" and (cfg.HopSettings.AutoHopFullMoon or cfg.HopSettings.AutoHopMirage) then
        HopServerReal("RETRY")
    end
end)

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
    local stored = cfg.Misc.AutoStoreFruit and StoreAllFruitsReal() or 0
    SetStatus(stored > 0 and ("Roll OK · Cất " .. stored .. " trái") or "Đã gửi Roll trái")
    return true
end

local function TeleportGate(target)
    local posMap = {
        Tiki    = Vector3.new(-16547, 55, 1052),
        Hydra   = Vector3.new(5746, 611, -276),
        Mission = Vector3.new(-16218, 9, 439),
    }
    local pos = posMap[target]
    if not pos then return end
    StopTween()
    pcall(function() InvokeCommF("requestEntrance", pos) end)
    task.wait(0.25)
    pcall(function()
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then hrp.CFrame = CFrame.new(pos) end
    end)
    SetStatus("TP -> " .. target)
end

-- =========================================================
-- FORM BÀN GIAO & CHECKLIST 5 PHẦN
-- =========================================================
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

    local templeDoor = InvokeCommF("CheckTempleDoor")
    FormState.p1_templeUnlocked = (templeDoor == true)
    FormState.p1_leverPulled = FormState.p1_templeUnlocked
    FormState.p1_doorOpened = FormState.p1_templeUnlocked

    local targets = { cfg.Accounts.MainUpGear, cfg.Accounts.Help1, cfg.Accounts.Help2 }
    local races, rCount = {}, 0
    for _, uname in ipairs(targets) do
        local p = Players:FindFirstChild(uname)
        if p then
            local r = GetPlayerRace(p)
            if r ~= "Unknown" and not races[r] then
                races[r] = true
                rCount = rCount + 1
            end
        end
    end
    FormState.p1_threeDiffRaces = (rCount >= 3)
    FormState.p1_fullMoon = GetMoonStatus()

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and hrp.Position.Y > 2500 then
        FormState.p1_allV3Active = true
        FormState.p1_trialEntered = true
    end

    local v4Data = InvokeCommF("UpgradeRace", "Check")
    local tier = (type(v4Data) == "table") and (tonumber(v4Data.Tier or v4Data.Completed or 0) or 0) or 0
    local train = (type(v4Data) == "table") and (tonumber(v4Data.Training or v4Data.Trainings or tier) or tier) or tier

    if tier >= 1 then
        FormState.p2_trial1Done = true
        FormState.p2_pvpWon = true
        FormState.p2_gotGearOrb = true
        FormState.p2_placedClock = true
        FormState.p2_v4Unlocked = true
    end

    local gearLvl = math.clamp(tier - 1, 0, 5)
    local trainLvl = math.clamp(train - 1, 0, 5)
    FormState.p3_trialsDone = math.max(FormState.p3_trialsDone, gearLvl)
    FormState.p3_gearsUnlocked = math.max(FormState.p3_gearsUnlocked, gearLvl)
    FormState.p3_trainingsDone = math.max(FormState.p3_trainingsDone, trainLvl)

    FormState.p4_allBranches = (FormState.p3_gearsUnlocked >= 5)
    FormState.p4_allTrainings = (FormState.p3_trainingsDone >= 5)
    FormState.p4_fullGear = FormState.p4_allBranches and FormState.p4_allTrainings
    FormState.p4_raceChecked = true

    if FormState.p4_fullGear and not proofCaptured then
        proofCaptured = true
        FormState.p4_proofSaved = true
        cfg.Handover.Status = "Hoàn thành Full Gear"
        SaveProofAndCopy(BuildFormText())
    end
end

-- =========================================================
-- GIAO DIỆN MENU NHỎ GỌN (3 TAB: CHỨC NĂNG | KHO & TỘC | FORM)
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
    local C_BLUE_G, C_RED_G = Color3.fromRGB(65, 195, 255), Color3.fromRGB(255, 85, 95)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4AllInOneUI"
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
    bg.Size = UDim2.new(0, 560, 0, 340)
    bg.Position = UDim2.new(0.5, -280, 0.5, -170)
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
        scale.Scale = math.clamp(math.min((vp.X - 18) / 560, (vp.Y - 18) / 340), 0.45, 1.0)
    end
    fit()
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)

    local dragBar = Instance.new("Frame"); dragBar.Size = UDim2.new(1, 0, 0, 50); dragBar.BackgroundTransparency = 1; dragBar.Parent = bg
    EnableDrag(bg, dragBar)

    local function setVis(vis)
        bg.Visible = vis
        TweenService:Create(dk, TweenInfo.new(0.15), {
            Position = vis and UDim2.new(1, -22, 0.5, -9) or UDim2.new(0, 4, 0.5, -9),
            BackgroundColor3 = vis and C_ON or C_OFF,
        }):Play()
    end
    dock.MouseButton1Click:Connect(function() setVis(not bg.Visible) end)

    local title = Instance.new("TextLabel"); title.Size = UDim2.new(0, 240, 0, 22); title.Position = UDim2.new(0, 12, 0, 7); title.BackgroundTransparency = 1; title.TextColor3 = C_GOLD; title.Font = Enum.Font.GothamBlack; title.TextSize = 17; title.TextXAlignment = Enum.TextXAlignment.Left; title.Text = "KAITUN AUTO UP V4"; title.Parent = bg
    local upTag = Instance.new("TextLabel"); upTag.Size = UDim2.new(0, 320, 0, 15); upTag.Position = UDim2.new(0, 12, 0, 29); upTag.BackgroundTransparency = 1; upTag.TextColor3 = C_MUTE; upTag.Font = Enum.Font.GothamBold; upTag.TextSize = 9; upTag.TextXAlignment = Enum.TextXAlignment.Left; upTag.Text = "UpGear: " .. tostring(cfg.Accounts.MainUpGear); upTag.Parent = bg
    uiRefs.upGearTag = upTag

    local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.new(0, 22, 0, 22); closeBtn.Position = UDim2.new(1, -30, 0, 9); closeBtn.BackgroundColor3 = C_ROW; closeBtn.TextColor3 = C_GOLD; closeBtn.Font = Enum.Font.GothamBlack; closeBtn.TextSize = 11; closeBtn.Text = "✕"; closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() setVis(false) end)

    -- Thanh chọn Tab (Chức năng | Kho & Tộc | Form V4)
    local tabBar = Instance.new("Frame"); tabBar.Size = UDim2.new(0, 240, 0, 22); tabBar.Position = UDim2.new(1, -276, 0, 9); tabBar.BackgroundTransparency = 1; tabBar.Parent = bg
    local tabButtons = {}
    local tabPages = {}

    local function switchTab(key)
        activeTab = key
        for k, page in pairs(tabPages) do page.Visible = (k == key) end
        for k, btn in pairs(tabButtons) do
            btn.BackgroundColor3 = (k == key) and C_GOLD or C_ROW
            btn.TextColor3 = (k == key) and C_BG or C_GOLD
        end
    end

    local function makeTabBtn(key, label, xs)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0.33, -3, 1, 0)
        b.Position = UDim2.new(xs, 0, 0, 0)
        b.BackgroundColor3 = C_ROW
        b.TextColor3 = C_GOLD
        b.Font = Enum.Font.GothamBlack
        b.TextSize = 9
        b.Text = label
        b.Parent = tabBar
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
        b.MouseButton1Click:Connect(function() switchTab(key) end)
        tabButtons[key] = b
    end
    makeTabBtn("MAIN", "CHỨC NĂNG", 0)
    makeTabBtn("SCAN", "KHO & TỘC", 0.335)
    makeTabBtn("FORM", "FORM P1-P5", 0.67)

    local function makePage(key)
        local f = Instance.new("Frame")
        f.Size = UDim2.new(1, -24, 0, 252)
        f.Position = UDim2.new(0, 12, 0, 50)
        f.BackgroundTransparency = 1
        f.Visible = false
        f.Parent = bg
        tabPages[key] = f
        return f
    end

    local pageMain = makePage("MAIN")
    local pageScan = makePage("SCAN")
    local pageForm = makePage("FORM")

    local function makeCol(parent, x, w)
        local col = Instance.new("ScrollingFrame")
        col.Size = UDim2.new(0, w, 1, 0)
        col.Position = UDim2.new(0, x, 0, 0)
        col.BackgroundTransparency = 1
        col.ScrollBarThickness = 2
        col.ScrollBarImageColor3 = C_GOLD
        col.CanvasSize = UDim2.new(0, 0, 0, 0)
        col.AutomaticCanvasSize = Enum.AutomaticSize.Y
        col.Parent = parent
        local l = Instance.new("UIListLayout"); l.Padding = UDim.new(0, 3); l.Parent = col
        return col
    end

    -- ================= TAB 1: CHỨC NĂNG =================
    local mLeft, mRight = makeCol(pageMain, 0, 262), makeCol(pageMain, 270, 266)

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
        track.MouseButton1Click:Connect(function()
            setter(not getter())
            if not cfg.TrialSettings.AutoDoneTrial then StopTween() end
            refresh(false)
        end)
    end

    local function addInput(parent, label, placeholder, getter, setter)
        local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 23); row.BackgroundColor3 = C_ROW; row.BorderSizePixel = 0; row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        local t = Instance.new("TextLabel"); t.Size = UDim2.new(0.36, -6, 1, 0); t.Position = UDim2.new(0, 8, 0, 0); t.BackgroundTransparency = 1; t.TextColor3 = C_WHITE; t.Font = Enum.Font.GothamBold; t.TextSize = 9; t.TextXAlignment = Enum.TextXAlignment.Left; t.Text = label; t.Parent = row
        local box = Instance.new("TextBox"); box.Size = UDim2.new(0.62, -6, 0, 17); box.Position = UDim2.new(0.38, 0, 0.5, -8); box.BackgroundColor3 = C_BG; box.TextColor3 = C_GOLD; box.PlaceholderText = placeholder; box.Font = Enum.Font.GothamBold; box.TextSize = 9; box.ClearTextOnFocus = false; box.Text = tostring(getter() or ""); box.Parent = row
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)
        box.FocusLost:Connect(function()
            local val = Trim(box.Text)
            if val ~= "" then setter(val) else box.Text = tostring(getter() or "") end
        end)
    end

    addSwitch(mLeft, "Auto Trial (Bay 150 Cây -> Ấn NPC)", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addSwitch(mLeft, "Auto Reset Help (Nhường PvP)", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addSwitch(mLeft, "Auto Train V4 (Bật Y)", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addSwitch(mLeft, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addSwitch(mLeft, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addSwitch(mLeft, "Sync JobId Help", function() return cfg.HopSettings.SyncHelpJobId end, function(v) cfg.HopSettings.SyncHelpJobId = v end)
    addSwitch(mLeft, "Auto Random Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v end)
    addSwitch(mLeft, "Auto Store Fruit", function() return cfg.Misc.AutoStoreFruit end, function(v) cfg.Misc.AutoStoreFruit = v end)

    -- Hành động nhanh + Gear 1..5 + Accounts
    local actRow = Instance.new("Frame"); actRow.Size = UDim2.new(1, 0, 0, 24); actRow.BackgroundTransparency = 1; actRow.Parent = mRight
    local hopBtn = Instance.new("TextButton"); hopBtn.Size = UDim2.new(0.5, -2, 1, 0); hopBtn.BackgroundColor3 = C_GOLD; hopBtn.TextColor3 = C_BG; hopBtn.Font = Enum.Font.GothamBlack; hopBtn.TextSize = 9; hopBtn.Text = "HOP NGAY"; hopBtn.Parent = actRow
    Instance.new("UICorner", hopBtn).CornerRadius = UDim.new(0, 4)
    hopBtn.MouseButton1Click:Connect(function() task.spawn(function() HopServerReal("MANUAL") end) end)

    local rollBtn = Instance.new("TextButton"); rollBtn.Size = UDim2.new(0.5, -2, 1, 0); rollBtn.Position = UDim2.new(0.5, 2, 0, 0); rollBtn.BackgroundColor3 = C_ROW; rollBtn.TextColor3 = C_GOLD; rollBtn.Font = Enum.Font.GothamBlack; rollBtn.TextSize = 9; rollBtn.Text = "ROLL + STORE"; rollBtn.Parent = actRow
    Instance.new("UICorner", rollBtn).CornerRadius = UDim.new(0, 4)
    local rs = Instance.new("UIStroke"); rs.Color = C_AMBER; rs.Thickness = 1; rs.Parent = rollBtn
    rollBtn.MouseButton1Click:Connect(function() task.spawn(function() RollFruitReal() end) end)

    local tpRow = Instance.new("Frame"); tpRow.Size = UDim2.new(1, 0, 0, 22); tpRow.BackgroundTransparency = 1; tpRow.Parent = mRight
    local function makeTp(txt, xs, ws, tgt)
        local b = Instance.new("TextButton"); b.Size = UDim2.new(ws, -2, 1, 0); b.Position = UDim2.new(xs, 0, 0, 0); b.BackgroundColor3 = C_ROW_INFO; b.TextColor3 = C_GOLD; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = txt; b.Parent = tpRow
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
        b.MouseButton1Click:Connect(function() TeleportGate(tgt) end)
    end
    makeTp("TP Tiki", 0, 0.34, "Tiki"); makeTp("TP Hydra", 0.34, 0.33, "Hydra"); makeTp("TP Mission", 0.67, 0.33, "Mission")

    for i = 1, 5 do
        local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 22); row.BackgroundColor3 = C_ROW; row.BorderSizePixel = 0; row.Parent = mRight
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        local t = Instance.new("TextLabel"); t.Size = UDim2.new(0.55, -8, 1, 0); t.Position = UDim2.new(0, 8, 0, 0); t.BackgroundTransparency = 1; t.TextColor3 = C_WHITE; t.Font = Enum.Font.GothamBold; t.TextSize = 9; t.TextXAlignment = Enum.TextXAlignment.Left; t.Text = "Gear " .. i; t.Parent = row
        local btn = Instance.new("TextButton"); btn.Size = UDim2.new(0, 74, 0, 16); btn.Position = UDim2.new(1, -80, 0.5, -8); btn.BackgroundColor3 = C_ROW_INFO; btn.Font = Enum.Font.GothamBlack; btn.TextSize = 8; btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
        local function refG()
            local isRed = (cfg.GearSequence[i] == "b")
            btn.Text = isRed and "RED (Đỏ)" or "BLUE (Xanh)"
            btn.TextColor3 = isRed and C_RED_G or C_BLUE_G
        end
        refG(); table.insert(toggleRefreshers, refG)
        btn.MouseButton1Click:Connect(function() cfg.GearSequence[i] = (cfg.GearSequence[i] == "b") and "a" or "b"; refG() end)
    end

    addInput(mRight, "UpGear", "MainUpGear", function() return cfg.Accounts.MainUpGear end, function(v) cfg.Accounts.MainUpGear = v end)
    addInput(mRight, "Help 1", "Help1", function() return cfg.Accounts.Help1 end, function(v) cfg.Accounts.Help1 = v end)
    addInput(mRight, "Help 2", "Help2", function() return cfg.Accounts.Help2 end, function(v) cfg.Accounts.Help2 = v end)

    -- ================= TAB 2: KHO ĐỒ & TỘC V3/V4 =================
    local topScan = Instance.new("Frame"); topScan.Size = UDim2.new(1, 0, 0, 24); topScan.Position = UDim2.new(0, 0, 0, 0); topScan.BackgroundTransparency = 1; topScan.Parent = pageScan
    local filterBtn = Instance.new("TextButton"); filterBtn.Size = UDim2.new(0.5, -3, 1, 0); filterBtn.BackgroundColor3 = C_ROW; filterBtn.TextColor3 = C_GOLD; filterBtn.Font = Enum.Font.GothamBlack; filterBtn.TextSize = 9; filterBtn.Text = "Lọc kho đồ: " .. cfg.Scanner.RarityFilter; filterBtn.Parent = topScan
    Instance.new("UICorner", filterBtn).CornerRadius = UDim.new(0, 4)

    local rescanBtn = Instance.new("TextButton"); rescanBtn.Size = UDim2.new(0.5, -3, 1, 0); rescanBtn.Position = UDim2.new(0.5, 3, 0, 0); rescanBtn.BackgroundColor3 = C_GOLD; rescanBtn.TextColor3 = C_BG; rescanBtn.Font = Enum.Font.GothamBlack; rescanBtn.TextSize = 9; rescanBtn.Text = "QUÉT KHO ĐỒ BLOX FRUITS"; rescanBtn.Parent = topScan
    Instance.new("UICorner", rescanBtn).CornerRadius = UDim.new(0, 4)

    local scanBox = Instance.new("Frame"); scanBox.Size = UDim2.new(1, 0, 0, 222); scanBox.Position = UDim2.new(0, 0, 0, 28); scanBox.BackgroundColor3 = C_ROW_INFO; scanBox.BorderSizePixel = 0; scanBox.Parent = pageScan
    Instance.new("UICorner", scanBox).CornerRadius = UDim.new(0, 5)
    local scanScroll = Instance.new("ScrollingFrame"); scanScroll.Size = UDim2.new(1, -10, 1, -8); scanScroll.Position = UDim2.new(0, 5, 0, 4); scanScroll.BackgroundTransparency = 1; scanScroll.ScrollBarThickness = 2; scanScroll.ScrollBarImageColor3 = C_GOLD; scanScroll.CanvasSize = UDim2.new(0, 0, 0, 0); scanScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scanScroll.Parent = scanBox
    local scanLbl = Instance.new("TextLabel"); scanLbl.Size = UDim2.new(1, -4, 0, 0); scanLbl.AutomaticSize = Enum.AutomaticSize.Y; scanLbl.BackgroundTransparency = 1; scanLbl.TextColor3 = C_WHITE; scanLbl.Font = Enum.Font.GothamMedium; scanLbl.TextSize = 10; scanLbl.TextXAlignment = Enum.TextXAlignment.Left; scanLbl.TextYAlignment = Enum.TextYAlignment.Top; scanLbl.TextWrapped = true; scanLbl.Text = "Đang quét kho Blox Fruits..."; scanLbl.Parent = scanScroll
    uiRefs.scanLbl = scanLbl

    local function refreshScan()
        task.spawn(function() scanLbl.Text = ScanBloxFruitsStorageOnly() end)
    end
    local filters = { "All", "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
    local fIdx = 2
    filterBtn.MouseButton1Click:Connect(function()
        fIdx = (fIdx % #filters) + 1
        cfg.Scanner.RarityFilter = filters[fIdx]
        filterBtn.Text = "Lọc kho đồ: " .. cfg.Scanner.RarityFilter
        refreshScan()
    end)
    rescanBtn.MouseButton1Click:Connect(refreshScan)

    -- ================= TAB 3: FORM P1 - P5 =================
    local fLeft, fRight = makeCol(pageForm, 0, 220), makeCol(pageForm, 228, 308)
    addInput(fLeft, "Khách", "Tên khách", function() return cfg.Handover.CustomerName end, function(v) cfg.Handover.CustomerName = v end)
    addInput(fLeft, "Tài khoản", "Tên acc", function() return cfg.Handover.AccountName end, function(v) cfg.Handover.AccountName = v end)
    addInput(fLeft, "Giá cày", "VD: 50k", function() return cfg.Handover.Price end, function(v) cfg.Handover.Price = v end)
    addInput(fLeft, "Người cày", "Tên người cày", function() return cfg.Handover.BoosterName end, function(v) cfg.Handover.BoosterName = v end)

    local copyFormBtn = Instance.new("TextButton"); copyFormBtn.Size = UDim2.new(1, 0, 0, 26); copyFormBtn.BackgroundColor3 = C_GOLD; copyFormBtn.TextColor3 = C_BG; copyFormBtn.Font = Enum.Font.GothamBlack; copyFormBtn.TextSize = 9; copyFormBtn.Text = "COPY & LƯU FORM BÀN GIAO"; copyFormBtn.Parent = fLeft
    Instance.new("UICorner", copyFormBtn).CornerRadius = UDim.new(0, 4)
    copyFormBtn.MouseButton1Click:Connect(function()
        SaveProofAndCopy(BuildFormText())
        SetStatus("Đã copy & lưu Form bàn giao!")
    end)

    local formBox = Instance.new("Frame"); formBox.Size = UDim2.new(1, 0, 0, 248); formBox.BackgroundColor3 = C_ROW_INFO; formBox.BorderSizePixel = 0; formBox.Parent = fRight
    Instance.new("UICorner", formBox).CornerRadius = UDim.new(0, 5)
    local formScroll = Instance.new("ScrollingFrame"); formScroll.Size = UDim2.new(1, -8, 1, -6); formScroll.Position = UDim2.new(0, 4, 0, 3); formScroll.BackgroundTransparency = 1; formScroll.ScrollBarThickness = 2; formScroll.ScrollBarImageColor3 = C_GOLD; formScroll.CanvasSize = UDim2.new(0, 0, 0, 0); formScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; formScroll.Parent = formBox
    local formLbl = Instance.new("TextLabel"); formLbl.Size = UDim2.new(1, -4, 0, 0); formLbl.AutomaticSize = Enum.AutomaticSize.Y; formLbl.BackgroundTransparency = 1; formLbl.TextColor3 = C_WHITE; for
