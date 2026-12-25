--[[ Support S || Auto Shoot Mob + Auto Loot (ยิงม่อนออโต้ + เก็บของตก · FreelanceZ / Eclipse Farm)
     - ไฟล์แยกอิสระ (ไม่ทับ/ไม่ชนกับ support_s_warzฟรีแล้น.lua)
     - ปลอดภัยจาก Anti-Cheat (ModuleTripwire): ZERO require() Controller, ZERO FireServer(), ZERO hookmetamethod()
     - ปรับระยะยิงเป็นเมตรจริงของเกม (ม่อนอยู่นอกระยะจะรอจนเดินเข้ามาในระยะแล้วค่อยหันยิง!)
     - เก็บของที่ม่อนทำตกอัตโนมัติ (เดินไปเก็บ + กด E ค้าง / มือถือแตะปุ่มเก็บของ · ไม่ชนกับระบบยิง)
]]

local genv = (getgenv and getgenv()) or _G
if type(genv._SupportS_AutoMob_Cleanup) == "function" then
    pcall(genv._SupportS_AutoMob_Cleanup)
    task.wait(0.12)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local CoreGui = (function()
    local ok, cg = pcall(game.GetService, game, "CoreGui")
    return ok and cg or nil
end)()
local VirtualUser = (function()
    local ok, vu = pcall(game.GetService, game, "VirtualUser")
    return ok and vu or nil
end)()
local VIM = (function()
    local ok, v = pcall(game.GetService, game, "VirtualInputManager")
    return ok and v or nil
end)()

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local RENDER_BIND_NAME = "_SupportS_AutoMob_Loop"
local RENDER_PRECAM_NAME = "_SupportS_AutoMob_PreCam"
local CONFIG_FOLDER = "SupportS_Configs"
local CONFIG_FILE = CONFIG_FOLDER .. "/AutoMob.json"
local STUDS_TO_METERS = 0.28 -- ตรงกับระบบเมตรของ FreelanceZ (1m = ~3.57 studs)

local isMobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local hasMouseMoveRel = (type(mousemoverel) == "function")
local connections, threads = {}, {}
local cleanedUp = false
local Library = nil

local function trackConn(c)
    if c then table.insert(connections, c) end
    return c
end

local function trackThread(fn)
    local t = task.spawn(fn)
    table.insert(threads, t)
    return t
end

local function notify(title, content, dur)
    if Library and type(Library.Notify) == "function" then
        pcall(function()
            Library:Notify({ Title = title, Content = content, Duration = dur or 3 })
        end)
    end
end

local function isPorZMobileDevice()
    local pd = LocalPlayer:GetAttribute("PlayDevice")
    if type(pd) == "string" then
        return pd:lower() == "mobile"
    end
    return isMobile or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

--// =========================================================================
--// STATE & CONFIG SAVE/LOAD
--// =========================================================================
local State = {
    Enabled           = false,
    ToggleKey         = "F6",
    TargetFilter      = "ทั้งหมด (ม่อน + บอส)",
    SearchMode        = "หันหาม่อนอัตโนมัติ 360° (Auto Turn)",
    AimPart           = "หัว (Head)",
    AimMethod         = "อัตโนมัติ (Auto · Mouse + Camera)",
    AimSmooth         = 0.24,
    TurnSpeed         = 28,
    FOVRadius         = 180,
    ShowFOV           = true,
    ShootRangeM       = 35, -- ระยะยิงจริงเป็นเมตร (ม่อนเข้ามา <= ระยะนี้ถึงจะหันยิง!)
    WallCheck         = true,
    StickyTarget      = true,

    -- Human-Like Mode (ฟาร์มเนียนเหมือนคนเล่นเอง)
    HumanLikeMode     = true,
    HumanKite         = true, -- ถอยยิง (S) + สเต็ปหลบซ้ายขวา (A/D) เมื่อม่อนวิ่งประชิด
    KiteDistM         = 6,    -- ระยะที่เริ่มถอยหลบม่อน (เมตร)
    HumanStrafe       = true, -- ขยับซ้าย/ขวาเบาๆ ระหว่างยิง (ไม่ยืนแข็งเป็นหุ่น)
    HumanBurst        = true, -- พักนิ้วสั้นๆ ช่วงยิงยาว + ดีเลย์รีแอคชันตอนเปลี่ยนเป้า
    HumanIdleLook     = true, -- หันมองซ้าย/ขวาเบาๆ ตอนรอม่อนเกิด

    -- Zone Lock (เลือกโซนฟาร์มกันเดินมั่ว)
    FarmZone          = "โซนที่ยืนอยู่ตอนนี้ (Auto Zone)",
    FarmPad           = "ทุกจุดในโซน (All Pads)",
    AnchorRadiusM     = 28, -- รัศมีเขตโซน/จุดปักหมุด (ไม่เดินออกนอกระยะนี้)
    ReturnToZone      = false, -- ปิดไว้เป็นค่าเริ่มต้น (กันเดินชนราว/กำแพง · เปิดเฉพาะตอนยืนกลางลานโล่ง)

    -- Firing
    AutoFire          = true,
    AutoScope         = false, -- เปิด/ปิด ส่องกล้องตอนยิง (คลิกขวา ADS)
    FireMode          = "กดค้างออโต้ (Auto Hold)",
    TapInterval       = 0.14,
    FireTolerancePx   = 48,
    AutoEquipGun      = true,
    AutoWalkToMob     = false,
    WalkStopDistM     = 10,
    MobileFireX       = 0, -- พิกัดปุ่มยิงมือถือที่ตั้งเอง (0 = หาอัตโนมัติ)
    MobileFireY       = 0,

    -- Auto Loot (เก็บของม่อนตก)
    AutoLootEnabled   = true,
    AutoWalkToLoot    = true,
    LootRangeM        = 18,
    LootFilter        = "เก็บทั้งหมด (All Drops)",
    LootBeforeMob     = false, -- ปิด = เก็บของใกล้ตัว/หลังเคลียร์ม่อน · เปิด = เจอของตกเก็บก่อนเสมอ
    LootESPEnabled    = true,
    MobilePickupX     = 0, -- พิกัดปุ่มเก็บของมือถือที่ตั้งเอง (0 = หาอัตโนมัติ)
    MobilePickupY     = 0,

    -- Mob ESP
    MobESPEnabled     = true,
    MobESPMaxDistM    = 75,
    MobHighlight      = not isMobile, -- มือถือปิด Highlight เป็นค่าเริ่มต้นกันแลค
    HideOverlay       = false,

    -- System
    LowLagMode        = isMobile, -- โหมดลื่นลดแลค (เปิดอัตโนมัติบนมือถือ)
    AutoSaveConfig    = true,
    AntiAFK           = true,
}

local lastSavedJson = ""

local function serializeState()
    local data = {}
    for k, v in pairs(State) do
        if type(v) == "boolean" or type(v) == "number" or type(v) == "string" then
            data[k] = v
        end
    end
    return HttpService:JSONEncode(data)
end

local function saveConfig()
    if type(writefile) ~= "function" then return false end
    local ok, encoded = pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" then
            if not isfolder(CONFIG_FOLDER) then makefolder(CONFIG_FOLDER) end
        end
        local j = serializeState()
        writefile(CONFIG_FILE, j)
        return j
    end)
    if ok and type(encoded) == "string" then
        lastSavedJson = encoded
        return true
    end
    return false
end

local function loadConfig()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return false end
    local ok, raw = pcall(function()
        if isfile(CONFIG_FILE) then return readfile(CONFIG_FILE) end
        return nil
    end)
    if not (ok and type(raw) == "string" and #raw > 2) then return false end
    local okDec, dec = pcall(HttpService.JSONDecode, HttpService, raw)
    if not (okDec and type(dec) == "table") then return false end
    for k, v in pairs(dec) do
        if State[k] ~= nil and type(v) == type(State[k]) then
            State[k] = v
        end
    end
    State.Enabled = false
    pcall(function() lastSavedJson = serializeState() end)
    return true
end

local loadedCfg = loadConfig()
pcall(function()
    if lastSavedJson == "" then lastSavedJson = serializeState() end
end)

trackThread(function()
    while not cleanedUp do
        task.wait(1.2)
        if not cleanedUp and State.AutoSaveConfig and type(writefile) == "function" then
            local okJ, curJ = pcall(serializeState)
            if okJ and curJ and curJ ~= lastSavedJson then
                saveConfig()
            end
        end
    end
end)

--// =========================================================================
--// OVERLAY CONTAINER & FOV / STATUS HUD
--// =========================================================================
local function getOverlayParent()
    if type(gethui) == "function" then
        local ok, ui = pcall(gethui)
        if ok and typeof(ui) == "Instance" then return ui end
    end
    if CoreGui and pcall(function() return CoreGui.Name end) then
        return CoreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local overlayFolder = Instance.new("Folder")
overlayFolder.Name = "_SupportS_AutoMob"
overlayFolder.Parent = getOverlayParent()

local hudGui = Instance.new("ScreenGui")
hudGui.Name = "_SupportS_AutoMobGui"
hudGui.IgnoreGuiInset = true
hudGui.ResetOnSpawn = false
hudGui.DisplayOrder = 999990
hudGui.Parent = overlayFolder

local fovCircle = Instance.new("Frame")
fovCircle.Name = "MobFOV"
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.BackgroundTransparency = 1
fovCircle.BorderSizePixel = 0
fovCircle.Visible = false
fovCircle.Parent = hudGui

do
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = fovCircle
end

local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 1.6
fovStroke.Color = Color3.fromRGB(95, 220, 255)
fovStroke.Transparency = 0.2
fovStroke.Parent = fovCircle

local statusBadge = Instance.new("TextLabel")
statusBadge.Name = "MobTargetBadge"
statusBadge.AnchorPoint = Vector2.new(0.5, 0)
statusBadge.Position = UDim2.new(0.5, 0, 1, 8)
statusBadge.Size = UDim2.fromOffset(360, 20)
statusBadge.BackgroundTransparency = 1
statusBadge.Font = Enum.Font.GothamBold
statusBadge.TextSize = 13
statusBadge.TextColor3 = Color3.fromRGB(115, 235, 255)
statusBadge.TextStrokeTransparency = 0.2
statusBadge.Text = ""
statusBadge.Visible = false
statusBadge.Parent = fovCircle

--// =========================================================================
--// MONSTER & DROPPED ITEMS SCANNER
--// =========================================================================
local cachedMobs = {}
local cachedDrops = {}
local currentMob = nil
local mobCounts = { total = 0, alive = 0, inZone = 0, bosses = 0, drops = 0, looted = 0, mode = "กำลังค้นหา...", zonesText = "-" }
local zoneState = {
    zones = {},          -- [zoneNum] = { center = Vector3, radiusM = number, count = number }
    pads = {},           -- ["z_p"] = { center = Vector3, radiusM = number, count = number }
    zoneList = {},       -- sorted zone numbers found in map
    lockedAutoZone = nil,
    customAnchorPos = nil,
    returnPauseUntil = 0,
    walkCheckAt = 0,
    walkCheckPos = nil,
}

local function getEncountersFolder()
    local cm = workspace:FindFirstChild("CustomMap")
    if not cm then return nil end
    local fw = LocalPlayer:GetAttribute("FarmWorld")
    if fw ~= nil then
        local w = cm:FindFirstChild("World0" .. tostring(fw)) or cm:FindFirstChild("World" .. tostring(fw))
        local enc = w and w:FindFirstChild("Encounters")
        if enc then return enc end
    end
    for _, child in ipairs(cm:GetChildren()) do
        local enc = child:FindFirstChild("Encounters")
        if enc and #enc:GetChildren() > 0 then
            return enc
        end
    end
    return nil
end

local function getDropPart(inst)
    if not (inst and inst.Parent) then return nil end
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function refreshDrops()
    local list = {}
    local di = workspace:FindFirstChild("DroppedItems")
    if di then
        for _, child in ipairs(di:GetChildren()) do
            local p = getDropPart(child)
            if p then
                local itemId = tonumber(child:GetAttribute("ItemId")) or tonumber(child.Name) or 0
                local qty = tonumber(child:GetAttribute("Quantity")) or 1
                local isRare = (child:GetAttribute("EclipseRare") == true)
                table.insert(list, {
                    inst = child,
                    part = p,
                    itemId = itemId,
                    qty = qty,
                    isRare = isRare,
                    label = isRare and ("★ RARE #" .. tostring(itemId)) or ("ITEM #" .. tostring(itemId)),
                })
            end
        end
    end
    cachedDrops = list
    mobCounts.drops = #list
end

local function refreshMobs()
    local list = {}
    local aliveCount, bossCount = 0, 0

    -- 1) โลกฟาร์มสุริยุปราคา (Eclipse Farm: CustomMap.World0X.Encounters)
    local enc = getEncountersFolder()
    if enc then
        local kids = enc:GetChildren()
        local zAccum = {}
        local pAccum = {}
        for _, part in ipairs(kids) do
            if part:IsA("BasePart") then
                local zNum = tonumber(part:GetAttribute("Zone")) or 0
                local pNum = tonumber(part:GetAttribute("Pad")) or 0
                if zNum > 0 then
                    local za = zAccum[zNum]
                    if not za then za = { sum = Vector3.zero, pts = {}, n = 0 }; zAccum[zNum] = za end
                    za.sum = za.sum + part.Position
                    za.n = za.n + 1
                    table.insert(za.pts, part.Position)
                    if pNum > 0 then
                        local pk = tostring(zNum) .. "_" .. tostring(pNum)
                        local pa = pAccum[pk]
                        if not pa then pa = { sum = Vector3.zero, pts = {}, n = 0 }; pAccum[pk] = pa end
                        pa.sum = pa.sum + part.Position
                        pa.n = pa.n + 1
                        table.insert(pa.pts, part.Position)
                    end
                end

                local hp = tonumber(part:GetAttribute("HP")) or 0
                local action = tostring(part:GetAttribute("Action") or "")
                if hp > 0 and action ~= "Death" then
                    local maxHp = tonumber(part:GetAttribute("MaxHP")) or hp
                    local isBoss = (part:GetAttribute("Boss") == true) or (part:GetAttribute("WorldBoss") == true) or (maxHp >= 1000)
                    local isWorldBoss = (part:GetAttribute("WorldBoss") == true)
                    local species = tostring(part:GetAttribute("Species") or part.Name)
                    local head = part:FindFirstChild("Head")
                    local body = part:FindFirstChild("Body")
                    if not (head and head:IsA("BasePart")) then head = part end
                    if not (body and body:IsA("BasePart")) then body = part end

                    aliveCount = aliveCount + 1
                    if isBoss then bossCount = bossCount + 1 end
                    table.insert(list, {
                        id = part,
                        root = part,
                        head = head,
                        body = body,
                        name = species,
                        hp = hp,
                        maxHp = maxHp,
                        isBoss = isBoss,
                        isWorldBoss = isWorldBoss,
                        zone = zNum,
                        pad = pNum,
                        source = "Eclipse",
                        model = part,
                    })
                end
            end
        end

        -- อัปเดตจุดศูนย์กลางและรัศมีของแต่ละโซน/จุด (คำนวณจากทุกจุดเกิดทั้งมีชีวิตและรอเกิด)
        local newZones, newPads, zNums = {}, {}, {}
        for zNum, za in pairs(zAccum) do
            local center = za.sum / math.max(za.n, 1)
            local maxR = 12
            for _, pt in ipairs(za.pts) do
                local dM = (pt - center).Magnitude * STUDS_TO_METERS
                if dM > maxR then maxR = dM end
            end
            newZones[zNum] = { center = center, radiusM = maxR + 8, count = za.n }
            table.insert(zNums, zNum)
        end
        table.sort(zNums)
        for pk, pa in pairs(pAccum) do
            local center = pa.sum / math.max(pa.n, 1)
            local maxR = 8
            for _, pt in ipairs(pa.pts) do
                local dM = (pt - center).Magnitude * STUDS_TO_METERS
                if dM > maxR then maxR = dM end
            end
            newPads[pk] = { center = center, radiusM = maxR + 6, count = pa.n }
        end
        zoneState.zones = newZones
        zoneState.pads = newPads
        zoneState.zoneList = zNums
        local zStr = {}
        for _, zn in ipairs(zNums) do table.insert(zStr, "Z" .. tostring(zn)) end
        mobCounts.zonesText = (#zStr > 0) and table.concat(zStr, ", ") or "-"

        cachedMobs = list
        mobCounts.total = #kids
        mobCounts.alive = aliveCount
        mobCounts.bosses = bossCount
        mobCounts.mode = "Eclipse Farm (Encounters)"
        return
    end

    -- 2) แมพ FreelanceZ ทั่วไป (Workspace.EnemyActors)
    local enemyActors = workspace:FindFirstChild("EnemyActors")
    if enemyActors then
        local kids = enemyActors:GetChildren()
        for _, m in ipairs(kids) do
            local hp = tonumber(m:GetAttribute("Health"))
            local hum = m:FindFirstChildOfClass("Humanoid")
            if hp == nil and hum then hp = hum.Health end
            if type(hp) == "number" and hp > 0 then
                local maxHp = tonumber(m:GetAttribute("MaxHealth")) or (hum and hum.MaxHealth) or hp
                local isBoss = (maxHp >= 500) or (m:GetAttribute("Boss") == true)
                local head = m:FindFirstChild("Head", true)
                if not (head and head:IsA("BasePart")) then head = nil end
                local root = (m:IsA("Model") and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)) or m:FindFirstChildWhichIsA("BasePart", true)
                local body = m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso") or root
                if root then
                    aliveCount = aliveCount + 1
                    if isBoss then bossCount = bossCount + 1 end
                    table.insert(list, {
                        id = m,
                        root = root,
                        head = head or root,
                        body = body or root,
                        name = isBoss and ("BOSS " .. m.Name) or m.Name,
                        hp = hp,
                        maxHp = maxHp,
                        isBoss = isBoss,
                        isWorldBoss = false,
                        source = "EnemyActors",
                        model = m,
                    })
                end
            end
        end
        cachedMobs = list
        mobCounts.total = #kids
        mobCounts.alive = aliveCount
        mobCounts.bosses = bossCount
        mobCounts.mode = "FreelanceZ (EnemyActors)"
        return
    end

    -- 3) โหมดสำรอง: NPC / ซอมบี้ทั่วไป
    local plrChars = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then plrChars[p.Character] = true end
    end
    local scanFolders = { workspace }
    for _, fn in ipairs({ "Zombies", "Enemies", "Mobs", "Monsters", "NPCs", "Bots", "Bosses" }) do
        local f = workspace:FindFirstChild(fn)
        if f then table.insert(scanFolders, f) end
    end
    local seen = {}
    for _, container in ipairs(scanFolders) do
        for _, m in ipairs(container:GetChildren()) do
            if m:IsA("Model") and not seen[m] and not plrChars[m] and not Players:GetPlayerFromCharacter(m) then
                local hum = m:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
                    local head = m:FindFirstChild("Head") or root
                    local body = m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso") or root
                    if root then
                        seen[m] = true
                        local isBoss = hum.MaxHealth >= 500
                        aliveCount = aliveCount + 1
                        if isBoss then bossCount = bossCount + 1 end
                        table.insert(list, {
                            id = m,
                            root = root,
                            head = head,
                            body = body,
                            name = (hum.DisplayName ~= "" and hum.DisplayName) or m.Name,
                            hp = hum.Health,
                            maxHp = hum.MaxHealth,
                            isBoss = isBoss,
                            isWorldBoss = false,
                            source = "NPC",
                            model = m,
                        })
                    end
                end
            end
        end
    end
    cachedMobs = list
    mobCounts.total = aliveCount
    mobCounts.alive = aliveCount
    mobCounts.bosses = bossCount
    mobCounts.mode = aliveCount > 0 and "Generic NPC" or "ยังไม่พบม่อนในแมพ"
