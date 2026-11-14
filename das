--[[
    KORAKIT X — RAYCITY RB (KORAKIT X GLASS UI)
    PlaceId: 117419079466193 • UniverseId: 10772794231

    Everything drives the car for real. Long legs use the game's own AutoDrive
    (its pending request is written directly, because AutoDrive refuses to
    start during a mission); short legs steer through the AutoThrottle /
    AutoBrake / AutoSteer attributes AutoDrive itself uses. The server tracks
    the car through CarStateUp, which the game pauses while the window is
    unfocused, so that pause is switched off or every pickup and NPC talk
    comes back "tooFar / stale".
--]]

local UNIVERSE_ID, PLACE_ID = 10772794231, 117419079466193
-- Safe to drop straight into an executor's auto-execute folder: auto-execute
-- can start before the DataModel knows its GameId (0), so wait for the load
-- before deciding, and do nothing in any other game.
if not game:IsLoaded() then game.Loaded:Wait() end
do
    local t0 = os.clock()
    while game.GameId == 0 and game.PlaceId == 0 and os.clock() - t0 < 60 do task.wait(0.2) end
end
if game.GameId ~= UNIVERSE_ID and game.PlaceId ~= PLACE_ID then
    warn("[TwoK] Raycity hub: not in Raycity RB, not loading")
    return
end

-- ── 1. TEARDOWN & RE-EXECUTION GUARD ──────────────────────────────────────────
local myToken = tick()
if _G.TwoKRaycityCleanup then
    pcall(_G.TwoKRaycityCleanup)
    task.wait(0.3)
end
_G.TwoKRaycityToken = myToken
_G.TwoKRaycityRunning = true

local function alive()
    return _G.TwoKRaycityRunning and _G.TwoKRaycityToken == myToken
end

local _conns, _cleanups = {}, {}
local function trackConn(c)
    table.insert(_conns, c)
    return c
end
local function onCleanup(fn)
    table.insert(_cleanups, fn)
end

_G.TwoKRaycityCleanup = function()
    _G.TwoKRaycityRunning = false
    _G.TwoKRaycityToken = nil
    for _, fn in ipairs(_cleanups) do pcall(fn) end
    table.clear(_cleanups)
    for _, c in ipairs(_conns) do pcall(function() c:Disconnect() end) end
    table.clear(_conns)
end

-- ── 2. SERVICES ───────────────────────────────────────────────────────────────
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
-- Some executors run scripts before the client has joined (auto-execute, early
-- loaders), when Players.LocalPlayer is still nil. Wait for the game and the
-- player instead of failing halfway through the build.
if not game:IsLoaded() then game.Loaded:Wait() end
local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end
LocalPlayer:WaitForChild("PlayerGui", 60)

local renv = (getrenv and getrenv()) or _G
local function gshared()
    return (renv and renv.shared) or shared
end

pcall(function()
    local vu = game:GetService("VirtualUser")
    trackConn(LocalPlayer.Idled:Connect(function()
        vu:CaptureController()
        vu:ClickButton2(Vector2.new())
    end))
end)

-- ── 3. CONFIG ─────────────────────────────────────────────────────────────────
local Config = {
    AutoMission = false,
    AutoCoin = false,
    PickMoney = true,
    PickSP = true,
    PickItem = true,
    NoTraffic = false,
    CruiseKmh = 130,
    NoProps = true,
    AutoGetItems = true,
    AutoStore = true,
    AutoSell = true,
    AutoSellAll = false,
    SendTarget = "",
    SendAmount = 10000,
    AutoSend = false,
    SendKeep = 0,
    AutoTakeMail = false,
    HudScale = 1,
    AutoBoost = true,
    BoostKeepSP = 20,
    FastCorners = true,
    No3D = false,
    CapFps = false,
    FpsCap = 30,
    SellKeep = 1,
    MissionPick = "อัตโนมัติ (วนทุกภารกิจ)",
    KeepUploading = true,
    AutoEnter = true,
    CoinRange = 600,
    QuestDelay = 120, -- seconds to wait after a finished quest before taking the next one
    RestAway = true, -- drive somewhere else while waiting, then come back for the next quest
    RestPos = "", -- saved rest spot "x,y,z" (empty = pick another known NPC spot)
    MacroPick = "", -- recorded macro that "play macro" uses
    NoGameAutoDrive = true, -- never call the game's AutoDrive (no "ขับอัตโนมัติ" banner); steer with our own inputs
}
local NO_PERSIST = { AutoMission = true, AutoCoin = true }
local CFG_DIR, CFG_FILE = "KORAKIT XScript_Raycity", "KORAKIT XScript_Raycity/config.json"

pcall(function()
    if not (isfile and readfile and isfile(CFG_FILE)) then return end
    local data = HttpService:JSONDecode(readfile(CFG_FILE))
    for k, v in pairs(data) do
        if Config[k] ~= nil and not NO_PERSIST[k] and type(v) == type(Config[k]) then Config[k] = v end
    end
end)

-- ── CONFIG PROFILES ───────────────────────────────────────────────────────────
-- Named snapshots of Config in KORAKIT XScript_Raycity/profiles/<name>.json. Unlike the
-- running config.json, a profile also keeps AutoMission/AutoCoin, so an
-- auto-loaded profile can start farming as soon as the hub runs.
local PROFILE_DIR = CFG_DIR .. "/profiles"
local AUTOLOAD_FILE = CFG_DIR .. "/autoload.txt"

local function cleanProfileName(name)
    name = tostring(name or ""):gsub("[/\\:%*%?\"<>|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return name ~= "" and name:sub(1, 40) or nil
end

local function profileList()
    local out = {}
    pcall(function()
        if not (listfiles and isfolder and isfolder(PROFILE_DIR)) then return end
        for _, path in ipairs(listfiles(PROFILE_DIR)) do
            local name = tostring(path):match("([^/\\]+)%.json$")
            if name then out[#out + 1] = name end
        end
    end)
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

local function profileSave(name)
    name = cleanProfileName(name)
    if not name then return false, "ตั้งชื่อ config ก่อน" end
    if not writefile then return false, "executor นี้เขียนไฟล์ไม่ได้" end
    local ok, err = pcall(function()
        if makefolder and isfolder then
            if not isfolder(CFG_DIR) then makefolder(CFG_DIR) end
            if not isfolder(PROFILE_DIR) then makefolder(PROFILE_DIR) end
        end
        local out = {}
        for k, v in pairs(Config) do out[k] = v end
        writefile(PROFILE_DIR .. "/" .. name .. ".json", HttpService:JSONEncode(out))
    end)
    return ok, ok and name or tostring(err)
end

local function profileRead(name)
    name = cleanProfileName(name)
    if not (name and isfile and readfile) then return nil end
    local path = PROFILE_DIR .. "/" .. name .. ".json"
    if not isfile(path) then return nil end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    return ok and type(data) == "table" and data or nil
end

-- copies matching keys into Config; returns how many were applied
local function profileApply(data)
    local n = 0
    for k, v in pairs(data or {}) do
        if Config[k] ~= nil and type(v) == type(Config[k]) then
            Config[k] = v
            n += 1
        end
    end
    return n
end

local function profileDelete(name)
    name = cleanProfileName(name)
    if not (name and delfile and isfile) then return false end
    local path = PROFILE_DIR .. "/" .. name .. ".json"
    if not isfile(path) then return false end
    return (pcall(delfile, path))
end

local function autoloadGet()
    local ok, v = pcall(function()
        return isfile and readfile and isfile(AUTOLOAD_FILE) and readfile(AUTOLOAD_FILE) or nil
    end)
    return ok and cleanProfileName(v) or nil
end

local function autoloadSet(name)
    pcall(function()
        if not name then
            if delfile and isfile and isfile(AUTOLOAD_FILE) then delfile(AUTOLOAD_FILE) end
            return
        end
        if makefolder and isfolder and not isfolder(CFG_DIR) then makefolder(CFG_DIR) end
        writefile(AUTOLOAD_FILE, name)
    end)
end

do
    local name = autoloadGet()
    local data = name and profileRead(name)
    if data then profileApply(data) end
end

-- KORAKIT X requested startup preset: enforce after saved config/profile loading.
-- Only the explicitly requested features start enabled; all other toggles start off.
Config.AutoMission = false -- was true: the car started driving by itself on launch (turn it on by hand)
Config.CruiseKmh = 200
Config.MissionPick = "S71 ชายหนุ่มผู้โดดเดี่ยว (Lv4)"
Config.AutoSellAll = true
Config.AutoSell = false
Config.AutoStore = false
Config.AutoGetItems = true
Config.AutoBoost = true
Config.FastCorners = true
Config.NoTraffic = true
Config.NoProps = true
Config.AutoCoin = false
Config.PickMoney = false
Config.PickSP = false
Config.PickItem = false
Config.No3D = false
Config.CapFps = false
Config.AutoSend = false
Config.AutoTakeMail = false
Config.AutoEnter = false
Config.KeepUploading = false

local saveQueued = false
local function saveConfig()
    if saveQueued or not writefile then return end
    saveQueued = true
    task.delay(1, function()
        saveQueued = false
        pcall(function()
            if makefolder and isfolder and not isfolder(CFG_DIR) then makefolder(CFG_DIR) end
            local out = {}
            for k, v in pairs(Config) do
                if not NO_PERSIST[k] then out[k] = v end
            end
            writefile(CFG_FILE, HttpService:JSONEncode(out))
        end)
    end)
end

local Status = {
    Mission = "ปิดอยู่",
    Coin = "ปิดอยู่",
    MissionsDone = 0,
    MissionsFailed = 0,
    Coins = 0,
    Gauge = nil,
    Remaining = nil,
}

-- ── AUTO ENTER (intro → channel → driver) ────────────────────────────────────
-- Runs from join (put the hub in the executor's auto-execute folder):
--   * opening cutscene: RaycityCutsceneSkip.Skip button / Space key
--   * channel select: least crowded open channel → Connect (teleports; the
--     hub runs again there from auto-execute)
--   * driver select: RaycityStarterGui.ProfileStage.btGameStart
-- Stops once the car exists in the city.
local function enterPress(btn)
    if getconnections then
        local n = 0
        for _, sig in ipairs({ "Activated", "MouseButton1Click" }) do
            local ok, list = pcall(getconnections, btn[sig])
            if ok and type(list) == "table" then
                for _, c in ipairs(list) do
                    if c.Function then pcall(c.Function); n += 1 end
                end
            end
            if n > 0 then return true end
        end
    end
    if firesignal and pcall(firesignal, btn.Activated) then return true end
    return pcall(function()
        local VIM = game:GetService("VirtualInputManager")
        local inset = game:GetService("GuiService"):GetGuiInset()
        local p = btn.AbsolutePosition + btn.AbsoluteSize / 2 + inset
        VIM:SendMouseButtonEvent(p.X, p.Y, 0, true, game, 0)
        task.wait(0.05)
        VIM:SendMouseButtonEvent(p.X, p.Y, 0, false, game, 0)
    end)
end

local function shownOnScreen(g)
    if not (g and g.Parent) then return false end
    local p = g
    while p and not p:IsA("LayerCollector") do
        if p:IsA("GuiObject") and not p.Visible then return false end
        p = p.Parent
    end
    return p == nil or (p:IsA("ScreenGui") and p.Enabled)
end

-- Channel select GUI: rows are RaycityEntryChannel.*.ChannelN (Text "Ch.N",
-- Count "a/b", Ms "x ms") with Connect in the same panel. A fresh join
-- is not on a numbered channel, so Connect teleports to the chosen one: pick
-- the least crowded channel that is not full (then lowest ping).
local function channelChoice()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local rowsGui = pg and pg:FindFirstChild("RaycityEntryChannel")
    local btnGui = pg and pg:FindFirstChild("RaycityChannel")
    if not (rowsGui and rowsGui.Enabled) then return nil end
    -- the shown (modern) panel has its own Connect; RaycityChannel's is hidden
    local connectBtn = rowsGui:FindFirstChild("Connect", true)
    if not (connectBtn and connectBtn:IsA("GuiButton")) and btnGui then
        connectBtn = btnGui:FindFirstChild("Connect", true)
    end
    if not (connectBtn and connectBtn:IsA("GuiButton")) then return nil end
    local best, bestKey
    for _, row in ipairs(rowsGui:GetDescendants()) do
        if row:IsA("GuiButton") and row.Name:match("^Channel%d+$") then
            local cnt = row:FindFirstChild("Count", true)
            local ms = row:FindFirstChild("Ms", true)
            local a, b = tostring(cnt and cnt.Text or ""):match("(%d+)%s*/%s*(%d+)")
            a, b = tonumber(a), tonumber(b)
            local ping = tonumber(tostring(ms and ms.Text or ""):match("(%d+)")) or 999
            if a and b and a < b then
                local key = a * 1000 + ping
                if not bestKey or key < bestKey then best, bestKey = row, key end
            end
        end
    end
    return connectBtn, best
end

Status.Enter = "-"
task.spawn(function()
    if not Config.AutoEnter then return end
    local t0 = os.clock()
    local lastChannelTry = 0
    while alive() and os.clock() - t0 < 300 do
        if workspace:FindFirstChild("MyCar") and not LocalPlayer.PlayerGui:FindFirstChild("RaycityStarterGui") then
            Status.Enter = "เข้าเกมแล้ว"
            break
        end
        local pg = LocalPlayer.PlayerGui
        -- 1) opening cutscene
        local cut = pg:FindFirstChild("RaycityCutsceneSkip") or game:GetService("CoreGui"):FindFirstChild("RaycityCutsceneSkip", true)
        local skip = cut and cut:FindFirstChild("Skip", true)
        if skip and skip:IsA("GuiButton") then
            Status.Enter = "ข้ามอนิเมชัน"
            enterPress(skip)
            pcall(function()
                local VIM = game:GetService("VirtualInputManager")
                VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                task.wait(0.05)
                VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
            end)
        end
        -- 2) channel select: least crowded open channel, then Connect
        if os.clock() - lastChannelTry > 6 then
            local connectBtn, rowBtn = channelChoice()
            if connectBtn and rowBtn then
                lastChannelTry = os.clock()
                local label = rowBtn:FindFirstChild("Text", true)
                Status.Enter = "เข้า " .. tostring(label and label.Text or rowBtn.Name)
                enterPress(rowBtn)
                task.wait(0.5)
                enterPress(connectBtn)
            end
        end
        -- 3) driver select
        local sg = pg:FindFirstChild("RaycityStarterGui")
        local start = sg and sg:FindFirstChild("btGameStart", true)
        if start and start:IsA("GuiButton") and shownOnScreen(start) then
            Status.Enter = "กดเริ่มเกมด้วยตัวละครนี้"
            enterPress(start)
            task.wait(2)
        end
        task.wait(0.5)
    end
end)


-- ── 4. DRIVING CORE ───────────────────────────────────────────────────────────
local AutoDrive = require(ReplicatedStorage:WaitForChild("RaycityUi"):WaitForChild("AutoDrive"))
local ADState
for _, fn in ipairs({ AutoDrive.start, AutoDrive.isActive, AutoDrive.stop }) do
    for _, v in pairs(debug.getupvalues(fn)) do
        if type(v) == "table" and rawget(v, "active") ~= nil then
            ADState = v
            break
        end
    end
    if ADState then break end
end

-- AutoDrive's cruise cap (m/s); stock is 27.7 = 100 km/h, too slow for the
-- longer delivery timers
local stockMaxSpeed = AutoDrive.C and AutoDrive.C.maxSpeed
local function applyCruise()
    if AutoDrive.C and stockMaxSpeed then
        AutoDrive.C.maxSpeed = math.max(stockMaxSpeed, Config.CruiseKmh / 3.6)
    end
end
applyCruise()
onCleanup(function()
    if AutoDrive.C and stockMaxSpeed then AutoDrive.C.maxSpeed = stockMaxSpeed end
end)

local function getCar() return workspace:FindFirstChild("MyCar") end
local function getPart(name)
    local car = getCar()
    local p = car and car:FindFirstChild(name)
    return (p and p:IsA("BasePart")) and p or nil
end
local function flat(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude end

local function applyUploadFix()
    pcall(function()
        require(ReplicatedStorage.RaycityMultiplayer.RemoteCars).PAUSE_WHEN_UNFOCUSED = not Config.KeepUploading
    end)
end
applyUploadFix()
onCleanup(function()
    pcall(function()
        require(ReplicatedStorage.RaycityMultiplayer.RemoteCars).PAUSE_WHEN_UNFOCUSED = true
    end)
end)

local function adStop() pcall(AutoDrive.stop, "2k") end
local function adActive()
    local ok, v = pcall(AutoDrive.isActive)
    return ok and v
end
local Macro = { recording = false, pts = {}, playing = false }
local function adGo(dest)
    -- while a macro is recorded / played the game's AutoDrive (and its banner) stays off
    if Config.NoGameAutoDrive or Macro.recording or Macro.playing then return false end
    if not ADState then return false end
    adStop()
    ADState.pending = { dest = dest }
    local ok, res = pcall(AutoDrive.start)
    return ok and res ~= false
end

local function setIn(t, b, s)
    local car = getCar()
    if not car then return end
    car:SetAttribute("AutoThrottle", t)
    car:SetAttribute("AutoBrake", b)
    car:SetAttribute("AutoSteer", s)
end
local function clearIn()
    local car = getCar()
    if not car then return end
    for _, k in ipairs({ "AutoThrottle", "AutoBrake", "AutoSteer" }) do car:SetAttribute(k, nil) end
end
onCleanup(function()
    adStop()
    clearIn()
end)

local function yawOf(v) return math.atan2(-v.X, -v.Z) end

local function headingError(hull, pos)
    local d = (pos - hull.Position) * Vector3.new(1, 0, 1)
    local err = yawOf(d) - yawOf(hull.CFrame.LookVector)
    err = (err + math.pi) % (2 * math.pi) - math.pi
    return math.deg(err), d.Magnitude
end

-- Steer straight at a point (positive AutoSteer = left). Backs out when the
-- car stops making progress. rolling = leave the car moving afterwards.
-- Returns true when reached, false on timeout, "stuck" when it gave up.
local function approach(getPos, radius, maxT, stopCond, rolling)
    local hull = getPart("Hull")
    if not hull then return false end
    local t0 = os.clock()
    local reached = false
    local slowSince, unstucks = nil, 0
    while os.clock() - t0 < maxT and alive() do
        if stopCond and stopCond() then reached = true break end
        local pos = getPos()
        if not pos or not hull.Parent then break end
        local deg, dist = headingError(hull, pos)
        if dist <= radius then reached = true break end
        local speed = hull.AssemblyLinearVelocity.Magnitude

        if speed < 3 and os.clock() - t0 > 1 then
            slowSince = slowSince or os.clock()
            if os.clock() - slowSince > 1.2 then
                unstucks += 1
                if unstucks > 2 then
                    setIn(0, 1, 0)
                    task.wait(0.3)
                    clearIn()
                    return "stuck"
                end
                -- reverse with the wheel turned the other way, then retry
                setIn(0, 1, -math.clamp(deg / 25, -1, 1))
                task.wait(0.9)
                slowSince = nil
            end
        else
            slowSince = nil
        end

        local thr, brk = 0.7, 0
        local turn = math.abs(deg)
        if turn > 70 then
            thr = 0.3
        elseif turn > 30 then
            thr = 0.5
        end
        -- slow down for tight final turns only
        if dist < 30 and turn > 25 and speed > 25 then thr, brk = 0, 0.4 end
        setIn(thr, brk, math.clamp(deg / 25, -1, 1))
        task.wait(0.03)
    end
    if rolling and reached then
        clearIn()
    else
        setIn(0, 1, 0)
        task.wait(0.4)
        clearIn()
    end
    return reached
end

local function driveNear(pos, radius, stopCond, keepGoing, rolling)
    local hull = getPart("Hull")
    if not hull then return false end
    if not Config.NoGameAutoDrive and flat(pos, hull.Position) > 60 then
        adGo(pos)
        local t0 = os.clock()
        -- progress watchdog: AutoDrive keeps warping at roadblocks forever
        local bestD, bestAt = flat(pos, hull.Position), os.clock()
        while os.clock() - t0 < 150 and alive() and (not keepGoing or keepGoing()) do
            if stopCond and stopCond() then break end
            local d = flat(pos, hull.Position)
            if d < 35 then break end
            if d < bestD - 10 then
                bestD, bestAt = d, os.clock()
            elseif os.clock() - bestAt > 6 then
                adStop()
                clearIn()
                return "stuck"
            end
            if not adActive() then
                -- AutoDrive gave up (arrived short or refused); retry once
                if os.clock() - t0 > 2 and not adGo(pos) then break end
            end
            task.wait(0.1)
        end
        adStop()
    end
    if not alive() or (keepGoing and not keepGoing()) then return false end
    if stopCond and stopCond() then return true end
    local dist = flat(pos, hull.Position)
    local maxT = Config.NoGameAutoDrive and math.min(90, 8 + dist / 6) or (3 + dist / 12)
    return approach(function() return pos end, radius, maxT, stopCond, rolling)
end

-- ── 4b. SPEED: auto boost + faster corners ───────────────────────────────────
-- The car tops out around 155 km/h on its own, so the cruise cap is not the
-- limit. Boost uses the game's own boost() from RCDriveClient (checks and spends
-- SP like the key does). AutoDrive's corner caps (m/s by turn angle) are raised
-- a little; stock values are restored on cleanup or when switched off.
local Speed = { boostFn = nil, stockCaps = nil }
local function findBoostFn()
    if Speed.boostFn ~= nil then return Speed.boostFn or nil end
    Speed.boostFn = false
    for _, f in ipairs(getgc and getgc() or {}) do
        if type(f) == "function" and islclosure and islclosure(f) then
            local ok, src = pcall(debug.info, f, "s")
            if ok and tostring(src):find("RCDriveClient") and debug.info(f, "n") == "boost" then
                Speed.boostFn = f
                break
            end
        end
    end
    return Speed.boostFn or nil
end

local function applyCorners()
    local C = AutoDrive.C
    if not C then return end
    if not Speed.stockCaps then Speed.stockCaps = { C.cap1, C.cap2, C.cap3 } end
    local s = Speed.stockCaps
    if Config.FastCorners then
        C.cap1, C.cap2, C.cap3 = math.max(s[1], 46), math.max(s[2], 24), math.max(s[3], 16)
    else
        C.cap1, C.cap2, C.cap3 = s[1], s[2], s[3]
    end
end
applyCorners()
onCleanup(function()
    local C, s = AutoDrive.C, Speed.stockCaps
    if C and s then C.cap1, C.cap2, C.cap3 = s[1], s[2], s[3] end
end)

task.spawn(function()
    while alive() do
        if Config.AutoBoost and (Config.AutoMission or Config.AutoCoin) and adActive() then
            local D = gshared().RCDrive
            local ph = D and D.phys
            local car = getCar()
            local hull = getPart("Hull")
            if ph and hull and car and not ph.boosting then
                local kmh = hull.AssemblyLinearVelocity.Magnitude / 2 * 3.6
                local dbg = tostring(car:GetAttribute("AutoDriveDebug") or "")
                local cap = tonumber(dbg:match("cap=([%d%.]+)")) or 0
                local okSp, sp = pcall(D.sp)
                sp = okSp and tonumber(sp) or 0
                -- only on fast straight stretches, keeping some SP in reserve
                if kmh > 60 and cap >= 40 and sp >= math.max(tonumber(Config.BoostKeepSP) or 20, 50) then -- the game refuses boost below 50 SP and prints a warning
                    local fn = findBoostFn()
                    if fn then pcall(fn) end
                end
            end
        end
        task.wait(0.25)
    end
end)

-- ── 5. COINS ──────────────────────────────────────────────────────────────────
local Pickups = ReplicatedStorage:WaitForChild("RaycityPickups")
local PickupRemotes = Pickups:WaitForChild("Remotes")
local spots
do
    local PC = require(Pickups:WaitForChild("PickupClient"))
    local function scan(fn, depth)
        if spots or depth > 3 then return end
        for _, v in pairs(debug.getupvalues(fn)) do
            if type(v) == "function" then
                scan(v, depth + 1)
            elseif type(v) == "table" then
                local k, e = next(v)
                if type(k) == "number" and type(e) == "table" and e.uid and e.base then
                    spots = v
                    return
                end
            end
        end
    end
    pcall(scan, PC.start, 0)
end

-- spot types from PickupShared: 0 money, 1 SP, 2 item box
local TYPE_NAME = { [0] = "เหรียญ", [1] = "SP", [2] = "กล่องไอเทม" }
local function wantType(t)
    if t == 0 then return Config.PickMoney end
    if t == 1 then return Config.PickSP end
    if t == 2 then return Config.PickItem end
    return false
end

Status.Picked = { [0] = 0, [1] = 0, [2] = 0 }
trackConn(PickupRemotes.PickupResult.OnClientEvent:Connect(function(a)
    if type(a) == "table" and a.ok and a.uid then
        Status.Coins += 1
        if a.type and Status.Picked[a.type] then Status.Picked[a.type] += 1 end
    end
end))

-- Precise pickup approach. The game only eats a spot when the Hull passes
-- within ~1 stud, so speed is matched to the remaining distance, and a spot
-- that ends up close behind the car is reversed onto instead of circling.
local function pickupApproach(e, keepGoing)
    local hull = getPart("Hull")
    if not hull then return false end
    local d0 = flat(e.base, hull.Position)
    local t0 = os.clock()
    local maxT = 4 + d0 / 10
    local slowSince, unstucks = nil, 0
    local reversing = false
    while os.clock() - t0 < maxT and alive() and (not keepGoing or keepGoing()) do
        if e.eatT or e.dead or not hull.Parent then break end
        local deg, dist = headingError(hull, e.base)
        local vel = hull.AssemblyLinearVelocity
        local speed = vel.Magnitude
        local fwd = vel:Dot(hull.CFrame.LookVector)

        -- reverse onto spots that are close and behind; hysteresis avoids dithering
        if dist < 30 and math.abs(deg) > 115 then
            reversing = true
        elseif math.abs(deg) < 65 or dist > 40 then
            reversing = false
        end

        if speed < 2 and os.clock() - t0 > 1.2 then
            slowSince = slowSince or os.clock()
            if os.clock() - slowSince > 1.5 then
                unstucks += 1
                if unstucks > 2 then
                    setIn(0, 1, 0)
                    task.wait(0.3)
                    clearIn()
                    return "stuck"
                end
                -- wall in the way: back off with the wheel turned the other way
                setIn(0, 1, -math.clamp(deg / 25, -1, 1))
                task.wait(0.9)
                slowSince = nil
            end
        else
            slowSince = nil
        end

        if reversing then
            local back = (deg + 360) % 360 - 180 -- error measured from the tail
            if fwd > 6 then
                setIn(0, 1, 0) -- stop first, then the brake pedal reverses
            else
                setIn(0, 0.8, math.clamp(-back / 20, -1, 1))
            end
        else
            -- target speed falls with distance so the last metres are precise
            local want = math.clamp(dist * 1.1, 14, 70)
            if math.abs(deg) > 40 then want = math.min(want, 22) end
            local thr, brk = 0, 0
            if fwd < want - 3 then
                thr = math.abs(deg) > 70 and 0.35 or 0.75
            elseif fwd > want + 6 then
                brk = math.clamp((fwd - want) / 25, 0.2, 0.8)
            else
                thr = 0.25
            end
            setIn(thr, brk, math.clamp(deg / 20, -1, 1))
        end
        task.wait(0.03)
    end
    clearIn()
    return (e.eatT ~= nil) or (e.dead == true)
