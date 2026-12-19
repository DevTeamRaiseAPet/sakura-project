-- Project Sakura v1.4 — Link Start Hub
-- Reworked GUI (sidebar, cards, proper background), auto-parry now covers mobs/dummies.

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
    BackgroundImageId = "rbxassetid://96131470907279",
    BackgroundTransparency = 0.55,
    AccentColor = Color3.fromRGB(255, 183, 197),

    ParryEnabled = false,
    ParryKey = Enum.KeyCode.F,
    ParryInterval = 0.04,
    ParryDistance = 22,
    ParryWindow = 0.30,
    ParryReactWindow = 0.65,
    ParryMobs = true,
    ParryAggressive = false,

    FaintEnabled = false,
    FaintKey = Enum.KeyCode.R,
    FaintDelay = 0.12,

    DodgeEnabled = false,
    DodgeKey = Enum.KeyCode.Q,
    DodgeThreshold = 0.28,
    DodgeCooldown = 0.55,
    DodgeAttackSpeed = 40,

    DodgeCancelEnabled = false,
    DodgeCancelKey = Enum.KeyCode.Q,
    DodgeCancelWindow = 0.15,

    ESPEnabled = true,
    ESPShowHealth = true,
    ESPShowLevel = true,
    ESPShowDistance = true,
    ESPShowName = true,
    ESPMaxDistance = 250,
    ESPTextColor = Color3.fromRGB(255, 255, 255),

    APMode = "Anim",
    APBreakerEnabled = false,
    APBreakerInterval = 0.06,
    APBreakerKey = Enum.KeyCode.F,
    APNukeEnabled = false,
    APNukeBurst = 6,
    APNukeInterval = 0.025,
    APNukeCycle = 0.8,
    APDistance = 30,
    FakeAnimWeight = 0.02,
    FakeAnimMinHold = 0.35,
    FakeAnimMaxHold = 1.5,

    Debug = false,
    SafeMode = true,
    AutoSave = true,
}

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

local UnitCache = { list = {}, lastScan = 0 }
local UnitObservers = {}
local UnitAttackTime = {}

local CONFIG_FILE = "project_sakura_config.json"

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
-- INPUT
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
-- UNIT SCAN (players + mobs/dummies recursively)
-- ============================================================
local UNIT_ANIM_EXCLUDES = {
    "roll", "cancel", "crouch", "slide", "freefall", "jump", "land",
    "idle", "walk", "run", "sprint", "swim", "climb", "emote", "gesture",
    "dodge", "waterdash", "flip", "equip", "unequip", "spawn", "respawn",
}

local ATTACK_NAME_PATTERNS = {
    "deathblow", "telegraph", "parry", "attack", "slash", "swing",
    "heavy", "crit", "critical", "m1", "combo", "strike", "hit", "punch", "kick", "skill",
}

local function animNameExcluded(name)
    local n = (name or ""):lower()
    for _, pat in ipairs(UNIT_ANIM_EXCLUDES) do
        if n:find(pat, 1, true) then return true end
    end
    return false
end

local function observeUnit(model, hum)
    if UnitObservers[model] then return end
    local animator = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
    if not animator then return end
    local conn = animator.AnimationPlayed:Connect(function(track)
        local anim = track and track.Animation
        local name = (anim and anim.Name) or (track and track.Name) or ""
        if name == "" then return end
        if animNameExcluded(name) then return end
        UnitAttackTime[model] = now()
    end)
    UnitObservers[model] = conn
end

local function scanRecursive(container, out, depth)
    if depth > 8 then return end
    for _, child in ipairs(container:GetChildren()) do
        if child:IsA("Model") then
            local hum = child:FindFirstChildOfClass("Humanoid")
            if hum then
                out[child] = hum
            else
                scanRecursive(child, out, depth + 1)
            end
        elseif child:IsA("Folder") then
            scanRecursive(child, out, depth + 1)
        end
    end
end

local function refreshUnits()
    local found = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char and char ~= State.Character then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then found[char] = hum end
        end
    end
    scanRecursive(Workspace, found, 0)
    if State.Character then found[State.Character] = nil end
    UnitCache.list = found
    UnitCache.lastScan = now()
    for model, hum in pairs(found) do
        observeUnit(model, hum)
    end
end

refreshUnits()