end

trackThread(function()
    while not cleanedUp do
        pcall(refreshMobs)
        pcall(refreshDrops)
        task.wait(State.LowLagMode and 0.40 or 0.28)
    end
end)

--// =========================================================================
--// CROSSHAIR, WALL CHECK & TARGET PICKER
--// =========================================================================
local cachedCrosshair = nil
local lastChLookup = 0

local function getAimCenter(cam)
    local vp = cam.ViewportSize
    local now = os.clock()
    if (not cachedCrosshair or not cachedCrosshair.Parent) and (now - lastChLookup) >= 1.0 then
        lastChLookup = now
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local wh = pg and pg:FindFirstChild("WeaponHud")
        cachedCrosshair = wh and wh:FindFirstChild("Crosshair", true) or nil
    end
    local ch = cachedCrosshair
    if ch and ch.Parent and ch:IsA("GuiObject") and ch.Visible then
        local sg = ch:FindFirstAncestorOfClass("ScreenGui")
        if sg and sg.Enabled then
            local inset = GuiService:GetGuiInset()
            local cx = ch.AbsolutePosition.X + ch.AbsoluteSize.X * 0.5 + inset.X
            local cy = ch.AbsolutePosition.Y + ch.AbsoluteSize.Y * 0.5 + inset.Y
            if math.abs(cx - vp.X * 0.5) <= 50 and cy >= vp.Y * 0.15 and cy <= vp.Y * 0.85 then
                return Vector2.new(cx, cy)
            end
        end
    end
    return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = false
rayParams.IgnoreWater = true

local cachedStaticIgnores = {}
local lastStaticIgnoreAt = 0
local mobVisCache = setmetatable({}, { __mode = "k" })

local function getBaseIgnoreList(includeEncounters)
    local now = os.clock()
    if (now - lastStaticIgnoreAt) >= 1.5 then
        lastStaticIgnoreAt = now
        table.clear(cachedStaticIgnores)
        for _, fn in ipairs({ "PorZHitboxes", "FarmVisuals", "Tracers", "Shells", "DroppedItems" }) do
            local f = workspace:FindFirstChild(fn)
            if f then table.insert(cachedStaticIgnores, f) end
        end
    end
    local ignore = {}
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    if workspace.CurrentCamera then table.insert(ignore, workspace.CurrentCamera) end
    for i = 1, #cachedStaticIgnores do
        local f = cachedStaticIgnores[i]
        if f and f.Parent then table.insert(ignore, f) end
    end
    if includeEncounters then
        local enc = getEncountersFolder()
        if enc then table.insert(ignore, enc) end
    end
    return ignore
end

local function isMobVisible(camPos, targetPos, mobModel)
    if not State.WallCheck then return true end
    local now = os.clock()
    local cached = mobVisCache[mobModel]
    if cached and (now - cached.t) < (State.LowLagMode and 0.22 or 0.14) then
        return cached.v
    end

    local ignore = getBaseIgnoreList(false)
    table.insert(ignore, mobModel)
    rayParams.FilterDescendantsInstances = ignore

    local origin = camPos
    local result = false
    for _ = 1, 4 do
        local delta = targetPos - origin
        if delta.Magnitude <= 1.0 then
            result = true
            break
        end
        local hit = workspace:Raycast(origin, delta, rayParams)
        if not hit then
            result = true
            break
        end
        local inst = hit.Instance
        if not inst or inst == mobModel or inst:IsDescendantOf(mobModel) then
            result = true
            break
        end
        if inst:IsA("Terrain") then
            result = false
            break
        end
        local pass = (not inst.CanCollide and inst.Transparency >= 0.65)
        if not pass and not inst.CanCollide then
            local low = inst.Name:lower()
            if low:find("leaf") or low:find("bush") or low:find("grass") or low:find("foliage") or low:find("effect") then
                pass = true
            end
        end
        if pass then
            table.insert(ignore, inst)
            rayParams.FilterDescendantsInstances = ignore
            origin = hit.Position + delta.Unit * 0.2
        else
            result = false
            break
        end
    end
    mobVisCache[mobModel] = { v = result, t = now }
    return result
end

local function isMobAliveNow(mob)
    if not (mob and mob.root and mob.root.Parent) then return false end
    if mob.source == "Eclipse" then
        local hp = tonumber(mob.root:GetAttribute("HP")) or 0
        local act = tostring(mob.root:GetAttribute("Action") or "")
        mob.hp = hp
        return hp > 0 and act ~= "Death"
    elseif mob.source == "EnemyActors" then
        local hp = tonumber(mob.model:GetAttribute("Health"))
        if hp == nil then
            local h = mob.model:FindFirstChildOfClass("Humanoid")
            hp = h and h.Health or 0
        end
        mob.hp = hp
        return hp > 0
    else
        local h = mob.model:FindFirstChildOfClass("Humanoid")
        mob.hp = h and h.Health or 0
        return mob.hp > 0
    end
end

local function parseSelectedZoneNum()
    local fz = tostring(State.FarmZone or "")
    local n = tonumber(fz:match("Zone (%d+)"))
    if n then return n end
    if fz == "โซนที่ยืนอยู่ตอนนี้ (Auto Zone)" then
        return zoneState.lockedAutoZone
    end
    return nil
end

local function parseSelectedPadNum()
    local fp = tostring(State.FarmPad or "")
    return tonumber(fp:match("Pad (%d+)"))
end

local function detectNearestZone(pos)
    if not pos then return nil end
    local bestZ, bestD = nil, math.huge
    for zNum, zInfo in pairs(zoneState.zones) do
        local d = (zInfo.center - pos).Magnitude
        if d < bestD then
            bestD = d
            bestZ = zNum
        end
    end
    return bestZ
end

local function lockCurrentSpotOrZone(forceNotify)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    zoneState.customAnchorPos = hrp.Position
    if forceNotify then
        zoneState.userPinnedAnchor = true
    end
    local nearZ = detectNearestZone(hrp.Position)
    if nearZ then
        zoneState.lockedAutoZone = nearZ
    end
    if forceNotify then
        local zTag = nearZ and (" · ใกล้ Zone " .. tostring(nearZ)) or ""
        notify("ปักหมุดจุดฟาร์ม", string.format("ปักหมุดพิกัด (%d, %d, %d) เรียบร้อย%s", math.floor(hrp.Position.X), math.floor(hrp.Position.Y), math.floor(hrp.Position.Z), zTag), 3)
    end
end

local function getActiveZoneBounds()
    local fz = tostring(State.FarmZone or "")
    if fz == "ทุกโซน (All Zones)" then
        return nil, nil, "ทุกโซน"
    end
    if fz == "จุดที่ปักหมุดไว้ (Custom Anchor)" then
        if zoneState.customAnchorPos then
            return zoneState.customAnchorPos, tonumber(State.AnchorRadiusM) or 28, "จุดปักหมุด"
        end
        return nil, nil, "จุดปักหมุด (ยังไม่ปัก)"
    end
    local zNum = parseSelectedZoneNum()
    if zNum then
        local pNum = parseSelectedPadNum()
        if pNum then
            local pInfo = zoneState.pads[tostring(zNum) .. "_" .. tostring(pNum)]
            if pInfo then
                return pInfo.center, math.max(pInfo.radiusM, tonumber(State.AnchorRadiusM) or 28), string.format("Zone %d · Pad %d", zNum, pNum)
            end
        end
        local zInfo = zoneState.zones[zNum]
        if zInfo then
            return zInfo.center, math.max(zInfo.radiusM, tonumber(State.AnchorRadiusM) or 28), "Zone " .. tostring(zNum)
        end
        return nil, nil, "Zone " .. tostring(zNum)
    end
    -- Fallback ถ้าแมพไม่มีข้อมูล Zone แต่เลือก Auto Zone ให้ใช้พิกัดจุดปักหมุดแทน
    if zoneState.customAnchorPos then
        return zoneState.customAnchorPos, tonumber(State.AnchorRadiusM) or 28, "โซนที่ยืนอยู่"
    end
    return nil, nil, "Auto Zone"
end

local function isPosInsideFarmZone(pos)
    if not pos then return false end
    local center, radiusM = getActiveZoneBounds()
    if not center or not radiusM then return true end
    local dM = (Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)).Magnitude * STUDS_TO_METERS
    return dM <= radiusM
end

local function passesZoneFilter(mob)
    local fz = tostring(State.FarmZone or "")
    if fz == "ทุกโซน (All Zones)" then
        return true
    end
    if fz == "จุดที่ปักหมุดไว้ (Custom Anchor)" then
        return isPosInsideFarmZone(mob.root.Position)
    end
    local wantZ = parseSelectedZoneNum()
    if mob.source == "Eclipse" and wantZ then
        if mob.zone ~= wantZ then
            return false
        end
        local wantP = parseSelectedPadNum()
        if wantP and mob.pad ~= wantP then
            return false
        end
        return true
    end
    return isPosInsideFarmZone(mob.root.Position)
end

local function passesMobFilter(mob)
    if not passesZoneFilter(mob) then
        return false
    end
    if State.TargetFilter == "เฉพาะบอส (Boss Only)" then
        return mob.isBoss == true
    elseif State.TargetFilter == "เฉพาะม่อนธรรมดา (Mob Only)" then
        return mob.isBoss ~= true
    end
    return true
end

local function getMobAimPoint(mob, distM)
    local head = (mob.head and mob.head.Parent) and mob.head or mob.root
    local body = (mob.body and mob.body.Parent) and mob.body or mob.root
    if State.AimPart == "ตัว (Body)" then
        return body, body.Position
    elseif State.AimPart == "หัว (ใกล้) · ตัว (ไกล)" then
        if distM <= 18 then
            return head, head.Position
        else
            return body, body.Position
        end
    end
    return head, head.Position
end

local function evaluateMob(mob, cam, myPos, aimCenter)
    if not isMobAliveNow(mob) then return nil end
    if not passesMobFilter(mob) then return nil end

    local distStuds = (mob.root.Position - myPos).Magnitude
    local distM = distStuds * STUDS_TO_METERS
    -- ม่อนอยู่นอกระยะที่ตั้งไว้ → ยังไม่หันและยังไม่ยิง รอจนเดินเข้ามาในระยะ!
    if distM > (tonumber(State.ShootRangeM) or 35) then
        return nil
    end

    local part, aimPos = getMobAimPoint(mob, distM)
    if not isMobVisible(cam.CFrame.Position, aimPos, mob.model) then
        if part ~= mob.body and mob.body and mob.body.Parent and isMobVisible(cam.CFrame.Position, mob.body.Position, mob.model) then
            part = mob.body
            aimPos = mob.body.Position
        else
            return nil
        end
    end

    local screenPt, onScreen = cam:WorldToViewportPoint(aimPos)
    local inFront = screenPt.Z > 0
    local screenDist = inFront and (Vector2.new(screenPt.X, screenPt.Y) - aimCenter).Magnitude or math.huge

    if State.SearchMode == "ยิงเฉพาะในวง FOV (FOV Only)" then
        if (not inFront) or (not onScreen) or screenDist > State.FOVRadius then
            return nil
        end
    end

    local partRad = math.max(part.Size.X, part.Size.Y, part.Size.Z) * 0.45
    local projRad = inFront and math.clamp((partRad / math.max(screenPt.Z, 1)) * (cam.ViewportSize.Y * 0.65), 8, 120) or 0

    return {
        mob = mob,
        part = part,
        aimPos = aimPos,
        distStuds = distStuds,
        distM = distM,
        screenPt = Vector2.new(screenPt.X, screenPt.Y),
        inFront = inFront,
        onScreen = onScreen,
        screenDist = screenDist,
        projRad = projRad,
    }
end