end

local triedCoin = {}
local function coinStep(keepGoing)
    local hull = getPart("Hull")
    if not (spots and hull) then
        Status.Coin = "รอรถ..."
        task.wait(1)
        return
    end
    -- cheapest next pickup: distance plus a penalty for turning around
    local best, bestScore, bd
    for uid, e in pairs(spots) do
        if wantType(e.type) and not e.eatT and not e.dead and (triedCoin[uid] or 0) < os.clock() then
            local deg, d = headingError(hull, e.base)
            if d <= Config.CoinRange then
                local score = d + math.abs(deg) * 1.2
                if e.type ~= 0 then score -= 80 end -- SP and boxes are worth the detour
                if not bestScore or score < bestScore then best, bestScore, bd = e, score, d end
            end
        end
    end
    if not best then
        Status.Coin = "ไม่มีของให้เก็บใกล้ๆ รอเกิดใหม่"
        clearIn()
        task.wait(2)
        return
    end
    triedCoin[best.uid] = os.clock() + 20
    Status.Coin = string.format("ไปเก็บ%s (ห่าง %d)", TYPE_NAME[best.type] or "ของ", bd)
    local function gone() return best.eatT ~= nil or best.dead == true end
    local res
    local hullNow = getPart("Hull")
    if hullNow and not Config.NoGameAutoDrive and flat(best.base, hullNow.Position) > 70 then
        -- long legs on the road network, stopping short so the finish is precise
        adGo(best.base)
        local t0 = os.clock()
        local bestD, bestAt = flat(best.base, hullNow.Position), os.clock()
        while os.clock() - t0 < 120 and alive() and keepGoing() and not gone() do
            local d = flat(best.base, hullNow.Position)
            if d < 45 then break end
            if d < bestD - 10 then
                bestD, bestAt = d, os.clock()
            elseif os.clock() - bestAt > 6 then
                res = "stuck"
                break
            end
            if not adActive() and os.clock() - t0 > 2 and not adGo(best.base) then break end
            task.wait(0.1)
        end
        adStop()
    end
    if res ~= "stuck" and not gone() and alive() and keepGoing() then
        res = pickupApproach(best, keepGoing)
    end
    Status.CoinLast = tostring(res) .. (gone() and "+" or "")
    if res == true or gone() then
        Status.CoinMiss, Status.CoinStuck = 0, 0
        local h = getPart("Hull")
        if h then Status.CoinGoodPos = h.Position end
    else
        Status.CoinMiss = (Status.CoinMiss or 0) + 1
    end
    if res == "stuck" then
        Status.CoinStuck = (Status.CoinStuck or 0) + 1
        if Status.CoinStuck >= 2 then
            -- wedged off the road (AutoDrive cannot plan from here): wiggle
            -- free, then drive straight back to the last place a pickup worked
            Status.Coin = "รถติด กำลังถอยกลับถนน"
            for i = 1, 2 do
                local dir = (i % 2 == 0) and -1 or 1
                setIn(0, 1, dir)
                task.wait(1.3)
                setIn(0.8, 0, -dir)
                task.wait(1.2)
            end
            clearIn()
            if Status.CoinGoodPos then
                approach(function() return Status.CoinGoodPos end, 10, 20, nil, false)
            end
            Status.CoinStuck = 0
        end
    end
    if res == "stuck" then
        -- whatever blocked this one blocks its neighbours too
        for uid, e in pairs(spots) do
            if flat(e.base, best.base) < 150 then triedCoin[uid] = os.clock() + 300 end
        end
        Status.Coin = "ทางตัน ข้ามจุดนี้ไป"
    end
end

-- ── 5b. NPC TRAFFIC ───────────────────────────────────────────────────────────
-- Traffic is simulated by RBRCTrafficClient's RenderStepped loop. Its
-- MaxRenderCars upvalue caps how many cars exist around you (0 = none), and
-- nativeHit/resolveHit are the collision solvers against your car.
local Traffic = { fn = nil, maxIdx = nil, maxOrig = nil, hits = {} }

local function findTrafficLoop()
    if Traffic.fn then return Traffic.fn end
    if not getconnections then return nil end
    for _, c in ipairs(getconnections(game:GetService("RunService").RenderStepped)) do
        local f = c.Function
        local ok, scr = pcall(function() return getfenv(f).script end)
        if ok and typeof(scr) == "Instance" and scr.Name == "RBRCTrafficClient" then
            Traffic.fn = f
            local attr = ReplicatedStorage.RBRCTraffic:GetAttribute("MaxRenderCars")
            local maxDefault = (type(attr) == "number" and attr > 0) and attr or 90
            for idx, v in pairs(debug.getupvalues(f)) do
                if type(v) == "function" then
                    local n = debug.info(v, "n")
                    if n == "nativeHit" or n == "resolveHit" then Traffic.hits[idx] = v end
                elseif type(v) == "number" and v == maxDefault and not Traffic.maxIdx then
                    Traffic.maxIdx, Traffic.maxOrig = idx, v
                end
            end
            return f
        end
    end
    return nil
end

local function noHit() return nil end
local function applyTraffic()
    local f = findTrafficLoop()
    if not f then return false end
    if Traffic.maxIdx then
        pcall(debug.setupvalue, f, Traffic.maxIdx, Config.NoTraffic and 0 or Traffic.maxOrig)
    end
    for idx, orig in pairs(Traffic.hits) do
        pcall(debug.setupvalue, f, idx, Config.NoTraffic and noHit or orig)
    end
    return true
end
if Config.NoTraffic then task.defer(applyTraffic) end

-- Trees and lamp poles: KrCollisionBuilder lets the car pass through them when
-- PROP_ALLOW (server verdict) and PROP_HIDE (graphics option) are both on.
-- Both are client-side; the server does not snap the car back.
local Props = { orig = nil, hidden = setmetatable({}, { __mode = "k" }) }
local KCB = (function()
    local ok, m = pcall(require, ReplicatedStorage:WaitForChild("KrCollisionBuilder", 10))
    return (ok and type(m) == "table" and m.setPropHidden) and m or nil
end)()

local function hideTreeVisuals(on)
    local city = workspace:FindFirstChild("KrCity")
    if not city then return end
    for _, tile in ipairs(city:GetChildren()) do
        local trees = tile:FindFirstChild("Trees")
        if trees and (on and not Props.hidden[trees] or not on and Props.hidden[trees]) then
            Props.hidden[trees] = on or nil
            for _, d in ipairs(trees:GetDescendants()) do
                if d:IsA("BasePart") then d.LocalTransparencyModifier = on and 1 or 0 end
            end
        end
    end
end

local function applyProps()
    if not KCB then return false end
    if not Props.orig then
        Props.orig = {
            at = KCB.PROP_ALLOW.trees, ap = KCB.PROP_ALLOW.poles,
            ht = KCB.PROP_HIDE.trees, hp = KCB.PROP_HIDE.poles,
        }
    end
    if Config.NoProps then
        KCB.PROP_ALLOW.trees, KCB.PROP_ALLOW.poles = true, true
        pcall(KCB.setPropHidden, true, true)
    else
        local o = Props.orig
        KCB.PROP_ALLOW.trees, KCB.PROP_ALLOW.poles = o.at, o.ap
        pcall(KCB.setPropHidden, o.ht, o.hp)
    end
    pcall(hideTreeVisuals, Config.NoProps)
    return true
end
task.spawn(function()
    -- the game re-applies its own verdict now and then; keep ours on top
    while alive() do
        if Config.NoProps and KCB and not (KCB.PROP_PASS.trees and KCB.PROP_PASS.poles) then applyProps() end
        if Config.NoProps then pcall(hideTreeVisuals, true) end
        task.wait(3)
    end
end)
onCleanup(function()
    if Config.NoProps and Props.orig then
        Config.NoProps = false
        applyProps()
        Config.NoProps = true
    end
end)
onCleanup(function()
    if Config.NoTraffic then
        Config.NoTraffic = false
        applyTraffic()
        Config.NoTraffic = true
    end
end)

-- ── 6. MISSIONS ───────────────────────────────────────────────────────────────
local QuestRemotes = ReplicatedStorage:WaitForChild("RBRCQuest"):WaitForChild("Remotes")
local QuestRequest = QuestRemotes:WaitForChild("QuestRequest")
local QuestPush = QuestRemotes:WaitForChild("QuestPush")

local missionLast, missionResult = {}, nil
trackConn(QuestPush.OnClientEvent:Connect(function(a)
    if type(a) ~= "table" then return end
    if a.op == "update" then
        missionLast = a
        Status.UpdateAt = os.clock()
        Status.Gauge = a.gauge
        Status.Remaining = a.remainingMs
    elseif a.op == "result" then
        missionResult = a
    end
end))

local function questInvoke(payload)
    local ok, res = pcall(QuestRequest.InvokeServer, QuestRequest, payload)
    if ok and type(res) == "table" then return res end
    return nil
end

-- mission givers seen so far (NPCs only exist while streamed in)
local knownGivers = {}
local function scanGivers()
    local folder = workspace:FindFirstChild("RBRCNpcs")
    if not folder then return end
    for _, m in ipairs(folder:GetChildren()) do
        local id = m:GetAttribute("RBRCNpcId")
        -- mission:* taxi rides, mission24:* side jobs, thtalk:* deliveries
        if type(id) == "string" and (id:match("^mission:") or id:match("^mission24:") or id:match("^thtalk:")) then
            local ok, pivot = pcall(m.GetPivot, m)
            if ok then
                knownGivers[id] = knownGivers[id] or {}
                knownGivers[id].pos = pivot.Position
                knownGivers[id].mark = m:GetAttribute("MarkType")
            end
        end
    end
end

-- Best giver = most money per metre of driving. Unknown givers are tried
-- with an optimistic guess so every NPC gets talked to once; after a run
-- the giver rests briefly so the loop rotates through the reward pools.
local function nearestGiver()
    scanGivers()
    local root = getPart("Root")
    if not root then return nil end
    local bestId, best, bestScore
    local now = os.clock()
    for id, g in pairs(knownGivers) do
        if (g.blockedUntil or 0) < now then
            local d = flat(g.pos, root.Position)
            local money = g.money or 500
            local score = money / (d + 600)
            -- a resting giver is only used when nothing else is available
            if (g.restUntil or 0) > now then score -= 10 end
            if not bestScore or score > bestScore then bestId, best, bestScore = id, g, score end
        end
    end
    return bestId, best
end

-- the talk reply also opens the game's offer window, which holds the car
local function closeOfferWindow()
    local gui = LocalPlayer.PlayerGui:FindFirstChild("RaycityQuestUi")
    local offer = gui and gui:FindFirstChild("MissionOffer")
    local no = offer and offer:FindFirstChild("No")
    if no and no:IsA("GuiButton") and getconnections then
        for _, c in ipairs(getconnections(no.Activated)) do pcall(c.Function) end
    end
end

