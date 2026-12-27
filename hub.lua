--[[
    PROJECT SAKURA
    Version 1.0 - Dungeon UI & Configuration

    UI reference: RJR Hub screenshots supplied by user.

    Features:
      - Custom dark rounded UI
      - Sidebar navigation
      - Dungeon settings
      - Animated toggles
      - Island dropdown
      - Boat dropdown
      - Live player stats when exposed as ValueObjects
      - FPS and ping display
      - Save / Load / Reset configuration
      - Draggable window
      - Minimize / close
      - RightShift keybind

    Automation backends are not connected in this version.
]]

--==================================================
-- SERVICES
--==================================================

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

--==================================================
-- CONFIGURATION
--==================================================

local Defaults = {
    FullAutoDungeon = false,
    SelectedIsland = "All",
    FightSeaEvents = false,
    AutoUpgradeFruit = false,
    WalkOnWater = true,
    SelectedBoat = "The Sentinel",
    AutoBoost = true,
    ToggleKey = "RightShift"
}

local Config = {}

for key, value in pairs(Defaults) do
    Config[key] = value
end

local IslandOptions = {
    "All",
    "Burning",
    "Crystal",
    "Demonic",
    "Skyward"
}

local BoatOptions = {
    "Dinghy",
    "Miracle",
    "Sloop",
    "Brigade",
    "The Sentinel",
    "Grand Brigade",
    "Beast Hunter",
    "Guardian",
    "Lantern",
    "Sleigh"
}

local CONFIG_PATH = "ProjectSakura/config.json"

--==================================================
-- THEME
--==================================================

local Theme = {
    Background = Color3.fromRGB(14, 17, 24),
    Background2 = Color3.fromRGB(19, 23, 32),

    Sidebar = Color3.fromRGB(16, 20, 28),

    Panel = Color3.fromRGB(27, 33, 45),
    Panel2 = Color3.fromRGB(31, 37, 49),

    Selected = Color3.fromRGB(32, 45, 70),

    Accent = Color3.fromRGB(88, 139, 255),
    AccentHover = Color3.fromRGB(106, 154, 255),

    Text = Color3.fromRGB(232, 237, 247),
    Muted = Color3.fromRGB(150, 161, 179),

    Stroke = Color3.fromRGB(55, 66, 85),

    Green = Color3.fromRGB(112, 204, 150),
    Red = Color3.fromRGB(235, 105, 117)
}

--==================================================
-- UTILITIES
--==================================================

local function create(className, properties, parent)
    local object = Instance.new(className)

    for property, value in pairs(properties or {}) do
        object[property] = value
    end

    object.Parent = parent

    return object
end

local function corner(object, radius)
    create("UICorner", {
        CornerRadius = UDim.new(0, radius or 10)
    }, object)
end

local function outline(object, color, transparency)
    create("UIStroke", {
        Color = color or Theme.Stroke,
        Thickness = 1,
        Transparency = transparency or 0.5
    }, object)
end

local function animate(object, properties, duration)
    local tween = TweenService:Create(
        object,
        TweenInfo.new(
            duration or 0.18,
            Enum.EasingStyle.Quart,
            Enum.EasingDirection.Out
        ),
        properties
    )

    tween:Play()

    return tween
end

local function makeLabel(parent, text, size, color, position, dimensions, font)
    return create("TextLabel", {
        BackgroundTransparency = 1,

        Text = tostring(text),
        Font = font or Enum.Font.GothamMedium,
        TextSize = size or 12,

        TextColor3 = color or Theme.Text,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,

        Position = position or UDim2.new(),
        Size = dimensions or UDim2.new(1, 0, 0, 24),

        TextWrapped = true
    }, parent)
end