local function pickBestMob(cam, myPos, aimCenter)
    if State.StickyTarget and currentMob then
        local evalCur = evaluateMob(currentMob, cam, myPos, aimCenter)
        if evalCur then
            if State.TargetFilter ~= "เน้นบอสก่อน (Boss First)" or currentMob.isBoss then
                return evalCur
            end
        end
    end

    -- กรองระยะทางแบบไวก่อน แล้วค่อยยิง Raycast เช็คกำแพงเฉพาะตัวที่ใกล้สุด 6 ตัว (ลดแลคกว่าเดิม 50 เท่า!)
    local maxRangeM = tonumber(State.ShootRangeM) or 35
    local bossFirst = (State.TargetFilter == "เน้นบอสก่อน (Boss First)")
    local pre = {}

    for _, mob in ipairs(cachedMobs) do
        if isMobAliveNow(mob) and passesMobFilter(mob) then
            local distM = (mob.root.Position - myPos).Magnitude * STUDS_TO_METERS
            if distM <= maxRangeM then
                local sc = distM + ((bossFirst and not mob.isBoss) and 10000 or 0)
                table.insert(pre, { mob = mob, score = sc })
            end
        end
    end
    if #pre == 0 then return nil end
    table.sort(pre, function(a, b) return a.score < b.score end)

    local best = nil
    local bestScore = math.huge
    local fovOnly = (State.SearchMode == "ยิงเฉพาะในวง FOV (FOV Only)")
    local maxChecks = math.min(#pre, State.LowLagMode and 4 or 7)

    for i = 1, maxChecks do
        local mob = pre[i].mob
        local info = evaluateMob(mob, cam, myPos, aimCenter)
        if info then
            local score = fovOnly and info.screenDist or info.distM
            if bossFirst and not mob.isBoss then
                score = score + 10000
            end
            if score < bestScore then
                bestScore = score
                best = info
            end
            if not fovOnly and i >= 2 and best then
                break
            end
        end
    end
    return best
end

--// =========================================================================
--// SAFE INPUT-ONLY CONTROLS: FIRE, WALK (W), INTERACT (E / MOBILE PICKUP)
--// =========================================================================
local ctrlState = {
    firing = false,
    scoping = false,
    walkingW = false,
    walkingS = false,
    walkingA = false,
    walkingD = false,
    holdingE = false,
    lastShotAt = 0,
    lastTapAt = 0,
    lastEquipAt = 0,
    subX = 0,
    subY = 0,
    touchSeq = 7800,
    fireTouchId = nil,
    fireTouchPos = nil,
    scopeTouchId = nil,
    scopeTouchPos = nil,
    pickupTouchId = nil,
    pickupTouchPos = nil,
    fireBtnCache = nil,
    scopeBtnCache = nil,
    pickupBtnCache = nil,
    -- Auto Loot state
    lootTarget = nil,
    lootWalkStartAt = 0,
    lootHoldStartAt = 0,
    lootCooldown = setmetatable({}, { __mode = "k" }),
    -- Human-Like state
    lastMobId = nil,
    targetSwitchAt = 0,
    reactUntil = 0,
    fireReadySince = 0,
    fireHesitateSec = 0.06,
    sprayStartAt = 0,
    sprayLimitSec = 2.6,
    burstPauseUntil = 0,
    strafeDir = 0, -- -1 = A, 0 = none, 1 = D
    strafeNextAt = 0,
    idleLookNextAt = 0,
    idleLookEndAt = 0,
    idleLookVelX = 0,
    swayPhase = math.random() * 6.28,
    -- Mobile Touch-Drag Look & Calibration
    lookTouchActive = false,
    lookAnchorX = 0,
    lookAnchorY = 0,
    lookCurX = 0,
    lookCurY = 0,
    lookStartAt = 0,
    lookStartVec = nil,
    touchLookFailed = false,
    movePadCache = nil,
    walkPadPos = nil,
    lastCamAimCF = nil,
    calibratingFire = false,
    calibratingPickup = false,
}

local MOBILE_IGNORE_NAMES = {
    "reload", "jump", "crouch", "prone", "sprint", "move", "pad", "thumbstick",
    "menu", "bag", "inv", "chat", "emote", "setting", "shop", "support", "close", "cancel",
    "pin", "ping", "mark", "waypoint", "shield", "heal", "bandage", "aimfire", "mount", "horse", "shoulder",
    "ปักหมุด", "ตั้งโล่", "ปั้มยา", "รีโหลด", "กระโดด", "นั่ง", "นอน", "เล็งยิง", "กระเป๋า", "ผู้เล่น", "สลับไหล่", "ชื่อเพื่อน",
}

local function hasIgnoredButtonText(obj)
    local function checkTxt(s)
        if type(s) ~= "string" or s == "" then return false end
        local low = s:lower()
        for _, bad in ipairs({ "ปักหมุด", "ตั้งโล่", "ปั้มยา", "รีโหลด", "กระโดด", "นั่ง", "นอน", "เล็งยิง", "กระเป๋า", "ผู้เล่น", "สลับไหล่", "ชื่อเพื่อน", "ping", "mark", "reload", "jump" }) do
            if low:find(bad, 1, true) then return true end
        end
        return false
    end
    if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and checkTxt(obj.Text) then
        return true
    end
    for _, ch in ipairs(obj:GetChildren()) do
        if ch:IsA("TextLabel") and checkTxt(ch.Text) then
            return true
        end
    end
    return false
end

local function climbToButtonContainer(obj)
    if obj:IsA("GuiButton") then return obj end
    local cur = obj.Parent
    for _ = 1, 3 do
        if not cur or cur:IsA("ScreenGui") then break end
        if cur:IsA("GuiButton") then
            return cur
        end
        if cur:IsA("GuiObject") then
            local sz = cur.AbsoluteSize
            if sz.X >= 32 and sz.Y >= 32 and sz.X <= 220 and sz.Y <= 220 then
                return cur
            end
        end
        cur = cur.Parent
    end
    return obj
end

local function findTouchButton(cacheKey, names, labelWords)
    local cached = ctrlState[cacheKey]
    if cached and cached.Parent and cached:IsA("GuiObject") and cached.Visible then
        local sg = cached:FindFirstAncestorOfClass("ScreenGui")
        if sg and sg.Enabled and cached.AbsoluteSize.X >= 20 and cached.AbsoluteSize.X <= 280 and not hasIgnoredButtonText(cached) then
            return cached
        end
    end
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return nil end

    local best, bestScore = nil, -1
    for _, sg in ipairs(pg:GetChildren()) do
        if sg:IsA("ScreenGui") and sg.Enabled then
            local sgLow = sg.Name:lower()
            if not (sgLow:find("supports", 1, true) or sgLow:find("support s", 1, true) or sgLow == "chat" or sgLow == "bubblechat" or sgLow == "freecam") then
                local isTouchGuiBonus = (sgLow:find("touch", 1, true) or sgLow:find("hud", 1, true) or sgLow:find("control", 1, true)) and 50 or 0
                for _, d in ipairs(sg:GetDescendants()) do
                    if d:IsA("GuiObject") and d.Visible then
                        local sz = d.AbsoluteSize
                        if sz.X >= 18 and sz.Y >= 14 and sz.X <= 260 and sz.Y <= 260 then
                            local low = d.Name:lower()
                            local ignored = false
                            for _, bad in ipairs(MOBILE_IGNORE_NAMES) do
                                if low:find(bad, 1, true) then
                                    ignored = true
                                    break
                                end
                            end
                            if not ignored and not hasIgnoredButtonText(d) then
                                local score = -1
                                for _, wanted in ipairs(names) do
                                    if low == wanted then
                                        score = math.max(score, 200)
                                    elseif low:find(wanted, 1, true) then
                                        score = math.max(score, 120)
                                    end
                                end
                                if score < 0 and labelWords and (d:IsA("TextButton") or d:IsA("TextLabel")) then
                                    local txt = tostring(d.Text or ""):lower()
                                    for idx, lw in ipairs(labelWords) do
                                        if txt == lw then
                                            score = math.max(score, 160 - idx * 5)
                                        elseif txt:find(lw, 1, true) then
                                            score = math.max(score, 110 - idx * 5)
                                        end
                                    end
                                end
                                if score > 0 then
                                    local targetObj = climbToButtonContainer(d)
                                    if not hasIgnoredButtonText(targetObj) then
                                        score = score + isTouchGuiBonus
                                        if targetObj:IsA("GuiButton") then score = score + 30 end
                                        if score > bestScore then
                                            bestScore = score
                                            best = targetObj
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if best then
        ctrlState[cacheKey] = best
    end
    return best
end

local function getTouchCenterXY(btn)
    -- ใน Roblox ค่า GuiObject.AbsolutePosition จะอ้างอิงใต้ Topbar เสมอ (แม้ ScreenGui.IgnoreGuiInset = true จะติดลบด้านบน)
    -- ดังนั้นการแปลงไปเป็นพิกัดเต็มจอของ VIM:SendTouchEvent ต้องบวก GuiService:GetGuiInset() เสมอ!
    local inset = GuiService:GetGuiInset()
    local cx = math.floor(btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5 + inset.X + 0.5)
    local cy = math.floor(btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5 + inset.Y + 0.5)
    return cx, cy
end

local function resolveMobileFireXY()
    -- 1) ถ้าผู้ใช้แตะตั้งจุดปุ่มยิงเองไว้แล้ว ใช้พิกัดนั้นตรงๆ 100%
    local ux = tonumber(State.MobileFireX) or 0
    local uy = tonumber(State.MobileFireY) or 0
    if ux > 10 and uy > 10 then
        return math.floor(ux + 0.5), math.floor(uy + 0.5)
    end
    -- 2) ค้นหาปุ่มยิงจริง (ยิงขวา / Fire / ยิงซ้าย / FireLeft) ข้ามปักหมุดและเล็งยิง
    local btn = findTouchButton("fireBtnCache", { "fire", "fireleft", "primaryfire", "shoot", "attack" }, { "ยิงขวา", "ยิงซ้าย", "fire", "shoot" })
    if btn then
        return getTouchCenterXY(btn)
    end
    -- 3) สำรองจากผังปุ่ม FreelanceZ จริงบนมือถือ: ปุ่ม "ยิงขวา" วงกลมใหญ่ฝั่งขวาล่าง (ไม่บวก inset เพราะ vp เต็มจอแล้ว)
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(844, 390)
    return math.floor(vp.X * 0.87 + 0.5), math.floor(vp.Y * 0.73 + 0.5)
end

local function nextTouchId()
    ctrlState.touchSeq = ctrlState.touchSeq + 1
    if ctrlState.touchSeq > 7940 then ctrlState.touchSeq = 7801 end
    return ctrlState.touchSeq
end

local function isScreenPointClearOfGui(sx, sy)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return true end
    local inset = GuiService:GetGuiInset()
    local gx = sx - inset.X
    local gy = sy - inset.Y
    local ok, objs = pcall(pg.GetGuiObjectsAtPosition, pg, gx, gy)
    if not (ok and type(objs) == "table") then return true end
    for _, obj in ipairs(objs) do
        if obj and obj.Visible then
            local sg = obj:FindFirstAncestorOfClass("ScreenGui")
            if sg and sg.Enabled then
                local sgLow = sg.Name:lower()
                if not sgLow:find("fovgui", 1, true) then
                    if obj:IsA("GuiButton") or obj:IsA("TextBox") then
                        return false
                    end
                    local sz = obj.AbsoluteSize
                    if obj.Active and sz.X <= 300 and sz.Y <= 300 and sz.X >= 14 and sz.Y >= 14 then
                        return false
                    end
                    if (sgLow:find("touch", 1, true) or sgLow:find("supports", 1, true) or sgLow:find("support s", 1, true))
                        and sz.X <= 260 and sz.Y <= 260 and sz.X >= 16 and sz.Y >= 16
                        and (obj.BackgroundTransparency < 0.95 or obj:IsA("ImageLabel") or obj:IsA("TextLabel"))
                    then
                        return false
                    end
                end
            end
        end
    end
    return true
end

local SAFE_LOOK_RATIOS = {
    -- จำกัดเฉพาะฝั่งขวาของจอ (x >= 0.53) เท่านั้น! ห้ามแตะฝั่งซ้ายเด็ดขาดเพราะฝั่งซ้ายเป็นจอยเดิน (กันเดินถอยหลังเอง!)
    { 0.55, 0.44 },
    { 0.57, 0.53 },
    { 0.54, 0.52 },
    { 0.56, 0.36 },
    { 0.61, 0.36 },
    { 0.61, 0.60 },
    { 0.75, 0.42 },
}

local function findSafeEmptyLookAnchor(cam)
    local vp = cam.ViewportSize
    for _, r in ipairs(SAFE_LOOK_RATIOS) do
        local ax = math.floor(vp.X * r[1] + 0.5)
        local ay = math.floor(vp.Y * r[2] + 0.5)
        -- ตรวจทั้งจุดกลางและรอบๆ ±22px เพื่อรับประกัน 100% ว่าจะไม่ไปโดนปุ่ม ปักหมุด / รีโหลด / ตั้งโล่ / จอยเดิน!
        if isScreenPointClearOfGui(ax, ay)
            and isScreenPointClearOfGui(ax + 22, ay)
            and isScreenPointClearOfGui(ax - 22, ay)
            and isScreenPointClearOfGui(ax, ay + 18)
            and isScreenPointClearOfGui(ax, ay - 18)
        then
            return ax, ay
        end
    end
    -- ถ้าพื้นที่ว่างฝั่งขวาถูกเมนูบังหมด ให้คืน nil เพื่อไม่ไปแตะมั่วโดนปุ่มหรือจอยเดินฝั่งซ้าย!
    return nil, nil
end

local function endMobileTouchLook()
    if not ctrlState.lookTouchActive then return end
    local x, y = ctrlState.lookCurX, ctrlState.lookCurY
    ctrlState.lookTouchActive = false
    ctrlState.lookStartAt = 0
    ctrlState.lookStartVec = nil
    if VIM then
        pcall(function() VIM:SendTouchEvent(7950, 2, x, y) end)
    end
end

local function stepMobileTouchLook(cam, dxPx, dyPx)
    if not VIM or ctrlState.touchLookFailed then return false end

    if not ctrlState.lookTouchActive then
        local ax, ay = findSafeEmptyLookAnchor(cam)
        if not (ax and ay) then return false end
        ctrlState.lookAnchorX = ax
        ctrlState.lookAnchorY = ay
        ctrlState.lookCurX = ax
        ctrlState.lookCurY = ay
        ctrlState.lookStartAt = os.clock()
        ctrlState.lookStartVec = cam.CFrame.LookVector
        local ok = pcall(function() VIM:SendTouchEvent(7950, 0, ax, ay) end)
        if not ok then return false end
        ctrlState.lookTouchActive = true
    else
        -- เช็คอัตโนมัติ: ถ้าลากนิ้วไป 0.35 วิแล้วกล้องจริงไม่ขยับเลย (ตัวรันมือถือไม่ส่ง Delta) ให้สลับไปหมุน Camera CFrame ทันที!
        if ctrlState.lookStartAt > 0 and (os.clock() - ctrlState.lookStartAt) >= 0.35 and ctrlState.lookStartVec then
            local movedDot = ctrlState.lookStartVec:Dot(cam.CFrame.LookVector)
            if movedDot > 0.99985 and (math.abs(dxPx) + math.abs(dyPx)) >= 2 then
                ctrlState.touchLookFailed = true
                endMobileTouchLook()
                return false
            end
            ctrlState.lookStartAt = 0
            ctrlState.lookStartVec = nil
        end
    end

    local nx = ctrlState.lookCurX + dxPx
    local ny = ctrlState.lookCurY + dyPx
    -- กันลากออกนอกโซนว่างไปทับปุ่มข้างเคียง (เช่น ปักหมุด / รีโหลด)
    if math.abs(nx - ctrlState.lookAnchorX) > 72
        or math.abs(ny - ctrlState.lookAnchorY) > 52
        or not isScreenPointClearOfGui(math.floor(nx + 0.5), math.floor(ny + 0.5))
    then
        endMobileTouchLook()
        return true
    end

    ctrlState.lookCurX = nx
    ctrlState.lookCurY = ny
    pcall(function() VIM:SendTouchEvent(7950, 1, math.floor(nx + 0.5), math.floor(ny + 0.5)) end)
    return true
end

local function setAutoFireHolding(wantDown)
    if wantDown then
        ctrlState.lastShotAt = os.clock()
    end
    if wantDown == ctrlState.firing then return end

    if isPorZMobileDevice() then
        if not VIM then return end
        if wantDown then
            local cx, cy = resolveMobileFireXY()
            if not (cx and cy and cx > 0 and cy > 0) then return end
            local tid = nextTouchId()
            if pcall(function() VIM:SendTouchEvent(tid, 0, cx, cy) end) then
                ctrlState.firing = true
                ctrlState.fireTouchId = tid
                ctrlState.fireTouchPos = Vector2.new(cx, cy)
            end
        else
            local tid, pos = ctrlState.fireTouchId, ctrlState.fireTouchPos
            ctrlState.firing = false
            ctrlState.fireTouchId = nil
            ctrlState.fireTouchPos = nil
            ctrlState.lastShotAt = os.clock()
            if tid and pos then
                pcall(function() VIM:SendTouchEvent(tid, 2, pos.X, pos.Y) end)
            end
        end
        return
    end

    if VIM then
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(960, 540)
        local cx, cy = math.floor(vp.X * 0.5), math.floor(vp.Y * 0.5)
        if pcall(function() VIM:SendMouseButtonEvent(cx, cy, 0, wantDown == true, game, 0) end) then
            ctrlState.firing = (wantDown == true)
            if not wantDown then ctrlState.lastShotAt = os.clock() end
            return
        end
    end
    if wantDown and type(mouse1press) == "function" then
        if pcall(mouse1press) then ctrlState.firing = true end
    elseif (not wantDown) and type(mouse1release) == "function" then
        pcall(mouse1release)
        ctrlState.firing = false
        ctrlState.lastShotAt = os.clock()
    else
        ctrlState.firing = false
    end
end

local function setAutoScopeHolding(wantDown)
    local down = (wantDown == true)
    if down == ctrlState.scoping then return end

    if isPorZMobileDevice() then
        if not VIM then return end
        if down then
            local btn = findTouchButton("scopeBtnCache", { "aim", "scope", "ads" }, { "เล็ง", "aim", "scope" })
            if not btn then return end
            local cx, cy = getTouchCenterXY(btn)
            local tid = nextTouchId()
            if pcall(function() VIM:SendTouchEvent(tid, 0, cx, cy) end) then
                ctrlState.scoping = true
                ctrlState.scopeTouchId = tid
                ctrlState.scopeTouchPos = Vector2.new(cx, cy)
            end
        else
            local tid, pos = ctrlState.scopeTouchId, ctrlState.scopeTouchPos
            ctrlState.scoping = false
            ctrlState.scopeTouchId = nil
            ctrlState.scopeTouchPos = nil
            if tid and pos then
                pcall(function() VIM:SendTouchEvent(tid, 2, pos.X, pos.Y) end)
            end
        end
        return
    end

    -- PC: คลิกขวา (button = 1) เพื่อส่องกล้อง ADS
    if VIM then
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(960, 540)
        local cx, cy = math.floor(vp.X * 0.5), math.floor(vp.Y * 0.5)
        if pcall(function() VIM:SendMouseButtonEvent(cx, cy, 1, down, game, 0) end) then
            ctrlState.scoping = down
            return
        end
    end
    if down and type(mouse2press) == "function" then
        if pcall(mouse2press) then ctrlState.scoping = true end
    elseif (not down) and type(mouse2release) == "function" then
        pcall(mouse2release)
        ctrlState.scoping = false
    else
        ctrlState.scoping = false
    end
end

local function setMoveKey(field, keyCode, wantDown)
    if isPorZMobileDevice() then return end
    local down = (wantDown == true)
    if down == ctrlState[field] then return end
    if VIM then
        if pcall(function() VIM:SendKeyEvent(down, keyCode, false, game) end) then
            ctrlState[field] = down
            return
        end
    end
    ctrlState[field] = false
end

