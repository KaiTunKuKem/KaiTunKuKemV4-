-- =========================================================
-- KAITUN AUTO UP V4 - BANANA/REALKID STYLE ENGINE + CYBER UI
-- =========================================================
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

-- Dọn bản cũ tránh chạy chồng luồng
getgenv().KaitunV4Token = (tonumber(getgenv().KaitunV4Token) or 0) + 1
local RUN_TOKEN = getgenv().KaitunV4Token

local USER_TAG = tostring(LocalPlayer.UserId or LocalPlayer.Name)
local CONFIG_FILE = "kaitun_v4_engine_" .. USER_TAG .. ".json"
local SYNC_FILE = "kaitun_v4_sync.json"
local TREE_TOP_POS = Vector3.new(28608, 14896, -105)
local TEMPLE_POS = Vector3.new(28286, 14896, 102)

-- =========================================================
-- 1. CONFIG & AUTO SAVE
-- =========================================================
local DefaultConfig = {
    Key = {
        RequireKey = false,
        SavedKey   = "",
        Verified   = false,
        GetLink    = "https://kukem.key/get",
        ApiUrl     = "",
        LocalKeys  = { "KUKEM-VIP-2026", "KUKEM-FREE-V4" },
    },
    Accounts = {
        MainUpGear = LocalPlayer.Name,
        Help1      = "Help1",
        Help2      = "Help2",
    },
    GearSeq = { "a", "a", "b", "a", "b" },
    Auto = {
        AutoSave     = true,
        AutoTrial    = false,
        FlySpeed     = 150,
        AutoResetHlp = false,
        AutoTrainV4  = false,
        AutoHopMoon  = false,
        AutoHopMir   = false,
        SyncHelp     = true,
        AutoFruit    = false,
    },
    Hop = {
        MaxPlayers = 5,
        NearMoonM  = 5,
        Cooldown   = 14,
        MaxPages   = 6,
    },
    Filter = {
        Rarity = "All",
    },
}

local function Trim(s) return string.match(tostring(s or ""), "^%s*(.-)%s*$") end
local function Clone(t)
    local o = {}
    for k, v in pairs(t) do o[k] = type(v) == "table" and Clone(v) or v end
    return o
end
local function Merge(dst, src)
    if type(src) ~= "table" then return dst end
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then Merge(dst[k], v) else dst[k] = v end
    end
    return dst
end
local function ReadFile(p)
    if type(isfile) == "function" and type(readfile) == "function" then
        local ok, d = pcall(function() return isfile(p) and readfile(p) or nil end)
        if ok and type(d) == "string" and #d > 2 then return d end
    end
end
local function WriteFile(p, d)
    if type(writefile) == "function" then pcall(function() writefile(p, d) end) end
end

local cfg = Clone(DefaultConfig)
do
    local raw = ReadFile(CONFIG_FILE)
    if raw then
        local ok, dec = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok and type(dec) == "table" then Merge(cfg, dec) end
    elseif type(getgenv().KaitunV4Config) == "table" then
        Merge(cfg, getgenv().KaitunV4Config)
    end
    getgenv().KaitunV4Config = cfg
end

local lastSave = 0
local function SaveCfg(force)
    if not force and not cfg.Auto.AutoSave then return end
    if not force and (os.clock() - lastSave < 1.5) then return end
    local ok, enc = pcall(function() return HttpService:JSONEncode(cfg) end)
    if ok and enc then
        getgenv().KaitunV4Config = Clone(cfg)
        WriteFile(CONFIG_FILE, enc)
        lastSave = os.clock()
    end
end

-- =========================================================
-- 2. CORE ENGINE (REMOTE CACHE, STATE, MOVER, TRIAL, HOP)
-- =========================================================
local Core = {
    CommF = nil,
    LastInvoke = 0,
    Status = "Sẵn sàng (OFF)",
    Busy = { Trial = false, Hop = false, Fruit = false },
    Timers = { Hop = 0, Roll = 0, RollCd = 0, Npc = 0, TrainY = 0, Scan = 0 },
    Visited = { [game.JobId] = true },
    Cache = {
        Beli = 0, Frag = 0, Purple = 0, Race = "Unknown",
        V3 = {}, V4 = {}, Swords = {}, Guns = {}, Fruits = {},
        MoonFull = false, MoonMins = 0, Mirage = false, Updated = 0,
    },
}

local function SetStatus(msg)
    Core.Status = tostring(msg)
    if Core.OnStatus then pcall(Core.OnStatus, Core.Status) end
end

