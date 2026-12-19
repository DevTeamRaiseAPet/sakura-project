local function createESP(unit)
    local hum = unit:FindFirstChildOfClass("Humanoid")
    local head = unit:FindFirstChild("Head") or unit:FindFirstChild("HumanoidRootPart")
    if not hum or not head then return end

    local bb = Instance.new("BillboardGui")
    bb.Name = "SakuraESP"
    bb.Size = UDim2.new(0, 150, 0, 68)
    bb.StudsOffset = Vector3.new(0, 3.2, 0)
    bb.AlwaysOnTop = true
    bb.Adornee = head
    bb.Parent = head

    local barBg = Instance.new("Frame")
    barBg.Name = "HPBarBg"
    barBg.Size = UDim2.new(0, 7, 0, 46)
    barBg.Position = UDim2.new(0, 2, 0.5, -23)
    barBg.BackgroundColor3 = Color3.fromRGB(24, 22, 30)
    barBg.BackgroundTransparency = 0.2
    barBg.BorderSizePixel = 0
    barBg.Parent = bb
    Instance.new("UICorner", barBg).CornerRadius = UDim.new(0, 2)
    local st = Instance.new("UIStroke", barBg)
    st.Color = Color3.fromRGB(255, 255, 255)
    st.Transparency = 0.55

    local barFill = Instance.new("Frame")
    barFill.Name = "HPBarFill"
    barFill.AnchorPoint = Vector2.new(0, 1)
    barFill.Position = UDim2.new(0, 0, 1, 0)
    barFill.Size = UDim2.new(1, 0, 1, 0)
    barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg
    Instance.new("UICorner", barFill).CornerRadius = UDim.new(0, 2)

    local info = Instance.new("Frame")
    info.Size = UDim2.new(1, -20, 1, -8)
    info.Position = UDim2.new(0, 14, 0, 4)
    info.BackgroundTransparency = 1
    info.Parent = bb

    local function mkLabel(y, h, font)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, h)
        l.Position = UDim2.new(0, 0, 0, y)
        l.BackgroundTransparency = 1
        l.TextStrokeTransparency = 0.55
        l.TextScaled = true
        l.Font = font
        l.Parent = info
        return l
    end

    local nameL = mkLabel(0, 18, Enum.Font.GothamBold)
    nameL.Text = unit.Name
    nameL.TextColor3 = Config.ESPTextColor

    local lvlL = mkLabel(18, 16, Enum.Font.GothamMedium)
    lvlL.TextColor3 = Color3.fromRGB(255, 220, 230)

    local hpL = mkLabel(34, 18, Enum.Font.GothamMedium)
    hpL.TextColor3 = Color3.fromRGB(255, 255, 255)

    local click = Instance.new("TextButton")
    click.Size = UDim2.new(1, 0, 1, 0)
    click.BackgroundTransparency = 1
    click.Text = ""
    click.Parent = bb
    click.MouseButton1Click:Connect(function()
        if isLocalModel(unit) then return end
        State.LockedTarget = (State.LockedTarget == unit) and nil or unit
    end)

    return {
        billboard = bb,
        barFill = barFill,
        nameLabel = nameL,
        levelLabel = lvlL,
        hpLabel = hpL,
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
        if plr and plr.DisplayName and plr.DisplayName ~= "" then name = plr.DisplayName end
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
    Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 10)
    local stroke = Instance.new("UIStroke", toast)
    stroke.Color = Config.AccentColor
    stroke.Transparency = 0.55
    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(0, 3, 1, -12)
    accent.Position = UDim2.new(0, 8, 0, 6)
    accent.BackgroundColor3 = Config.AccentColor
    accent.BorderSizePixel = 0
    accent.Parent = toast
    Instance.new("UICorner", accent).CornerRadius = UDim.new(1, 0)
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