local function resolveMobileWalkPadXY()
    local cached = ctrlState.movePadCache
    if cached and cached.Parent and cached:IsA("GuiObject") and cached.Visible then
        local sg = cached:FindFirstAncestorOfClass("ScreenGui")
        if sg and sg.Enabled and cached.AbsoluteSize.X >= 45 then
            return getTouchCenterXY(cached)
        end
    end
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, sg in ipairs(pg:GetChildren()) do
            if sg:IsA("ScreenGui") and sg.Enabled then
                local sgLow = sg.Name:lower()
                if sgLow:find("touch", 1, true) or sgLow:find("hud", 1, true) or sgLow:find("control", 1, true) then
                    for _, d in ipairs(sg:GetDescendants()) do
                        if d:IsA("GuiObject") and d.Visible then
                            local sz = d.AbsoluteSize
                            if sz.X >= 55 and sz.Y >= 55 and sz.X <= 260 and sz.Y <= 260 then
                                local low = d.Name:lower()
                                if low:find("movepad", 1, true) or low:find("thumbstick", 1, true) or low:find("joystick", 1, true) then
                                    ctrlState.movePadCache = d
                                    return getTouchCenterXY(d)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(844, 390)
    -- ตำแหน่งจอย "เดิน" จริงฝั่งซ้ายล่างของ FreelanceZ (ไม่บวก inset เพราะ vp เต็มจอแล้ว)
    return math.floor(vp.X * 0.24 + 0.5), math.floor(vp.Y * 0.76 + 0.5)
end

local function setWalkForward(wantWalk, targetWorldPos)
    if isPorZMobileDevice() then
        -- มือถือ FreelanceZ: ลากจอยเดินฝั่งซ้าย (touchId 7960) ตามทิศกล้องจริงของเกมไปยังเป้าหมายโดยตรง (ไม่เดินสวน/ไม่ถอยหลัง!)
        if not VIM then return end
        local down = (wantWalk == true)
        if not down then
            if not ctrlState.walkingW then return end
            local pos = ctrlState.walkPadPos
            ctrlState.walkingW = false
            ctrlState.walkPadPos = nil
            ctrlState.walkPadOrigin = nil
            if pos then
                pcall(function() VIM:SendTouchEvent(7960, 2, pos.X, pos.Y) end)
            end
            return
        end

        local joyX, joyY = 0, -1
        if targetWorldPos then
            local ch = LocalPlayer.Character
            local myHrp = ch and ch:FindFirstChild("HumanoidRootPart")
            local rawLook = ctrlState.rawCamLook
            if myHrp and rawLook then
                local flatDir = Vector3.new(targetWorldPos.X - myHrp.Position.X, 0, targetWorldPos.Z - myHrp.Position.Z)
                local flatFwd = Vector3.new(rawLook.X, 0, rawLook.Z)
                if flatDir.Magnitude > 0.2 and flatFwd.Magnitude > 0.05 then
                    flatDir = flatDir.Unit
                    flatFwd = flatFwd.Unit
                    local flatRight = Vector3.new(-flatFwd.Z, 0, flatFwd.X)
                    joyX = math.clamp(flatDir:Dot(flatRight), -1, 1)
                    joyY = math.clamp(-flatDir:Dot(flatFwd), -1, 1)
                end
            end
        end

        if not ctrlState.walkingW then
            local padX, padY = resolveMobileWalkPadXY()
            local nx = math.floor(padX + joyX * 52 + 0.5)
            local ny = math.floor(padY + joyY * 52 + 0.5)
            local ok = pcall(function()
                VIM:SendTouchEvent(7960, 0, padX, padY)
                VIM:SendTouchEvent(7960, 1, nx, ny)
            end)
            if ok then
                ctrlState.walkingW = true
                ctrlState.walkPadOrigin = Vector2.new(padX, padY)
                ctrlState.walkPadPos = Vector2.new(nx, ny)
            end
        elseif ctrlState.walkPadOrigin then
            local ox, oy = ctrlState.walkPadOrigin.X, ctrlState.walkPadOrigin.Y
            local nx = math.floor(ox + joyX * 52 + 0.5)
            local ny = math.floor(oy + joyY * 52 + 0.5)
            if (not ctrlState.walkPadPos) or (math.abs(nx - ctrlState.walkPadPos.X) >= 4 or math.abs(ny - ctrlState.walkPadPos.Y) >= 4) then
                ctrlState.walkPadPos = Vector2.new(nx, ny)
                pcall(function() VIM:SendTouchEvent(7960, 1, nx, ny) end)
            end
        end
        return
    end
    if wantWalk then setMoveKey("walkingS", Enum.KeyCode.S, false) end
    setMoveKey("walkingW", Enum.KeyCode.W, wantWalk)
end

local function setWalkBackward(wantBack)
    if wantBack then setMoveKey("walkingW", Enum.KeyCode.W, false) end
    setMoveKey("walkingS", Enum.KeyCode.S, wantBack)
end

local function setStrafeKeys(dir)
    -- dir: -1 = A (ซ้าย), 1 = D (ขวา), 0 = หยุดสเต็ป
    if dir == -1 then
        setMoveKey("walkingD", Enum.KeyCode.D, false)
        setMoveKey("walkingA", Enum.KeyCode.A, true)
    elseif dir == 1 then
        setMoveKey("walkingA", Enum.KeyCode.A, false)
        setMoveKey("walkingD", Enum.KeyCode.D, true)
    else
        setMoveKey("walkingA", Enum.KeyCode.A, false)
        setMoveKey("walkingD", Enum.KeyCode.D, false)
    end
end

local function stopAllMovementKeys()
    if ctrlState.walkingW then setWalkForward(false) end
    setMoveKey("walkingS", Enum.KeyCode.S, false)
    setMoveKey("walkingA", Enum.KeyCode.A, false)
    setMoveKey("walkingD", Enum.KeyCode.D, false)
end

local function isPickupPromptVisible()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local gui = pg and pg:FindFirstChild("PorZPickup")
    if not (gui and gui:IsA("ScreenGui") and gui.Enabled) then return false end
    local pr = gui:FindFirstChild("Prompt")
    if pr and pr:IsA("GuiObject") then
        return pr.Visible == true
    end
    for _, d in ipairs(gui:GetChildren()) do
        if d:IsA("GuiObject") and d.Visible then
            return true
        end
    end
    return false
end

local function resolveMobilePickupXY(allowPromptFallback)
    local ux = tonumber(State.MobilePickupX) or 0
    local uy = tonumber(State.MobilePickupY) or 0
    if ux > 10 and uy > 10 then
        return math.floor(ux + 0.5), math.floor(uy + 0.5)
    end
    local btn = findTouchButton("pickupBtnCache", { "pickup", "interact" }, { "เก็บของ", "เก็บ", "pickup" })
    if btn then
        return getTouchCenterXY(btn)
    end
    -- ถ้าป้าย PorZPickup กำลังโชว์อยู่จริง (= ShowWhen "Interact" เปิดแล้ว) แต่หาชื่อปุ่มไม่เจอ ให้กดพิกัดมาตรฐานปุ่ม "เก็บของ" (1393/1920, 470/1080)
    if allowPromptFallback then
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(844, 390)
        return math.floor(vp.X * 0.7255 + 0.5), math.floor(vp.Y * 0.435 + 0.5)
    end
    return nil, nil
end

local function tryAttachMobilePickupTouch()
    if not (isPorZMobileDevice() and VIM) or ctrlState.pickupTouchId ~= nil then return false end
    local now = os.clock()
    if (now - (ctrlState.lastPickupBtnTry or 0)) < 0.08 then return false end
    ctrlState.lastPickupBtnTry = now
    local cx, cy = resolveMobilePickupXY(isPickupPromptVisible())
    if cx and cy and cx > 0 and cy > 0 then
        local tid = nextTouchId()
        if pcall(function() VIM:SendTouchEvent(tid, 0, cx, cy) end) then
            ctrlState.pickupTouchId = tid
            ctrlState.pickupTouchPos = Vector2.new(cx, cy)
            return true
        end
    end
    return false
end

local function setInteractHolding(wantHold)
    local down = (wantHold == true)
    if not VIM then
        ctrlState.holdingE = false
        return
    end

    -- บนมือถือ FreelanceZ: ห้ามส่ง SendKeyEvent เด็ดขาด! เพราะเกมจะสลับเป็นโหมด PC แล้วซ่อนปุ่มมือถือ (ยิงขวา/เก็บของ) ทั้งหมด!
    if isPorZMobileDevice() then
        if down then
            if ctrlState.pickupTouchId == nil then
                if tryAttachMobilePickupTouch() then
                    ctrlState.holdingE = true
                end
            else
                ctrlState.holdingE = true
            end
        else
            local tid, pos = ctrlState.pickupTouchId, ctrlState.pickupTouchPos
            ctrlState.holdingE = false
            ctrlState.pickupTouchId = nil
            ctrlState.pickupTouchPos = nil
            if tid and pos then
                pcall(function() VIM:SendTouchEvent(tid, 2, pos.X, pos.Y) end)
            end
        end
        return
    end

    -- บน PC: กดค้างปุ่ม E ตามปกติ
    if down == ctrlState.holdingE then return end
    if pcall(function() VIM:SendKeyEvent(down, Enum.KeyCode.E, false, game) end) then
        ctrlState.holdingE = down
    else
        ctrlState.holdingE = false
    end
end

local function tapSingleShot()
    local now = os.clock()
    if (now - ctrlState.lastTapAt) < math.max(0.06, tonumber(State.TapInterval) or 0.14) then
        return
    end
    ctrlState.lastTapAt = now
    ctrlState.lastShotAt = now
    task.spawn(function()
        setAutoFireHolding(true)
        task.wait(0.032)
        if not cleanedUp then
            setAutoFireHolding(false)
        end
    end)
end

local function ensureGunEquipped()
    if not State.AutoEquipGun then return end
    local char = LocalPlayer.Character
    if not char then return end
    local slot = tonumber(char:GetAttribute("WeaponSlot"))
    if slot == nil or slot == 1 or slot == 2 then return end

    local now = os.clock()
    if (now - ctrlState.lastEquipAt) < 1.0 then return end
    ctrlState.lastEquipAt = now

    local targetSlot = 1
    local w1 = tonumber(char:GetAttribute("Weapon1"))
    local w2 = tonumber(char:GetAttribute("Weapon2"))
    if (not w1 or w1 <= 0) and (w2 and w2 > 0) then
        targetSlot = 2
    end

    if isPorZMobileDevice() then
        if not VIM then return end
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local hud = pg and pg:FindFirstChild("Hud")
        local btn = hud and hud:FindFirstChild("Slot" .. tostring(targetSlot), true)
        if btn and btn:IsA("GuiObject") and btn.Visible then
            local cx, cy = getTouchCenterXY(btn)
            task.spawn(function()
                pcall(function()
                    VIM:SendTouchEvent(7790, 0, cx, cy)
                    task.wait(0.035)
                    VIM:SendTouchEvent(7790, 2, cx, cy)
                end)
            end)
        end
        return
    end

    local kc = (targetSlot == 2) and Enum.KeyCode.Two or Enum.KeyCode.One
    if VIM then
        task.spawn(function()
            pcall(function()
                VIM:SendKeyEvent(true, kc, false, game)
                task.wait(0.02)
                VIM:SendKeyEvent(false, kc, false, game)
            end)
        end)
    end
end

local function stopAllAutoActions()
    if ctrlState.firing then setAutoFireHolding(false) end
    if ctrlState.scoping then setAutoScopeHolding(false) end
    endMobileTouchLook()
    stopAllMovementKeys()
    if ctrlState.holdingE then setInteractHolding(false) end
    ctrlState.subX = 0
    ctrlState.subY = 0
    ctrlState.lootTarget = nil
    ctrlState.lootHoldStartAt = 0
    ctrlState.lastMobId = nil
    ctrlState.sprayStartAt = 0
    ctrlState.lastCamAimCF = nil
    ctrlState.activeLootTargetPos = nil
    currentMob = nil
end

pcall(function() trackConn(UserInputService.WindowFocusReleased:Connect(stopAllAutoActions)) end)
pcall(function() trackConn(UserInputService.TextBoxFocused:Connect(stopAllAutoActions)) end)

--// =========================================================================
--// CAMERA AIM HELPER & AUTO LOOT PICKER
--// =========================================================================
local function shouldUseMouseMove()
    if isPorZMobileDevice() then return false end
    if State.AimMethod == "Mouse (mousemoverel · PC)" then
        return hasMouseMoveRel
    elseif State.AimMethod == "Camera (CFrame · มือถือ/ทั่วไป)" then
        return false
    end
    return hasMouseMoveRel and UserInputService.MouseEnabled and (UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter)
end

local function shouldUseMobileTouchLook()
    if not (isPorZMobileDevice() and VIM) then return false end
    if State.AimMethod == "Camera (CFrame · มือถือ/ทั่วไป)" then
        return false
    end
    if ctrlState.touchLookFailed then
        return false
    end
    if State.AimMethod == "Touch Drag (มือถือ FreelanceZ · แนะนำ)" then
        return true
    end
    -- Auto: ถ้าเป็นแมพ FreelanceZ (มี WeaponSlot / TpsCamera) ใช้ Touch Drag บนพื้นที่ว่างก่อน (และสลับ CFrame อัตโนมัติถ้าตัวรันไม่รับ)
    local ch = LocalPlayer.Character
    return (ch ~= nil and ch:GetAttribute("WeaponSlot") ~= nil)
end

local function aimCameraAtWorldPos(cam, aimCenter, worldPos, dt, smoothOverride, humanJitter)
    local isHuman = (State.HumanLikeMode == true)
    local smooth = math.clamp(tonumber(smoothOverride or State.AimSmooth) or 0.24, 0.02, 1.0)
    local targetPos = worldPos

    -- โหมดเนียนเหมือนคน: ใส่จังหวะขยับข้อมือช้าๆ เป็นคลื่นนุ่มนวล (ไม่ล็อคพิกเซลตายตัวเหมือนบอท)
    if isHuman and humanJitter then
        local t = os.clock() + ctrlState.swayPhase
        local swayX = math.sin(t * 2.3) * 0.22 + math.sin(t * 5.1) * 0.08
        local swayY = math.cos(t * 1.9) * 0.16
        local swayZ = math.cos(t * 2.7) * 0.22
        targetPos = targetPos + Vector3.new(swayX, swayY, swayZ)
    end

    local screenPt, _ = cam:WorldToViewportPoint(targetPos)
    local inFront = screenPt.Z > 0
    local screenDist = inFront and (Vector2.new(screenPt.X, screenPt.Y) - aimCenter).Magnitude or math.huge

    local useMouse = shouldUseMouseMove()
    local useTouchLook = (not useMouse) and shouldUseMobileTouchLook()
    local didTouchOrMouse = false

    if useMouse or useTouchLook then
        local rawX, rawY = 0, 0
        local maxPx = isHuman and 46 or 160
        local maxPy = isHuman and 34 or 140
        -- ค่อยๆ เร่งความเร็วหันกล้องหลังเปลี่ยนเป้า 0.18 วิ (ไม่กระตุกฟลิคทันทีแบบบอท)
        local ramp = 1.0
        if isHuman and ctrlState.targetSwitchAt > 0 then
            ramp = math.clamp((os.clock() - ctrlState.targetSwitchAt) / 0.18, 0.25, 1.0)
        end

        if inFront and screenDist <= math.max(cam.ViewportSize.X * 0.48, 450) then
            local dx = screenPt.X - aimCenter.X
            local dy = screenPt.Y - aimCenter.Y
            -- เดดโซนเล็กๆ 3.5px ในโหมดคน เพื่อไม่ให้เป้าสั่นจี๋เวลาตรงตัวม่อนแล้ว
            local dead = isHuman and 3.5 or 1.2
            local gain = math.clamp(smooth * (isHuman and 0.42 or 0.72), 0.02, 0.78) * ramp
            rawX = (math.abs(dx) >= dead) and math.clamp(dx * gain, -maxPx, maxPx) or 0
            rawY = (math.abs(dy) >= dead) and math.clamp(dy * gain, -maxPy, maxPy) or 0
        else
            local localDir = cam.CFrame:VectorToObjectSpace((targetPos - cam.CFrame.Position).Unit)
            local yawRad = math.atan2(localDir.X, -localDir.Z)
            local pitchRad = math.asin(math.clamp(localDir.Y, -1, 1))
            local turnMult = math.clamp(tonumber(State.TurnSpeed) or 28, 10, 120) * (isHuman and 0.65 or 1.0) * ramp
            rawX = math.clamp(yawRad * turnMult * 4.0, -maxPx, maxPx)
            rawY = math.clamp(-pitchRad * turnMult * 2.4, -maxPy, maxPy)
        end
        ctrlState.subX = ctrlState.subX + rawX
        ctrlState.subY = ctrlState.subY + rawY
        local mx = (ctrlState.subX >= 0) and math.floor(ctrlState.subX) or math.ceil(ctrlState.subX)
        local my = (ctrlState.subY >= 0) and math.floor(ctrlState.subY) or math.ceil(ctrlState.subY)
        ctrlState.subX = ctrlState.subX - mx
        ctrlState.subY = ctrlState.subY - my
        if mx ~= 0 or my ~= 0 then
            if useMouse then
                pcall(mousemoverel, mx, my)
                didTouchOrMouse = true
            else
                -- มือถือ FreelanceZ: ลากนิ้วบนพื้นที่ว่างที่ตรวจแล้วว่าไม่ทับปุ่ม (ไม่โดนปักหมุดแน่นอน!)
                didTouchOrMouse = stepMobileTouchLook(cam, math.clamp(mx * 0.75, -32, 32), math.clamp(my * 0.75, -22, 22))
            end
        else
            didTouchOrMouse = true
        end
    end

    if not didTouchOrMouse then
        endMobileTouchLook()
        local camPos = cam.CFrame.Position
        if (targetPos - camPos).Magnitude > 0.5 then
            local goalCF = CFrame.lookAt(camPos, targetPos)
            local isPorZMob = isPorZMobileDevice() and (LocalPlayer.Character ~= nil and LocalPlayer.Character:GetAttribute("WeaponSlot") ~= nil)
            if isPorZMob then
                -- มือถือ FreelanceZ: รักษาทิศกล้องต่อเนื่องไม่ให้ TpsCamera ดีดกลับ + รีคำนวณระยะเป้าหลังหมุนทันที!
                local baseCF = ctrlState.lastCamAimCF or cam.CFrame
                local curCF = CFrame.lookAt(camPos, camPos + baseCF.LookVector)
                local alpha = math.clamp(1 - math.pow(1 - math.max(smooth, 0.35), dt * 60), 0.12, 1)
                local nextCF = (smooth >= 0.95 and not isHuman) and goalCF or curCF:Lerp(goalCF, alpha)
                cam.CFrame = nextCF
                ctrlState.lastCamAimCF = nextCF
            elseif smooth >= 0.98 and not isHuman then
                cam.CFrame = goalCF
            else
                local effSmooth = isHuman and math.min(smooth, 0.35) or smooth
                local alpha = math.clamp(1 - math.pow(1 - effSmooth, dt * 60), 0.02, 1)
                cam.CFrame = cam.CFrame:Lerp(goalCF, alpha)
            end
            -- คำนวณตำแหน่งเป้าบนจอใหม่หลังหันกล้องแล้ว เพื่อให้เช็ค readyToFire แล้วยิงออกได้จริง!
            screenPt, _ = cam:WorldToViewportPoint(targetPos)
            inFront = screenPt.Z > 0
            screenDist = inFront and (Vector2.new(screenPt.X, screenPt.Y) - aimCenter).Magnitude or math.huge
        end
    else
        ctrlState.lastCamAimCF = nil
    end

    return inFront, screenDist