function Core.GetCommF()
    if Core.CommF and Core.CommF.Parent then return Core.CommF end
    local rem = ReplicatedStorage:FindFirstChild("Remotes")
    if rem and rem:FindFirstChild("CommF_") then
        Core.CommF = rem.CommF_
        return Core.CommF
    end
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj:IsA("RemoteFunction") and string.find(string.lower(obj.Name), "commf", 1, true) then
            Core.CommF = obj
            return obj
        end
    end
end

function Core.Invoke(...)
    local c = Core.GetCommF()
    if not c then return nil end
    -- Nhịp gọi an toàn tránh spam remote
    local dt = os.clock() - Core.LastInvoke
    if dt < 0.12 then task.wait(0.12 - dt) end
    Core.LastInvoke = os.clock()
    local args = { ... }
    local ok, res = pcall(function() return c:InvokeServer(unpack(args)) end)
    return ok and res or nil
end

function Core.HttpGet(url)
    if type(game.HttpGet) == "function" then
        local ok, r = pcall(function() return game:HttpGet(url) end)
        if ok and type(r) == "string" and #r > 0 then return r end
    end
    local req = request or http_request or (syn and syn.request)
    if type(req) == "function" then
        local ok, resp = pcall(function() return req({ Url = url, Method = "GET" }) end)
        if ok and resp and resp.Body then return resp.Body end
    end
end

function Core.Clipboard(txt)
    local fn = setclipboard or toclipboard or (syn and syn.write_clipboard)
    if type(fn) == "function" then pcall(function() fn(tostring(txt)) end) end
end

function Core.Role()
    if LocalPlayer.Name == cfg.Accounts.MainUpGear then return "Main" end
    if LocalPlayer.Name == cfg.Accounts.Help1 then return "Help1" end
    if LocalPlayer.Name == cfg.Accounts.Help2 then return "Help2" end
    return "Solo"
end

function Core.VerifyKey(raw)
    local k = string.upper(Trim(raw))
    if k == "" then return false, "Chưa nhập key." end
    local api = Trim(cfg.Key.ApiUrl)
    if api ~= "" then
        local sep = string.find(api, "?", 1, true) and "&" or "?"
        local body = Core.HttpGet(api .. sep .. "key=" .. HttpService:UrlEncode(k))
        if body then
            local low = string.lower(body)
            if string.find(low, "valid", 1, true) or string.find(low, "success", 1, true) or string.find(low, "true", 1, true) then
                return true, "Key hợp lệ (API)."
            end
            return false, "API từ chối key."
        end
    end
    for _, lk in ipairs(cfg.Key.LocalKeys or {}) do
        if string.upper(Trim(lk)) == k then return true, "Key VIP hợp lệ." end
    end
    if string.sub(k, 1, 6) == "KUKEM-" and #k >= 10 then return true, "Key KuKem hợp lệ." end
    return false, "Key sai (thử KUKEM-VIP-2026)."
end

local RARITY_RANK = { Mythical = 5, Legendary = 4, Rare = 3, Uncommon = 2, Common = 1 }
local RARITY_MAP = {
    kitsune = "Mythical", dragon = "Mythical", leopard = "Mythical", dough = "Mythical",
    mammoth = "Mythical", ["t-rex"] = "Mythical", gas = "Mythical", yeti = "Mythical",
    cdk = "Mythical", ["cursed dual katana"] = "Mythical", ttk = "Mythical", ["dark blade"] = "Mythical",
    buddha = "Legendary", portal = "Legendary", rumble = "Legendary", blizzard = "Legendary",
    tushita = "Legendary", yama = "Legendary", ["soul guitar"] = "Legendary",
    ice = "Rare", magma = "Rare", light = "Rare", ["dragon trident"] = "Rare",
}

local function DetectRarity(name, raw)
    local r = Trim(tostring(raw or ""))
    if RARITY_RANK[r] then return r end
    local low = string.lower(tostring(name or ""))
    for k, v in pairs(RARITY_MAP) do
        if string.find(low, k, 1, true) then return v end
    end
    return "Common"
end