local function addCorner(p, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = p
    return c
end

local function addStroke(p, color, tr, th)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Transparency = tr or 0
    s.Thickness = th or 1
    s.Parent = p
    return s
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
    bgImage.Size = UDim2.new(1, 0, 1, 0)
    bgImage.BackgroundTransparency = 1
    bgImage.Image = Config.BackgroundImageId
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

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 64)
    header.BackgroundColor3 = Color3.fromRGB(18, 12, 24)
    header.BackgroundTransparency = 0.22
    header.BorderSizePixel = 0
    header.ZIndex = 4
    header.Parent = main

    local brandIcon = Instance.new("Frame")
    brandIcon.Size = UDim2.new(0, 38, 0, 38)
    brandIcon.Position = UDim2.new(0, 18, 0.5, -19)
    brandIcon.BackgroundColor3 = Config.AccentColor
    brandIcon.BorderSizePixel = 0
    brandIcon.ZIndex = 6
    brandIcon.Parent = header
    addCorner(brandIcon, 11)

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

    local function makeWinBtn(text)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 30, 0, 28)
        b.BackgroundColor3 = Color3.fromRGB(30, 20, 40)
        b.Text = text
        b.TextColor3 = Color3.fromRGB(220, 200, 230)
        b.Font = Enum.Font.GothamMedium
        b.TextSize = 14
        b.AutoButtonColor = false
        b.ZIndex = 7
        b.Parent = header
        addCorner(b, 8)
        addStroke(b, Color3.fromRGB(255, 180, 210), 0.8, 1)
        return b
    end

    local closeBtn = makeWinBtn("✕")
    closeBtn.Position = UDim2.new(1, -42, 0.5, -14)
    local minBtn = makeWinBtn("—")
    minBtn.Position = UDim2.new(1, -80, 0.5, -14)

    local dragging = false
    local dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)

    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 172, 1, -84)
    sidebar.Position = UDim2.new(0, 16, 0, 74)
    sidebar.BackgroundColor3 = Color3.fromRGB(20, 14, 28)
    sidebar.BackgroundTransparency = 0.22
    sidebar.BorderSizePixel = 0
    sidebar.ZIndex = 4
    sidebar.Parent = main
    addCorner(sidebar, 12)
    addStroke(sidebar, Color3.fromRGB(255, 150, 185), 0.85, 1)

    local navHolder = Instance.new("Frame")
    navHolder.Size = UDim2.new(1, -16, 0, 280)
    navHolder.Position = UDim2.new(0, 8, 0, 14)
    navHolder.BackgroundTransparency = 1
    navHolder.ZIndex = 5
    navHolder.Parent = sidebar
    local navLayout = Instance.new("UIListLayout")
    navLayout.FillDirection = Enum.FillDirection.Vertical
    navLayout.Padding = UDim.new(0, 6)
    navLayout.SortOrder = Enum.SortOrder.LayoutOrder
    navLayout.Parent = navHolder

    local footerStatus = Instance.new("TextLabel")
    footerStatus.Size = UDim2.new(1, -16, 0, 60)
    footerStatus.Position = UDim2.new(0, 8, 1, -76)
    footerStatus.BackgroundColor3 = Color3.fromRGB(28, 20, 38)
    footerStatus.BackgroundTransparency = 0.25
    footerStatus.TextColor3 = Color3.fromRGB(190, 180, 205)
    footerStatus.TextXAlignment = Enum.TextXAlignment.Left
    footerStatus.TextYAlignment = Enum.TextYAlignment.Top
    footerStatus.Font = Enum.Font.Gotham
    footerStatus.TextSize = 10
    footerStatus.ZIndex = 5
    footerStatus.Parent = sidebar
    addCorner(footerStatus, 10)
    addStroke(footerStatus, Color3.fromRGB(255, 150, 185), 0.88, 1)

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
    local activeNav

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
        local lay = Instance.new("UIListLayout")
        lay.FillDirection = Enum.FillDirection.Vertical
        lay.Padding = UDim.new(0, 10)
        lay.SortOrder = Enum.SortOrder.LayoutOrder
        lay.Parent = page

        local navBtn = Instance.new("TextButton")
        navBtn.Size = UDim2.new(1, 0, 0, 40)
        navBtn.BackgroundColor3 = (i == 1) and Color3.fromRGB(48, 28, 58) or Color3.fromRGB(30, 22, 42)
        navBtn.BackgroundTransparency = (i == 1) and 0.15 or 0.4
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

        if i == 1 then activeNav = navBtn end

        navBtn.MouseButton1Click:Connect(function()
            for name, p in pairs(pages) do p.Visible = (name == tabName) end
            pageTitle.Text = tabName
            pageSub.Text = subtitles[tabName] or ""
            for _, btn in ipairs(navHolder:GetChildren()) do
                if btn:IsA("TextButton") then
                    btn.BackgroundColor3 = Color3.fromRGB(30, 22, 42)
                    btn.BackgroundTransparency = 0.4
                    local ind = btn:FindFirstChildOfClass("Frame")
                    if ind then ind.Visible = false end
                    local ic = btn:FindFirstChild("Icon")
                    local tx = btn:FindFirstChild("Txt")
                end
            end
            activeNav = navBtn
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
        local lay = Instance.new("UIListLayout")
        lay.FillDirection = Enum.FillDirection.Vertical
        lay.Padding = UDim.new(0, 8)
        lay.SortOrder = Enum.SortOrder.LayoutOrder
        lay.Parent = card
        local tl = Instance.new("TextLabel")
        tl.Size = UDim2.new(1, 0, 0, 16)
        tl.BackgroundTransparency = 1
        tl.Text = string.upper(title or "")
        tl.TextColor3 = Config.AccentColor
        tl.Font = Enum.Font.GothamBold
        tl.TextSize = 10
        tl.TextXAlignment = Enum.TextXAlignment.Left
        tl.LayoutOrder = 1
        tl.Parent = card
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
        local valLabel = Instance.new("TextLabel")
        valLabel.Size = UDim2.new(0, 64, 0, 20)
        valLabel.Position = UDim2.new(1, -64, 0, -1)
        valLabel.BackgroundColor3 = Color3.fromRGB(36, 24, 48)
        valLabel.Text = (fmt or tostring)(Config[key])
        valLabel.TextColor3 = Config.AccentColor
        valLabel.Font = Enum.Font.GothamMedium
        valLabel.TextSize = 11
        valLabel.Parent = row
        addCorner(valLabel, 6)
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
            valLabel.Text = (fmt or tostring)(Config[key])
        end
        table.insert(uiRefreshers, refresh)
        local drag = false
        local function upd(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            local val = minV + (maxV - minV) * rel
            if step then val = math.floor(val / step + 0.5) * step end
            Config[key] = val
            refresh()
        end
        btn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                drag = true
                upd(input.Position.X)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                upd(input.Position.X)
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if drag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                drag = false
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
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)
        table.insert(uiRefreshers, function() btn.Text = Config[key].Name end)
        btn.MouseButton1Click:Connect(function()
            btn.Text = "..."
            local conn
            conn = UserInputService.InputBegan:Connect(function(input, gp)
                if gp then return end
                if input.UserInputType == Enum.UserInputType.Keyboard then
                    Config[key] = input.KeyCode
                    btn.Text = input.KeyCode.Name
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
        btn.Text = Config[key].Name
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)
        table.insert(uiRefreshers, function() btn.Text = Config[key].Name end)
        btn.MouseButton1Click:Connect(function()
            btn.Text = "..."
            local conn
            conn = UserInputService.InputBegan:Connect(function(input, gp)
                if gp then return end
                if input.UserInputType == Enum.UserInputType.MouseButton1
                    or input.UserInputType == Enum.UserInputType.MouseButton2
                    or input.UserInputType == Enum.UserInputType.MouseButton3 then
                    Config[key] = input.UserInputType
                    btn.Text = input.UserInputType.Name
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
        btn.Text = tostring(Config[key])
        btn.TextColor3 = Config.AccentColor
        btn.Font = Enum.Font.GothamMedium
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = row
        addCorner(btn, 6)
        addStroke(btn, Config.AccentColor, 0.7, 1)
        table.insert(uiRefreshers, function() btn.Text = tostring(Config[key]) end)
        btn.MouseButton1Click:Connect(function()
            local idx = table.find(options, Config[key]) or 0
            idx = (idx % #options) + 1
            Config[key] = options[idx]
            btn.Text = tostring(Config[key])
            saveConfig()
        end)
    end

    -- HOME
    local homeCard = makeCard(pages["Home"], "Project Sakura")
    local hTitle = Instance.new("TextLabel")
    hTitle.Size = UDim2.new(1, 0, 0, 30)
    hTitle.BackgroundTransparency = 1
    hTitle.Text = "PROJECT SAKURA — 桜"
    hTitle.TextColor3 = Color3.fromRGB(255, 220, 235)
    hTitle.TextXAlignment = Enum.TextXAlignment.Left
    hTitle.Font = Enum.Font.GothamBold
    hTitle.TextSize = 20
    addRow(homeCard, hTitle)

    local hDesc = Instance.new("TextLabel")
    hDesc.Size = UDim2.new(1, 0, 0, 42)
    hDesc.BackgroundTransparency = 1
    hDesc.Text = "Multi-game automation suite. Precision auto-parry, auto-feint (RMB), auto-dodge (Q), ESP with vertical HP bars, and fake-animation AP Breaker / Nuke."
    hDesc.TextColor3 = Color3.fromRGB(200, 190, 215)
    hDesc.TextXAlignment = Enum.TextXAlignment.Left
    hDesc.TextYAlignment = Enum.TextYAlignment.Top
    hDesc.TextWrapped = true
    hDesc.Font = Enum.Font.Gotham
    hDesc.TextSize = 12
    addRow(homeCard, hDesc)

    local gamesCard = makeCard(pages["Home"], "Supported Games")
    for _, g in ipairs(SUPPORTED_GAMES) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundTransparency = 1
        addRow(gamesCard, row)
        local n = Instance.new("TextLabel")
        n.Size = UDim2.new(0.6, 0, 1, 0)
        n.BackgroundTransparency = 1
        n.Text = "•  " .. g.name
        n.TextColor3 = Color3.fromRGB(235, 225, 245)
        n.TextXAlignment = Enum.TextXAlignment.Left
        n.Font = Enum.Font.GothamMedium
        n.TextSize = 12
        n.Parent = row
        local s = Instance.new("TextLabel")
        s.Size = UDim2.new(0.4, 0, 1, 0)
        s.Position = UDim2.new(0.6, 0, 0, 0)
        s.BackgroundTransparency = 1
        s.Text = g.status
        s.TextColor3 = Config.AccentSecondary
        s.TextXAlignment = Enum.TextXAlignment.Right
        s.Font = Enum.Font.Gotham
        s.TextSize = 11
        s.Parent = row
    end
    local moreLbl = Instance.new("TextLabel")
    moreLbl.Size = UDim2.new(1, 0, 0, 18)
    moreLbl.BackgroundTransparency = 1
    moreLbl.Text = "More games coming in future updates."
    moreLbl.TextColor3 = Color3.fromRGB(150, 140, 170)
    moreLbl.TextXAlignment = Enum.TextXAlignment.Left
    moreLbl.Font = Enum.Font.Gotham
    moreLbl.TextSize = 11
    addRow(gamesCard, moreLbl)

    local patchCard = makeCard(pages["Home"], "Patch Notes")
    for _, note in ipairs(PATCH_NOTES) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 20)
        row.BackgroundTransparency = 1
        addRow(patchCard, row)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 1, 0)
        l.BackgroundTransparency = 1
        l.Text = "•  " .. note
        l.TextColor3 = Color3.fromRGB(220, 210, 235)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Font = Enum.Font.Gotham
        l.TextSize = 11
        l.Parent = row
    end

    -- COMBAT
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

    -- ESP
    local espCard = makeCard(pages["ESP"], "ESP")
    makeToggle(espCard, "ESP Enabled", "ESPEnabled")
    makeToggle(espCard, "Show Name", "ESPShowName")
    makeToggle(espCard, "Show Level", "ESPShowLevel")
    makeToggle(espCard, "Show HP Numbers", "ESPShowHealth")
    makeToggle(espCard, "Show Distance", "ESPShowDistance")
    makeSlider(espCard, "ESP Max Distance", "ESPMaxDistance", 50, 1000, 10, function(v) return string.format("%.0fm", v) end)

    -- AP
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

    -- CONFIG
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
    closeBtn.MouseButton1Click:Connect(function() main.Visible = false end)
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
            footerStatus.Text = string.format("Cache: %d\nTarget: %s\nGuard: %s",
                #APBreaker.CachedAnims,
                State.LockedTarget and State.LockedTarget.Name or "none",
                Config.AntiSelfParryGuard and "ON" or "OFF")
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
