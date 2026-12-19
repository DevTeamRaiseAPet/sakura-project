-- Project Sakura v1.2 — Link Start Hub (final)
-- Client-side. Executor with VirtualInputManager + RunService required.
-- Changelog v1.2:
--   + Background image set to 96131470907279
--   + Complete Config tab (sliders + keybind rebind + reset)
--   + FPS-aware ESP throttling
--   + Input rate guard (SafeMode)
--   + Config persistence via writefile/readfile when available
--   + Target lock (click an ESP to lock)
--   + Toast notifications
--   + RightShift clean shutdown

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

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
    APBreakerEnabled = false,
    APBreakerInterval = 0.06,
    APBreakerKey = Enum.KeyCode.F,
    APNukeEnabled = false,
    APNukeBurst = 6,
    APNukeInterval = 0.025,
    APNukeCycle = 0.8,

    -- Misc
    Debug = false,
    SafeMode = true,
    AutoSave = true,
}

-- ============================================================
-- STATE
-- ============================================================
local State = {
    Character = nil, HRP = nil, Humanoid = nil,
    LastParry = 0, LastDodge = 0, LastFaint = 0, LastAPBreak = 0,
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

local function acquireCharacter(char)
    State.Character = char
    State.HRP = char:WaitForChild("HumanoidRootPart", 5)
    State.Humanoid = char:WaitForChild("Humanoid", 5)
end

if LocalPlayer.Character then acquireCharacter(LocalPlayer.Character) end
LocalPlayer.CharacterAdded:Connect(acquireCharacter)

-- Persistence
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
        elseif Config[k] ~= nil then
            Config[k] = v
        end
    end
end

loadConfig()

-- ============================================================
-- INPUT RATE GUARD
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
    task.wait(holdTime or 0.01)
    VirtualInputManager:SendKeyEvent(false, key, false, game)
    return true
end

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

    local hum = unit:FindFirstChildOfClass("Humanoid")
    if hum then
        for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
            local n = track.Name:lower()
            if n:find("deathblow") or n:find("telegraph")
                or n:find("parry") or n:find("attack") then
                return true
            end
        end
    end
    return false
end

local function getNearestTarget(maxDist)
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
    end

    local best, bestDist = nil, maxDist or Config.ParryDistance
    for _, unit in ipairs(Workspace:GetChildren()) do
        local hum = unit:FindFirstChildOfClass("Humanoid")
        if not hum or unit == State.Character then continue end
        if hum.Health <= 0 then continue end
        local root = unit:FindFirstChild("HumanoidRootPart") or unit:FindFirstChild("Head")
        if not root then continue end
        local dist = (root.Position - State.HRP.Position).Magnitude
        if dist <= bestDist and isTelegraphing(unit) then
            best, bestDist = unit, dist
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
    task.wait(Config.FaintDelay)
    fireParry()
    log("faint->parry")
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
    levelLabel.TextColor3 = Color3.fromRGB(255, 220, 230)
    levelLabel.TextStrokeTransparency = 0.6
    levelLabel.TextScaled = true
    levelLabel.Font = Enum.Font.Gotham
    levelLabel.Parent = container

    local distLabel = Instance.new("TextLabel")
    distLabel.Size = UDim2.new(1, 0, 0.20, 0)
    distLabel.Position = UDim2.new(0, 0, 0.50, 0)
    distLabel.BackgroundTransparency = 1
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
-- AP BREAKER / NUKE
-- ============================================================
local function runAPBreaker()
    if not Config.APBreakerEnabled then return end
    local t = now()
    if t - State.LastAPBreak < Config.APBreakerInterval then return end
    if not getNearestTarget(Config.ParryDistance) then return end
    State.LastAPBreak = t
    sendKey(Config.APBreakerKey, 0.008)
end

local function runAPNuke()
    if not Config.APNukeEnabled then return end
    if not getNearestTarget(Config.ParryDistance) then return end
    for _ = 1, Config.APNukeBurst do
        sendKey(Config.APBreakerKey, 0.006)
        task.wait(Config.APNukeInterval)
    end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
local heartbeat = RunService.Heartbeat:Connect(function(dt)
    if not State.Running then return end
    if not State.HRP or not State.HRP.Parent then return end

    if dt > 0 then
        local inst = 1 / dt
        State.FPS = State.FPS * 0.9 + inst * 0.1
    end

    local target = getNearestTarget(Config.ParryDistance)

    if Config.ParryEnabled and target then fireParry() end
    if Config.FaintEnabled and target then fireFaint() end

    if Config.DodgeEnabled and target then
        local root = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Head")
        if root then
            local dist = (root.Position - State.HRP.Position).Magnitude
            local eta = dist / 40
            if eta <= Config.DodgeThreshold then fireDodge() end
        end
    end

    if Config.DodgeCancelEnabled then
        if now() - State.LastDodge < Config.DodgeCancelWindow then
            sendKey(Config.DodgeCancelKey, 0.008)
        end
    end

    runAPBreaker()

    if Config.APNukeEnabled then
        local t = now()
        if t - State.LastAPBreak > Config.APNukeCycle then
            State.LastAPBreak = t
            task.spawn(runAPNuke)
        end
    end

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

    local toast = Instance.new("Frame")
    toast.Size = UDim2.new(0, 280, 0, 44)
    toast.Position = UDim2.new(1, -300, 0, 20 + (#notificationGui:GetChildren() * 50))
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
local function buildGUI()
    local screen = Instance.new("ScreenGui")
    screen.Name = "ProjectSakura"
    screen.ResetOnSpawn = false
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.Parent = PlayerGui
    State.GUI = screen

    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new(0, 560, 0, 480)
    main.Position = UDim2.new(0.5, -280, 0.5, -240)
    main.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    main.BackgroundTransparency = 0.06
    main.BorderSizePixel = 0
    main.Active = true
    main.Draggable = true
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

    local contentArea = Instance.new("ScrollingFrame")
    contentArea.Size = UDim2.new(1, -36, 1, -100)
    contentArea.Position = UDim2.new(0, 18, 0, 92)
    contentArea.BackgroundTransparency = 1
    contentArea.BorderSizePixel = 0
    contentArea.ScrollBarThickness = 3
    contentArea.ScrollBarImageColor3 = Config.AccentColor
    contentArea.ScrollBarImageTransparency = 0.4
    contentArea.CanvasSize = UDim2.new(0, 0, 0, 600)
    contentArea.ZIndex = 2
    contentArea.Parent = main

    local pages = {}
    local tabs = {"Combat", "ESP", "AP", "Config"}

    for i, tabName in ipairs(tabs) do
        local page = Instance.new("Frame")
        page.Name = tabName
        page.Size = UDim2.new(1, -8, 1, 0)
        page.BackgroundTransparency = 1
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

        toggle.MouseButton1Click:Connect(function()
            Config[key] = not Config[key]
            toggle.BackgroundColor3 = Config[key] and Config.AccentColor or Color3.fromRGB(60, 60, 70)
            TweenService:Create(knob, TweenInfo.new(0.12), {
                Position = Config[key] and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9),
            }):Play()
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
        btn.Size = UDim2.new(1, 0, 0, 20)
        btn.Position = UDim2.new(0, 0, 0, 20)
        btn.BackgroundTransparency = 1
        btn.Text = ""
        btn.Parent = row

        local dragging = false
        local function updateFromX(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            local val = minV + (maxV - minV) * rel
            if step then val = math.floor(val / step + 0.5) * step end
            Config[key] = val
            fill.Size = UDim2.new(rel, 0, 1, 0)
            valLabel.Text = (fmt or tostring)(val)
        end

        btn.InputBegan:Connect(function(input)
            if input.UserInputType