function Core.RefreshState()
    local beli, frag, purple = 0, 0, 0
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    if ls then
        for _, v in ipairs(ls:GetChildren()) do
            local n = string.lower(v.Name)
            if string.find(n, "beli", 1, true) or string.find(n, "money", 1, true) then beli = math.max(beli, tonumber(v.Value) or 0) end
            if string.find(n, "frag", 1, true) then frag = math.max(frag, tonumber(v.Value) or 0) end
        end
    end
    local data = LocalPlayer:FindFirstChild("Data")
    local race = "Unknown"
    if data then
        for _, v in ipairs(data:GetChildren()) do
            local n = string.lower(v.Name)
            if string.find(n, "beli", 1, true) then beli = math.max(beli, tonumber(v.Value) or 0) end
            if string.find(n, "frag", 1, true) then frag = math.max(frag, tonumber(v.Value) or 0) end
            if string.find(n, "valor", 1, true) or string.find(n, "purple", 1, true) then purple = math.max(purple, tonumber(v.Value) or 0) end
        end
        if data:FindFirstChild("Race") then race = tostring(data.Race.Value) end
    end
    purple = math.max(purple, tonumber(LocalPlayer:GetAttribute("PurplePoints") or LocalPlayer:GetAttribute("Valor") or 0) or 0)

    local swords, guns, fruits = {}, {}, {}
    local seen = {}
    local function push(cat, name, rar, cnt)
        local n = Trim(name)
        if n == "" then return end
        local r = DetectRarity(n, rar)
        local key = cat .. ":" .. string.lower(n)
        if seen[key] then return end
        seen[key] = true
        local dst = cat == "Sword" and swords or (cat == "Gun" and guns or fruits)
        table.insert(dst, { name = n, rarity = r, count = tonumber(cnt) or 1 })
    end

    local function ingest(tbl)
        if type(tbl) ~= "table" then return end
        for k, v in pairs(tbl) do
            if type(v) == "table" then
                local n = v.Name or v.name or (type(k) == "string" and k or nil)
                local t = string.lower(tostring(v.Type or v.type or ""))
                local cat = string.find(t, "sword", 1, true) and "Sword"
                    or (string.find(t, "gun", 1, true) or string.find(t, "rifle", 1, true) or string.find(t, "bow", 1, true)) and "Gun"
                    or string.find(t, "fruit", 1, true) and "Fruit" or "Sword"
                if n then push(cat, n, v.Rarity or v.rarity, v.Count or v.count or 1) end
            elseif type(k) == "string" and (v == true or (type(v) == "number" and v > 0)) then
                push("Fruit", k, "", type(v) == "number" and v or 1)
            end
        end
    end

    ingest(Core.Invoke("getInventory"))
    ingest(Core.Invoke("getFruitInventory"))
    ingest(Core.Invoke("GetFruits"))

    local v4Check = Core.Invoke("UpgradeRace", "Check")
    local tier = type(v4Check) == "table" and (tonumber(v4Check.Tier or v4Check.Completed or 0) or 0) or 0
    local raceVer = Core.Invoke("Alchemist", "1")
    local v3, v4 = {}, {}
    if race ~= "Unknown" then
        if raceVer == -2 or tier > 0 then table.insert(v3, race) end
        if tier > 0 then table.insert(v4, race .. "(T" .. tier .. ")") end
    end

    local sky = Lighting:FindFirstChildOfClass("Sky")
    local moonFull = sky and (string.find(tostring(sky.MoonTextureId or ""), "9709149431", 1, true) ~= nil) or false
    local ct = Lighting.ClockTime
    local moonMins = (ct >= 18 or ct < 5) and 0 or math.max(0, math.floor(18 - ct))

    local mirage = false
    for _, root in ipairs({ workspace:FindFirstChild("_WorldOrigin"), workspace:FindFirstChild("Map") }) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                local n = string.lower(obj.Name)
                if string.find(n, "mystic", 1, true) or string.find(n, "mirage", 1, true) then mirage = true; break end
            end
        end
        if mirage then break end
    end

    Core.Cache = {
        Beli = beli, Frag = frag, Purple = purple, Race = race,
        V3 = v3, V4 = v4, Swords = swords, Guns = guns, Fruits = fruits,
        MoonFull = moonFull, MoonMins = moonMins, Mirage = mirage, Updated = os.clock(),
    }
end