end

local walkRayParams = RaycastParams.new()
walkRayParams.FilterType = Enum.RaycastFilterType.Exclude
walkRayParams.RespectCanCollide = true
walkRayParams.IgnoreWater = true

local function isWalkPathClear(hrpPos, targetPos)
    if not (hrpPos and targetPos) then return false end
    -- ห้ามเดินหาเป้าที่อยู่คนละชั้น / ระดับความสูงต่างกันมาก (เช่น อยู่บนระเบียงแต่ม่อน/ของอยู่ด้านล่าง)
    if math.abs(targetPos.Y - hrpPos.Y) > 7.5 then
        return false
    end
    local flat = Vector3.new(targetPos.X - hrpPos.X, 0, targetPos.Z - hrpPos.Z)
    local flatLen = flat.Magnitude
    if flatLen < 1.5 then return true end
    local dir = flat.Unit

    -- ข้าม Encounters (Hitbox ม่อน) ด้วย เพื่อไม่ให้ตัวม่อนที่เพิ่งตาย/เกิดขวางการเดินไปเก็บของตก!
    walkRayParams.FilterDescendantsInstances = getBaseIgnoreList(true)

    -- 1) เช็คกำแพง / เสา / ราวเหล็กขวางตรงหน้าระดับเอว (+0.4) และระดับอก (+1.5)
    local probeDist = math.min(flatLen - 0.5, 5.5)
    if probeDist > 0.8 then
        local hitLow = workspace:Raycast(hrpPos + Vector3.new(0, 0.4, 0), dir * probeDist, walkRayParams)
        if hitLow and hitLow.Instance and hitLow.Instance.CanCollide then
            return false
        end
        local hitHigh = workspace:Raycast(hrpPos + Vector3.new(0, 1.5, 0), dir * probeDist, walkRayParams)
        if hitHigh and hitHigh.Instance and hitHigh.Instance.CanCollide then
            return false
        end
    end

    -- 2) เช็คว่าข้างหน้ามีพื้นรองรับ (กันเดินตกขอบเกาะ/เหว!)
    local ahead = hrpPos + dir * math.min(flatLen, 3.8) + Vector3.new(0, 1.0, 0)
    local groundHit = workspace:Raycast(ahead, Vector3.new(0, -14, 0), walkRayParams)
    if not groundHit then
        return false
    end
    return true
end

local function resetWalkStuckTracker()
    zoneState.walkCheckAt = 0
    zoneState.walkCheckPos = nil
end

local function checkWalkStuck(hrpPos)
    local now = os.clock()
    if not zoneState.walkCheckPos or zoneState.walkCheckAt == 0 then
        zoneState.walkCheckPos = hrpPos
        zoneState.walkCheckAt = now
        return false
    end
    if (now - zoneState.walkCheckAt) >= 0.65 then
        local moved = (Vector3.new(hrpPos.X - zoneState.walkCheckPos.X, 0, hrpPos.Z - zoneState.walkCheckPos.Z)).Magnitude
        zoneState.walkCheckPos = hrpPos
        zoneState.walkCheckAt = now
        if moved < 1.2 then
            return true
        end
    end
    return false
end

local function pickBestDrop(myPos)
    if not State.AutoLootEnabled then return nil end
    local now = os.clock()
    local maxRangeM = State.AutoWalkToLoot and (tonumber(State.LootRangeM) or 18) or 3.5
    local rareOnly = (State.LootFilter == "เฉพาะของแรร์ (Rare Only)")

    -- ถ้ายังมีเป้าหมายเดิมอยู่และยังไม่หมดเวลา ยึดตัวเดิมก่อนจะได้ไม่ส่ายไปมา (ต้องอยู่ในโซนและอยู่ระดับเดียวกันด้วย!)
    local cur = ctrlState.lootTarget
    if cur and cur.inst and cur.inst.Parent and cur.part and cur.part.Parent then
        local cd = ctrlState.lootCooldown[cur.inst]
        if (not cd or now >= cd) and (not rareOnly or cur.isRare) and isPosInsideFarmZone(cur.part.Position) then
            local dM = (cur.part.Position - myPos).Magnitude * STUDS_TO_METERS
            if dM <= maxRangeM + 2 and (dM <= 3.5 or math.abs(cur.part.Position.Y - myPos.Y) <= 7.5) then
                return cur, dM
            end
        end
    end

    local best, bestDistM = nil, math.huge
    for _, drop in ipairs(cachedDrops) do
        if drop.inst and drop.inst.Parent and drop.part and drop.part.Parent then
            local cd = ctrlState.lootCooldown[drop.inst]
            if (not cd or now >= cd) and (not rareOnly or drop.isRare) and isPosInsideFarmZone(drop.part.Position) then
                local dM = (drop.part.Position - myPos).Magnitude * STUDS_TO_METERS
                if dM <= maxRangeM and dM < bestDistM and (dM <= 3.5 or math.abs(drop.part.Position.Y - myPos.Y) <= 7.5) then
                    bestDistM = dM
                    best = drop
                end
            end
        end
    end
    return best, bestDistM
end

local function stepAutoLoot(cam, hrp, hum, aimCenter, dt, showCircle)
    local drop, distM = pickBestDrop(hrp.Position)
    if not drop then
        if ctrlState.holdingE then setInteractHolding(false) end
        if ctrlState.walkingW then setWalkForward(false) end
        ctrlState.lootTarget = nil
        ctrlState.lootHoldStartAt = 0
        ctrlState.activeLootTargetPos = nil
        return false
    end

    local now = os.clock()
    if ctrlState.lootTarget ~= drop then
        -- ถ้าของชิ้นเก่าหายไปจากโลก = เก็บสำเร็จแล้ว!
        if ctrlState.lootTarget and ctrlState.lootTarget.inst and not ctrlState.lootTarget.inst.Parent then
            mobCounts.looted = mobCounts.looted + 1
        end
        ctrlState.lootTarget = drop
        ctrlState.lootWalkStartAt = now
        ctrlState.lootHoldStartAt = 0
        if ctrlState.holdingE then setInteractHolding(false) end
    end

    -- หยุดยิงและปล่อยปุ่มส่องกล้อง/ถอย/สเต็ปก่อนเก็บของ (DroppedItemController มี FireBlockSeconds = 0.5 วิหลังยิง!)
    if ctrlState.firing then
        setAutoFireHolding(false)
    end
    if ctrlState.scoping then setAutoScopeHolding(false) end
    if ctrlState.walkingS then setWalkBackward(false) end
    if ctrlState.walkingA or ctrlState.walkingD then setStrafeKeys(0) end

    local itemPos = drop.part.Position
    ctrlState.activeLootTargetPos = itemPos
    local inFront, screenDist = aimCameraAtWorldPos(cam, aimCenter, itemPos, dt, 0.95, false)

    -- ถ้าอยู่ไกลกว่า 2.0m และเปิดเดินไปเก็บ: เดินเข้าไปให้ถึงระยะเก็บชัวร์ๆ (มุมกล้อง FPS ของเกมเก็บได้แค่ <= 3.0m!)
    if distM > 2.0 and State.AutoWalkToLoot then
        if ctrlState.holdingE then setInteractHolding(false) end
        ctrlState.lootHoldStartAt = 0

        if (not isWalkPathClear(hrp.Position, itemPos)) or (ctrlState.walkingW and checkWalkStuck(hrp.Position)) or (now - ctrlState.lootWalkStartAt) > 4.5 then
            ctrlState.lootCooldown[drop.inst] = now + 8
            setWalkForward(false)
            resetWalkStuckTracker()
            ctrlState.lootTarget = nil
            ctrlState.activeLootTargetPos = nil
            return false
        end

        -- บนมือถือเดินด้วยจอย 2D ตรงไปหา itemPos ได้ทันทีไม่ว่าจะหันทางไหน; บน PC เดิน W เมื่อหันหน้าตรงของแล้ว
        local wantW = isPorZMobileDevice() or (inFront and screenDist <= 320)
        setWalkForward(wantW, itemPos)
        if not wantW then resetWalkStuckTracker() end

        if showCircle then
            fovStroke.Color = Color3.fromRGB(90, 245, 150)
            statusBadge.Visible = true
            statusBadge.TextColor3 = Color3.fromRGB(120, 255, 175)
            statusBadge.Text = string.format("เดินไปเก็บ %s x%d · %.1fm", drop.label, drop.qty, distM)
        end
        return true
    end

    -- อยู่ในระยะเก็บแล้ว (<= 3.9m) → หยุดเดิน รอพ้น FireBlockSeconds (0.52s) แล้วกด E / ปุ่มเก็บของค้าง!
    if ctrlState.walkingW then setWalkForward(false); resetWalkStuckTracker() end

    if distM > 3.9 then
        ctrlState.activeLootTargetPos = nil
        return false
    end

    local sinceShot = now - ctrlState.lastShotAt
    local promptUp = isPickupPromptVisible()
    -- กดเก็บทันทีเมื่อป้าย PorZPickup เด้งขึ้นบนจอ หรือของอยู่ใกล้ในระยะหยิบ (ส่ง KeyCode.E ทั้ง PC และมือถือ!)
    if sinceShot >= 0.55 and (promptUp or distM <= 3.6) then
        if ctrlState.lootHoldStartAt == 0 then
            ctrlState.lootHoldStartAt = now
        end
        setInteractHolding(true)

        -- HoldSeconds ของเกมคือ 0.4s: ถ้ากดค้างเกิน 1.45s แล้วยังไม่หาย (เช่น กระเป๋าเต็ม) ให้ข้ามชั่วคราว 8 วิ
        if (now - ctrlState.lootHoldStartAt) > 1.45 then
            setInteractHolding(false)
            ctrlState.lootCooldown[drop.inst] = now + 8
            ctrlState.lootTarget = nil
            ctrlState.lootHoldStartAt = 0
        end
    else
        if ctrlState.holdingE then setInteractHolding(false) end
    end

    if showCircle then
        fovStroke.Color = Color3.fromRGB(90, 245, 150)
        statusBadge.Visible = true
        statusBadge.TextColor3 = Color3.fromRGB(120, 255, 175)
        statusBadge.Text = string.format("กำลังเก็บ %s x%d · %.1fm", drop.label, drop.qty, distM)
    end
    return true
end

--// =========================================================================
--// MAIN RENDER LOOP (SHOOT MOB IN RANGE + AUTO LOOT)
--// =========================================================================
-- Priority Camera+1 (201): จับทิศกล้องจริงจาก TpsCamera + หันกล้องใส่ของตกก่อน DroppedItemController.PreRender ทำงาน!
pcall(function() RunService:UnbindFromRenderStep(RENDER_PRECAM_NAME) end)
RunService:BindToRenderStep(RENDER_PRECAM_NAME, Enum.RenderPriority.Camera.Value + 1, function()
    if cleanedUp then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    ctrlState.rawCamLook = cam.CFrame.LookVector
    if State.Enabled and isPorZMobileDevice() and ctrlState.activeLootTargetPos then
        local camPos = cam.CFrame.Position
        local tp = ctrlState.activeLootTargetPos
        if (tp - camPos).Magnitude > 0.3 then
            cam.CFrame = CFrame.lookAt(camPos, tp)
        end
    end
end)