local function missionGuideDest()
    local Nav = gshared().RaycityNavigation
    if not (Nav and Nav.getGuide) then return nil end
    local ok, g = pcall(Nav.getGuide)
    if ok and type(g) == "table" and g.source == "mission" and g.points and #g.points > 0 then
        return g.points[#g.points], g.version
    end
    return nil
end

local followMission -- defined below runMission
local PhysicsMod = (function()
    local ok, m = pcall(function() return require(ReplicatedStorage.RCDrive.Physics) end)
    return ok and type(m) == "table" and m or nil
end)()

-- ── 6b. ROAD FIGHT (Derix etc., Lv4+) ────────────────────────────────────────
-- Road Fight NPCs have fixed positions in RoadFightData, so they can be driven
-- to even when not streamed in. Talking anchors the car under the hold owner
-- "rbrcRfTalk" (normally released by the game's dialog), so it is released here.
local RoadFightRequest = QuestRemotes:WaitForChild("RoadFightRequest")
local RFData = (function()
    local ok, m = pcall(require, ReplicatedStorage.RBRCQuest:WaitForChild("RoadFightData"))
    return ok and m or nil
end)()
local rfGivers = {}

local function playerLv()
    return tonumber(LocalPlayer:GetAttribute("RaycityPlayerLv")) or 1
end

local function releaseRfHold()
    local T = gshared().RaycityTownServices
    if T and T.holdRef then pcall(T.holdRef, "rbrcRfTalk", false) end
end

local function rfInvoke(payload)
    local ok, res = pcall(RoadFightRequest.InvokeServer, RoadFightRequest, payload)
    if ok and type(res) == "table" then return res end
    return nil
end

local function rfGiverById(npcId)
    if not (RFData and type(RFData.fights) == "table") then return nil end
    for _, f in pairs(RFData.fights) do
        if f.npcId == npcId and type(f.pos) == "table" then
            local g = rfGivers[npcId] or {}
            rfGivers[npcId] = g
            g.npcId, g.level = f.npcId, f.level or 0
            g.name = f.nativeName or f.nameFallback or tostring(f.npcId)
            g.pos = Vector3.new(f.pos[1], f.pos[2], f.pos[3])
            return g
        end
    end
    return nil
end

-- fixed NPC placements: QuestData.npcRows = {id, _, _, model, tex, anim, x, y, z, ...}
local npcPosCache
local function staticNpcPos(id)
    if not npcPosCache then
        npcPosCache = {}
        pcall(function()
            local QD = require(ReplicatedStorage.RBRCQuest:WaitForChild("QuestData"))
            for _, r in pairs(QD.npcRows) do
                if type(r) == "table" and type(r[1]) == "string" and tonumber(r[7]) then
                    npcPosCache[r[1]] = Vector3.new(r[7], r[8], r[9])
                end
            end
        end)
    end
    return npcPosCache[id]
end

-- dropdown entries: missions verified with this hub (rf = Road Fight npcId)
local MISSION_CHOICES = {
    { label = "อัตโนมัติ (วนทุกภารกิจ)" },
    { label = "Road Fight: Derix (Lv4)", rf = 1676 },
    { label = "Road Fight: Do young (Lv7)", rf = 1681 },
    { label = "S70 คนข้างถนน (Lv4)", npc = "mission24:70" },
    { label = "S71 ชายหนุ่มผู้โดดเดี่ยว (Lv4)", npc = "mission24:71" },
    { label = "S76 สาวผู้ประสบภัย (Lv12)", npc = "mission24:76" },
    { label = "Road Fight: Kaori (Lv11)", rf = 1689 },
    { label = "Road Fight: Yoko (Lv13)", rf = 1693 },
}
local MISSION_BY_LABEL = {}
for _, c in ipairs(MISSION_CHOICES) do MISSION_BY_LABEL[c.label] = c end

local function chooseRfMission(missions)
    local best, bestKey
    for _, m in ipairs(missions or {}) do
        if m.canAccept and m.playable ~= false and m.questId then
            -- unplayed first, then fully supported routes, then higher slot
            local key = (m.cleared and 0 or 100) + ((m.reasons and #m.reasons > 0) and 0 or 10) + (m.slot or 0)
            if not bestKey or key > bestKey then best, bestKey = m, key end
        end
    end
    return best
end

local function runRoadFight(g, keepGoing)
    Status.Mission = "ขับไปหา Road Fight " .. g.name
    -- talk range is 8 m (16 studs); the NPC body blocks getting much closer
    local arrived = driveNear(g.pos, 8, nil, keepGoing)
    if arrived ~= true then
        if arrived == "stuck" then g.blockedUntil = os.clock() + 60 end
        return
    end
    if not keepGoing() then return end
    setIn(0, 1, 0)
    task.wait(0.8)

    local root = getPart("Root")
    if not root then return end
    local talk = rfInvoke({ op = "talk", npcId = g.npcId, carPos = root.Position })
    if not (talk and talk.ok) then
        releaseRfHold()
        clearIn()
        Status.Mission = "คุย Road Fight ไม่สำเร็จ: " .. tostring(talk and (talk.reason or talk.reasonKey) or "?")
        g.blockedUntil = os.clock() + 120
        return
    end
    local m = chooseRfMission(talk.missions)
    if not m then
        releaseRfHold()
        clearIn()
        Status.Mission = g.name .. ": ไม่มีรอบที่รับได้"
        g.blockedUntil = os.clock() + 1800
        return
    end

    missionResult, missionLast = nil, {}
    local accept = rfInvoke({ op = "accept", questId = m.questId, carPos = root.Position })
    clearIn()
    if not (accept and accept.ok) then
        releaseRfHold()
        Status.Mission = "รับ Road Fight ไม่ได้: " .. tostring(accept and (accept.reason or accept.reasonKey) or "?")
        g.blockedUntil = os.clock() + 300
        return
    end
    -- the quest client confirms boarding by itself; then free the car
    task.wait(1.5)
    releaseRfHold()

    local stockCruise = Config.CruiseKmh
    if AutoDrive.C and stockMaxSpeed then
        AutoDrive.C.maxSpeed = math.max(stockMaxSpeed, math.max(stockCruise, 160) / 3.6)
    end
    local before = Status.MissionsDone
    followMission(tostring(m.title or m.questId), keepGoing)
    applyCruise()
    if Status.MissionsDone == before then g.blockedUntil = os.clock() + 120 end
end

-- ── 6b. DRIVING MACROS (record a route by driving it, replay it later) ─────────
-- A macro is the car's path sampled every ~15 studs while you drive by hand.
-- Replay steers through the points with approach() (AutoThrottle/Brake/Steer),
-- so it does not use the game's AutoDrive for the macro itself.
local MACRO_DIR = CFG_DIR .. "/macros"
local MACRO_NONE = "(ไม่ใช้)"
onCleanup(function() Macro.recording = false end)

local function macroList()
    local out = {}
    pcall(function()
        if not (listfiles and isfolder and isfolder(MACRO_DIR)) then return end
        for _, path in ipairs(listfiles(MACRO_DIR)) do
            local name = tostring(path):match("([^/\\]+)%.json$")
            if name then out[#out + 1] = name end
        end
    end)
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

local function macroOptions()
    local o = { MACRO_NONE }
    for _, n in ipairs(macroList()) do o[#o + 1] = n end
    return o
end

local function macroRead(name)
    if not (name and name ~= "" and name ~= MACRO_NONE and readfile and isfile) then return nil end
    local ok, data = pcall(function()
        local f = MACRO_DIR .. "/" .. name .. ".json"
        if not isfile(f) then return nil end
        return HttpService:JSONDecode(readfile(f))
    end)
    if ok and type(data) == "table" and #data >= 2 then return data end
    return nil
end

local function macroWrite(name, pts)
    name = cleanProfileName(name)
    if not name then return false, "ตั้งชื่อมาโครก่อน" end
    if not writefile then return false, "executor นี้เขียนไฟล์ไม่ได้" end
    local ok, e = pcall(function()
        if makefolder and isfolder then
            if not isfolder(CFG_DIR) then makefolder(CFG_DIR) end
            if not isfolder(MACRO_DIR) then makefolder(MACRO_DIR) end
        end
        writefile(MACRO_DIR .. "/" .. name .. ".json", HttpService:JSONEncode(pts))
    end)
    if not ok then return false, tostring(e):sub(1, 60) end
    return true, name
end

local function macroStartRec()
    if Macro.recording then return end
    Macro.recording = true
    Macro.pts = {}
    task.spawn(function()
        while alive() and Macro.recording do
            -- manual driving only: keep the game's AutoDrive and our auto inputs off
            if adActive() then adStop() end
            clearIn()
            local hull = getPart("Hull")
            if hull then
                local p = hull.Position
                local last = Macro.pts[#Macro.pts]
                if not last or (Vector3.new(last[1], last[2], last[3]) - p).Magnitude >= 15 then
                    Macro.pts[#Macro.pts + 1] = { math.round(p.X * 10) / 10, math.round(p.Y * 10) / 10, math.round(p.Z * 10) / 10 }
                end
            end
            task.wait(0.2)
        end
    end)
end

local function macroStopRec()
    Macro.recording = false
    return Macro.pts
end

-- tick() is called every step (use it to update a status text)
local function macroPlay(pts, keepGoing, tick)
    if Macro.playing or type(pts) ~= "table" or #pts < 2 then return false end
    Macro.playing = true
    local function go() return alive() and (not keepGoing or keepGoing()) end
    local function stop()
        if tick then tick() end
        return not go()
    end
    local function pt(i)
        local p = pts[i]
        return Vector3.new(p[1], p[2], p[3])
    end
    local ok, res = pcall(function()
        local hull = getPart("Hull")
        if not hull then return false end
        -- get to the start of the route first
        local d0 = flat(pt(1), hull.Position)
        if d0 > 25 then
            local r = approach(function() return pt(1) end, 20, math.min(60, 6 + d0 / 8), stop)
            if r ~= true then return false end
        end
        local fails, i = 0, 2
        while i <= #pts and go() do
            local target = pt(i)
            local r = approach(function() return target end, 16, 15, stop, i < #pts)
            if r == true then
                fails = 0
            else
                fails += 1
                if fails >= 4 then return false end
            end
            i += 1
        end
        return go()
    end)
    Macro.playing = false
    clearIn()
    return ok and res
end

local function macroByName(name)
    return macroRead(name)
end

local function savedRestPos()
    local x, y, z = tostring(Config.RestPos or ""):match("^%s*(-?[%d%.]+)%s*,%s*(-?[%d%.]+)%s*,%s*(-?[%d%.]+)%s*$")
    if x then return Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
end

-- where to wait: the saved spot, else a random known NPC spot a few hundred
-- metres away (those are on drivable roads)
local function pickRestSpot()
    local saved = savedRestPos()
    if saved then return saved end
    scanGivers()
    local root = getPart("Root")
    if not root then return nil end
    local list = {}
    for _, g in pairs(knownGivers) do
        if g.pos then
            local d = flat(g.pos, root.Position)
            if d > 250 and d < 2000 then list[#list + 1] = g.pos end
        end
    end
    if #list == 0 then return nil end
    return list[math.random(1, #list)]
end

local function runMission(keepGoing)
    -- a mission already running (reload, or started by hand): finish it first
    local movFolder = workspace:FindFirstChild("RBRCMissionCars")
    local chaseLive = movFolder and movFolder:FindFirstChild("MovCar") and os.clock() - (Status.UpdateAt or 0) < 3
    if missionGuideDest() or chaseLive then
        missionResult = nil
        followMission("ภารกิจที่ค้างอยู่", keepGoing)
        return
    end

    -- a mission picked in the dropdown: always go to that one NPC
    local choice = MISSION_BY_LABEL[Config.MissionPick]
    if choice and choice.rf then
        local g = rfGiverById(choice.rf)
        -- a picked NPC has no alternative, so never sit out the long backoff
        if g and (g.blockedUntil or 0) > os.clock() + 10 then g.blockedUntil = os.clock() + 10 end
        if not g then
            Status.Mission = "หา Road Fight นี้ไม่เจอ"
            task.wait(3)
        elseif (g.blockedUntil or 0) > os.clock() then
            Status.Mission = string.format("%s: รอ NPC พร้อม ลองใหม่ใน %d วิ", g.name, g.blockedUntil - os.clock())
            task.wait(1)
        else
            runRoadFight(g, keepGoing)
        end
        return
    end

    local id, giver
    if choice and choice.npc then
        id = choice.npc
        scanGivers()
        giver = knownGivers[id] or {}
        knownGivers[id] = giver
        giver.pos = giver.pos or staticNpcPos(id)
        giver.restUntil = nil
        if (giver.blockedUntil or 0) > os.clock() + 10 then giver.blockedUntil = os.clock() + 10 end
        if not giver.pos then
            Status.Mission = "หาตำแหน่ง NPC " .. id .. " ไม่เจอ"
            task.wait(3)
            return
        end
        if (giver.blockedUntil or 0) > os.clock() then
            Status.Mission = string.format("%s: รอ NPC พร้อม ลองใหม่ใน %d วิ", choice.label, giver.blockedUntil - os.clock())
            task.wait(1)
            return
        end
    else
        -- auto mode: regular givers only; Road Fight is picked from the dropdown
        id, giver = nearestGiver()
    end
    if not id then
        Status.Mission = "ไม่เจอ NPC ภารกิจ (ลองขับไปแถวที่มี NPC)"
        task.wait(3)
        return
    end

    Status.Mission = "ขับไปหา NPC " .. id
    local arrived = driveNear(giver.pos, 5, nil, keepGoing)
    if arrived ~= true then
        if arrived == "stuck" then giver.blockedUntil = os.clock() + 30 end
        return
    end
    if not keepGoing() then return end
    task.wait(0.4)

    local root = getPart("Root")
    if not root then return end
    local talk = questInvoke({ op = "talk", npcId = id, carPos = root.Position })
    if not (talk and talk.ok and talk.offers) then
        Status.Mission = "คุยกับ NPC ไม่สำเร็จ: " .. tostring(talk and (talk.reason or talk.why) or "?")
        giver.blockedUntil = os.clock() + 60
        closeOfferWindow()
        task.wait(1)
        return
    end

    local offer
    for _, o in ipairs(talk.offers) do
        if o.playable ~= false and o.questId then offer = o break end
    end
    if not offer then
        Status.Mission = "NPC นี้ไม่มีภารกิจที่รับได้"
        giver.blockedUntil = os.clock() + 600
        closeOfferWindow()
        questInvoke({ op = "talkEnd", npcId = id })
        return
    end
    local preview = offer.rewardPreview and offer.rewardPreview[1]
    if preview and preview.money then giver.money = preview.money end

    missionResult, missionLast = nil, {}
    local accept = questInvoke({ op = "accept", questId = offer.questId, carPos = root.Position, carLook = root.CFrame.LookVector })
    if not (accept and accept.ok) then
        Status.Mission = "รับภารกิจไม่ได้: " .. tostring(accept and (accept.reason or accept.reasonKey) or "?")
        giver.blockedUntil = os.clock() + 120
        closeOfferWindow()
        return
    end
    -- rotate: rest this giver so the next run tries another reward pool
    giver.restUntil = os.clock() + 240
    if accept.needsBoarding then
        Status.Mission = "รอผู้โดยสารขึ้นรถ"
        task.wait(2.5)
        questInvoke({ op = "boarded", questId = offer.questId })
    end

    followMission(tostring(offer.title or offer.questId), keepGoing)
end

-- Drives the active mission's guide until the server sends its result.
followMission = function(title, keepGoing)
    local curVer, chaseAt, lastSlideAt
    local t0 = os.clock()
    while alive() and keepGoing() and not missionResult and os.clock() - t0 < 600 do
        local dest, ver = missionGuideDest()
        local hull = getPart("Hull")
        local rootPart = getPart("Root")
        if rootPart and rootPart.Anchored then releaseRfHold() end
        -- chase missions (MovChase: "catch the thief") have no guide point;
        -- the target is the moving car in workspace.RBRCMissionCars
        local movFolder = workspace:FindFirstChild("RBRCMissionCars")
        local movCar = (not dest) and movFolder and movFolder:FindFirstChild("MovCar")
        if movCar and os.clock() - (Status.UpdateAt or 0) > 8 then
            break -- leftover thief car from a finished mission
        end
        if movCar and hull then
            local okP, tp = pcall(function() return movCar:GetPivot().Position end)
            if okP then
                local d = flat(tp, hull.Position)
                if AutoDrive.C and stockMaxSpeed then
                    AutoDrive.C.maxSpeed = math.max(stockMaxSpeed, 200 / 3.6)
                end
                if d > 70 and Config.NoGameAutoDrive then
                    approach(function() return tp end, 60, 1.5, function() return missionResult ~= nil or not keepGoing() end, true)
                elseif d > 70 then
                    if not chaseAt or flat(tp, chaseAt) > 40 or not adActive() then
                        chaseAt = tp
                        adGo(tp)
                    end
                else
                    -- close: aim ahead of the thief using its measured speed and ram it
                    adStop()
                    chaseAt = nil
                    local prevP, prevT = tp, os.clock()
                    local tRam = os.clock()
                    while os.clock() - tRam < 4 and movCar.Parent and not missionResult and alive() and keepGoing() do
                        local okQ, q = pcall(function() return movCar:GetPivot().Position end)
                        if not okQ then break end
                        local now = os.clock()
                        local vel = (now > prevT) and (q - prevP) / (now - prevT) or Vector3.zero
                        prevP, prevT = q, now
                        local deg, dd = headingError(hull, q + vel * math.clamp(flat(q, hull.Position) / 60, 0, 0.8))
                        if dd > 120 then break end
                        setIn(1, 0, math.clamp(deg / 18, -1, 1))
                        -- the attack is the side-slide (Z/X): fire it toward the
                        -- thief while it is beside us inside the 14 m prompt range
                        local rel = (q - hull.Position) * Vector3.new(1, 0, 1)
                        local side = rel:Dot(hull.CFrame.RightVector)
                        if rel.Magnitude < 24 and math.abs(side) > 2 and now - (lastSlideAt or 0) > 1.6 then
                            lastSlideAt = now
                            local ph = gshared().RCDrive and gshared().RCDrive.phys
                            if ph and PhysicsMod and PhysicsMod.sideSlide then
                                pcall(PhysicsMod.sideSlide, ph, side < 0)
                            end
                        end
                        task.wait(0.03)
                    end
                    clearIn()
                end
                Status.Mission = string.format("%s • ไล่จับ ห่าง %d • ความพอใจ %s • เหลือ %s วิ", title, d,
                    Status.Gauge and string.format("%.0f", Status.Gauge) or "-",
                    Status.Remaining and string.format("%.0f", Status.Remaining / 1000) or "-")
            end
            task.wait(0.3)
            continue
        end
        if dest and hull and flat(dest, hull.Position) < 45 then
            -- AutoDrive parks short of the zone and re-plans in circles;
            -- steer through the last stretch directly until the guide moves on
            adStop()
            local startVer = ver
            local function movedOn()
                local _, v = missionGuideDest()
                return missionResult ~= nil or v ~= startVer
            end
            -- slow, speed-matched finish so "stop" zones are entered under control
            local t1 = os.clock()
            while os.clock() - t1 < 10 and alive() and keepGoing() and not movedOn() do
                local p = missionGuideDest()
                if not p then break end
                local deg, dist = headingError(hull, p)
                if dist <= 3 then break end
                local fwd = hull.AssemblyLinearVelocity:Dot(hull.CFrame.LookVector)
                local want = math.clamp(dist * 0.9, 8, 55)
                if math.abs(deg) > 40 then want = math.min(want, 18) end
                local thr, brk = 0, 0
                if fwd < want - 3 then
                    thr = math.abs(deg) > 70 and 0.35 or 0.7
                elseif fwd > want + 5 then
                    brk = math.clamp((fwd - want) / 25, 0.2, 0.8)
                else
                    thr = 0.2
                end
                setIn(thr, brk, math.clamp(deg / 20, -1, 1))
                task.wait(0.03)
            end
            if not movedOn() then
                -- "stop" destinations only count once the car stands still in
                -- the zone: brake and hold until the game moves the guide on
                local t2 = os.clock()
                while os.clock() - t2 < 4 and alive() and keepGoing() and not movedOn() do
                    setIn(0, 1, 0)
                    -- brake while stopped would reverse; release once stationary
                    if hull.AssemblyLinearVelocity.Magnitude < 1 then setIn(0, 0, 0) end
                    task.wait(0.05)
                end
            end
            clearIn()
            curVer = nil
        elseif dest and Config.NoGameAutoDrive then
            -- own steering toward the guide point; hands over to the close-range branch within 45
            approach(function() return dest end, 40, 4, function() return missionResult ~= nil or not keepGoing() end, true)
        elseif dest and (ver ~= curVer or not adActive()) then
            curVer = ver
            adGo(dest)
        end
        Status.Mission = string.format("%s • ความพอใจ %s • เหลือ %s วิ", title,
            Status.Gauge and string.format("%.0f", Status.Gauge) or "-",
            Status.Remaining and string.format("%.0f", Status.Remaining / 1000) or "-")
        task.wait(0.5)
    end
    adStop()
    clearIn()
    applyCruise()

    if missionResult then
        if missionResult.success ~= false and missionResult.reasonKey ~= "stMissionError" then
            Status.MissionsDone += 1
            local items = type(missionResult.items) == "table" and #missionResult.items or 0
            Status.Items = (Status.Items or 0) + items
            Status.Mission = string.format("สำเร็จ %s +%s เงิน +%d ไอเทม", title, tostring(missionResult.money or 0), items)
            -- wait before taking the next quest (stops early if AutoMission is turned off)
            local doneMsg = Status.Mission
            local delay = tonumber(Config.QuestDelay) or 120
            local tWait = os.clock()
            local function waitLeft()
                local left = math.max(0, math.ceil(delay - (os.clock() - tWait)))
                Status.Mission = string.format("%s | รอรับเควสต่อ %d:%02d", doneMsg, left // 60, left % 60)
                return left
            end
            local function waitOver() return waitLeft() <= 0 end
            local function stillOn() return alive() and keepGoing() end
            -- drive to a rest spot first; the next quest
            -- then starts with a drive back to the NPC
            if Config.RestAway then
                local spot = pickRestSpot()
                if spot then
                    pcall(driveNear, spot, 30, waitOver, stillOn)
                    adStop()
                    clearIn()
                end
            end
            while stillOn() and not waitOver() do
                task.wait(1)
            end

        else
            Status.MissionsFailed += 1
            Status.Mission = "ภารกิจไม่ผ่าน เริ่มใหม่"
            task.wait(3)
        end
    elseif not keepGoing() then
        questInvoke({ op = "abandon" })
    end
end

-- Press a game GuiButton on any executor: connections if available, then
-- firesignal, then a real (virtual) mouse click on its centre.
local function pressButton(btn)
    if getconnections then
        local n = 0
        for _, sig in ipairs({ "Activated", "MouseButton1Click" }) do
            local ok, list = pcall(getconnections, btn[sig])
            if ok and type(list) == "table" then
                for _, c in ipairs(list) do
                    if c.Function then pcall(c.Function); n += 1 end
                end
            end
            if n > 0 then return true end
        end
    end
    if firesignal then
        if pcall(firesignal, btn.Activated) then return true end
    end
    local ok = pcall(function()
        local VIM = game:GetService("VirtualInputManager")
        local inset = game:GetService("GuiService"):GetGuiInset()
        local p = btn.AbsolutePosition + btn.AbsoluteSize / 2 + inset
        VIM:SendMouseButtonEvent(p.X, p.Y, 0, true, game, 0)
        task.wait(0.05)
        VIM:SendMouseButtonEvent(p.X, p.Y, 0, false, game, 0)
    end)
    return ok
end

-- ── 6c. MISSION ITEM DROPS ───────────────────────────────────────────────────
-- Rewards wait in PlayerGui.RaycityMissionExtra.DropItemDlg_<dropId> with a
-- countdown; unclaimed items are lost. Press its "Get All" button for the player.
task.spawn(function()
    while alive() do
        -- one bad tick must not kill the loop
        pcall(function()
            if Config.AutoGetItems then
                local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                local extra = pg and pg:FindFirstChild("RaycityMissionExtra")
                if extra then
                    for _, dlg in ipairs(extra:GetChildren()) do
                        local btn = dlg.Name:match("^DropItemDlg_") and dlg:FindFirstChild("BtGetAll")
                        if btn and btn:IsA("GuiButton") then
                            pressButton(btn)
                            Status.ItemsClaimed = (Status.ItemsClaimed or 0) + 1
                        end
                    end
                end
            end
        end)
        task.wait(1)
    end
end)

-- ── 6d. INVENTORY → STORAGE ──────────────────────────────────────────────────
-- A full bag makes "Get All" fail and the drop is lost. The storage box can be
-- used from anywhere (TownServices "storage" open → deposit, no fee); duplicates
-- go first, starting from the newest cell. Some items refuse to move
-- (stCanNotMoveItem) and are remembered so they are not retried.
local Store = { badIds = {} }
local function storeApi()
    if Store.T == nil then
        local ok, m = pcall(function()
            return require(ReplicatedStorage:WaitForChild("RaycityTown", 5):WaitForChild("TownServices", 5))
        end)
        Store.T = (ok and type(m) == "table" and m.request) and m or false
    end
    return Store.T or nil
end
local function profileNow()
    local ok, PC = pcall(require, ReplicatedStorage.RaycityProfile.ProfileClient)
    if not ok then return nil end
    local ok2, prof = pcall(PC.get)
    return ok2 and type(prof) == "table" and prof or nil
end

local function storeStep(force)
    local T, prof = storeApi(), profileNow()
    if not (T and prof and type(prof.inventory) == "table") then return end
    local used, cells, idCount = 0, {}, {}
    for cell, it in pairs(prof.inventory) do
        used += 1
        local c = tonumber(cell)
        if c and type(it) == "table" and it.id then
            cells[#cells + 1] = { cell = c, id = it.id }
            idCount[it.id] = (idCount[it.id] or 0) + 1
        end
    end
    local size = tonumber(prof.invSize) or 30
    if not force and size - used > 2 then
        Status.Store = string.format("กระเป๋า %d/%d", used, size)
        return
    end
    local open = T.request("storage", "open", { index = 1 })
    if not (type(open) == "table" and open.ok) then
        Status.Store = "เปิดโกดังไม่ได้"
        return
    end
    -- duplicates first, newest cell first
    table.sort(cells, function(a, b)
        local da, db = idCount[a.id] > 1, idCount[b.id] > 1
        if da ~= db then return da end
        return a.cell > b.cell
    end)
    local moved = 0
    for _, c in ipairs(cells) do
        if size - (used - moved) >= 8 then break end
        if not Store.badIds[c.id] then
            local r = T.request("storage", "deposit", { index = 1, from = c.cell })
            if type(r) == "table" and r.ok then
                moved += 1
                idCount[c.id] -= 1
            elseif type(r) == "table" and r.msgKey == "stCanNotMoveItem" then
                Store.badIds[c.id] = true
            else
                Status.Store = "โกดังเต็มหรือฝากไม่ได้: " .. tostring(type(r) == "table" and (r.msgKey or r.err) or "?")
                break
            end
            task.wait(0.3)
        end
    end
    Status.StoredTotal = (Status.StoredTotal or 0) + moved
    if moved > 0 then
        Status.Store = string.format("ฝากเข้าโกดังแล้ว %d ชิ้น (รวม %d)", moved, Status.StoredTotal)
    end
end

-- ── 6e. AUTO SELL ─────────────────────────────────────────────────────────────
-- ShopRequest "sell" works from anywhere (no shop visit). Only duplicates are
-- sold (SellKeep of each id stays), never gems/materials (type 2), items with
-- rolled options (opt), bound/expiring items or anything the game prices at 0.
local SellApi = {}
local function sellPriceOf(it)
    if SellApi.items == nil then
        local ok, m = pcall(require, ReplicatedStorage.RaycityShop.ShopItems)
        SellApi.items = ok and m or false
        local ok2, p = pcall(require, ReplicatedStorage.RaycityShop.ItemSellPrice)
        SellApi.price = ok2 and type(p) == "table" and p.ofDef and p or false
    end
    local d = SellApi.items and SellApi.items[it.id]
    if not d then return 0, nil end
    local sell = (d.serverPrice and d.serverPrice[2]) or d.sell or 0
    if SellApi.price then
        local ok, v = pcall(SellApi.price.ofDef, d, it.id)
        if ok and type(v) == "number" then sell = v end
    end
    -- same rules as the game's sell dialog
    if it.bound or it.expires ~= nil then return 0, d end
    if d.type and d.type >= 5 and d.type <= 8 then return 0, d end
    if d.bonding and d.bonding ~= 0 then return 0, d end
    return tonumber(sell) or 0, d
end

local function sellStep()
    local prof = profileNow()
    if not (prof and type(prof.inventory) == "table") then return end
    local SR = ReplicatedStorage.RaycityShop.Remotes:FindFirstChild("ShopRequest")
    if not SR then return end
    local keep = math.max(0, tonumber(Config.SellKeep) or 1)
    local byId = {}
    for cell, it in pairs(prof.inventory) do
        local c = tonumber(cell)
        if c and type(it) == "table" and it.id and it.uid then
            local list = byId[it.id] or {}
            byId[it.id] = list
            list[#list + 1] = { cell = c, it = it }
        end
    end
    local earned, sold = 0, 0
    for _, list in pairs(byId) do
        local total = 0
        for _, e in ipairs(list) do total += (tonumber(e.it.count) or 1) end
        local extra = total - keep
        if extra > 0 then
            local price, def = sellPriceOf(list[1].it)
            if price > 0 and def and def.type ~= 2 then
                -- sell from the newest cells, plain (no rolled options) items only
                table.sort(list, function(a, b) return a.cell > b.cell end)
                for _, e in ipairs(list) do
                    if extra <= 0 then break end
                    if e.it.opt == nil then
                        local n = math.min(extra, tonumber(e.it.count) or 1)
                        local ok, r = pcall(SR.InvokeServer, SR, "sell", { cell = e.cell, count = n, uid = e.it.uid })
                        if ok and type(r) == "table" and r.ok then
                            extra -= n
                            sold += n
                            earned += tonumber(r.paid or r.total) or 0
                        end
                        task.wait(0.4)
                    end
                end
            end
        end
    end
    if sold > 0 then
        Status.SoldTotal = (Status.SoldTotal or 0) + sold
        Status.SoldMoney = (Status.SoldMoney or 0) + earned
        Status.Store = string.format("ขายของซ้ำ %d ชิ้น +%d เงิน (รวม +%d)", sold, earned, Status.SoldMoney)
    end
end

-- Sell every item the game will buy, in one go (manual button).
local function sellAll()
    local prof = profileNow()
    if not (prof and type(prof.inventory) == "table") then return 0, 0 end
    local SR = ReplicatedStorage.RaycityShop.Remotes:FindFirstChild("ShopRequest")
    if not SR then return 0, 0 end
    local list = {}
    for cell, it in pairs(prof.inventory) do
        local c = tonumber(cell)
        if c and type(it) == "table" and it.uid then list[#list + 1] = { cell = c, it = it } end
    end
    table.sort(list, function(a, b) return a.cell > b.cell end)
    local sold, earned = 0, 0
    for _, e in ipairs(list) do
        if sellPriceOf(e.it) > 0 then
            local n = tonumber(e.it.count) or 1
            local ok, r = pcall(SR.InvokeServer, SR, "sell", { cell = e.cell, count = n, uid = e.it.uid })
            if ok and type(r) == "table" and r.ok then
                sold += n
                earned += tonumber(r.paid or r.total) or 0
            end
            task.wait(0.35)
        end
    end
    Status.SoldTotal = (Status.SoldTotal or 0) + sold
    Status.SoldMoney = (Status.SoldMoney or 0) + earned
    if sold > 0 then
        Status.Store = string.format("ขายแล้ว %d ชิ้น +%d เงิน (รวม +%d)", sold, earned, Status.SoldMoney)
    end
    return sold, earned
end

task.spawn(function()
    while alive() do
        if Config.AutoSellAll then
            pcall(sellAll)
        elseif Config.AutoSell then
            pcall(sellStep)
        end
        task.wait(10)
    end
end)

task.spawn(function()
    while alive() do
        if Config.AutoStore then pcall(storeStep) end
        task.wait(5)
    end
end)

-- ── 6f. MONEY TRANSFER (in-game mail) ────────────────────────────────────────
-- Raynet mail carries Rain to any player by their in-game name, across
-- servers, with no accept step: SocialClient.request("mail.send", {to, subject,
-- content, money, auto}) → {ok, receipt = {money, fee, ...}}. The game charges
-- a flat 200 Rain fee per letter on top. The receiver collects attachments
-- with "mail.take" {id}; AutoTakeMail does that for every mail in the box.
local Mail = { log = {}, taken = {} }
local function socialApi()
    if Mail.SC == nil then
        local ok, m = pcall(function() return require(ReplicatedStorage.RaycitySocial.SocialClient) end)
        Mail.SC = (ok and type(m) == "table" and m.request) and m or false
    end
    return Mail.SC or nil
end

local function mailLog(msg)
    Status.Trade = msg
    table.insert(Mail.log, 1, os.date("%H:%M:%S ") .. msg)
    if #Mail.log > 6 then table.remove(Mail.log) end
end

-- Returns ok, message.
local function sendMoney(targetName, amount)
    local SC = socialApi()
    if not SC then return false, "หาระบบจดหมายไม่เจอ" end
    targetName = tostring(targetName or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if targetName == "" then return false, "ใส่ชื่อผู้รับก่อน" end
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false, "จำนวนเงินไม่ถูกต้อง" end
    local have = tonumber(LocalPlayer:GetAttribute("RaycityRain")) or 0
    if amount > have then return false, string.format("เงินไม่พอ (มี %d)", have) end

    local ok, r = pcall(SC.request, "mail.send", {
        to = targetName,
        subject = "KORAKIT X",
        content = string.format("ส่ง Rain %d", amount),
        money = amount,
        auto = { subject = true, content = true },
    })
    if ok and type(r) == "table" and r.ok then
        local rc = type(r.receipt) == "table" and r.receipt or {}
        Status.SentTotal = (Status.SentTotal or 0) + amount
        Status.SentFee = (Status.SentFee or 0) + (tonumber(rc.fee) or 0)
        local msg = string.format("ส่ง %d ให้ %s แล้ว (ค่าส่ง %s)", amount, tostring(rc.to or targetName), tostring(rc.fee or "?"))
        mailLog(msg)
        return true, msg
    end
    local why = "?"
    if ok and type(r) == "table" then
        local okT, txt = pcall(SC.text, r)
        why = (okT and txt and txt ~= "") and txt or tostring(r.key or r.err or r.msg or "?")
    elseif not ok then
        why = tostring(r)
    end
    local msg = "ส่งไม่สำเร็จ: " .. why
    mailLog(msg)
    return false, msg
end

-- receiver side: collect money/items from every mail in the box
local function takeMailStep()
    local SC = socialApi()
    local box = SC and SC.box
    if not (box and type(box.mails) == "table") then return end
    for _, m in ipairs(box.mails) do
        if type(m) == "table" and m.id and not Mail.taken[m.id] then
            Mail.taken[m.id] = true
            local ok, r = pcall(SC.request, "mail.take", { id = m.id })
            if ok and type(r) == "table" and r.ok then
                Status.MailTaken = (Status.MailTaken or 0) + 1
                mailLog("รับจดหมายจาก " .. tostring(m.from or "?") .. (m.money and (" +" .. tostring(m.money)) or ""))
            end
            task.wait(0.5)
        end
    end
end

task.spawn(function()
    local lastSend = 0
    while alive() do
        if Config.AutoSend and os.clock() - lastSend > 60 then
            local have = tonumber(LocalPlayer:GetAttribute("RaycityRain")) or 0
            local amt = math.floor(tonumber(Config.SendAmount) or 0)
            -- the mail fee is a flat 200 Rain per letter
            if amt > 0 and Config.SendTarget ~= "" and have - amt - 200 >= (tonumber(Config.SendKeep) or 0) then
                lastSend = os.clock()
                pcall(sendMoney, Config.SendTarget, amt)
            end
        end
        if Config.AutoTakeMail then pcall(takeMailStep) end
        task.wait(3)
    end
end)

-- ── 7. MAIN LOOP ──────────────────────────────────────────────────────────────
task.spawn(function()
    while alive() do
        if Macro.recording or Macro.playing then
            task.wait(0.3)
        elseif Config.AutoMission then
            Status.Coin = Config.AutoCoin and "พักไว้ระหว่างทำภารกิจ" or "ปิดอยู่"
            local ok, err = pcall(runMission, function() return Config.AutoMission end)
            if not ok then
                Status.Mission = "ผิดพลาด: " .. tostring(err):sub(1, 80)
                adStop()
                clearIn()
                task.wait(2)
            end
        elseif Config.AutoCoin then
            Status.Mission = "ปิดอยู่"
            local ok, err = pcall(coinStep, function() return Config.AutoCoin and not Config.AutoMission end)
            if not ok then
                Status.Coin = "ผิดพลาด: " .. tostring(err):sub(1, 80)
                adStop()
                clearIn()
                task.wait(2)
            end
        else
            Status.Mission, Status.Coin = "ปิดอยู่", "ปิดอยู่"
            task.wait(0.5)
        end
        task.wait(0.1)
    end
end)

-- ── 8. KORAKIT X GLASS UI (engine copied from TwoK_Prism_UI.luau) ───────────────
local UI = (function()

-- ==============================================================================
-- KORAKIT X // Shattered Prism Glass UI System for Roblox (Luau)
-- ==============================================================================

local genv = (getgenv and getgenv()) or _G
if genv.__TwoKPrism then
    pcall(function()
        genv.__TwoKPrism:Destroy()
    end)
    genv.__TwoKPrism = nil
end

local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local StatsService = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local guiInset = game:GetService("GuiService"):GetGuiInset()

local localPlayer = Players.LocalPlayer
local PlayerGui = localPlayer and localPlayer:FindFirstChildOfClass("PlayerGui")

pcall(function()
    for _, child in ipairs(CoreGui:GetChildren()) do
        if child.Name == "TwoKPrism" and child:IsA("ScreenGui") then
            child:Destroy()
        end
    end
end)

if PlayerGui then
    pcall(function()
        for _, child in ipairs(PlayerGui:GetChildren()) do
            if child.Name == "TwoKPrism" and child:IsA("ScreenGui") then
                child:Destroy()
            end
        end
    end)
end

pcall(function()
    local oldBlur = Lighting:FindFirstChild("TwoKPrismFrost")
    if oldBlur then
        oldBlur:Destroy()
    end
end)

-- ------------------------------------------------------------------------------
-- Maid Utility
-- ------------------------------------------------------------------------------
local Maid = {}
Maid.__index = Maid

function Maid.new()
    return setmetatable({ _tasks = {} }, Maid)
end

function Maid:GiveTask(taskItem)
    table.insert(self._tasks, taskItem)
    return taskItem
end

function Maid:DoCleaning()
    for i = #self._tasks, 1, -1 do
        local taskItem = self._tasks[i]
        self._tasks[i] = nil
        if typeof(taskItem) == "RBXScriptConnection" then
            taskItem:Disconnect()
        elseif typeof(taskItem) == "Instance" then
            taskItem:Destroy()
        elseif typeof(taskItem) == "function" then
            pcall(taskItem)
        elseif typeof(taskItem) == "thread" then
            pcall(task.cancel, taskItem)
        elseif typeof(taskItem) == "table" and type(taskItem.Destroy) == "function" then
            pcall(function()
                taskItem:Destroy()
            end)
        end
    end
end

function Maid:Destroy()
    self:DoCleaning()
end

local mainMaid = Maid.new()

-- ------------------------------------------------------------------------------
-- Parent Selection & ScreenGui Initialization
-- ------------------------------------------------------------------------------
local targetParent = nil
local canCoreGui = pcall(function()
    local testProbe = Instance.new("Folder")
    testProbe.Parent = CoreGui
    testProbe:Destroy()
    targetParent = CoreGui
end)

if not canCoreGui or not targetParent then
    targetParent = PlayerGui
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TwoKPrism"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 9999
screenGui.Parent = targetParent
mainMaid:GiveTask(screenGui)

local camera = workspace.CurrentCamera

local blurEffect = Instance.new("BlurEffect")
blurEffect.Name = "TwoKPrismFrost"
blurEffect.Size = 0
blurEffect.Parent = Lighting
mainMaid:GiveTask(blurEffect)

-- ------------------------------------------------------------------------------
-- Themes and Palette Configuration
-- ------------------------------------------------------------------------------
local SAVE_FOLDER = "KORAKIT XPrism"
local SAVE_PATH = SAVE_FOLDER .. "/settings.json"

local saved = {}
pcall(function()
    if isfile and isfile(SAVE_PATH) then
        saved = HttpService:JSONDecode(readfile(SAVE_PATH))
    end
end)

local CONFIG = {
    Title = "KORAKIT X",
    Sub = "RAYCITY RB",
    Theme = "BlackRed",
    ToggleKey = Enum.KeyCode.RightControl,
}

local Themes = {
    Ice = {
        C1 = Color3.fromRGB(120, 230, 255),
        C2 = Color3.fromRGB(165, 135, 255),
        C3 = Color3.fromRGB(255, 135, 205),
    },
    Aurora = {
        C1 = Color3.fromRGB(90, 255, 190),
        C2 = Color3.fromRGB(90, 190, 255),
        C3 = Color3.fromRGB(170, 120, 255),
    },
    Ember = {
        C1 = Color3.fromRGB(255, 190, 90),
        C2 = Color3.fromRGB(255, 110, 110),
        C3 = Color3.fromRGB(255, 90, 190),
    },
    Mono = {
        C1 = Color3.fromRGB(255, 255, 255),
        C2 = Color3.fromRGB(190, 205, 225),
        C3 = Color3.fromRGB(255, 255, 255),
    },
    BlackRed = {
        C1 = Color3.fromRGB(255, 55, 75),
        C2 = Color3.fromRGB(190, 20, 45),
        C3 = Color3.fromRGB(255, 105, 120),
    },
}

local function buildColorSequence(theme)
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, theme.C1),
        ColorSequenceKeypoint.new(0.5, theme.C2),
        ColorSequenceKeypoint.new(1, theme.C3),
    })
end

local UI = {
    Visible = false,
    Frost = tonumber(saved.Frost) or 6,
    TintAlpha = 0, -- FIX: opaque black background; ignore old saved glass transparency
    Parallax = saved.Parallax ~= false,
    ToggleKey = (type(saved.ToggleKey) == "string" and Enum.KeyCode:FromName(saved.ToggleKey)) or CONFIG.ToggleKey,
    -- Force the requested startup theme; do not let an older saved theme override it.
    CurrentThemeName = CONFIG.Theme,
}

local userScaleMultiplier = tonumber(saved.UserScale) or 1.0
local currentTheme = Themes[UI.CurrentThemeName]

local saveQueued = false
local containerPos = Vector2.new(tonumber(saved.PosX) or 0, tonumber(saved.PosY) or 0)
local orbPos = Vector2.new(tonumber(saved.OrbX) or 74, tonumber(saved.OrbY) or 190)

local function saveSettings()
    if saveQueued or not writefile then return end
    saveQueued = true
    task.delay(0.5, function()
        saveQueued = false
        pcall(function()
            if makefolder and isfolder and not isfolder(SAVE_FOLDER) then
                makefolder(SAVE_FOLDER)
            end
            writefile(SAVE_PATH, HttpService:JSONEncode({
                Theme = UI.CurrentThemeName,
                Frost = UI.Frost,
                TintAlpha = UI.TintAlpha,
                Parallax = UI.Parallax,
                ToggleKey = UI.ToggleKey.Name,
                UserScale = userScaleMultiplier,
                PosX = containerPos.X,
                PosY = containerPos.Y,
                OrbX = orbPos.X,
                OrbY = orbPos.Y,
            }))
        end)
    end)
end
local currentColorSequence = buildColorSequence(currentTheme)
local accentCallbacks = {}

local function RegisterAccent(callback)
    table.insert(accentCallbacks, callback)
    pcall(callback, currentTheme, currentColorSequence)
    return function()
        local at = table.find(accentCallbacks, callback)
        if at then table.remove(accentCallbacks, at) end
    end
end

function UI:SetAccent(themeName)
    local selected = Themes[themeName]
    if not selected then return end
    UI.CurrentThemeName = themeName
    currentTheme = selected
    currentColorSequence = buildColorSequence(selected)
    for _, cb in ipairs(accentCallbacks) do
        pcall(cb, currentTheme, currentColorSequence)
    end
    saveSettings()
end

local function safeSpawn(fn, ...)
    if type(fn) ~= "function" then return end
    local params = { ... }
    task.spawn(function()
        local success, result = pcall(fn, unpack(params))
        if not success then
            warn("[KORAKIT X Error]: " .. tostring(result))
        end
    end)
end

-- ------------------------------------------------------------------------------
-- Glass Slab Generator
-- ------------------------------------------------------------------------------
local allSlabs = {}
local allSurfaces = {}

local function makeGlass(parent, opts)
    opts = opts or {}
    local radius = opts.Radius or 10

    local root = Instance.new("Frame")
    root.Name = "SlabRoot"
    root.Size = opts.Size or UDim2.fromOffset(100, 100)
    root.Position = opts.Position or UDim2.fromOffset(0, 0)
    root.BackgroundTransparency = 1
    root.ClipsDescendants = false
    root.Parent = parent

    local slabScale = Instance.new("UIScale")
    slabScale.Scale = 1
    slabScale.Parent = root

    local surface = Instance.new("Frame")
    surface.Name = "Surface"
    surface.Size = UDim2.new(1, 0, 1, 0)
    surface.Position = UDim2.new(0, 0, 0, 0)
    surface.BackgroundColor3 = Color3.fromRGB(13, 17, 27)
    surface.BackgroundTransparency = 0
    surface.BorderSizePixel = 0
    surface.Active = true -- sinks clicks so they never reach the game behind the glass
    surface.Parent = root

    local surfaceCorner = Instance.new("UICorner")
    surfaceCorner.CornerRadius = UDim.new(0, radius)
    surfaceCorner.Parent = surface

    local noise = Instance.new("ImageLabel")
    noise.Name = "Noise"
    noise.Size = UDim2.new(1, 0, 1, 0)
    noise.Position = UDim2.new(0, 0, 0, 0)
    noise.BackgroundTransparency = 1
    noise.Image = "rbxassetid://9968344227"
    noise.ScaleType = Enum.ScaleType.Tile
    noise.TileSize = UDim2.fromOffset(128, 128)
    noise.ImageTransparency = 0.93
    noise.Parent = surface

    local noiseCorner = Instance.new("UICorner")
    noiseCorner.CornerRadius = UDim.new(0, radius)
    noiseCorner.Parent = noise

    local sheen = Instance.new("Frame")
    sheen.Name = "Sheen"
    sheen.Size = UDim2.new(1, 0, 1, 0)
    sheen.Position = UDim2.new(0, 0, 0, 0)
    sheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    sheen.BackgroundTransparency = 0
    sheen.BorderSizePixel = 0
    sheen.Parent = surface

    local sheenCorner = Instance.new("UICorner")
    sheenCorner.CornerRadius = UDim.new(0, radius)
    sheenCorner.Parent = sheen

    local sheenGrad = Instance.new("UIGradient")
    sheenGrad.Rotation = 75
    sheenGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.86),
        NumberSequenceKeypoint.new(0.45, 0.97),
        NumberSequenceKeypoint.new(1, 1),
    })
    sheenGrad.Parent = sheen

    local specular = Instance.new("Frame")
    specular.Name = "Specular"
    specular.Size = UDim2.new(1, 0, 1, 0)
    specular.Position = UDim2.new(0, 0, 0, 0)
    specular.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    specular.BackgroundTransparency = 0
    specular.BorderSizePixel = 0
    specular.Parent = surface

    local specularCorner = Instance.new("UICorner")
    specularCorner.CornerRadius = UDim.new(0, radius)
    specularCorner.Parent = specular

    local specularGrad = Instance.new("UIGradient")
    specularGrad.Rotation = 115
    specularGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.42, 1),
        NumberSequenceKeypoint.new(0.50, 0.70),
        NumberSequenceKeypoint.new(0.58, 1),
        NumberSequenceKeypoint.new(1, 1),
    })
    specularGrad.Parent = specular

    local rim = Instance.new("Frame")
    rim.Name = "Rim"
    rim.Size = UDim2.new(1, 0, 1, 0)
    rim.Position = UDim2.new(0, 0, 0, 0)
    rim.BackgroundTransparency = 1
    rim.Parent = root

    local rimCorner = Instance.new("UICorner")
    rimCorner.CornerRadius = UDim.new(0, radius)
    rimCorner.Parent = rim

    local rimStroke = Instance.new("UIStroke")
    rimStroke.Thickness = 1.2
    rimStroke.Color = Color3.fromRGB(255, 255, 255)
    rimStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    rimStroke.Parent = rim

    local rimGrad = Instance.new("UIGradient")
    rimGrad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.05),
        NumberSequenceKeypoint.new(0.35, 0.75),
        NumberSequenceKeypoint.new(0.65, 0.90),
        NumberSequenceKeypoint.new(1, 0.45),
    })
    rimGrad.Parent = rimStroke

    local fringeGrads = {}
    local fringeStrokes = {}
    local fringeOffsets = { Vector2.new(1, 1), Vector2.new(-1, -1) }

    for idx, offsetVec in ipairs(fringeOffsets) do
        local fringeFrame = Instance.new("Frame")
        fringeFrame.Name = "Fringe_" .. idx
        fringeFrame.Size = UDim2.new(1, 0, 1, 0)
        fringeFrame.Position = UDim2.fromOffset(offsetVec.X, offsetVec.Y)
        fringeFrame.BackgroundTransparency = 1
        fringeFrame.Parent = root

        local fringeCorner = Instance.new("UICorner")
        fringeCorner.CornerRadius = UDim.new(0, radius)
        fringeCorner.Parent = fringeFrame

        local fringeStroke = Instance.new("UIStroke")
        fringeStroke.Thickness = 1
        fringeStroke.Transparency = 0.72
        fringeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        fringeStroke.Color = (idx == 1 and currentTheme.C1) or currentTheme.C3
        fringeStroke.Parent = fringeFrame

        local fGrad = Instance.new("UIGradient")
        fGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.05),
            NumberSequenceKeypoint.new(0.35, 0.75),
            NumberSequenceKeypoint.new(0.65, 0.90),
            NumberSequenceKeypoint.new(1, 0.45),
        })
        fGrad.Parent = fringeStroke

        table.insert(fringeGrads, fGrad)
        table.insert(fringeStrokes, fringeStroke)
    end

    local unregisterFringe = RegisterAccent(function(theme)
        if fringeStrokes[1] then fringeStrokes[1].Color = theme.C1 end
        if fringeStrokes[2] then fringeStrokes[2].Color = theme.C3 end
    end)

    local inner = Instance.new("Frame")
    inner.Name = "Inner"
    inner.Position = UDim2.fromOffset(1, 1)
    inner.Size = UDim2.new(1, -2, 1, -2)
    inner.BackgroundTransparency = 1
    inner.Parent = root

    local innerCorner = Instance.new("UICorner")
    innerCorner.CornerRadius = UDim.new(0, math.max(0, radius - 1))
    innerCorner.Parent = inner

    local innerStroke = Instance.new("UIStroke")
    innerStroke.Thickness = 1
    innerStroke.Color = Color3.fromRGB(255, 255, 255)
    innerStroke.Transparency = 0.93
    innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    innerStroke.Parent = inner

    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, 0, 1, 0)
    content.Position = UDim2.new(0, 0, 0, 0)
    content.BackgroundTransparency = 1
    content.Visible = false
    content.Parent = root

    local slab = {
        Root = root,
        Scale = slabScale,
        Surface = surface,
        Content = content,
        Rim = rimGrad,
        RimStroke = rimStroke,
        Fringe = fringeGrads,
        FringeStrokes = fringeStrokes,
        Specular = specularGrad,
        Layers = { noise, sheen, specular },
        InnerStroke = innerStroke,
        Unaccent = unregisterFringe,
        Locked = true,
        Sweeping = false,
        Blend = 0,
        Depth = opts.Depth or 0,
        Lag = opts.Lag or 0,
        Base = opts.Position or UDim2.fromOffset(0, 0),
        Follow = Vector2.new(0, 0),
        LastOffset = Vector2.new(9999, 9999),
    }

    if opts.Track ~= false then
        table.insert(allSlabs, slab)
    end
    table.insert(allSurfaces, surface)
    return slab
end

-- ------------------------------------------------------------------------------
-- UI Layout Construction
-- ------------------------------------------------------------------------------
local container = Instance.new("Frame")
container.Name = "Container"
container.Size = UDim2.fromOffset(680, 440)
container.AnchorPoint = Vector2.new(0.5, 0.5)
container.Position = UDim2.new(0.5, 0, 0.5, 0)
container.BackgroundTransparency = 1
container.ClipsDescendants = false
container.Parent = screenGui

local containerScale = Instance.new("UIScale")
containerScale.Scale = 1
containerScale.Parent = container

local clampContainer = nil -- Forward declaration

local function updateViewportScaling()
    local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
    if vp.X <= 0 or vp.Y <= 0 then return end

    local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
    -- On touch / mobile screens: avoid covering full screen!
    -- Target max coverage: 65% width and 60% height on touch mobile (85% on desktop)
    local targetRatioW = isTouch and 0.65 or 0.85
    local targetRatioH = isTouch and 0.60 or 0.84

    local maxFitW = (vp.X * targetRatioW) / 680
    local maxFitH = (vp.Y * targetRatioH) / 440
    local baseFit = math.min(maxFitW, maxFitH)

    local minScale = isTouch and 0.35 or 0.50
    local maxScale = isTouch and 0.70 or 1.15
    local baseScale = math.clamp(baseFit, minScale, maxScale)

    local finalScale = math.clamp(baseScale * userScaleMultiplier, 0.35, 1.45)
    containerScale.Scale = finalScale

    if clampContainer then
        containerPos = clampContainer(containerPos)
        container.Position = UDim2.new(0.5, containerPos.X, 0.5, containerPos.Y)
    end
end

function UI:SetScale(multiplier)
    userScaleMultiplier = math.clamp(multiplier, 0.40, 1.60)
    updateViewportScaling()
    saveSettings()
end

function UI:GetScale()
    return containerScale.Scale, userScaleMultiplier
end

mainMaid:GiveTask(camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateViewportScaling))
updateViewportScaling()

local splinterLayer = Instance.new("Folder")
splinterLayer.Name = "SplinterLayer"
splinterLayer.Parent = screenGui

local toastContainer = Instance.new("Frame")
toastContainer.Name = "ToastStack"
toastContainer.Size = UDim2.fromOffset(280, 440)
toastContainer.AnchorPoint = Vector2.new(1, 1)
toastContainer.Position = UDim2.new(1, -20, 1, -20)
toastContainer.BackgroundTransparency = 1
toastContainer.ClipsDescendants = false
toastContainer.Parent = screenGui

local topSlab = makeGlass(container, {
    Size = UDim2.fromOffset(680, 62),
    Position = UDim2.fromOffset(0, 0),
    Radius = 10,
    Depth = 2,
    Lag = 0.32,
})

local dockSlab = makeGlass(container, {
    Size = UDim2.fromOffset(112, 370),
    Position = UDim2.fromOffset(0, 70),
    Radius = 10,
    Depth = 4,
    Lag = 0.22,
})

local mainSlab = makeGlass(container, {
    Size = UDim2.fromOffset(560, 330),
    Position = UDim2.fromOffset(120, 70),
    Radius = 10,
    Depth = 3,
    Lag = 0.27,
})

local statusSlab = makeGlass(container, {
    Size = UDim2.fromOffset(560, 32),
    Position = UDim2.fromOffset(120, 408),
    Radius = 8,
    Depth = 3,
    Lag = 0.17,
})

-- ------------------------------------------------------------------------------
-- Geometry Helpers
-- ------------------------------------------------------------------------------
local function makePrismMark(parent, size, pos)
    local wrapper = Instance.new("Frame")
    wrapper.Name = "PrismMark"
    wrapper.Size = size or UDim2.fromOffset(26, 26)
    wrapper.Position = pos or UDim2.fromOffset(0, 0)
    wrapper.BackgroundTransparency = 1
    wrapper.Parent = parent

    local diamond1 = Instance.new("Frame")
    diamond1.Size = UDim2.fromOffset(15, 15)
    diamond1.AnchorPoint = Vector2.new(0.5, 0.5)
    diamond1.Position = UDim2.new(0.40, 0, 0.50, 0)
    diamond1.Rotation = 45
    diamond1.BackgroundTransparency = 1
    diamond1.Parent = wrapper

    local d1Corner = Instance.new("UICorner")
    d1Corner.CornerRadius = UDim.new(0, 2)
    d1Corner.Parent = diamond1

    local d1Stroke = Instance.new("UIStroke")
    d1Stroke.Thickness = 1.2
    d1Stroke.Color = currentTheme.C1
    d1Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    d1Stroke.Parent = diamond1

    local diamond2 = Instance.new("Frame")
    diamond2.Size = UDim2.fromOffset(12, 12)
    diamond2.AnchorPoint = Vector2.new(0.5, 0.5)
    diamond2.Position = UDim2.new(0.60, 0, 0.50, 0)
    diamond2.Rotation = 45
    diamond2.BackgroundTransparency = 1
    diamond2.Parent = wrapper

    local d2Corner = Instance.new("UICorner")
    d2Corner.CornerRadius = UDim.new(0, 2)
    d2Corner.Parent = diamond2

    local d2Stroke = Instance.new("UIStroke")
    d2Stroke.Thickness = 1.2
    d2Stroke.Color = currentTheme.C2
    d2Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    d2Stroke.Parent = diamond2

    RegisterAccent(function(theme)
        d1Stroke.Color = theme.C1
        d2Stroke.Color = theme.C2
    end)

    return wrapper
end

-- ------------------------------------------------------------------------------
-- TOP Slab Elements & Drag Mechanism
-- ------------------------------------------------------------------------------
makePrismMark(topSlab.Content, UDim2.fromOffset(26, 26), UDim2.fromOffset(16, 18))

local hasSub = CONFIG.Sub and CONFIG.Sub ~= ""

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.Size = UDim2.fromOffset(240, 22)
titleLabel.AnchorPoint = hasSub and Vector2.new(0, 0) or Vector2.new(0, 0.5)
titleLabel.Position = hasSub and UDim2.fromOffset(50, 11) or UDim2.new(0, 50, 0.5, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.Michroma
titleLabel.Text = CONFIG.Title
titleLabel.TextSize = 18
titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = topSlab.Content

local titleGrad = Instance.new("UIGradient")
titleGrad.Color = currentColorSequence
titleGrad.Parent = titleLabel
RegisterAccent(function(_, seq)
    titleGrad.Color = seq
end)

local subLabel = nil
if hasSub then
    subLabel = Instance.new("TextLabel")
    subLabel.Name = "Subtitle"
    subLabel.Size = UDim2.fromOffset(240, 16)
    subLabel.Position = UDim2.fromOffset(50, 34)
    subLabel.BackgroundTransparency = 1
    subLabel.Font = Enum.Font.GothamMedium
    subLabel.Text = CONFIG.Sub
    subLabel.TextSize = 11
    subLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
    subLabel.TextXAlignment = Enum.TextXAlignment.Left
    subLabel.Parent = topSlab.Content
end

local rightControls = Instance.new("Frame")
rightControls.Name = "RightControls"
rightControls.Size = UDim2.fromOffset(260, 36)
rightControls.AnchorPoint = Vector2.new(1, 0.5)
rightControls.Position = UDim2.new(1, -12, 0.5, 0)
rightControls.BackgroundTransparency = 1
rightControls.Parent = topSlab.Content

local rightLayout = Instance.new("UIListLayout")
rightLayout.FillDirection = Enum.FillDirection.Horizontal
rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
rightLayout.Padding = UDim.new(0, 8)
rightLayout.Parent = rightControls

local function makeChip(name, initialText, order)
    local chip = Instance.new("Frame")
    chip.Name = name
    chip.Size = UDim2.fromOffset(68, 24)
    chip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    chip.BackgroundTransparency = 0.95
    chip.LayoutOrder = order
    chip.Parent = rightControls

    local chipCorner = Instance.new("UICorner")
    chipCorner.CornerRadius = UDim.new(0, 6)
    chipCorner.Parent = chip

    local chipStroke = Instance.new("UIStroke")
    chipStroke.Thickness = 1
    chipStroke.Color = Color3.fromRGB(255, 255, 255)
    chipStroke.Transparency = 0.90
    chipStroke.Parent = chip

    local chipLabel = Instance.new("TextLabel")
    chipLabel.Name = "Label"
    chipLabel.Size = UDim2.new(1, 0, 1, 0)
    chipLabel.BackgroundTransparency = 1
    chipLabel.Font = Enum.Font.GothamMedium
    chipLabel.Text = initialText
    chipLabel.TextSize = 11
    chipLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
    chipLabel.Parent = chip

    return chipLabel
end

local fpsChip = makeChip("FPSChip", "FPS 060", 1)
local pingChip = makeChip("PingChip", "PING 00", 2)

local function makeTopButton(textChar, order, onClick)
    local btn = Instance.new("TextButton")
    btn.Name = "Button_" .. textChar
    btn.Size = UDim2.fromOffset(26, 26)
    btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    btn.BackgroundTransparency = 0.95
    btn.Font = Enum.Font.GothamMedium
    btn.Text = textChar
    btn.TextSize = 13
    btn.TextColor3 = Color3.fromRGB(186, 198, 220)
    btn.AutoButtonColor = false
    btn.LayoutOrder = order
    btn.Parent = rightControls

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 6)
    btnCorner.Parent = btn

    local btnStroke = Instance.new("UIStroke")
    btnStroke.Thickness = 1
    btnStroke.Color = Color3.fromRGB(255, 255, 255)
    btnStroke.Transparency = 0.90
    btnStroke.Parent = btn

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundTransparency = 0.88, TextColor3 = Color3.fromRGB(236, 243, 255) }):Play()
    end)

    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundTransparency = 0.95, TextColor3 = Color3.fromRGB(186, 198, 220) }):Play()
    end)

    btn.MouseButton1Click:Connect(function()
        safeSpawn(onClick)
    end)

    return btn