local function makeButton(parent, text, size, position, callback)
    local button = create("TextButton", {
        BackgroundColor3 = Theme.Panel2,

        BorderSizePixel = 0,

        Text = text,
        Font = Enum.Font.GothamMedium,
        TextSize = 11,

        TextColor3 = Theme.Text,

        Size = size,
        Position = position,

        AutoButtonColor = false
    }, parent)

    corner(button, 9)
    outline(button)

    button.MouseEnter:Connect(function()
        animate(button, {
            BackgroundColor3 = Theme.Selected
        })
    end)

    button.MouseLeave:Connect(function()
        animate(button, {
            BackgroundColor3 = Theme.Panel2
        })
    end)

    button.Activated:Connect(function()
        if callback then
            callback(button)
        end
    end)

    return button
end

local function makePanel(parent, height)
    local panel = create("Frame", {
        BackgroundColor3 = Theme.Panel,

        BorderSizePixel = 0,

        Size = UDim2.new(1, 0, 0, height)
    }, parent)

    corner(panel, 12)
    outline(panel)

    return panel
end

--==================================================
-- CONFIGURATION SAVE / LOAD
--==================================================

local function saveConfig()
    if type(writefile) ~= "function" then
        return false, "Executor file API unavailable."
    end

    local folderAvailable = false

    if type(isfolder) == "function" then
        local ok, result = pcall(isfolder, "ProjectSakura")
        folderAvailable = ok and result
    end

    if not folderAvailable and type(makefolder) == "function" then
        pcall(makefolder, "ProjectSakura")
    end

    local success, result = pcall(function()
        writefile(
            CONFIG_PATH,
            HttpService:JSONEncode(Config)
        )
    end)

    return success, result
end

local function loadConfig()
    if type(readfile) ~= "function" then
        return false, "Executor file API unavailable."
    end

    if type(isfile) == "function" then
        local ok, exists = pcall(isfile, CONFIG_PATH)

        if not ok or not exists then
            return false, "Configuration file not found."
        end
    end

    local success, result = pcall(function()
        return HttpService:JSONDecode(readfile(CONFIG_PATH))
    end)

    if not success or type(result) ~= "table" then
        return false, "Invalid configuration."
    end

    for key, default in pairs(Defaults) do
        local value = result[key]

        if type(value) == type(default) then
            Config[key] = value
        end
    end

    if not table.find(IslandOptions, Config.SelectedIsland) then
        Config.SelectedIsland = "All"
    end

    if not table.find(BoatOptions, Config.SelectedBoat) then
        Config.SelectedBoat = "The Sentinel"
    end

    return true
end

loadConfig()

--==================================================
-- GUI PARENT
--==================================================

local GuiParent = LocalPlayer:WaitForChild("PlayerGui")

pcall(function()
    if type(gethui) == "function" then
        GuiParent = gethui()
    end
end)

pcall(function()
    local old = GuiParent:FindFirstChild("ProjectSakura")

    if old then
        old:Destroy()
    end
end)

--==================================================
-- GUI ROOT
--==================================================

