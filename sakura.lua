-- Project Sakura v1.3 — Link Start Hub (final)
-- Client-side. Executor with VirtualInputManager + RunService required.
-- v1.3:
--   + AP Breaker / AP Nuke rewritten: fake attack-animation injection on local Animator
--     (replicates animation tracks to target clients; no LeftClick/CriticalClick/FeintClick remotes fired)
--   + AP Mode cycle: Anim / Key / Hybrid
--   + Animation cache: scans ReplicatedStorage, characters, and observes other Animators' AnimationPlayed
--   + Full Config tab (sliders + keybinds + cycle + reset)
--   + RightShift hide/show, L lock nearest target
--   + Input rate guard, non-yielding key sends, FPS-aware ESP
--   + Config persistence (JSON via writefile/readfile when available)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ============================================================
-- CONFIG
-- ============================================================
local Config = {
    -- Window
    BackgroundImageId = "rbxassetid://96131470907279",
    BackgroundTransparency = 0.90,
    AccentColor = Color3.fromRGB(255, 183, 197),

    -- Auto Parry
    ParryEnabled = false,
    ParryKey = Enum.KeyCode.F,
    ParryInterval = 0.035,
    ParryDistance = 22,
    ParryWindow = 0.30,

    -- Auto Faint
    FaintEnabled = false,
    FaintKey = Enum.KeyCode.R,
    FaintDelay = 0.12,

    -- Auto Dodge
    DodgeEnabled = false,
    DodgeKey = Enum.KeyCode.Q,
    DodgeThreshold = 0.28,
    DodgeCooldown = 0.55,
    DodgeAttackSpeed = 40,

    -- Auto Dodge Cancel
    DodgeCancelEnabled = false,
    DodgeCancelKey = Enum.KeyCode.Q,
    DodgeCancelWindow = 0.15,

    -- ESP
    ESPEnabled = true,
    ESPShowHealth = true,
    ESPShowLevel = true,
    ESPShowDistance = true,
    ESPShowName = true,
    ESPMaxDistance = 250,
    ESPTextColor = Color3.fromRGB(255, 255, 255),

    -- AP
    APMode = "Anim",
    APBreakerEnabled = false,
    APBreakerInterval = 0.06,
    APBreakerKey = Enum.KeyCode.F,
    APNukeEnabled = false,
    APNukeBurst = 6,
    APNukeInterval = 0.025,
    APNukeCycle = 0.8,
    APDistance = 30,
    FakeAnimWeight = 0.0,
    FakeAnimMinHold = 0.35,
    FakeAnimMaxHold = 1.5,

    -- Misc
    Debug = false,
    SafeMode = true,
    AutoSave = true,
}

-- Deep copy of defaults for reset
local DEFAULTS = {}
for k, v in pairs(Config) do DEFAULTS[k] = v end

-- ============================================================
-- STATE
-- ============================================================
local State = {
    Character = nil, HRP = nil, Humanoid = nil, Animator = nil,
    LastParry = 0, LastDodge = 0, LastFaint = 0,
    LastAPBreak = 0, LastNukeCycle = 0,
    InputCount = 0, InputWindowStart = 0,
    ESPObjects = {}, Connections = {}, Running = true,
    FPS = 60, Frames = 0,
    LockedTarget = nil,
    GUI = nil, Main = nil,
}

local CONFIG_FILE = "project_sakura_config.json"

-- ============================================================
-- UTIL
-- ============================================================
local function log(...)
    if Config.Debug then warn("[Sakura]", ...) end
end

local function now() return tick() end

-- ============================================================
-- CHARACTER
-- ============================================================
local function bindCharacter(char)
    State.Character = char
    State.HRP = char:WaitForChild("HumanoidRootPart", 5)
    State.Humanoid = char:WaitForChild("Humanoid", 5)
    State.Animator = State.Humanoid and State.Humanoid:FindFirstChildOfClass("Animator")
    if State.Humanoid and not State.Animator then
        State.Animator = Instance.new("Animator")
        State.Animator.Parent = State.Humanoid
    end
end

if LocalPlayer.Character then bindCharacter(LocalPlayer.Character) end
LocalPlayer.CharacterAdded:Connect(bindCharacter)

local function getLocalAnimator()
    if State.Animator and State.Animator.Parent then return State.Animator end
    local char = LocalPlayer.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    State.Humanoid = hum
    State.Animator = hum:FindFirstChildOfClass("Animator")
    if not State.Animator then
        State.Animator = Instance.new("Animator")
        State.Animator.Parent = hum
    end
    return State.Animator
end

-- ============================================================
-- PERSISTENCE
-- ============================================================
local function saveConfig()
    if not Config.AutoSave or not writefile then return end
    local ok, data = pcall(function()
        local out = {}
        for k, v in pairs(Config) do
            if type(v) == "EnumItem" then
                out[k] = { __enum = true, enumType = v.EnumType.Name, name = v.Name }
            elseif type(v) == "Color3" then
                out[k] = { __color = true, r = v.R, g = v.G, b = v.B }
            elseif type(v) ~= "Instance" and type(v) ~= "table" and type(v) ~= "function" then
                out[k] = v
            end
        end
        return HttpService:JSONEncode(out)
    end)
    if ok then pcall(writefile, CONFIG_FILE, data) end
end