end

makeTopButton("−", 1, function()
    userScaleMultiplier = math.clamp(userScaleMultiplier - 0.10, 0.40, 1.50)
    updateViewportScaling()
    saveSettings()
    UI:SetStatus("ปรับขนาดหน้าต่าง: " .. math.round(userScaleMultiplier * 100) .. "%")
end)

makeTopButton("+", 2, function()
    userScaleMultiplier = math.clamp(userScaleMultiplier + 0.10, 0.40, 1.50)
    updateViewportScaling()
    saveSettings()
    UI:SetStatus("ปรับขนาดหน้าต่าง: " .. math.round(userScaleMultiplier * 100) .. "%")
end)

makeTopButton("_", 3, function()
    UI:Toggle(false)
end)

makeTopButton("X", 4, function()
    UI:Destroy()
end)

-- Container Drag Logic via TOP slab
clampContainer = function(wanted)
    local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local s = containerScale.Scale
    local halfW, halfH = 340 * s, 220 * s
    local maxX = math.max(10, (vp.X / 2) - halfW - 10)
    local maxY = math.max(10, (vp.Y / 2) - halfH - 10)
    return Vector2.new(
        math.clamp(wanted.X, -maxX, maxX),
        math.clamp(wanted.Y, -maxY, maxY)
    )
end

containerPos = clampContainer(containerPos)
container.Position = UDim2.new(0.5, containerPos.X, 0.5, containerPos.Y)
for _, slab in ipairs(allSlabs) do
    slab.Follow = containerPos
end

local isDraggingContainer = false
local dragOrigin = Vector2.new(0, 0)
local containerOrigin = Vector2.new(0, 0)

topSlab.Surface.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isDraggingContainer = true
        dragOrigin = Vector2.new(input.Position.X, input.Position.Y)
        containerOrigin = containerPos
    end
end)

mainMaid:GiveTask(UserInputService.InputChanged:Connect(function(input)
    if isDraggingContainer and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local currentMouse = Vector2.new(input.Position.X, input.Position.Y)
        containerPos = clampContainer(containerOrigin + (currentMouse - dragOrigin))
        container.Position = UDim2.new(0.5, containerPos.X, 0.5, containerPos.Y)
    end
end))

mainMaid:GiveTask(UserInputService.InputEnded:Connect(function(input)
    if isDraggingContainer and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        isDraggingContainer = false
        saveSettings()
    end
end))

-- ------------------------------------------------------------------------------
-- Interactive Corner Resize Grip Handle & Touch Pinch
-- ------------------------------------------------------------------------------
local resizeGrip = Instance.new("Frame")
resizeGrip.Name = "ResizeGrip"
resizeGrip.Size = UDim2.fromOffset(32, 32)
resizeGrip.AnchorPoint = Vector2.new(1, 1)
resizeGrip.Position = UDim2.new(1, 0, 1, 0)
resizeGrip.BackgroundTransparency = 1
resizeGrip.ZIndex = 80
resizeGrip.Parent = container

local gripLabel = Instance.new("TextLabel")
gripLabel.Name = "GripIcon"
gripLabel.Size = UDim2.new(1, 0, 1, 0)
gripLabel.BackgroundTransparency = 1
gripLabel.Text = "◢"
gripLabel.TextColor3 = Color3.fromRGB(180, 200, 230)
gripLabel.TextTransparency = 0.50
gripLabel.Font = Enum.Font.GothamBold
gripLabel.TextSize = 18
gripLabel.TextXAlignment = Enum.TextXAlignment.Right
gripLabel.TextYAlignment = Enum.TextYAlignment.Bottom
gripLabel.ZIndex = 81
gripLabel.Parent = resizeGrip

local isResizing = false
local resizeStartPos = Vector2.zero
local resizeStartMultiplier = 1.0

resizeGrip.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isResizing = true
        resizeStartPos = Vector2.new(input.Position.X, input.Position.Y)
        resizeStartMultiplier = userScaleMultiplier
        gripLabel.TextColor3 = currentTheme.C2
        gripLabel.TextTransparency = 0.10
    end
end)

mainMaid:GiveTask(UserInputService.InputChanged:Connect(function(input)
    if isResizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local curPos = Vector2.new(input.Position.X, input.Position.Y)
        local delta = curPos - resizeStartPos
        local scaleDelta = (delta.X + delta.Y) / 450
        userScaleMultiplier = math.clamp(resizeStartMultiplier + scaleDelta, 0.40, 1.50)
        updateViewportScaling()
    end
end))

mainMaid:GiveTask(UserInputService.InputEnded:Connect(function(input)
    if isResizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        isResizing = false
        gripLabel.TextColor3 = Color3.fromRGB(180, 200, 230)
        gripLabel.TextTransparency = 0.50
        saveSettings()
        UI:SetStatus("ปรับขนาดหน้าต่างเป็น: " .. math.round(userScaleMultiplier * 100) .. "%")
    end
end))

-- Mobile Two-Finger Pinch to Zoom
mainMaid:GiveTask(UserInputService.TouchPinch:Connect(function(touchPositions, scale, velocity, state)
    if not UI.Visible then return end
    if state == Enum.UserInputState.Change then
        local delta = (scale - 1) * 0.05
        userScaleMultiplier = math.clamp(userScaleMultiplier + delta, 0.40, 1.50)
        updateViewportScaling()
    elseif state == Enum.UserInputState.End then
        saveSettings()
        UI:SetStatus("ปรับขนาดหน้าต่างเป็น: " .. math.round(userScaleMultiplier * 100) .. "%")
    end
end))

-- ------------------------------------------------------------------------------
-- DOCK Slab & Lens Mechanism
-- ------------------------------------------------------------------------------
local dockLens = Instance.new("Frame")
dockLens.Name = "DockLens"
dockLens.Size = UDim2.new(1, -16, 0, 30)
dockLens.Position = UDim2.fromOffset(8, 14)
dockLens.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
dockLens.BackgroundTransparency = 0.94
dockLens.Parent = dockSlab.Content

local lensCorner = Instance.new("UICorner")
lensCorner.CornerRadius = UDim.new(0, 6)
lensCorner.Parent = dockLens

local lensStroke = Instance.new("UIStroke")
lensStroke.Thickness = 1.2
lensStroke.Color = currentTheme.C1
lensStroke.Transparency = 0.35
lensStroke.Parent = dockLens