-- ============================================================
-- DETECTION
-- ============================================================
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

    local at = UnitAttackTime[unit]
    if at and (now() - at) <= Config.ParryReactWindow then
        return true
    end

    local hum = unit:FindFirstChildOfClass("Humanoid")
    if hum then
        local animator = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
        local tracks = nil
        if animator then
            local ok, res = pcall(function() return animator:GetPlayingAnimationTracks() end)
            if ok then tracks = res end
        end
        if not tracks and hum.GetPlayingAnimationTracks then
            local ok, res = pcall(function() return hum:GetPlayingAnimationTracks() end)
            if ok then tracks = res end
        end
        if tracks then
            for _, track in ipairs(tracks) do
                local anim = track.Animation
                local n = ((anim and anim.Name) or track.Name or ""):lower()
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
    local maxD = maxDist or Config.ParryDistance

    if State.LockedTarget and State.LockedTarget.Parent then
        local root = State.LockedTarget:FindFirstChild("HumanoidRootPart")
            or State.LockedTarget:FindFirstChild("Head")
        if root then
            local d = (root.Position - State.HRP.Position).Magnitude
            if d <= maxD * 2 then return State.LockedTarget end
        end
        State.LockedTarget = nil
    end

    local best, bestDist = nil, maxD
    for unit in pairs(UnitCache.list) do
        if unit.Parent then
            local hum = unit:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
                if root then
                    local dist = (root.Position - State.HRP.Position).Magnitude
                    if dist <= bestDist then
                        if isTelegraphing(unit) or Config.ParryAggressive then
                            best, bestDist = unit, dist
                        end
                    end
                end
            end
        end
    end
    return best
end

local function findNearestLiving(maxDist)
    if not State.HRP or not State.HRP.Parent then return nil end
    local best, bestDist = nil, maxDist
    for unit in pairs(UnitCache.list) do
        if unit.Parent then
            local hum = unit:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
                if root then
                    local dist = (root.Position - State.HRP.Position).Magnitude
                    if dist <= bestDist then best, bestDist = unit, dist end
                end
            end
        end
    end
    return best
end

-- ============================================================
-- ACTIONS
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
    task.delay(Config.FaintDelay, function() fireParry() end)
    log("faint->parry")
end

-- ============================================================
-- AP BREAKER (fake animation injection)
-- ============================================================
local APBreaker = {
    CachedAnims = {}, Collected = {}, Tracks = {}, Observed = {},
    Folder = nil, Cursor = 0, Connections = {},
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
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if d:IsA("Animation") then apRegisterAnim(d) end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char then
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("Animation") then apRegisterAnim(d) end
            end
            local hum = char:FindFirstChildOfClass("Humanoid")
            local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator"))
            if animator then apObserveAnimator(animator) end
        end
    end
    for unit, hum in pairs(UnitCache.list) do
        local animator = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
        if animator then
            apObserveAnimator(animator)
            local ok, tracks = pcall(function() return animator:GetPlayingAnimationTracks() end)
            if ok and tracks then
                for _, track in ipairs(tracks) do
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

    local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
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
    table.insert(APBreaker.Connections, Players.PlayerAdded:Connect(function(plr)
        plr.CharacterAdded:Connect(function(char)
            local hum = char:WaitForChild("Humanoid", 5)
            local animator = hum and (hum:WaitForChild("Animator", 5))
            if animator then apObserveAnimator(animator) end
        end)
    end))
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

local function runAPBreaker(nowT)
    if not Config.APBreakerEnabled then return end
    if nowT - State.LastAPBreak < Config.APBreakerInterval then return end
    if not findTarget(Config.APDistance) then return end
    State.LastAPBreak = nowT
    local mode = Config.APMode
    if mode == "Anim" or mode == "Hybrid" then APBreaker.playFakeAttack() end
    if mode == "Key" or mode == "Hybrid" then sendKey(Config.APBreakerKey, 0.008) end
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
            if mode == "Anim" or mode == "Hybrid" then APBreaker.playFakeAttack() end
            if mode == "Key" or mode == "Hybrid" then sendKey(Config.APBreakerKey, 0.006) end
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

    local click = Instance.new("TextButton")
    click.Size = UDim2.new(1, 0, 1, 0)
    click.BackgroundTransparency = 1
    click.Text = ""
    click.Parent = container
    click.MouseButton1Click:Connect(function()
        State.LockedTarget = (State.LockedTarget == unit) and nil or unit
    end)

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
    for unit in pairs(UnitCache.list) do
        if unit.Parent and unit ~= State.Character then
            local hum = unit:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
                if root then
                    local dist = (root.Position - State.HRP.Position).Magnitude
                    if dist > Config.ESPMaxDistance then
                        if State.ESPObjects[unit] then removeESP(unit) end
                    elseif not State.ESPObjects[unit] then
                        State.ESPObjects[unit] = createESP(unit)
                    else
                        updateESP(State.ESPObjects[unit])
                    end
                end
            elseif State.ESPObjects[unit] then
                removeESP(unit)
            end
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
    if t - UnitCache.lastScan >= 0.4 then
        refreshUnits()
    end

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
-- GUI (reworked)
-- ============================================================
local uiRefreshers = {}

local function addCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = parent
end

local function addStroke(parent, color, transparency, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Transparency = transparency
    s.Thickness = thickness or 1
    s.Parent = parent
end

local function makeHover(btn, normalColor, hoverColor)
    btn.BackgroundColor3 = normalColor
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = hoverColor }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = normalColor }):Play()
    end)