function Core.FormatItemsReport()
    local f = cfg.Filter.Rarity or "All"
    local c = Core.Cache
    local lines = {
        string.format("Race: %s | V3: %d (%s) | V4: %d (%s)", c.Race, #c.V3, table.concat(c.V3, ",") ~= "" and table.concat(c.V3, ",") or "-", #c.V4, table.concat(c.V4, ",") ~= "" and table.concat(c.V4, ",") or "-"),
        string.format("Beli: %d | Frag: %d | Purple: %d", c.Beli, c.Frag, c.Purple),
        string.format("Filter [%s]:", f),
    }
    local function dump(label, arr)
        local list = {}
        for _, it in ipairs(arr) do
            if f == "All" or it.rarity == f then
                table.insert(list, it.name .. (it.count > 1 and (" x" .. it.count) or ""))
            end
        end
        table.insert(lines, string.format("- %s (%d): %s", label, #list, #list > 0 and table.concat(list, ", ") or "Trống"))
    end
    dump("Fruit", c.Fruits)
    dump("Sword", c.Swords)
    dump("Gun", c.Guns)
    return table.concat(lines, "\n")
end

local function SetNoClip(char, on)
    if not char then return end
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then p.CanCollide = not on end
    end
end

function Core.FlyTo(targetPos, speed)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return false end
    speed = math.clamp(tonumber(speed) or 150, 40, 260)

    local bv = hrp:FindFirstChild("BananaFlyBV") or Instance.new("BodyVelocity")
    bv.Name = "BananaFlyBV"
    bv.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    bv.Parent = hrp

    while RUN_TOKEN == getgenv().KaitunV4Token and cfg.Auto.AutoTrial and hrp.Parent and hum.Health > 0 do
        local d = targetPos - hrp.Position
        if d.Magnitude <= 7 then break end
        SetNoClip(char, true)
        bv.Velocity = d.Unit * speed
        hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z))
        RunService.Heartbeat:Wait()
    end

    bv.Velocity = Vector3.zero
    if bv.Parent then bv:Destroy() end
    SetNoClip(char, false)
    return true
end

function Core.StepTrial()
    local role = Core.Role()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp then return end

    if hrp.Position.Y > 2500 then
        if (role == "Help1" or role == "Help2") and cfg.Auto.AutoResetHlp then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then task.wait(1.5); pcall(function() hum.Health = 0 end) end
        elseif role == "Main" then
            SetStatus("Trong Temple/Trial (" .. Core.Cache.Race .. ")")
            local slot = (cfg.GearSeq[1] == "b") and "Red" or "Blue"
            Core.Invoke("UpgradeRace", "Buy", slot)
        end
        return
    end

    if role ~= "Main" or not cfg.Auto.AutoTrial or Core.Busy.Trial then return end
    Core.Busy.Trial = true
    pcall(function()
        SetStatus("Bay 150 -> Đỉnh Cây Đại Thụ...")
        Core.FlyTo(TREE_TOP_POS, cfg.Auto.FlySpeed)
        if not cfg.Auto.AutoTrial then return end

        local best, bestD = nil, 280
        local keys = { "ancient", "clock", "temple", "trial", "race", "tree", "portal", "entry" }
        for _, root in ipairs({ workspace:FindFirstChild("NPCs"), workspace:FindFirstChild("Map"), workspace }) do
            if root then
                for _, obj in ipairs(root:GetDescendants()) do
                    local low = string.lower(obj.Name)
                    local hit = false
                    for _, k in ipairs(keys) do if string.find(low, k, 1, true) then hit = true; break end end
                    if hit then
                        local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)))
                        if part then
                            local d = (part.Position - hrp.Position).Magnitude
                            if d < bestD then bestD = d; best = { inst = obj, part = part } end
                        end
                    end
                end
            end
        end

        if best then
            SetStatus("Ấn NPC: " .. best.inst.Name)
            Core.FlyTo(best.part.Position + Vector3.new(0, 0, 4), cfg.Auto.FlySpeed)
            local prompt = best.inst:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt then
                pcall(function()
                    if type(fireproximityprompt) == "function" then fireproximityprompt(prompt)
                    else prompt:InputHoldBegin(); task.wait(0.2); prompt:InputHoldEnd() end
                end)
            end
            local click = best.inst:FindFirstChildWhichIsA("ClickDetector", true)
            if click and type(fireclickdetector) == "function" then pcall(function() fireclickdetector(click) end) end
        else
            SetStatus("Thử vào Temple qua entrance...")
            Core.Invoke("requestEntrance", TEMPLE_POS)
        end
    end)
    Core.Busy.Trial = false
end

function Core.StepFruit()
    if not cfg.Auto.AutoFruit or Core.Busy.Fruit then return end
    local now = os.clock()
    if now < Core.Timers.RollCd or (now - Core.Timers.Roll) < 25 then return end
    Core.Busy.Fruit = true
    pcall(function()
        Core.Timers.Roll = os.clock()
        local res = Core.Invoke("Cousin", "Buy") or Core.Invoke("Cousin", "Roll")
        if type(res) == "string" and (string.find(string.lower(res), "wait", 1, true) or string.find(string.lower(res), "hour", 1, true)) then
            Core.Timers.RollCd = os.clock() + 300
            return
        end
        task.wait(0.6)
        for _, bag in ipairs({ LocalPlayer:FindFirstChild("Backpack"), LocalPlayer.Character }) do
            if bag then
                for _, t in ipairs(bag:GetChildren()) do
                    if t:IsA("Tool") and (t:GetAttribute("OriginalName") or string.find(string.lower(t.Name), "fruit", 1, true)) then
                        local orig = Trim(string.gsub(tostring(t:GetAttribute("OriginalName") or t.Name), "%s*Fruit$", ""))
                        Core.Invoke("StoreFruit", orig, t)
                    end
                end
            end
        end
    end)
    Core.Busy.Fruit = false
