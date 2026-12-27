--[[
    SAKURA HUB
    Blox Fruits - Sea Dungeon Companion
    UI: rounded Sakura theme
    Toggle UI: RightShift

    Features:
      - Dungeon / entrance / portal scanner
      - Key and boss detection
      - Optional ESP markers
      - Auto-refresh scanner
      - Manual two-key run tracker
      - Six-dungeon fruit and boss guide
      - Draggable interface
      - Responsive UI scaling

    This version uses client-visible Workspace objects.
]]

--// SERVICES

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

local Player = Players.LocalPlayer

--// CONFIGURATION

local Config = {
    ScanInterval = 5,
    AutoScan = true,
    ESP = true,
    Visible = true,
    Keybind = Enum.KeyCode.RightShift
}

local Theme = {
    Background = Color3.fromRGB(17, 13, 25),
    Sidebar = Color3.fromRGB(23, 18, 33),
    Panel = Color3.fromRGB(30, 23, 43),
    Card = Color3.fromRGB(38, 29, 52),
    CardHover = Color3.fromRGB(49, 36, 64),
    Accent = Color3.fromRGB(236, 145, 190),
    AccentDark = Color3.fromRGB(176, 99, 150),
    Text = Color3.fromRGB(250, 230, 242),
    Muted = Color3.fromRGB(174, 153, 182),
    Outline = Color3.fromRGB(76, 57, 84),
    Green = Color3.fromRGB(134, 219, 171),
    Yellow = Color3.fromRGB(247, 204, 129),
    Red = Color3.fromRGB(245, 128, 148)
}

--// DUNGEON DATABASE

local Dungeons = {
    {
        Name = "SKYWARD",
        Fruit = "Light",
        Boss = "The Fallen Seraph",
        Entrance = "Skyward Entrance"
    },
    {
        Name = "SKYWARD",
        Fruit = "Eagle",
        Boss = "Terror of the Skies",
        Entrance = "Skyward Entrance"
    },
    {
        Name = "DEMONIC",
        Fruit = "Pain",
        Boss = "The Silent Martyr",
        Entrance = "Demonic Entrance"
    },
    {
        Name = "DEMONIC",
        Fruit = "Dark",
        Boss = "The Abyss Walker",
        Entrance = "Demonic Entrance"
    },
    {
        Name = "CRYSTAL",
        Fruit = "Ice",
        Boss = "The Frost Warden",
        Entrance = "Crystal Entrance"
    },
    {
        Name = "BURNING",
        Fruit = "Flame",
        Boss = "The Ashen Tyrant",
        Entrance = "Burning Entrance"
    },
    {
        Name = "DRAGONIC",
        Fruit = "Dragon",
        Boss = "Aetherion",
        Entrance = "Burning Entrance"
    },
    {
        Name = "VENOM",
        Fruit = "Venom",
        Boss = "Noxious",
        Entrance = "Demonic Entrance"
    }
}

local KnownBosses = {
    "The Fallen Seraph",
    "Terror of the Skies",
    "The Silent Martyr",
    "The Abyss Walker",
    "The Frost Warden",
    "The Ashen Tyrant",
    "Aetherion",
    "Noxious"
}

local UpgradeableFruits = {
    Dark = true,
    Dragon = true,
    Eagle = true,
    Flame = true,
    Ice = true,
    Light = true,
    Pain = true,
    Venom = true
}

--// STATE

local Running = true
local CurrentPage = "Overview"

local FoundObjects = {}
local Markers = {}

local TimerStartedAt = nil
local TimerElapsed = 0
local LastRun = nil
local KeysCollected = 0

local AutoScan = Config.AutoScan
local ESPEnabled = Config.ESP

--// UTILITY FUNCTIONS

local function create(className, properties, parent)
    local object = Instance.new(className)

    for property, value in pairs(properties or {}) do
        object[property] = value
    end

    object.Parent = parent

    return object
end