RegisterAccent(function(theme)
    lensStroke.Color = theme.C1
end)

local sessionStart = os.clock()

local dockPlayer = Instance.new("TextLabel")
dockPlayer.Name = "DockPlayer"
dockPlayer.AnchorPoint = Vector2.new(0, 1)
dockPlayer.Position = UDim2.new(0, 10, 1, -28)
dockPlayer.Size = UDim2.new(1, -20, 0, 16)
dockPlayer.BackgroundTransparency = 1
dockPlayer.Font = Enum.Font.GothamMedium
dockPlayer.Text = localPlayer and localPlayer.DisplayName or ""
dockPlayer.TextSize = 12
dockPlayer.TextColor3 = Color3.fromRGB(236, 243, 255)
dockPlayer.TextXAlignment = Enum.TextXAlignment.Left
dockPlayer.TextTruncate = Enum.TextTruncate.AtEnd
dockPlayer.Parent = dockSlab.Content

local dockClock = Instance.new("TextLabel")
dockClock.Name = "DockClock"
dockClock.AnchorPoint = Vector2.new(0, 1)
dockClock.Position = UDim2.new(0, 10, 1, -10)
dockClock.Size = UDim2.new(1, -20, 0, 16)
dockClock.BackgroundTransparency = 1
dockClock.Font = Enum.Font.Michroma
dockClock.Text = "00:00:00"
dockClock.TextSize = 11
dockClock.TextColor3 = currentTheme.C1
dockClock.TextXAlignment = Enum.TextXAlignment.Left
dockClock.Parent = dockSlab.Content
RegisterAccent(function(theme)
    dockClock.TextColor3 = theme.C1
end)

local tabButtonsList = {}
local registeredTabs = {}
local activeTab = nil

-- ------------------------------------------------------------------------------
-- STATUS Slab Elements
-- ------------------------------------------------------------------------------
local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusText"
statusLabel.Size = UDim2.new(0.65, 0, 1, 0)
statusLabel.Position = UDim2.fromOffset(14, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.Text = "IDLE"
statusLabel.TextSize = 12
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = statusSlab.Content

function UI:SetStatus(message)
    statusLabel.Text = tostring(message)
end

local activeCounterFrame = Instance.new("Frame")
activeCounterFrame.Name = "ActiveCounter"
activeCounterFrame.Size = UDim2.new(0.32, 0, 1, 0)
activeCounterFrame.AnchorPoint = Vector2.new(1, 0)
activeCounterFrame.Position = UDim2.new(1, -14, 0, 0)
activeCounterFrame.BackgroundTransparency = 1
activeCounterFrame.Parent = statusSlab.Content

local activeCounterLayout = Instance.new("UIListLayout")
activeCounterLayout.FillDirection = Enum.FillDirection.Horizontal
activeCounterLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
activeCounterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
activeCounterLayout.SortOrder = Enum.SortOrder.LayoutOrder
activeCounterLayout.Padding = UDim.new(0, 8)
activeCounterLayout.Parent = activeCounterFrame

local pulseDot = Instance.new("Frame")
pulseDot.Name = "PulseDot"
pulseDot.Size = UDim2.fromOffset(7, 7)
pulseDot.BackgroundColor3 = currentTheme.C1
pulseDot.BackgroundTransparency = 0.2
pulseDot.LayoutOrder = 1
pulseDot.Parent = activeCounterFrame

local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(1, 0)
dotCorner.Parent = pulseDot

RegisterAccent(function(theme)
    pulseDot.BackgroundColor3 = theme.C1
end)

local activeCountLabel = Instance.new("TextLabel")
activeCountLabel.Name = "CountLabel"
activeCountLabel.Size = UDim2.fromOffset(80, 20)
activeCountLabel.BackgroundTransparency = 1
activeCountLabel.Font = Enum.Font.Michroma
activeCountLabel.Text = "0 ACTIVE"
activeCountLabel.TextSize = 10
activeCountLabel.TextColor3 = Color3.fromRGB(236, 243, 255)
activeCountLabel.TextXAlignment = Enum.TextXAlignment.Right
activeCountLabel.LayoutOrder = 2
activeCountLabel.Parent = activeCounterFrame

local rimState = "Idle"

local function applyRimState()
    local color = Color3.fromRGB(255, 255, 255)
    if rimState == "Running" then
        color = currentTheme.C1
    elseif rimState == "Error" then
        color = Color3.fromRGB(255, 80, 90)
    end
    for _, slab in ipairs(allSlabs) do
        slab.RimStroke.Color = color
        if rimState == "Idle" and not slab.Locked then
            slab.RimStroke.Transparency = 0
        end
    end
end
RegisterAccent(applyRimState)

-- "Idle", "Running" or "Error". Toggles drive Idle/Running; Error sticks until cleared.
function UI:SetState(stateName)
    rimState = stateName
    applyRimState()
end

local totalActiveToggles = 0
local function updateActiveCounter(delta)
    totalActiveToggles = math.max(0, totalActiveToggles + delta)
    activeCountLabel.Text = string.format("%d ACTIVE", totalActiveToggles)
    if rimState ~= "Error" then
        UI:SetState(totalActiveToggles > 0 and "Running" or "Idle")
    end
end

-- ------------------------------------------------------------------------------
-- Floating KORAKIT X Logo (tap to open the menu, drag to move)
-- ------------------------------------------------------------------------------
local crackBurst -- assigned below, the button fires it on press

local ORB_SIZE = 60

local orb = Instance.new("Frame")
orb.Name = "PrismOrb"
orb.Size = UDim2.fromOffset(ORB_SIZE, ORB_SIZE)
orb.AnchorPoint = Vector2.new(0.5, 0.5)
orb.BackgroundColor3 = Color3.fromRGB(8, 11, 19)
orb.BackgroundTransparency = 0.10
orb.Active = true
orb.ZIndex = 40
orb.Parent = screenGui
mainMaid:GiveTask(orb)

local function placeOrb(wanted)
    local vp = camera.ViewportSize
    orbPos = Vector2.new(math.clamp(wanted.X, 34, vp.X - 34), math.clamp(wanted.Y, 34, vp.Y - 34))
    orb.Position = UDim2.fromOffset(orbPos.X, orbPos.Y)
end
placeOrb(orbPos)

local orbCorner = Instance.new("UICorner")
orbCorner.CornerRadius = UDim.new(1, 0)
orbCorner.Parent = orb

local orbScale = Instance.new("UIScale")
orbScale.Parent = orb

-- Shockwave rings
local orbRings = {}
for index = 1, 2 do
    local ring = Instance.new("Frame")
    ring.Name = "Ring" .. index
    ring.AnchorPoint = Vector2.new(0.5, 0.5)
    ring.Position = UDim2.new(0.5, 0, 0.5, 0)
    ring.Size = UDim2.fromOffset(ORB_SIZE, ORB_SIZE)
    ring.BackgroundTransparency = 1
    ring.Parent = orb

    local ringCorner = Instance.new("UICorner")
    ringCorner.CornerRadius = UDim.new(1, 0)
    ringCorner.Parent = ring

    local ringStroke = Instance.new("UIStroke")
    ringStroke.Thickness = 1.5
    ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    ringStroke.Parent = ring

    orbRings[index] = { Frame = ring, Stroke = ringStroke, Phase = (index - 1) / 2 }
end
RegisterAccent(function(theme)
    orbRings[1].Stroke.Color = theme.C1
    orbRings[2].Stroke.Color = theme.C3
end)

local orbNoise = Instance.new("ImageLabel")
orbNoise.Name = "OrbNoise"
orbNoise.Size = UDim2.new(1, 0, 1, 0)
orbNoise.BackgroundTransparency = 1
orbNoise.Image = "rbxassetid://9968344227"
orbNoise.ScaleType = Enum.ScaleType.Tile
orbNoise.TileSize = UDim2.fromOffset(64, 64)
orbNoise.ImageTransparency = 0.90
orbNoise.Parent = orb

local orbNoiseCorner = Instance.new("UICorner")
orbNoiseCorner.CornerRadius = UDim.new(1, 0)
orbNoiseCorner.Parent = orbNoise

-- Diagonal shine that crosses the glass
local orbShine = Instance.new("Frame")
orbShine.Name = "Shine"
orbShine.Size = UDim2.new(1, 0, 1, 0)
orbShine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
orbShine.BorderSizePixel = 0
orbShine.Parent = orb

local orbShineCorner = Instance.new("UICorner")
orbShineCorner.CornerRadius = UDim.new(1, 0)
orbShineCorner.Parent = orbShine

local orbShineGrad = Instance.new("UIGradient")
orbShineGrad.Rotation = 35
orbShineGrad.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.42, 1),
    NumberSequenceKeypoint.new(0.50, 0.55),
    NumberSequenceKeypoint.new(0.58, 1),
    NumberSequenceKeypoint.new(1, 1),
})
orbShineGrad.Parent = orbShine

local orbStroke = Instance.new("UIStroke")
orbStroke.Thickness = 2
orbStroke.Color = Color3.fromRGB(255, 255, 255)
orbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
orbStroke.Parent = orb

local orbStrokeGrad = Instance.new("UIGradient")
orbStrokeGrad.Color = currentColorSequence
orbStrokeGrad.Parent = orbStroke
RegisterAccent(function(_, seq)
    orbStrokeGrad.Color = seq
end)

-- "KORAKIT X": two colour-split copies behind a metallic face
local function makeOrbText(name, transparency)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.Michroma
    label.Text = "KORAKIT X"
    label.TextSize = 20
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextTransparency = transparency
    label.Parent = orb
    return label
end

local orbSplitA = makeOrbText("SplitA", 0.30)
local orbSplitB = makeOrbText("SplitB", 0.30)
local orbFace = makeOrbText("Face", 0)

local orbFaceGrad = Instance.new("UIGradient")
orbFaceGrad.Parent = orbFace

RegisterAccent(function(theme)
    orbSplitA.TextColor3 = theme.C1
    orbSplitB.TextColor3 = theme.C3
    orbFaceGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.5, theme.C1),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
    })
end)

-- Spark circling the rim
local orbOrbit = Instance.new("Frame")
orbOrbit.Name = "Orbit"
orbOrbit.Size = UDim2.new(1, 0, 1, 0)
orbOrbit.BackgroundTransparency = 1
orbOrbit.Parent = orb

local orbSpark = Instance.new("Frame")
orbSpark.Name = "Spark"
orbSpark.AnchorPoint = Vector2.new(0.5, 0.5)
orbSpark.Position = UDim2.new(0.5, 0, 0, 0)
orbSpark.Size = UDim2.fromOffset(7, 7)
orbSpark.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
orbSpark.BorderSizePixel = 0
orbSpark.Parent = orbOrbit

local orbSparkCorner = Instance.new("UICorner")
orbSparkCorner.CornerRadius = UDim.new(1, 0)
orbSparkCorner.Parent = orbSpark

local orbSparkStroke = Instance.new("UIStroke")
orbSparkStroke.Thickness = 2
orbSparkStroke.Transparency = 0.45
orbSparkStroke.Parent = orbSpark
RegisterAccent(function(theme)
    orbSparkStroke.Color = theme.C1
end)

local function updateOrb(dt)
    local clock = os.clock()
    orbStrokeGrad.Rotation = (orbStrokeGrad.Rotation + dt * 120) % 360
    orbFaceGrad.Rotation = (orbFaceGrad.Rotation + dt * 90) % 360
    orbOrbit.Rotation = (orbOrbit.Rotation + dt * 150) % 360
    orbShineGrad.Offset = Vector2.new(((clock * 0.35) % 1) * 4 - 2, 0)

    for _, ring in ipairs(orbRings) do
        local phase = (clock / 1.9 + ring.Phase) % 1
        local size = ORB_SIZE + 34 * phase
        ring.Frame.Size = UDim2.fromOffset(size, size)
        ring.Stroke.Transparency = 0.25 + 0.75 * phase
    end

    local glitching = (clock % 3.2) < 0.14
    local split = glitching and (2 + math.random() * 2) or 1
    local lift = glitching and 1 or 0
    orbSplitA.Position = UDim2.fromOffset(-split, lift)
    orbSplitB.Position = UDim2.fromOffset(split, -lift)
end

local function tweenOrbScale(value)
    TweenService:Create(orbScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Scale = value,
    }):Play()
end

local isDraggingOrb = false
local isHoveringOrb = false
local orbDragStart = Vector2.new(0, 0)
local orbOrigin = Vector2.new(0, 0)
local orbTravelDist = 0

orb.MouseEnter:Connect(function()
    isHoveringOrb = true
    if not isDraggingOrb then tweenOrbScale(1.12) end
end)

orb.MouseLeave:Connect(function()
    isHoveringOrb = false
    if not isDraggingOrb then tweenOrbScale(1) end
end)

orb.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isDraggingOrb = true
        orbTravelDist = 0
        orbDragStart = Vector2.new(input.Position.X, input.Position.Y)
        orbOrigin = orbPos
        tweenOrbScale(0.9)
    end
end)

mainMaid:GiveTask(UserInputService.InputChanged:Connect(function(input)
    if isDraggingOrb and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local diff = Vector2.new(input.Position.X, input.Position.Y) - orbDragStart
        orbTravelDist = math.max(orbTravelDist, diff.Magnitude)
        if orbTravelDist > 6 then
            placeOrb(orbOrigin + diff)
        end
    end
end))

mainMaid:GiveTask(UserInputService.InputEnded:Connect(function(input)
    if isDraggingOrb and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        isDraggingOrb = false
        tweenOrbScale(isHoveringOrb and 1.12 or 1)
        if orbTravelDist > 6 then
            saveSettings()
        else
            -- a tap (not a drag) on the logo opens / closes the menu
            UI:Toggle()
        end
    end
end))

-- ------------------------------------------------------------------------------
-- Glass Crack Burst
-- ------------------------------------------------------------------------------
crackBurst = function(origin)
    for _ = 1, 4 do
        local pos = origin
        local angle = math.random() * math.pi * 2
        for step = 1, 6 do
            angle = angle + (math.random() - 0.5) * 1.1
            local length = math.random(18, 46)
            local nextPos = pos + Vector2.new(math.cos(angle), math.sin(angle)) * length
            local mid = (pos + nextPos) / 2

            local seg = Instance.new("Frame")
            seg.Name = "Crack"
            seg.AnchorPoint = Vector2.new(0.5, 0.5)
            seg.Size = UDim2.fromOffset(length, 2)
            seg.Position = UDim2.fromOffset(mid.X, mid.Y + guiInset.Y)
            seg.Rotation = math.deg(angle)
            seg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            seg.BackgroundTransparency = 1
            seg.BorderSizePixel = 0
            seg.ZIndex = 50
            seg.Parent = splinterLayer

            local grad = Instance.new("UIGradient")
            grad.Color = currentColorSequence
            grad.Parent = seg

            task.delay(step * 0.018, function()
                seg.BackgroundTransparency = 0.05
                local fade = TweenService:Create(seg, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    BackgroundTransparency = 1,
                })
                fade.Completed:Connect(function()
                    seg:Destroy()
                end)
                fade:Play()
            end)

            pos = nextPos
        end
    end
end

-- ------------------------------------------------------------------------------
-- Toast Notification System
-- ------------------------------------------------------------------------------
local activeToasts = {}

local function reflowToastStack()
    for index, toastRecord in ipairs(activeToasts) do
        local targetY = 440 - (#activeToasts - index + 1) * 72
        TweenService:Create(toastRecord.Slab.Root, TweenInfo.new(0.40, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Position = UDim2.fromOffset(0, targetY)
        }):Play()
    end
end

local function removeToast(toastRecord)
    local foundIndex = table.find(activeToasts, toastRecord)
    if not foundIndex then return end
    table.remove(activeToasts, foundIndex)

    local exitTween = TweenService:Create(toastRecord.Slab.Root, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
        Position = UDim2.fromOffset(320, toastRecord.Slab.Root.Position.Y.Offset)
    })
    exitTween:Play()
    exitTween.Completed:Connect(function()
        local slab = toastRecord.Slab
        slab.Unaccent()
        toastRecord.Unaccent()
        local at = table.find(allSurfaces, slab.Surface)
        if at then table.remove(allSurfaces, at) end
        slab.Root:Destroy()
    end)

    reflowToastStack()
end

function UI:Notify(options)
    options = options or {}
    local toastTitle = string.upper(options.Title or "SYSTEM")
    local toastDesc = options.Text or ""
    local duration = options.Duration or 3

    if #activeToasts >= 4 then
        removeToast(activeToasts[1])
    end

    local toastSlab = makeGlass(toastContainer, {
        Size = UDim2.fromOffset(280, 64),
        Position = UDim2.fromOffset(320, 368),
        Radius = 8,
        Depth = 0,
        Lag = 0,
        Track = false,
    })

    toastSlab.Content.Visible = true
    toastSlab.Specular.Offset = Vector2.new(-1, 0)

    local toastTitleLabel = Instance.new("TextLabel")
    toastTitleLabel.Size = UDim2.new(1, -24, 0, 18)
    toastTitleLabel.Position = UDim2.fromOffset(12, 10)
    toastTitleLabel.BackgroundTransparency = 1
    toastTitleLabel.Font = Enum.Font.Michroma
    toastTitleLabel.Text = toastTitle
    toastTitleLabel.TextSize = 12
    toastTitleLabel.TextColor3 = Color3.fromRGB(236, 243, 255)
    toastTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    toastTitleLabel.Parent = toastSlab.Content

    local toastBodyLabel = Instance.new("TextLabel")
    toastBodyLabel.Size = UDim2.new(1, -24, 0, 24)
    toastBodyLabel.Position = UDim2.fromOffset(12, 28)
    toastBodyLabel.BackgroundTransparency = 1
    toastBodyLabel.Font = Enum.Font.GothamMedium
    toastBodyLabel.Text = toastDesc
    toastBodyLabel.TextSize = 12
    toastBodyLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
    toastBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
    toastBodyLabel.TextWrapped = true
    toastBodyLabel.Parent = toastSlab.Content

    local progressBar = Instance.new("Frame")
    progressBar.Size = UDim2.new(1, 0, 0, 2)
    progressBar.Position = UDim2.new(0, 0, 1, -2)
    progressBar.BackgroundColor3 = currentTheme.C1
    progressBar.BorderSizePixel = 0
    progressBar.Parent = toastSlab.Content

    local unregisterBar = RegisterAccent(function(theme)
        progressBar.BackgroundColor3 = theme.C1
    end)

    TweenService:Create(progressBar, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
        Size = UDim2.new(0, 0, 0, 2)
    }):Play()

    TweenService:Create(toastSlab.Specular, TweenInfo.new(0.50, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Offset = Vector2.new(1, 0)
    }):Play()

    local record = { Slab = toastSlab, Unaccent = unregisterBar }
    table.insert(activeToasts, record)
    reflowToastStack()

    task.delay(duration, function()
        removeToast(record)
    end)
end

-- ------------------------------------------------------------------------------
-- Tab Switching & Row Entry Transition
-- ------------------------------------------------------------------------------
local isKeybindListeningGlobal = false

local function switchTab(tabRecord)
    if activeTab == tabRecord then return end
    local previousTab = activeTab
    activeTab = tabRecord

    local targetY = tabRecord.Button.Position.Y.Offset
    TweenService:Create(dockLens, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.fromOffset(8, targetY)
    }):Play()

    TweenService:Create(dockLens, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(1, -16, 0, 40)
    }):Play()

    task.delay(0.18, function()
        TweenService:Create(dockLens, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Size = UDim2.new(1, -16, 0, 30)
        }):Play()
    end)

    for _, registered in ipairs(registeredTabs) do
        local isCurrent = (registered == tabRecord)
        TweenService:Create(registered.Button, TweenInfo.new(0.2), {
            TextColor3 = isCurrent and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(214, 224, 240)
        }):Play()
    end

    if previousTab then
        previousTab.Page.Visible = false
    end

    tabRecord.Page.Visible = true

    local rowCount = math.min(#tabRecord.Rows, 8)
    for idx = 1, rowCount do
        local row = tabRecord.Rows[idx]
        row.Wrapper.Position = UDim2.new(0, 0, 0, 8)
        row.Wrapper.BackgroundTransparency = 1
        row.Stroke.Transparency = 1
        if row.Title then row.Title.TextTransparency = 1 end
        if row.Desc then row.Desc.TextTransparency = 1 end

        task.delay((idx - 1) * 0.02, function()
            TweenService:Create(row.Wrapper, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Position = UDim2.new(0, 0, 0, 0),
                BackgroundTransparency = 0.95,
            }):Play()
            TweenService:Create(row.Stroke, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Transparency = 0.93,
            }):Play()
            if row.Title then
                TweenService:Create(row.Title, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    TextTransparency = 0,
                }):Play()
            end
            if row.Desc then
                TweenService:Create(row.Desc, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    TextTransparency = 0,
                }):Play()
            end
        end)
    end

    for idx = 9, #tabRecord.Rows do
        local row = tabRecord.Rows[idx]
        row.Wrapper.Position = UDim2.new(0, 0, 0, 0)
        row.Wrapper.BackgroundTransparency = 0.95
        row.Stroke.Transparency = 0.93
        if row.Title then row.Title.TextTransparency = 0 end
        if row.Desc then row.Desc.TextTransparency = 0 end
    end
end

-- ------------------------------------------------------------------------------
-- Widget Builder Implementation
-- ------------------------------------------------------------------------------
local function createRowBase(parent, hasDesc, customHeight)
    local baseHeight = customHeight or (hasDesc and 52 or 40)

    local rowContainer = Instance.new("Frame")
    rowContainer.Name = "RowContainer"
    rowContainer.Size = UDim2.new(1, 0, 0, baseHeight)
    rowContainer.BackgroundTransparency = 1
    rowContainer.ClipsDescendants = false
    rowContainer.Parent = parent

    local inner = Instance.new("Frame")
    inner.Name = "Inner"
    inner.Size = UDim2.new(1, 0, 1, 0)
    inner.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    inner.BackgroundTransparency = 0.95
    inner.Parent = rowContainer

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = inner

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Color3.fromRGB(255, 255, 255)
    stroke.Transparency = 0.93
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = inner

    inner.MouseEnter:Connect(function()
        TweenService:Create(inner, TweenInfo.new(0.15), { BackgroundTransparency = 0.90 }):Play()
    end)

    inner.MouseLeave:Connect(function()
        TweenService:Create(inner, TweenInfo.new(0.15), { BackgroundTransparency = 0.95 }):Play()
    end)

    return rowContainer, inner, stroke
end