pcall(function() RunService:UnbindFromRenderStep(RENDER_BIND_NAME) end)
RunService:BindToRenderStep(RENDER_BIND_NAME, Enum.RenderPriority.Last.Value - 1, function(dt)
    if cleanedUp then return end
    local cam = workspace.CurrentCamera
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if not (cam and char and hrp and hum and hum.Health > 0) then
        fovCircle.Visible = false
        stopAllAutoActions()
        return
    end

    if not ctrlState.rawCamLook then
        ctrlState.rawCamLook = cam.CFrame.LookVector
    end

    local aimCenter = getAimCenter(cam)
    local showCircle = State.Enabled and State.ShowFOV and (not State.HideOverlay)
    if fovCircle.Visible ~= showCircle then
        fovCircle.Visible = showCircle
    end
    if showCircle then
        local diam = math.floor(State.FOVRadius * 2)
        fovCircle.Size = UDim2.fromOffset(diam, diam)
        fovCircle.Position = UDim2.fromOffset(math.floor(aimCenter.X + 0.5), math.floor(aimCenter.Y + 0.5))
    end

    local blocked = (not State.Enabled)
        or (UserInputService:GetFocusedTextBox() ~= nil)
        or (LocalPlayer:GetAttribute("PauseInventoryOpen") == true)
        or (char:GetAttribute("Swimming") == true)
        or ((not isPorZMobileDevice()) and shouldUseMouseMove() == false and State.AimMethod ~= "Camera (CFrame · มือถือ/ทั่วไป)" and UserInputService.MouseBehavior == Enum.MouseBehavior.Default)

    if blocked then
        if ctrlState.firing then setAutoFireHolding(false) end
        if ctrlState.scoping then setAutoScopeHolding(false) end
        endMobileTouchLook()
        stopAllMovementKeys()
        if ctrlState.holdingE then setInteractHolding(false) end
        ctrlState.subX = 0
        ctrlState.subY = 0
        ctrlState.activeLootTargetPos = nil
        if showCircle then
            fovStroke.Color = Color3.fromRGB(160, 160, 180)
            statusBadge.Visible = true
            statusBadge.TextColor3 = Color3.fromRGB(190, 190, 210)
            statusBadge.Text = "พักชั่วคราว (เปิดเมนู/เมาส์ไม่ล็อค)"
        end
        return
    end

    -- ล็อคจุดยืนและโซนอัตโนมัติครั้งแรกเมื่อเปิดใช้งาน (เก็บจุดยืนที่ปลอดภัยไว้ใช้กลับจุดเดิม ไม่เดินทะลุราวไปกลางแมพ!)
    if zoneState.customAnchorPos == nil then
        zoneState.customAnchorPos = hrp.Position
    end
    if State.FarmZone == "โซนที่ยืนอยู่ตอนนี้ (Auto Zone)" and zoneState.lockedAutoZone == nil then
        local nz = detectNearestZone(hrp.Position)
        if nz then
            zoneState.lockedAutoZone = nz
        end
    end

    -- อัปเดตตัวนับถ้าของที่กำลังเก็บเพิ่งหายไปจากแมพ (= เก็บเข้ากระเป๋าแล้ว)
    if ctrlState.lootTarget and ctrlState.lootTarget.inst and not ctrlState.lootTarget.inst.Parent then
        mobCounts.looted = mobCounts.looted + 1
        if ctrlState.holdingE then setInteractHolding(false) end
        if ctrlState.walkingW then setWalkForward(false) end
        ctrlState.lootTarget = nil
        ctrlState.lootHoldStartAt = 0
        ctrlState.activeLootTargetPos = nil
    end

    -- โหมด "เก็บของก่อนแม้มีม่อน" หรือมีของตกอยู่แทบเท้า (<= 3.8m) และไม่มีม่อนประชิด (< 8m) → เก็บทันทีไม่ปล่อยทิ้ง!
    if State.AutoLootEnabled then
        if State.LootBeforeMob then
            if stepAutoLoot(cam, hrp, hum, aimCenter, dt, showCircle) then
                currentMob = nil
                return
            end
        else
            local nearDrop, nearDropM = pickBestDrop(hrp.Position)
            if nearDrop and nearDropM and nearDropM <= 4.5 then
                local closeMob = pickBestMob(cam, hrp.Position, aimCenter)
                if (not closeMob) or closeMob.distM > 8.5 then
                    if stepAutoLoot(cam, hrp, hum, aimCenter, dt, showCircle) then
                        currentMob = nil
                        return
                    end
                end
            end
        end
    end

    -- ค้นหาม่อนเฉพาะที่อยู่ในโซนที่เลือก + เข้ามาในระยะ ShootRangeM แล้วเท่านั้น!
    local info = pickBestMob(cam, hrp.Position, aimCenter)
    if not info then
        if ctrlState.firing then setAutoFireHolding(false) end
        if ctrlState.scoping then setAutoScopeHolding(false) end
        currentMob = nil

        -- ไม่มีม่อนในระยะยิง → ถ้าเปิด Auto Loot ให้ไปเก็บของตกในโซนก่อน!
        if State.AutoLootEnabled and stepAutoLoot(cam, hrp, hum, aimCenter, dt, showCircle) then
            return
        end

        -- เดินกลับจุดที่ปักหมุดไว้เฉพาะเมื่อผู้ใช้เปิด ReturnToZone + ทางโล่งไม่มีกำแพง/ราวขวาง + ไม่ติดขัด!
        local _, zRadiusM, zLabel = getActiveZoneBounds()
        local returnPos = zoneState.customAnchorPos
        local nowR = os.clock()
        if State.ReturnToZone and returnPos and nowR >= zoneState.returnPauseUntil then
            local flatDiff = Vector3.new(returnPos.X - hrp.Position.X, 0, returnPos.Z - hrp.Position.Z)
            local distBackM = flatDiff.Magnitude * STUDS_TO_METERS
            local stopBackM = math.clamp((zRadiusM or 28) * 0.35, 4, 10)
            if distBackM > stopBackM and distBackM <= 45 then
                if (not isWalkPathClear(hrp.Position, returnPos)) or (ctrlState.walkingW and checkWalkStuck(hrp.Position)) then
                    setWalkForward(false)
                    resetWalkStuckTracker()
                    zoneState.returnPauseUntil = nowR + 6.0
                else
                    local targetLook = Vector3.new(returnPos.X, hrp.Position.Y + 1.5, returnPos.Z)
                    local inFrontZ, screenDistZ = aimCameraAtWorldPos(cam, aimCenter, targetLook, dt, 0.45)
                    if isPorZMobileDevice() then
                        pcall(hum.MoveTo, hum, returnPos)
                    else
                        local wantW = inFrontZ and screenDistZ <= 280
                        setWalkForward(wantW)
                        if not wantW then resetWalkStuckTracker() end
                    end
                    if showCircle then
                        fovStroke.Color = Color3.fromRGB(165, 130, 255)
                        statusBadge.Visible = true
                        statusBadge.TextColor3 = Color3.fromRGB(195, 165, 255)
                        statusBadge.Text = string.format("เดินกลับจุดปักหมุด (เหลือ %.0fm)", distBackM)
                    end
                    return
                end
            end
        end

        stopAllMovementKeys()
        endMobileTouchLook()
        resetWalkStuckTracker()
        if ctrlState.holdingE then setInteractHolding(false) end
        ctrlState.subX = 0
        ctrlState.subY = 0
        ctrlState.activeLootTargetPos = nil
        ctrlState.lastMobId = nil
        ctrlState.sprayStartAt = 0
        ctrlState.lastCamAimCF = nil

        -- โหมดเนียนเหมือนคน: หันมองซ้าย/ขวาเบาๆ ตอนรอม่อนเกิด (ไม่ยืนแข็งทื่อเป็นหุ่น)
        if State.HumanLikeMode and State.HumanIdleLook and shouldUseMouseMove() then
            local nowI = os.clock()
            if nowI >= ctrlState.idleLookNextAt then
                ctrlState.idleLookVelX = (math.random() < 0.5 and -1 or 1) * (1.2 + math.random() * 1.4)
                ctrlState.idleLookEndAt = nowI + (0.35 + math.random() * 0.45)
                ctrlState.idleLookNextAt = ctrlState.idleLookEndAt + (1.8 + math.random() * 2.2)
            end
            if nowI < ctrlState.idleLookEndAt then
                local step = math.floor(ctrlState.idleLookVelX + 0.5)
                if step ~= 0 then pcall(mousemoverel, step, 0) end
            end
        end

        if showCircle then
            fovStroke.Color = Color3.fromRGB(95, 220, 255)
            statusBadge.Visible = true
            statusBadge.TextColor3 = Color3.fromRGB(130, 225, 255)
            statusBadge.Text = string.format("[%s] รอม่อน <= %dm · ของตก %d", zLabel, math.floor(State.ShootRangeM), mobCounts.drops)
        end
        return
    end

    -- มีม่อนเข้าระยะยิง → ยกเลิกเก็บของชั่วคราวแล้วหันยิงม่อนก่อน
    if ctrlState.holdingE then setInteractHolding(false) end
    ctrlState.lootTarget = nil
    ctrlState.lootHoldStartAt = 0
    ctrlState.activeLootTargetPos = nil
    currentMob = info.mob
    ensureGunEquipped()

    local nowM = os.clock()
    -- รีแอคชันธรรมชาติเมื่อเปลี่ยนเป้าตัวใหม่ (หน่วง 0.14–0.28 วิเหมือนคนเห็นม่อนตัวใหม่)
    if ctrlState.lastMobId ~= info.mob.id then
        ctrlState.lastMobId = info.mob.id
        ctrlState.targetSwitchAt = nowM
        ctrlState.fireReadySince = 0
        ctrlState.sprayStartAt = 0
        if State.HumanLikeMode and State.HumanBurst then
            ctrlState.reactUntil = nowM + (0.14 + math.random() * 0.14)
            ctrlState.fireHesitateSec = 0.04 + math.random() * 0.06
        else
            ctrlState.reactUntil = 0
            ctrlState.fireHesitateSec = 0
        end
    end

    -- กันก้มหน้าทิ่มพื้น 85° เวลาโดนม่อนรุมใต้เท้า (< 2.5m): ยกระดับเป้าเล็งขึ้นนิดนึงพร้อมถอยหลัง (S)
    local aimPos = info.aimPos
    if State.HumanLikeMode and info.distM < 2.6 then
        local minY = hrp.Position.Y - 1.3
        if aimPos.Y < minY then
            aimPos = Vector3.new(aimPos.X, minY, aimPos.Z)
        end
    end

    local inFront, screenDist = aimCameraAtWorldPos(cam, aimCenter, aimPos, dt, nil, true)

    -- ควบคุมการเดิน: ถอยหลัง (S) เมื่อเปิด HumanKite + สเต็ปหลบซ้ายขวา (A/D) เมื่อเปิด HumanStrafe
    local isHuman = (State.HumanLikeMode == true)
    local kiteDist = tonumber(State.KiteDistM) or 6
    if State.HumanKite and info.distM <= kiteDist then
        local camLook = cam.CFrame.LookVector
        local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
        if flatLook.Magnitude > 0.05 then
            flatLook = flatLook.Unit
            local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)
            local backPt = hrp.Position - flatLook * 8
            local leftPt = hrp.Position - flatRight * 7
            local rightPt = hrp.Position + flatRight * 7
            local canBack = isWalkPathClear(hrp.Position, backPt)
            local canLeft = isWalkPathClear(hrp.Position, leftPt)
            local canRight = isWalkPathClear(hrp.Position, rightPt)

            if isPorZMobileDevice() then
                if canBack then pcall(hum.MoveTo, hum, backPt)
                elseif canRight then pcall(hum.MoveTo, hum, rightPt)
                elseif canLeft then pcall(hum.MoveTo, hum, leftPt) end
            else
                setWalkForward(false)
                setWalkBackward(canBack)
                -- สลับสเต็ปซ้าย/ขวาอย่างเป็นธรรมชาติ (ถ้าหลังติดขอบเกาะ จะหันไปสเต็ปด้านที่โล่งแทนไม่ให้ตกเกาะ!)
                if isHuman and State.HumanStrafe then
                    if nowM >= ctrlState.strafeNextAt or (ctrlState.strafeDir == -1 and not canLeft) or (ctrlState.strafeDir == 1 and not canRight) then
                        if canLeft and canRight then
                            ctrlState.strafeDir = (math.random() < 0.5) and -1 or 1
                        elseif canLeft then
                            ctrlState.strafeDir = -1
                        elseif canRight then
                            ctrlState.strafeDir = 1
                        else
                            ctrlState.strafeDir = 0
                        end
                        ctrlState.strafeNextAt = nowM + (1.0 + math.random() * 1.4)
                    end
                    setStrafeKeys(ctrlState.strafeDir)
                else
                    setStrafeKeys(0)
                end
            end
        end
    elseif State.AutoWalkToMob and info.distM > (tonumber(State.WalkStopDistM) or 10) and isWalkPathClear(hrp.Position, info.mob.root.Position) then
        setWalkBackward(false)
        setStrafeKeys(0)
        if ctrlState.walkingW and checkWalkStuck(hrp.Position) then
            setWalkForward(false)
            resetWalkStuckTracker()
        elseif isPorZMobileDevice() then
            pcall(hum.MoveTo, hum, info.mob.root.Position)
        else
            local wantW = inFront and screenDist <= 280
            setWalkForward(wantW)
            if not wantW then resetWalkStuckTracker() end
        end
    else
        setWalkForward(false)
        setWalkBackward(false)
        resetWalkStuckTracker()
        -- สเต็ปซ้าย/ขวาเบาๆ ตอนยืนยิงม่อนระยะกลาง (ไม่ยืนแข็งเป็นหุ่น)
        if isHuman and State.HumanStrafe and (not isPorZMobileDevice()) and info.distM <= 24 then
            local camLook = cam.CFrame.LookVector
            local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
            if flatLook.Magnitude > 0.05 then
                flatLook = flatLook.Unit
                local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)
                local canLeft = isWalkPathClear(hrp.Position, hrp.Position - flatRight * 6)
                local canRight = isWalkPathClear(hrp.Position, hrp.Position + flatRight * 6)
                if nowM >= ctrlState.strafeNextAt or (ctrlState.strafeDir == -1 and not canLeft) or (ctrlState.strafeDir == 1 and not canRight) then
                    local r = math.random()
                    if r < 0.35 then
                        ctrlState.strafeDir = 0
                    elseif canLeft and canRight then
                        ctrlState.strafeDir = (r < 0.67) and -1 or 1
                    elseif canLeft then
                        ctrlState.strafeDir = -1
                    elseif canRight then
                        ctrlState.strafeDir = 1
                    else
                        ctrlState.strafeDir = 0
                    end
                    ctrlState.strafeNextAt = nowM + (0.8 + math.random() * 1.4)
                end
                setStrafeKeys(ctrlState.strafeDir)
            end
        else
            setStrafeKeys(0)
        end
    end

    local fireTol = math.max(tonumber(State.FireTolerancePx) or 48, info.projRad + 20)
    local onTarget = inFront and (screenDist <= fireTol)
    if onTarget then
        if ctrlState.fireReadySince == 0 then ctrlState.fireReadySince = nowM end
    else
        ctrlState.fireReadySince = 0
    end

    -- จังหวะลั่นกระสุนแบบมนุษย์: รอรีแอคชัน + พักนิ้วสั้นๆ 0.12s ทุก 2.2-3.5s ช่วงยิงบอสยาวๆ
    local readyToFire = onTarget and (nowM >= ctrlState.reactUntil) and ((nowM - ctrlState.fireReadySince) >= ctrlState.fireHesitateSec)
    if isHuman and State.HumanBurst and readyToFire then
        if nowM < ctrlState.burstPauseUntil then
            readyToFire = false
        else
            if ctrlState.sprayStartAt == 0 then
                ctrlState.sprayStartAt = nowM
                ctrlState.sprayLimitSec = 2.0 + math.random() * 1.5
            elseif (nowM - ctrlState.sprayStartAt) >= ctrlState.sprayLimitSec then
                ctrlState.burstPauseUntil = nowM + (0.10 + math.random() * 0.12)
                ctrlState.sprayStartAt = 0
                readyToFire = false
            end
        end
    end

    -- ส่องกล้องอัตโนมัติ (คลิกขวา ADS) เมื่อเปิด AutoScope และม่อนอยู่ด้านหน้าจอ
    local wantScope = State.AutoScope and inFront and (screenDist <= math.max(fireTol * 2.2, 180))
    setAutoScopeHolding(wantScope)

    if State.AutoFire and readyToFire then
        if State.FireMode == "ยิงทีละนัด / กึ่งออโต้ (Tap Fire)" then
            if ctrlState.firing then setAutoFireHolding(false) end
            tapSingleShot()
        else
            setAutoFireHolding(true)
        end
    else
        if ctrlState.firing then
            setAutoFireHolding(false)
        end
    end

    if showCircle then
        local tag = info.mob.isWorldBoss and "[WORLD BOSS] " or (info.mob.isBoss and "[BOSS] " or "")
        fovStroke.Color = readyToFire and Color3.fromRGB(255, 85, 110) or Color3.fromRGB(255, 200, 75)
        statusBadge.Visible = true
        statusBadge.TextColor3 = readyToFire and Color3.fromRGB(255, 120, 140) or Color3.fromRGB(255, 215, 110)
        statusBadge.Text = string.format(
            "%s%s · %d/%d HP · %.1fm%s",
            tag, info.mob.name, math.floor(info.mob.hp), math.floor(info.mob.maxHp), info.distM,
            readyToFire and " [ยิง!]" or " [กำลังหัน]"
        )
    end
end)

--// =========================================================================
--// LIGHTWEIGHT MOB & LOOT ESP
--// =========================================================================
local mobEspMap = {}
local dropEspMap = {}

local function destroyEspRec(map, id)
    local rec = map[id]
    if not rec then return end
    pcall(function() if rec.bb then rec.bb:Destroy() end end)
    pcall(function() if rec.hl then rec.hl:Destroy() end end)
    map[id] = nil
end

local function clearEspMap(map)
    for id in pairs(map) do
        destroyEspRec(map, id)
    end
end

