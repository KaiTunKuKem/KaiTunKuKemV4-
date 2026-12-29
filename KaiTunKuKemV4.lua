-- =========================================================
-- KAITUN AUTO UP V4 - FIX RUN + AUTO SAVE CONFIG + KUKEM KEY
-- =========================================================
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

task.spawn(function()
    pcall(function()
        if not game:IsLoaded() then
            game.Loaded:Wait()
        end
    end)
end)
task.wait(1)

local StartTime = os.clock()
local SYNC_FILE = "kaitun_v4_sync.json"
local CONFIG_FILE = "kaitun_v4_config_" .. tostring(LocalPlayer.UserId or LocalPlayer.Name) .. ".json"
local TREE_POS = Vector3.new(28608, 14896, -105)

-- =========================================================
-- CẤU HÌNH MẶC ĐỊNH + DEEP MERGE + AUTO SAVE
-- =========================================================
local DefaultConfig = {
    KuKem = {
        RequireKey   = false, -- Đặt true nếu muốn ép nhập key trước khi mở menu
        Key          = "",
        Verified     = false,
        VerifiedAt   = 0,
        GetKeyUrl    = "https://kukem.key/get",
        VerifyUrl    = "", -- Tùy chọn API kiểm tra key (để trống = kiểm tra offline/định dạng)
    },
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
        AutoDoneTrial = false,
        TweenSpeed    = 150,
        AutoResetHelp = false,
        AutoTrainV4   = false,
    },
    Scanner = {
        RarityFilter = "Mythical",
    },
    Misc = {
        AutoSaveConfig  = true,
        AutoRandomFruit = false,
        AutoStoreFruit  = false,
        RollInterval    = 25,
    },
}

local function DeepMerge(dst, src)
    if type(src) ~= "table" then return dst end
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            DeepMerge(dst[k], v)
        else
            dst[k] = v
        end
    end
    return dst
end

local function CloneTable(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = type(v) == "table" and CloneTable(v) or v
    end
    return out
end

local function SafeReadFile(path)
    if type(isfile) == "function" and type(readfile) == "function" then
        local ok, res = pcall(function()
            if isfile(path) then return readfile(path) end
            return nil
        end)
        if ok and type(res) == "string" and #res > 0 then return res end
    end
    return nil
end

local function SafeWriteFile(path, content)
    if type(writefile) == "function" then
        return pcall(function() writefile(path, content) end)
    end
    return false
end

local cfg = CloneTable(DefaultConfig)
do
    local raw = SafeReadFile(CONFIG_FILE)
    if raw then
        local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok and type(dec) == "table" then
            DeepMerge(cfg, dec)
        end
    elseif type(getgenv().V4SavedConfig) == "table" then
        DeepMerge(cfg, getgenv().V4SavedConfig)
    end
    if type(getgenv().V4Config) == "table" then
        DeepMerge(cfg, getgenv().V4Config)
    end
    getgenv().V4Config = cfg
end

local lastSaveTick = 0
local uiRefs = {}

local function SetStatus(msg)
    if uiRefs.status then
        pcall(function() uiRefs.status.Text = tostring(msg) end)
    end
end

local function SaveConfigNow(force)
    if not force and not cfg.Misc.AutoSaveConfig then return false end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(cfg) end)
    if not ok or not encoded then return false end
    getgenv().V4SavedConfig = CloneTable(cfg)
    local wrote = SafeWriteFile(CONFIG_FILE, encoded)
    lastSaveTick = os.clock()
    if force then
        SetStatus(wrote and ("Đã lưu config -> " .. CONFIG_FILE) or "Đã lưu config (RAM)")
    end
    return true
end

local function MarkDirty()
    if cfg.Misc.AutoSaveConfig and (os.clock() - lastSaveTick >= 1.5) then
        SaveConfigNow(false)
    end
end

-- =========================================================
-- TIỆN ÍCH & KUKEM KEY REDEEM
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

local function GetPlayerRace(plr)
    local d = plr and plr:FindFirstChild("Data")
    local r = d and d:FindFirstChild("Race")
    return r and tostring(r.Value) or "Unknown"
end

