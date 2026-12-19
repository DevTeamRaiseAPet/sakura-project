-- Project Sakura v1.9 — Multi-Game Hub
-- Home tab (first) + Combat + ESP + AP + Config
-- Fixes: player parry detection (player Animators + CharacterAdded observer + AttributeChanged hook)
-- ESP: left vertical HP bar green->yellow->red + overhead Name / Lv / HP numbers
-- Auto-Parry: per-attack hit-timed single tap, no spam-lockout, supports combos
-- AP Breaker/Nuke: fake-animation injection (Anim default) + anti self-parry guard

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
    BackgroundImageId = "rbxassetid://121138830524518",
    BackgroundTransparency = 0.30,
    AccentColor = Color3.fromRGB(255, 132, 168),
    AccentSecondary = Color3.fromRGB(190, 120, 255),

    ParryEnabled = false,
    ParryKey = Enum.KeyCode.F,
    ParryDistance = 30,
    ParryHitRatio = 0.72,
    ParryLeadTime = 0.05,
    ParryTapTime = 0.035,
    ParryFallbackWindup = 0.34,
    ParryDebounce = 0.035,
    ParryAggressive = false,

    FaintEnabled = false,
    FaintButton = Enum.UserInputType.MouseButton2,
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
    ESPMaxDistance = 300,
    ESPTextColor = Color3.fromRGB(255, 255, 255),

    APMode = "Anim",
    APBreakerEnabled = false,
    APBreakerInterval = 0.06,
    APBreakerKey = Enum.KeyCode.G,
    APNukeEnabled = false,
    APNukeBurst = 6,
    APNukeInterval = 0.025,
    APNukeCycle = 0.8,
    APDistance = 35,
    FakeAnimWeight = 0.05,
    FakeAnimMinHold = 0.35,
    FakeAnimMaxHold = 1.5,
    AntiSelfParryGuard = true,

    Debug = false,
    SafeMode = true,
    AutoSave = true,
}

local DEFAULTS = {}
for k, v in pairs(Config) do DEFAULTS[k] = v end

local VERSION = "1.9"

local SUPPORTED_GAMES = {
    { name = "Link Start", status = "Primary target" },
    { name = "Pixel Grounds", status = "Tested / partial" },
    { name = "Deepwoken-style combat", status = "Timing model compatible" },
}

local PATCH_NOTES = {
    "v1.9 — Home tab added (first tab)",
    "v1.9 — Player auto-parry fixed: player Animators hooked on spawn + AttributeChanged hook",
    "v1.9 — ESP: left vertical HP bar (green/yellow/red) + overhead Name/Lv/HP numbers",
    "v1.9 — Per-attack hit-timed parry taps; no spam lockout; combo support",
    "v1.9 — AP Nuke no longer parries self (Anti Self-Parry Guard, APBreakerKey=G)",
    "v1.8 — Precision parry timing + Right-click feint",
    "v1.7 — GUI rework (sidebar, cards, background 121138830524518)",
    "v1.6 — Right-click feint, initial hit-timed parry",
    "v1.5 — Fixed AP self-nuke, new GUI base",
}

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
    ParryKeyDown = false,
}

local UnitCache = { list = {}, lastScan = 0 }
local UnitObservers = {}
local UnitAttackTracks = {}
local UnitAttrActive = {}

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
LocalPlayer.CharacterAdded:Connect(function(char)
    bindCharacter(char)
    UnitCache.list[char] = nil
    if UnitObservers[char] then
        pcall(function() UnitObservers[char]:Disconnect() end)
        UnitObservers[char] = nil
    end
    UnitAttackTracks[char] = nil
end)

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
    if Config.APBreakerKey == Config.ParryKey or Config.APBreakerKey == Config.DodgeKey or Config.APBreakerKey == Config.DodgeCancelKey then
        if Config.APMode == "Key" or Config.APMode == "Hybrid" then
            Config.APMode = "Anim"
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
    if Config.SafeMode and State.InputCount > 30 then return false end
    State.InputCount = State.InputCount + 1
    return true
end

local function sendKey(key, holdTime)
    if not canSendInput() then return false end
    if VirtualInputManager then
        VirtualInputManager:SendKeyEvent(true, key, false, game)
        local ht = holdTime or 0.01
        task.delay(ht, function()
            pcall(function()
                VirtualInputManager:SendKeyEvent(false, key, false, game)
            end)
        end)
        return true
    end
    if keytap then
        keytap(key.Name)
        return true
    end
    return false
end

local function mouseButtonNumber(inputType)
    if inputType == Enum.UserInputType.MouseButton1 then return 1 end
    if inputType == Enum.UserInputType.MouseButton2 then return 2 end
    if inputType == Enum.UserInputType.MouseButton3 then return 3 end
    return 2
end

local function sendMouseButton(inputType, holdTime)
    if not canSendInput() then return false end
    local num = mouseButtonNumber(inputType)
    if VirtualInputManager then
        local ok = pcall(function()
            VirtualInputManager:SendMouseButtonEvent(0, 0, num, true, game, 0)
        end)
        if not ok then return false end
        task.delay(holdTime or 0.03, function()
            pcall(function()
                VirtualInputManager:SendMouseButtonEvent(0, 0, num, false, game, 0)
            end)
        end)
        return true
    end
    if num == 2 and mouse2click then mouse2click() return true end
    if num == 1 and mouse1click then mouse1click() return true end
    return false
end

local function isAPKeyDangerous()
    return Config.APBreakerKey == Config.ParryKey
        or Config.APBreakerKey == Config.DodgeKey
        or Config.APBreakerKey == Config.DodgeCancelKey
end

-- ============================================================
-- PARRY TAP
-- ============================================================
local function fireParryTap()
    local t = now()
    if t - State.LastParry < Config.ParryDebounce then return false end
    if State.ParryKeyDown then return false end
    if not canSendInput() then return false end

    State.LastParry = t
    State.ParryKeyDown = true
    local hold = math.clamp(Config.ParryTapTime, 0.02, 0.09)

    if VirtualInputManager then
        VirtualInputManager:SendKeyEvent(true, Config.ParryKey, false, game)
        task.delay(hold, function()
            pcall(function()
                VirtualInputManager:SendKeyEvent(false, Config.ParryKey, false, game)
            end)
            State.ParryKeyDown = false
        end)
    elseif keytap then
        keytap(Config.ParryKey.Name)
        State.ParryKeyDown = false
    else
        State.ParryKeyDown = false
        return false
    end
    log("parry tap")
    return true
end

-- ============================================================
-- UNIT SCAN
-- ============================================================
local UNIT_ANIM_EXCLUDES = {
    "roll", "cancel", "crouch", "slide", "freefall", "jump", "land",
    "idle", "walk", "run", "sprint", "swim", "climb", "emote", "gesture",
    "dodge", "waterdash", "flip", "equip", "unequip", "spawn", "respawn",
    "block", "parry", "feint", "guard", "shield", "stance", "hitreact",
    "flinch", "stun", "death", "die", "fall", "getup", "sit", "sleep",
    "wave", "point", "cheer", "laugh",
}

local ATTACK_NAME_PATTERNS = {
    "deathblow", "telegraph", "attack", "slash", "swing",
    "heavy", "crit", "critical", "m1", "combo", "strike",
    "punch", "kick", "skill", "ability", "mantra", "stab", "shoot", "cast",
}

local function animNameExcluded(name)
    local n = (name or ""):lower()
    for _, pat in ipairs(UNIT_ANIM_EXCLUDES) do
        if n:find(pat, 1, true) then return true end
    end
    return false
end