trackThread(function()
    while not cleanedUp do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local myPos = hrp and hrp.Position

        -- 1) Mob ESP (จำกัดจำนวน + ลดอัปเดตบนมือถือเพื่อไม่ให้แลค!)
        local maxMobShow = State.LowLagMode and 8 or 16
        local maxHlShow = State.LowLagMode and 3 or 8
        local hlUsed = 0
        if State.MobESPEnabled and (not State.HideOverlay) then
            local activeIds = {}
            local maxDM = tonumber(State.MobESPMaxDistM) or 75
            local shootRangeM = tonumber(State.ShootRangeM) or 35
            local espCands = {}

            for _, mob in ipairs(cachedMobs) do
                if isMobAliveNow(mob) and passesMobFilter(mob) then
                    local distM = myPos and ((mob.root.Position - myPos).Magnitude * STUDS_TO_METERS) or 0
                    if distM <= maxDM then
                        table.insert(espCands, { mob = mob, distM = distM })
                    end
                end
            end
            table.sort(espCands, function(a, b) return a.distM < b.distM end)

            local limit = math.min(#espCands, maxMobShow)
            for idx = 1, limit do
                local mob = espCands[idx].mob
                local distM = espCands[idx].distM
                activeIds[mob.id] = true
                local rec = mobEspMap[mob.id]
                if not rec or not (rec.bb and rec.bb.Parent) then
                    destroyEspRec(mobEspMap, mob.id)
                    local bb = Instance.new("BillboardGui")
                    bb.Name = "MobBB"
                    bb.Adornee = mob.root
                    bb.AlwaysOnTop = true
                    bb.Size = UDim2.fromOffset(200, 22)
                    bb.StudsOffsetWorldSpace = Vector3.new(0, (mob.root.Size.Y * 0.5) + 1.8, 0)
                    bb.Parent = overlayFolder

                    local lbl = Instance.new("TextLabel")
                    lbl.BackgroundTransparency = 1
                    lbl.Size = UDim2.fromScale(1, 1)
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextSize = mob.isBoss and 12 or 10
                    lbl.TextStrokeTransparency = 0.25
                    lbl.Parent = bb

                    rec = { bb = bb, lbl = lbl, hl = nil }
                    mobEspMap[mob.id] = rec
                end

                local isLocked = (currentMob and currentMob.id == mob.id)
                local inShootRange = (distM <= shootRangeM)
                local col = isLocked and Color3.fromRGB(255, 85, 110)
                    or (mob.isBoss and Color3.fromRGB(255, 210, 70)
                    or (inShootRange and Color3.fromRGB(255, 150, 85) or Color3.fromRGB(115, 230, 255)))
                local prefix = mob.isBoss and "[BOSS] " or ""
                local zTag = (mob.zone and mob.zone > 0) and string.format("[Z%d%s] ", mob.zone, (mob.pad and mob.pad > 0) and ("·P" .. tostring(mob.pad)) or "") or ""
                local newTxt = string.format("%s%s%s · %d HP · %.0fm", zTag, prefix, mob.name, math.floor(mob.hp), distM)
                if rec.lbl.TextColor3 ~= col then rec.lbl.TextColor3 = col end
                if rec.lbl.Text ~= newTxt then rec.lbl.Text = newTxt end

                if State.MobHighlight and hlUsed < maxHlShow then
                    hlUsed = hlUsed + 1
                    local hlTarget = mob.model
                    if mob.source == "Eclipse" then
                        local fv = workspace:FindFirstChild("FarmVisuals")
                        local vis = fv and fv:FindFirstChild(mob.root.Name)
                        if vis then hlTarget = vis end
                    end
                    if not rec.hl or not rec.hl.Parent then
                        local hl = Instance.new("Highlight")
                        hl.Name = "MobHL"
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.FillTransparency = 0.72
                        hl.OutlineTransparency = 0.1
                        hl.Parent = overlayFolder
                        rec.hl = hl
                    end
                    if rec.hl.Adornee ~= hlTarget then rec.hl.Adornee = hlTarget end
                    if rec.hl.FillColor ~= col then rec.hl.FillColor = col end
                    if rec.hl.OutlineColor ~= col then rec.hl.OutlineColor = col end
                    if not rec.hl.Enabled then rec.hl.Enabled = true end
                elseif rec.hl then
                    if rec.hl.Enabled then rec.hl.Enabled = false end
                    if not State.MobHighlight then
                        pcall(function() rec.hl:Destroy() end)
                        rec.hl = nil
                    end
                end
            end

            for id in pairs(mobEspMap) do
                if not activeIds[id] then
                    destroyEspRec(mobEspMap, id)
                end
            end
        elseif next(mobEspMap) ~= nil then
            clearEspMap(mobEspMap)
        end

        -- 2) Loot ESP (ป้ายของตกสีเขียว/ทอง)
        if State.LootESPEnabled and (not State.HideOverlay) then
            local activeDrops = {}
            local shownD = 0
            local maxLootM = math.max(tonumber(State.LootRangeM) or 18, 25)
            for _, drop in ipairs(cachedDrops) do
                if drop.inst and drop.inst.Parent and drop.part and drop.part.Parent then
                    local dM = myPos and ((drop.part.Position - myPos).Magnitude * STUDS_TO_METERS) or 0
                    if dM <= maxLootM and shownD < 20 then
                        shownD = shownD + 1
                        activeDrops[drop.inst] = true
                        local rec = dropEspMap[drop.inst]
                        if not rec or not (rec.bb and rec.bb.Parent) then
                            destroyEspRec(dropEspMap, drop.inst)
                            local bb = Instance.new("BillboardGui")
                            bb.Name = "LootBB"
                            bb.Adornee = drop.part
                            bb.AlwaysOnTop = true
                            bb.Size = UDim2.fromOffset(170, 20)
                            bb.StudsOffsetWorldSpace = Vector3.new(0, 1.4, 0)
                            bb.Parent = overlayFolder

                            local lbl = Instance.new("TextLabel")
                            lbl.BackgroundTransparency = 1
                            lbl.Size = UDim2.fromScale(1, 1)
                            lbl.Font = Enum.Font.GothamBold
                            lbl.TextSize = drop.isRare and 12 or 10
                            lbl.TextStrokeTransparency = 0.2
                            lbl.Parent = bb

                            rec = { bb = bb, lbl = lbl }
                            dropEspMap[drop.inst] = rec
                        end
                        rec.lbl.TextColor3 = drop.isRare and Color3.fromRGB(255, 225, 75) or Color3.fromRGB(105, 255, 165)
                        rec.lbl.Text = string.format("📦 %s x%d (%.0fm)", drop.label, drop.qty, dM)
                    end
                end
            end
            for id in pairs(dropEspMap) do
                if not activeDrops[id] then
                    destroyEspRec(dropEspMap, id)
                end
            end
        elseif next(dropEspMap) ~= nil then
            clearEspMap(dropEspMap)
        end

        task.wait(State.LowLagMode and 0.48 or 0.30)
    end
end)

--// Anti-AFK
trackConn(LocalPlayer.Idled:Connect(function()
    if cleanedUp or not State.AntiAFK then return end
    pcall(function()
        if VirtualUser then
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end
    end)
end))

--// =========================================================================
--// SUPPORT S UI (Separate Window · Mobile Delta Safe)
--// =========================================================================
do
    local uiUrl = "https://raw.githubusercontent.com/shoppp-eng/keyT/refs/heads/main/raw"
    for attempt = 1, 2 do
        local okLoad, res = pcall(function()
            local fn = loadstring(game:HttpGet(uiUrl))
            return type(fn) == "function" and fn() or nil
        end)
        if okLoad and type(res) == "table" then
            Library = res
            break
        end
        if attempt == 1 then task.wait(0.8) end
    end
end

if not Library then
    warn("[Support S AutoMob] โหลด UI Library ไม่สำเร็จ")
    return
end

pcall(function() Library:SetDefaultTheme("Nebula") end)