local function attachLabels(inner, nameText, descText)
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.Text = nameText or ""
    title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(236, 243, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextTruncate = Enum.TextTruncate.AtEnd
    title.Parent = inner

    local desc = nil
    if descText and descText ~= "" then
        title.Size = UDim2.new(1, -75, 0, 18)
        title.Position = UDim2.fromOffset(12, 8)

        desc = Instance.new("TextLabel")
        desc.Name = "Desc"
        desc.Size = UDim2.new(1, -75, 0, 16)
        desc.Position = UDim2.fromOffset(12, 28)
        desc.BackgroundTransparency = 1
        desc.Font = Enum.Font.GothamMedium
        desc.Text = descText
        desc.TextSize = 11
        desc.TextColor3 = Color3.fromRGB(186, 198, 220)
        desc.TextXAlignment = Enum.TextXAlignment.Left
        desc.TextTruncate = Enum.TextTruncate.AtEnd
        desc.Parent = inner
    else
        title.Size = UDim2.new(1, -75, 1, 0)
        title.Position = UDim2.fromOffset(12, 0)
    end

    return title, desc
end

-- ------------------------------------------------------------------------------
-- Tab / Section Construction
-- ------------------------------------------------------------------------------
function UI:Tab(tabTitle)
    tabTitle = string.upper(tabTitle or "TAB")
    local tabIndex = #registeredTabs + 1

    local tabButton = Instance.new("TextButton")
    tabButton.Name = "TabBtn_" .. tabTitle
    tabButton.Size = UDim2.new(1, -16, 0, 30)
    tabButton.Position = UDim2.fromOffset(8, 14 + (tabIndex - 1) * 36)
    tabButton.BackgroundTransparency = 1
    tabButton.Font = Enum.Font.Michroma
    tabButton.Text = tabTitle
    tabButton.TextSize = 12
    tabButton.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    tabButton.TextStrokeTransparency = 0.55
    tabButton.TextColor3 = Color3.fromRGB(214, 224, 240)
    tabButton.AutoButtonColor = false
    tabButton.Parent = dockSlab.Content

    local pageFrame = Instance.new("ScrollingFrame")
    pageFrame.Name = "Page_" .. tabTitle
    pageFrame.Size = UDim2.new(1, 0, 1, 0)
    pageFrame.BackgroundTransparency = 1
    pageFrame.BorderSizePixel = 0
    pageFrame.ScrollBarThickness = 2
    pageFrame.ScrollBarImageColor3 = Color3.fromRGB(186, 198, 220)
    pageFrame.ScrollBarImageTransparency = 0.50
    pageFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    pageFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    pageFrame.Visible = false
    pageFrame.Parent = mainSlab.Content

    local pageLayout = Instance.new("UIListLayout")
    pageLayout.FillDirection = Enum.FillDirection.Vertical
    pageLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
    pageLayout.Padding = UDim.new(0, 8)
    pageLayout.Parent = pageFrame

    local pagePadding = Instance.new("UIPadding")
    pagePadding.PaddingTop = UDim.new(0, 12)
    pagePadding.PaddingBottom = UDim.new(0, 12)
    pagePadding.PaddingLeft = UDim.new(0, 12)
    pagePadding.PaddingRight = UDim.new(0, 12)
    pagePadding.Parent = pageFrame

    local tabRecord = {
        Button = tabButton,
        Page = pageFrame,
        Rows = {},
    }

    table.insert(registeredTabs, tabRecord)

    tabButton.MouseButton1Click:Connect(function()
        switchTab(tabRecord)
    end)

    if #registeredTabs == 1 then
        switchTab(tabRecord)
    end

    local TabApi = {}

    function TabApi:Section(sectionTitle)
        sectionTitle = string.upper(sectionTitle or "SECTION")

        local secFrame = Instance.new("Frame")
        secFrame.Name = "Section_" .. sectionTitle
        secFrame.Size = UDim2.new(1, 0, 0, 22)
        secFrame.BackgroundTransparency = 1
        secFrame.Parent = pageFrame

        local secLabel = Instance.new("TextLabel")
        secLabel.Name = "SecLabel"
        secLabel.Size = UDim2.fromOffset(200, 22)
        secLabel.BackgroundTransparency = 1
        secLabel.Font = Enum.Font.Michroma
        secLabel.Text = sectionTitle
        secLabel.TextSize = 10
        secLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
        secLabel.TextXAlignment = Enum.TextXAlignment.Left
        secLabel.Parent = secFrame

        local hairline = Instance.new("Frame")
        hairline.Name = "Hairline"
        hairline.AnchorPoint = Vector2.new(0, 0.5)
        hairline.Position = UDim2.new(0, 204, 0.5, 0)
        hairline.Size = UDim2.new(1, -208, 0, 1)
        hairline.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        hairline.BorderSizePixel = 0
        hairline.Parent = secFrame

        local hairGrad = Instance.new("UIGradient")
        hairGrad.Color = currentColorSequence
        hairGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 0.85),
        })
        hairGrad.Parent = hairline
        RegisterAccent(function(_, seq)
            hairGrad.Color = seq
        end)

        local SecApi = {}

        local function registerRow(wrapper, stroke, titleObj, descObj)
            table.insert(tabRecord.Rows, {
                Wrapper = wrapper,
                Stroke = stroke,
                Title = titleObj,
                Desc = descObj,
            })
        end

        -- Widget: Toggle
        function SecApi:Toggle(opts)
            opts = opts or {}
            local state = (opts.Default == true)
            local hasDesc = (opts.Desc and opts.Desc ~= "")
            local row, inner, stroke = createRowBase(pageFrame, hasDesc)
            local titleObj, descObj = attachLabels(inner, opts.Name, opts.Desc)
            registerRow(inner, stroke, titleObj, descObj)

            local capsule = Instance.new("Frame")
            capsule.Name = "Capsule"
            capsule.Size = UDim2.fromOffset(44, 22)
            capsule.AnchorPoint = Vector2.new(1, 0.5)
            capsule.Position = UDim2.new(1, -12, 0.5, 0)
            capsule.BackgroundColor3 = Color3.fromRGB(20, 24, 35)
            capsule.BackgroundTransparency = 0.30
            capsule.Parent = inner

            local capCorner = Instance.new("UICorner")
            capCorner.CornerRadius = UDim.new(0, 11)
            capCorner.Parent = capsule

            local capStroke = Instance.new("UIStroke")
            capStroke.Thickness = 1
            capStroke.Color = Color3.fromRGB(255, 255, 255)
            capStroke.Transparency = 0.88
            capStroke.Parent = capsule

            local capFill = Instance.new("Frame")
            capFill.Name = "Fill"
            capFill.Size = UDim2.new(1, 0, 1, 0)
            capFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            capFill.BackgroundTransparency = state and 0 or 1
            capFill.BorderSizePixel = 0
            capFill.Parent = capsule

            local capFillCorner = Instance.new("UICorner")
            capFillCorner.CornerRadius = UDim.new(0, 11)
            capFillCorner.Parent = capFill

            local capFillGrad = Instance.new("UIGradient")
            capFillGrad.Color = currentColorSequence
            capFillGrad.Parent = capFill
            RegisterAccent(function(_, seq)
                capFillGrad.Color = seq
            end)

            local bead = Instance.new("Frame")
            bead.Name = "Bead"
            bead.Size = UDim2.fromOffset(16, 16)
            bead.AnchorPoint = Vector2.new(0, 0.5)
            bead.Position = state and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
            bead.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            bead.BorderSizePixel = 0
            bead.Parent = capsule

            local beadCorner = Instance.new("UICorner")
            beadCorner.CornerRadius = UDim.new(0, 8)
            beadCorner.Parent = bead

            local counts = opts.Count ~= false
            if state and counts then
                updateActiveCounter(1)
            end

            local function applyToggleVisual(isOn)
                TweenService:Create(capFill, TweenInfo.new(0.20), {
                    BackgroundTransparency = isOn and 0 or 1
                }):Play()

                TweenService:Create(bead, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = UDim2.fromOffset(24, 16)
                }):Play()

                local targetPos = isOn and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
                TweenService:Create(bead, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                    Position = targetPos
                }):Play()

                task.delay(0.10, function()
                    TweenService:Create(bead, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                        Size = UDim2.fromOffset(16, 16)
                    }):Play()
                end)
            end

            local toggleApi = {}

            function toggleApi:Set(val, suppressCallback)
                val = (val == true)
                if state == val then return end
                state = val
                if counts then updateActiveCounter(state and 1 or -1) end
                applyToggleVisual(state)
                if state and opts.Crack ~= false then
                    crackBurst(capsule.AbsolutePosition + capsule.AbsoluteSize / 2)
                end
                if not suppressCallback then
                    safeSpawn(opts.Callback, state)
                end
            end

            function toggleApi:Get()
                return state
            end

            local clickDetector = Instance.new("TextButton")
            clickDetector.Size = UDim2.new(1, 0, 1, 0)
            clickDetector.BackgroundTransparency = 1
            clickDetector.Text = ""
            clickDetector.Parent = inner

            clickDetector.MouseButton1Click:Connect(function()
                toggleApi:Set(not state)
            end)

            return toggleApi
        end

        -- Widget: Slider
        function SecApi:Slider(opts)
            opts = opts or {}
            local minVal = opts.Min or 0
            local maxVal = opts.Max or 100
            local step = opts.Step or 1
            local suffix = opts.Suffix or ""
            local currentVal = math.clamp(opts.Default or minVal, minVal, maxVal)

            local row, inner, stroke = createRowBase(pageFrame, false, 50)
            local titleObj = attachLabels(inner, opts.Name, nil)
            titleObj.Size = UDim2.new(1, -135, 0, 20)
            titleObj.Position = UDim2.fromOffset(12, 6)
            registerRow(inner, stroke, titleObj, nil)

            local valLabel = Instance.new("TextLabel")
            valLabel.Name = "ValueLabel"
            valLabel.Size = UDim2.fromOffset(120, 20)
            valLabel.AnchorPoint = Vector2.new(1, 0)
            valLabel.Position = UDim2.new(1, -12, 0, 6)
            valLabel.BackgroundTransparency = 1
            valLabel.Font = Enum.Font.GothamMedium
            valLabel.Text = tostring(currentVal) .. suffix
            valLabel.TextSize = 12
            valLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
            valLabel.TextXAlignment = Enum.TextXAlignment.Right
            valLabel.Parent = inner

            local tube = Instance.new("Frame")
            tube.Name = "Tube"
            tube.Size = UDim2.new(1, -24, 0, 6)
            tube.Position = UDim2.fromOffset(12, 32)
            tube.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
            tube.BackgroundTransparency = 0.50
            tube.Parent = inner

            local tubeCorner = Instance.new("UICorner")
            tubeCorner.CornerRadius = UDim.new(0, 3)
            tubeCorner.Parent = tube

            local tubeStroke = Instance.new("UIStroke")
            tubeStroke.Thickness = 1
            tubeStroke.Color = Color3.fromRGB(255, 255, 255)
            tubeStroke.Transparency = 0.94
            tubeStroke.Parent = tube

            local range = (maxVal > minVal) and (maxVal - minVal) or 1
            local initialPct = (currentVal - minVal) / range

            local fill = Instance.new("Frame")
            fill.Name = "Fill"
            fill.Size = UDim2.new(initialPct, 0, 1, 0)
            fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            fill.BorderSizePixel = 0
            fill.Parent = tube

            local fillCorner = Instance.new("UICorner")
            fillCorner.CornerRadius = UDim.new(0, 3)
            fillCorner.Parent = fill

            local fillGrad = Instance.new("UIGradient")
            fillGrad.Color = currentColorSequence
            fillGrad.Parent = fill
            RegisterAccent(function(_, seq)
                fillGrad.Color = seq
            end)

            local thumb = Instance.new("Frame")
            thumb.Name = "Thumb"
            thumb.Size = UDim2.fromOffset(14, 14)
            thumb.AnchorPoint = Vector2.new(0.5, 0.5)
            thumb.Position = UDim2.new(initialPct, 0, 0.5, 0)
            thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            thumb.BackgroundTransparency = 0.15
            thumb.Parent = tube

            local thumbCorner = Instance.new("UICorner")
            thumbCorner.CornerRadius = UDim.new(0, 7)
            thumbCorner.Parent = thumb

            local thumbStroke = Instance.new("UIStroke")
            thumbStroke.Thickness = 1.2
            thumbStroke.Color = currentTheme.C1
            thumbStroke.Transparency = 0.35
            thumbStroke.Parent = thumb
            RegisterAccent(function(theme)
                thumbStroke.Color = theme.C1
            end)

            local isDraggingSlider = false

            local function updateSliderPct(pct, suppressCallback)
                pct = math.clamp(pct, 0, 1)
                local snapped = minVal + math.floor(pct * range / step + 0.5) * step
                snapped = math.clamp(tonumber(string.format("%.4f", snapped)), minVal, maxVal)
                local changed = snapped ~= currentVal
                currentVal = snapped

                local clampedPct = (currentVal - minVal) / range
                valLabel.Text = tostring(currentVal) .. suffix

                TweenService:Create(fill, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = UDim2.new(clampedPct, 0, 1, 0)
                }):Play()

                TweenService:Create(thumb, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Position = UDim2.new(clampedPct, 0, 0.5, 0)
                }):Play()

                if changed and not suppressCallback then
                    safeSpawn(opts.Callback, currentVal)
                end
            end

            inner.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    isDraggingSlider = true
                    pageFrame.ScrollingEnabled = false
                    local mouseX = input.Position.X
                    local tubeLeft = tube.AbsolutePosition.X
                    local tubeWidth = tube.AbsoluteSize.X
                    updateSliderPct((mouseX - tubeLeft) / tubeWidth)
                end
            end)

            mainMaid:GiveTask(UserInputService.InputChanged:Connect(function(input)
                if isDraggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                    local mouseX = input.Position.X
                    local tubeLeft = tube.AbsolutePosition.X
                    local tubeWidth = tube.AbsoluteSize.X
                    updateSliderPct((mouseX - tubeLeft) / tubeWidth)
                end
            end))

            mainMaid:GiveTask(UserInputService.InputEnded:Connect(function(input)
                if isDraggingSlider and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    isDraggingSlider = false
                    pageFrame.ScrollingEnabled = true
                end
            end))

            local sliderApi = {}

            function sliderApi:Set(val, suppressCallback)
                val = math.clamp(val, minVal, maxVal)
                local pct = (val - minVal) / range
                updateSliderPct(pct, suppressCallback)
            end

            function sliderApi:Get()
                return currentVal
            end

            return sliderApi
        end

        -- Widget: Button
        function SecApi:Button(opts)
            opts = opts or {}
            local hasDesc = (opts.Desc and opts.Desc ~= "")
            local row, inner, stroke = createRowBase(pageFrame, hasDesc)
            local titleObj, descObj = attachLabels(inner, opts.Name, opts.Desc)
            registerRow(inner, stroke, titleObj, descObj)

            local sweepFrame = Instance.new("Frame")
            sweepFrame.Name = "Sweep"
            sweepFrame.Size = UDim2.new(1, 0, 1, 0)
            sweepFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            sweepFrame.BackgroundTransparency = 0
            sweepFrame.BorderSizePixel = 0
            sweepFrame.Parent = inner

            local sweepCorner = Instance.new("UICorner")
            sweepCorner.CornerRadius = UDim.new(0, 6)
            sweepCorner.Parent = sweepFrame

            local sweepGrad = Instance.new("UIGradient")
            sweepGrad.Offset = Vector2.new(-1, 0)
            sweepGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.40, 1),
                NumberSequenceKeypoint.new(0.50, 0.75),
                NumberSequenceKeypoint.new(0.60, 1),
                NumberSequenceKeypoint.new(1, 1),
            })
            sweepGrad.Parent = sweepFrame

            local btnClick = Instance.new("TextButton")
            btnClick.Size = UDim2.new(1, 0, 1, 0)
            btnClick.BackgroundTransparency = 1
            btnClick.Text = ""
            btnClick.Parent = inner

            btnClick.MouseButton1Click:Connect(function()
                inner.Position = UDim2.fromOffset(0, 1)
                task.delay(0.08, function()
                    inner.Position = UDim2.fromOffset(0, 0)
                end)

                sweepGrad.Offset = Vector2.new(-1, 0)
                local sweepTween = TweenService:Create(sweepGrad, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Offset = Vector2.new(1, 0)
                })
                sweepTween:Play()
                sweepTween.Completed:Connect(function()
                    sweepGrad.Offset = Vector2.new(-1, 0)
                end)

                safeSpawn(opts.Callback)
            end)
        end

        -- Widget: Dropdown
        function SecApi:Dropdown(opts)
            opts = opts or {}
            local optionsList = opts.Options or {}
            local selectedVal = opts.Default or optionsList[1] or ""
            local isOpen = false
            local baseHeight = 40

            local row, inner, stroke = createRowBase(pageFrame, false, baseHeight)
            row.ClipsDescendants = true
            inner.ClipsDescendants = true

            local titleObj = attachLabels(inner, opts.Name, nil)
            titleObj.Size = UDim2.new(0.50, 0, 0, baseHeight)
            registerRow(inner, stroke, titleObj, nil)

            local dropdownDisplay = Instance.new("Frame")
            dropdownDisplay.Name = "DropdownDisplay"
            dropdownDisplay.Size = UDim2.new(0.46, 0, 0, baseHeight)
            dropdownDisplay.AnchorPoint = Vector2.new(1, 0)
            dropdownDisplay.Position = UDim2.new(1, -12, 0, 0)
            dropdownDisplay.BackgroundTransparency = 1
            dropdownDisplay.Parent = inner

            local selectedLabel = Instance.new("TextLabel")
            selectedLabel.Name = "SelectedLabel"
            selectedLabel.Size = UDim2.new(1, -22, 1, 0)
            selectedLabel.BackgroundTransparency = 1
            selectedLabel.Font = Enum.Font.GothamMedium
            selectedLabel.Text = tostring(selectedVal)
            selectedLabel.TextSize = 12
            selectedLabel.TextColor3 = Color3.fromRGB(236, 243, 255)
            selectedLabel.TextXAlignment = Enum.TextXAlignment.Right
            selectedLabel.Parent = dropdownDisplay

            local arrowLabel = Instance.new("TextLabel")
            arrowLabel.Name = "Arrow"
            arrowLabel.Size = UDim2.fromOffset(16, 16)
            arrowLabel.AnchorPoint = Vector2.new(1, 0.5)
            arrowLabel.Position = UDim2.new(1, 0, 0.5, 0)
            arrowLabel.BackgroundTransparency = 1
            arrowLabel.Font = Enum.Font.GothamMedium
            arrowLabel.Text = "v"
            arrowLabel.TextSize = 11
            arrowLabel.TextColor3 = Color3.fromRGB(186, 198, 220)
            arrowLabel.Parent = dropdownDisplay

            local optionsHolder = Instance.new("Frame")
            optionsHolder.Name = "OptionsHolder"
            optionsHolder.Position = UDim2.fromOffset(8, baseHeight + 4)
            optionsHolder.Size = UDim2.new(1, -16, 0, #optionsList * 30)
            optionsHolder.BackgroundTransparency = 1
            optionsHolder.Parent = inner

            local optionsLayout = Instance.new("UIListLayout")
            optionsLayout.FillDirection = Enum.FillDirection.Vertical
            optionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
            optionsLayout.Padding = UDim.new(0, 2)
            optionsLayout.Parent = optionsHolder

            local function toggleDropdown(openState)
                isOpen = openState
                local expandedHeight = baseHeight + 8 + (#optionsList * 30)
                local targetHeight = isOpen and expandedHeight or baseHeight

                TweenService:Create(row, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                    Size = UDim2.new(1, 0, 0, targetHeight)
                }):Play()

                TweenService:Create(arrowLabel, TweenInfo.new(0.30, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                    Rotation = isOpen and 180 or 0
                }):Play()
            end

            local dropdownApi = {}

            local function rebuildOptionButtons()
                for _, child in ipairs(optionsHolder:GetChildren()) do
                    if child:IsA("TextButton") then
                        child:Destroy()
                    end
                end

                for idx, optName in ipairs(optionsList) do
                    local optBtn = Instance.new("TextButton")
                    optBtn.Name = "Opt_" .. tostring(optName)
                    optBtn.Size = UDim2.new(1, 0, 0, 28)
                    optBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                    optBtn.BackgroundTransparency = 0.97
                    optBtn.Font = Enum.Font.GothamMedium
                    optBtn.Text = "   " .. tostring(optName)
                    optBtn.TextSize = 12
                    optBtn.TextColor3 = (optName == selectedVal) and Color3.fromRGB(236, 243, 255) or Color3.fromRGB(186, 198, 220)
                    optBtn.TextXAlignment = Enum.TextXAlignment.Left
                    optBtn.AutoButtonColor = false
                    optBtn.LayoutOrder = idx
                    optBtn.Parent = optionsHolder

                    local optCorner = Instance.new("UICorner")
                    optCorner.CornerRadius = UDim.new(0, 4)
                    optCorner.Parent = optBtn

                    optBtn.MouseEnter:Connect(function()
                        TweenService:Create(optBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.90 }):Play()
                    end)

                    optBtn.MouseLeave:Connect(function()
                        TweenService:Create(optBtn, TweenInfo.new(0.15), { BackgroundTransparency = 0.97 }):Play()
                    end)

                    optBtn.MouseButton1Click:Connect(function()
                        dropdownApi:Set(optName)
                        toggleDropdown(false)
                    end)
                end
            end

            rebuildOptionButtons()

            local headerClick = Instance.new("TextButton")
            headerClick.Size = UDim2.new(1, 0, 0, baseHeight)
            headerClick.BackgroundTransparency = 1
            headerClick.Text = ""
            headerClick.Parent = inner

            headerClick.MouseButton1Click:Connect(function()
                toggleDropdown(not isOpen)
            end)

            function dropdownApi:Set(val, suppressCallback)
                selectedVal = val
                selectedLabel.Text = tostring(val)
                rebuildOptionButtons()
                if not suppressCallback then
                    safeSpawn(opts.Callback, selectedVal)
                end
            end

            function dropdownApi:Get()
                return selectedVal
            end

            function dropdownApi:SetOptions(newOpts)
                optionsList = newOpts or {}
                if not table.find(optionsList, selectedVal) then
                    selectedVal = optionsList[1] or ""
                    selectedLabel.Text = tostring(selectedVal)
                end
                optionsHolder.Size = UDim2.new(1, -16, 0, #optionsList * 30)
                rebuildOptionButtons()
                if isOpen then
                    toggleDropdown(true)
                end
            end

            return dropdownApi
        end

        -- Widget: Keybind
        function SecApi:Keybind(opts)
            opts = opts or {}
            local boundKey = opts.Default or Enum.KeyCode.F
            local isListening = false

            local row, inner, stroke = createRowBase(pageFrame, false)
            local titleObj = attachLabels(inner, opts.Name, nil)
            registerRow(inner, stroke, titleObj, nil)

            local chip = Instance.new("Frame")
            chip.Name = "KeyChip"
            chip.Size = UDim2.fromOffset(78, 24)
            chip.AnchorPoint = Vector2.new(1, 0.5)
            chip.Position = UDim2.new(1, -12, 0.5, 0)
            chip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            chip.BackgroundTransparency = 0.95
            chip.Parent = inner

            local chipCorner = Instance.new("UICorner")
            chipCorner.CornerRadius = UDim.new(0, 6)
            chipCorner.Parent = chip

            local chipStroke = Instance.new("UIStroke")
            chipStroke.Thickness = 1
            chipStroke.Color = Color3.fromRGB(255, 255, 255)
            chipStroke.Transparency = 0.88
            chipStroke.Parent = chip

            local chipLabel = Instance.new("TextLabel")
            chipLabel.Size = UDim2.new(1, 0, 1, 0)
            chipLabel.BackgroundTransparency = 1
            chipLabel.Font = Enum.Font.GothamMedium
            chipLabel.Text = boundKey.Name
            chipLabel.TextSize = 11
            chipLabel.TextColor3 = Color3.fromRGB(236, 243, 255)
            chipLabel.Parent = chip

            local chipButton = Instance.new("TextButton")
            chipButton.Size = UDim2.new(1, 0, 1, 0)
            chipButton.BackgroundTransparency = 1
            chipButton.Text = ""
            chipButton.Parent = chip

            chipButton.MouseButton1Click:Connect(function()
                if isListening then return end
                isListening = true
                isKeybindListeningGlobal = true
                chipLabel.Text = "..."
                TweenService:Create(chipStroke, TweenInfo.new(0.2), { Color = currentTheme.C1, Transparency = 0.3 }):Play()
            end)

            mainMaid:GiveTask(UserInputService.InputBegan:Connect(function(input, gpe)
                if isListening then
                    if input.UserInputType == Enum.UserInputType.Keyboard then
                        if input.KeyCode == Enum.KeyCode.Escape then
                            chipLabel.Text = boundKey.Name
                        else
                            boundKey = input.KeyCode
                            chipLabel.Text = boundKey.Name
                            safeSpawn(opts.Changed, boundKey)
                        end
                        isListening = false
                        task.defer(function()
                            isKeybindListeningGlobal = false
                        end)
                        TweenService:Create(chipStroke, TweenInfo.new(0.2), { Color = Color3.fromRGB(255, 255, 255), Transparency = 0.88 }):Play()
                    end
                else
                    if not gpe and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == boundKey then
                        safeSpawn(opts.Callback, boundKey)
                    end
                end
            end))

            local keybindApi = {}

            function keybindApi:Set(newKey)
                boundKey = newKey
                chipLabel.Text = boundKey.Name
            end

            function keybindApi:Get()
                return boundKey
            end

            return keybindApi
        end

        function SecApi:Input(opts)
            opts = opts or {}
            local row, inner, stroke = createRowBase(pageFrame, false)
            local titleObj = attachLabels(inner, opts.Name, nil)
            titleObj.Size = UDim2.new(0.45, 0, 1, 0)
            registerRow(inner, stroke, titleObj, nil)

            local box = Instance.new("TextBox")
            box.Name = "Input"
            box.AnchorPoint = Vector2.new(1, 0.5)
            box.Position = UDim2.new(1, -12, 0.5, 0)
            box.Size = UDim2.new(0.5, -12, 0, 26)
            box.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            box.BackgroundTransparency = 0.94
            box.ClearTextOnFocus = false
            box.Font = Enum.Font.GothamMedium
            box.TextSize = 13
            box.Text = tostring(opts.Default or "")
            box.PlaceholderText = opts.Placeholder or ""
            box.PlaceholderColor3 = Color3.fromRGB(150, 160, 182)
            box.TextColor3 = Color3.fromRGB(236, 243, 255)
            box.TextXAlignment = Enum.TextXAlignment.Left
            box.TextTruncate = Enum.TextTruncate.AtEnd
            box.Parent = inner

            local boxCorner = Instance.new("UICorner")
            boxCorner.CornerRadius = UDim.new(0, 6)
            boxCorner.Parent = box

            local boxStroke = Instance.new("UIStroke")
            boxStroke.Thickness = 1
            boxStroke.Color = Color3.fromRGB(255, 255, 255)
            boxStroke.Transparency = 0.88
            boxStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            boxStroke.Parent = box

            local boxPad = Instance.new("UIPadding")
            boxPad.PaddingLeft = UDim.new(0, 8)
            boxPad.PaddingRight = UDim.new(0, 8)
            boxPad.Parent = box

            box.FocusLost:Connect(function()
                safeSpawn(opts.Callback, box.Text)
            end)

            return {
                Set = function(_, text) box.Text = tostring(text or "") end,
            }
        end

        -- Widget: Paragraph (title + live description line)
        function SecApi:Paragraph(opts)
            opts = opts or {}
            local desc = (opts.Desc and opts.Desc ~= "") and opts.Desc or "-"
            local row, inner, stroke = createRowBase(pageFrame, true)
            local titleObj, descObj = attachLabels(inner, opts.Name or "", desc)
            titleObj.Size = UDim2.new(1, -24, 0, 18)
            descObj.Size = UDim2.new(1, -24, 0, 16)
            registerRow(inner, stroke, titleObj, descObj)
            return {
                SetTitle = function(text) titleObj.Text = tostring(text) end,
                SetDesc = function(text) descObj.Text = tostring(text) end,
            }
        end

        -- Widget: Label
        function SecApi:Label(textString)
            local row, inner, stroke = createRowBase(pageFrame, false)
            local titleObj = attachLabels(inner, textString, nil)
            titleObj.TextColor3 = Color3.fromRGB(186, 198, 220)
            registerRow(inner, stroke, titleObj, nil)
        end

        return SecApi
    end

    return TabApi
end

-- ------------------------------------------------------------------------------
-- Open / Close Transition & Splinter Physics
-- ------------------------------------------------------------------------------
local isAnimatingTransition = false

function UI:Toggle(targetState)
    if isAnimatingTransition then return end
    if targetState == nil then
        targetState = not UI.Visible
    end
    if targetState == UI.Visible then return end

    isAnimatingTransition = true

    if targetState then
        UI.Visible = true
        container.Visible = true

        TweenService:Create(blurEffect, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Size = UI.Frost
        }):Play()

        local containerCenter = Vector2.new(340, 220)
        local totalSlabs = #allSlabs
        local landedCount = 0

        for idx, slab in ipairs(allSlabs) do
            local slabCenter = Vector2.new(slab.Base.X.Offset + slab.Root.Size.X.Offset / 2, slab.Base.Y.Offset + slab.Root.Size.Y.Offset / 2)
            local outward = slabCenter - containerCenter
            outward = (outward.Magnitude < 1) and Vector2.new(0, -1) or outward.Unit

            local startOffset = outward * 220
            local rotSign = (idx % 2 == 1) and 1 or -1

            slab.Locked = true
            slab.Sweeping = true
            slab.Root.Position = UDim2.new(slab.Base.X.Scale, slab.Base.X.Offset + startOffset.X, slab.Base.Y.Scale, slab.Base.Y.Offset + startOffset.Y)
            slab.Root.Rotation = rotSign * 14
            slab.Scale.Scale = 0.90
            slab.Surface.BackgroundTransparency = 0
            for _, layer in ipairs(slab.Layers) do
                layer.Visible = true
            end
            slab.Content.Visible = false
            slab.RimStroke.Transparency = 0
            slab.InnerStroke.Transparency = 0.93
            for _, fStroke in ipairs(slab.FringeStrokes) do
                fStroke.Transparency = 0.72
            end
            slab.Specular.Offset = Vector2.new(-1, 0)

            task.delay((idx - 1) * 0.06, function()
                local moveTween = TweenService:Create(slab.Root, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                    Position = slab.Base,
                    Rotation = 0,
                })
                TweenService:Create(slab.Scale, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                    Scale = 1,
                }):Play()

                moveTween.Completed:Connect(function()
                    slab.Content.Visible = true
                    slab.Locked = false
                    slab.Blend = 0
                    slab.LastOffset = Vector2.new(9999, 9999)

                    local sweep = TweenService:Create(slab.Specular, TweenInfo.new(0.50, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        Offset = Vector2.new(1, 0)
                    })
                    sweep.Completed:Connect(function()
                        slab.Sweeping = false
                    end)
                    sweep:Play()

                    landedCount = landedCount + 1
                    if landedCount == totalSlabs then
                        isAnimatingTransition = false
                    end
                end)
                moveTween:Play()
            end)
        end
    else
        for sIdx = 1, 26 do
            local randomSlab = allSlabs[math.random(1, #allSlabs)]
            local absP = randomSlab.Root.AbsolutePosition
            local absS = randomSlab.Root.AbsoluteSize

            local randX = absP.X + math.random(8, math.max(10, absS.X - 8))
            local randY = absP.Y + math.random(8, math.max(10, absS.Y - 8))

            local splinter = Instance.new("Frame")
            splinter.Name = "Splinter"
            splinter.AnchorPoint = Vector2.new(0.5, 0.5)
            splinter.Size = UDim2.fromOffset(math.random(3, 7), math.random(18, 60))
            splinter.Position = UDim2.fromOffset(randX, randY + guiInset.Y)
            splinter.ZIndex = 50
            splinter.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            splinter.BackgroundTransparency = 0.50
            splinter.Rotation = math.random(-180, 180)
            splinter.BorderSizePixel = 0
            splinter.Parent = splinterLayer

            local sCorner = Instance.new("UICorner")
            sCorner.CornerRadius = UDim.new(0, 2)
            sCorner.Parent = splinter

            local sStroke = Instance.new("UIStroke")
            sStroke.Thickness = 1
            sStroke.Color = currentTheme.C1
            sStroke.Transparency = 0.50
            sStroke.Parent = splinter

            local scatterAngle = math.rad(math.random(0, 360))
            local scatterDist = math.random(180, 340)
            local endPos = UDim2.fromOffset(randX + math.cos(scatterAngle) * scatterDist, randY + guiInset.Y + math.sin(scatterAngle) * scatterDist)
            local endRot = splinter.Rotation + math.random(-180, 180)

            local spinTween = TweenService:Create(splinter, TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                Position = endPos,
                Rotation = endRot,
                BackgroundTransparency = 1,
            })
            local strokeFade = TweenService:Create(sStroke, TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                Transparency = 1,
            })

            spinTween:Play()
            strokeFade:Play()

            spinTween.Completed:Connect(function()
                splinter:Destroy()
            end)
        end

        local fade = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        for _, slab in ipairs(allSlabs) do
            slab.Locked = true
            slab.Content.Visible = false
            for _, layer in ipairs(slab.Layers) do
                layer.Visible = false
            end
            TweenService:Create(slab.Surface, fade, { BackgroundTransparency = 1 }):Play()
            TweenService:Create(slab.RimStroke, fade, { Transparency = 1 }):Play()
            TweenService:Create(slab.InnerStroke, fade, { Transparency = 1 }):Play()
            for _, fStroke in ipairs(slab.FringeStrokes) do
                TweenService:Create(fStroke, fade, { Transparency = 1 }):Play()
            end
        end

        TweenService:Create(blurEffect, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Size = 0
        }):Play()

        task.delay(0.26, function()
            container.Visible = false
            UI.Visible = false
            isAnimatingTransition = false
        end)
    end