local function loadConfig()
    if not isfile or not readfile then return end
    if not isfile(CONFIG_FILE) then return end
    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if not ok or type(decoded) ~= "table" then return end
    for k, v in pairs(decoded) do
        if type(v) == "table" and v.__enum then
            local enum = Enum[v.enumType]
            if enum then Config[k] = enum[v.name] end
        elseif type(v) == "table" and v.__color then
            Config[k] = Color3.new(v.r, v.g, v.b)
        elseif DEFAULTS[k] ~= nil then
            if type(DEFAULTS[k]) ~= "EnumItem" and type(DEFAULTS[k]) ~= "Color3" then
                Config[k] = v
            end
        end
    end
end

loadConfig()

-- ============================================================
-- INPUT RATE GUARD + KEY SEND
-- ============================================================
local function canSendInput()
    local t = now()
    if t - State.InputWindowStart > 1 then
        State.InputWindowStart = t
        State.InputCount = 0
    end
    if Config.SafeMode and State.InputCount > 25 then return false end
    State.InputCount = State.InputCount + 1
    return true
end

-- Non-yielding key send: key-down now, key-up via task.delay.
local function sendKey(key, holdTime)
    if not canSendInput() then return false end
    VirtualInputManager:SendKeyEvent(true, key, false, game)
    local ht = holdTime or 0.01
    task.delay(ht, function()
        pcall(function()
            VirtualInputManager:SendKeyEvent(false, key, false, game)
        end)
    end)
    return true
end

-- ============================================================
-- DETECTION (telegraph heuristic — Link Start)
-- ============================================================
local ATTACK_NAME_PATTERNS = {
    "deathblow", "telegraph", "parry", "attack", "slash", "swing",
    "heavy", "crit", "critical", "m1", "combo", "strike", "hit",
}

local function isTelegraphing(unit)
    if not unit or not unit.Parent then return false end

    if unit:GetAttribute("Deathblow") == true then return true end
    if unit:GetAttribute("Telegraph") == true then return true end
    if unit:GetAttribute("Parryable") == true then return true end
    if unit:GetAttribute("Attacking") == true then return true end

    local hl = unit:FindFirstChildOfClass("Highlight")
    if hl and hl.FillColor then
        local c = hl.FillColor
        if c.R > 0.35 and c.B > 0.35 and c.G < 0.40 then return true end
    end

    local hum = unit:FindFirstChildOfClass("Humanoid")
    if hum then
        local animator = hum:FindFirstChildOfClass("Animator")
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                local anim = track.Animation
                local n = (anim and anim.Name or track.Name or ""):lower()
                for _, pat in ipairs(ATTACK_NAME_PATTERNS) do
                    if n:find(pat, 1, true) then return true end
                end
            end
        end
    end
    return false
end

-- ============================================================
-- TARGET
-- ============================================================
local function findTarget(maxDist)
    if not State.HRP or not State.HRP.Parent then return nil end

    if State.LockedTarget and State.LockedTarget.Parent then
        local root = State.LockedTarget:FindFirstChild("HumanoidRootPart")
            or State.LockedTarget:FindFirstChild("Head")
        if root then
            local d = (root.Position - State.HRP.Position).Magnitude
            if d <= (maxDist or Config.ParryDistance) * 2 then
                return State.LockedTarget
            end
        end
        State.LockedTarget = nil
    end

    local best, bestDist = nil, maxDist or Config.ParryDistance
    for _, unit in ipairs(Workspace:GetChildren()) do
        if unit == State.Character then continue end
        local hum = unit:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
        if not root then continue end
        local dist = (root.Position - State.HRP.Position).Magnitude
        if dist <= bestDist and isTelegraphing(unit) then
            best, bestDist = unit, dist
        end
    end
    return best
end

local function findNearestLiving(maxDist)
    if not State.HRP or not State.HRP.Parent then return nil end
    local best, bestDist = nil, maxDist
    for _, unit in ipairs(Workspace:GetChildren()) do
        if unit == State.Character then continue end
        local hum = unit:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
        if not root then continue end
        local dist = (root.Position - State.HRP.Position).Magnitude
        if dist <= bestDist then best, bestDist = unit, dist end
    end
    return best
end

-- ============================================================
-- ACTIONS (keypress)
-- ============================================================
local function fireParry()
    local t = now()
    if t - State.LastParry < Config.ParryInterval then return end
    State.LastParry = t
    sendKey(Config.ParryKey, 0.01)
    log("parry")
end

local function fireDodge()
    local t = now()
    if t - State.LastDodge < Config.DodgeCooldown then return end
    State.LastDodge = t
    sendKey(Config.DodgeKey, 0.01)
    log("dodge")
end

local function fireFaint()
    local t = now()
    if t - State.LastFaint < 0.5 then return end
    State.LastFaint = t
    sendKey(Config.FaintKey, 0.01)
    task.delay(Config.FaintDelay, function()
        fireParry()
    end)
    log("faint->parry")
end

-- ============================================================
-- AP BREAKER — fake animation injection (Deepwoken-style)
-- ============================================================
local APBreaker = {
    CachedAnims = {},   -- { {id=string, name=string}, ... }
    Collected = {},     -- key (AnimationId) -> true
    Tracks = {},        -- [Animator] = { [AnimationId] = AnimationTrack }
    Observed = {},      -- [Animator] = true
    Folder = nil,
    Cursor = 0,
    Connections = {},
}