local ScreenGui = create("ScreenGui", {
    Name = "ProjectSakura",

    ResetOnSpawn = false,
    IgnoreGuiInset = true,

    DisplayOrder = 9999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, GuiParent)

local Main = create("Frame", {
    Name = "Main",

    AnchorPoint = Vector2.new(0.5, 0.5),

    Position = UDim2.fromScale(0.5, 0.5),

    Size = UDim2.fromOffset(630, 535),

    BackgroundColor3 = Theme.Background,

    BorderSizePixel = 0,

    ClipsDescendants = false
}, ScreenGui)

corner(Main, 17)
outline(Main, Theme.Stroke, 0.2)

local MainScale = create("UIScale", {
    Scale = 1
}, Main)

local camera = workspace.CurrentCamera

local function updateScale()
    if not camera then return end

    local viewport = camera.ViewportSize

    MainScale.Scale = math.clamp(
        math.min(
            (viewport.X - 30) / 630,
            (viewport.Y - 30) / 535
        ),
        0.55,
        1
    )
end

updateScale()

if camera then
    camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end

--==================================================
-- HEADER
--==================================================

local Header = create("Frame", {
    BackgroundColor3 = Theme.Background2,

    Size = UDim2.new(1, 0, 0, 47),

    BorderSizePixel = 0
}, Main)

corner(Header, 16)

local HeaderTitle = makeLabel(
    Header,
    "PROJECT SAKURA",
    14,
    Theme.Text,
    UDim2.fromOffset(15, 0),
    UDim2.fromOffset(145, 47),
    Enum.Font.GothamBold
)

local HeaderSection = makeLabel(
    Header,
    "Dungeon",
    12,
    Theme.Accent,
    UDim2.fromOffset(163, 0),
    UDim2.fromOffset(120, 47)
)

local HeaderVersion = makeLabel(
    Header,
    "v1.0",
    10,
    Theme.Muted,
    UDim2.new(1, -115, 0, 0),
    UDim2.fromOffset(45, 47)
)

HeaderVersion.TextXAlignment = Enum.TextXAlignment.Right

local Minimized = false

local MinimizeButton = makeButton(
    Header,
    "—",
    UDim2.fromOffset(29, 29),
    UDim2.new(1, -66, 0, 9),
    function()
        Minimized = not Minimized

        Main.Size = Minimized
            and UDim2.fromOffset(630, 47)
            or UDim2.fromOffset(630, 535)

        Body.Visible = not Minimized
        Footer.Visible = not Minimized

        MinimizeButton.Text = Minimized and "+" or "—"
    end
)

local CloseButton = makeButton(
    Header,
    "×",
    UDim2.fromOffset(29, 29),
    UDim2.new(1, -32, 0, 9),
    function()
        ScreenGui:Destroy()
    end
)

--==================================================
-- DRAG WINDOW
--==================================================

local dragging = false
local dragStart
local startPosition

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then

        dragging = true
        dragStart = input.Position
        startPosition = Main.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if not dragging then return end

    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then

        local delta = input.Position - dragStart

        Main.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then

        dragging = false
    end
end)

--==================================================
-- BODY
--==================================================

Body = create("Frame", {
    Name = "Body",

    BackgroundTransparency = 1,

    Position = UDim2.fromOffset(0, 53),

    Size = UDim2.new(1, 0, 1, -83)
}, Main)

--==================================================
-- SIDEBAR
--==================================================

local Sidebar = create("Frame", {
    BackgroundColor3 = Theme.Sidebar,

    Position = UDim2.fromOffset(8, 0),

    Size = UDim2.new(0, 137, 1, 0),

    BorderSizePixel = 0
}, Body)

corner(Sidebar, 12)

local SidebarLayout = create("UIListLayout", {
    Padding = UDim.new(0, 7),
    SortOrder = Enum.SortOrder.LayoutOrder
}, Sidebar)

create("UIPadding", {
    PaddingTop = UDim.new(0, 9),
    PaddingLeft = UDim.new(0, 7),
    PaddingRight = UDim.new(0, 7)
}, Sidebar)

local Navigation = {
    "Dungeon",
    "Team",
    "Combat",
    "Relics",
    "Webhook",
    "Settings"
}

local ActiveTab = "Dungeon"
local Pages = {}
local TabButtons = {}

--==================================================
-- MAIN CONTENT
--==================================================

local Content = create("Frame", {
    BackgroundTransparency = 1,

    Position = UDim2.fromOffset(153, 0),

    Size = UDim2.new(1, -161, 1, 0)
}, Body)