;(function()
local Window = Library:CreateWindow({
    Name = "Support S · ยิงม่อนออโต้",
    Icon = "rbxassetid://100350749665453",
    LoadingTitle = "Support S",
    LoadingSubtitle = "ยิงม่อนออโต้ + เก็บของตก · FreelanceZ",
    ToggleUIKeybind = "RightShift",
    ConfigurationSaving = { Enabled = false },
    ToggleButton = { Platform = "Mobile" },
    Home = {
        Title = "Support S  ||  Auto Shoot Mob",
        Tier = "FreelanceZ AutoMob",
        Discord = "https://discord.gg/Hhq5BVkSQ",
        Website = "https://discord.gg/Hhq5BVkSQ",
        Features = false,
        Stats = { "Players", "Session", "FPS", "Ping" },
    },
})

local function setLbl(lbl, txt)
    if not lbl then return end
    pcall(function()
        if type(lbl.Set) == "function" then lbl:Set(txt)
        elseif type(lbl.SetText) == "function" then lbl:SetText(txt)
        elseif type(lbl.Update) == "function" then lbl:Update(txt) end
    end)
end

local function setTog(tog, val)
    if not tog then return end
    pcall(function()
        if type(tog.Set) == "function" then tog:Set(val)
        elseif type(tog.SetValue) == "function" then tog:SetValue(val) end
    end)
end

-- Tab 1: ยิงม่อนออโต้
do
local MobTab = Window:CreateTab({ Name = "ยิงม่อนออโต้", Icon = "rbxassetid://10709769841" })
local MainBox = MobTab:AddLeftGroupbox({ Name = "ควบคุมหลัก & ระยะยิง", Icon = "rbxassetid://10709769841" })
local AimBox = MobTab:AddRightGroupbox({ Name = "การเล็ง & การยิง", Icon = "rbxassetid://10723375250" })

local mainToggle
mainToggle = MainBox:CreateToggle({
    Name = "เปิดยิงม่อนออโต้ (Auto Shoot Mob)",
    CurrentValue = State.Enabled,
    Flag = "AutoMobEnabled",
    Callback = function(v)
        State.Enabled = v == true
        if not State.Enabled then
            stopAllAutoActions()
        elseif not zoneState.userPinnedAnchor then
            -- อัปเดตจุดยืนปัจจุบันใหม่ทุกครั้งที่กดเปิด (ถ้าไม่ได้กดปักหมุดจุดฟาร์มเอง) จะได้ไม่โดนดึงเดินกลับไปจุดเก่า!
            lockCurrentSpotOrZone(false)
        end
    end,
})

MainBox:CreateSlider({
    Name = "ระยะยิงม่อน (เข้ามาในระยะถึงจะยิง)",
    Range = { 3, 150 },
    Increment = 1,
    CurrentValue = State.ShootRangeM,
    Suffix = " m",
    Flag = "AutoMobShootRangeM",
    Callback = function(v) State.ShootRangeM = v end,
})

MainBox:CreateDropdown({
    Name = "เลือกโซนฟาร์ม (กันเดินมั่ว)",
    Options = {
        "โซนที่ยืนอยู่ตอนนี้ (Auto Zone)",
        "โซน 1 (Zone 1)",
        "โซน 2 (Zone 2)",
        "โซน 3 (Zone 3)",
        "โซน 4 (Zone 4)",
        "โซน 5 (Zone 5)",
        "จุดที่ปักหมุดไว้ (Custom Anchor)",
        "ทุกโซน (All Zones)",
    },
    CurrentOption = { State.FarmZone },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobFarmZone",
    Callback = function(opt)
        State.FarmZone = type(opt) == "table" and opt[1] or opt
        currentMob = nil
        ctrlState.lootTarget = nil
        if State.FarmZone == "โซนที่ยืนอยู่ตอนนี้ (Auto Zone)" or State.FarmZone == "จุดที่ปักหมุดไว้ (Custom Anchor)" then
            lockCurrentSpotOrZone(false)
        end
    end,
})

MainBox:CreateDropdown({
    Name = "เจาะจงจุดเกิดในโซน (Pad)",
    Options = {
        "ทุกจุดในโซน (All Pads)",
        "จุด 1 (Pad 1)",
        "จุด 2 (Pad 2)",
        "จุด 3 (Pad 3)",
        "จุด 4 (Pad 4)",
        "จุด 5 (Pad 5)",
        "จุด 6 (Pad 6)",
    },
    CurrentOption = { State.FarmPad },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobFarmPad",
    Callback = function(opt)
        State.FarmPad = type(opt) == "table" and opt[1] or opt
        currentMob = nil
        ctrlState.lootTarget = nil
    end,
})

MainBox:CreateButton({
    Name = "ปักหมุดจุดฟาร์มตรงที่ยืนอยู่ (Set Farm Spot)",
    Callback = function()
        lockCurrentSpotOrZone(true)
    end,
})

MainBox:CreateSlider({
    Name = "รัศมีขอบเขตโซน (ไม่เดินออกนอกเขตนี้)",
    Range = { 8, 80 },
    Increment = 2,
    CurrentValue = State.AnchorRadiusM,
    Suffix = " m",
    Flag = "AutoMobAnchorRadiusM",
    Callback = function(v) State.AnchorRadiusM = v end,
})

MainBox:CreateToggle({
    Name = "เดินกลับเข้าโซนอัตโนมัติถ้าออกนอกเขต",
    CurrentValue = State.ReturnToZone,
    Flag = "AutoMobReturnZone",
    Callback = function(v) State.ReturnToZone = v == true end,
})

MainBox:CreateDropdown({
    Name = "ปุ่มลัดเปิด/ปิดทันที (PC)",
    Options = { "F6", "F7", "F8", "X", "V", "RightAlt" },
    CurrentOption = { State.ToggleKey },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobToggleKey",
    Callback = function(opt)
        State.ToggleKey = type(opt) == "table" and opt[1] or opt
    end,
})

MainBox:CreateDropdown({
    Name = "เลือกประเภทม่อนที่ยิง",
    Options = {
        "ทั้งหมด (ม่อน + บอส)",
        "เน้นบอสก่อน (Boss First)",
        "เฉพาะบอส (Boss Only)",
        "เฉพาะม่อนธรรมดา (Mob Only)",
    },
    CurrentOption = { State.TargetFilter },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobTargetFilter",
    Callback = function(opt)
        State.TargetFilter = type(opt) == "table" and opt[1] or opt
        currentMob = nil
    end,
})

MainBox:CreateDropdown({
    Name = "โหมดค้นหาเป้าหมาย",
    Options = {
        "หันหาม่อนอัตโนมัติ 360° (Auto Turn)",
        "ยิงเฉพาะในวง FOV (FOV Only)",
    },
    CurrentOption = { State.SearchMode },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobSearchMode",
    Callback = function(opt)
        State.SearchMode = type(opt) == "table" and opt[1] or opt
    end,
})

MainBox:CreateToggle({
    Name = "ยิงอัตโนมัติเมื่อเป้าตรงม่อน (Auto Fire)",
    CurrentValue = State.AutoFire,
    Flag = "AutoMobFire",
    Callback = function(v)
        State.AutoFire = v == true
        if not State.AutoFire and ctrlState.firing then
            setAutoFireHolding(false)
        end
    end,
})

MainBox:CreateToggle({
    Name = "เปิดส่องกล้องตอนยิง (Auto Scope · คลิกขวา)",
    CurrentValue = State.AutoScope,
    Flag = "AutoMobScope",
    Callback = function(v)
        State.AutoScope = v == true
        if not State.AutoScope and ctrlState.scoping then
            setAutoScopeHolding(false)
        end
    end,
})

MainBox:CreateDropdown({
    Name = "รูปแบบการยิงปืน",
    Options = {
        "กดค้างออโต้ (Auto Hold)",
        "ยิงทีละนัด / กึ่งออโต้ (Tap Fire)",
    },
    CurrentOption = { State.FireMode },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobFireMode",
    Callback = function(opt)
        State.FireMode = type(opt) == "table" and opt[1] or opt
        if ctrlState.firing then setAutoFireHolding(false) end
    end,
})

MainBox:CreateSlider({
    Name = "ความเร็วคลิกยิงทีละนัด (Tap Fire)",
    Range = { 0.06, 0.60 },
    Increment = 0.02,
    CurrentValue = State.TapInterval,
    Suffix = " s",
    Flag = "AutoMobTapInterval",
    Callback = function(v) State.TapInterval = v end,
})

MainBox:CreateButton({
    Name = "ตั้งจุดปุ่มยิงมือถือ (กดแล้วแตะปุ่มยิง 1 ที · มือถือ)",
    Callback = function()
        if ctrlState.calibratingFire then return end
        ctrlState.calibratingFire = true
        notify("ตั้งจุดปุ่มยิงมือถือ", "พับเมนูแล้วแตะที่ปุ่ม 'ยิงขวา' หรือ 'ยิงซ้าย' 1 ครั้งภายใน 10 วินาที...", 4)
        task.spawn(function()
            task.wait(0.28)
            if cleanedUp then ctrlState.calibratingFire = false; return end
            local conn
            local done = false
            conn = UserInputService.InputBegan:Connect(function(inp)
                if done or cleanedUp then return end
                if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    done = true
                    ctrlState.calibratingFire = false
                    pcall(function() conn:Disconnect() end)
                    local inset = GuiService:GetGuiInset()
                    State.MobileFireX = math.floor(inp.Position.X + inset.X + 0.5)
                    State.MobileFireY = math.floor(inp.Position.Y + inset.Y + 0.5)
                    saveConfig()
                    notify("ตั้งจุดปุ่มยิงสำเร็จ!", string.format("บันทึกพิกัดปุ่มยิง (%d, %d) เรียบร้อยแล้ว", State.MobileFireX, State.MobileFireY), 3.5)
                end
            end)
            task.delay(10, function()
                if not done then
                    done = true
                    ctrlState.calibratingFire = false
                    pcall(function() conn:Disconnect() end)
                end
            end)
        end)
    end,
})

MainBox:CreateButton({
    Name = "รีเซ็ตจุดปุ่มยิงมือถือ (กลับไปหาอัตโนมัติ)",
    Callback = function()
        State.MobileFireX = 0
        State.MobileFireY = 0
        ctrlState.fireBtnCache = nil
        saveConfig()
        notify("ปุ่มยิงมือถือ", "รีเซ็ตกลับเป็นระบบหาปุ่มยิงอัตโนมัติแล้ว", 2.5)
    end,
})

MainBox:CreateToggle({
    Name = "หยิบปืนช่อง 1 อัตโนมัติถ้าถือมือเปล่า",
    CurrentValue = State.AutoEquipGun,
    Flag = "AutoMobEquipGun",
    Callback = function(v) State.AutoEquipGun = v == true end,
})

MainBox:CreateToggle({
    Name = "เดินเข้าไปหาม่อนอัตโนมัติ (Walk To Mob)",
    CurrentValue = State.AutoWalkToMob,
    Flag = "AutoMobWalk",
    Callback = function(v) State.AutoWalkToMob = v == true end,
})

MainBox:CreateSlider({
    Name = "ระยะหยุดเดินเมื่อเข้าใกล้ม่อน",
    Range = { 4, 40 },
    Increment = 1,
    CurrentValue = State.WalkStopDistM,
    Suffix = " m",
    Flag = "AutoMobWalkStopM",
    Callback = function(v) State.WalkStopDistM = v end,
})

AimBox:CreateToggle({
    Name = "โหมดฟาร์มเนียนเหมือนคน (Human-Like Mode)",
    CurrentValue = State.HumanLikeMode,
    Flag = "AutoMobHumanLike",
    Callback = function(v)
        State.HumanLikeMode = v == true
        if not State.HumanLikeMode then
            setWalkBackward(false)
            setStrafeKeys(0)
        end
    end,
})

AimBox:CreateToggle({
    Name = "เปิดเดินถอยหลังตอนม่อนเข้าใกล้ (กด S)",
    CurrentValue = State.HumanKite,
    Flag = "AutoMobHumanKite",
    Callback = function(v)
        State.HumanKite = v == true
        if not State.HumanKite then setWalkBackward(false) end
    end,
})

AimBox:CreateSlider({
    Name = "ระยะเริ่มถอยหลบม่อน (Kite Distance)",
    Range = { 2, 16 },
    Increment = 1,
    CurrentValue = State.KiteDistM,
    Suffix = " m",
    Flag = "AutoMobKiteDistM",
    Callback = function(v) State.KiteDistM = v end,
})

AimBox:CreateToggle({
    Name = "ขยับสเต็ปซ้าย/ขวาตอนยิง (Human Strafe)",
    CurrentValue = State.HumanStrafe,
    Flag = "AutoMobHumanStrafe",
    Callback = function(v)
        State.HumanStrafe = v == true
        if not State.HumanStrafe then setStrafeKeys(0) end
    end,
})

AimBox:CreateToggle({
    Name = "รีแอคชันเปลี่ยนเป้า + จังหวะพักนิ้วยิงเหมือนคน",
    CurrentValue = State.HumanBurst,
    Flag = "AutoMobHumanBurst",
    Callback = function(v) State.HumanBurst = v == true end,
})

AimBox:CreateToggle({
    Name = "หันมองรอบๆ เบาๆ ตอนรอม่อนเกิด (Idle Look)",
    CurrentValue = State.HumanIdleLook,
    Flag = "AutoMobIdleLook",
    Callback = function(v) State.HumanIdleLook = v == true end,
})

AimBox:CreateDropdown({
    Name = "จุดที่เล็งบนตัวม่อน",
    Options = { "หัว (Head)", "ตัว (Body)", "หัว (ใกล้) · ตัว (ไกล)" },
    CurrentOption = { State.AimPart },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobAimPart",
    Callback = function(opt)
        State.AimPart = type(opt) == "table" and opt[1] or opt
    end,
})

AimBox:CreateDropdown({
    Name = "โหมดหันกล้อง",
    Options = {
        "อัตโนมัติ (Auto · Mouse + Camera)",
        "Touch Drag (มือถือ FreelanceZ · แนะนำ)",
        "Mouse (mousemoverel · PC)",
        "Camera (CFrame · มือถือ/ทั่วไป)",
    },
    CurrentOption = { State.AimMethod },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoMobAimMethod",
    Callback = function(opt)
        State.AimMethod = type(opt) == "table" and opt[1] or opt
        ctrlState.touchLookFailed = false
        ctrlState.lastCamAimCF = nil
    end,
})

AimBox:CreateSlider({
    Name = "ความเร็วการดึงเป้า (Aim Smooth)",
    Range = { 0.05, 1.00 },
    Increment = 0.05,
    CurrentValue = State.AimSmooth,
    Suffix = "",
    Flag = "AutoMobSmooth",
    Callback = function(v) State.AimSmooth = v end,
})

AimBox:CreateSlider({
    Name = "ความเร็วหมุนกล้องหา 360°",
    Range = { 10, 100 },
    Increment = 2,
    CurrentValue = State.TurnSpeed,
    Suffix = "",
    Flag = "AutoMobTurnSpeed",
    Callback = function(v) State.TurnSpeed = v end,
})

AimBox:CreateSlider({
    Name = "ขนาดวง FOV (ใช้ในโหมด FOV Only)",
    Range = { 30, 450 },
    Increment = 5,
    CurrentValue = State.FOVRadius,
    Suffix = " px",
    Flag = "AutoMobFOV",
    Callback = function(v) State.FOVRadius = v end,
})

AimBox:CreateSlider({
    Name = "ความแม่นเป้าก่อนลั่นกระสุน (Fire Tolerance)",
    Range = { 15, 140 },
    Increment = 5,
    CurrentValue = State.FireTolerancePx,
    Suffix = " px",
    Flag = "AutoMobFireTol",
    Callback = function(v) State.FireTolerancePx = v end,
})

AimBox:CreateToggle({
    Name = "เช็คกำแพงไม่ยิงทะลุ (Wall Check)",
    CurrentValue = State.WallCheck,
    Flag = "AutoMobWallCheck",
    Callback = function(v) State.WallCheck = v == true end,
})

AimBox:CreateToggle({
    Name = "ล็อคยิงตัวเดิมจนตาย (Sticky Target)",
    CurrentValue = State.StickyTarget,
    Flag = "AutoMobSticky",
    Callback = function(v) State.StickyTarget = v == true end,
})

AimBox:CreateToggle({
    Name = "แสดงวง FOV + ป้ายสถานะเป้า",
    CurrentValue = State.ShowFOV,
    Flag = "AutoMobShowFOV",
    Callback = function(v) State.ShowFOV = v == true end,
})

local KEY_MAP = {
    F6 = Enum.KeyCode.F6,
    F7 = Enum.KeyCode.F7,
    F8 = Enum.KeyCode.F8,
    X = Enum.KeyCode.X,
    V = Enum.KeyCode.V,
    RightAlt = Enum.KeyCode.RightAlt,
}

trackConn(UserInputService.InputBegan:Connect(function(input, gp)
    if cleanedUp or gp then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if UserInputService:GetFocusedTextBox() then return end
    local kc = KEY_MAP[State.ToggleKey] or Enum.KeyCode.F6
    if input.KeyCode == kc then
        State.Enabled = not State.Enabled
        setTog(mainToggle, State.Enabled)
        if not State.Enabled then
            stopAllAutoActions()
        end
        notify("ยิงม่อนออโต้", State.Enabled and "เปิดยิงม่อนออโต้ + เก็บของแล้ว!" or "ปิดการทำงานแล้ว", 2)
    end
end))
end

-- Tab 2: เก็บของตก (Auto Loot)
do
local LootTab = Window:CreateTab({ Name = "เก็บของตก", Icon = "rbxassetid://10723407389" })
local LootBox = LootTab:AddLeftGroupbox({ Name = "เก็บของที่ม่อนทำตก (Auto Loot)", Icon = "rbxassetid://10723407389" })
local LootInfoBox = LootTab:AddRightGroupbox({ Name = "สถานะของตก & วิธีทำงาน", Icon = "rbxassetid://10723375250" })

LootBox:CreateToggle({
    Name = "เปิดเก็บของที่ม่อนทำตกอัตโนมัติ (Auto Loot)",
    CurrentValue = State.AutoLootEnabled,
    Flag = "AutoLootEnabled",
    Callback = function(v)
        State.AutoLootEnabled = v == true
        if not State.AutoLootEnabled then
            if ctrlState.holdingE then setInteractHolding(false) end
            if ctrlState.walkingW then setWalkForward(false) end
            ctrlState.lootTarget = nil
        end
    end,
})

LootBox:CreateToggle({
    Name = "เดินไปหาของตกอัตโนมัติ (Walk To Loot)",
    CurrentValue = State.AutoWalkToLoot,
    Flag = "AutoWalkToLoot",
    Callback = function(v)
        State.AutoWalkToLoot = v == true
        if not State.AutoWalkToLoot and ctrlState.walkingW then
            setWalkForward(false)
        end
    end,
})

LootBox:CreateSlider({
    Name = "ระยะค้นหา / เดินไปเก็บของตก",
    Range = { 3, 60 },
    Increment = 1,
    CurrentValue = State.LootRangeM,
    Suffix = " m",
    Flag = "AutoLootRangeM",
    Callback = function(v) State.LootRangeM = v end,
})

LootBox:CreateDropdown({
    Name = "กรองประเภทของที่เก็บ",
    Options = {
        "เก็บทั้งหมด (All Drops)",
        "เฉพาะของแรร์ (Rare Only)",
    },
    CurrentOption = { State.LootFilter },
    MultipleOptions = false,
    AllowNone = false,
    Flag = "AutoLootFilter",
    Callback = function(opt)
        State.LootFilter = type(opt) == "table" and opt[1] or opt
        ctrlState.lootTarget = nil
    end,
})

LootBox:CreateToggle({
    Name = "เก็บของก่อนแม้มีม่อนอยู่ในระยะ (ปิด = ยิงม่อนก่อน)",
    CurrentValue = State.LootBeforeMob,
    Flag = "AutoLootBeforeMob",
    Callback = function(v) State.LootBeforeMob = v == true end,
})

LootBox:CreateToggle({
    Name = "แสดงป้าย ESP ของที่ม่อนทำตก (Loot ESP)",
    CurrentValue = State.LootESPEnabled,
    Flag = "AutoLootESP",
    Callback = function(v)
        State.LootESPEnabled = v == true
        if not State.LootESPEnabled then clearEspMap(dropEspMap) end
    end,
})

LootBox:CreateButton({
    Name = "ตั้งจุดปุ่มเก็บของมือถือ (กดแล้วแตะปุ่มเก็บของ 1 ที)",
    Callback = function()
        if ctrlState.calibratingPickup then return end
        ctrlState.calibratingPickup = true
        notify("ตั้งจุดปุ่มเก็บของมือถือ", "พับเมนูแล้วแตะที่ปุ่ม 'เก็บของ' 1 ครั้งภายใน 10 วินาที...", 4)
        task.spawn(function()
            task.wait(0.28)
            if cleanedUp then ctrlState.calibratingPickup = false; return end
            local conn
            local done = false
            conn = UserInputService.InputBegan:Connect(function(inp)
                if done or cleanedUp then return end
                if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    done = true
                    ctrlState.calibratingPickup = false
                    pcall(function() conn:Disconnect() end)
                    local inset = GuiService:GetGuiInset()
                    State.MobilePickupX = math.floor(inp.Position.X + inset.X + 0.5)
                    State.MobilePickupY = math.floor(inp.Position.Y + inset.Y + 0.5)
                    saveConfig()
                    notify("ตั้งจุดปุ่มเก็บของสำเร็จ!", string.format("บันทึกพิกัดปุ่มเก็บของ (%d, %d) แล้ว", State.MobilePickupX, State.MobilePickupY), 3.5)
                end
            end)
            task.delay(10, function()
                if not done then
                    done = true
                    ctrlState.calibratingPickup = false
                    pcall(function() conn:Disconnect() end)
                end
            end)
        end)
    end,
})

local lblDrops = LootInfoBox:CreateLabel("ของตกในแมพตอนนี้: 0 ชิ้น")
local lblLooted = LootInfoBox:CreateLabel("เก็บสำเร็จแล้ว: 0 ชิ้น")
LootInfoBox:CreateLabel("วิธีทำงาน (ปลอดภัย 100%): เมื่อไม่มีม่อนในระยะยิง สคริปต์จะเดินไปหาของตก หันมองแล้วกด E ค้างเหมือนคนเล่นจริง")
LootInfoBox:CreateLabel("หากกระเป๋าเต็มหรือเดินติดสิ่งกีดขวาง ระบบจะข้ามชิ้นนั้นชั่วคราวให้อัตโนมัติไม่ค้าง")

trackThread(function()
    while not cleanedUp do
        setLbl(lblDrops, string.format("ของตกในแมพตอนนี้: %d ชิ้น", mobCounts.drops))
        setLbl(lblLooted, string.format("เก็บสำเร็จแล้ว (รอบนี้): %d ชิ้น", mobCounts.looted))
        task.wait(0.4)
    end
end)
end

-- Tab 3: มองม่อน & ระบบ
do
local EspTab = Window:CreateTab({ Name = "มองม่อน & ระบบ", Icon = "rbxassetid://10723346959" })
local EspBox = EspTab:AddLeftGroupbox({ Name = "มองม่อน / บอส (Mob ESP)", Icon = "rbxassetid://10723346959" })
local InfoBox = EspTab:AddRightGroupbox({ Name = "สถานะแมพ & ระบบ", Icon = "rbxassetid://10734950309" })

EspBox:CreateToggle({
    Name = "ซ่อนวง FOV + ป้าย/กล่อง ESP ทั้งหมด (Hide Overlay)",
    CurrentValue = State.HideOverlay,
    Flag = "AutoMobHideOverlay",
    Callback = function(v)
        State.HideOverlay = v == true
        if State.HideOverlay then
            fovCircle.Visible = false
            clearEspMap(mobEspMap)
            clearEspMap(dropEspMap)
        end
    end,
})

EspBox:CreateToggle({
    Name = "เปิดป้ายชื่อ + HP ม่อน/บอส (Mob ESP)",
    CurrentValue = State.MobESPEnabled,
    Flag = "AutoMobESP",
    Callback = function(v)
        State.MobESPEnabled = v == true
        if not State.MobESPEnabled then clearEspMap(mobEspMap) end
    end,
})

EspBox:CreateToggle({
    Name = "ไฮไลท์ตัวม่อน/บอส (Highlight)",
    CurrentValue = State.MobHighlight,
    Flag = "AutoMobHL",
    Callback = function(v) State.MobHighlight = v == true end,
})

EspBox:CreateSlider({
    Name = "ระยะแสดง ESP ม่อน",
    Range = { 15, 180 },
    Increment = 5,
    CurrentValue = State.MobESPMaxDistM,
    Suffix = " m",
    Flag = "AutoMobESPDistM",
    Callback = function(v) State.MobESPMaxDistM = v end,
})

local lblSource = InfoBox:CreateLabel("ระบบม่อนที่ตรวจพบ: กำลังตรวจสอบ...")
local lblZones = InfoBox:CreateLabel("โซนที่กำลังฟาร์ม: ...")
local lblCounts = InfoBox:CreateLabel("ม่อนมีชีวิต: 0 ตัว · บอส: 0 ตัว")
local lblTarget = InfoBox:CreateLabel("เป้าหมายปัจจุบัน: ยังไม่มี")
InfoBox:CreateLabel("วิธีใช้: กด RightShift เปิด/ปิดเมนู · กด F6 เปิด/ปิดยิงม่อน + เก็บของ")

InfoBox:CreateToggle({
    Name = "โหมดลื่นลดแลค (Low Lag · แนะนำสำหรับมือถือ)",
    CurrentValue = State.LowLagMode,
    Flag = "AutoMobLowLag",
    Callback = function(v) State.LowLagMode = v == true end,
})

InfoBox:CreateToggle({
    Name = "เซฟคอนฟิกอัตโนมัติ (Auto-Save)",
    CurrentValue = State.AutoSaveConfig,
    Flag = "AutoMobSave",
    Callback = function(v)
        State.AutoSaveConfig = v == true
        if State.AutoSaveConfig then saveConfig() end
    end,
})

InfoBox:CreateToggle({
    Name = "กันหลุด AFK (Anti-AFK)",
    CurrentValue = State.AntiAFK,
    Flag = "AutoMobAFK",
    Callback = function(v) State.AntiAFK = v == true end,
})

InfoBox:CreateButton({
    Name = "ปิดสคริปต์ยิงม่อนออโต้ (Unload)",
    Callback = function()
        if type(genv._SupportS_AutoMob_Cleanup) == "function" then
            genv._SupportS_AutoMob_Cleanup()
        end
    end,
})

trackThread(function()
    while not cleanedUp do
        local _, _, zLbl = getActiveZoneBounds()
        local inZoneAlive = 0
        for _, m in ipairs(cachedMobs) do
            if isMobAliveNow(m) and passesZoneFilter(m) then
                inZoneAlive = inZoneAlive + 1
            end
        end
        mobCounts.inZone = inZoneAlive
        setLbl(lblSource, string.format("ระบบม่อน: %s (พบโซน: %s)", tostring(mobCounts.mode), tostring(mobCounts.zonesText)))
        setLbl(lblZones, string.format("โซนที่ฟาร์ม: %s · ม่อนในโซน %d ตัว", tostring(zLbl), inZoneAlive))
        setLbl(lblCounts, string.format("ม่อนทั้งแมพ: %d / %d ตัว · บอส: %d ตัว", mobCounts.alive, mobCounts.total, mobCounts.bosses))
        if currentMob and isMobAliveNow(currentMob) then
            setLbl(lblTarget, string.format("เป้าหมาย: %s (%d/%d HP)", currentMob.name, math.floor(currentMob.hp), math.floor(currentMob.maxHp)))
        elseif ctrlState.lootTarget and ctrlState.lootTarget.inst and ctrlState.lootTarget.inst.Parent then
            setLbl(lblTarget, string.format("กำลังเก็บของ: %s x%d", ctrlState.lootTarget.label, ctrlState.lootTarget.qty))
        else
            setLbl(lblTarget, "เป้าหมายปัจจุบัน: รอม่อนเข้าระยะ <= " .. tostring(math.floor(State.ShootRangeM)) .. "m")
        end
        task.wait(0.4)
    end
end)
end
end)()

--// =========================================================================
--// CLEANUP
--// =========================================================================
genv._SupportS_AutoMob_Cleanup = function()
    if cleanedUp then return end
    cleanedUp = true
    State.Enabled = false
    stopAllAutoActions()
    pcall(function() RunService:UnbindFromRenderStep(RENDER_PRECAM_NAME) end)
    pcall(function() RunService:UnbindFromRenderStep(RENDER_BIND_NAME) end)
    clearEspMap(mobEspMap)
    clearEspMap(dropEspMap)
    pcall(function() if overlayFolder then overlayFolder:Destroy() end end)
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    for _, t in ipairs(threads) do pcall(task.cancel, t) end
    if Library and type(Library.Destroy) == "function" then pcall(function() Library:Destroy() end) end
    genv._SupportS_AutoMob_Cleanup = nil
end

notify(
    "Support S || ยิงม่อน + เก็บของตก",
    loadedCfg and "โหลดเรียบร้อย! ตั้งระยะยิง + กด F6 เพื่อเริ่มทำงาน" or "โหลดเรียบร้อย! ตั้งระยะยิงในเมนูแล้วกด F6 เพื่อเริ่ม",
    4
)