local function round(object, radius)
    create("UICorner", {
        CornerRadius = UDim.new(0, radius or 12)
    }, object)
end

local function outline(object, color, transparency)
    create("UIStroke", {
        Color = color or Theme.Outline,
        Thickness = 1,
        Transparency = transparency or 0
    }, object)
end

local function tween(object, properties, duration)
    TweenService:Create(
        object,
        TweenInfo.new(
            duration or 0.2,
            Enum.EasingStyle.Quart,
            Enum.EasingDirection.Out
        ),
        properties
    ):Play()
end

local function label(parent, text, size, color, position, dimensions)
    return create("TextLabel", {
        BackgroundTransparency = 1,
        Text = text or "",
        Font = Enum.Font.GothamMedium,
        TextSize = size or 13,
        TextColor3 = color or Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        Position = position or UDim2.new(),
        Size = dimensions or UDim2.new(1, 0, 0, 24),
        TextWrapped = true
    }, parent)
end

local function button(parent, text, callback, width)
    local btn = create("TextButton", {
        BackgroundColor3 = Theme.Card,
        AutoButtonColor = false,
        Text = text,
        Font = Enum.Font.GothamSemibold,
        TextSize = 12,
        TextColor3 = Theme.Text,
        Size = UDim2.new(width or 1, 0, 0, 36)
    }, parent)

    round(btn, 11)
    outline(btn)

    btn.MouseEnter:Connect(function()
        tween(btn, {
            BackgroundColor3 = Theme.CardHover
        })
    end)

    btn.MouseLeave:Connect(function()
        tween(btn, {
            BackgroundColor3 = Theme.Card
        })
    end)

    btn.Activated:Connect(function()
        if callback then
            callback(btn)
        end
    end)

    return btn
end

local function clearChildren(parent)
    for _, child in ipairs(parent:GetChildren()) do
        child:Destroy()
    end
end

local function notify(message)
    if not Running then
        return
    end

    local notification = create("Frame", {
        BackgroundColor3 = Theme.Card,
        Size = UDim2.fromOffset(270, 54),
        Position = UDim2.new(1, 290, 0, 25),
        AnchorPoint = Vector2.new(1, 0)
    }, ScreenGui)

    round(notification, 13)
    outline(notification, Theme.Accent)

    create("Frame", {
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 3, 0.6, 0),
        Position = UDim2.new(0, 0, 0.2, 0)
    }, notification)

    label(
        notification,
        "SAKURA  /  NOTIFICATION",
        9,
        Theme.Accent,
        UDim2.new(0, 13, 0, 5),
        UDim2.new(1, -22, 0, 15)
    )

    label(
        notification,
        message,
        11,
        Theme.Text,
        UDim2.new(0, 13, 0, 23),
        UDim2.new(1, -22, 0, 24)
    )

    tween(notification, {
        Position = UDim2.new(1, -20, 0, 25)
    }, 0.35)

    task.delay(2.7, function()
        if notification.Parent then
            tween(notification, {
                Position = UDim2.new(1, 290, 0, 25)
            }, 0.3)

            task.wait(0.35)

            if notification.Parent then
                notification:Destroy()
            end
        end
    end)
end

--// GUI ROOT