local function createPage(name)
    local page = create("ScrollingFrame", {
        Name = name,

        BackgroundTransparency = 1,

        BorderSizePixel = 0,

        Size = UDim2.fromScale(1, 1),

        CanvasSize = UDim2.new(),

        AutomaticCanvasSize = Enum.AutomaticSize.Y,

        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,

        Visible = false
    }, Content)

    local inner = create("Frame", {
        BackgroundTransparency = 1,

        Size = UDim2.new(1, -8, 0, 0),

        AutomaticSize = Enum.AutomaticSize.Y
    }, page)

    create("UIListLayout", {
        Padding = UDim.new(0, 9),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, inner)

    Pages[name] = {
        Frame = page,
        Inner = inner
    }

    return inner
end

local function switchTab(name)
    ActiveTab = name

    HeaderSection.Text = name

    for tabName, page in pairs(Pages) do
        page.Frame.Visible = tabName == name
    end

    for tabName, button in pairs(TabButtons) do
        local selected = tabName == name

        button.BackgroundColor3 = selected
            and Theme.Selected
            or Theme.Sidebar

        button.TextColor3 = selected
            and Theme.Text
            or Theme.Muted
    end
end

for index, name in ipairs(Navigation) do
    local button = makeButton(
        Sidebar,
        name,
        UDim2.new(1, 0, 0, 37),
        UDim2.new(),
        function()
            switchTab(name)
        end
    )

    button.LayoutOrder = index
    button.BackgroundColor3 = name == "Dungeon"
        and Theme.Selected
        or Theme.Sidebar

    button.TextColor3 = name == "Dungeon"
        and Theme.Text
        or Theme.Muted

    button.TextXAlignment = Enum.TextXAlignment.Left

    create("UIPadding", {
        PaddingLeft = UDim.new(0, 13)
    }, button)

    TabButtons[name] = button
end

--==================================================
-- PAGES
--==================================================

local DungeonPage = createPage("Dungeon")
local TeamPage = createPage("Team")
local CombatPage = createPage("Combat")
local RelicsPage = createPage("Relics")
local WebhookPage = createPage("Webhook")
local SettingsPage = createPage("Settings")

--==================================================
-- STATUS CARD
--==================================================

local StatusCard = makePanel(DungeonPage, 74)

local StatusCaption = makeLabel(
    StatusCard,
    "Status",
    10,
    Theme.Muted,
    UDim2.fromOffset(15, 9),
    UDim2.new(1, -30, 0, 17)
)

local StatusValue = makeLabel(
    StatusCard,
    "Stopped",
    17,
    Theme.Text,
    UDim2.fromOffset(15, 29),
    UDim2.new(1, -30, 0, 28),
    Enum.Font.GothamBold
)

--==================================================
-- LIVE STAT CARDS
--==================================================

local StatsContainer = create("Frame", {
    BackgroundTransparency = 1,

    Size = UDim2.new(1, 0, 0, 125)
}, DungeonPage)

local StatsGrid = create("UIGridLayout", {
    CellSize = UDim2.new(0.25, -6, 0, 58),

    CellPadding = UDim2.fromOffset(6, 7),

    FillDirectionMaxCells = 4,

    SortOrder = Enum.SortOrder.LayoutOrder
}, StatsContainer)

local StatDefinitions = {
    {
        Name = "Relic Dust",
        Aliases = {"relicdust", "relic dust"}
    },
    {
        Name = "Relics",
        Aliases = {"relics"}
    },
    {
        Name = "Beli",
        Aliases = {"beli", "money"}
    },
    {
        Name = "Fragments",
        Aliases = {"fragments", "fragment"}
    },
    {
        Name = "Wins",
        Aliases = {"wins", "win"}
    },
    {
        Name = "Rank",
        Aliases = {"rank"}
    },
    {
        Name = "Chests",
        Aliases = {"chests", "chest"}
    },
    {
        Name = "Shards",
        Aliases = {"shards", "shard"}
    }
}

local StatLabels = {}

for index, definition in ipairs(StatDefinitions) do
    local card = create("Frame", {
        BackgroundColor3 = Theme.Background2,
        BorderSizePixel = 0
    }, StatsContainer)

    corner(card, 11)
    outline(card)

    makeLabel(
        card,
        definition.Name,
        9,
        Theme.Muted,
        UDim2.fromOffset(10, 5),
        UDim2.new(1, -17, 0, 18)
    )

    local value = makeLabel(
        card,
        "—",
        13,
        Theme.Text,
        UDim2.fromOffset(10, 25),
        UDim2.new(1, -17, 0, 25),
        Enum.Font.GothamBold
    )

    StatLabels[index] = value
end

--==================================================
-- READ PLAYER STATS
--==================================================

local function readStat(aliases)
    local folders = {
        LocalPlayer:FindFirstChild("leaderstats"),
        LocalPlayer:FindFirstChild("Data")
    }

    for _, folder in ipairs(folders) do
        if folder then
            for _, object in ipairs(folder:GetDescendants()) do
                if object:IsA("ValueBase") then
                    local name = string.lower(object.Name)

                    for _, alias in ipairs(aliases) do
                        if name == alias then
                            return tostring(object.Value)
                        end
                    end
                end
            end
        end
    end

    return "—"
end

local function updateStats()
    for index, definition in ipairs(StatDefinitions) do
        StatLabels[index].Text = readStat(definition.Aliases)
    end
end

--==================================================
-- SECTION TITLE
--==================================================

local SectionTitle = makeLabel(
    DungeonPage,
    "Dungeon",
    11,
    Theme.Muted,
    UDim2.new(),
    UDim2.new(1, 0, 0, 20),
    Enum.Font.GothamBold
)

--==================================================
-- TOGGLE COMPONENT
--==================================================

local function createToggle(parent, name, key, initial)
    local row = create("Frame", {
        BackgroundColor3 = Theme.Background2,
        BorderSizePixel = 0,

        Size = UDim2.new(1, 0, 0, 44)
    }, parent)

    corner(row, 11)
    outline(row)

    makeLabel(
        row,
        name,
        11,
        Theme.Text,
        UDim2.fromOffset(14, 0),
        UDim2.new(1, -75, 1, 0)
    )

    local track = create("Frame", {
        BackgroundColor3 = initial
            and Theme.Accent
            or Color3.fromRGB(65, 72, 85),

        Position = UDim2.new(1, -54, 0.5, -10),

        Size = UDim2.fromOffset(40, 20)
    }, row)

    corner(track, 20)

    local knob = create("Frame", {
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),

        Position = initial
            and UDim2.new(1, -18, 0.5, -7)
            or UDim2.new(0, 4, 0.5, -7),

        Size = UDim2.fromOffset(14, 14)
    }, track)

    corner(knob, 20)

    local hitbox = create("TextButton", {
        BackgroundTransparency = 1,

        Text = "",

        Size = UDim2.new(1, 0, 1, 0)
    }, track)

    local function refresh()
        local enabled = Config[key] == true

        animate(track, {
            BackgroundColor3 = enabled
                and Theme.Accent
                or Color3.fromRGB(65, 72, 85)
        })

        animate(knob, {
            Position = enabled
                and UDim2.new(1, -18, 0.5, -7)
                or UDim2.new(0, 4, 0.5, -7)
        })
    end

    hitbox.Activated:Connect(function()
        Config[key] = not Config[key]

        refresh()
        saveConfig()
    end)

    refresh()

    return {
        Row = row,
        Refresh = refresh
    }