end

function Core.StepHop(reason)
    if Core.Busy.Hop or (os.clock() - Core.Timers.Hop < (cfg.Hop.Cooldown or 14)) then return end
    Core.Busy.Hop = true; Core.Timers.Hop = os.clock()
    SetStatus("Hop (" .. tostring(reason or "AUTO") .. ")...")
    pcall(function()
        local cands, cursor = {}, ""
        for _ = 1, (cfg.Hop.MaxPages or 6) do
            local q = cursor ~= "" and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
            local raw = Core.HttpGet(string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s", game.PlaceId, q))
            if not raw then break end
            local ok, page = pcall(function() return HttpService:JSONDecode(raw) end)
            if not ok or type(page) ~= "table" or type(page.data) ~= "table" then break end
            for _, s in ipairs(page.data) do
                local id = tostring(s.id or "")
                local p = tonumber(s.playing or 999) or 999
                local mp = tonumber(s.maxPlayers or 12
                                        local mp = tonumber(s.maxPlayers or 12) or 12
                if id ~= "" and id ~= game.JobId and not Core.Visited[id] and p < mp and p <= (cfg.Hop.MaxPlayers or 5) then
                    table.insert(cands, { id = id, p = p })
                end
            end
            if #cands >= 10 then break end
            cursor = tostring(page.nextPageCursor or "")
            if cursor == "" then break end
        end
        table.sort(cands, function(a, b) return a.p < b.p end)
        for i = 1, math.min(#cands, 4) do
            local t = cands[i]
            Core.Visited[t.id] = true
            WriteFile(SYNC_FILE, HttpService:JSONEncode({ placeId = game.PlaceId, jobId = t.id, updated = os.time() }))
            if pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, t.id, LocalPlayer) end) then
                task.wait(5); break
            end
        end
    end)
    Core.Busy.Hop = false
end

-- =========================================================
-- 3. UI (CYBER HUB ZONE POSTER + TOGGLE HÌNH TRÒN + MODAL)
-- =========================================================
pcall(function()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg and pg:FindFirstChild("CyberBananaV4UI") then pg.CyberBananaV4UI:Destroy() end
end)

local THEME = {
    Paper = Color3.fromRGB(246, 248, 244), Dark = Color3.fromRGB(16, 17, 20),
    Card = Color3.fromRGB(18, 19, 22), Lime = Color3.fromRGB(178, 242, 29),
    White = Color3.fromRGB(255, 255, 255), Muted = Color3.fromRGB(190, 198, 206),
    Off = Color3.fromRGB(48, 52, 60), Red = Color3.fromRGB(255, 86, 86),
}

local function Drag(f, h)
    local drag, inp, sp, sf
    h.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            drag = true; sp = i.Position; sf = f.Position
            i.Changed:Connect(function() if i.UserInputState == Enum.UserInputState.End then drag = false end end)
        end
    end)
    h.InputChanged:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then inp = i end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if drag and i == inp then
            local d = i.Position - sp
            f.Position = UDim2.new(sf.X.Scale, sf.X.Offset + d.X, sf.Y.Scale, sf.Y.Offset + d.Y)
        end
    end)
end