end

-- ------------------------------------------------------------------------------
-- Toggle Key Listener
-- ------------------------------------------------------------------------------
-- Tap the floating logo (or press the toggle key on a keyboard) to open / close the menu.
mainMaid:GiveTask(UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == UI.ToggleKey then
        UI:Toggle()
    end
end))

-- ------------------------------------------------------------------------------
-- Per-Frame Update (RenderStepped)
-- ------------------------------------------------------------------------------
local virtualLight = Vector2.new(0, 0)
local fpsFrameCount = 0
local fpsTimeElapsed = 0

mainMaid:GiveTask(RunService.RenderStepped:Connect(function(dt)
    updateOrb(dt)
    if not UI.Visible then return end

    local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
    if vp.X <= 0 or vp.Y <= 0 then return end

    fpsFrameCount = fpsFrameCount + 1
    fpsTimeElapsed = fpsTimeElapsed + dt
    if fpsTimeElapsed >= 0.50 then
        local currentFPS = math.floor(fpsFrameCount / fpsTimeElapsed)
        fpsFrameCount = 0
        fpsTimeElapsed = 0

        local currentPing = 0
        pcall(function()
            currentPing = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue())
        end)

        fpsChip.Text = string.format("FPS %03d", math.clamp(currentFPS, 0, 999))
        pingChip.Text = string.format("PING %02d", math.clamp(currentPing, 0, 999))

        local up = math.floor(os.clock() - sessionStart)
        dockClock.Text = string.format("%02d:%02d:%02d", up // 3600, (up % 3600) // 60, up % 60)
    end

    local mousePos = UserInputService:GetMouseLocation() - guiInset
    local clampedDt = math.clamp(dt, 0, 0.10)
    local lightLerpFactor = 1 - (1 - 0.18) ^ (clampedDt * 60)
    virtualLight = virtualLight:Lerp(mousePos, lightLerpFactor)

    local vpCenter = vp / 2
    local norm = Vector2.new((mousePos.X - vpCenter.X) / vpCenter.X, (mousePos.Y - vpCenter.Y) / vpCenter.Y)
    local activeScale = containerScale.Scale

    local wave = 0.50 + 0.50 * math.sin(os.clock() * 4.5)
    pulseDot.BackgroundTransparency = 0.20 + 0.55 * wave

    for _, slab in ipairs(allSlabs) do
        local lagAlpha = 1 - (1 - slab.Lag) ^ (clampedDt * 60)
        slab.Follow = slab.Follow:Lerp(containerPos, lagAlpha)

        if not slab.Locked then
            if rimState ~= "Idle" then
                slab.RimStroke.Transparency = 0.05 + 0.45 * wave
            end
            slab.Blend = math.min(1, slab.Blend + clampedDt * 5)
            local inertia = (slab.Follow - containerPos) / activeScale
            local parallax = UI.Parallax and (norm * slab.Depth) or Vector2.new(0, 0)
            local totalOffset = (parallax + inertia) * slab.Blend

            if (totalOffset - slab.LastOffset).Magnitude >= 0.05 then
                slab.LastOffset = totalOffset
                slab.Root.Position = UDim2.new(
                    slab.Base.X.Scale,
                    slab.Base.X.Offset + totalOffset.X,
                    slab.Base.Y.Scale,
                    slab.Base.Y.Offset + totalOffset.Y
                )
            end
        end

        local slabAbsCentre = slab.Root.AbsolutePosition + slab.Root.AbsoluteSize / 2
        local slabAbsWidth = math.max(1, slab.Root.AbsoluteSize.X)

        if not slab.Sweeping then
            local specOffset = math.clamp((virtualLight.X - slabAbsCentre.X) / slabAbsWidth, -1, 1)
            slab.Specular.Offset = Vector2.new(specOffset, 0)
        end

        local deltaX = virtualLight.X - slabAbsCentre.X
        local deltaY = virtualLight.Y - slabAbsCentre.Y
        local angleDeg = math.deg(math.atan2(deltaY, deltaX))

        slab.Rim.Rotation = angleDeg
        for _, fGrad in ipairs(slab.Fringe) do
            fGrad.Rotation = angleDeg
        end
    end
end))

-- ------------------------------------------------------------------------------
-- Teardown API
-- ------------------------------------------------------------------------------
function UI:Destroy()
    mainMaid:Destroy()
    genv.__TwoKPrism = nil
end

genv.__TwoKPrism = UI

container.Visible = false

function UI:BuildSettings(settingsTab)
local settingsSection = settingsTab:Section("WINDOW")

settingsSection:Dropdown({
    Name = "ชุดสีธีม (THEME)",
    Options = { "BlackRed", "Ice", "Aurora", "Ember", "Mono" },
    Default = UI.CurrentThemeName,
    Callback = function(themeName)
        UI:SetAccent(themeName)
        UI:SetStatus("เปลี่ยนชุดสีธีมเป็น: " .. themeName)
        UI:Notify({
            Title = "THEME CHANGED",
            Text = "ใช้โทนสี " .. themeName .. " กับทุกองค์ประกอบแล้ว",
            Duration = 3,
        })
    end,
})

settingsSection:Slider({
    Name = "ขนาดหน้าต่าง UI (UI SCALE)",
    Min = 40,
    Max = 150,
    Step = 5,
    Default = math.floor(userScaleMultiplier * 100 + 0.5),
    Suffix = "%",
    Callback = function(val)
        userScaleMultiplier = val / 100
        updateViewportScaling()
        saveSettings()
        UI:SetStatus("ปรับขนาด UI เป็น: " .. val .. "%")
    end,
})

settingsSection:Slider({
    Name = "ระดับความเบลอ (FROST)",
    Min = 0,
    Max = 24,
    Step = 1,
    Default = UI.Frost,
    Suffix = " px",
    Callback = function(val)
        UI.Frost = val
        saveSettings()
        if blurEffect and UI.Visible then
            blurEffect.Size = val
        end
        UI:SetStatus("ปรับค่าความเบลอพื้นหลังเป็น: " .. val .. " px")
    end,
})

settingsSection:Slider({
    Name = "พื้นหลังสีดำทึบ (OPAQUE BLACK)",
    Min = 0,
    Max = 0,
    Step = 1,
    Default = 0,
    Suffix = "%",
    Callback = function(_)
        UI.TintAlpha = 0
        for _, surf in ipairs(allSurfaces) do
            if surf and surf.Parent then surf.BackgroundTransparency = 0 end
        end
        saveSettings()
        UI:SetStatus("ล็อกพื้นหลังเป็นสีดำทึบแล้ว")
    end,
})

settingsSection:Toggle({
    Name = "เอฟเฟกต์พารัลแลกซ์ 3 มิติ (PARALLAX)",
    Desc = "เปิด/ปิด การเคลื่อนไหวมิติตามตำแหน่งเคอร์เซอร์",
    Default = UI.Parallax,
    Count = false,
    Crack = false,
    Callback = function(val)
        UI.Parallax = val
        saveSettings()
        UI:SetStatus("ระบบพารัลแลกซ์ 3 มิติ: " .. (val and "เปิดใช้งาน" or "ปิดการทำงาน"))
    end,
})

settingsSection:Keybind({
    Name = "ปุ่มเปิด/ปิดเมนู (TOGGLE KEY)",
    Default = UI.ToggleKey,
    Changed = function(newKey)
        UI.ToggleKey = newKey
        saveSettings()
        UI:Notify({
            Title = "TOGGLE KEY",
            Text = "เปลี่ยนปุ่มเปิด/ปิดเมนูเป็น " .. newKey.Name,
            Duration = 3,
        })
    end,
})

settingsSection:Button({
    Name = "ทำลายสคริปต์ (DESTROY UI)",
    Desc = "ปิดการทำงาน ลบอินเทอร์เฟซ และคืนค่าทรัพยากรทั้งหมด",
    Callback = function()
        UI:Destroy()
    end,
})
end

return UI

end)()

-- ── 9. WINDOW WIRING ──────────────────────────────────────────────────────────
local prismDestroy = UI.Destroy
local uiDestroyed = false
function UI:Destroy()
    if uiDestroyed then return end
    uiDestroyed = true
    prismDestroy(self)
    if alive() then _G.TwoKRaycityCleanup() end
end
onCleanup(function() UI:Destroy() end)

local function notify(title, text, duration)
    UI:Notify({ Title = title, Text = text, Duration = duration or 3 })
end

-- every widget bound to a Config key, so a loaded profile can refresh the UI
local Widgets = {}
local function bindToggle(section, key, name, desc, onChange)
    local api
    api = section:Toggle({
        Name = name,
        Desc = desc,
        Default = Config[key],
        Callback = function(v)
            Config[key] = v
            saveConfig()
            if onChange then onChange(v) end
        end,
    })
    Widgets[key] = api
    return api
end

-- ── 10. TAB: FARM ─────────────────────────────────────────────────────────────
local TabFarm = UI:Tab("FARM")

local SecMission = TabFarm:Section("AUTO MISSION")
bindToggle(SecMission, "AutoMission", "ทำภารกิจอัตโนมัติ",
    "ขับไปหา NPC ภารกิจ รับงาน แล้วขับตามเส้นนำทางจนจบ วนไปเรื่อยๆ", function(v)
        if not v then
            adStop()
            clearIn()
        end
    end)
Widgets.CruiseKmh = SecMission:Slider({
    Name = "ความเร็วขับอัตโนมัติ",
    Min = 100,
    Max = 200,
    Step = 10,
    Default = Config.CruiseKmh,
    Suffix = " กม./ชม.",
    Callback = function(v)
        Config.CruiseKmh = v
        saveConfig()
        applyCruise()
    end,
})
do
    local labels = {}
    for _, c in ipairs(MISSION_CHOICES) do labels[#labels + 1] = c.label end
    if not MISSION_BY_LABEL[Config.MissionPick] then Config.MissionPick = labels[1] end
    Widgets.MissionPick = SecMission:Dropdown({
        Name = "เลือกภารกิจ",
        Options = labels,
        Default = Config.MissionPick,
        Callback = function(v)
            Config.MissionPick = v
            saveConfig()
        end,
    })
end
bindToggle(SecMission, "AutoGetItems", "รับไอเทมอัตโนมัติ (Get All)",
    "กด Get All ในหน้าต่างไอเทมหลังจบภารกิจให้เอง ก่อนหมดเวลา")
bindToggle(SecMission, "AutoStore", "ฝากของเข้าโกดังเมื่อกระเป๋าใกล้เต็ม",
    "เหลือที่ว่าง 2 ช่องจะย้ายของซ้ำเข้าโกดังให้ (ฟรี ทำได้จากทุกที่) กันไอเทมหายตอนกด Get All")
bindToggle(SecMission, "AutoSellAll", "ขายทุกอย่างอัตโนมัติ",
    "ขายทุกชิ้นที่ได้มาทันที (รวมอัญมณี/ของมีออปชัน) ทุก 10 วิ เปิดอันนี้แล้วไม่ต้องเปิดขายของซ้ำ")
bindToggle(SecMission, "AutoSell", "ขายของซ้ำอัตโนมัติ",
    "ขายของที่มีซ้ำ เหลือไว้ชนิดละ 1 ชิ้น (ขายได้ทุกที่) ไม่ขายอัญมณีและของที่มีออปชันพิเศษ")
do
    local armedAt = 0
    local busy = false
    SecMission:Button({
        Name = "ขายของทั้งหมดในกระเป๋า",
        Desc = "ขายทุกชิ้นที่ขายได้ (รวมอัญมณี/ของมีออปชัน) กด 2 ครั้งภายใน 3 วิ เพื่อยืนยัน",
        Callback = function()
            if busy then return end
            if os.clock() - armedAt > 3 then
                armedAt = os.clock()
                notify("KORAKIT X", "กดอีกครั้งภายใน 3 วิ เพื่อขายของทั้งหมด", 3)
                return
            end
            armedAt, busy = 0, true
            task.spawn(function()
                notify("KORAKIT X", "กำลังขายของทั้งหมด...", 2)
                local ok, n, money = pcall(sellAll)
                busy = false
                if ok then
                    notify("KORAKIT X", string.format("ขายแล้ว %d ชิ้น ได้ +%d เงิน", n or 0, money or 0), 4)
                else
                    notify("KORAKIT X", "ขายไม่สำเร็จ: " .. tostring(n):sub(1, 60), 4)
                end
            end)
        end,
    })
end
bindToggle(SecMission, "AutoBoost", "บูสต์อัตโนมัติ",
    "กดบูสต์ให้ตอนวิ่งทางตรง (ใช้ SP ของเกม เหลือไว้ 20 SP)")
bindToggle(SecMission, "FastCorners", "เข้าโค้งเร็วขึ้น",
    "ลดการเบรกก่อนเข้าโค้งของระบบขับอัตโนมัติ", function() applyCorners() end)
Widgets.QuestDelay = SecMission:Slider({
    Name = "รอก่อนรับเควสถัดไป",
    Min = 0,
    Max = 600,
    Step = 10,
    Default = Config.QuestDelay,
    Suffix = " วิ",
    Callback = function(v)
        Config.QuestDelay = v
        saveConfig()
    end,
})
bindToggle(SecMission, "NoGameAutoDrive", "ไม่ใช้ AutoDrive ของเกม (ขับเอง)",
    "ไม่เรียกระบบขับอัตโนมัติของเกม (แถบ ขับอัตโนมัติ จะไม่ขึ้น) สคริปต์ขับเองตรง ๆ ไปหาเป้าหมาย อาจติดสิ่งกีดขวางบ่อยกว่า", function(v)
        if v then
            adStop()
            clearIn()
        end
    end)
bindToggle(SecMission, "RestAway", "ไปรอที่อื่นระหว่างรอเควส",
    "ทำเควสเสร็จแล้วขับไปจอดที่จุดพัก พอครบเวลาก็ขับกลับมารับเควสต่อ")
SecMission:Button({
    Name = "ตั้งจุดพัก = ตำแหน่งรถตอนนี้",
    Desc = "ขับรถไปจอดจุดที่ต้องการก่อนแล้วกดปุ่มนี้ (ถ้าไม่ตั้ง จะสุ่มจุด NPC ที่อยู่ห่างออกไป)",
    Callback = function()
        local hull = getPart("Hull")
        if not hull then
            notify("KORAKIT X", "ไม่เจอรถ", 3)
            return
        end
        local p = hull.Position
        Config.RestPos = string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z)
        saveConfig()
        notify("KORAKIT X", "ตั้งจุดพักแล้ว", 3)
    end,
})
SecMission:Button({
    Name = "ล้างจุดพัก (สุ่มจุดเอง)",
    Callback = function()
        Config.RestPos = ""
        saveConfig()
        notify("KORAKIT X", "ล้างจุดพักแล้ว", 3)
    end,
})
local MissionPara = SecMission:Paragraph({ Name = "ภารกิจ: ปิดอยู่", Desc = "-" })