local ScreenGui = create("ScreenGui", {
    Name = "SakuraSeaDungeonHub",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, nil)

local guiParent

pcall(function()
    if typeof(gethui) == "function" then
        guiParent = gethui()
    end
end)

if not guiParent then
    guiParent = CoreGui
end

ScreenGui.Parent = guiParent

--// MAIN WINDOW

local Main = create("Frame", {
    Name = "Main",
    BackgroundColor3 = Theme.Background,
    Size = UDim2.fromOffset(720, 500),
    Position = UDim2.new(0.5, -360, 0.5, -250),
    ClipsDescendants = true
}, ScreenGui)

round(Main, 19)
outline(Main, Theme.Outline)

local Scale = create("UIScale", {
    Scale = 1
}, Main)

local Camera = Workspace.CurrentCamera

local function updateScale()
    if not Camera then
        return
    end

    local viewport = Camera.ViewportSize

    Scale.Scale = math.clamp(
        math.min(viewport.X / 900, viewport.Y / 650),
        0.65,
        1
    )
end

updateScale()

if Camera then
    Camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end

--// HEADER

local Header = create("Frame", {
    BackgroundColor3 = Theme.Sidebar,
    Size = UDim2.new(1, 0, 0, 55)
}, Main)

label(
    Header,
    "SAKURA",
    19,
    Theme.Accent,
    UDim2.new(0, 20, 0, 7),
    UDim2.fromOffset(115, 23)
)

label(
    Header,
    "SEA DUNGEON HUB  /  BETA",
    9,
    Theme.Muted,
    UDim2.new(0, 21, 0, 31),
    UDim2.fromOffset(200, 15)
)

local StatusDot = create("Frame", {
    BackgroundColor3 = Theme.Green,
    Size = UDim2.fromOffset(7, 7),
    Position = UDim2.new(1, -110, 0, 24)
}, Header)

round(StatusDot, 10)

label(
    Header,
    "CLIENT ACTIVE",
    9,
    Theme.Muted,
    UDim2.new(1, -96, 0, 16),
    UDim2.fromOffset(85, 24)
)

local CloseButton = button(
    Header,
    "×",
    function()
        Main.Visible = false
        Config.Visible = false
    end,
    0
)

CloseButton.Size = UDim2.fromOffset(32, 32)
CloseButton.Position = UDim2.new(1, -44, 0, 11)
CloseButton.TextSize = 19
CloseButton.TextColor3 = Theme.Accent

--// DRAGGING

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

UIS.InputChanged:Connect(function(input)
    if not dragging then
        return
    end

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

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then

        dragging = false
    end
end)

--// SIDEBAR

local Sidebar = create("Frame", {
    BackgroundColor3 = Theme.Sidebar,
    Position = UDim2.fromOffset(12, 65),
    Size = UDim2.new(0, 142, 1, -77)
}, Main)

round(Sidebar, 14)

label(
    Sidebar,
    "NAVIGATION",
    9,
    Theme.Muted,
    UDim2.new(0, 13, 0, 14),
    UDim2.new(1, -25, 0, 20)
)

--// CONTENT

local Content = create("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(164, 65),
    Size = UDim2.new(1, -176, 1, -77)
}, Main)

local Pages = {}
local TabButtons = {}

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

    create("UIPadding", {
        PaddingTop = UDim.new(0, 4),
        PaddingBottom = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 4),
        PaddingRight = UDim.new(0, 7)
    }, page)

    create("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, page)

    Pages[name] = page

    return page
end

local function card(parent, title, description, height)
    local panel = create("Frame", {
        BackgroundColor3 = Theme.Panel,
        Size = UDim2.new(1, 0, 0, height or 100)
    }, parent)

    round(panel, 14)
    outline(panel)

    label(
        panel,
        title,
        13,
        Theme.Accent,
        UDim2.new(0, 14, 0, 9),
        UDim2.new(1, -28, 0, 23)
    )

    label(
        panel,
        description,
        11,
        Theme.Muted,
        UDim2.new(0, 14, 0, 34),
        UDim2.new(1, -28, 1, -42)
    )

    return panel
end

local function actionRow(parent, definitions)
    local row = create("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 40)
    }, parent)

    local count = #definitions
    local spacing = 8
    local buttonWidth = (1 - spacing * (count - 1) / 100) / count

    for index, definition in ipairs(definitions) do
        local btn = button(
            row,
            definition.Text,
            definition.Callback,
            buttonWidth
        )

        btn.Position = UDim2.new(
            (index - 1) * buttonWidth,
            (index - 1) * spacing,
            0,
            0
        )
    end

    return row