local function SetClipboardSafe(txt)
    local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
    if type(clip) == "function" then
        return pcall(function() clip(tostring(txt)) end)
    end
    return false
end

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

local function RedeemKuKemKey(inputKey)
    local key = Trim(inputKey)
    if key == "" then
        return false, "Vui lòng nhập key KuKem."
    end

    local verifyUrl = Trim(cfg.KuKem.VerifyUrl)
    if verifyUrl ~= "" then
        local sep = string.find(verifyUrl, "?", 1, true) and "&" or "?"
        local raw = HttpGetSafe(verifyUrl .. sep .. "key=" .. HttpService:UrlEncode(key))
        if raw then
            local low = string.lower(raw)
            if string.find(low, "valid", 1, true) or string.find(low, "success", 1, true) or string.find(low, "true", 1, true) then
                cfg.KuKem.Key = key
                cfg.KuKem.Verified = true
                cfg.KuKem.VerifiedAt = os.time()
                SaveConfigNow(true)
                return true, "Redeem KuKem thành công (API)."
            end
            return false, "Key KuKem không hợp lệ hoặc đã hết hạn."
        end
    end

    -- Kiểm tra định dạng offline khi chưa cấu hình VerifyUrl
    local upper = string.upper(key)
    local validFormat = (#key >= 8) and (
        string.find(upper, "KUKEM", 1, true) ~= nil
        or string.match(key, "^[%w%-_]+$") ~= nil
    )
    if not validFormat then
        return false, "Sai định dạng key KuKem (tối thiểu 8 ký tự)."
    end

    cfg.KuKem.Key = key
    cfg.KuKem.Verified = true
    cfg.KuKem.VerifiedAt = os.time()
    SaveConfigNow(true)
    return true, "Đã kích hoạt key KuKem."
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
    SafeWriteFile(SYNC_FILE, HttpService:JSONEncode(getgenv().V4SyncJob))
end

local function ReadSyncJob()
    local raw = SafeReadFile(SYNC_FILE)
    if raw then
        local okJ, dec = pcall(function() return HttpService:JSONDecode(raw) end)
        if okJ and type(dec) == "table" and dec.jobId then return dec end
    end
    return getgenv().V4SyncJob
end

-- =========================================================
-- BAY CHẬM TWEEN 150 LÊN CÂY ĐẠI THỤ -> ẤN NPC LÊN TRIAL
-- =========================================================
local activeTween = nil
local lastNpcInteractTick = 0

local function StopTween()
    if activeTween then
        pcall(function() activeTween:Cancel() end)
        activeTween = nil
    end
    pcall(function()
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local bv = hrp and hrp:FindFirstChild("KaitunV4Hover")
        if bv then bv:Destroy() end
    end)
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

    local speed = math.max(30, tonumber(cfg.TrialSettings.TweenSpeed) or 150)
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

    activeTween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = CFrame.new(targetPos) })
    pcall(function() activeTween:Play() end)
    return false
end

local function FindTreeTrialNPC()
    local roots = { workspace:FindFirstChild("NPCs"), workspace:FindFirstChild("Map"), workspace }
    local keywords = { "ancient", "clock", "temple", "trial", "race", "tree" }
    local bestObj, bestDist = nil, 220
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    local refPos = hrp and hrp.Position or TREE_POS

    for _, root in ipairs(roots) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                local low = string.lower(obj.Name)
                local matched = false
                for _, kw in ipairs(keywords) do
                    if string.find(low, kw, 1, true) then matched = true; break end
                end
                if matched then
                    local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)) or nil)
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
    if os.clock() - lastNpcInteractTick < 2.2 then return false end
    lastNpcInteractTick = os.clock()

    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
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
    if click and type(fireclickdetector) == "function" then
        pcall(function() fireclickdetector(click) end)
        return true
    end

    pcall(function()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(640, 360)
        VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, true, game, 1)
        task.wait(0.05)
        VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, false, game, 1)
    end)
    pcall(function() InvokeCommF("RaceTrial", "Enter") end)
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
            pcall(function() hum.Health = 0 end)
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
        local seq = cfg.GearSequence or {"a", "a", "b", "a", "b"}
        pcall(function() InvokeCommF("UpgradeRace", "Buy", (seq[1] == "b") and "Red" or "Blue") end)
        return
    end

    if (hrp.Position - TREE_POS).Magnitude > 65 then
        SetStatus("Bay 150 -> Cây đại thụ...")
        FlyToPosition(TREE_POS)
        return
    end

    local npcInfo = FindTreeTrialNPC()
    if npcInfo then
        SetStatus("Đã lên cây -> ấn NPC: " .. npcInfo.instance.Name)
        InteractTrialNPC(npcInfo)
    else
        SetStatus("Đã lên cây -> chờ NPC Trial (" .. race .. ")")
    end