end

--==================================================
-- DROPDOWN COMPONENT
--==================================================

local OpenDropdown = nil

local function closeDropdown()
    if OpenDropdown then
        OpenDropdown:Destroy()
        OpenDropdown = nil
    end
end

local function createDropdown(parent, title, key, options)
    local row = create("Frame", {
        BackgroundColor3 = Theme.Background2,
        BorderSizePixel = 0,

        Size = UDim2.new(1, 0, 0, 44),

        ZIndex = 2
    }, parent)

    corner(row, 11)
    outline(row)

    makeLabel(
        row,
        title,
        11,
        Theme.Text,
        UDim2.fromOffset(14, 0),
        UDim2.new(0.5, -10, 1, 0)
    )

    local selectButton = create("TextButton", {
        BackgroundColor3 = Color3.fromRGB(19, 22, 30),

        Size = UDim2.new(0.46, 0, 0, 30),

        Position = UDim2.new(0.52, 0, 0.5, -15),

        Text = "",

        BorderSizePixel = 0,

        AutoButtonColor = false,

        ZIndex = 3
    }, row)

    corner(selectButton, 9)
    outline(selectButton, Theme.Stroke, 0.3)

    local selectedText = makeLabel(
        selectButton,
        Config[key],
        10,
        Theme.Text,
        UDim2.fromOffset(10, 0),
        UDim2.new(1, -30, 1, 0)
    )

    selectedText.ZIndex = 4

    local arrow = makeLabel(
        selectButton,
        "⌄",
        17,
        Theme.Muted,
        UDim2.new(1, -25, 0, 0),
        UDim2.fromOffset(20, 30)
    )

    arrow.TextXAlignment = Enum.TextXAlignment.Center
    arrow.ZIndex = 4

    selectButton.Activated:Connect(function()
        closeDropdown()

        local popup = create("ScrollingFrame", {
            BackgroundColor3 = Theme.Panel,

            BorderSizePixel = 0,

            Position = UDim2.fromOffset(
                selectButton.AbsolutePosition.X,
                selectButton.AbsolutePosition.Y + 34
            ),

            Size = UDim2.fromOffset(
                selectButton.AbsoluteSize.X,
                math.min(#options * 33, 198)
            ),

            CanvasSize = UDim2.new(),

            AutomaticCanvasSize = Enum.AutomaticSize.Y,

            ScrollBarThickness = 2,
            ScrollBarImageColor3 = Theme.Accent,

            ZIndex = 20
        }, ScreenGui)

        corner(popup, 10)
        outline(popup, Theme.Stroke, 0.1)

        OpenDropdown = popup

        create("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder
        }, popup)

        create("UIPadding", {
            PaddingTop = UDim.new(0, 4),
            PaddingBottom = UDim.new(0, 4),
            PaddingLeft = UDim.new(0, 4),
            PaddingRight = UDim.new(0, 4)
        }, popup)

        for index, option in ipairs(options) do
            local optionButton = create("TextButton", {
                BackgroundColor3 = Config[key] == option
                    and Theme.Selected
                    or Theme.Panel,

                BorderSizePixel = 0,

                Size = UDim2.new(1, -8, 0, 30),

                Text = option,

                TextColor3 = Theme.Text,

                TextSize = 10,
                Font = Enum.Font.GothamMedium,

                AutoButtonColor = false,

                LayoutOrder = index,

                ZIndex = 21
            }, popup)

            corner(optionButton, 7)

            optionButton.Activated:Connect(function()
                Config[key] = option
                selectedText.Text = option

                closeDropdown()
                saveConfig()
            end)
        end
    end)

    return row