end

local function showPage(name)
    CurrentPage = name

    for pageName, page in pairs(Pages) do
        page.Visible = pageName == name
    end

    for pageName, tab in pairs(TabButtons) do
        local selected = pageName == name

        tween(tab, {
            BackgroundColor3 = selected
                and Theme.AccentDark
                or Theme.Card
        })

        tab.TextColor3 = selected
            and Theme.Text
            or Theme.Muted
    end
end

local function createTab(name, index)
    local tab = button(Sidebar, name, function()
        showPage(name)
    end, 1)

    tab.Size = UDim2.new(1, -16, 0, 35)
    tab.Position = UDim2.new(0, 8, 0, 43 + (index - 1) * 42)
    tab.TextXAlignment = Enum.TextXAlignment.Left
    tab.TextSize = 11

    local padding = create("UIPadding", {
        PaddingLeft = UDim.new(0, 12)
    }, tab)

    TabButtons[name] = tab
end

--// PAGES

local Overview = createPage("Overview")
local Scanner = createPage("Scanner")
local FruitGuide = createPage("Fruit Guide")
local RunTracker = createPage("Run Tracker")
local Strategy = createPage("Strategy")
local Settings = createPage("Settings")

createTab("Overview", 1)
createTab("Scanner", 2)
createTab("Fruit Guide", 3)
createTab("Run Tracker", 4)
createTab("Strategy", 5)
createTab("Settings", 6)

--// OVERVIEW

card(
    Overview,
    "WELCOME TO SAKURA",
    "A Sea Dungeon companion designed to keep your runs organized. Use the sidebar to access tracking, scanning and fruit information.",
    93
)

local OverviewStatus = card(
    Overview,
    "PLAYER STATUS",
    "Loading player information...",
    106
)

local PlayerStatus = OverviewStatus:FindFirstChildOfClass("TextLabel")

local function getPlayerFruit()
    local data = Player:FindFirstChild("Data")

    if data then
        for _, name in ipairs({"DevilFruit", "Fruit"}) do
            local value = data:FindFirstChild(name)

            if value and value:IsA("StringValue") then
                if value.Value ~= "" then
                    return value.Value
                end
            end
        end
    end

    return "Unknown"
end

local function updateOverview()
    local fruit = getPlayerFruit()
    local eligible = UpgradeableFruits[fruit] == true

    PlayerStatus.Text = string.format(
        "Player: %s\nFruit: %s\nUpgrade reward eligibility: %s\nPlayers in server: %d",
        Player.Name,
        fruit,
        eligible and "Eligible fruit" or
            (fruit == "Unknown" and "Unknown" or "Reduced rewards"),
        #Players:GetPlayers()
    )
end

updateOverview()

card(
    Overview,
    "SEA DUNGEON FLOW",
    "01 / Find an entrance in the Third Sea\n02 / Defeat the player copies\n03 / Enter the opened portal\n04 / Collect two keys\n05 / Extract or challenge the boss",
    143
)

card(
    Overview,
    "IMPORTANT",
    "A party can contain up to four players. Failed boss attempts cost half the accumulated rewards. The grade improves with faster key collection.",
    105
)

--// SCANNER

local ScannerStatus = card(
    Scanner,
    "SCANNER STATUS",
    "Waiting for first scan...",
    75
)

local ScannerStatusText = ScannerStatus:FindFirstChildOfClass("TextLabel")

local ScanResults = card(
    Scanner,
    "DETECTED OBJECTS",
    "Nothing scanned yet.",
    200
)

local ScanResultsText = ScanResults:FindFirstChildOfClass("TextLabel")
ScanResultsText.TextYAlignment = Enum.TextYAlignment.Top

local function getCharacterRoot()
    local character = Player.Character

    if not character then
        return nil
    end

    return character:FindFirstChild("HumanoidRootPart")
end

