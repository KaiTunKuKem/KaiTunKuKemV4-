-- =========================================================
-- KAITUN AUTO UP V4 - CYBER ZONE UI + TEMPLE NPC + FULL SCAN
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
        if not game:IsLoaded() then game.Loaded:Wait() end
    end)
end)
task.wait(1)

local StartTime = os.clock()
local SYNC_FILE = "kaitun_v4_sync.json"
local CONFIG_FILE = "kaitun_v4_config_" .. tostring(LocalPlayer.UserId or LocalPlayer.Name) .. ".json"
local TREE_TOP_POS = Vector3.new(28608, 14896, -105)

-- =========================================================
-- CONFIG + AUTO SAVE
-- =========================================================
local DefaultConfig = {
    KuKem = {
        RequireKey = false,
        Key        = "",
        Verified   = false,
        VerifiedAt = 0,
        GetKeyUrl  = "https://kukem.key/get",
        VerifyUrl  = "",
    },
    Accounts = {
        MainUpGear = LocalPlayer.Name,
        Help1      = "Help1",
        Help2      = "Help2",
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
        RarityFilter = "All",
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
    for k, v in pairs(t) do out[k] = type(v) == "table" and CloneTable(v) or v end
    return out
end

local function SafeReadFile(path)
    if type(isfile) == "function" and type(readfile) == "function" then
        local ok, res = pcall(function() return isfile(path) and readfile(path) or nil end)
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
        if ok and type(dec) == "table" then DeepMerge(cfg, dec) end
    elseif type(getgenv().V4SavedConfig) == "table" then
        DeepMerge(cfg, getgenv().V4SavedConfig)
    end
    if type(getgenv().V4Config) == "table" then DeepMerge(cfg, getgenv().V4Config) end
    getgenv().V4Config = cfg
end

local lastSaveTick = 0
local uiRefs = {}
local toggleRefreshers = {}

local function Trim(s) return string.match(tostring(s or ""), "^%s*(.-)%s*$") end
local function SetStatus(msg)
    if uiRefs.status then pcall(function() uiRefs.status.Text = tostring(msg) end) end
end

local function SaveConfigNow(force)
    if not force and not cfg.Misc.AutoSaveConfig then return false end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(cfg) end)
    if not ok or not encoded then return false end
    getgenv().V4SavedConfig = CloneTable(cfg)
    local wrote = SafeWriteFile(CONFIG_FILE, encoded)
    lastSaveTick = os.clock()
    if force then SetStatus(wrote and ("Đã lưu config -> " .. CONFIG_FILE) or "Đã lưu config (RAM)") end
    return true
end

local function MarkDirty()
    if cfg.Misc.AutoSaveConfig and (os.clock() - lastSaveTick >= 1.2) then
        SaveConfigNow(false)
    end
end

-- =========================================================
-- TIỆN ÍCH GAME & REMOTE
-- =========================================================
local function FormatNum(n)
    n = tonumber(n) or 0
    local sign = n < 0 and "-" or ""
    local s = tostring(math.floor(math.abs(n)))
    local rev = string.reverse(s)
    local grouped = string.gsub(rev, "(%d%d%d)", "%1,")
    grouped = string.reverse(grouped)
    if string.sub(grouped, 1, 1) == "," then grouped = string.sub(grouped, 2) end
    return sign .. grouped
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
    if r and tostring(r.Value) ~= "" then return tostring(r.Value) end
    local attr = plr and plr:GetAttribute("Race")
    return attr and tostring(attr) or "Unknown"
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

local function SetClipboardSafe(txt)
    local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
    if type(clip) == "function" then return pcall(function() clip(tostring(txt)) end) end
    return false
end

local function RedeemKuKemKey(inputKey)
    local key = Trim(inputKey)
    if key == "" then return false, "Nhập key KuKem trước." end
    local verifyUrl = Trim(cfg.KuKem.VerifyUrl)
    if verifyUrl ~= "" then
        local sep = string.find(verifyUrl, "?", 1, true) and "&" or "?"
        local raw = HttpGetSafe(verifyUrl .. sep .. "key=" .. HttpService:UrlEncode(key))
        if raw then
            local low = string.lower(raw)
            if string.find(low, "valid", 1, true) or string.find(low, "success", 1, true) or string.find(low, "true", 1, true) then
                cfg.KuKem.Key = key; cfg.KuKem.Verified = true; cfg.KuKem.VerifiedAt = os.time()
                SaveConfigNow(true)
                return true, "Redeem KuKem thành công."
            end
            return false, "Key KuKem không hợp lệ."
        end
    end
    if #key < 6 then return false, "Key tối thiểu 6 ký tự." end
    cfg.KuKem.Key = key; cfg.KuKem.Verified = true; cfg.KuKem.VerifiedAt = os.time()
    SaveConfigNow(true)
    return true, "Đã kích hoạt KuKem Key."
end

-- =========================================================
-- CHECK TIỀN, ĐIỂM TÍM, KHO KIẾM / TRÁI & TỘC V3 / V4
-- =========================================================
local function GetMoneyAndPurplePoints()
    local beli, frags, purpleExtra = 0, 0, 0
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    if ls then
                for _, v in ipairs(ls:GetChildren()) do
            local low = string.lower(v.Name)
            if string.find(low, "beli", 1, true) or string.find(low, "money", 1, true) then
                beli = math.max(beli, tonumber(v.Value) or 0)
            elseif string.find(low, "frag", 1, true) or string.find(low, "purple", 1, true) then
                frags = math.max(frags, tonumber(v.Value) or 0)
            end
        end
    end
    local data = LocalPlayer:FindFirstChild("Data")
    if data then
        for _, v in ipairs(data:GetChildren()) do
            local low = string.lower(v.Name)
            if string.find(low, "beli", 1, true) or string.find(low, "money", 1, true) then
                beli = math.max(beli, tonumber(v.Value) or 0)
            elseif string.find(low, "frag", 1, true) then
                frags = math.max(frags, tonumber(v.Value) or 0)
            elseif string.find(low, "valor", 1, true) or string.find(low, "ember", 1, true) or string.find(low, "purple", 1, true) then
                purpleExtra = math.max(purpleExtra, tonumber(v.Value) or 0)
            end
        end
    end
    local attrPurple = tonumber(LocalPlayer:GetAttribute("PurplePoints") or LocalPlayer:GetAttribute("Valor") or 0) or 0
    purpleExtra = math.max(purpleExtra, attrPurple)
    return beli, frags, purpleExtra
end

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

local function ScanAllBloxFruitsData()
    local filter = cfg.Scanner.RarityFilter or "All"
    local beli, frags, purpleExtra = GetMoneyAndPurplePoints()
    local swords, fruits = {}, {}
    local seenS, seenF = {}, {}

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

    local function parseTableStorage(tbl)
        if type(tbl) ~= "table" then return end
        for k, v in pairs(tbl) do
            if type(v) == "table" then
                local name = v.Name or v.name or v.Id or (type(k) == "string" and k or nil)
                local typ  = string.lower(tostring(v.Type or v.type or v.Category or ""))
                local rar  = v.Rarity or v.rarity or ""
                local cnt  = v.Count or v.count or v.Value or 1
                if name then
                    if string.find(typ, "sword", 1, true) then
                        addItem(swords, seenS, name, rar, cnt)
                    elseif string.find(typ, "fruit", 1, true) or string.find(typ, "devil", 1, true) then
                        addItem(fruits, seenF, name, rar, cnt)
                    else
                        local lowN = string.lower(tostring(name))
                        if string.find(lowN, "fruit", 1, true) then
                            addItem(fruits, seenF, name, rar, cnt)
                        elseif RARITY_MAP[lowN] and string.find(lowN, "katana", 1, true) or string.find(lowN, "blade", 1, true) or string.find(lowN, "scythe", 1, true) or string.find(lowN, "trident", 1, true) or string.find(lowN, "tushita", 1, true) or string.find(lowN, "yama", 1, true) then
                            addItem(swords, seenS, name, rar, cnt)
                        end
                    end
                end
            elseif type(k) == "string" and (v == true or (type(v) == "number" and v > 0)) then
                local lowK = string.lower(k)
                if string.find(lowK, "fruit", 1, true) then
                    addItem(fruits, seenF, k, "", type(v) == "number" and v or 1)
                end
            end
        end
    end

    parseTableStorage(InvokeCommF("getInventory"))
    parseTableStorage(InvokeCommF("getFruitInventory"))
    parseTableStorage(InvokeCommF("GetFruits"))

    -- Fallback quét Tool trái/kiếm nếu server trả rỗng
    for _, container in ipairs({ LocalPlayer.Backpack, LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    local orig = tool:GetAttribute("OriginalName")
                    if orig or string.find(string.lower(tool.Name), "fruit", 1, true) then
                        addItem(fruits, seenF, orig or tool.Name, tool:GetAttribute("Rarity") or "", 1)
                    elseif string.lower(tostring(tool.ToolTip or "")) == "sword" then
                        addItem(swords, seenS, tool.Name, tool:GetAttribute("Rarity") or "", 1)
                    end
                end
            end
        end
    end

    -- Quét Tộc V3 / V4
    local curRace = GetPlayerRace(LocalPlayer)
    local v4Check = InvokeCommF("UpgradeRace", "Check")
    local curTier = (type(v4Check) == "table") and (tonumber(v4Check.Tier or v4Check.Completed or v4Check.RaceTier or 0) or 0) or 0
    local raceVer = InvokeCommF("Alchemist", "1")
    local raceHistory = InvokeCommF("RaceHistory") or InvokeCommF("GetRaceInfo") or InvokeCommF("getRaceData")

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
                local v = tonumber(info.Version or info.V or info.Tier or info.Level or 0) or 0
                local g = tonumber(info.Gear or 0) or 0
                if v >= 3 or g >= 1 then addRace(v3List, seenV3, rName, nil) end
                if v >= 4 or g >= 1 then addRace(v4List, seenV4, rName, g > 0 and ("(G" .. g .. ")") or nil) end
            elseif type(info) == "number" then
                if info >= 3 then addRace(v3List, seenV3, rName, nil) end
                if info >= 4 then addRace(v4List, seenV4, rName, nil) end
            end
        end
    end

    local hasAwk = LocalPlayer.Backpack:FindFirstChild("Awakening") or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Awakening"))
    if curRace ~= "Unknown" then
        if raceVer == -2 or curTier > 0 or hasAwk then addRace(v3List, seenV3, curRace, nil) end
        if curTier > 0 or hasAwk then addRace(v4List, seenV4, curRace, "(T" .. math.max(1, curTier) .. ")") end
    end

    table.sort(swords); table.sort(fruits); table.sort(v3List); table.sort(v4List)
    local purpleLine = purpleExtra > 0 and (FormatNum(frags) .. " | Tím phụ: " .. FormatNum(purpleExtra)) or FormatNum(frags)

    return table.concat({
        string.format("• Tiền (Beli): %s | Điểm tím (Frag): %s", FormatNum(beli), purpleLine),
        string.format("• Tộc V3 (%d): %s", #v3List, #v3List > 0 and table.concat(v3List, ", ") or "Chưa rõ"),
        string.format("• Tộc V4 (%d): %s", #v4List, #v4List > 0 and table.concat(v4List, ", ") or "Chưa rõ"),
        string.format("• Kho Trái [%s] (%d): %s", filter, #fruits, #fruits > 0 and table.concat(fruits, ", ") or "Trống"),
        string.format("• Kho Kiếm [%s] (%d): %s", filter, #swords, #swords > 0 and table.concat(swords, ", ") or "Trống"),
    }, "\n")
end

-- =========================================================
-- AUTO TRIAL: BAY 150 LÊN ĐỈNH CÂY ĐẠI THỤ -> ẤN NPC LÊN TEMPLE
-- =========================================================
local activeTween = nil
local lastNpcClick = 0

local function StopTween()
    if activeTween then pcall(function() activeTween:Cancel() end); activeTween = nil end
    pcall(function()
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local bv = hrp and hrp:FindFirstChild("KaitunV4Hover")
        if bv then bv:Destroy() end
    end)
end

local function FlyToPos(targetPos)
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    local dist = (hrp.Position - targetPos).Magnitude
    if dist <= 6 then StopTween(); return true end

    local speed = math.max(30, tonumber(cfg.TrialSettings.TweenSpeed) or 150)
    local bv = hrp:FindFirstChild("KaitunV4Hover") or Instance.new("BodyVelocity")
    bv.Name = "KaitunV4Hover"; bv.MaxForce = Vector3.new(1e5, 1e5, 1e5); bv.Velocity = Vector3.zero; bv.Parent = hrp

    if activeTween then pcall(function() activeTween:Cancel() end) end
    activeTween = TweenService:Create(hrp, TweenInfo.new(math.max(0.1, dist / speed), Enum.EasingStyle.Linear), { CFrame = CFrame.new(targetPos) })
    pcall(function() activeTween:Play() end)
    return false
end

local function FindTopTreeTempleNPC()
    local roots = { workspace:FindFirstChild("NPCs"), workspace:FindFirstChild("Map"), workspace }
    local keywords = { "temple", "ancient", "clock", "trial", "race", "tree", "top" }
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    local refPos = hrp and hrp.Position or TREE_TOP_POS
    local best, bestDist = nil, 240

    for _, root in ipairs(roots) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                local low = string.lower(obj.Name)
                local match = false
                for _, kw in ipairs(keywords) do
                    if string.find(low, kw, 1, true) then match = true; break end
                end
                if match then
                    local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)) or nil)
                    if part then
                        local d = (part.Position - refPos).Magnitude
                        if d < bestDist then bestDist = d; best = { inst = obj, part = part } end
                    end
                end
            end
        end
    end
    return best
end

local function PressTempleNPC(npc)
    if not npc or not npc.part or (os.clock() - lastNpcClick < 2.2) then return false end
    lastNpcClick = os.clock()
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if hrp and (hrp.Position - npc.part.Position).Magnitude > 10 then
        FlyToPos(npc.part.Position + Vector3.new(0, 0, 5))
        return false
    end

    local prompt = npc.inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        pcall(function()
            if type(fireproximityprompt) == "function" then fireproximityprompt(prompt)
            else prompt:InputHoldBegin(); task.wait(0.15); prompt:InputHoldEnd() end
        end)
        return true
    end
    local click = npc.inst:FindFirstChildWhichIsA("ClickDetector", true)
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
    pcall(function() InvokeCommF("requestEntrance", Vector3.new(28286, 14896, 102)) end)
    return true
end

local function RunAutoTrial()
    local role = GetRole()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp then return end

    local inTempleOrTrial = hrp.Position.Y > 2500
    if (role == "Help1" or role == "Help2") and inTempleOrTrial and cfg.TrialSettings.AutoResetHelp then
        StopTween()
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then task.wait(1.5); pcall(function() hum.Health = 0 end) end
        return
    end

    if role ~= "MainUpGear" or not cfg.TrialSettings.AutoDoneTrial then
        StopTween(); return
    end

    if inTempleOrTrial then
        StopTween()
        SetStatus("Đã lên Temple/Trial (" .. GetPlayerRace(LocalPlayer) .. ")")
        return
    end

    if (hrp.Position - TREE_TOP_POS).Magnitude > 65 then
        SetStatus("Bay 150 -> Đỉnh Cây đại thụ...")
        FlyToPos(TREE_TOP_POS)
        return
    end

    local npc = FindTopTreeTempleNPC()
    if npc then
        SetStatus("Đỉnh cây -> Ấn NPC: " .. npc.inst.Name)
        PressTempleNPC(npc)
    else
        SetStatus("Đỉnh cây -> Chờ NPC lên Temple...")
    end
end

-- =========================================================
-- HOP & FRUIT
-- =========================================================
local lastHopTick, lastRollTick, rollCooldownUntil = 0, 0, 0
local hopBusy = false
local visitedJobs = { [game.JobId] = true }

local function WriteSyncJob(jobId)
    getgenv().V4SyncJob = { placeId = game.PlaceId, jobId = jobId, updated = os.time() }
    SafeWriteFile(SYNC_FILE, HttpService:JSONEncode(getgenv().V4SyncJob))
end

local function ReadSyncJob()
    local raw = SafeReadFile(SYNC_FILE)
    if raw then
        local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok and type(dec) == "table" and dec.jobId then return dec end
    end
    return getgenv().V4SyncJob
end

local function HopServerReal(reason)
    if hopBusy or (os.clock() - lastHopTick < (cfg.HopSettings.HopCooldown or 12)) then return false end
    hopBusy = true; lastHopTick = os.clock()
    SetStatus("Hop (" .. tostring(reason or "AUTO") .. ")...")
    local candidates, cursor = {}, ""
    for _ = 1, (tonumber(cfg.HopSettings.MaxPages) or 6) do
        local q = (cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
        local raw = HttpGetSafe(string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s", game.PlaceId, q))
        if not raw then break end
        local ok, page = pcall(function() return HttpService:JSONDecode(raw) end)
        if not ok or type(page) ~= "table" or type(page.data) ~= "table" then break end
        for _, srv in ipairs(page.data) do
            local id = tostring(srv.id or "")
            local playing = tonumber(srv.playing or 999) or 999
            local maxP = tonumber(srv.maxPlayers or 12) or 12
            if id ~= "" and id ~= game.JobId and not visitedJobs[id] and playing < maxP and playing <= (cfg.HopSettings.MaxPlayers or 5) then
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
            task.wait(cfg.HopSettings.HopDelay or 5); hopBusy = false; return true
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
-- GIAO DIỆN THEO MẪU CYBER ZONE + TOGGLE HÌNH TRÒN ĐẸP
-- =========================================================
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, nm in ipairs({ "KaitunV4KuKemUI", "KaitunV4CyberZoneUI" }) do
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

local function BuildCyberZoneUI()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local C_BORDER = Color3.fromRGB(52, 168, 83)
    local C_BG     = Color3.fromRGB(16, 19, 24)
    local C_CARD   = Color3.fromRGB(24, 28, 35)
    local C_NEON   = Color3.fromRGB(166, 226, 46)
    local C_WHITE  = Color3.fromRGB(245, 248, 242)
    local C_MUTED  = Color3.fromRGB(165, 176, 190)
    local C_OFF    = Color3.fromRGB(55, 62, 74)

    local gui = Instance.new("ScreenGui")
    gui.Name = "KaitunV4CyberZoneUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999999
    gui.IgnoreGuiInset = true
    gui.Parent = pg

    -- Nút mở/tắt nhỏ gọn viền xanh kiểu poster
    local dock = Instance.new("TextButton")
    dock.Size = UDim2.new(0, 136, 0, 28)
    dock.Position = UDim2.new(0, 12, 0, 12)
    dock.BackgroundColor3 = C_BG
    dock.TextColor3 = C_NEON
    dock.Font = Enum.Font.GothamBlack
    dock.TextSize = 10
    dock.Text = "● ZONE V4 MENU"
    dock.Parent = gui
    Instance.new("UICorner", dock).CornerRadius = UDim.new(1, 0)
    local dStroke = Instance.new("UIStroke"); dStroke.Color = C_BORDER; dStroke.Thickness = 2; dStroke.Parent = dock
    EnableDrag(dock, dock)

    -- Khung chính Cyber Hub Zone
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 560, 0, 356)
    frame.Position = UDim2.new(0.5, -280, 0.5, -178)
    frame.BackgroundColor3 = C_BG
    frame.BorderSizePixel = 0
    frame.Parent = gui
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
    local fStroke = Instance.new("UIStroke"); fStroke.Color = C_BORDER; fStroke.Thickness = 3; fStroke.Parent = frame
    EnableDrag(frame, frame)

    local scale = Instance.new("UIScale"); scale.Parent = frame
    local function fit()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        scale.Scale = math.clamp(math.min((vp.X - 16) / 560, (vp.Y - 16) / 356), 0.45, 1.0)
    end
    fit()

    dock.MouseButton1Click:Connect(function() frame.Visible = not frame.Visible end)

    -- Banner Header (mẫu CYBER HUB ZONE)
    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, -20, 0, 52)
    header.Position = UDim2.new(0, 10, 0, 10)
    header.BackgroundColor3 = C_CARD
    header.BorderSizePixel = 0
    header.Parent = frame
    Instance.new("UICorner", header).CornerRadius = UDim.new(0, 6)
    local hStroke = Instance.new("UIStroke"); hStroke.Color = C_NEON; hStroke.Thickness = 1.5; hStroke.Parent = header

    local hTitle = Instance.new("TextLabel")
    hTitle.Size = UDim2.new(0, 360, 0, 24)
    hTitle.Position = UDim2.new(0, 12, 0, 4)
    hTitle.BackgroundTransparency = 1
    hTitle.TextColor3 = C_NEON
    hTitle.Font = Enum.Font.GothamBlack
    hTitle.TextSize = 18
    hTitle.TextXAlignment = Enum.TextXAlignment.Left
    hTitle.Text = "ZONE V4 · BLOX FRUITS"
    hTitle.Parent = header

    local hSub = Instance.new("TextLabel")
    hSub.Size = UDim2.new(1, -24, 0, 16)
    hSub.Position = UDim2.new(0, 12, 0, 28)
    hSub.BackgroundTransparency = 1
    hSub.TextColor3 = C_MUTED
    hSub.Font = Enum.Font.GothamBold
    hSub.TextSize = 9
    hSub.TextXAlignment = Enum.TextXAlignment.Left
    hSub.Text = "UpGear: " .. cfg.Accounts.MainUpGear
    hSub.Parent = header
    uiRefs.upGearTag = hSub

    local saveBtn = Instance.new("TextButton")
    saveBtn.Size = UDim2.new(0, 74, 0, 22)
    saveBtn.Position = UDim2.new(1, -110, 0, 8)
    saveBtn.BackgroundColor3 = C_NEON
    saveBtn.TextColor3 = C_BG
    saveBtn.Font = Enum.Font.GothamBlack
    saveBtn.TextSize = 9
    saveBtn.Text = "SAVE"
    saveBtn.Parent = header
    Instance.new("UICorner", saveBtn).CornerRadius = UDim.new(0, 4)
    saveBtn.MouseButton1Click:Connect(function() SaveConfigNow(true) end)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 24, 0, 22)
    closeBtn.Position = UDim2.new(1, -30, 0, 8)
    closeBtn.BackgroundColor3 = C_BG
    closeBtn.TextColor3 = C_NEON
    closeBtn.Font = Enum.Font.GothamBlack
    closeBtn.TextSize = 11
    closeBtn.Text = "✕"
    closeBtn.Parent = header
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() frame.Visible = false end)

    -- Lưới 2 cột dạng Zone Card
    local leftGrid = Instance.new("ScrollingFrame")
    leftGrid.Size = UDim2.new(0, 264, 0, 244)
    leftGrid.Position = UDim2.new(0, 10, 0, 70)
    leftGrid.BackgroundTransparency = 1
    leftGrid.ScrollBarThickness = 2
    leftGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
    leftGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
    leftGrid.Parent = frame
    local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 6); ll.Parent = leftGrid

    local rightGrid = Instance.new("ScrollingFrame")
    rightGrid.Size = UDim2.new(0, 266, 0, 244)
    rightGrid.Position = UDim2.new(0, 284, 0, 70)
    rightGrid.BackgroundTransparency = 1
    rightGrid.ScrollBarThickness = 2
    rightGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
    rightGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
    rightGrid.Parent = frame
    local rl = Instance.new("UIListLayout"); rl.Padding = UDim.new(0, 6); rl.Parent = rightGrid

    -- Toggle hình tròn đẹp
    local function addCircleZoneToggle(parent, zoneTitle, tagText, getter, setter)
        local card = Instance.new("Frame")
        card.Size = UDim2.new(1, 0, 0, 40)
        card.BackgroundColor3 = C_CARD
        card.BorderSizePixel = 0
        card.Parent = parent
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
        local cStroke = Instance.new("UIStroke"); cStroke.Color = C_BORDER; cStroke.Thickness = 1.2; cStroke.Parent = card

        local topBar = Instance.new("Frame")
        topBar.Size = UDim2.new(1, -42, 0, 20)
        topBar.Position = UDim2.new(0, 6, 0, 2)
        topBar.BackgroundColor3 = C_NEON
        topBar.BorderSizePixel = 0
        topBar.Parent = card
        Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 4)

        local zLbl = Instance.new("TextLabel")
        zLbl.Size = UDim2.new(0.68, -6, 1, 0)
        zLbl.Position = UDim2.new(0, 6, 0, 0)
        zLbl.BackgroundTransparency = 1
        zLbl.TextColor3 = C_BG
        zLbl.Font = Enum.Font.GothamBlack
        zLbl.TextSize = 9
        zLbl.TextXAlignment = Enum.TextXAlignment.Left
        zLbl.Text = zoneTitle
        zLbl.Parent = topBar

        local tLbl = Instance.new("TextLabel")
        tLbl.Size = UDim2.new(0.32, -4, 1, 0)
        tLbl.Position = UDim2.new(0.68, 0, 0, 0)
        tLbl.BackgroundTransparency = 1
        tLbl.TextColor3 = C_BG
        tLbl.Font = Enum.Font.GothamBlack
        tLbl.TextSize = 8
        tLbl.TextXAlignment = Enum.TextXAlignment.Right
        tLbl.Text = tagText
        tLbl.Parent = topBar

        local subLbl = Instance.new("TextLabel")
        subLbl.Size = UDim2.new(1, -46, 0, 15)
        subLbl.Position = UDim2.new(0, 8, 0, 22)
        subLbl.BackgroundTransparency = 1
        subLbl.TextColor3 = C_MUTED
        subLbl.Font = Enum.Font.GothamBold
        subLbl.TextSize = 8
        subLbl.TextXAlignment = Enum.TextXAlignment.Left
        subLbl.Text = "Mặc định OFF · Auto Save"
        subLbl.Parent = card

        -- Nút bật/tắt hình tròn
        local circleBtn = Instance.new("TextButton")
        circleBtn.Size = UDim2.new(0, 26, 0, 26)
        circleBtn.Position = UDim2.new(1, -33, 0.5, -13)
        circleBtn.Text = ""
        circleBtn.AutoButtonColor = false
        circleBtn.Parent = card
        Instance.new("UICorner", circleBtn).CornerRadius = UDim.new(1, 0)
        local oStroke = Instance.new("UIStroke"); oStroke.Thickness = 2; oStroke.Parent = circleBtn

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 10, 0, 10)
        dot.Position = UDim2.new(0.5, -5, 0.5, -5)
        dot.BorderSizePixel = 0
        dot.Parent = circleBtn
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

        local function refresh(instant)
            local on = getter()
            local dur = instant and 0 or 0.16
            TweenService:Create(circleBtn, TweenInfo.new(dur), { BackgroundColor3 = on and C_NEON or C_OFF }):Play()
            TweenService:Create(oStroke, TweenInfo.new(dur), { Color = on and C_WHITE or C_MUTED }):Play()
            TweenService:Create(dot, TweenInfo.new(dur), { BackgroundColor3 = on and C_BG or C_WHITE }):Play()
            subLbl.Text = on and "ĐANG BẬT" or "ĐANG TẮT"
            subLbl.TextColor3 = on and C_NEON or C_MUTED
        end
        refresh(true)
        table.insert(toggleRefreshers, function() refresh(false) end)
        circleBtn.MouseButton1Click:Connect(function()
            setter(not getter())
            if not cfg.TrialSettings.AutoDoneTrial then StopTween() end
            refresh(false)
            MarkDirty()
        end)
    end

    addCircleZoneToggle(leftGrid, "AUTO TRIAL", "FLY 150", function() return cfg.TrialSettings.AutoDoneTrial end, function(v) cfg.TrialSettings.AutoDoneTrial = v end)
    addCircleZoneToggle(leftGrid, "RESET HELP", "PVP", function() return cfg.TrialSettings.AutoResetHelp end, function(v) cfg.TrialSettings.AutoResetHelp = v end)
    addCircleZoneToggle(leftGrid, "TRAIN V4", "KEY Y", function() return cfg.TrialSettings.AutoTrainV4 end, function(v) cfg.TrialSettings.AutoTrainV4 = v end)
    addCircleZoneToggle(leftGrid, "HOP MOON", "<5 MIN", function() return cfg.HopSettings.AutoHopFullMoon end, function(v) cfg.HopSettings.AutoHopFullMoon = v end)
    addCircleZoneToggle(leftGrid, "HOP MIRAGE", "SEA", function() return cfg.HopSettings.AutoHopMirage end, function(v) cfg.HopSettings.AutoHopMirage = v end)
    addCircleZoneToggle(leftGrid, "FRUIT AUTO", "ROLL+SAVE", function() return cfg.Misc.AutoRandomFruit end, function(v) cfg.Misc.AutoRandomFruit = v; cfg.Misc.AutoStoreFruit = v end)
    addCircleZoneToggle(leftGrid, "AUTO SAVE", "JSON", function() return cfg.Misc.AutoSaveConfig end, function(v) cfg.Misc.AutoSaveConfig = v end)

    -- Cột phải: KuKem Key Redeem + Scan Kho/Tộc/Tiền/Điểm tím
    local keyCard = Instance.new("Frame")
    keyCard.Size = UDim2.new(1, 0, 0, 62)
    keyCard.BackgroundColor3 = C_CARD
    keyCard.BorderSizePixel = 0
    keyCard.Parent = rightGrid
    Instance.new("UICorner", keyCard).CornerRadius = UDim.new(0, 6)
    local kStroke = Instance.new("UIStroke"); kStroke.Color = C_NEON; kStroke.Thickness = 1.2; kStroke.Parent = keyCard

    local kBox = Instance.new("TextBox")
    kBox.Size = UDim2.new(1, -12, 0, 24)
    kBox.Position = UDim2.new(0, 6, 0, 6)
    kBox.BackgroundColor3 = C_BG
    kBox.TextColor3 = C_NEON
    kBox.PlaceholderText = "Nhập KuKem Key..."
    kBox.Font = Enum.Font.GothamBold
    kBox.TextSize = 9
    kBox.ClearTextOnFocus = false
    kBox.Text = cfg.KuKem.Key or ""
        redeemBtn.Parent = keyCard
    Instance.new("UICorner", redeemBtn).CornerRadius = UDim.new(0, 4)

    local linkBtn = Instance.new("TextButton")
    linkBtn.Size = UDim2.new(0.38, -8, 0, 22)
    linkBtn.Position = UDim2.new(0.62, 2, 0, 34)
    linkBtn.BackgroundColor3 = C_BG
    linkBtn.TextColor3 = C_NEON
    linkBtn.Font = Enum.Font.GothamBlack
    linkBtn.TextSize = 8
    linkBtn.Text = "COPY KEY"
    linkBtn.Parent = keyCard
    Instance.new("UICorner", linkBtn).CornerRadius = UDim.new(0, 4)

    local scanCard = Instance.new("Frame")
    scanCard.Size = UDim2.new(1, 0, 0, 174)
    scanCard.BackgroundColor3 = C_CARD
    scanCard.BorderSizePixel = 0
    scanCard.Parent = rightGrid
    Instance.new("UICorner", scanCard).CornerRadius = UDim.new(0, 6)
    local sStroke = Instance.new("UIStroke"); sStroke.Color = C_BORDER; sStroke.Thickness = 1.2; sStroke.Parent = scanCard

    local filterBtn = Instance.new("TextButton")
    filterBtn.Size = UDim2.new(0.48, -6, 0, 22)
    filterBtn.Position = UDim2.new(0, 6, 0, 6)
    filterBtn.BackgroundColor3 = C_BG
    filterBtn.TextColor3 = C_NEON
    filterBtn.Font = Enum.Font.GothamBlack
    filterBtn.TextSize = 8
    filterBtn.Text = "Lọc: " .. cfg.Scanner.RarityFilter
    filterBtn.Parent = scanCard
    Instance.new("UICorner", filterBtn).CornerRadius = UDim.new(0, 4)

    local scanBtn = Instance.new("TextButton")
    scanBtn.Size = UDim2.new(0.52, -6, 0, 22)
    scanBtn.Position = UDim2.new(0.48, 0, 0, 6)
    scanBtn.BackgroundColor3 = C_NEON
    scanBtn.TextColor3 = C_BG
    scanBtn.Font = Enum.Font.GothamBlack
    scanBtn.TextSize = 8
    scanBtn.Text = "QUÉT KHO & TỘC"
    scanBtn.Parent = scanCard
    Instance.new("UICorner", scanBtn).CornerRadius = UDim.new(0, 4)

    local scanScroll = Instance.new("ScrollingFrame")
    scanScroll.Size = UDim2.new(1, -12, 1, -36)
    scanScroll.Position = UDim2.new(0, 6, 0, 32)
    scanScroll.BackgroundTransparency = 1
    scanScroll.ScrollBarThickness = 2
    scanScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scanScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scanScroll.Parent = scanCard

    local scanLbl = Instance.new("TextLabel")
    scanLbl.Size = UDim2.new(1, -4, 0, 0)
    scanLbl.AutomaticSize = Enum.AutomaticSize.Y
    scanLbl.BackgroundTransparency = 1
    scanLbl.TextColor3 = C_WHITE
    scanLbl.Font = Enum.Font.GothamMedium
    scanLbl.TextSize = 9
    scanLbl.TextXAlignment = Enum.TextXAlignment.Left
    scanLbl.TextYAlignment = Enum.TextYAlignment.Top
    scanLbl.TextWrapped = true
    scanLbl.Text = "Đang quét..."
    scanLbl.Parent = scanScroll
    uiRefs.scanLbl = scanLbl

    -- Thanh trạng thái dưới cùng (kiểu hotline/status bar)
    local statusBar = Instance.new("Frame")
    statusBar.Size = UDim2.new(1, -20, 0, 26)
    statusBar.Position = UDim2.new(0, 10, 1, -34)
    statusBar.BackgroundColor3 = C_CARD
    statusBar.BorderSizePixel = 0
    statusBar.Parent = frame
    Instance.new("UICorner", statusBar).CornerRadius = UDim.new(1, 0)
    local stStroke = Instance.new("UIStroke"); stStroke.Color = C_BORDER; stStroke.Thickness = 1.5; stStroke.Parent = statusBar

    local statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -16, 1, 0)
    statusLbl.Position = UDim2.new(0, 8, 0, 0)
    statusLbl.BackgroundTransparency = 1
    statusLbl.TextColor3 = C_NEON
    statusLbl.Font = Enum.Font.GothamBold
    statusLbl.TextSize = 9
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.Text = "Sẵn sàng · Cyber Zone UI"
    statusLbl.Parent = statusBar
    uiRefs.status = statusLbl

    local function doScan()
        task.spawn(function()
            local ok, res = pcall(ScanAllBloxFruitsData)
            if ok and res then scanLbl.Text = res end
        end)
    end

    local filters = { "All", "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
    local fIdx = 1
    filterBtn.MouseButton1Click:Connect(function()
        fIdx = (fIdx % #filters) + 1
        cfg.Scanner.RarityFilter = filters[fIdx]
        filterBtn.Text = "Lọc: " .. cfg.Scanner.RarityFilter
        MarkDirty(); doScan()
    end)
    scanBtn.MouseButton1Click:Connect(doScan)

    redeemBtn.MouseButton1Click:Connect(function()
        local ok, msg = RedeemKuKemKey(kBox.Text)
        SetStatus(msg)
        if ok then redeemBtn.Text = "KUKEM: VERIFIED" end
    end)
    linkBtn.MouseButton1Click:Connect(function()
        SetClipboardSafe(cfg.KuKem.GetKeyUrl)
        SetStatus("Đã copy link KuKem Key")
    end)

    doScan()
end

BuildCyberZoneUI()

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
    local scanTick = 0
    while task.wait(1.2) do
        pcall(RunAutoTrial)
        pcall(function()
            if uiRefs.upGearTag then
                local beli, frags = GetMoneyAndPurplePoints()
                uiRefs.upGearTag.Text = string.format(
                    "%s (%s · %s) | %s | Beli:%s | Frag:%s",
                    cfg.Accounts.MainUpGear, GetRole(), GetPlayerRace(LocalPlayer),
                    FormatUptime(os.clock() - StartTime), FormatNum(beli), FormatNum(frags)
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
        scanTick = scanTick + 1.2
        if scanTick >= 15 and uiRefs.scanLbl then
            scanTick = 0
            task.spawn(function()
                local ok, res = pcall(ScanAllBloxFruitsData)
                if ok and res then uiRefs.scanLbl.Text = res end
            end)
        end
    end
    end)
