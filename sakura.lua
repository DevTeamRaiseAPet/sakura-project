-- Project Sakura v1.9 — Multi-Game Hub
-- Fixes: Player parry detection (player Animatrons + CharacterAdded observer + remote/attribute hooks)
-- Adds: Home tab (first tab) with title, supported games, patch notes, status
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
    LastParryTapAt = 0,
}

local UnitCache = { list = {}, lastScan = 0 }
local UnitObservers = {}
local UnitAttackTracks = {}
local UnitAttrActive = {}
local UnitRemoteAttackTime = {}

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

    -- Player characters: any non-excluded Action+ anim is an attack candidate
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
        -- For players, accept any non-excluded animation as potential attack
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

-- Re-observe player characters on spawn (fixes "doesn't parry players")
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

-- Attribute change hook on all workspace models for telegraph attributes
local function hookAttrModel(model)
    if isLocalModel(model) then return end
    model.AttributeChanged:Connect(function(attr)
        if attr == "Deathblow" or attr == "Telegraph" or attr == "Parryable" or attr == "Attacking" then
            if hasAttributeTelegraph and hasAttributeTelegraph(model) then
                fireParryTap()
            end
        end
    end)
end

-- ============================================================
-- DETECTION
-- ============================================================
function hasAttributeTelegraph(unit)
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