local AP_EXCLUDES = {
    "roll", "cancel", "crouch", "slide", "freefall", "jump", "land",
    "idle", "walk", "run", "sprint", "swim", "climb", "emote", "gesture",
    "dodge", "waterdash", "flip", "equip", "unequip", "spawn", "respawn",
}

local function apExcluded(name)
    local n = (name or ""):lower()
    for _, pat in ipairs(AP_EXCLUDES) do
        if n:find(pat, 1, true) then return true end
    end
    return false
end

local function apRegisterAnim(anim)
    if typeof(anim) ~= "Instance" or not anim:IsA("Animation") then return end
    local id = anim.AnimationId
    if not id or id == "" then return end
    if apExcluded(anim.Name) then return end
    if APBreaker.Collected[id] then return end
    APBreaker.Collected[id] = true
    table.insert(APBreaker.CachedAnims, { id = id, name = anim.Name })
    log("ap cached anim", anim.Name, id)
end

local function apObserveAnimator(animator)
    if not animator or APBreaker.Observed[animator] then return end
    APBreaker.Observed[animator] = true
    local conn = animator.AnimationPlayed:Connect(function(track)
        local anim = track and track.Animation
        if anim then apRegisterAnim(anim) end
    end)
    table.insert(APBreaker.Connections, conn)
end