end

--==================================================
-- DUNGEON CONTROLS
--==================================================

createToggle(
    DungeonPage,
    "Full Auto Dungeon",
    "FullAutoDungeon",
    Config.FullAutoDungeon
)

createDropdown(
    DungeonPage,
    "Select Islands",
    "SelectedIsland",
    IslandOptions
)

createToggle(
    DungeonPage,
    "Fight Sea Events on the Way",
    "FightSeaEvents",
    Config.FightSeaEvents
)

createToggle(
    DungeonPage,
    "Auto Upgrade Fruit",
    "AutoUpgradeFruit",
    Config.AutoUpgradeFruit
)

createToggle(
    DungeonPage,
    "Walk on Water",
    "WalkOnWater",
    Config.WalkOnWater
)

createDropdown(
    DungeonPage,
    "Boat",
    "SelectedBoat",
    BoatOptions
)

createToggle(
    DungeonPage,
    "Auto Boost",
    "AutoBoost",
    Config.AutoBoost
)

--==================================================
-- OTHER TAB CONTENT
-- Controls for these tabs have not been supplied
--==================================================

local function createPendingPage(parent, section)
    local panel = makePanel(parent, 90)

    makeLabel(
        panel,
        section,
        13,
        Theme.Text,
        UDim2.fromOffset(14, 11),
        UDim2.new(1, -28, 0, 24),
        Enum.Font.GothamBold
    )

    makeLabel(
        panel,
        "No controls configured from the reference screenshots yet.",
        10,
        Theme.Muted,
        UDim2.fromOffset(14, 40),
        UDim2.new(1, -28, 0, 35)
    )
end

createPendingPage(TeamPage, "Team")
createPendingPage(CombatPage, "Combat")
createPendingPage(RelicsPage, "Relics")
createPendingPage(WebhookPage, "Webhook")

--==================================================
-- SETTINGS
--==================================================

local SettingsHeading = makeLabel(
    SettingsPage,
    "Configuration",
    11,
    Theme.Muted,
    UDim2.new(),
    UDim2.new(1, 0, 0, 20)
)