end

-- =========================================================
-- SCAN KHO ĐỒ BLOX FRUITS & TỘC V3/V4
-- =========================================================
local RARITY_ORDER = { "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
local RARITY_MAP = {
    ["kitsune"] = "Mythical", ["dragon"] = "Mythical", ["leopard"] = "Mythical", ["dough"] = "Mythical",
    ["mammoth"] = "Mythical", ["t-rex"] = "Mythical", ["spirit"] = "Mythical", ["control"] = "Mythical",
    ["venom"] = "Mythical", ["shadow"] = "Mythical", ["gas"] = "Mythical", ["yeti"] = "Mythical",
    ["cursed dual katana"] = "Mythical", ["cdk"] = "Mythical", ["true triple katana"] = "Mythical",
    ["dark blade"] = "Mythical", ["hallow scythe"] = "Mythical", ["soul guitar"] = "Mythical",
    ["buddha"] = "Legendary", ["portal"] = "Legendary", ["rumble"] = "Legendary", ["blizzard"] = "Legendary",
    ["sound"] = "Legendary", ["phoenix"] = "Legendary", ["love"] = "Legendary", ["spider"] = "Legendary",
    ["quake"] = "Legendary", ["magma"] = "Legendary", ["light"] = "Legendary", ["tushita"] = "Legendary",
    ["yama"] = "Legendary", ["buddy sword"] = "Legendary", ["spikey trident"] = "Legendary",
    ["kabucha"] = "Legendary", ["venom bow"] = "Legendary", ["serpent bow"] = "Legendary",
    ["ice"] = "Rare", ["sand"] = "Rare", ["dark"] = "Rare", ["diamond"] = "Rare", ["rubber"] = "Rare",
    ["dragon trident"] = "Rare", ["bisento"] = "Rare", ["pole"] = "Rare", ["bazooka"] = "Rare",
    ["flame"] = "Uncommon", ["falcon"] = "Uncommon", ["dual katana"] = "Uncommon", ["pipe"] = "Uncommon",
}

local function DetectRarity(name, rawRarity)
    local r = Trim(tostring(rawRarity or ""))
    if r ~= "" then
        for _, orderR in ipairs(RARITY_ORDER) do
            if string.lower(orderR) == string.lower(r) then return orderR end
        end
    end
    local lowN = string.lower(tostring(name or ""))
    for k, rar in pairs(RARITY_MAP) do
        if string.find(lowN, k, 1, true) then return rar end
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
                local iRar = item.Rarity or item.rarity or ""
                local iCnt = item.Count or item.count or 1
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

    table.sort(swords); table.sort(guns); table.sort(fruits); table.sort(v3List); table.sort(v4List)
    return table.concat({
        string.format("• Tộc V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Không có"),
        string.format("• Tộc V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Không có"),
        string.format("• Kiếm kho [%s] (%d): %s", filter, #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
        string.format("• Súng kho [%s] (%d): %s", filter, #guns, #guns > 0 and table.concat(guns, ", ") or "Trống"),
        string.format("• Trái kho [%s] (%d): %s", filter, #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- HOP SERVER & FRUIT ROLL/STORE
-- =========================================================
local lastHopTick, lastRollTick, rollCooldownUntil = 0, 0, 0
local hopBusy = false
local visitedJobs = { [game.JobId] = true }

local function FetchServerPage(cursor)
    local q = (cursor and cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
    local raw = HttpGetSafe(string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s", game.PlaceId, q))
    if not raw then return nil end
    local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
    return ok and type(dec) == "table" and dec or nil
end

local function HopServerReal(reason)
    if hopBusy or (os.clock() - lastHopTick < (cfg.HopSettings.HopCooldown or 12)) then return false end
    hopBusy = true; lastHopTick = os.clock()
    SetStatus("Hop (" .. tostring(reason or "AUTO") .. ")...")
    local candidates, cursor = {}, ""
    for _ = 1, (tonumber(cfg.HopSettings.MaxPages) or 6) do
        local page = FetchServerPage(cursor)
        if not page or type(page.data) ~= "table" then break end
        for _, srv in ipairs(page.data) do
            local id = tostring(srv.id or "")
            local playing = tonumber(srv.playing or 999) or 999
            local maxPlayers = tonumber(srv.maxPlayers or 12) or 12
            if id ~= "" and id ~= game.JobId and not visitedJobs[id] and playing < maxPlayers and playing <= (cfg.HopSettings.MaxPlayers or 5) then
                table.insert(candidates, { id = id, playing = playing })
            end
        end
        if #candidates >= 12 then break end
        cursor = tostring(page.nextPageCursor or "")
        if cursor == "" then break end
    end
    table.sort(candidates, function(a, b) return a.playing < b.playing end)
    for i = 1, math.min(#candidates, 5) do
        local t = candidates[i]
        visitedJobs[t.id] = true; WriteSyncJob(t.id)
        if pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, t.id, LocalPlayer) end) then
            task.wait(cfg.HopSettings.HopDelay or 5)
            hopBusy = false; return true
        end
    end
    hopBusy = false; return false
end

local function StoreAllFruitsReal()
    local stored = 0
    for _, c in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if c then
            for _, tool in ipairs(c:GetChildren()) do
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
        rollCooldownUntil = os.clock() + 300; return false
    end
    task.wait(0.7)
    if cfg.Misc.AutoStoreFruit then StoreAllFruitsReal() end
    return true
end

-- =========================================================
-- GIAO DIỆN + KUKEM KEY REDEEM + AUTO SAVE
-- =========================================================
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, nm in ipairs({ "KaitunV4AllInOneUI", "KaitunV4KuKemUI" }) do
            local old = pg:FindFirstChild(nm)
            if old then old:Destroy() end
        end
    end
end)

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

local function BuildUI()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local C_BG, C_ROW, C_ROW_INFO = Color3.fromRGB(7, 13, 34), Color3.fromRGB(13, 27, 62), Color3.fromRGB(10, 20, 48)
    local C_GOLD, C_AMBER, C_WHITE = Color3.fromRGB(255, 200, 0), Color3.fromRGB(235, 118, 22), Color3.fromRGB(246, 248, 255)
    local C_MUTE, C_ON, C_OFF = Color3.fromRGB(170, 192, 232), Color3.fromRGB(45, 210, 130), Color3.fromRGB(58, 72, 108)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4KuKemUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.Parent = pg

    -- Khung Redeem Key KuKem (chỉ chặn khi RequireKey = true và chưa Verified)
    local keyGate = Instance.new("Frame")
    keyGate.Size = UDim2.new(0, 340, 0, 184)
    keyGate.Position = UDim2.new(0.5, -170, 0.5, -92)
    keyGate.BackgroundColor3 = C_BG
    keyGate.BorderSizePixel = 0
    keyGate.Visible = (cfg.KuKem.RequireKey == true and cfg.KuKem.Verified ~= true)
    keyGate.Parent = gui
    Instance.new("UICorner", keyGate).CornerRadius = UDim.new(0, 8)
    local ks = Instance.new("UIStroke"); ks.Color = C_GOLD; ks.Thickness = 1.4; ks.Parent = keyGate

    local kt = Instance.new("TextLabel"); kt.Size = UDim2.new(1, -20, 0, 26); kt.Position = UDim2.new(0, 10, 0, 10); kt.BackgroundTransparency = 1; kt.TextColor3 = C_GOLD; kt.Font = Enum.Font.GothamBlack; kt.TextSize = 15; kt.Text = "KUKEM KEY REDEEM"; kt.Parent = keyGate
    local kBox = Instance.new("TextBox"); kBox.Size = UDim2.new(1, -24, 0, 32); kBox.Position = UDim2.new(0, 12, 0, 46); kBox.BackgroundColor3 = C_ROW; kBox.TextColor3 = C_WHITE; kBox.PlaceholderText = "Nhập key KuKem (VD: KUKEM-XXXX)"; kBox.Font = Enum.Font.GothamBold; kBox.TextSize = 11; kBox.ClearTextOnFocus = false; kBox.Text = cfg.KuKem.Key or ""; kBox.Parent = keyGate
    Instance.new("UICorner", kBox).CornerRadius = UDim.new(0, 5)
    local kMsg = Instance.new("TextLabel"); kMsg.Size = UDim2.new(1, -24, 0, 22); kMsg.Position = UDim2.new(0, 12, 0, 82); kMsg.BackgroundTransparency = 1; kMsg.TextColor3 = C_MUTE; kMsg.Font = Enum.Font.GothamBold; kMsg.TextSize = 9; kMsg.Text = "Hỗ trợ lưu key tự động qua Auto Save Config"; kMsg.Parent = keyGate

    local redeemBtn = Instance.new("TextButton"); redeemBtn.Size = UDim2.new(0.48, -14, 0, 30); redeemBtn.Position = UDim2.new(0, 12, 0, 112); redeemBtn.BackgroundColor3 = C_GOLD; redeemBtn.TextColor3 = C_BG; redeemBtn.Font = Enum.Font.GothamBlack; redeemBtn.TextSize = 10; redeemBtn.Text = "REDEEM KEY"; redeemBtn.Parent = keyGate
    Instance.new("UICorner", redeemBtn).CornerRadius = UDim.new(0, 5)
    local getKeyBtn = Instance.new("TextButton"); getKeyBtn.Size = UDim2.new(0.48, -14, 0, 30); getKeyBtn.Position = UDim2.new(0.52, 2, 0, 112); getKeyBtn.BackgroundColor3 = C_ROW; getKeyBtn.TextColor3 = C_GOLD; getKeyBtn.Font = Enum.Font.GothamBlack; getKeyBtn.TextSize = 10; getKeyBtn.Text = "COPY LINK KEY"; getKeyBtn.Parent = keyGate
    Instance.new("UICorner", getKeyBtn).CornerRadius = UDim.new(0, 5)
    local skipBtn = Instance.new("TextButton"); skipBtn.Size = UDim2.new(1, -24, 0, 22); skipBtn.Position = UDim2.new(0, 12, 0, 150); skipBtn.BackgroundColor3 = C_ROW_INFO; skipBtn.TextColor3 = C_MUTE; skipBtn.Font = Enum.Font.GothamBold; skipBtn.TextSize = 9; skipBtn.Text = "Mở menu tạm (không khóa)"; skipBtn.Parent = keyGate
    Instance.new("UICorner", skipBtn).CornerRadius = UDim.new(0, 4)

    -- Main Menu
    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(0, 560, 0, 336)
    bg.Position = UDim2.new(0.5, -280, 0.5, -168)
    bg.BackgroundColor3 = C_BG
    bg.BorderSizePixel = 0
    bg.Visible = not keyGate.Visible
    bg.Parent = gui
    Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 9)
    local bs = Instance.new("UIStroke"); bs.Color = C_GOLD; bs.Thickness = 1.2; bs.Parent = bg
    EnableDrag(bg, bg)

    local scale = Instance.new("UIScale"); scale.Parent = bg
    local function fit()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        scale.Scale = math.clamp(math.min((vp.X - 18) / 560, (vp.Y - 18) / 336), 0.45, 1.0)
    end
    fit()

    local title = Instance.new("TextLabel"); title.Size = UDim2.new(0, 280, 0, 22); title.Position = UDim2.new(0, 12, 0, 8); title.BackgroundTransparency = 1; title.TextColor3 = C_GOLD; title.Font = Enum.Font.GothamBlack; title.TextSize = 16; title.TextXAlignment = Enum.TextXAlignment.Left; title.Text = "KAITUN V4 · KUKEM + AUTO SAVE"; title.Parent = bg
    local upTag = Instance.new("TextLabel"); upTag.Size = UDim2.new(0, 360, 0, 15); upTag.Position = UDim2.new(0, 12, 0, 30); upTag.BackgroundTransparency = 1; upTag.TextColor3 = C_MUTE; upTag.Font = Enum.Font.GothamBold; upTag.TextSize = 9; upTag.TextXAlignment = Enum.TextXAlignment.Left; upTag.Text = "UpGear: " .. cfg.Accounts.MainUpGear; upTag.Parent = bg
    uiRefs.upGearTag = upTag

    local saveBtn = Instance.new("TextButton"); saveBtn.Size = UDim2.new(0, 84, 0, 22); saveBtn.Position = UDim2.new(1, -122, 0, 9); saveBtn.BackgroundColor3 = C_ON; saveBtn.TextColor3 = C_BG; saveBtn.Font = Enum.Font.GothamBlack; saveBtn.TextSize = 9; saveBtn.Text = "LƯU CONFIG"; saveBtn.Parent = bg
    Instance.new("UICorner", saveBtn).CornerRadius = UDim.new(0, 4)
    saveBtn.MouseButton1Click:Connect(function() SaveConfigNow(true) end)

    local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.new(0, 26, 0, 22); closeBtn.Position = UDim2.new(1, -34, 0, 9); closeBtn.BackgroundColor3 = C_ROW; closeBtn.TextColor3 = C_GOLD; closeBtn.Font = Enum.Font.GothamBlack; closeBtn.TextSize = 11; closeBtn.Text = "✕"; closeBtn.Parent = bg
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() bg.Visible = false end)

    local leftCol = Instance.new("ScrollingFrame"); leftCol.Size = UDim2.new(0, 262, 0, 244); leftCol.Position = UDim2.new(0, 12, 0, 52); leftCol.BackgroundTransparency = 1; leftCol.ScrollBarThickness = 2; leftCol.CanvasSize = UDim2.new(0, 0, 0, 0); leftCol.AutomaticCanvasSize = Enum.AutomaticSize.Y; leftCol.Parent = bg
    local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 3); ll.Parent = leftCol

    local rightCol = Instance.new("ScrollingFrame"); rightCol.Size = UDim2.new(0, 264, 0, 244); rightCol.Position = UDim2.new(0, 284, 0, 52); rightCol.BackgroundTransparency = 1; rightCol.ScrollBarThickness = 2; rightCol.CanvasSize = UDim2.new(0, 0, 0, 0); rightCol.AutomaticCanvasSize = Enum.AutomaticSize.Y; rightCol.Parent = bg
    local rl = Instance.new("UIListLayout"); rl.Padding = UDim.new(0, 3); rl.Parent = rightCol

    local function addSwitch(parent, label, getter, setter)
        local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 24); row.BackgroundColor3 = C_ROW; row.BorderSizePixel = 0; row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
        local t = Instance.new("TextLabel"); t.Size = UDim2.new(0.75, -8, 1, 0); t.Position = UDim2.new(0, 8, 0, 0); t.BackgroundTransparency = 1; t.TextColor3 = C_WHITE; t.Font = Enum.Font.GothamBold; t.TextSize = 9; t.TextXAlignment = Enum.TextXAlignment.Left; t.Text = label; t.Parent = row
        local btn = Instance.new("TextButton"); btn.Size = UDim2.new(0, 44, 0, 16); btn.Position = UDim2.new(1, -50, 0.5, -8); btn.Font = Enum.Font.GothamBlack; btn.TextSize = 8; btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
        local function ref()
            local on = getter()
            btn.Text = on and "ON" or "OFF"
            btn.BackgroundColor3 = on and C_ON or C_OFF
            btn.TextColor3 = on and C_BG or C_WHITE
        end
        ref()
        btn.MouseButton1Click:Connect(function() setter(not getter()); ref(); MarkDirty() end)
    end

    addSwitch(leftCol, "Auto Save Config", function() return cfg.Misc.AutoSaveConfig end, function(v) cfg.Misc.AutoSaveConfig = v end)
    addSwitch(leftCol, "Auto Trial (Bay 150 -> NPC)", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addSwitch(leftCol, "Auto Reset Help (PvP)", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addSwitch(leftCol, "Auto Train V4 (Y)", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addSwitch(leftCol, "Hop Full Moon (<5p)", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addSwitch(leftCol, "Hop Đảo Bí Ẩn", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addSwitch(leftCol, "Auto Random + Store Fruit", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v; cfg.Misc.AutoStoreFruit = v end)

    local keyInput = Instance.new("TextBox"); keyInput.Size = UDim2.new(1, 0, 0, 24); keyInput.BackgroundColor3 = C_ROW; keyInput.TextColor3 = C_GOLD; keyInput.PlaceholderText = "Key KuKem"; keyInput.Font = Enum.Font.GothamBold; keyInput.TextSize = 9; keyInput.ClearTextOnFocus = false; keyInput.Text = cfg.KuKem.Key or ""; keyInput.Parent = rightCol
    Instance.new("UICorner", keyInput).CornerRadius = UDim.new(0, 4)
    local redeemTabBtn = Instance.new("TextButton"); redeemTabBtn.Size = UDim2.new(1, 0, 0, 24); redeemTabBtn.BackgroundColor3 = C_AMBER; redeemTabBtn.TextColor3 = C_WHITE; redeemTabBtn.Font = Enum.Font.GothamBlack; redeemTabBtn.TextSize = 9; redeemTabBtn.Text = cfg.KuKem.Verified and "KUKEM: ĐÃ KÍCH HOẠT (REDEEM LẠI)" or "REDEEM KUKEM KEY"; redeemTabBtn.Parent = rightCol
    Instance.new("UICorner", redeemTabBtn).CornerRadius = UDim.new(0, 4)

    local scanBox = Instance.new("Frame"); scanBox.Size = UDim2.new(1, 0, 0, 156); scanBox.BackgroundColor3 = C_ROW_INFO; scanBox.BorderSizePixel = 0; scanBox.Parent = rightCol
    Instance.new("UICorner", scanBox).CornerRadius = UDim.new(0, 5)
    local scanLbl = Instance.new("TextLabel"); scanLbl.Size = UDim2.new(1, -10, 1, -8); scanLbl.Position = UDim2.new(0, 5, 0, 4); scanLbl.BackgroundTransparency = 1; scanLbl.TextColor3 = C_WHITE; scanLbl.Font = Enum.Font.GothamMedium; scanLbl.TextSize = 9; scanLbl.TextXAlignment = Enum.TextXAlignment.Left; scanLbl.TextYAlignment = Enum.TextYAlignment.Top; scanLbl.TextWrapped = true; scanLbl.Text = "Đang quét kho Blox Fruits..."; scanLbl.Parent = scanBox

    local scanBtn = Instance.new("TextButton"); scanBtn.Size = UDim2.new(1, 0, 0, 24); scanBtn.BackgroundColor3 = C_GOLD; scanBtn.TextColor3 = C_BG; scanBtn.Font = Enum.Font.GothamBlack; scanBtn.TextSize = 9; scanBtn.Text = "QUÉT KHO ĐỒ & TỘC V3/V4"; scanBtn.Parent = rightCol
    Instance.new("UICorner", scanBtn).CornerRadius = UDim.new(0, 4)
    scanBtn.MouseButton1Click:Connect(function() task.spawn(function() scanLbl.Text = ScanBloxFruitsStorageOnly() end) end)

    local statusBar = Instance.new("Frame"); statusBar.Size = UDim2.new(1, -24, 0, 24); statusBar.Position = UDim2.new(0, 12, 1, -30); statusBar.BackgroundColor3 = C_ROW_INFO; statusBar.BorderSizePixel = 0; statusBar.Parent = bg
    Instance.new("UICorner", statusBar).CornerRadius = UDim.new(0, 4)
    local statusLbl = Instance.new("TextLabel"); statusLbl.Size = UDim2.new(1, -12, 1, 0); statusLbl.Position = UDim2.new(0, 6, 0, 0); statusLbl.BackgroundTransparency = 1; statusLbl.TextColor3 = C_GOLD; statusLbl.Font = Enum.Font.GothamBold; statusLbl.TextSize = 9; statusLbl.TextXAlignment = Enum.TextXAlignment.Left; statusLbl.Text = "Sẵn sàng · AutoSave: " .. (cfg.Misc.AutoSaveConfig and "ON" or "OFF"); statusLbl.Parent = statusBar
    uiRefs.status = statusLbl

    local function handleRedeem(srcText)
        local ok, msg = RedeemKuKemKey(srcText)
        kMsg.Text = msg
        SetStatus(msg)
        if ok then
            keyGate.Visible = false
            bg.Visible = true
            keyInput.Text = cfg.KuKem.Key
            redeemTabBtn.Text = "KUKEM: ĐÃ KÍCH HOẠT (REDEEM LẠI)"
        end
    end

    redeemBtn.MouseButton1Click:Connect(function() handleRedeem(kBox.Text) end)
    redeemTabBtn.MouseButton1Click:Connect(function() handleRedeem(keyInput.Text) end)
    getKeyBtn.MouseButton1Click:Connect(function()
        SetClipboardSafe(cfg.KuKem.GetKeyUrl)
        kMsg.Text = "Đã copy link lấy key KuKem."
    end)
    skipBtn.MouseButton1Click:Connect(function()
        keyGate.Visible = false
        bg.Visible = true
    end)

    task.spawn(function() scanLbl.Text = ScanBloxFruitsStorageOnly() end)
end

BuildUI()

-- =========================================================
-- VÒNG LẶP CHẠY AN TOÀN
-- =========================================================
task.spawn(function()
            while task.wait(6) do
        pcall(function()
            if cfg.Misc.AutoRandomFruit then RollFruitReal() elseif cfg.Misc.AutoStoreFruit then StoreAllFruitsReal() end
        end)
    end
end)

task.spawn(function()
    while task.wait(1.2) do
        pcall(RunAutoTrialFly)
        pcall(function()
            if uiRefs.upGearTag then
                uiRefs.upGearTag.Text = string.format(
                    "UpGear: %s (%s · %s) | %s | KuKem:%s",
                    tostring(cfg.Accounts.MainUpGear), GetRole(), GetPlayerRace(LocalPlayer),
                    FormatUptime(os.clock() - StartTime), cfg.KuKem.Verified and "OK" or "NO"
                )
            end
        end)
        pcall(function()
            if GetRole() == "MainUpGear" then
                WriteSyncJob(game.JobId)
                if not hopBusy and (cfg.HopSettings.AutoHopFullMoon or cfg.HopSettings.AutoHopMirage) then
                    local sky = Lighting:FindFirstChildOfClass("Sky")
                    local isFM = sky and string.find(tostring(sky.MoonTextureId or ""), "9709149431", 1, true) ~= nil
                    local mins = (Lighting.ClockTime >= 18 or Lighting.ClockTime < 5) and 0 or math.max(0, math.floor(18 - Lighting.ClockTime))
                    if (cfg.HopSettings.AutoHopFullMoon and not isFM and mins > (cfg.HopSettings.NearFullMoonMins or 5)) or #Players:GetPlayers() >= (cfg.HopSettings.MaxPlayers or 5) then
                        HopServerReal("FULL_MOON")
                    end
                end
            elseif (GetRole() == "Help1" or GetRole() == "Help2") and cfg.HopSettings.SyncHelpJobId and not hopBusy then
                local sync = ReadSyncJob()
                if sync and sync.placeId == game.PlaceId and sync.jobId and sync.jobId ~= game.JobId and os.clock() - lastHopTick > (cfg.HopSettings.HopCooldown or 12) then
                    lastHopTick = os.clock()
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, sync.jobId, LocalPlayer)
                end
            end
        end)
        pcall(function()
            if GetRole() == "MainUpGear" and cfg.TrialSettings.AutoTrainV4 then
                local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if hrp and hrp.Position.Y <= 2500 then
                    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                    task.wait(0.08)
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
                end
            end
        end)
    end
end)