local function apScanAll()
    -- 1) ReplicatedStorage (broad scan, once / infrequent)
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if d:IsA("Animation") then apRegisterAnim(d) end
    end
    -- 2) All current characters / humanoids
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char then
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("Animation") then apRegisterAnim(d) end
            end
            local hum = char:FindFirstChildOfClass("Humanoid")
            local animator = hum and hum:FindFirstChildOfClass("Animator")
            if animator then apObserveAnimator(animator) end
        end
    end
    -- 3) Workspace top-level models with Humanoid (NPCs / bosses)
    for _, obj in ipairs(Workspace:GetChildren()) do
        local hum = obj:FindFirstChildOfClass("Humanoid")
        if hum then
            local animator = hum:FindFirstChildOfClass("Animator")
            if animator then
                apObserveAnimator(animator)
                for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                    if track.Animation then apRegisterAnim(track.Animation) end
                end
            end
        end
    end
    log("ap scan complete; cached:", #APBreaker.CachedAnims)
end

local function apGetOrLoad(animator, data)
    local byA = APBreaker.Tracks[animator]
    if not byA then
        byA = {}
        APBreaker.Tracks[animator] = byA
    end
    if byA[data.id] then return byA[data.id] end

    if not APBreaker.Folder or not APBreaker.Folder.Parent then
        APBreaker.Folder = Instance.new("Folder")
        APBreaker.Folder.Name = "SakuraFakeAnims"
        APBreaker.Folder.Parent = ReplicatedStorage
    end

    local anim = Instance.new("Animation")
    anim.AnimationId = data.id
    anim.Name = data.name
    anim.Parent = APBreaker.Folder

    local ok, track = pcall(function()
        return animator:LoadAnimation(anim)
    end)
    if not ok or not track then
        log("ap load failed", data.name, track)
        return nil
    end
    byA[data.id] = track
    return track
end

function APBreaker.playFakeAttack()
    local animator = getLocalAnimator()
    if not animator then return false end

    if #APBreaker.CachedAnims == 0 then
        apScanAll()
        if #APBreaker.CachedAnims == 0 then return false end
    end

    APBreaker.Cursor = APBreaker.Cursor + 1
    if APBreaker.Cursor > #APBreaker.CachedAnims then APBreaker.Cursor = 1 end
    local data = APBreaker.CachedAnims[APBreaker.Cursor]

    local track = apGetOrLoad(animator, data)
    if not track then return false end

    pcall(function()
        track.Priority = Enum.AnimationPriority.Action4
        track.Looped = false
        track:Play(0.01, Config.FakeAnimWeight, 1)
    end)

    local hold = Config.FakeAnimMinHold
    local okLen, len = pcall(function() return track.Length end)
    if okLen and type(len) == "number" and len > 0 then
        hold = math.clamp(len, Config.FakeAnimMinHold, Config.FakeAnimMaxHold)
    end

    task.delay(hold, function()
        if track and track.IsPlaying then
            pcall(function() track:Stop(0) end)
        end
    end)

    return true
end

function APBreaker.init()
    apScanAll()
    -- Observe newly added characters
    table.insert(APBreaker.Connections, Players.PlayerAdded:Connect(function(plr)
        plr.CharacterAdded:Connect(function(char)
            local hum = char:WaitForChild("Humanoid", 5)
            local animator = hum and hum:WaitForChild("Animator", 5)
            if animator then apObserveAnimator(animator) end
        end)
    end))
    -- Periodic light rescan
    task.spawn(function()
        while State.Running do
            task.wait(6)
            if not State.Running then break end
            apScanAll()
        end
    end)
end

function APBreaker.destroy()
    for _, c in ipairs(APBreaker.Connections) do
        pcall(function() c:Disconnect() end)
    end
    APBreaker.Connections = {}
end

-- ============================================================
-- AP BREAKER / NUKE runners
-- ============================================================
local function runAPBreaker(nowT)
    if not Config.APBreakerEnabled then return end
    if nowT - State.LastAPBreak < Config.APBreakerInterval then return end
    if not findTarget(Config.APDistance) then return end
    State.LastAPBreak = nowT

    local mode = Config.APMode
    if mode == "Anim" or mode == "Hybrid" then
        APBreaker.playFakeAttack()
    end
    if mode == "Key" or mode == "Hybrid" then
        sendKey(Config.APBreakerKey, 0.008)
    end
end

local function runAPNuke(nowT)
    if not Config.APNukeEnabled then return end
    if nowT - State.LastNukeCycle < Config.APNukeCycle then return end
    if not findTarget(Config.APDistance) then return end
    State.LastNukeCycle = nowT

    task.spawn(function()
        for _ = 1, Config.APNukeBurst do
            if not Config.APNukeEnabled then break end
            if not findTarget(Config.APDistance) then break end
            local mode = Config.APMode
            if mode == "Anim" or mode == "Hybrid" then
                APBreaker.playFakeAttack()
            end
            if mode == "Key" or mode == "Hybrid" then
                sendKey(Config.APBreakerKey, 0.006)
            end
            task.wait(Config.APNukeInterval)
        end
    end)
end

-- ============================================================
-- ESP
-- ============================================================
local function createESP(unit)
    local hum = unit:FindFirstChildOfClass("Humanoid")
    local head = unit:FindFirstChild("Head") or unit:FindFirstChild("HumanoidRootPart")
    if not hum or not head then return end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "SakuraESP"
    billboard.Size = UDim2.new(0, 160, 0, 56)
    billboard.StudsOffset = Vector3.new(0, 3.2, 0)
    billboard.AlwaysOnTop = true
    billboard.Adornee = head
    billboard.Parent = head

    local container = Instance.new("Frame")
    container.Size = UDim2.new(1, 0, 1, 0)
    container.BackgroundTransparency = 1
    container.Parent = billboard

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0.28, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = Config.ESPShowName and unit.Name or ""
    nameLabel.TextColor3 = Config.ESPTextColor
    nameLabel.TextStrokeTransparency = 0.6
    nameLabel.TextScaled = true
    nameLabel.Font = Enum.Font.GothamMedium
    nameLabel.Parent = container

    local levelLabel = Instance.new("TextLabel")
    levelLabel.Size = UDim2.new(1, 0, 0.22, 0)
    levelLabel.Position = UDim2.new(0, 0, 0.28, 0)
    levelLabel.BackgroundTransparency = 1
    levelLabel.Text = ""
    levelLabel.TextColor3 = Color3.fromRGB(255, 220, 230)
    levelLabel.TextStrokeTransparency = 0.6
    levelLabel.TextScaled = true
    levelLabel.Font = Enum.Font.Gotham
    levelLabel.Parent = container

    local distLabel = Instance.new("TextLabel")
    distLabel.Size = UDim2.new(1, 0, 0.20, 0)
    distLabel.Position = UDim2.new(0, 0, 0.50, 0)
    distLabel.BackgroundTransparency = 1
    distLabel.Text = ""
    distLabel.TextColor3 = Color3.fromRGB(200, 200, 210)
    distLabel.TextStrokeTransparency = 0.6
    distLabel.TextScaled = true
    distLabel.Font = Enum.Font.Gotham
    distLabel.Parent = container

    local barBg = Instance.new("Frame")
    barBg.Size = UDim2.new(0.9, 0, 0.14, 0)
    barBg.Position = UDim2.new(0.05, 0, 0.78, 0)
    barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
    barBg.BorderSizePixel = 0
    barBg.Parent = container

    local barFill = Instance.new("Frame")
    barFill.Size = UDim2.new(1, 0, 1, 0)
    barFill.BackgroundColor3 = Config.AccentColor
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 3)
    corner.Parent = barBg

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 3)
    fillCorner.Parent = barFill

    local highlight = Instance.new("Highlight")
    highlight.Name = "SakuraHighlight"
    highlight.FillColor = Config.AccentColor
    highlight.FillTransparency = 0.75
    highlight.OutlineColor = Config.AccentColor
    highlight.OutlineTransparency = 0.2
    highlight.Parent = unit

    return {
        billboard = billboard, highlight = highlight,
        nameLabel = nameLabel, levelLabel = levelLabel,
        distLabel = distLabel, barFill = barFill, barBg = barBg,
        unit = unit,
    }
end

local function updateESP(esp)
    local unit = esp.unit
    if not unit or not unit.Parent then return end
    local hum = unit:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    if Config.ESPShowHealth and esp.barFill then
        local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        esp.barFill.Size = UDim2.new(pct, 0, 1, 0)
    end
    if Config.ESPShowLevel and esp.levelLabel then
        local lvl = unit:GetAttribute("Level") or unit:GetAttribute("Lvl") or "?"
        esp.levelLabel.Text = "Lv. " .. tostring(lvl)
    end
    if Config.ESPShowDistance and esp.distLabel and State.HRP then
        local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
        if root then
            local d = (root.Position - State.HRP.Position).Magnitude
            esp.distLabel.Text = string.format("%.0fm", d)
        end
    end
    if esp.highlight then
        esp.highlight.OutlineColor = (State.LockedTarget == unit)
            and Color3.fromRGB(255, 80, 80) or Config.AccentColor
    end
end

local function removeESP(unit)
    local esp = State.ESPObjects[unit]
    if not esp then return end
    if esp.billboard then esp.billboard:Destroy() end
    if esp.highlight then esp.highlight:Destroy() end
    State.ESPObjects[unit] = nil