local function settingsButton(name, callback)
    return makeButton(
        SettingsPage,
        name,
        UDim2.new(1, 0, 0, 39),
        UDim2.new(),
        callback
    )
end

local function settingsNotice(text)
    StatusValue.Text = text
end

settingsButton("Save Configuration", function()
    local success = saveConfig()

    settingsNotice(
        success and "Config Saved"
        or "Save API Unavailable"
    )
end)

settingsButton("Load Configuration", function()
    local success = loadConfig()

    settingsNotice(
        success and "Config Loaded"
        or "Config Not Found"
    )

    if success then
        ScreenGui:Destroy()
        -- Reloading the script rebuilds controls from saved settings.
    end
end)

settingsButton("Reset Configuration", function()
    for key, value in pairs(Defaults) do
        Config[key] = value
    end

    saveConfig()

    ScreenGui:Destroy()
end)

local keyPanel = makePanel(SettingsPage, 55)

makeLabel(
    keyPanel,
    "Toggle GUI",
    11,
    Theme.Text,
    UDim2.fromOffset(13, 0),
    UDim2.new(0.6, 0, 1, 0)
)

makeLabel(
    keyPanel,
    "RightShift",
    10,
    Theme.Accent,
    UDim2.new(0.6, 0, 0, 0),
    UDim2.new(0.35, 0, 1, 0)
)

--==================================================
-- FOOTER
--==================================================

Footer = create("Frame", {
    BackgroundColor3 = Theme.Background2,

    Position = UDim2.new(0, 8, 1, -27),

    Size = UDim2.new(1, -16, 0, 20),

    BorderSizePixel = 0
}, Main)

corner(Footer, 7)

local FooterText = makeLabel(
    Footer,
    "IDLE",
    9,
    Theme.Muted,
    UDim2.fromOffset(10, 0),
    UDim2.new(1, -20, 1, 0)
)

--==================================================
-- STATUS
--==================================================

local function updateStatus()
    if Config.FullAutoDungeon then
        StatusValue.Text = "Configured"
        FooterText.Text = "SETTINGS ONLY  /  AUTOMATION NOT CONNECTED"
    else
        StatusValue.Text = "Stopped"
        FooterText.Text = "IDLE  /  SETTINGS SAVED LOCALLY"
    end
end

--==================================================
-- FPS / PING
--==================================================

local frames = 0
local fps = 0
local lastFPSUpdate = os.clock()

RunService.RenderStepped:Connect(function()
    frames += 1

    local now = os.clock()

    if now - lastFPSUpdate >= 1 then
        fps = frames
        frames = 0
        lastFPSUpdate = now
    end
end)

local function getPing()
    local success, result = pcall(function()
        local network = Stats.Network
        local serverStats = network.ServerStatsItem
        local ping = serverStats["Data Ping"]

        return ping:GetValueString()
    end)

    return success and result or "N/A"
end

--==================================================
-- MAIN REFRESH LOOP
--==================================================

task.spawn(function()
    while ScreenGui.Parent do
        updateStats()
        updateStatus()

        local ping = getPing()

        FooterText.Text = string.format(
            "%s  /  FPS: %d  /  PING: %s",
            Config.FullAutoDungeon
                and "CONFIGURED"
                or "IDLE",

            fps,

            ping
        )

        task.wait(1)
    end
end)

--==================================================
-- KEYBIND
--==================================================

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end

    if input.KeyCode == Enum.KeyCode.RightShift then
        if ScreenGui.Parent then
            Main.Visible = not Main.Visible
        end
    end
end)

--==================================================
-- INITIALIZATION
--==================================================

switchTab("Dungeon")
updateStats()
updateStatus()

print("----------------------------------")
print("       PROJECT SAKURA V1")
print("----------------------------------")
print("UI initialized.")
print("Selected island: " .. Config.SelectedIsland)
print("Selected boat: " .. Config.SelectedBoat)
print("Toggle key: RightShift")
print("Configuration: " .. CONFIG_PATH)
print("----------------------------------")