local function isAttackAnimName(name)
    if animNameExcluded(name) then return false end
    local n = (name or ""):lower()
    for _, pat in ipairs(ATTACK_NAME_PATTERNS) do
        if n:find(pat, 1, true) then return true end
    end
    return false
end

local function isAttackCandidate(track, name)
    if animNameExcluded(name) then return false end
    if isAttackAnimName(name) then return true end
    local prio = nil
    pcall(function() prio = track.Priority end)
    if prio and prio >= Enum.AnimationPriority.Action then return true end
    return false
end

local function isLocalModel(model)
    if not model then return true end
    if model == State.Character or model == LocalPlayer.Character then return true end
    local char = LocalPlayer.Character
    if char and (model == char or model:IsDescendantOf(char)) then return true end
    return false
end

local function registerAttackTrack(model, track, name, elapsed)
    if isLocalModel(model) then return end
    local len = 0
    pcall(function() len = track.Length end)
    local speed = 1
    pcall(function() speed = track.Speed or 1 end)
    if not speed or speed <= 0.05 then speed = 1 end

    local dur
    if len and len > 0.04 then
        dur = len / speed
    else
        dur = Config.ParryFallbackWindup
    end

    local hitTime = dur * Config.ParryHitRatio
    local remaining = hitTime - (elapsed or 0)
    if remaining < -0.25 then return end
    local hitAt = now() + remaining

    local byUnit = UnitAttackTracks[model]
    if not byUnit then
        byUnit = {}
        UnitAttackTracks[model] = byUnit
    end

    local existing = byUnit[track]
    if existing then
        existing.hitAt = hitAt
        existing.lastUpdate = now()
        return
    end

    byUnit[track] = {
        hitAt = hitAt,
        done = false,
        name = name,
        created = now(),
        track = track,
    }
    log("attack", model.Name, name, string.format("hit in %.2fs", remaining))
end

local function observeUnit(model, hum)
    if isLocalModel(model) or UnitObservers[model] then return end
    local animator = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
    if not animator then return end

    local conn = animator.AnimationPlayed:Connect(function(track)
        if isLocalModel(model) then return end
        if not track then return end
        local anim = track.Animation
        local name = (anim and anim.Name) or track.Name or ""
        if name == "" then return end
        local plr = Players:GetPlayerFromCharacter(model)
        if plr then
            if animNameExcluded(name) then return end
        else
            if not isAttackCandidate(track, name) then return end
        end
        registerAttackTrack(model, track, name, 0)
    end)
    UnitObservers[model] = conn

    pcall(function()
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            local anim = track.Animation
            local name = (anim and anim.Name) or track.Name or ""
            if name ~= "" then
                local plr = Players:GetPlayerFromCharacter(model)
                if plr then
                    if not animNameExcluded(name) then
                        local tp = 0
                        pcall(function() tp = track.TimePosition or 0 end)
                        registerAttackTrack(model, track, name, tp)
                    end
                elseif isAttackCandidate(track, name) then
                    local tp = 0
                    pcall(function() tp = track.TimePosition or 0 end)
                    registerAttackTrack(model, track, name, tp)
                end
            end
        end
    end)
end

local function scanRecursive(container, out, depth)
    if depth > 8 then return end
    for _, child in ipairs(container:GetChildren()) do
        if isLocalModel(child) then continue end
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
        if char and not isLocalModel(char) then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then found[char] = hum end
        end
    end
    scanRecursive(Workspace, found, 0)

    for model, hum in pairs(found) do
        if isLocalModel(model) or not hum.Parent or hum.Health <= 0 then
            found[model] = nil
        else
            observeUnit(model, hum)
        end
    end

    UnitCache.list = found
    UnitCache.lastScan = now()

    for model in pairs(UnitAttackTracks) do
        if not found[model] then UnitAttackTracks[model] = nil end
    end
    for model in pairs(UnitAttrActive) do
        if not found[model] then UnitAttrActive[model] = nil end
    end
end

refreshUnits()

-- Observe players on join/spawn (fixes player parry detection)
local function attachPlayer(plr)
    if plr == LocalPlayer then return end
    if plr.Character then
        local hum = plr.Character:FindFirstChildOfClass("Humanoid")
        if hum then observeUnit(plr.Character, hum) end
    end
    plr.CharacterAdded:Connect(function(char)
        local hum = char:WaitForChild("Humanoid", 5)
        if hum then
            observeUnit(char, hum)
            UnitCache.list[char] = hum
        end
    end)
end

for _, plr in ipairs(Players:GetPlayers()) do attachPlayer(plr) end
Players.PlayerAdded:Connect(attachPlayer)

-- ============================================================
-- DETECTION
-- ============================================================
local function hasAttributeTelegraph(unit)
    if not unit or not unit.Parent or isLocalModel(unit) then return false end
    if unit:GetAttribute("Deathblow") == true then return true end
    if unit:GetAttribute("Telegraph") == true then return true end
    if unit:GetAttribute("Parryable") == true then return true end
    if unit:GetAttribute("Attacking") == true then return true end
    local hl = unit:FindFirstChildOfClass("Highlight")
    if hl and hl.FillColor then
        local c = hl.FillColor
        if c.R > 0.35 and c.B > 0.35 and c.G < 0.40 then return true end
    end
    return false
end

local function hasPendingAttack(unit)
    local byUnit = UnitAttackTracks[unit]
    if not byUnit then return false end
    for _, info in pairs(byUnit) do
        if not info.done and (info.hitAt - now()) > -0.2 then return true end
    end
    return false
end

-- ============================================================
-- TARGET
-- ============================================================
local function findTarget(maxDist)
    if not State.HRP or not State.HRP.Parent then return nil end
    local maxD = maxDist or Config.ParryDistance

    if State.LockedTarget and State.LockedTarget.Parent and not isLocalModel(State.LockedTarget) then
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
        if unit.Parent and not isLocalModel(unit) then
            local hum = unit:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
                if root then
                    local dist = (root.Position - State.HRP.Position).Magnitude
                    if dist <= bestDist then
                        if Config.ParryAggressive or hasAttributeTelegraph(unit) or hasPendingAttack(unit) then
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
        if unit.Parent and not isLocalModel(unit) then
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
-- ATTACK TRACK PROCESSING
-- ============================================================
local function processAttackTracks(t)
    if not State.HRP or not State.HRP.Parent then return end

    for unit, byUnit in pairs(UnitAttackTracks) do
        if not unit.Parent or isLocalModel(unit) then
            UnitAttackTracks[unit] = nil
        else
            local hum = unit:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then
                UnitAttackTracks[unit] = nil
            else
                local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
                local inRange = false
                if root then
                    local dist = (root.Position - State.HRP.Position).Magnitude
                    if dist <= Config.ParryDistance then inRange = true end
                end

                if inRange then
                    for track, info in pairs(byUnit) do
                        if t - info.created > 3.0 then
                            byUnit[track] = nil
                        elseif not info.done then
                            local rem = info.hitAt - t
                            if rem < -0.16 then
                                info.done = true
                            elseif rem <= Config.ParryLeadTime then
                                if fireParryTap() then
                                    info.done = true
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function processAttributeParries(t)
    if not State.HRP or not State.HRP.Parent then return end
    for unit, hum in pairs(UnitCache.list) do
        if unit.Parent and not isLocalModel(unit) and hum.Health > 0 then
            local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
            local inRange = false
            if root then
                local dist = (root.Position - State.HRP.Position).Magnitude
                if dist <= Config.ParryDistance then inRange = true end
            end
            local active = inRange and hasAttributeTelegraph(unit)
            if active then
                if not UnitAttrActive[unit] then
                    UnitAttrActive[unit] = true
                    fireParryTap()
                end
            else
                UnitAttrActive[unit] = false
            end
        else
            UnitAttrActive[unit] = nil
        end
    end