end

local function refreshESP()
    if not Config.ESPEnabled then
        for unit in pairs(State.ESPObjects) do removeESP(unit) end
        return
    end
    for unit in pairs(State.ESPObjects) do
        if not unit.Parent then removeESP(unit) end
    end
    if not State.HRP then return end
    for _, unit in ipairs(Workspace:GetChildren()) do
        if unit == State.Character then continue end
        local hum = unit:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
        if not root then continue end
        local dist = (root.Position - State.HRP.Position).Magnitude
        if dist > Config.ESPMaxDistance then
            if State.ESPObjects[unit] then removeESP(unit) end
            continue
        end
        if not State.ESPObjects[unit] then
            State.ESPObjects[unit] = createESP(unit)
        else
            updateESP(State.ESPObjects[unit])
        end
    end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
local heartbeat = RunService.Heartbeat:Connect(function(dt)
    if not State.Running then return end
    if not State.HRP or not State.HRP.Parent then return end

    if dt and dt > 0 then
        local inst = 1 / dt
        State.FPS = State.FPS * 0.9 + inst * 0.1
    end

    local t = now()
    local target = findTarget(Config.ParryDistance)

    if Config.ParryEnabled and target then fireParry() end
    if Config.FaintEnabled and target then fireFaint() end

    if Config.DodgeEnabled and target then
        local root = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Head")
        if root then
            local dist = (root.Position - State.HRP.Position).Magnitude
            local eta = dist / math.max(Config.DodgeAttackSpeed, 1)
            if eta <= Config.DodgeThreshold then fireDodge() end
        end
    end

    if Config.DodgeCancelEnabled then
        if t - State.LastDodge < Config.DodgeCancelWindow then
            sendKey(Config.DodgeCancelKey, 0.008)
        end
    end

    runAPBreaker(t)
    runAPNuke(t)

    if Config.ESPEnabled then
        State.Frames = State.Frames + 1
        local stride = 1
        if State.FPS < 30 then stride = 4
        elseif State.FPS < 50 then stride = 2 end
        if State.Frames >= stride then
            State.Frames = 0
            refreshESP()
        end
    end
end)
table.insert(State.Connections, heartbeat)