end

local function buildGUI()
    local screen = Instance.new("ScreenGui")
    screen.Name = "ProjectSakura"
    screen.ResetOnSpawn = false
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.Parent = PlayerGui
    State.GUI = screen

    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new(0, 700, 0, 560)
    main.Position = UDim2.new(0.5, -350, 0.5, -280)
    main.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
    main.BackgroundTransparency = 0.08
    main.BorderSizePixel = 0
    main.Active = true
    main.Parent = screen
    State.Main = main
    addCorner(main, 16)
    addStroke(main, Config.AccentColor, 0.7, 1)

    -- Background image (visible, untinted)
    local bgImage = Instance.new("ImageLabel")
    bgImage.Name = "SakuraBG"
    bgImage.Size = UDim2.new(1, 0, 1, 0)
    bgImage.BackgroundTransparency = 1
    bgImage.Image = Config.BackgroundImageId
    bgImage.ImageColor3 = Color3.fromRGB(255, 255, 255)
    bgImage.ImageTransparency = Config.BackgroundTransparency
    bgImage.ScaleType = Enum.ScaleType.Crop
    bgImage.ZIndex = 0
    bgImage.Parent = main
    addCorner(bgImage, 16)

    -- Decorative glow blobs
    local glow1 = Instance.new("Frame")
    glow1.Size = UDim2.new(0, 300, 0, 300)
    glow1.Position = UDim2.new(1, -220, 0, -120)
    glow1.BackgroundColor3 = Config.AccentColor
    glow1.BackgroundTransparency = 0.88
    glow1.BorderSizePixel = 0
    glow1.ZIndex = 0
    glow1.Parent = main
    addCorner(glow1, 150)

    local glow2 = Instance.new("Frame")
    glow2.Size = UDim2.new(0, 240, 0, 240)
    glow2.Position = UDim2.new(0, -80, 1, -150)
    glow2.BackgroundColor3 = Color3.fromRGB(200, 140, 255)
    glow2.BackgroundTransparency = 0.90
    glow2.BorderSizePixel = 0
    glow2.ZIndex = 0
    glow2.Parent = main
    addCorner(glow2, 120)

    -- Dark overlay for readability
    local overlay = Instance.new("Frame")
    overlay.Size = UDim2.new(1, 0, 1, 0)
    overlay.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
    overlay.BackgroundTransparency = 0.38
    overlay.BorderSizePixel = 0
    overlay.ZIndex = 1
    overlay.Parent = main
    addCorner(overlay, 16)

    -- Title bar / drag
    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 40)
    titleBar.BackgroundTransparency = 1
    titleBar.ZIndex = 5
    titleBar.Parent = main

    local draggingWindow = false
    local dragStart = nil
    local startPos = nil
    titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingWindow = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then draggingWindow = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if draggingWindow and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)

    local function makeDot(pos, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 13, 0, 13)
        b.Position = UDim2.new(0, pos, 0.5, -6)
        b.BackgroundColor3 = color
        b.Text = ""
        b.AutoButtonColor = false
        b.ZIndex = 6
        b.Parent = titleBar
        addCorner(b, 99)
        return b
    end
    local closeBtn = makeDot(18, Color3.fromRGB(255, 95, 86))
    local minBtn = makeDot(37, Color3.fromRGB(255, 189, 46))
    local maxBtn = makeDot(56, Color3.fromRGB(39, 201, 63))

    -- Sidebar
    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 156, 1, -56)
    sidebar.Position = UDim2.new(0, 16, 0, 46)
    sidebar.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
    sidebar.BackgroundTransparency = 0.2
    sidebar.BorderSizePixel = 0
    sidebar.ZIndex = 3
    sidebar.Parent = main
    addCorner(sidebar, 12)
    addStroke(sidebar, Color3.fromRGB(255, 255, 255), 0.9, 1)

    local brand = Instance.new("TextLabel")
    brand.Size = UDim2.new(1, -24, 0, 30)
    brand.Position = UDim2.new(0, 14, 0, 14)
    brand.BackgroundTransparency = 1
    brand.Text = "Project Sakura"
    brand.TextColor3 = Color3.fromRGB(255, 210, 220)
    brand.TextXAlignment = Enum.TextXAlignment.Left
    brand.Font = Enum.Font.GothamBold
    brand.TextSize = 15
    brand.ZIndex = 4
    brand.Parent = sidebar

    local brandSub = Instance.new("TextLabel")
    brandSub.Size = UDim2.new(1, -24, 0, 14)
    brandSub.Position = UDim2.new(0, 14, 0, 40)
    brandSub.BackgroundTransparency = 1
    brandSub.Text = "v1.4"
    brandSub.TextColor3 = Color3.fromRGB(150, 150, 165)
    brandSub.TextXAlignment = Enum.TextXAlignment.Left
    brandSub.Font = Enum.Font.Gotham
    brandSub.TextSize = 10
    brandSub.ZIndex = 4
    brandSub.Parent = sidebar

    local navLayout = Instance.new("UIListLayout")
    navLayout.FillDirection = Enum.FillDirection.Vertical
    navLayout.Padding = UDim.new(0, 6)
    navLayout.SortOrder = Enum.SortOrder.LayoutOrder
    navLayout.Parent = sidebar

    local navHolder = Instance.new("Frame")
    navHolder.Size = UDim2.new(1, -20, 0, 200)
    navHolder.Position = UDim2.new(0, 10, 0, 66)
    navHolder.BackgroundTransparency = 1
    navHolder.ZIndex = 4
    navHolder.Parent = sidebar

    local navHolderLayout = Instance.new("UIListLayout")
    navHolderLayout.FillDirection = Enum.FillDirection.Vertical
    navHolderLayout.Padding = UDim.new(0, 6)
    navHolderLayout.SortOrder = Enum.SortOrder.LayoutOrder
    navHolderLayout.Parent = navHolder

    local statusLabel = Instance.new("TextLabel")
    statusLabel.Size = UDim2.new(1, -20, 0, 30)
    statusLabel.Position = UDim2.new(0, 10, 1, -40)
    statusLabel.BackgroundTransparency = 1
    statusLabel.Text = "Cache: 0"
    statusLabel.TextColor3 = Color3.fromRGB(150, 150, 165)
    statusLabel.Font = Enum.Font.Gotham
    statusLabel.TextSize = 10
    statusLabel.TextXAlignment = Enum.TextXAlignment.Left
    statusLabel.ZIndex = 4
    statusLabel.Parent = sidebar

    -- Content area
    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -190, 1, -64)
    contentArea.Position = UDim2.new(0, 180, 0, 46)
    contentArea.BackgroundTransparency = 1
    contentArea.ZIndex = 3
    contentArea.Parent = main

    local pageTitle = Instance.new("TextLabel")
    pageTitle.Size = UDim2.new(1, 0, 0, 26)
    pageTitle.BackgroundTransparency = 1
    pageTitle.Text = "Combat"
    pageTitle.TextColor3 = Color3.fromRGB(255, 230, 235)
    pageTitle.TextXAlignment = Enum.TextXAlignment.Left
    pageTitle.Font = Enum.Font.GothamBold
    pageTitle.TextSize = 18
    pageTitle.ZIndex = 4
    pageTitle.Parent = contentArea

    local pageSub = Instance.new("TextLabel")
    pageSub.Size = UDim2.new(1, 0, 0, 16)
    pageSub.Position = UDim2.new(0, 0, 0, 26)
    pageSub.BackgroundTransparency = 1
    pageSub.Text = "Configure combat automation"
    pageSub.TextColor3 = Color3.fromRGB(160, 160, 175)
    pageSub.TextXAlignment = Enum.TextXAlignment.Left
    pageSub.Font = Enum.Font.Gotham
    pageSub.TextSize = 11
    pageSub.ZIndex = 4
    pageSub.Parent = contentArea

    local pagesHolder = Instance.new("Frame")
    pagesHolder.Size = UDim2.new(1, 0, 1, -48)
    pagesHolder.Position = UDim2.new(0, 0, 0, 48)
    pagesHolder.BackgroundTransparency = 1
    pagesHolder.ZIndex = 4
    pagesHolder.Parent = contentArea

    local pages = {}
    local tabs = {"Combat", "ESP", "AP", "Config"}
    local subtitles = {
        Combat = "Configure combat automation",
        ESP = "Player and mob visuals",
        AP = "Auto-parry breaker tools",
        Config = "Keybinds and system settings",
    }

    for i, tabName in ipairs(tabs) do
        local page = Instance.new("ScrollingFrame")
        page.Name = tabName
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = Config.AccentColor
        page.ScrollBarImageTransparency = 0.3
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.Visible = (i == 1)
        page.ZIndex = 4
        page.Parent = pagesHolder
        pages[tabName] = page

        local pageLayout = Instance.new("UIListLayout")
        pageLayout.FillDirection = Enum.FillDirection.Vertical
        pageLayout.Padding = UDim.new(0, 10)
        pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
        pageLayout.Parent = page

        local navBtn = Instance.new("TextButton")
        navBtn.Size = UDim2.new(1, 0, 0, 34)
        navBtn.Text = tabName
        navBtn.TextColor3 = (i == 1) and Color3.fromRGB(30, 30, 36) or Color3.fromRGB(210, 210, 220)
        navBtn.BackgroundColor3 = (i == 1) and Config.AccentColor or Color3.fromRGB(38, 38, 48)
        navBtn.BackgroundTransparency = (i == 1) and 0.1 or 0.25
        navBtn.Font = Enum.Font.GothamMedium
        navBtn.TextSize = 13
        navBtn.TextXAlignment = Enum.TextXAlignment.Left
        navBtn.AutoButtonColor = false
        navBtn.ZIndex = 5
        navBtn.LayoutOrder = i
        navBtn.Parent = navHolder
        addCorner(navBtn, 8)

        local pad = Instance.new("UIPadding")
        pad.PaddingLeft = UDim.new(0, 12)
        pad.Parent = navBtn

        if i ~= 1 then
            makeHover(navBtn, Color3.fromRGB(38, 38, 48), Color3.fromRGB(54, 54, 66))
        end

        navBtn.MouseButton1Click:Connect(function()
            for name, p in pairs(pages) do p.Visible = (name == tabName) end
            pageTitle.Text = tabName
            pageSub.Text = subtitles[tabName] or ""
            for _, btn in ipairs(navHolder:GetChildren()) do
                if btn:IsA("TextButton") then
                    btn.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
                    btn.BackgroundTransparency = 0.25
                    btn.TextColor3 = Color3.fromRGB(210, 210, 220)
                end
            end
            navBtn.BackgroundColor3 = Config.AccentColor
            navBtn.BackgroundTransparency = 0.1
            navBtn.TextColor3 = Color3.fromRGB(30, 30, 36)
        end)
    end

    local function makeCard(page, title)
        local card = Instance.new("Frame")
        card.Size = UDim2.new(1, -10, 0, 0)
        card.AutomaticSize = Enum.AutomaticSize.Y
        card.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
        card.BackgroundTransparency = 0.28
        card.BorderSizePixel = 0
        card.ZIndex = 4
        card.Parent = page
        addCorner(card, 12)
        addStroke(card, Config.AccentColor, 0.88, 1)

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 10)
        pad.PaddingBottom = UDim.new(0, 12)
        pad.PaddingLeft = UDim.new(0, 14)
        pad.PaddingRight = UDim.new(0, 14)
        pad.Parent = card

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Vertical
        layout.Padding = UDim.new(0, 8)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = card

        if title then
            local tl = Instance.new("TextLabel")
            tl.Size = UDim2.new(1, 0, 0, 16)
            tl.BackgroundTransparency = 1
            tl.Text = string.upper(title)
            tl.TextColor3 = Config.AccentColor
            tl.Font = Enum.Font.GothamBold
            tl.TextSize = 10
            tl.TextXAlignment = Enum.TextXAlignment.Left
            tl.LayoutOrder = 1
            tl.Parent = card
        end
        return card
    end

    local function addRow(card, row)
        local ord = (card:GetAttribute("RowOrder") or 1) + 1
        card:SetAttribute("RowOrder", ord)
        row.LayoutOrder = ord
        row.Parent = card
    end

    local function makeToggle(card, label, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -60, 1, 0)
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
        toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(60, 60, 74)
        toggle.BackgroundTransparency = 0.1
        toggle.Text = ""
        toggle.AutoButtonColor = false
        toggle.Parent = row
        addCorner(toggle, 99)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 18, 0, 18)
        knob.Position = Config[key] and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.Parent = toggle
        addCorner(knob, 99)

        local function refresh()
            toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(60, 60, 74)
            knob.Position = Config[key] and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        end
        table.insert(uiRefreshers, refresh)

        toggle.MouseButton1Click:Connect(function()
            Config[key] = not Config[key]
            refresh()
            saveConfig()
        end)
    end

    local function makeSlider(card, label, key, minV, maxV, step, fmt)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 46)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 12
        lbl.Parent = row

        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(0.4, 0, 0, 18)
        valLabel.Position = UDim2.new(0.6, 0, 0, 0)
        valLabel.BackgroundTransparency = 1
        valLabel.Text = (fmt or tostring)(Config[key])
        valLabel.TextColor3 = Config.AccentColor
        valLabel.TextXAlignment = Enum.TextXAlignment.Right
        valLabel.Font = Enum.Font.GothamMedium
        valLabel.TextSize = 12
        valLabel.Parent = row

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, 0, 0, 6)
        track.Position = UDim2.new(0, 0, 0, 28)
        track.BackgroundColor3 = Color3.fromRGB(58, 58, 72)
        track.BorderSizePixel = 0
        track.Parent = row
        addCorner(track, 99)

        local fill = Instance.new("Frame")
        local pct = (Config[key] - minV) / (maxV - minV)
        fill.Size = UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = Config.AccentColor
        fill.BorderSizePixel = 0
        fill.Parent = track
        addCorner(fill, 99)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 30)
        btn.Position = UDim2.new(0, 0, 0, 16)
        btn.BackgroundTransparency = 1
        btn.Text = ""
        btn.ZIndex = 6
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

    local function makeKeybind(card, label, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -140, 1, 0)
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
        btn.BackgroundColor3 = Color3.fromRGB(48, 48, 60)
        btn.BackgroundTransparency = 0.15
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)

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

    local function makeCycle(card, label, key, options)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -140, 1, 0)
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
        btn.BackgroundColor3 = Color3.fromRGB(48, 48, 60)
        btn.BackgroundTransparency = 0.15
        btn.Text = tostring(Config[key])
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)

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
    local combatCard = makeCard(pages["Combat"], "Auto Parry")
    makeToggle(combatCard, "Auto Parry (players + mobs)", "ParryEnabled")
    makeToggle(combatCard, "Aggressive Parry Spam", "ParryAggressive")
    makeSlider(combatCard, "Parry Interval", "ParryInterval", 0.01, 0.2, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(combatCard, "Parry Distance", "ParryDistance", 5, 60, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(combatCard, "Reaction Window", "ParryReactWindow", 0.1, 2, 0.05, function(v) return string.format("%.2fs", v) end)

    local faintCard = makeCard(pages["Combat"], "Auto Faint")
    makeToggle(faintCard, "Auto Faint -> Parry", "FaintEnabled")
    makeSlider(faintCard, "Faint Delay", "FaintDelay", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)

    local dodgeCard = makeCard(pages["Combat"], "Auto Dodge")
    makeToggle(dodgeCard, "Auto Dodge", "DodgeEnabled")
    makeSlider(dodgeCard, "Dodge Threshold", "DodgeThreshold", 0.05, 1, 0.01, function(v) return string.format("%.2fs", v) end)
    makeSlider(dodgeCard, "Dodge Cooldown", "DodgeCooldown", 0.1, 2, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(dodgeCard, "Dodge Attack Speed", "DodgeAttackSpeed", 10, 100, 5, function(v) return string.format("%.0f", v) end)
    makeToggle(dodgeCard, "Auto Dodge Cancel", "DodgeCancelEnabled")
    makeSlider(dodgeCard, "Dodge Cancel Window", "DodgeCancelWindow", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)

    -- ESP page
    local espCard = makeCard(pages["ESP"], "ESP")
    makeToggle(espCard, "ESP Enabled", "ESPEnabled")
    makeToggle(espCard, "Show Name", "ESPShowName")
    makeToggle(espCard, "Show Health", "ESPShowHealth")
    makeToggle(espCard, "Show Level", "ESPShowLevel")
    makeToggle(espCard, "Show Distance", "ESPShowDistance")
    makeSlider(espCard, "ESP Max Distance", "ESPMaxDistance", 50, 1000, 10, function(v) return string.format("%.0fm", v) end)

    -- AP page
    local apCard = makeCard(pages["AP"], "Auto-Parry Breaker")
    makeCycle(apCard, "AP Mode", "APMode", {"Anim", "Key", "Hybrid"})
    makeToggle(apCard, "AP Breaker", "APBreakerEnabled")
    makeSlider(apCard, "Breaker Interval", "APBreakerInterval", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)
    makeToggle(apCard, "AP Nuke (Burst)", "APNukeEnabled")
    makeSlider(apCard, "Nuke Burst", "APNukeBurst", 1, 20, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(apCard, "Nuke Interval", "APNukeInterval", 0.01, 0.2, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(apCard, "Nuke Cycle", "APNukeCycle", 0.2, 3, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(apCard, "AP Distance", "APDistance", 5, 80, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(apCard, "Fake Anim Weight", "FakeAnimWeight", 0, 0.5, 0.01, function(v) return string.format("%.2f", v) end)
    makeSlider(apCard, "Fake Anim Min Hold", "FakeAnimMinHold", 0.1, 1, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(apCard, "Fake Anim Max Hold", "FakeAnimMaxHold", 0.3, 3, 0.1, function(v) return string.format("%.2fs", v) end)

    -- Config page
    local keyCard = makeCard(pages["Config"], "Keybinds")
    makeKeybind(keyCard, "Parry Key", "ParryKey")
    makeKeybind(keyCard, "Faint Key", "FaintKey")
    makeKeybind(keyCard, "Dodge Key", "DodgeKey")
    makeKeybind(keyCard, "Dodge Cancel Key", "DodgeCancelKey")
    makeKeybind(keyCard, "AP Breaker Key", "APBreakerKey")

    local sysCard = makeCard(pages["Config"], "System")
    makeToggle(sysCard, "Safe Mode (input rate cap)", "SafeMode")
    makeToggle(sysCard, "Auto Save Config", "AutoSave")
    makeToggle(sysCard, "Debug Logging", "Debug")

    local resetRow = Instance.new("Frame")
    resetRow.Size = UDim2.new(1, 0, 0, 40)
    resetRow.BackgroundTransparency = 1
    addRow(sysCard, resetRow)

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
    addCorner(resetBtn, 8)

    resetBtn.MouseButton1Click:Connect(function()
        for k, v in pairs(DEFAULTS) do Config[k] = v end
        for _, fn in ipairs(uiRefreshers) do pcall(fn) end
        saveConfig()
        notify("Config reset to defaults.")
    end)

    -- Buttons
    closeBtn.MouseButton1Click:Connect(function()
        main.Visible = not main.Visible
    end)
    minBtn.MouseButton1Click:Connect(function()
        main.Size = UDim2.new(0, 700, 0, 46)
    end)
    maxBtn.MouseButton1Click:Connect(function()
        main.Size = UDim2.new(0, 700, 0, 560)
    end)

    -- Live status
    task.spawn(function()
        while State.Running do
            task.wait(2)
            if statusLabel and statusLabel.Parent then
                statusLabel.Text = string.format("Anim cache: %d", #APBreaker.CachedAnims)
            end
        end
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
        if State.Main then State.Main.Visible = not State.Main.Visible end
    elseif input.KeyCode == Enum.KeyCode.L then
        local nearest = findNearestLiving(Config.ParryDistance * 2)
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
    for unit in pairs(State.ESPObjects) do removeESP(unit) end
    if gui then gui:Destroy() end
    if notificationGui then notificationGui:Destroy() end
end

-- ============================================================
-- INIT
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
    RefreshUnits = refreshUnits,
}

notify("Project Sakura v1.4 loaded. RightShift hide, L lock.")
print("[Project Sakura] loaded. GUI ready.")