end

-- ============================================================
-- OTHER ACTIONS
-- ============================================================
local function fireDodge()
    local t = now()
    if t - State.LastDodge < Config.DodgeCooldown then return end
    State.LastDodge = t
    sendKey(Config.DodgeKey, 0.01)
    log("dodge")
end

local function fireFaint()
    local t = now()
    if t - State.LastFaint < 0.45 then return end
    State.LastFaint = t
    sendMouseButton(Config.FaintButton, 0.03)
    task.delay(Config.FaintDelay, function()
        fireParryTap()
    end)
    log("feint->parry")
end

-- ============================================================
-- AP BREAKER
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
        if char and not isLocalModel(char) then
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("Animation") then apRegisterAnim(d) end
            end
            local hum = char:FindFirstChildOfClass("Humanoid")
            local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator"))
            if animator then apObserveAnimator(animator) end
        end
    end
    for unit, hum in pairs(UnitCache.list) do
        if not isLocalModel(unit) then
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
    end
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
    if not ok or not track then return nil end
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

local function sendAPKeyGuarded()
    if Config.AntiSelfParryGuard and isAPKeyDangerous() then
        return false
    end
    return sendKey(Config.APBreakerKey, 0.008)
end

local function runAPBreaker(nowT)
    if not Config.APBreakerEnabled then return end
    if nowT - State.LastAPBreak < Config.APBreakerInterval then return end
    if not findNearestLiving(Config.APDistance) then return end
    State.LastAPBreak = nowT
    local mode = Config.APMode
    if mode == "Anim" or mode == "Hybrid" then APBreaker.playFakeAttack() end
    if mode == "Key" or mode == "Hybrid" then sendAPKeyGuarded() end
end

local function runAPNuke(nowT)
    if not Config.APNukeEnabled then return end
    if nowT - State.LastNukeCycle < Config.APNukeCycle then return end
    if not findNearestLiving(Config.APDistance) then return end
    State.LastNukeCycle = nowT
    task.spawn(function()
        for _ = 1, Config.APNukeBurst do
            if not Config.APNukeEnabled then break end
            if not findNearestLiving(Config.APDistance) then break end
            local mode = Config.APMode
            if mode == "Anim" or mode == "Hybrid" then APBreaker.playFakeAttack() end
            if mode == "Key" or mode == "Hybrid" then sendAPKeyGuarded() end
            task.wait(Config.APNukeInterval)
        end
    end)
end

-- ============================================================
-- ESP
-- ============================================================
local function hpColor(pct)
    return Color3.fromHSV(math.clamp(pct, 0, 1) * 0.33, 1, 1)
end

local function createESP(unit)
    local hum = unit:FindFirstChildOfClass("Humanoid")
    local head = unit:FindFirstChild("Head") or unit:FindFirstChild("HumanoidRootPart")
    if not hum or not head then return end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "SakuraESP"
    billboard.Size = UDim2.new(0, 150, 0, 68)
    billboard.StudsOffset = Vector3.new(0, 3.2, 0)
    billboard.AlwaysOnTop = true
    billboard.Adornee = head
    billboard.Parent = head

    local barBg = Instance.new("Frame")
    barBg.Name = "HPBarBg"
    barBg.Size = UDim2.new(0, 7, 0, 46)
    barBg.Position = UDim2.new(0, 2, 0.5, -23)
    barBg.BackgroundColor3 = Color3.fromRGB(24, 22, 30)
    barBg.BackgroundTransparency = 0.2
    barBg.BorderSizePixel = 0
    barBg.Parent = billboard

    local barCorner = Instance.new("UICorner")
    barCorner.CornerRadius = UDim.new(0, 2)
    barCorner.Parent = barBg

    local barStroke = Instance.new("UIStroke")
    barStroke.Color = Color3.fromRGB(255, 255, 255)
    barStroke.Transparency = 0.55
    barStroke.Thickness = 1
    barStroke.Parent = barBg

    local barFill = Instance.new("Frame")
    barFill.Name = "HPBarFill"
    barFill.Size = UDim2.new(1, 0, 1, 0)
    barFill.Position = UDim2.new(0, 0, 1, 0)
    barFill.AnchorPoint = Vector2.new(0, 1)
    barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 2)
    fillCorner.Parent = barFill

    local info = Instance.new("Frame")
    info.Name = "Info"
    info.Size = UDim2.new(1, -20, 1, -8)
    info.Position = UDim2.new(0, 14, 0, 4)
    info.BackgroundTransparency = 1
    info.Parent = billboard

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "NameLabel"
    nameLabel.Size = UDim2.new(1, 0, 0, 18)
    nameLabel.Position = UDim2.new(0, 0, 0, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = unit.Name
    nameLabel.TextColor3 = Config.ESPTextColor
    nameLabel.TextStrokeTransparency = 0.55
    nameLabel.TextScaled = true
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.Parent = info

    local levelLabel = Instance.new("TextLabel")
    levelLabel.Name = "LevelLabel"
    levelLabel.Size = UDim2.new(1, 0, 0, 16)
    levelLabel.Position = UDim2.new(0, 0, 0, 18)
    levelLabel.BackgroundTransparency = 1
    levelLabel.Text = "Lv. ?"
    levelLabel.TextColor3 = Color3.fromRGB(255, 220, 230)
    levelLabel.TextStrokeTransparency = 0.55
    levelLabel.TextScaled = true
    levelLabel.Font = Enum.Font.GothamMedium
    levelLabel.Parent = info

    local hpLabel = Instance.new("TextLabel")
    hpLabel.Name = "HPLabel"
    hpLabel.Size = UDim2.new(1, 0, 0, 18)
    hpLabel.Position = UDim2.new(0, 0, 0, 34)
    hpLabel.BackgroundTransparency = 1
    hpLabel.Text = "0 / 0"
    hpLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    hpLabel.TextStrokeTransparency = 0.55
    hpLabel.TextScaled = true
    hpLabel.Font = Enum.Font.GothamMedium
    hpLabel.Parent = info

    local click = Instance.new("TextButton")
    click.Size = UDim2.new(1, 0, 1, 0)
    click.BackgroundTransparency = 1
    click.Text = ""
    click.Parent = billboard
    click.MouseButton1Click:Connect(function()
        if isLocalModel(unit) then return end
        State.LockedTarget = (State.LockedTarget == unit) and nil or unit
    end)

    return {
        billboard = billboard,
        barBg = barBg,
        barFill = barFill,
        nameLabel = nameLabel,
        levelLabel = levelLabel,
        hpLabel = hpLabel,
        unit = unit,
    }
end

local function updateESP(esp)
    local unit = esp.unit
    if not unit or not unit.Parent or isLocalModel(unit) then return end
    local hum = unit:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)

    if esp.barFill then
        esp.barFill.Size = UDim2.new(1, 0, pct, 0)
        esp.barFill.BackgroundColor3 = hpColor(pct)
    end

    if esp.nameLabel then
        local plr = Players:GetPlayerFromCharacter(unit)
        local name = unit.Name
        if plr then
            local display = plr.DisplayName
            if display and display ~= "" then name = display end
        end
        esp.nameLabel.Text = Config.ESPShowName and name or ""
        esp.nameLabel.Visible = Config.ESPShowName
    end

    if esp.levelLabel then
        local lvl = unit:GetAttribute("Level") or unit:GetAttribute("Lvl") or "?"
        esp.levelLabel.Text = Config.ESPShowLevel and ("Lv. " .. tostring(lvl)) or ""
        esp.levelLabel.Visible = Config.ESPShowLevel
    end

    if esp.hpLabel then
        if Config.ESPShowHealth then
            esp.hpLabel.Text = string.format("%d / %d", math.ceil(hum.Health), math.ceil(hum.MaxHealth))
            esp.hpLabel.TextColor3 = hpColor(pct)
        else
            esp.hpLabel.Text = ""
        end
        esp.hpLabel.Visible = Config.ESPShowHealth
    end