-- ============================================================
-- NOTIFICATIONS
-- ============================================================
local notificationGui
local function notify(text, duration)
    if not notificationGui then
        notificationGui = Instance.new("ScreenGui")
        notificationGui.Name = "SakuraToasts"
        notificationGui.ResetOnSpawn = false
        notificationGui.Parent = PlayerGui
    end

    local existing = #notificationGui:GetChildren()
    local toast = Instance.new("Frame")
    toast.Size = UDim2.new(0, 280, 0, 44)
    toast.Position = UDim2.new(1, -300, 0, 20 + existing * 50)
    toast.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    toast.BackgroundTransparency = 0.1
    toast.BorderSizePixel = 0
    toast.Parent = notificationGui

    local tc = Instance.new("UICorner")
    tc.CornerRadius = UDim.new(0, 10)
    tc.Parent = toast

    local stroke = Instance.new("UIStroke")
    stroke.Color = Config.AccentColor
    stroke.Transparency = 0.6
    stroke.Parent = toast

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 1, 0)
    label.Position = UDim2.new(0, 14, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(230, 230, 240)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = toast

    task.delay(duration or 2.5, function()
        local tween = TweenService:Create(toast, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
        tween:Play()
        tween.Completed:Connect(function() toast:Destroy() end)
    end)
end

-- ============================================================
-- GUI
-- ============================================================
local uiRefreshers = {}

local function buildGUI()
    local screen = Instance.new("ScreenGui")
    screen.Name = "ProjectSakura"
    screen.ResetOnSpawn = false
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.Parent = PlayerGui
    State.GUI = screen

    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new(0, 580, 0, 520)
    main.Position = UDim2.new(0.5, -290, 0.5, -260)
    main.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    main.BackgroundTransparency = 0.06
    main.BorderSizePixel = 0
    main.Active = true
    main.Parent = screen
    State.Main = main

    local mainCorner = Instance.new("UICorner")
    mainCorner.CornerRadius = UDim.new(0, 14)
    mainCorner.Parent = main

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = Config.AccentColor
    mainStroke.Transparency = 0.75
    mainStroke.Thickness = 1
    mainStroke.Parent = main

    local bgImage = Instance.new("ImageLabel")
    bgImage.Name = "SakuraBG"
    bgImage.Size = UDim2.new(1, 0, 1, 0)
    bgImage.BackgroundTransparency = 1
    bgImage.Image = Config.BackgroundImageId
    bgImage.ImageColor3 = Config.AccentColor
    bgImage.ImageTransparency = Config.BackgroundTransparency
    bgImage.ScaleType = Enum.ScaleType.Crop
    bgImage.ZIndex = 0
    bgImage.Parent = main

    local bgCorner = Instance.new("UICorner")
    bgCorner.CornerRadius = UDim.new(0, 14)
    bgCorner.Parent = bgImage

    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 44)
    titleBar.BackgroundTransparency = 1
    titleBar.ZIndex = 2
    titleBar.Parent = main

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 220, 1, 0)
    title.Position = UDim2.new(0, 84, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = "Project Sakura"
    title.TextColor3 = Color3.fromRGB(255, 210, 220)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.ZIndex = 3
    title.Parent = titleBar

    local versionLabel = Instance.new("TextLabel")
    versionLabel.Size = UDim2.new(0, 80, 0, 20)
    versionLabel.Position = UDim2.new(1, -100, 0.5, -10)
    versionLabel.BackgroundTransparency = 1
    versionLabel.Text = "v1.3"
    versionLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
    versionLabel.TextXAlignment = Enum.TextXAlignment.Right
    versionLabel.Font = Enum.Font.Gotham
    versionLabel.TextSize = 11
    versionLabel.ZIndex = 3
    versionLabel.Parent = titleBar

    local function makeDot(pos, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 14, 0, 14)
        b.Position = UDim2.new(0, pos, 0.5, -7)
        b.BackgroundColor3 = color
        b.Text = ""
        b.AutoButtonColor = false
        b.ZIndex = 3
        b.Parent = titleBar
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = b
        return b
    end
    local closeBtn = makeDot(18, Color3.fromRGB(255, 95, 86))
    local minBtn   = makeDot(38, Color3.fromRGB(255, 189, 46))
    local maxBtn   = makeDot(58, Color3.fromRGB(39, 201, 63))

    -- Custom window drag
    local draggingWindow = false
    local dragStart = nil
    local startPos = nil
    titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingWindow = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    draggingWindow = false
                end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if draggingWindow and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)

    local tabBar = Instance.new("Frame")
    tabBar.Size = UDim2.new(1, -36, 0, 34)
    tabBar.Position = UDim2.new(0, 18, 0, 50)
    tabBar.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
    tabBar.BackgroundTransparency = 0.3
    tabBar.BorderSizePixel = 0
    tabBar.ZIndex = 2
    tabBar.Parent = main
    local tabCorner = Instance.new("UICorner"); tabCorner.CornerRadius = UDim.new(0, 10); tabCorner.Parent = tabBar

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.FillDirection = Enum.FillDirection.Horizontal
    tabLayout.Padding = UDim.new(0, 6)
    tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.Parent = tabBar

    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -36, 1, -100)
    contentArea.Position = UDim2.new(0, 18, 0, 92)
    contentArea.BackgroundTransparency = 1
    contentArea.ZIndex = 2
    contentArea.Parent = main

    local pages = {}
    local tabs = {"Combat", "ESP", "AP", "Config"}

    for i, tabName in ipairs(tabs) do
        local page = Instance.new("ScrollingFrame")
        page.Name = tabName
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = Config.AccentColor
        page.ScrollBarImageTransparency = 0.4
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.Visible = (i == 1)
        page.ZIndex = 2
        page.Parent = contentArea
        pages[tabName] = page

        local tabBtn = Instance.new("TextButton")
        tabBtn.Size = UDim2.new(0, 96, 0, 26)
        tabBtn.BackgroundColor3 = (i == 1) and Config.AccentColor or Color3.fromRGB(48, 48, 58)
        tabBtn.BackgroundTransparency = 0.15
        tabBtn.Text = tabName
        tabBtn.TextColor3 = (i == 1) and Color3.fromRGB(28, 28, 34) or Color3.fromRGB(220, 220, 230)
        tabBtn.Font = Enum.Font.GothamMedium
        tabBtn.TextSize = 12
        tabBtn.AutoButtonColor = false
        tabBtn.ZIndex = 3
        tabBtn.Parent = tabBar
        local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 8); tc.Parent = tabBtn

        tabBtn.MouseButton1Click:Connect(function()
            for name, p in pairs(pages) do p.Visible = (name == tabName) end
            for _, btn in ipairs(tabBar:GetChildren()) do
                if btn:IsA("TextButton") then
                    btn.BackgroundColor3 = Color3.fromRGB(48, 48, 58)
                    btn.TextColor3 = Color3.fromRGB(220, 220, 230)
                end
            end
            tabBtn.BackgroundColor3 = Config.AccentColor
            tabBtn.TextColor3 = Color3.fromRGB(28, 28, 34)
        end)
    end

    local rowIndex = {}
    local function nextY(pageName)
        rowIndex[pageName] = (rowIndex[pageName] or 0) + 40
        return rowIndex[pageName] - 40
    end

    local function makeToggle(page, label, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 34)
        row.Position = UDim2.new(0, 0, 0, nextY(page.Name))
        row.BackgroundTransparency = 1
        row.Parent = page

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.7, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local toggle = Instance.new("TextButton")
        toggle.Size = UDim2.new(0, 44, 0, 22)
        toggle.Position = UDim2.new(1, -44, 0.5, -11)
        toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(60, 60, 70)
        toggle.Text = ""
        toggle.AutoButtonColor = false
        toggle.Parent = row
        local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(1, 0); tc.Parent = toggle

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 18, 0, 18)
        knob.Position = Config[key] and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.Parent = toggle
        local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

        local function refresh()
            toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(60, 60, 70)
            knob.Position = Config[key] and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        end
        table.insert(uiRefreshers, refresh)

        toggle.MouseButton1Click:Connect(function()
            Config[key] = not Config[key]
            refresh()
            saveConfig()
        end)
    end

    local function makeSlider(page, label, key, minV, maxV, step, fmt)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 44)
        row.Position = UDim2.new(0, 0, 0, nextY(page.Name))
        row.BackgroundTransparency = 1
        row.Parent = page

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.5, 0, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 12
        lbl.Parent = row

        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(0.5, 0, 0, 18)
        valLabel.Position = UDim2.new(0.5, 0, 0, 0)
        valLabel.BackgroundTransparency = 1
        valLabel.Text = (fmt or tostring)(Config[key])
        valLabel.TextColor3 = Config.AccentColor
        valLabel.TextXAlignment = Enum.TextXAlignment.Right
        valLabel.Font = Enum.Font.GothamMedium
        valLabel.TextSize = 12
        valLabel.Parent = row

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, 0, 0, 6)
        track.Position = UDim2.new(0, 0, 0, 26)
        track.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        track.BorderSizePixel = 0
        track.Parent = row
        local trc = Instance.new("UICorner"); trc.CornerRadius = UDim.new(1, 0); trc.Parent = track

        local fill = Instance.new("Frame")
        local pct = (Config[key] - minV) / (maxV - minV)
        fill.Size = UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = Config.AccentColor
        fill.BorderSizePixel = 0
        fill.Parent = track
        local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(1, 0); fc.Parent = fill

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 44)
        btn.Position = UDim2.new(0, 0, 0, 0)
        btn.BackgroundTransparency = 1
        btn.Text = ""
        btn.ZIndex = 5
        btn.Parent = row

        local function refresh()
            local rel = math.clamp((Config[key] - minV) / (maxV - minV), 0, 1)
            fill.Size = UDim2.new(rel, 0, 1, 0)
            valLabel.Text = (fmt or tostring)(Config[key])
        end
        table.insert(uiRefreshers, refresh)

        local dragging = false
        local function updateFromX(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            local val = minV + (maxV - minV) * rel
            if step then val = math.floor(val / step + 0.5) * step end
            Config[key] = val
            refresh()
        end

        btn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                updateFromX(input.Position.X)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                updateFromX(input.Position.X)
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                saveConfig()
            end
        end)
    end

    local function makeKeybind(page, label, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 34)
        row.Position = UDim2.new(0, 0, 0, nextY(page.Name))
        row.BackgroundTransparency = 1
        row.Parent = page

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 130, 0, 24)
        btn.Position = UDim2.new(1, -130, 0.5, -12)
        btn.BackgroundColor3 = Color3.fromRGB(48, 48, 58)
        btn.BackgroundTransparency = 0.2
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = btn

        local function refresh()
            btn.Text = Config[key].Name
        end
        table.insert(uiRefreshers, refresh)

        btn.MouseButton1Click:Connect(function()
            btn.Text = "..."
            local conn
            conn = UserInputService.InputBegan:Connect(function(input, gp)
                if gp then return end
                if input.UserInputType == Enum.UserInputType.Keyboard then
                    Config[key] = input.KeyCode
                    refresh()
                    conn:Disconnect()
                    saveConfig()
                end
            end)
        end)
    end

    local function makeCycle(page, label, key, options)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 34)
        row.Position = UDim2.new(0, 0, 0, nextY(page.Name))
        row.BackgroundTransparency = 1
        row.Parent = page

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 130, 0, 24)
        btn.Position = UDim2.new(1, -130, 0.5, -12)
        btn.BackgroundColor3 = Color3.fromRGB(48, 48, 58)
        btn.BackgroundTransparency = 0.2
        btn.Text = tostring(Config[key])
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = btn

        local function refresh()
            btn.Text = tostring(Config[key])
        end
        table.insert(uiRefreshers, refresh)

        btn.MouseButton1Click:Connect(function()
            local cur = Config[key]
            local idx = table.find(options, cur) or 0
            idx = (idx % #options) + 1
            Config[key] = options[idx]
            refresh()
            saveConfig()
        end)
    end

    -- Combat page
    local combatPage = pages["Combat"]
    makeToggle(combatPage, "Auto Parry", "ParryEnabled")
    makeSlider(combatPage, "Parry Interval", "ParryInterval", 0.01, 0.2, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(combatPage, "Parry Distance", "ParryDistance", 5, 60, 1, function(v) return string.format("%.0f", v) end)
    makeToggle(combatPage, "Auto Faint → Parry", "FaintEnabled")
    makeSlider(combatPage, "Faint Delay", "FaintDelay", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)
    makeToggle(combatPage, "Auto Dodge", "DodgeEnabled")
    makeSlider(combatPage, "Dodge Threshold", "DodgeThreshold", 0.05, 1, 0.01, function(v) return string.format("%.2fs", v) end)
    makeSlider(combatPage, "Dodge Cooldown", "DodgeCooldown", 0.1, 2, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(combatPage, "Dodge Attack Speed", "DodgeAttackSpeed", 10, 100, 5, function(v) return string.format("%.0f", v) end)
    makeToggle(combatPage, "Auto Dodge Cancel", "DodgeCancelEnabled")
    makeSlider(combatPage, "Dodge Cancel Window", "DodgeCancelWindow", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)

    -- ESP page
    local espPage = pages["ESP"]
    makeToggle(espPage, "ESP Enabled", "ESPEnabled")
    makeToggle(espPage, "Show Name", "ESPShowName")
    makeToggle(espPage, "Show Health", "ESPShowHealth")
    makeToggle(espPage, "Show Level", "ESPShowLevel")
    makeToggle(espPage, "Show Distance", "ESPShowDistance")
    makeSlider(espPage, "ESP Max Distance", "ESPMaxDistance", 50, 1000, 10, function(v) return string.format("%.0fm", v) end)

    -- AP page
    local apPage = pages["AP"]
    makeCycle(apPage, "AP Mode", "APMode", {"Anim", "Key", "Hybrid"})
    makeToggle(apPage, "AP Breaker", "APBreakerEnabled")
    makeSlider(apPage, "Breaker Interval", "APBreakerInterval", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)
    makeToggle(apPage, "AP Nuke (Burst)", "APNukeEnabled")
    makeSlider(apPage, "Nuke Burst", "APNukeBurst", 1, 20, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(apPage, "Nuke Interval", "APNukeInterval", 0.01, 0.2, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(apPage, "Nuke Cycle", "APNukeCycle", 0.2, 3, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(apPage, "AP Distance", "APDistance", 5, 80, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(apPage, "Fake Anim Weight", "FakeAnimWeight", 0, 0.5, 0.01, function(v) return string.format("%.2f", v) end)
    makeSlider(apPage, "Fake Anim Min Hold", "FakeAnimMinHold", 0.1, 1, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(apPage, "Fake Anim Max Hold", "FakeAnimMaxHold", 0.3, 3, 0.1, function(v) return string.format("%.2fs", v) end)

    -- Config page
    local configPage = pages["Config"]
    makeKeybind(configPage, "Parry Key", "ParryKey")
    makeKeybind(configPage, "Faint Key", "FaintKey")
    makeKeybind(configPage, "Dodge Key", "DodgeKey")
    makeKeybind(configPage, "Dodge Cancel Key", "DodgeCancelKey")
    makeKeybind(configPage, "AP Breaker Key", "APBreakerKey")
    makeToggle(configPage, "Safe Mode (input rate cap)", "SafeMode")
    makeToggle(configPage, "Auto Save Config", "AutoSave")
    makeToggle(configPage, "Debug Logging", "Debug")

    -- Reset button
    local resetRow = Instance.new("Frame")
    resetRow.Size = UDim2.new(1, 0, 0, 40)
    resetRow.Position = UDim2.new(0, 0, 0, nextY(configPage.Name))
    resetRow.BackgroundTransparency = 1
    resetRow.Parent = configPage

    local resetBtn = Instance.new("TextButton")
    resetBtn.Size = UDim2.new(0, 160, 0, 28)
    resetBtn.Position = UDim2.new(0.5, -80, 0.5, -14)
    resetBtn.BackgroundColor3 = Color3.fromRGB(255, 95, 86)
    resetBtn.BackgroundTransparency = 0.25
    resetBtn.Text = "Reset Config"
    resetBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    resetBtn.Font = Enum.Font.GothamMedium
    resetBtn.TextSize = 12
    resetBtn.AutoButtonColor = false
    resetBtn.Parent = resetRow
    local rbc = Instance.new("UICorner"); rbc.CornerRadius = UDim.new(0, 8); rbc.Parent = resetBtn

    resetBtn.MouseButton1Click:Connect(function()
        for k, v in pairs(DEFAULTS) do Config[k] = v end
        for _, fn in ipairs(uiRefreshers) do
            pcall(fn)
        end
        saveConfig()
        notify("Config reset to defaults.")
    end)

    -- Size canvases
    for name, page in pairs(pages) do
        local h = (rowIndex[name] or 0) + 30
        page.CanvasSize = UDim2.new(0, 0, 0, h)
    end

    -- Title bar buttons
    closeBtn.MouseButton1Click:Connect(function()
        main.Visible = not main.Visible
    end)

    minBtn.MouseButton1Click:Connect(function()
        main.Size = UDim2.new(0, 580, 0, 44)
    end)

    maxBtn.MouseButton1Click:Connect(function()
        main.Size = UDim2.new(0, 580, 0, 520)
    end)

    return screen
end

local gui = buildGUI()

-- ============================================================
-- HOTKEYS
-- ============================================================
local hotkeyConn = UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        if State.Main then
            State.Main.Visible = not State.Main.Visible
        end
    elseif input.KeyCode == Enum.KeyCode.L then
        local nearest = findNearestLiving(Config.Par​ryDistance * 2)
        if nearest then
            State.LockedTarget = (State.LockedTarget == nearest) and nil or nearest
            notify(State.LockedTarget and ("Locked: " .. nearest.Name) or "Unlocked.")
        end
    end
end)
table.insert(State.Connections, hotkeyConn)

-- ============================================================
-- CLEANUP
-- ============================================================
local function cleanup()
    State.Running = false
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    State.Connections = {}
    APBreaker.destroy()
    for unit in pairs(State.ESPObjects) do
        removeESP(unit)
    end
    if gui then gui:Destroy() end
    if notificationGui then notificationGui:Destroy() end
end

-- ============================================================
-- INIT + EXPOSE
-- ============================================================
APBreaker.init()

_G.ProjectSakura = {
    Config = Config,
    State = State,
    Cleanup = cleanup,
    Notify = notify,
    APBreaker = APBreaker,
    FireParry = fireParry,
    FireDodge = fireDodge,
    FireFaint = fireFaint,
}

notify("Project Sakura v1.3 loaded. RightShift = hide, L = lock.")
print("[Project Sakura] loaded. GUI ready.")