local function BuildUI()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local gui = Instance.new("ScreenGui")
    gui.Name = "CyberBananaV4UI"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999999; gui.IgnoreGuiInset = true
    gui.Parent = pg

    local dock = Instance.new("TextButton")
    dock.Size = UDim2.new(0, 128, 0, 28); dock.Position = UDim2.new(0, 10, 0, 10)
    dock.BackgroundColor3 = THEME.Dark; dock.TextColor3 = THEME.Lime; dock.Font = Enum.Font.GothamBlack; dock.TextSize = 10
    dock.Text = "ZONE V4"; dock.Parent = gui
    Instance.new("UICorner", dock).CornerRadius = UDim.new(0, 6)
    local ds = Instance.new("UIStroke"); ds.Color = THEME.Lime; ds.Thickness = 2; ds.Parent = dock
    Drag(dock, dock)

    local poster = Instance.new("Frame")
    poster.Size = UDim2.new(0, 560, 0, 410); poster.Position = UDim2.new(0.5, -280, 0.5, -205)
    poster.BackgroundColor3 = THEME.Paper; poster.BorderSizePixel = 0; poster.Parent = gui
    Instance.new("UICorner", poster).CornerRadius = UDim.new(0, 6)
    Drag(poster, poster)

    local sc = Instance.new("UIScale"); sc.Parent = poster
    local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    sc.Scale = math.clamp(math.min((vp.X - 16) / 560, (vp.Y - 16) / 410), 0.45, 1.0)
    dock.MouseButton1Click:Connect(function() poster.Visible = not poster.Visible end)

    local banner = Instance.new("Frame"); banner.Size = UDim2.new(1, 0, 0, 78); banner.BackgroundColor3 = THEME.Dark; banner.BorderSizePixel = 0; banner.Parent = poster
    local bt = Instance.new("TextLabel"); bt.Size = UDim2.new(1, -110, 0, 34); bt.Position = UDim2.new(0, 12, 0, 6); bt.BackgroundTransparency = 1; bt.TextColor3 = THEME.Lime; bt.Font = Enum.Font.GothamBlack; bt.TextSize = 24; bt.TextXAlignment = Enum.TextXAlignment.Left; bt.Text = "ZONE BLOX FRUITS V4"; bt.Parent = banner
    local pill = Instance.new("Frame"); pill.Size = UDim2.new(0, 180, 0, 22); pill.Position = UDim2.new(0, 12, 0, 44); pill.BackgroundColor3 = THEME.White; pill.Parent = banner
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    local pl = Instance.new("TextLabel"); pl.Size = UDim2.new(1, 0, 1, 0); pl.BackgroundTransparency = 1; pl.TextColor3 = THEME.Dark; pl.Font = Enum.Font.GothamBlack; pl.TextSize = 9; pl.Text = "BANANA/REALKID ENGINE"; pl.Parent = pill

    local closeBtn = Instance.new("TextButton"); closeBtn.Size = UDim2.new(0, 28, 0, 24); closeBtn.Position = UDim2.new(1, -36, 0, 10); closeBtn.BackgroundColor3 = THEME.Lime; closeBtn.TextColor3 = THEME.Dark; closeBtn.Font = Enum.Font.GothamBlack; closeBtn.TextSize = 12; closeBtn.Text = "✕"; closeBtn.Parent = banner
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)
    closeBtn.MouseButton1Click:Connect(function() poster.Visible = false end)

    local stripe = Instance.new("Frame"); stripe.Size = UDim2.new(1, 0, 0, 12); stripe.Position = UDim2.new(0, 0, 0, 78); stripe.BorderSizePixel = 0; stripe.Parent = poster
    local gr = Instance.new("UIGradient"); gr.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, THEME.Lime), ColorSequenceKeypoint.new(0.5, THEME.White), ColorSequenceKeypoint.new(1, THEME.Lime) }); gr.Rotation = 25; gr.Parent = stripe

    local grid = Instance.new("Frame"); grid.Size = UDim2.new(1, -16, 0, 294); grid.Position = UDim2.new(0, 8, 0, 96); grid.BackgroundTransparency = 1; grid.Parent = poster
    local gl = Instance.new("UIGridLayout"); gl.CellSize = UDim2.new(0.5, -5, 0, 94); gl.CellPadding = UDim2.new(0, 10, 0, 6); gl.Parent = grid

    local function card(title, badge, text, getOn, setOn, actTxt, onAct)
        local c = Instance.new("Frame"); c.BackgroundColor3 = THEME.Card; c.BorderSizePixel = 0; c.Parent = grid
        Instance.new("UICorner", c).CornerRadius = UDim.new(0, 6)
        local cs = Instance.new("UIStroke"); cs.Color = THEME.Lime; cs.Thickness = 1.5; cs.Parent = c

        local top = Instance.new("Frame"); top.Size = UDim2.new(1, -8, 0, 22); top.Position = UDim2.new(0, 4, 0, 4); top.BackgroundColor3 = THEME.Lime; top.Parent = c
        Instance.new("UICorner", top).CornerRadius = UDim.new(0, 4)
        local tl = Instance.new("TextLabel"); tl.Size = UDim2.new(0.68, -4, 1, 0); tl.Position = UDim2.new(0, 6, 0, 0); tl.BackgroundTransparency = 1; tl.TextColor3 = THEME.Dark; tl.Font = Enum.Font.GothamBlack; tl.TextSize = 10; tl.TextXAlignment = Enum.TextXAlignment.Left; tl.Text = title; tl.Parent = top
        local bl = Instance.new("TextLabel"); bl.Size = UDim2.new(0.32, -6, 1, 0); bl.Position = UDim2.new(0.68, 0, 0, 0); bl.BackgroundTransparency = 1; bl.TextColor3 = THEME.Dark; bl.Font = Enum.Font.GothamBlack; bl.TextSize = 9; bl.TextXAlignment = Enum.TextXAlignment.Right; bl.Text = badge; bl.Parent = top

        local body = Instance.new("TextLabel"); body.Size = UDim2.new(1, -48, 0, 56); body.Position = UDim2.new(0, 8, 0, 30); body.BackgroundTransparency = 1; body.TextColor3 = THEME.White; body.Font = Enum.Font.GothamBold; body.TextSize = 9; body.TextXAlignment = Enum.TextXAlignment.Left; body.TextYAlignment = Enum.TextYAlignment.Top; body.TextWrapped = true; body.Text = text; body.Parent = c

        if getOn and setOn then
            local tgl = Instance.new("TextButton"); tgl.Size = UDim2.new(0, 26, 0, 26); tgl.Position = UDim2.new(1, -33, 0, 36); tgl.Text = ""; tgl.AutoButtonColor = false; tgl.Parent = c
            Instance.new("UICorner", tgl).CornerRadius = UDim.new(1, 0)
            local ts = Instance.new("UIStroke"); ts.Thickness = 2; ts.Parent = tgl
            local dot = Instance.new("Frame"); dot.Size = UDim2.new(0, 10, 0, 10); dot.Position = UDim2.new(0.5, -5, 0.5, -5); dot.Parent = tgl
            Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
            local function ref()
                local on = getOn()
                TweenService:Create(tgl, TweenInfo.new(0.15), { BackgroundColor3 = on and THEME.Lime or THEME.Off }):Play()
                ts.Color = on and THEME.White or THEME.Muted
                dot.BackgroundColor3 = on and THEME.Dark or THEME.White
            end
            ref()
            tgl.MouseButton1Click:Connect(function() setOn(not getOn()); ref(); SaveCfg(false) end)
        end
        if onAct then
            local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 74, 0, 18); b.Position = UDim2.new(1, -80, 1, -22); b.BackgroundColor3 = THEME.Lime; b.TextColor3 = THEME.Dark; b.Font = Enum.Font.GothamBlack; b.TextSize = 8; b.Text = actTxt; b.Parent = c
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
            b.MouseButton1Click:Connect(onAct)
        end
        return body
    end

    local modal = Instance.new("Frame"); modal.Size = UDim2.new(0, 480, 0, 300); modal.Position = UDim2.new(0.5, -240, 0.5, -150); modal.BackgroundColor3 = THEME.Dark; modal.Visible = false; modal.ZIndex = 20; modal.Parent = gui
    Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 8)
    local ms = Instance.new("UIStroke"); ms.Color = THEME.Lime; ms.Thickness = 2; ms.Parent = modal
    local mClose = Instance.new("TextButton"); mClose.Size = UDim2.new(0, 60, 0, 24); mClose.Position = UDim2.new(1, -70, 0, 8); mClose.BackgroundColor3 = THEME.Lime; mClose.TextColor3 = THEME.Dark; mClose.Font = Enum.Font.GothamBlack; mClose.TextSize = 10; mClose.Text = "ĐÓNG"; mClose.ZIndex = 21; mClose.Parent = modal
    Instance.new("UICorner", mClose).CornerRadius = UDim.new(0, 4)
    mClose.MouseButton1Click:Connect(function() modal.Visible = false end)
    local mScroll = Instance.new("ScrollingFrame"); mScroll.Size = UDim2.new(1, -20, 1, -46); mScroll.Position = UDim2.new(0, 10, 0, 38); mScroll.BackgroundColor3 = THEME.Card; mScroll.ScrollBarThickness = 4; mScroll.CanvasSize = UDim2.new(0, 0, 0, 0); mScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; mScroll.ZIndex = 21; mScroll.Parent = modal
    local mText = Instance.new("TextLabel"); mText.Size = UDim2.new(1, -12, 0, 0); mText.Position = UDim2.new(0, 6, 0, 6); mText.AutomaticSize = Enum.AutomaticSize.Y; mText.BackgroundTransparency = 1; mText.TextColor3 = THEME.White; mText.Font = Enum.Font.Code; mText.TextSize = 10; mText.TextXAlignment = Enum.TextXAlignment.Left; mText.TextYAlignment = Enum.TextYAlignment.Top; mText.TextWrapped = true; mText.ZIndex = 22; mText.Parent = mScroll

    local keyBody = card("KUKEM KEY", cfg.Key.Verified and "OK" or "LOCK", "Key: " .. (cfg.Key.SavedKey ~= "" and cfg.Key.SavedKey or "Chưa nhập"), nil, nil, "REDEEM", function()
        local ok, msg = Core.VerifyKey(cfg.Key.SavedKey)
        cfg.Key.Verified = ok; SaveCfg(true); SetStatus(msg)
        keyBody.Text = (ok and "✔ " or "✖ ") .. msg
    end)
    card("AUTO TRIAL", "150/S", "Bay đỉnh Cây Đại Thụ\nẤn NPC lên Temple", function() return cfg.Auto.AutoTrial end, function(v) cfg.Auto.AutoTrial = v end, nil, nil)
    local itemBody = card("SHOW ITEM", cfg.Filter.Rarity, "Đang tải kho...", nil, nil, "SHOW ITEM", function()
        Core.RefreshState()
        mText.Text = Core.FormatItemsReport()
        modal.Visible = true
    end)
    card("AUTO SAVE", "JSON", "Lưu cấu hình tự động\nKèm Key KuKem", function() return cfg.Auto.AutoSave end, function(v) cfg.Auto.AutoSave = v end, "SAVE", function() SaveCfg(true); SetStatus("Đã lưu config.") end)
    card("FRUIT AUTO", "ROLL", "Tự quay & cất trái\nVào kho Blox Fruits", function() return cfg.Auto.AutoFruit end, function(v) cfg.Auto.AutoFruit = v end, nil, nil)
    local stBody = card("STATUS", "LIVE", Core.Status, nil, nil, "FILTER", function()
        local fs = { "All", "Mythical", "Legendary", "Rare", "Uncommon", "Common" }
        local i = 1; for idx, v in ipairs(fs) do if v == cfg.Filter.Rarity then i = idx; break end end
        cfg.Filter.Rarity = fs[(i % #fs) + 1]; SaveCfg(false)
        itemBody.Text = Core.FormatItemsReport()
        SetStatus("Filter: " .. cfg.Filter.Rarity)
    end)

    Core.OnStatus = function(s) stBody.Text = s end

    local checker = Instance.new("Frame"); checker.Size = UDim2.new(1, 0, 0, 12); checker.Position = UDim2.new(0, 0, 1, -12); checker.BackgroundColor3 = THEME.Dark; checker.BorderSizePixel = 0; checker.Parent = poster
    local cl = Instance.new("UIListLayout"); cl.FillDirection = Enum.FillDirection.Horizontal; cl.Parent = checker
    for i = 1, 46 do
        local sq = Instance.new("Frame"); sq.Size = UDim2.new(1 / 46, 0, 1, 0); sq.BorderSizePixel = 0; sq.BackgroundColor3 = (i % 2 == 0) and THEME.White or THEME.Dark; sq.Parent = checker
    end

    task.spawn(function()
        Core.RefreshState()
        itemBody.Text = Core.FormatItemsReport()
    end)
end

BuildUI()

-- =========================================================
-- 4. MAIN LOOP (TÁCH NHỊP SCAN / TRIAL / FRUIT / HOP)
-- =========================================================
task.spawn(function()
    while RUN_TOKEN == getgenv().KaitunV4Token do
        pcall(Core.StepTrial)
        pcall(Core.StepFruit)

        if os.clock() - Core.Timers.Scan >= 12 then
            Core.Timers.Scan = os.clock()
            pcall(Core.RefreshState)
        end

        if Core.Role() == "Main" and (cfg.Auto.AutoHopMoon or cfg.Auto.AutoHopMir) then
            local needMoon = cfg.Auto.AutoHopMoon and (not Core.Cache.MoonFull and Core.Cache.MoonMins > (cfg.Hop.NearMoonM or 5))
            local needMir  = cfg.Auto.AutoHopMir and (not Core.Cache.Mirage)
            if needMoon or needMir then
                Core.StepHop(needMoon and "MOON" or "MIRAGE")
            end
        end

        if Core.Role() == "Main" and cfg.Auto.AutoTrainV4 and (os.clock() - Core.Timers.TrainY >= 2.2) then
            Core.Timers.TrainY = os.clock()
            local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if hrp and hrp.Position.Y <= 2500 then
                pcall(function()
                    VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                    task.wait(0.08)
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
                end)
            end
        end

        task.wait(1)
    end
end)