local SecMacro = TabFarm:Section("MACRO ขับตามลายที่อัด")
do
    local macroTyped = ""
    local MacroPara = SecMacro:Paragraph({ Name = "มาโคร: ไม่ได้อัด", Desc = "กด เริ่มอัด แล้วขับเองไปตามเส้นทาง จากนั้นกด หยุดอัด+บันทึก" })
    local function setPara(t, d) MacroPara.SetTitle(t) MacroPara.SetDesc(d or "-") end

    SecMacro:Input({
        Name = "ชื่อมาโคร",
        Default = "",
        Placeholder = "เช่น ไปจุดพัก",
        Callback = function(text) macroTyped = tostring(text or "") end,
    })

    -- turn off the auto features that drive the car, so the player (or a macro) has full control
    local function pauseAuto()
        for _, k in ipairs({ "AutoMission", "AutoCoin" }) do
            Config[k] = false
            if Widgets[k] then pcall(Widgets[k].Set, Widgets[k], false, true) end
        end
        adStop()
        clearIn()
    end

    local PickDrop
    local function refreshDrops()
        local o = macroOptions()
        PickDrop:SetOptions(o)
    end

    SecMacro:Button({
        Name = "เริ่มอัด",
        Desc = "จอดรถที่จุดเริ่มต้นก่อน แล้วกดปุ่มนี้ จากนั้นขับเองไปตามเส้นทางที่ต้องการ",
        Callback = function()
            if Macro.recording then
                notify("KORAKIT X", "กำลังอัดอยู่แล้ว", 2)
                return
            end
            if not getPart("Hull") then
                notify("KORAKIT X", "ไม่เจอรถ", 3)
                return
            end
            pauseAuto()
            Macro.recording = true -- hold the main loop while the car is released
            notify("KORAKIT X", "ปิดขับออโต้แล้ว กำลังเริ่มอัด...", 2)
            task.spawn(function()
                task.wait(1.2) -- let a running mission loop finish and let go of the car
                adStop()
                clearIn()
                Macro.recording = false
                macroStartRec()
                notify("KORAKIT X", "เริ่มอัดเส้นทางแล้ว ขับเองได้เลย", 3)
                while alive() and Macro.recording do
                    setPara("กำลังอัด...", string.format("บันทึกแล้ว %d จุด", #Macro.pts))
                    task.wait(0.5)
                end
            end)
        end,
    })
    SecMacro:Button({
        Name = "หยุดอัด + บันทึก",
        Desc = "บันทึกด้วยชื่อที่พิมพ์ไว้ (ชื่อซ้ำจะทับของเดิม)",
        Callback = function()
            if not Macro.recording then
                notify("KORAKIT X", "ยังไม่ได้เริ่มอัด", 2)
                return
            end
            local pts = macroStopRec()
            if #pts < 2 then
                setPara("มาโคร: สั้นเกินไป", "ขับให้ไกลกว่านี้แล้วอัดใหม่")
                notify("KORAKIT X", "เส้นทางสั้นเกินไป ไม่ได้บันทึก", 3)
                return
            end
            local ok, res = macroWrite(macroTyped, pts)
            if ok then
                setPara("บันทึกมาโคร \"" .. res .. "\" แล้ว", string.format("%d จุด", #pts))
                refreshDrops()
                PickDrop:Set(res) -- select the macro just saved so it can be played right away
                notify("KORAKIT X", "บันทึกมาโคร \"" .. res .. "\" แล้ว", 3)
            else
                setPara("บันทึกไม่ได้", tostring(res))
                notify("KORAKIT X", tostring(res), 4)
            end
        end,
    })
    PickDrop = SecMacro:Dropdown({
        Name = "มาโครที่จะเล่น",
        Options = macroOptions(),
        Default = (Config.MacroPick ~= "" and Config.MacroPick) or MACRO_NONE,
        Callback = function(v)
            Config.MacroPick = (v ~= MACRO_NONE) and v or ""
            saveConfig()
        end,
    })
    local testing = false
    SecMacro:Button({
        Name = "เล่นมาโคร 1 รอบ",
        Desc = "เล่นมาโครที่เลือกไว้ 1 รอบ (กดซ้ำเพื่อหยุด)",
        Callback = function()
            if testing then
                testing = false
                return
            end
            local m = macroByName(Config.MacroPick)
            if not m then
                notify("KORAKIT X", "เลือกมาโครที่จะเล่นก่อน", 3)
                return
            end
            testing = true
            pauseAuto()
            task.spawn(function()
                task.wait(1)
                setPara("กำลังเล่นมาโคร", Config.MacroPick)
                local ok = macroPlay(m, function() return testing end)
                testing = false
                setPara(ok and "เล่นมาโครจบแล้ว" or "เล่นมาโครไม่จบ", Config.MacroPick)
            end)
        end,
    })
    local looping = false
    local LoopToggle
    LoopToggle = SecMacro:Toggle({
        Name = "เล่นมาโครวนซ้ำ (ไม่ใช้ AutoDrive)",
        Desc = "ขับตามมาโครที่เลือก วนไปเรื่อย ๆ ปิดสวิตช์นี้เพื่อหยุด",
        Default = false,
        Callback = function(v)
            looping = v
            if not v then
                clearIn()
                return
            end
            local m = macroByName(Config.MacroPick)
            if not m then
                looping = false
                notify("KORAKIT X", "ยังไม่ได้เลือกมาโคร (หรือยังไม่ได้บันทึก)", 4)
                setPara("เล่นไม่ได้", "เลือกมาโครในช่อง มาโครที่จะเล่น ก่อน แล้วเปิดสวิตช์ใหม่")
                task.defer(function() if LoopToggle then LoopToggle:Set(false, true) end end)
                return
            end
            pauseAuto()
            task.spawn(function()
                task.wait(1)
                local round = 0
                while alive() and looping do
                    round += 1
                    setPara("เล่นมาโครวนซ้ำ", string.format("%s รอบที่ %d", Config.MacroPick, round))
                    macroPlay(m, function() return looping end)
                    task.wait(1)
                end
                setPara("หยุดเล่นมาโครแล้ว", Config.MacroPick)
                if LoopToggle then LoopToggle:Set(false, true) end
            end)
        end,
    })
    SecMacro:Button({
        Name = "รีเฟรชรายการมาโคร",
        Callback = function() refreshDrops() end,
    })
end

local SecCoin = TabFarm:Section("AUTO PICKUP")
bindToggle(SecCoin, "AutoCoin", "เก็บของบนถนนอัตโนมัติ",
    "ขับไปทับของบนถนน (ถ้าเปิดภารกิจไว้ด้วย จะพักไว้ระหว่างทำภารกิจ)", function(v)
        if not v then
            adStop()
            clearIn()
        end
    end)
bindToggle(SecCoin, "PickMoney", "เก็บเหรียญเงิน", "เหรียญทองแดง/เงิน/ทอง")
bindToggle(SecCoin, "PickSP", "เก็บ SP", "ลูกสีฟ้า เติมเกจ SP")
bindToggle(SecCoin, "PickItem", "เก็บกล่องไอเทม", "กล่องที่โผล่ช่วงอีเวนต์")
Widgets.CoinRange = SecCoin:Slider({
    Name = "ระยะหาเหรียญ",
    Min = 100,
    Max = 1500,
    Step = 50,
    Default = Config.CoinRange,
    Suffix = " studs",
    Callback = function(v)
        Config.CoinRange = v
        saveConfig()
    end,
})
local CoinPara = SecCoin:Paragraph({ Name = "เก็บของ: ปิดอยู่", Desc = "-" })

local SecTraffic = TabFarm:Section("NPC TRAFFIC / PROPS")
bindToggle(SecTraffic, "NoTraffic", "ลบรถ NPC",
    "รถ NPC หายและชนไม่ได้ (เห็นเฉพาะเครื่องเรา)", function(v)
        if not applyTraffic() then
            notify("KORAKIT X", "หาระบบรถ NPC ไม่เจอ")
        else
            notify("KORAKIT X", v and "ลบรถ NPC แล้ว" or "รถ NPC กลับมาแล้ว", 2)
        end
    end)

bindToggle(SecTraffic, "NoProps", "ทะลุต้นไม้/เสาไฟ",
    "รถวิ่งทะลุต้นไม้และเสาไฟได้ และซ่อนต้นไม้ (เห็นเฉพาะเครื่องเรา)", function(v)
        if not applyProps() then
            notify("KORAKIT X", "หาระบบชนต้นไม้ไม่เจอ")
        else
            notify("KORAKIT X", v and "ทะลุต้นไม้/เสาไฟแล้ว" or "ชนต้นไม้/เสาไฟตามปกติ", 2)
        end
    end)

local SecStats = TabFarm:Section("STATS")
local StatsPara = SecStats:Paragraph({ Name = "กำลังโหลด...", Desc = "-" })

-- ── 10b. TAB: MONEY ───────────────────────────────────────────────────────────
local TabMoney = UI:Tab("MONEY")
local SecSend = TabMoney:Section("SEND MONEY (จดหมาย)")

Widgets.SendTarget = SecSend:Input({
    Name = "ส่งให้ (ชื่อในเกม)",
    Default = Config.SendTarget,
    Placeholder = "ชื่อตัวละคร ไม่ต้องอยู่เซิร์ฟเดียวกัน",
    Callback = function(text)
        Config.SendTarget = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        saveConfig()
    end,
})

Widgets.SendAmount = SecSend:Input({
    Name = "จำนวนเงิน",
    Default = tostring(Config.SendAmount),
    Placeholder = "เช่น 50000",
    Callback = function(text)
        local n = tonumber((tostring(text):gsub("[,%s]", "")))
        if n and n > 0 then
            Config.SendAmount = math.floor(n)
            saveConfig()
        else
            notify("KORAKIT X", "ใส่จำนวนเงินเป็นตัวเลข")
        end
    end,
})
Widgets.SendKeep = SecSend:Input({
    Name = "เก็บเงินไว้ขั้นต่ำ",
    Default = tostring(Config.SendKeep),
    Placeholder = "0",
    Callback = function(text)
        local n = tonumber((tostring(text):gsub("[,%s]", "")))
        if n and n >= 0 then
            Config.SendKeep = math.floor(n)
            saveConfig()
        end
    end,
})

do
    local busy = false
    SecSend:Button({
        Name = "ส่งเงินตอนนี้",
        Desc = "ส่งจดหมายแนบ Rain (ข้ามเซิร์ฟได้ เกมคิดค่าส่งเพิ่ม)",
        Callback = function()
            if busy then return end
            busy = true
            task.spawn(function()
                local ok, ok2, msg = pcall(sendMoney, Config.SendTarget, Config.SendAmount)
                busy = false
                notify("KORAKIT X", ok and tostring(msg) or ("ผิดพลาด: " .. tostring(ok2):sub(1, 60)), 4)
            end)
        end,
    })
end
bindToggle(SecSend, "AutoSend", "ส่งเงินอัตโนมัติ",
    "ส่งจำนวนที่ตั้งไว้ทุกครั้งที่เงินพอ (รวมค่าส่งและเงินเก็บขั้นต่ำ) เว้นอย่างน้อย 60 วิ")

local SecRecv = TabMoney:Section("RECEIVE")
bindToggle(SecRecv, "AutoTakeMail", "รับเงินจากจดหมายอัตโนมัติ",
    "ใช้กับไอดีที่รับเงิน: กดรับเงิน/ไอเทมที่แนบมาในจดหมายทุกฉบับให้")
local TradePara = SecRecv:Paragraph({ Name = "สถานะการส่ง", Desc = "-" })
task.spawn(function()
    while alive() do
        pcall(function()
            TradePara.SetTitle(string.format("ส่งไปแล้ว %d (ค่าส่ง %d) • เงินตอนนี้ %s", Status.SentTotal or 0, Status.SentFee or 0,
                tostring(LocalPlayer:GetAttribute("RaycityRain") or "-")))
            TradePara.SetDesc(Status.Trade or "-")
        end)
        task.wait(0.5)
    end
end)

-- ── 11. TAB: SETTINGS ─────────────────────────────────────────────────────────
local TabSettings = UI:Tab("SETTINGS")
UI:BuildSettings(TabSettings)

-- PERFORMANCE: the farm only needs the simulation, not the picture. Turning
-- off 3D rendering and capping FPS cuts CPU/GPU a lot; tested at 30 FPS with
-- 3D off and pickups still landed. RAM is mostly the game itself.
local SecPerf = TabSettings:Section("PERFORMANCE")
local RunServiceP = game:GetService("RunService")
local fpsStock = (getfpscap and getfpscap()) or 60
local function applyPerf()
    pcall(function() RunServiceP:Set3dRenderingEnabled(not Config.No3D) end)
    if setfpscap then
        pcall(setfpscap, Config.CapFps and math.clamp(tonumber(Config.FpsCap) or 30, 10, 240) or fpsStock)
    end
end
applyPerf()
onCleanup(function()
    pcall(function() RunServiceP:Set3dRenderingEnabled(true) end)
    if setfpscap then pcall(setfpscap, fpsStock) end
end)
bindToggle(SecPerf, "No3D", "ปิดภาพ 3D (ประหยัดสุด)",
    "จอดำแต่เกมกับฟาร์มยังทำงาน เมนูและแผงสรุปยังเห็น เหมาะตอนเปิดทิ้งไว้", function() applyPerf() end)
bindToggle(SecPerf, "CapFps", "จำกัด FPS",
    "ลด FPS เพื่อลด CPU (ต่ำกว่า 20 อาจทำให้ขับรถเพี้ยน)", function() applyPerf() end)
Widgets.FpsCap = SecPerf:Slider({
    Name = "FPS สูงสุด",
    Min = 15,
    Max = 120,
    Step = 5,
    Default = Config.FpsCap,
    Suffix = " FPS",
    Callback = function(v)
        Config.FpsCap = v
        saveConfig()
        applyPerf()
    end,
})
if not setfpscap then
    SecPerf:Paragraph({ Name = "executor นี้ไม่มี setfpscap", Desc = "ใช้ได้แค่ปิดภาพ 3D" })
end
SecPerf:Button({
    Name = "ตั้งค่าประหยัดแนะนำ",
    Desc = "ปิดภาพ 3D + จำกัด 30 FPS + ลบรถ NPC + ทะลุต้นไม้",
    Callback = function()
        Config.No3D, Config.CapFps, Config.FpsCap = true, true, 30
        Config.NoTraffic, Config.NoProps = true, true
        for _, k in ipairs({ "No3D", "CapFps", "FpsCap", "NoTraffic", "NoProps" }) do
            local w = Widgets[k]
            if w and w.Set then pcall(w.Set, w, Config[k], true) end
        end
        applyPerf()
        pcall(applyTraffic)
        pcall(applyProps)
        saveConfig()
        notify("KORAKIT X", "ตั้งค่าประหยัดแล้ว", 3)
    end,
})

local SecProfile = TabSettings:Section("CONFIG")
do
    local typedName = ""
    local selected = nil
    local NONE = "(ยังไม่มี config)"
    local function listOrNone()
        local l = profileList()
        if #l == 0 then l[1] = NONE end
        return l
    end
    local ProfilePara

    local function refreshPara()
        if ProfilePara then
            ProfilePara.SetTitle("โหลดอัตโนมัติตอนเปิด: " .. (autoloadGet() or "ไม่ได้ตั้ง"))
            ProfilePara.SetDesc("ไฟล์อยู่ที่ workspace/" .. PROFILE_DIR)
        end
    end

    -- push Config back into every widget and re-run the side effects
    local function refreshUi()
        for key, api in pairs(Widgets) do
            local v = Config[key]
            if v ~= nil and api and api.Set then
                if key == "SendAmount" or key == "SendKeep" then v = tostring(v) end
                pcall(api.Set, api, v, true)
            end
        end
        pcall(applyCruise)
        pcall(applyTraffic)
        pcall(applyProps)
        pcall(applyUploadFix)
        if not Config.AutoMission and not Config.AutoCoin then
            adStop()
            clearIn()
        end
        saveConfig()
    end

    SecProfile:Input({
        Name = "ชื่อ config",
        Placeholder = "เช่น farm-derix",
        Callback = function(text) typedName = tostring(text or "") end,
    })
    local ProfileDrop = SecProfile:Dropdown({
        Name = "config ที่บันทึกไว้",
        Options = listOrNone(),
        Default = autoloadGet() or listOrNone()[1],
        Callback = function(v) selected = (v ~= NONE) and v or nil end,
    })
    selected = (autoloadGet() and table.find(profileList(), autoloadGet())) and autoloadGet() or profileList()[1]

    local function pickName()
        local n = cleanProfileName(typedName)
        return n or selected
    end

    SecProfile:Button({
        Name = "บันทึก config",
        Desc = "บันทึกค่าทั้งหมดตอนนี้ (ใช้ชื่อที่พิมพ์ ถ้าไม่พิมพ์จะทับอันที่เลือก)",
        Callback = function()
            local ok, res = profileSave(pickName())
            if ok then
                ProfileDrop:SetOptions(listOrNone())
                ProfileDrop:Set(res, true)
                selected = res
                notify("KORAKIT X", "บันทึก config \"" .. res .. "\" แล้ว", 3)
            else
                notify("KORAKIT X", tostring(res), 3)
            end
        end,
    })
    SecProfile:Button({
        Name = "โหลด config",
        Desc = "ใช้ค่าจาก config ที่เลือก (รวมสวิตช์ทำภารกิจ/เก็บเหรียญ)",
        Callback = function()
            local data = selected and profileRead(selected)
            if not data then
                notify("KORAKIT X", "เลือก config ก่อน", 3)
                return
            end
            local n = profileApply(data)
            refreshUi()
            notify("KORAKIT X", string.format("โหลด \"%s\" แล้ว (%d ค่า)", selected, n), 3)
        end,
    })
    SecProfile:Button({
        Name = "ตั้งให้โหลดอัตโนมัติตอนเปิด",
        Desc = "เปิด hub ครั้งหน้าจะใช้ config ที่เลือกทันที",
        Callback = function()
            if not (selected and profileRead(selected)) then
                notify("KORAKIT X", "เลือก config ก่อน", 3)
                return
            end
            autoloadSet(selected)
            refreshPara()
            notify("KORAKIT X", "ตั้ง \"" .. selected .. "\" ให้โหลดอัตโนมัติแล้ว", 3)
        end,
    })
    SecProfile:Button({
        Name = "ยกเลิกโหลดอัตโนมัติ",
        Desc = "เปิดครั้งหน้าใช้ค่าล่าสุดตามปกติ",
        Callback = function()
            autoloadSet(nil)
            refreshPara()
            notify("KORAKIT X", "ยกเลิกโหลดอัตโนมัติแล้ว", 2)
        end,
    })
    do
        local armedAt = 0
        SecProfile:Button({
            Name = "ลบ config",
            Desc = "ลบ config ที่เลือก กด 2 ครั้งภายใน 3 วิ",
            Callback = function()
                if not selected then
                    notify("KORAKIT X", "เลือก config ก่อน", 3)
                    return
                end
                if os.clock() - armedAt > 3 then
                    armedAt = os.clock()
                    notify("KORAKIT X", "กดอีกครั้งเพื่อลบ \"" .. selected .. "\"", 3)
                    return
                end
                armedAt = 0
                local name = selected
                if profileDelete(name) then
                    if autoloadGet() == name then autoloadSet(nil) end
                    ProfileDrop:SetOptions(listOrNone())
                    local l = profileList()
                    selected = l[1]
                    refreshPara()
                    notify("KORAKIT X", "ลบ \"" .. name .. "\" แล้ว", 3)
                else
                    notify("KORAKIT X", "ลบไม่ได้", 3)
                end
            end,
        })
    end
    SecProfile:Button({
        Name = "รีเฟรชรายการ",
        Callback = function() ProfileDrop:SetOptions(listOrNone()) end,
    })
    ProfilePara = SecProfile:Paragraph({ Name = "-", Desc = "-" })
    refreshPara()
end

local SecSystem = TabSettings:Section("SYSTEM")
bindToggle(SecSystem, "AutoEnter", "เข้าเกมอัตโนมัติ",
    "ข้ามอนิเมชัน → เลือก Channel ที่อยู่ → กดเริ่มเกมด้วยตัวละครนี้ (ใส่ hub ไว้ใน auto-execute)")
bindToggle(SecSystem, "KeepUploading", "ส่งตำแหน่งรถแม้สลับหน้าต่าง",
    "ปิดแล้วเซิร์ฟเวอร์จะไม่รับเหรียญ/คุย NPC ตอนหน้าต่างไม่ได้อยู่ด้านหน้า", function()
        applyUploadFix()
    end)
SecSystem:Button({
    Name = "หยุดรถทันที",
    Desc = "ยกเลิกขับอัตโนมัติและปล่อยคันเร่ง",
    Callback = function()
        Config.AutoMission, Config.AutoCoin = false, false
        adStop()
        clearIn()
        notify("KORAKIT X", "หยุดรถแล้ว (ปิดภารกิจและเหรียญ)")
    end,
})

-- ── 12. PUBLIC HANDLE ─────────────────────────────────────────────────────────
_G.TwoKRaycity = {
    Config = Config,
    Status = Status,
    UI = UI,
    DriveNear = driveNear,
    AutoDriveTo = adGo,
    ApplyTraffic = applyTraffic,
    StoreNow = function() return pcall(storeStep, true) end,
    SellNow = function() return pcall(sellStep) end,
    SellAll = function() return pcall(sellAll) end,
    SendMoney = function(name, amount) return sendMoney(name, amount) end,
    Mail = Mail,
    ProfileSave = profileSave,
    ProfileList = profileList,
    ProfileRead = profileRead,
    Stop = function()
        adStop()
        clearIn()
    end,
}

-- ── 13. LIVE TEXT ─────────────────────────────────────────────────────────────
local money0 = LocalPlayer:GetAttribute("RaycityRain")
local startedAt = os.clock()
task.spawn(function()
    while alive() do
        pcall(function()
            local money = LocalPlayer:GetAttribute("RaycityRain")
            local gain = (tonumber(money) or 0) - (tonumber(money0) or 0)
            local mins = math.max((os.clock() - startedAt) / 60, 1 / 60)

            MissionPara.SetTitle("ภารกิจ: " .. (Config.AutoMission and "เปิด" or "ปิด"))
            MissionPara.SetDesc(Status.Mission)
            CoinPara.SetTitle("เก็บของ: " .. (Config.AutoCoin and "เปิด" or "ปิด"))
            CoinPara.SetDesc(Status.Coin)
            StatsPara.SetTitle(string.format("เงิน %s  (%+d • %d/นาที)", tostring(money or "-"), gain, gain / mins))
            StatsPara.SetDesc(string.format("ภารกิจ %d/%d (ไอเทม %d) • เหรียญ %d • SP %d • กล่อง %d • Lv %s",
                Status.MissionsDone, Status.MissionsDone + Status.MissionsFailed, Status.Items or 0,
                Status.Picked[0], Status.Picked[1], Status.Picked[2],
                tostring(LocalPlayer:GetAttribute("RaycityPlayerLv") or "-"))
                .. (Status.Store and (" • " .. Status.Store) or ""))

            if Config.AutoMission then
                UI:SetStatus("MISSION  //  " .. Status.MissionsDone .. " DONE")
            elseif Config.AutoCoin then
                UI:SetStatus("PICKUP  //  " .. Status.Coins .. " PICKED")
            else
                UI:SetStatus("IDLE")
            end
        end)
        task.wait(0.5)
    end
end)

-- ── 13b. MINI HUD (shown while the menu is folded) ───────────────────────────
do
    local function fmtTime(sec)
        sec = math.max(0, math.floor(sec))
        return string.format("%02d:%02d:%02d", sec // 3600, (sec % 3600) // 60, sec % 60)
    end
    local function fmtNum(n)
        n = math.floor(tonumber(n) or 0)
        local s = tostring(math.abs(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
        return (n < 0 and "-" or "") .. s
    end

    local hudGui = Instance.new("ScreenGui")
    hudGui.Name = "TwoK_RaycityMiniHud"
    hudGui.ResetOnSpawn = false
    hudGui.IgnoreGuiInset = true
    hudGui.DisplayOrder = 9998
    hudGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    -- Use one stable parent and remove any HUD left by an earlier script run.
    local hudParent
    local okParent = pcall(function() hudParent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not okParent or not hudParent then hudParent = LocalPlayer:WaitForChild("PlayerGui") end
    for _, oldHud in ipairs(hudParent:GetChildren()) do
        if oldHud.Name == "TwoK_RaycityMiniHud" then
            pcall(function() oldHud:Destroy() end)
        end
    end
    hudGui.Parent = hudParent
    onCleanup(function() hudGui:Destroy() end)

    -- ── NEON HUD (pure black, running blue light frame) ─────────────────────────────────────
    local CYAN      = Color3.fromRGB(34, 211, 255)
    local CYAN_SOFT = Color3.fromRGB(70, 170, 235)
    local GREEN     = Color3.fromRGB(63, 255, 120)
    local RED       = Color3.fromRGB(255, 96, 96)

    local panel = Instance.new("Frame")
    panel.Name = "Panel"
    panel.AnchorPoint = Vector2.new(0, 0)
    panel.Position = UDim2.new(0.5, -220, 0, 150)
    panel.Size = UDim2.fromOffset(440, 188)
    panel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    panel.BackgroundTransparency = 0
    panel.BorderSizePixel = 0
    panel.ClipsDescendants = true
    panel.Visible = true
    panel.Active = true
    panel.Parent = hudGui
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 18)

    local stroke = Instance.new("UIStroke", panel)
    stroke.Color = CYAN
    stroke.Transparency = 0.08
    stroke.Thickness = 2
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

    -- header: emblem · title · LIVE pill
    local emblem = Instance.new("TextLabel")
    emblem.Name = "Emblem"
    emblem.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    emblem.BorderSizePixel = 0
    emblem.Position = UDim2.fromOffset(14, 12)
    emblem.Size = UDim2.fromOffset(26, 26)
    emblem.Font = Enum.Font.GothamBlack
    emblem.Text = "0"
    emblem.TextSize = 15
    emblem.TextColor3 = CYAN
    emblem.ZIndex = 5
    emblem.Parent = panel
    Instance.new("UICorner", emblem).CornerRadius = UDim.new(0, 7)
    local emStroke = Instance.new("UIStroke", emblem)
    emStroke.Color = CYAN
    emStroke.Thickness = 2

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromOffset(50, 12)
    title.Size = UDim2.fromOffset(285, 26)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextTruncate = Enum.TextTruncate.AtEnd
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(255, 70, 70)
    title.Text = "⚠ ใช้สคริปต์นี้ รับความเสี่ยงโดนแบนเอง"
    title.ZIndex = 5
    title.Parent = panel

    local status = Instance.new("TextLabel")
    status.Name = "LiveStatus"
    status.AnchorPoint = Vector2.new(1, 0)
    status.Position = UDim2.new(1, -14, 0, 14)
    status.Size = UDim2.fromOffset(62, 22)
    status.BackgroundColor3 = Color3.fromRGB(4, 40, 28)
    status.BorderSizePixel = 0
    status.Font = Enum.Font.GothamBold
    status.Text = "● LIVE"
    status.TextSize = 11
    status.TextColor3 = GREEN
    status.ZIndex = 5
    status.Parent = panel
    Instance.new("UICorner", status).CornerRadius = UDim.new(1, 0)
    local stStroke = Instance.new("UIStroke", status)
    stStroke.Color = GREEN
    stStroke.Transparency = 0.45
    stStroke.Thickness = 1.2

    -- two neon stat cards
    local rows = {}
    local labels = { "SESSION TIME", "MONEY EARNED" }
    local icons  = { "⏱", "💰" }
    local values = { "00:00:00", "+0" }
    for i, name in ipairs(labels) do
        local card = Instance.new("Frame")
        card.Name = "GlassStatCard" .. i
        card.Position = UDim2.fromOffset(14 + (i - 1) * 208, 52)
        card.Size = UDim2.fromOffset(200, 122)
        card.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        card.BackgroundTransparency = 0
        card.BorderSizePixel = 0
        card.ClipsDescendants = true
        card.ZIndex = 4
        card.Parent = panel
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

        local cardStroke = Instance.new("UIStroke", card)
        cardStroke.Color = CYAN_SOFT
        cardStroke.Transparency = 0.15
        cardStroke.Thickness = 1.6

        -- icon in an outlined circle
        local ico = Instance.new("TextLabel")
        ico.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        ico.BorderSizePixel = 0
        ico.Position = UDim2.fromOffset(12, 12)
        ico.Size = UDim2.fromOffset(24, 24)
        ico.Font = Enum.Font.GothamBold
        ico.Text = icons[i]
        ico.TextSize = 14
        ico.TextColor3 = Color3.fromRGB(255, 255, 255)
        ico.ZIndex = 5
        ico.Parent = card
        Instance.new("UICorner", ico).CornerRadius = UDim.new(1, 0)
        local icoStroke = Instance.new("UIStroke", ico)
        icoStroke.Color = CYAN
        icoStroke.Transparency = 0.3
        icoStroke.Thickness = 1.2

        local key = Instance.new("TextLabel")
        key.Name = "Label"
        key.BackgroundTransparency = 1
        key.Position = UDim2.fromOffset(44, 12)
        key.Size = UDim2.new(1, -52, 0, 24)
        key.Font = Enum.Font.GothamBold
        key.TextSize = 11
        key.TextXAlignment = Enum.TextXAlignment.Left
        key.TextColor3 = Color3.fromRGB(190, 215, 240)
        key.Text = name
        key.ZIndex = 5
        key.Parent = card

        local val = Instance.new("TextLabel")
        val.Name = "Value"
        val.BackgroundTransparency = 1
        val.Position = UDim2.fromOffset(12, 46)
        val.Size = UDim2.new(1, -24, 0, 56)
        val.Font = Enum.Font.GothamBlack
        val.TextSize = 36
        val.TextScaled = false
        val.TextXAlignment = Enum.TextXAlignment.Left
        val.TextColor3 = (i == 2) and GREEN or Color3.fromRGB(255, 255, 255)
        val.Text = values[i]
        val.ZIndex = 5
        val.Parent = card
        rows[i] = val

        -- slanted corner stripes (bottom-right)
        for k = 0, 2 do
            local stripe = Instance.new("Frame")
            stripe.BorderSizePixel = 0
            stripe.BackgroundColor3 = CYAN
            stripe.BackgroundTransparency = 0.15 + k * 0.2
            stripe.AnchorPoint = Vector2.new(0.5, 0.5)
            stripe.Position = UDim2.new(1, -30 + k * 8, 1, -9)
            stripe.Size = UDim2.fromOffset(3, 13)
            stripe.Rotation = 40
            stripe.ZIndex = 5
            stripe.Parent = card
        end
    end

    -- running blue light around the panel frame and both cards
    do
        local RunService = game:GetService("RunService")
        local BASE   = Color3.fromRGB(22, 105, 175)
        local BRIGHT = Color3.fromRGB(150, 240, 255)
        local runners = {}
        for idx, target in ipairs({ panel, panel:FindFirstChild("GlassStatCard1"), panel:FindFirstChild("GlassStatCard2") }) do
            local st = target and target:FindFirstChildOfClass("UIStroke")
            if st then
                st.Color = Color3.new(1, 1, 1)
                st.Transparency = 0
                local g = Instance.new("UIGradient")
                g.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, BASE),
                    ColorSequenceKeypoint.new(0.38, BASE),
                    ColorSequenceKeypoint.new(0.5, BRIGHT),
                    ColorSequenceKeypoint.new(0.62, BASE),
                    ColorSequenceKeypoint.new(1, BASE),
                })
                g.Parent = st
                runners[#runners + 1] = { g = g, off = (idx - 1) * 60 }
            end
        end
        local runLight = true
        onCleanup(function() runLight = false end)
        task.spawn(function()
            while runLight and panel.Parent do
                local t = os.clock() * 140 -- degrees per second (raise = faster)
                for _, r in ipairs(runners) do
                    r.g.Rotation = (t + r.off) % 360
                end
                RunService.RenderStepped:Wait()
            end
        end)
    end

    -- size: UIScale driven by the grip (and the mouse wheel over the panel)
    local scale = Instance.new("UIScale")
    scale.Scale = math.clamp(tonumber(Config.HudScale) or 1, 0.6, 2.5)
    scale.Parent = panel
    local function setScale(v)
        v = math.clamp(math.floor(v * 10 + 0.5) / 10, 0.6, 2.5)
        scale.Scale = v
        Config.HudScale = v
        saveConfig()
    end

    -- invisible resize grip in the bottom-right corner
    local grip = Instance.new("TextButton")
    grip.Name = "ResizeGrip"
    grip.AnchorPoint = Vector2.new(1, 1)
    grip.Position = UDim2.new(1, 0, 1, 0)
    grip.Size = UDim2.fromOffset(18, 18)
    grip.BackgroundTransparency = 1
    grip.AutoButtonColor = false
    grip.Text = ""
    grip.ZIndex = 10
    grip.Parent = panel
    local resizing, rsStart, rsScale
    trackConn(grip.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing, rsStart, rsScale = true, input.Position, scale.Scale
        end
    end))
    trackConn(game:GetService("UserInputService").InputChanged:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - rsStart
            local base = panel.Size.X.Offset
            local s = (base * rsScale + math.max(d.X, d.Y * base / panel.Size.Y.Offset)) / base
            scale.Scale = math.clamp(s, 0.6, 2.5)
        end
    end))
    trackConn(game:GetService("UserInputService").InputEnded:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            resizing = false
            setScale(scale.Scale)
        end
    end))
    trackConn(panel.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            setScale(scale.Scale + (input.Position.Z > 0 and 0.1 or -0.1))
        end
    end))

    -- drag to move
    local UIS = game:GetService("UserInputService")
    local dragging, dragStart, startPos
    trackConn(panel.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, panel.Position
        end
    end))
    trackConn(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    trackConn(UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))

    -- live values
    task.spawn(function()
        while alive() do
            pcall(function()
                local currentMoney = tonumber(LocalPlayer:GetAttribute("RaycityRain")) or 0
                local initialMoney = tonumber(money0) or 0
                local gained = currentMoney - initialMoney
                local elapsed = os.clock() - startedAt

                panel.Visible = true
                rows[1].Text = fmtTime(elapsed)
                rows[2].Text = (gained >= 0 and "+" or "-") .. fmtNum(math.abs(gained))
                rows[2].TextColor3 = gained >= 0 and GREEN or RED
            end)
            task.wait(0.5)
        end
    end)
end

-- ── 13c. TEXT INPUT FIX ───────────────────────────────────────────────────────
-- RaycityEscGate keeps an invisible "trap" TextBox focused to swallow Esc and
-- re-captures focus whenever another box gains it, so our Input boxes could not
-- be typed in. Switch the trap off while the menu is open, back on when folded.
do
    local okGate, EscGate = pcall(function() return require(ReplicatedStorage.RaycityUi.RaycityEscGate) end)
    if okGate and type(EscGate) == "table" and EscGate.setTrapEnabled then
        local trapOff = false
        task.spawn(function()
            while alive() do
                local want = UI.Visible == true
                if want ~= trapOff or want then
                    pcall(EscGate.setTrapEnabled, not want)
                    trapOff = want
                end
                task.wait(0.3)
            end
        end)
        onCleanup(function() pcall(EscGate.setTrapEnabled, true) end)
    end
end

-- ── 14. BOOT ──────────────────────────────────────────────────────────────────
-- Start in display-only mode: keep the logo visible, never show the menu.
UI.Visible = false
container.Visible = false
notify("KORAKIT X", "Raycity RB พร้อมใช้งาน • แสดงโลโก้เท่านั้น", 4)