local function classifyName(name, isModel)
    local lower = string.lower(name)

    for _, boss in ipairs(KnownBosses) do
        if string.find(lower, string.lower(boss), 1, true) then
            return "BOSS"
        end
    end

    if string.find(lower, "entrance", 1, true) then
        return "ENTRANCE"
    end

    if string.find(lower, "portal", 1, true) then
        return "PORTAL"
    end

    if string.find(lower, "key", 1, true) then
        return "KEY"
    end

    if isModel then
        for _, dungeon in ipairs({
            "skyward",
            "demonic",
            "crystal",
            "burning",
            "dragonic",
            "venom"
        }) do
            if string.find(lower, dungeon, 1, true) then
                return "DUNGEON"
            end
        end
    end

    return nil
end

local function getObjectPart(object)
    if object:IsA("BasePart") then
        return object
    end

    if object:IsA("Model") then
        return object.PrimaryPart
            or object:FindFirstChildWhichIsA("BasePart", true)
    end

    return nil
end

local function hasClassifiedAncestor(object)
    local current = object.Parent

    while current and current ~= Workspace do
        if current:IsA("Model") or current:IsA("BasePart") then
            if classifyName(current.Name, current:IsA("Model")) then
                return true
            end
        end

        current = current.Parent
    end

    return false
end

local function clearMarkers()
    for _, marker in ipairs(Markers) do
        if marker and marker.Parent then
            marker:Destroy()
        end
    end

    table.clear(Markers)
end

local function getKindColor(kind)
    if kind == "ENTRANCE" then
        return Theme.Accent
    elseif kind == "PORTAL" then
        return Color3.fromRGB(174, 143, 255)
    elseif kind == "KEY" then
        return Theme.Green
    elseif kind == "BOSS" then
        return Theme.Red
    else
        return Theme.Yellow
    end
end

local function createMarker(entry)
    if not entry.Object or not entry.Object.Parent then
        return
    end

    local color = getKindColor(entry.Kind)

    local highlight = create("Highlight", {
        Adornee = entry.Object,
        FillColor = color,
        OutlineColor = color,
        FillTransparency = 0.78,
        OutlineTransparency = 0.1,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    }, ScreenGui)

    table.insert(Markers, highlight)

    local billboard = create("BillboardGui", {
        Adornee = entry.Part,
        AlwaysOnTop = true,
        Size = UDim2.fromOffset(170, 35),
        StudsOffset = Vector3.new(0, 3, 0),
        MaxDistance = 1500
    }, ScreenGui)

    table.insert(Markers, billboard)

    local background = create("Frame", {
        BackgroundColor3 = Theme.Background,
        BackgroundTransparency = 0.12,
        Size = UDim2.fromScale(1, 1)
    }, billboard)

    round(background, 9)
    outline(background, color)

    label(
        background,
        entry.Kind .. "  /  " .. entry.Name,
        10,
        color,
        UDim2.new(0, 7, 0, 0),
        UDim2.new(1, -14, 1, 0)
    )
end