end

local function removeESP(unit)
    local esp = State.ESPObjects[unit]
    if not esp then return end
    if esp.billboard then esp.billboard:Destroy() end
    State.ESPObjects[unit] = nil
end

local function refreshESP()
    if not Config.ESPEnabled then
        for unit in pairs(State.ESPObjects) do removeESP(unit) end
        return
    end
    for unit in pairs(State.ESPObjects) do
        if not unit.Parent or isLocalModel(unit) then removeESP(unit) end
    end
    if not State.HRP then return end
    for unit in pairs(UnitCache.list) do
        if unit.Parent and not isLocalModel(unit) then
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
    if t - UnitCache.lastScan >= 0.35 then
        refreshUnits()
    end

    if Config.ParryEnabled then
        processAttackTracks(t)
        processAttributeParries(t)
        if Config.ParryAggressive then
            local target = findNearestLiving(Config.ParryDistance)
            if target then fireParryTap() end
        end
    end

    if Config.FaintEnabled then
        local target = findTarget(Config.ParryDistance)
        if target then fireFaint() end
    end

    if Config.DodgeEnabled then
        local target = findTarget(Config.ParryDistance)
        if target then
            local root = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Head")
            if root then
                local dist = (root.Position - State.HRP.Position).Magnitude
                local eta = dist / math.max(Config.DodgeAttackSpeed, 1)
                if eta <= Config.DodgeThreshold then fireDodge() end
            end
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
    toast.Size = UDim2.new(0, 300, 0, 44)
    toast.Position = UDim2.new(1, -320, 0, 20 + existing * 50)
    toast.BackgroundColor3 = Color3.fromRGB(22, 16, 28)
    toast.BackgroundTransparency = 0.08
    toast.BorderSizePixel = 0
    toast.Parent = notificationGui
    local tc = Instance.new("UICorner")
    tc.CornerRadius = UDim.new(0, 10)
    tc.Parent = toast
    local stroke = Instance.new("UIStroke")
    stroke.Color = Config.AccentColor
    stroke.Transparency = 0.55
    stroke.Parent = toast
    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(0, 3, 1, -12)
    accent.Position = UDim2.new(0, 8, 0, 6)
    accent.BackgroundColor3 = Config.AccentColor
    accent.BorderSizePixel = 0
    accent.Parent = toast
    local ac = Instance.new("UICorner")
    ac.CornerRadius = UDim.new(1, 0)
    ac.Parent = accent
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -34, 1, 0)
    label.Position = UDim2.new(0, 20, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(235, 230, 240)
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

local function addCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = parent
    return c
end

local function addStroke(parent, color, transparency, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Transparency = transparency or 0
    s.Thickness = thickness or 1
    s.Parent = parent
    return s
end

local function addGradient(parent, c1, c2, rotation)
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new(c1, c2)
    g.Rotation = rotation or 0
    g.Parent = parent
    return g
end

local function hoverTween(btn, normal, hover)
    btn.BackgroundColor3 = normal
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = normal }):Play()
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
    main.Size = UDim2.new(0, 760, 0, 580)
    main.Position = UDim2.new(0.5, -380, 0.5, -290)
    main.BackgroundColor3 = Color3.fromRGB(15, 10, 20)
    main.BackgroundTransparency = 0.04
    main.BorderSizePixel = 0
    main.Active = true
    main.ClipsDescendants = true
    main.Parent = screen
    State.Main = main
    addCorner(main, 16)
    addStroke(main, Color3.fromRGB(255, 120, 160), 0.72, 1)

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

    local overlay = Instance.new("Frame")
    overlay.Size = UDim2.new(1, 0, 1, 0)
    overlay.BackgroundColor3 = Color3.fromRGB(10, 6, 16)
    overlay.BackgroundTransparency = 0.30
    overlay.BorderSizePixel = 0
    overlay.ZIndex = 1
    overlay.Parent = main
    addCorner(overlay, 16)
    addGradient(overlay, Color3.fromRGB(10, 6, 16), Color3.fromRGB(24, 12, 30), 90)

    local glow1 = Instance.new("Frame")
    glow1.Size = UDim2.new(0, 320, 0, 320)
    glow1.Position = UDim2.new(1, -200, 0, -150)
    glow1.BackgroundColor3 = Config.AccentColor
    glow1.BackgroundTransparency = 0.88
    glow1.BorderSizePixel = 0
    glow1.ZIndex = 1
    glow1.Parent = main
    addCorner(glow1, 160)

    local glow2 = Instance.new("Frame")
    glow2.Size = UDim2.new(0, 260, 0, 260)
    glow2.Position = UDim2.new(0, -90, 1, -160)
    glow2.BackgroundColor3 = Config.AccentSecondary
    glow2.BackgroundTransparency = 0.90
    glow2.BorderSizePixel = 0
    glow2.ZIndex = 1
    glow2.Parent = main
    addCorner(glow2, 130)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 64)
    header.BackgroundColor3 = Color3.fromRGB(18, 12, 24)
    header.BackgroundTransparency = 0.22
    header.BorderSizePixel = 0
    header.ZIndex = 4
    header.Parent = main

    local headerLine = Instance.new("Frame")
    headerLine.Size = UDim2.new(1, 0, 0, 1)
    headerLine.Position = UDim2.new(0, 0, 1, -1)
    headerLine.BackgroundColor3 = Config.AccentColor
    headerLine.BackgroundTransparency = 0.55
    headerLine.BorderSizePixel = 0
    headerLine.ZIndex = 5
    headerLine.Parent = header

    local brandIcon = Instance.new("Frame")
    brandIcon.Size = UDim2.new(0, 38, 0, 38)
    brandIcon.Position = UDim2.new(0, 18, 0.5, -19)
    brandIcon.BackgroundColor3 = Config.AccentColor
    brandIcon.BackgroundTransparency = 0.05
    brandIcon.BorderSizePixel = 0
    brandIcon.ZIndex = 6
    brandIcon.Parent = header
    addCorner(brandIcon, 11)
    addGradient(brandIcon, Config.AccentColor, Config.AccentSecondary, 45)
    addStroke(brandIcon, Color3.fromRGB(255, 230, 240), 0.4, 1)

    local brandGlyph = Instance.new("TextLabel")
    brandGlyph.Size = UDim2.new(1, 0, 1, 0)
    brandGlyph.BackgroundTransparency = 1
    brandGlyph.Text = "桜"
    brandGlyph.TextColor3 = Color3.fromRGB(26, 12, 22)
    brandGlyph.Font = Enum.Font.GothamBold
    brandGlyph.TextSize = 20
    brandGlyph.ZIndex = 7
    brandGlyph.Parent = brandIcon

    local brandTitle = Instance.new("TextLabel")
    brandTitle.Size = UDim2.new(0, 240, 0, 20)
    brandTitle.Position = UDim2.new(0, 68, 0, 13)
    brandTitle.BackgroundTransparency = 1
    brandTitle.Text = "PROJECT SAKURA"
    brandTitle.TextColor3 = Color3.fromRGB(255, 225, 235)
    brandTitle.TextXAlignment = Enum.TextXAlignment.Left
    brandTitle.Font = Enum.Font.GothamBold
    brandTitle.TextSize = 15
    brandTitle.ZIndex = 6
    brandTitle.Parent = header

    local brandSub = Instance.new("TextLabel")
    brandSub.Size = UDim2.new(0, 300, 0, 14)
    brandSub.Position = UDim2.new(0, 68, 0, 33)
    brandSub.BackgroundTransparency = 1
    brandSub.Text = "MULTI-GAME AUTOMATION SUITE  •  v" .. VERSION
    brandSub.TextColor3 = Color3.fromRGB(170, 150, 185)
    brandSub.TextXAlignment = Enum.TextXAlignment.Left
    brandSub.Font = Enum.Font.Gotham
    brandSub.TextSize = 9
    brandSub.ZIndex = 6
    brandSub.Parent = header

    local statHolder = Instance.new("Frame")
    statHolder.Size = UDim2.new(0, 320, 0, 26)
    statHolder.Position = UDim2.new(1, -420, 0.5, -13)
    statHolder.BackgroundTransparency = 1
    statHolder.ZIndex = 6
    statHolder.Parent = header

    local statLayout = Instance.new("UIListLayout")
    statLayout.FillDirection = Enum.FillDirection.Horizontal
    statLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    statLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    statLayout.Padding = UDim.new(0, 8)
    statLayout.Parent = statHolder

    local function makePill(text, accent)
        local p = Instance.new("Frame")
        p.Size = UDim2.new(0, 92, 0, 24)
        p.BackgroundColor3 = Color3.fromRGB(26, 18, 34)
        p.BackgroundTransparency = 0.15
        p.BorderSizePixel = 0
        p.Parent = statHolder
        addCorner(p, 12)
        addStroke(p, accent or Config.AccentColor, 0.75, 1)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 1, 0)
        l.BackgroundTransparency = 1
        l.Text = text
        l.TextColor3 = accent or Config.AccentColor
        l.Font = Enum.Font.GothamMedium
        l.TextSize = 10
        l.Parent = p
        return l
    end

    local fpsPill = makePill("FPS 60")
    local cachePill = makePill("CACHE 0", Config.AccentSecondary)
    local lockPill = makePill("LOCK NONE", Color3.fromRGB(255, 190, 120))

    local function makeWinBtn(text, hoverColor)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 30, 0, 28)
        b.BackgroundColor3 = Color3.fromRGB(30, 20, 40)
        b.BackgroundTransparency = 0.2
        b.Text = text
        b.TextColor3 = Color3.fromRGB(220, 200, 230)
        b.Font = Enum.Font.GothamMedium
        b.TextSize = 14
        b.AutoButtonColor = false
        b.ZIndex = 7
        b.Parent = header
        addCorner(b, 8)
        addStroke(b, Color3.fromRGB(255, 180, 210), 0.8, 1)
        hoverTween(b, Color3.fromRGB(30, 20, 40), hoverColor or Color3.fromRGB(58, 32, 68))
        return b
    end

    local closeBtn = makeWinBtn("✕", Color3.fromRGB(130, 35, 50))
    closeBtn.Position = UDim2.new(1, -42, 0.5, -14)

    local minBtn = makeWinBtn("—", Color3.fromRGB(50, 32, 62))
    minBtn.Position = UDim2.new(1, -80, 0.5, -14)

    local draggingWindow = false
    local dragStart = nil
    local startPos = nil
    header.InputBegan:Connect(function(input)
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

    local sidebar = Instance.new("Frame")
    sidebar.Name = "Sidebar"
    sidebar.Size = UDim2.new(0, 172, 1, -84)
    sidebar.Position = UDim2.new(0, 16, 0, 74)
    sidebar.BackgroundColor3 = Color3.fromRGB(20, 14, 28)
    sidebar.BackgroundTransparency = 0.22
    sidebar.BorderSizePixel = 0
    sidebar.ZIndex = 4
    sidebar.Parent = main
    addCorner(sidebar, 12)
    addStroke(sidebar, Color3.fromRGB(255, 150, 185), 0.85, 1)

    local navTitle = Instance.new("TextLabel")
    navTitle.Size = UDim2.new(1, -24, 0, 18)
    navTitle.Position = UDim2.new(0, 14, 0, 12)
    navTitle.BackgroundTransparency = 1
    navTitle.Text = "NAVIGATION"
    navTitle.TextColor3 = Color3.fromRGB(150, 135, 170)
    navTitle.TextXAlignment = Enum.TextXAlignment.Left
    navTitle.Font = Enum.Font.GothamBold
    navTitle.TextSize = 9
    navTitle.ZIndex = 5
    navTitle.Parent = sidebar

    local navHolder = Instance.new("Frame")
    navHolder.Size = UDim2.new(1, -16, 0, 280)
    navHolder.Position = UDim2.new(0, 8, 0, 38)
    navHolder.BackgroundTransparency = 1
    navHolder.ZIndex = 5
    navHolder.Parent = sidebar

    local navLayout = Instance.new("UIListLayout")
    navLayout.FillDirection = Enum.FillDirection.Vertical
    navLayout.Padding = UDim.new(0, 6)
    navLayout.SortOrder = Enum.SortOrder.LayoutOrder
    navLayout.Parent = navHolder

    local footerBox = Instance.new("Frame")
    footerBox.Size = UDim2.new(1, -16, 0, 86)
    footerBox.Position = UDim2.new(0, 8, 1, -96)
    footerBox.BackgroundColor3 = Color3.fromRGB(28, 20, 38)
    footerBox.BackgroundTransparency = 0.25
    footerBox.BorderSizePixel = 0
    footerBox.ZIndex = 5
    footerBox.Parent = sidebar
    addCorner(footerBox, 10)
    addStroke(footerBox, Color3.fromRGB(255, 150, 185), 0.88, 1)

    local footerTitle = Instance.new("TextLabel")
    footerTitle.Size = UDim2.new(1, -16, 0, 16)
    footerTitle.Position = UDim2.new(0, 10, 0, 8)
    footerTitle.BackgroundTransparency = 1
    footerTitle.Text = "SESSION"
    footerTitle.TextColor3 = Config.AccentColor
    footerTitle.TextXAlignment = Enum.TextXAlignment.Left
    footerTitle.Font = Enum.Font.GothamBold
    footerTitle.TextSize = 9
    footerTitle.ZIndex = 6
    footerTitle.Parent = footerBox

    local footerStatus = Instance.new("TextLabel")
    footerStatus.Size = UDim2.new(1, -16, 0, 52)
    footerStatus.Position = UDim2.new(0, 10, 0, 26)
    footerStatus.BackgroundTransparency = 1
    footerStatus.Text = "Cache: 0\nTarget: none\nGuard: ON"
    footerStatus.TextColor3 = Color3.fromRGB(190, 180, 205)
    footerStatus.TextXAlignment = Enum.TextXAlignment.Left
    footerStatus.TextYAlignment = Enum.TextYAlignment.Top
    footerStatus.Font = Enum.Font.Gotham
    footerStatus.TextSize = 10
    footerStatus.ZIndex = 6
    footerStatus.Parent = footerBox

    local hint = Instance.new("TextLabel")
    hint.Size = UDim2.new(1, -16, 0, 14)
    hint.Position = UDim2.new(0, 8, 1, -18)
    hint.BackgroundTransparency = 1
    hint.Text = "RShift hide  •  L lock"
    hint.TextColor3 = Color3.fromRGB(130, 120, 150)
    hint.Font = Enum.Font.Gotham
    hint.TextSize = 9
    hint.ZIndex = 5
    hint.Parent = sidebar

    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -208, 1, -82)
    contentArea.Position = UDim2.new(0, 200, 0, 72)
    contentArea.BackgroundTransparency = 1
    contentArea.ZIndex = 4
    contentArea.Parent = main

    local pageTitle = Instance.new("TextLabel")
    pageTitle.Size = UDim2.new(1, 0, 0, 26)
    pageTitle.BackgroundTransparency = 1
    pageTitle.Text = "Home"
    pageTitle.TextColor3 = Color3.fromRGB(255, 230, 238)
    pageTitle.TextXAlignment = Enum.TextXAlignment.Left
    pageTitle.Font = Enum.Font.GothamBold
    pageTitle.TextSize = 19
    pageTitle.ZIndex = 5
    pageTitle.Parent = contentArea

    local pageSub = Instance.new("TextLabel")
    pageSub.Size = UDim2.new(1, 0, 0, 16)
    pageSub.Position = UDim2.new(0, 0, 0, 27)
    pageSub.BackgroundTransparency = 1
    pageSub.Text = "Welcome to Project Sakura"
    pageSub.TextColor3 = Color3.fromRGB(165, 150, 185)
    pageSub.TextXAlignment = Enum.TextXAlignment.Left
    pageSub.Font = Enum.Font.Gotham
    pageSub.TextSize = 11
    pageSub.ZIndex = 5
    pageSub.Parent = contentArea

    local pagesHolder = Instance.new("Frame")
    pagesHolder.Size = UDim2.new(1, 0, 1, -52)
    pagesHolder.Position = UDim2.new(0, 0, 0, 52)
    pagesHolder.BackgroundTransparency = 1
    pagesHolder.ZIndex = 5
    pagesHolder.Parent = contentArea

    local pages = {}
    local tabs = {"Home", "Combat", "ESP", "AP", "Config"}
    local tabIcons = { Home = "❀", Combat = "⚔", ESP = "◈", AP = "⚡", Config = "⚙" }
    local subtitles = {
        Home = "Welcome to Project Sakura",
        Combat = "Precision parry, feint, dodge automation",
        ESP = "Left HP bar + overhead Name/Lv/HP",
        AP = "Auto-parry breaker and nuke tools",
        Config = "Keybinds and system settings",
    }

    local activeNav = nil
    local activeIndicator = nil

    for i, tabName in ipairs(tabs) do
        local page = Instance.new("ScrollingFrame")
        page.Name = tabName
        page.Size = UDim2.new(1, 0, 1, 0)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = Config.AccentColor
        page.ScrollBarImageTransparency = 0.25
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.Visible = (i == 1)
        page.ZIndex = 5
        page.Parent = pagesHolder
        pages[tabName] = page

        local pageLayout = Instance.new("UIListLayout")
        pageLayout.FillDirection = Enum.FillDirection.Vertical
        pageLayout.Padding = UDim.new(0, 10)
        pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
        pageLayout.Parent = page

        local navBtn = Instance.new("TextButton")
        navBtn.Size = UDim2.new(1, 0, 0, 40)
        navBtn.BackgroundColor3 = Color3.fromRGB(30, 22, 42)
        navBtn.BackgroundTransparency = 0.4
        navBtn.Text = ""
        navBtn.AutoButtonColor = false
        navBtn.LayoutOrder = i
        navBtn.ZIndex = 6
        navBtn.Parent = navHolder
        addCorner(navBtn, 9)

        local indicator = Instance.new("Frame")
        indicator.Size = UDim2.new(0, 3, 0.6, 0)
        indicator.Position = UDim2.new(0, 0, 0.2, 0)
        indicator.BackgroundColor3 = Config.AccentColor
        indicator.BorderSizePixel = 0
        indicator.Visible = (i == 1)
        indicator.ZIndex = 7
        indicator.Parent = navBtn
        addCorner(indicator, 2)

        local icon = Instance.new("TextLabel")
        icon.Size = UDim2.new(0, 24, 0, 24)
        icon.Position = UDim2.new(0, 12, 0.5, -12)
        icon.BackgroundTransparency = 1
        icon.Text = tabIcons[tabName] or "•"
        icon.TextColor3 = (i == 1) and Config.AccentColor or Color3.fromRGB(185, 170, 205)
        icon.Font = Enum.Font.GothamBold
        icon.TextSize = 15
        icon.ZIndex = 7
        icon.Parent = navBtn

        local navText = Instance.new("TextLabel")
        navText.Size = UDim2.new(1, -44, 1, 0)
        navText.Position = UDim2.new(0, 38, 0, 0)
        navText.BackgroundTransparency = 1
        navText.Text = tabName
        navText.TextColor3 = (i == 1) and Color3.fromRGB(255, 225, 235) or Color3.fromRGB(200, 185, 215)
        navText.TextXAlignment = Enum.TextXAlignment.Left
        navText.Font = (i == 1) and Enum.Font.GothamBold or Enum.Font.GothamMedium
        navText.TextSize = 13
        navText.ZIndex = 7
        navText.Parent = navBtn

        if i == 1 then
            activeNav = navBtn
            activeIndicator = indicator
            navBtn.BackgroundColor3 = Color3.fromRGB(48, 28, 58)
            navBtn.BackgroundTransparency = 0.15
        end

        navBtn.MouseEnter:Connect(function()
            if navBtn ~= activeNav then
                TweenService:Create(navBtn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(38, 26, 52), BackgroundTransparency = 0.2 }):Play()
            end
        end)
        navBtn.MouseLeave:Connect(function()
            if navBtn ~= activeNav then
                TweenService:Create(navBtn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(30, 22, 42), BackgroundTransparency = 0.4 }):Play()
            end
        end)

        navBtn.MouseButton1Click:Connect(function()
            for name, p in pairs(pages) do p.Visible = (name == tabName) end
            pageTitle.Text = tabName
            pageSub.Text = subtitles[tabName] or ""
            for _, btn in ipairs(navHolder:GetChildren()) do
                if btn:IsA("TextButton") then
                    btn.BackgroundColor3 = Color3.fromRGB(30, 22, 42)
                    btn.BackgroundTransparency = 0.4
                    for _, child in ipairs(btn:GetChildren()) do
                        if child:IsA("Frame") and child.Size == UDim2.new(0, 3, 0.6, 0) then
                            child.Visible = false
                        elseif child:IsA("TextLabel") then
                            if child.TextSize == 15 then
                                child.TextColor3 = Color3.fromRGB(185, 170, 205)
                            else
                                child.TextColor3 = Color3.fromRGB(200, 185, 215)
                                child.Font = Enum.Font.GothamMedium
                            end
                        end
                    end
                end
            end
            activeNav = navBtn
            activeIndicator = indicator
            navBtn.BackgroundColor3 = Color3.fromRGB(48, 28, 58)
            navBtn.BackgroundTransparency = 0.15
            indicator.Visible = true
            icon.TextColor3 = Config.AccentColor
            navText.TextColor3 = Color3.fromRGB(255, 225, 235)
            navText.Font = Enum.Font.GothamBold
        end)
    end

    local function makeCard(page, title)
        local card = Instance.new("Frame")
        card.Size = UDim2.new(1, -10, 0, 0)
        card.AutomaticSize = Enum.AutomaticSize.Y
        card.BackgroundColor3 = Color3.fromRGB(22, 15, 30)
        card.BackgroundTransparency = 0.18
        card.BorderSizePixel = 0
        card.ZIndex = 5
        card.Parent = page
        addCorner(card, 12)
        addStroke(card, Config.AccentColor, 0.86, 1)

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

        local headerRow = Instance.new("Frame")
        headerRow.Size = UDim2.new(1, 0, 0, 16)
        headerRow.BackgroundTransparency = 1
        headerRow.LayoutOrder = 1
        headerRow.Parent = card

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 6, 0, 6)
        dot.Position = UDim2.new(0, 0, 0.5, -3)
        dot.BackgroundColor3 = Config.AccentColor
        dot.BorderSizePixel = 0
        dot.Parent = headerRow
        addCorner(dot, 3)

        local tl = Instance.new("TextLabel")
        tl.Size = UDim2.new(1, -14, 1, 0)
        tl.Position = UDim2.new(0, 14, 0, 0)
        tl.BackgroundTransparency = 1
        tl.Text = string.upper(title or "")
        tl.TextColor3 = Config.AccentColor
        tl.Font = Enum.Font.GothamBold
        tl.TextSize = 10
        tl.TextXAlignment = Enum.TextXAlignment.Left
        tl.Parent = headerRow

        card:SetAttribute("RowOrder", 1)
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
        lbl.TextColor3 = Color3.fromRGB(232, 225, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local toggle = Instance.new("TextButton")
        toggle.Size = UDim2.new(0, 44, 0, 22)
        toggle.Position = UDim2.new(1, -44, 0.5, -11)
        toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(52, 42, 68)
        toggle.BackgroundTransparency = 0.05
        toggle.Text = ""
        toggle.AutoButtonColor = false
        toggle.Parent = row
        addCorner(toggle, 99)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 16, 0, 16)
        knob.Position = Config[key] and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.Parent = toggle
        addCorner(knob, 99)

        local function refresh()
            toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(52, 42, 68)
            knob.Position = Config[key] and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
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
        row.Size = UDim2.new(1, 0, 0, 48)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(232, 225, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 12
        lbl.Parent = row

        local valPill = Instance.new("Frame")
        valPill.Size = UDim2.new(0, 64, 0, 20)
        valPill.Position = UDim2.new(1, -64, 0, -1)
        valPill.BackgroundColor3 = Color3.fromRGB(36, 24, 48)
        valPill.BackgroundTransparency = 0.15
        valPill.BorderSizePixel = 0
        valPill.Parent = row
        addCorner(valPill, 6)

        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(1, 0, 1, 0)
        valLabel.BackgroundTransparency = 1
        valLabel.Text = (fmt or tostring)(Config[key])
        valLabel.TextColor3 = Config.AccentColor
        valLabel.Font = Enum.Font.GothamMedium
        valLabel.TextSize = 11
        valLabel.Parent = valPill

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, 0, 0, 5)
        track.Position = UDim2.new(0, 0, 0, 30)
        track.BackgroundColor3 = Color3.fromRGB(52, 42, 68)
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

        local thumb = Instance.new("Frame")
        thumb.Size = UDim2.new(0, 12, 0, 12)
        thumb.Position = UDim2.new(math.clamp(pct, 0, 1), -6, 0.5, -6)
        thumb.BackgroundColor3 = Color3.fromRGB(255, 235, 245)
        thumb.BorderSizePixel = 0
        thumb.ZIndex = 3
        thumb.Parent = track
        addCorner(thumb, 99)
        addStroke(thumb, Config.AccentColor, 0.1, 2)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 34)
        btn.Position = UDim2.new(0, 0, 0, 14)
        btn.BackgroundTransparency = 1
        btn.Text = ""
        btn.ZIndex = 6
        btn.Parent = row

        local function refresh()
            local rel = math.clamp((Config[key] - minV) / (maxV - minV), 0, 1)
            fill.Size = UDim2.new(rel, 0, 1, 0)
            thumb.Position = UDim2.new(rel, -6, 0.5, -6)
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
        lbl.TextColor3 = Color3.fromRGB(232, 225, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 130, 0, 24)
        btn.Position = UDim2.new(1, -130, 0.5, -12)
        btn.BackgroundColor3 = Color3.fromRGB(36, 24, 48)
        btn.BackgroundTransparency = 0.12
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)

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

    local function makeMouseBind(card, label, key)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundTransparency = 1
        addRow(card, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -140, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = label
        lbl.TextColor3 = Color3.fromRGB(232, 225, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 130, 0, 24)
        btn.Position = UDim2.new(1, -130, 0.5, -12)
        btn.BackgroundColor3 = Color3.fromRGB(36, 24, 48)
        btn.BackgroundTransparency = 0.12
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)

        local function refresh()
            btn.Text = Config[key].Name
        end
        table.insert(uiRefreshers, refresh)

        btn.MouseButton1Click:Connect(function()
            btn.Text = "..."
            local conn
            conn = UserInputService.InputBegan:Connect(function(input, gp)
                if gp then return end
                if input.UserInputType == Enum.UserInputType.MouseButton1
                    or input.UserInputType == Enum.UserInputType.MouseButton2
                    or input.UserInputType == Enum.UserInputType.MouseButton3 then
                    Config[key] = input.UserInputType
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
        lbl.TextColor3 = Color3.fromRGB(232, 225, 240)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 130, 0, 24)
        btn.Position = UDim2.new(1, -130, 0.5, -12)
        btn.BackgroundColor3 = Color3.fromRGB(36, 24, 48)
        btn.BackgroundTransparency = 0.12
        btn.Text = tostring(Config[key])
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)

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

    -- ================= HOME PAGE =================
    local homeCard = makeCard(pages["Home"], "Project Sakura")
    local titleRow = Instance.new("Frame")
    titleRow.Size = UDim2.new(1, 0, 0, 34)
    titleRow.BackgroundTransparency = 1
    addRow(homeCard, titleRow)

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, 0, 1, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "PROJECT SAKURA — 桜"
    titleLabel.TextColor3 = Color3.fromRGB(255, 220, 235)
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextSize = 20
    titleLabel.Parent = titleRow

    local descRow = Instance.new("Frame")
    descRow.Size = UDim2.new(1, 0, 0, 46)
    descRow.BackgroundTransparency = 1
    addRow(homeCard, descRow)

    local desc = Instance.new("TextLabel")
    desc.Size = UDim2.new(1, 0, 1, 0)
    desc.BackgroundTransparency = 1
    desc.Text = "Multi-game automation suite. Precision auto-parry, auto-feint (RMB), auto-dodge (Q), ESP with vertical HP bars, and fake-animation AP Breaker / Nuke."
    desc.TextColor3 = Color3.fromRGB(200, 190, 215)
    desc.TextXAlignment = Enum.TextXAlignment.Left
    desc.TextYAlignment = Enum.TextYAlignment.Top
    desc.TextWrapped = true
    desc.Font = Enum.Font.Gotham
    desc.TextSize = 12
    desc.Parent = descRow

    local gamesCard = makeCard(pages["Home"], "Supported Games")
    for _, g in ipairs(SUPPORTED_GAMES) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 26)
        row.BackgroundTransparency = 1
        addRow(gamesCard, row)

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 8, 0, 8)
        dot.Position = UDim2.new(0, 0, 0.5, -4)
        dot.BackgroundColor3 = Config.AccentColor
        dot.BorderSizePixel = 0
        dot.Parent = row
        addCorner(dot, 99)

        local nameLbl = Instance.new("TextLabel")
        nameLbl.Size = UDim2.new(0.6, -18, 1, 0)
        nameLbl.Position = UDim2.new(0, 18, 0, 0)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Text = g.name
        nameLbl.TextColor3 = Color3.fromRGB(235, 225, 245)
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.Font = Enum.Font.GothamMedium
        nameLbl.TextSize = 12
        nameLbl.Parent = row

        local statusLbl = Instance.new("TextLabel")
        statusLbl.Size = UDim2.new(0.4, 0, 1, 0)
        statusLbl.Position = UDim2.new(0.6, 0, 0, 0)
        statusLbl.BackgroundTransparency = 1
        statusLbl.Text = g.status
        statusLbl.TextColor3 = Config.AccentSecondary
        statusLbl.TextXAlignment = Enum.TextXAlignment.Right
        statusLbl.Font = Enum.Font.Gotham
        statusLbl.TextSize = 11
        statusLbl.Parent = row
    end

    local moreRow = Instance.new("Frame")
    moreRow.Size = UDim2.new(1, 0, 0, 20)
    moreRow.BackgroundTransparency = 1
    addRow(gamesCard, moreRow)

    local moreLbl = Instance.new("TextLabel")
    moreLbl.Size = UDim2.new(1, 0, 1, 0)
    moreLbl.BackgroundTransparency = 1
    moreLbl.Text = "More games coming in future updates."
    moreLbl.TextColor3 = Color3.fromRGB(150, 140, 170)
    moreLbl.TextXAlignment = Enum.TextXAlignment.Left
    moreLbl.Font = Enum.Font.Gotham
    moreLbl.TextSize = 11
    moreLbl.Parent = moreRow

    local patchCard = makeCard(pages["Home"], "Patch Notes")
    for idx, note in ipairs(PATCH_NOTES) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 20)
        row.BackgroundTransparency = 1
        addRow(patchCard, row)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = "•  " .. note
        lbl.TextColor3 = Color3.fromRGB(220, 210, 235)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 11
        lbl.Parent = row
    end

    -- ================= COMBAT PAGE =================
    local parryCard = makeCard(pages["Combat"], "Auto Parry (hit-timed)")
    makeToggle(parryCard, "Auto Parry (players + mobs)", "ParryEnabled")
    makeToggle(parryCard, "Aggressive Parry Spam", "ParryAggressive")
    makeSlider(parryCard, "Parry Distance", "ParryDistance", 5, 60, 1, function(v) return string.format("%.0f", v) end)
    makeSlider(parryCard, "Hit Ratio", "ParryHitRatio", 0.4, 1.0, 0.01, function(v) return string.format("%.2f", v) end)
    makeSlider(parryCard, "Lead Time", "ParryLeadTime", 0.0, 0.25, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(parryCard, "Tap Time", "ParryTapTime", 0.02, 0.12, 0.005, function(v) return string.format("%.3fs", v) end)
    makeSlider(parryCard, "Fallback Windup", "ParryFallbackWindup", 0.1, 1.0, 0.02, function(v) return string.format("%.2fs", v) end)
    makeSlider(parryCard, "Debounce", "ParryDebounce", 0.02, 0.2, 0.005, function(v) return string.format("%.3fs", v) end)

    local faintCard = makeCard(pages["Combat"], "Auto Feint")
    makeToggle(faintCard, "Auto Feint -> Parry", "FaintEnabled")
    makeSlider(faintCard, "Feint Delay", "FaintDelay", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)

    local dodgeCard = makeCard(pages["Combat"], "Auto Dodge")
    makeToggle(dodgeCard, "Auto Dodge", "DodgeEnabled")
    makeSlider(dodgeCard, "Dodge Threshold", "DodgeThreshold", 0.05, 1, 0.01, function(v) return string.format("%.2fs", v) end)
    makeSlider(dodgeCard, "Dodge Cooldown", "DodgeCooldown", 0.1, 2, 0.05, function(v) return string.format("%.2fs", v) end)
    makeSlider(dodgeCard, "Dodge Attack Speed", "DodgeAttackSpeed", 10, 100, 5, function(v) return string.format("%.0f", v) end)
    makeToggle(dodgeCard, "Auto Dodge Cancel", "DodgeCancelEnabled")
    makeSlider(dodgeCard, "Dodge Cancel Window", "DodgeCancelWindow", 0.02, 0.5, 0.01, function(v) return string.format("%.2fs", v) end)

    -- ================= ESP PAGE =================
    local espCard = makeCard(pages["ESP"], "ESP")
    makeToggle(espCard, "ESP Enabled", "ESPEnabled")
    makeToggle(espCard, "Show Name", "ESPShowName")
    makeToggle(espCard, "Show Level", "ESPShowLevel")
    makeToggle(espCard, "Show HP Numbers", "ESPShowHealth")
    makeToggle(espCard, "Show Distance", "ESPShowDistance")
    makeSlider(espCard, "ESP Max Distance", "ESPMaxDistance", 50, 1000, 10, function(v) return string.format("%.0fm", v) end)

    -- ================= AP PAGE =================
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
    makeToggle(apCard, "Anti Self-Parry Guard", "AntiSelfParryGuard")

    -- ================= CONFIG PAGE =================
    local keyCard = makeCard(pages["Config"], "Keybinds")
    makeKeybind(keyCard, "Parry Key (F)", "ParryKey")
    makeMouseBind(keyCard, "Feint Button (RMB)", "FaintButton")
    makeKeybind(keyCard, "Dodge Key (Q)", "DodgeKey")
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
    resetBtn.Size = UDim2.new(0, 170, 0, 30)
    resetBtn.Position = UDim2.new(0.5, -85, 0.5, -15)
    resetBtn.BackgroundColor3 = Color3.fromRGB(120, 32, 48)
    resetBtn.BackgroundTransparency = 0.15
    resetBtn.Text = "RESET CONFIG"
    resetBtn.TextColor3 = Color3.fromRGB(255, 225, 230)
    resetBtn.Font = Enum.Font.GothamBold
    resetBtn.TextSize = 11
    resetBtn.AutoButtonColor = false
    resetBtn.Parent = resetRow
    addCorner(resetBtn, 8)
    addStroke(resetBtn, Color3.fromRGB(255, 110, 130), 0.4, 1)

    resetBtn.MouseButton1Click:Connect(function()
        for k, v in pairs(DEFAULTS) do Config[k] = v end
        for _, fn in ipairs(uiRefreshers) do pcall(fn) end
        saveConfig()
        notify("Config reset to defaults.")
    end)

    local minimized = false
    closeBtn.MouseButton1Click:Connect(function()
        main.Visible = false
    end)
    minBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        main.Size = minimized and UDim2.new(0, 760, 0, 64) or UDim2.new(0, 760, 0, 580)
        sidebar.Visible = not minimized
        contentArea.Visible = not minimized
    end)

    task.spawn(function()
        while State.Running do
            task.wait(0.5)
            if not State.Running then break end
            fpsPill.Text = string.format("FPS %.0f", State.FPS)
            cachePill.Text = string.format("CACHE %d", #APBreaker.CachedAnims)
            local lockName = State.LockedTarget and State.LockedTarget.Name or "NONE"
            if #lockName > 10 then lockName = lockName:sub(1, 10) .. "..." end
            lockPill.Text = "LOCK " .. lockName
            footerStatus.Text = string.format(
                "Cache: %d\nTarget: %s\nGuard: %s",
                #APBreaker.CachedAnims,
                State.LockedTarget and State.LockedTarget.Name or "none",
                Config.AntiSelfParryGuard and "ON" or "OFF"
            )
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
    FireParry = fireParryTap,
    FireDodge = fireDodge,
    FireFaint = fireFaint,
    RefreshUnits = refreshUnits,
}

notify("Project Sakura v1.9 loaded. RShift hide, L lock.")
print("[Project Sakura] v1.9 loaded. GUI ready.")