local function updateScanText()
    if not ScanResultsText then
        return
    end

    local lines = {}

    for index = 1, math.min(#FoundObjects, 12) do
        local entry = FoundObjects[index]

        table.insert(lines, string.format(
            "%02d  [%s]  %s  /  %d studs",
            index,
            entry.Kind,
            entry.Name,
            math.floor(entry.Distance)
        ))
    end

    if #FoundObjects == 0 then
        ScanResultsText.Text =
            "No matching objects found.\n\nTry scanning again inside the dungeon or near its entrance.\n\nObject names may differ from their displayed game names."
    else
        ScanResultsText.Text = table.concat(lines, "\n")
    end

    ScannerStatusText.Text = string.format(
        "Last scan: %s\nDetected: %d matching objects\nESP: %s  |  Auto scan: %s",
        os.date("%H:%M:%S"),
        #FoundObjects,
        ESPEnabled and "ON" or "OFF",
        AutoScan and "ON" or "OFF"
    )
end

local function scanWorkspace()
    if not Running then
        return
    end

    local root = getCharacterRoot()

    if not root then
        ScannerStatusText.Text = "Waiting for character..."
        return
    end

    table.clear(FoundObjects)

    for _, object in ipairs(Workspace:GetDescendants()) do
        if object:IsA("Model") or object:IsA("BasePart") then
            local kind = classifyName(object.Name, object:IsA("Model"))

            if kind then
                if not (object:IsA("BasePart") and hasClassifiedAncestor(object)) then
                    local part = getObjectPart(object)

                    if part then
                        local distance = (root.Position - part.Position).Magnitude

                        table.insert(FoundObjects, {
                            Object = object,
                            Part = part,
                            Name = object.Name,
                            Kind = kind,
                            Distance = distance
                        })
                    end
                end
            end
        end
    end

    table.sort(FoundObjects, function(a, b)
        return a.Distance < b.Distance
    end)

    clearMarkers()

    if ESPEnabled then
        for _, entry in ipairs(FoundObjects) do
            createMarker(entry)
        end
    end

    updateScanText()
end

local ScanNow = button(Scanner, "SCAN NOW", function()
    scanWorkspace()
    notify("Workspace scan completed.")
end)

local EspToggle = button(Scanner, "ESP: ON", function(btn)
    ESPEnabled = not ESPEnabled

    btn.Text = "ESP: " .. (ESPEnabled and "ON" or "OFF")

    if ESPEnabled then
        scanWorkspace()
    else
        clearMarkers()
    end
end)

local AutoToggle = button(Scanner, "AUTO SCAN: ON", function(btn)
    AutoScan = not AutoScan

    btn.Text = "AUTO SCAN: " .. (AutoScan and "ON" or "OFF")
end)

actionRow(Scanner, {
    {
        Text = "SCAN NOW",
        Callback = function()
            scanWorkspace()
            notify("Scan completed.")
        end
    },
    {
        Text = "ESP: ON",
        Callback = function(btn)
            ESPEnabled = not ESPEnabled

            btn.Text = "ESP: " .. (ESPEnabled and "ON" or "OFF")

            if ESPEnabled then
                scanWorkspace()
            else
                clearMarkers()
            end
        end
    }
})

actionRow(Scanner, {
    {
        Text = "AUTO SCAN: ON",
        Callback = function(btn)
            AutoScan = not AutoScan
            btn.Text = "AUTO SCAN: " .. (AutoScan and "ON" or "OFF")
        end
    },
    {
        Text = "CLEAR MARKERS",
        Callback = function()
            clearMarkers()
            notify("Markers cleared.")
        end
    }
})

--// FRUIT GUIDE

card(
    FruitGuide,
    "PRISMATIC FRUIT ROUTES",
    "The required fruit must match the corresponding dungeon boss to obtain its Prismatic Shard.",
    73
)

local function addFruitEntry(fruit, dungeon, boss)
    local entry = create("Frame", {
        BackgroundColor3 = Theme.Panel,
        Size = UDim2.new(1, 0, 0, 65)
    }, FruitGuide)

    round(entry, 12)
    outline(entry)

    label(
        entry,
        fruit,
        13,
        Theme.Accent,
        UDim2.new(0, 13, 0, 7),
        UDim2.new(0.35, 0, 0, 20)
    )

    label(
        entry,
        dungeon .. "  /  " .. boss,
        10,
        Theme.Text,
        UDim2.new(0, 13, 0, 31),
        UDim2.new(1, -25, 0, 23)
    )
end

addFruitEntry("LIGHT", "SKYWARD", "The Fallen Seraph")
addFruitEntry("EAGLE", "SKYWARD", "Terror of the Skies")
addFruitEntry("PAIN", "DEMONIC", "The Silent Martyr")
addFruitEntry("DARK", "DEMONIC", "The Abyss Walker")
addFruitEntry("ICE", "CRYSTAL", "The Frost Warden")
addFruitEntry("FLAME", "BURNING", "The Ashen Tyrant")
addFruitEntry("DRAGON", "DRAGONIC", "Aetherion")
addFruitEntry("VENOM", "VENOM", "Noxious")

card(
    FruitGuide,
    "SPECIAL ENTRANCES",
    "DRAGONIC: Appears through Burning when the portal becomes diamond-shaped.\n\nVENOM: Appears through Demonic, identifiable by its purple skull appearance.\n\nThe matching fruit is recommended for each special dungeon.",
    120
)

card(
    FruitGuide,
    "REWARD ELIGIBILITY",
    "Upgradeable fruits: Dark, Dragon, Eagle, Flame, Ice, Light, Pain and Venom.\n\nThe current guide reports a 50% reward reduction when using another fruit.",
    105
)

--// RUN TRACKER

local TimerDisplay = create("Frame", {
    BackgroundColor3 = Theme.Panel,
    Size = UDim2.new(1, 0, 0, 125)
}, RunTracker)

round(TimerDisplay, 15)
outline(TimerDisplay)

label(
    TimerDisplay,
    "CURRENT DUNGEON RUN",
    10,
    Theme.Muted,
    UDim2.new(0, 14, 0, 12),
    UDim2.new(1, -28, 0, 20)
)

local TimerText = label(
    TimerDisplay,
    "00:00.0",
    34,
    Theme.Accent,
    UDim2.new(0, 14, 0, 37),
    UDim2.new(1, -28, 0, 55)
)

local TimerStateText = label(
    TimerDisplay,
    "NOT STARTED",
    9,
    Theme.Muted,
    UDim2.new(0, 15, 0, 96),
    UDim2.new(1, -28, 0, 17)
)

local function getElapsed()
    if TimerStartedAt then
        return TimerElapsed + (os.clock() - TimerStartedAt)
    end

    return TimerElapsed
end

local function formatTime(seconds)
    local minutes = math.floor(seconds / 60)
    local wholeSeconds = math.floor(seconds % 60)
    local tenths = math.floor((seconds % 1) * 10)

    return string.format(
        "%02d:%02d.%d",
        minutes,
        wholeSeconds,
        tenths
    )
end

local function updateTimer()
    TimerText.Text = formatTime(getElapsed())

    TimerStateText.Text = TimerStartedAt
        and "RUN IN PROGRESS"
        or "TIMER PAUSED"
end

actionRow(RunTracker, {
    {
        Text = "START / RESUME",
        Callback = function()
            if not TimerStartedAt then
                TimerStartedAt = os.clock()
                notify("Dungeon timer started.")
            end

            updateTimer()
        end
    },
    {
        Text = "PAUSE",
        Callback = function()
            if TimerStartedAt then
                TimerElapsed = getElapsed()
                TimerStartedAt = nil
            end

            updateTimer()
        end
    }
})

actionRow(RunTracker, {
    {
        Text = "RESET RUN",
        Callback = function()
            TimerStartedAt = nil
            TimerElapsed = 0
            KeysCollected = 0
            updateTimer()
            notify("Run tracker reset.")
        end
    },
    {
        Text = "BANK / EXTRACT",
        Callback = function()
            local elapsed = getElapsed()

            LastRun = {
                Time = elapsed,
                Keys = KeysCollected
            }

            TimerElapsed = elapsed
            TimerStartedAt = nil

            updateTimer()
            notify("Run recorded: " .. formatTime(elapsed))
        end
    }
})

local KeyDisplay = card(
    RunTracker,
    "KEY PROGRESS",
    "Keys collected: 0 / 2\n\nUse the buttons when you actually collect a key.",
    92
)

local KeyText = KeyDisplay:FindFirstChildOfClass("TextLabel")

actionRow(RunTracker, {
    {
        Text = "KEY 1",
        Callback = function()
            KeysCollected = math.min(KeysCollected + 1, 2)

            KeyText.Text = string.format(
                "Keys collected: %d / 2\n\n%s",
                KeysCollected,
                KeysCollected == 2
                    and "Both keys collected. Choose whether to extract or challenge the boss."
                    or "Continue collecting dungeon keys."
            )
        end
    },
    {
        Text = "KEY 2",
        Callback = function()
            KeysCollected = math.min(KeysCollected + 1, 2)

            KeyText.Text = string.format(
                "Keys collected: %d / 2\n\n%s",
                KeysCollected,
                KeysCollected == 2
                    and "Both keys collected. Choose whether to extract or challenge the boss."
                    or "Continue collecting dungeon keys."
            )
        end
    }
})

card(
    RunTracker,
    "GRADE INFORMATION",
    "The grade depends on the time taken to obtain both keys. Exact grade thresholds and reward multipliers have not been verified, so this tracker does not invent an S/A/B grade.",
    100
)

--// STRATEGY

card(
    Strategy,
    "BEFORE ENTERING",
    "01 / Check your equipped fruit.\n02 / Remember that the entrance summons copies of participating players.\n03 / Bring no more than four players.\n04 / Prepare for your own Fighting Style, Fruit, Sword and Gun moves.",
    135
)

card(
    Strategy,
    "AFTER TWO KEYS",
    "EXTRACT:\nKeep the rewards already collected.\n\nCHALLENGE THE BOSS:\nPotentially multiply your rewards depending on your grade.\n\nWARNING:\nLosing the boss fight removes 50% of your accumulated rewards.",
    135
)

card(
    Strategy,
    "REWARDS",
    "Beli\nFragments\nGreen Shards\nBlue Shards\nTwo random Relics\n\nPrismatic Shards are tied to defeating the boss associated with your equipped fruit.",
    122
)

card(
    Strategy,
    "BOSS ROUTES",
    "SKYWARD: Fallen Seraph / Terror of the Skies\nDEMONIC: Silent Martyr / Abyss Walker\nCRYSTAL: Frost Warden\nBURNING: Ashen Tyrant\nDRAGONIC: Aetherion\nVENOM: Noxious",
    135
)

--// SETTINGS

card(
    Settings,
    "INTERFACE",
    "Sakura theme / rounded components\nDrag the title bar to reposition the hub.\nPress RightShift to toggle visibility.",
    92
)

local UnloadButton = button(Settings, "UNLOAD SAKURA", function()
    Running = false
    clearMarkers()
    ScreenGui:Destroy()
end)

UnloadButton.BackgroundColor3 = Color3.fromRGB(95, 39, 61)

card(
    Settings,
    "SCANNER INFORMATION",
    "The scanner reads names of client-visible Workspace objects. If the game's internal object names differ from their visible names, an object may not appear in the results.",
    100
)

--// FIX PAGE VISIBILITY

showPage("Overview")

--// KEYBIND

UIS.InputBegan:Connect(function(input, processed)
    if processed then
        return
    end

    if input.KeyCode == Config.Keybind then
        if Running then
            Main.Visible = not Main.Visible
            Config.Visible = Main.Visible
        end
    end
end)

--// BACKGROUND LOOPS

task.spawn(function()
    while Running do
        if AutoScan then
            pcall(scanWorkspace)
        end

        task.wait(Config.ScanInterval)
    end
end)

task.spawn(function()
    while Running do
        if TimerStartedAt then
            updateTimer()
        end

        task.wait(0.1)
    end
end)

task.spawn(function()
    while Running do
        updateOverview()
        task.wait(3)
    end
end)

--// STARTUP

scanWorkspace()
notify("Sakura Sea Dungeon Hub loaded.")

print("[Sakura] Sea Dungeon Hub loaded successfully.")
print("[Sakura] Toggle: RightShift")
print("[Sakura] Current page: " .. CurrentPage)
