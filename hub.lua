--// SAKURA SEA DUNGEON v2
--// Blox Fruits | Experimental client-side automation
--// RightShift = Toggle UI

--==================================================
-- SERVICES
--==================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

--==================================================
-- CONFIG
--==================================================

local Theme = {
    Background = Color3.fromRGB(19, 14, 27),
    Panel = Color3.fromRGB(32, 24, 43),
    Card = Color3.fromRGB(43, 32, 56),
    Accent = Color3.fromRGB(238, 145, 190),
    AccentDark = Color3.fromRGB(180, 103, 151),
    Text = Color3.fromRGB(250, 231, 244),
    Muted = Color3.fromRGB(171, 151, 181),
    Green = Color3.fromRGB(123, 220, 167),
    Red = Color3.fromRGB(236, 112, 137)
}

local DungeonOptions = {
    "Skyward",
    "Demonic",
    "Crystal",
    "Burning",
    "Dragonic",
    "Venom"
}

local BoatOptions = {
    "Guardian",
    "PirateSloop",
    "PirateBrigade",
    "PirateGrandBrigade"
}

local Bosses = {
    Skyward = {
        "Fallen Seraph",
        "Terror of the Skies"
    },

    Demonic = {
        "Silent Martyr",
        "Abyss Walker"
    },

    Crystal = {
        "Frost Warden"
    },

    Burning = {
        "Ashen Tyrant"
    },

    Dragonic = {
        "Aetherion"
    },

    Venom = {
        "Noxious"
    }
}

local Config = {
    DungeonIndex = 1,
    BoatIndex = 1,

    TravelMode = "FLY",
    BoatSpeed = 250,
    FlyHeight = 85,

    AttackDelay = 0.12,

    AutoBuyBoat = true,
    AutoScan = true,
    AutoCombat = true,
    AutoCollectKeys = true
}

local SelectedDungeon = DungeonOptions[Config.DungeonIndex]
local SelectedBoat = BoatOptions[Config.BoatIndex]

local Alive = true
local Active = false

local BoatVelocity
local BoatGyro

local IgnoredEntrances = {}
local AttemptedKeys = {}

local CollectedKeys = 0

--==================================================
-- GUI UTILITIES
--==================================================

local function new(class, properties, parent)
    local object = Instance.new(class)

    for key, value in pairs(properties or {}) do
        object[key] = value
    end

    object.Parent = parent

    return object
end

local function corner(object, radius)
    new("UICorner", {
        CornerRadius = UDim.new(0, radius or 12)
    }, object)
end

local function stroke(object, color)
    new("UIStroke", {
        Color = color or Theme.Accent,
        Thickness = 1,
        Transparency = 0.55
    }, object)
end

local function makeLabel(parent, text, size, color, position, dimensions)
    return new("TextLabel", {
        BackgroundTransparency = 1,
        Text = text,
        Font = Enum.Font.GothamMedium,
        TextSize = size,
        TextColor3 = color,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        Position = position,
        Size = dimensions,
        TextWrapped = true
    }, parent)
end

--==================================================
-- GUI
--==================================================

local ScreenGui = new("ScreenGui", {
    Name = "SakuraSeaDungeon",
    ResetOnSpawn = false,
    IgnoreGuiInset = true
}, nil)

local guiParent = LocalPlayer:WaitForChild("PlayerGui")

pcall(function()
    if type(gethui) == "function" then
        guiParent = gethui()
    end
end)

ScreenGui.Parent = guiParent

local Main = new("Frame", {
    Name = "Main",
    Size = UDim2.fromOffset(410, 290),
    Position = UDim2.new(0.5, -205, 0.5, -145),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0
}, ScreenGui)

corner(Main, 19)
stroke(Main, Theme.Accent)

local Header = new("Frame", {
    Size = UDim2.new(1, 0, 0, 58),
    BackgroundColor3 = Theme.Panel,
    BorderSizePixel = 0
}, Main)

corner(Header, 17)

makeLabel(
    Header,
    "SAKURA",
    20,
    Theme.Accent,
    UDim2.fromOffset(17, 7),
    UDim2.fromOffset(120, 25)
)

makeLabel(
    Header,
    "SEA DUNGEON AUTOMATION",
    9,
    Theme.Muted,
    UDim2.fromOffset(19, 32),
    UDim2.fromOffset(200, 15)
)

local StatusDot = new("Frame", {
    BackgroundColor3 = Theme.Green,
    Size = UDim2.fromOffset(8, 8),
    Position = UDim2.new(1, -24, 0, 25)
}, Header)

corner(StatusDot, 10)

-- Draggable window

local dragging = false
local dragStart
local startPosition

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPosition = Main.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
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
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

local Content = new("Frame", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(15, 72),
    Size = UDim2.new(1, -30, 1, -85)
}, Main)

local function makeButton(text, y, callback)
    local btn = new("TextButton", {
        BackgroundColor3 = Theme.Card,
        Size = UDim2.new(1, 0, 0, 37),
        Position = UDim2.fromOffset(0, y),
        Text = text,
        TextColor3 = Theme.Text,
        TextSize = 11,
        Font = Enum.Font.GothamSemibold,
        AutoButtonColor = false
    }, Content)

    corner(btn, 11)
    stroke(btn)

    btn.MouseEnter:Connect(function()
        TweenService:Create(
            btn,
            TweenInfo.new(0.15),
            {BackgroundColor3 = Theme.AccentDark}
        ):Play()
    end)

    btn.MouseLeave:Connect(function()
        TweenService:Create(
            btn,
            TweenInfo.new(0.15),
            {BackgroundColor3 = Theme.Card}
        ):Play()
    end)

    btn.Activated:Connect(callback)

    return btn
end

local Status = makeLabel(
    Content,
    "IDLE",
    11,
    Theme.Green,
    UDim2.fromOffset(3, 0),
    UDim2.new(1, -6, 0, 23)
)

local Details = makeLabel(
    Content,
    "Select your dungeon and press START.",
    10,
    Theme.Muted,
    UDim2.fromOffset(3, 23),
    UDim2.new(1, -6, 0, 25)
)

local DungeonButton
local BoatButton
local ModeButton
local StartButton

local function updateButtons()
    DungeonButton.Text = "DUNGEON  /  " .. SelectedDungeon
    BoatButton.Text = "BOAT  /  " .. SelectedBoat
    ModeButton.Text = "MOVEMENT  /  " .. Config.TravelMode
end

DungeonButton = makeButton("", 56, function()
    if Active then return end

    Config.DungeonIndex = Config.DungeonIndex % #DungeonOptions + 1
    SelectedDungeon = DungeonOptions[Config.DungeonIndex]

    updateButtons()
end)

BoatButton = makeButton("", 101, function()
    if Active then return end

    Config.BoatIndex = Config.BoatIndex % #BoatOptions + 1
    SelectedBoat = BoatOptions[Config.BoatIndex]

    updateButtons()
end)

ModeButton = makeButton("", 146, function()
    if Active then return end

    Config.TravelMode =
        Config.TravelMode == "FLY"
        and "FAST SAIL"
        or "FLY"

    updateButtons()
end)

StartButton = makeButton("START AUTOMATION", 191, function()
    if Active then
        Active = false
        Status.Text = "STOPPING..."
        Status.TextColor3 = Theme.Red
        StartButton.Text = "START AUTOMATION"
    else
        Active = true
        Status.Text = "INITIALIZING..."
        Status.TextColor3 = Theme.Accent
        StartButton.Text = "STOP AUTOMATION"

        task.spawn(function()
            -- Defined below
        end)
    end
end)

updateButtons()

--==================================================
-- STATUS
--==================================================

local function setStatus(text)
    if not Alive then return end

    Status.Text = text
end

local function setDetails(text)
    if not Alive then return end

    Details.Text = text
end

local function isRunning()
    return Active and Alive
end

--==================================================
-- CHARACTER
--==================================================

local function getCharacter()
    return LocalPlayer.Character
end

local function getHumanoid()
    local character = getCharacter()

    return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
    local character = getCharacter()

    return character and character:FindFirstChild("HumanoidRootPart")
end

local function getPart(object)
    if not object then return nil end

    if object:IsA("BasePart") then
        return object
    end

    if object:IsA("Model") then
        return object.PrimaryPart
            or object:FindFirstChildWhichIsA("BasePart", true)
    end

    return object:FindFirstAncestorWhichIsA("BasePart")
end

local function movePlayerTo(position)
    local root = getRoot()

    if not root then return false end

    root.CFrame = CFrame.new(position + Vector3.new(0, 4, 0))

    return true
end

--==================================================
-- NAME MATCHING
--==================================================

local function contains(text, token)
    return string.find(
        string.lower(tostring(text)),
        string.lower(token),
        1,
        true
    ) ~= nil
end

local function containsDescendantName(object, token)
    if contains(object.Name, token) then
        return true
    end

    for _, child in ipairs(object:GetDescendants()) do
        if contains(child.Name, token) then
            return true
        end
    end

    return false
end

local function entranceMatches(object)
    local target = SelectedDungeon

    if target == "Skyward" then
        return containsDescendantName(object, "skyward")
            and containsDescendantName(object, "entrance")
    end

    if target == "Demonic" then
        return containsDescendantName(object, "demonic")
            and containsDescendantName(object, "entrance")
            and not containsDescendantName(object, "venom")
            and not containsDescendantName(object, "skull")
    end

    if target == "Crystal" then
        return containsDescendantName(object, "crystal")
            and containsDescendantName(object, "entrance")
    end

    if target == "Burning" then
        return containsDescendantName(object, "burning")
            and containsDescendantName(object, "entrance")
    end

    if target == "Dragonic" then
        return containsDescendantName(object, "dragonic")
            or (
                containsDescendantName(object, "burning")
                and containsDescendantName(object, "entrance")
            )
    end

    if target == "Venom" then
        return containsDescendantName(object, "venom")
            or (
                containsDescendantName(object, "demonic")
                and containsDescendantName(object, "skull")
            )
    end

    return false
end

--==================================================
-- DUNGEON SCANNER
--==================================================

local function findDungeonEntrance()
    local candidates = {}
    local seen = {}

    local root = getRoot()
    local origin = root and root.Position or Vector3.zero

    for _, object in ipairs(Workspace:GetDescendants()) do
        if object:IsA("Model") then
            if entranceMatches(object) and not IgnoredEntrances[object] then
                local part = getPart(object)

                if part and not seen[object] then
                    seen[object] = true

                    table.insert(candidates, {
                        Object = object,
                        Part = part,
                        Distance = (part.Position - origin).Magnitude
                    })
                end
            end
        end
    end

    table.sort(candidates, function(a, b)
        return a.Distance < b.Distance
    end)

    return candidates[1]
end

local function findPortal(position)
    local best
    local bestDistance = math.huge

    for _, object in ipairs(Workspace:GetDescendants()) do
        if object:IsA("Model") and containsDescendantName(object, "portal") then
            local part = getPart(object)

            if part then
                local distance = (part.Position - position).Magnitude

                if distance < bestDistance and distance < 1000 then
                    bestDistance = distance
                    best = object
                end
            end
        end
    end

    return best
end

local function portalMatchesSelection(portal, entrance)
    if SelectedDungeon == "Dragonic" then
        return containsDescendantName(portal, "diamond")
            or containsDescendantName(portal, "dragonic")
            or containsDescendantName(portal, "aetherion")
            or containsDescendantName(entrance, "dragonic")
            or containsDescendantName(entrance, "diamond")
    end

    if SelectedDungeon == "Venom" then
        return containsDescendantName(portal, "venom")
            or containsDescendantName(portal, "skull")
            or containsDescendantName(portal, "noxious")
            or containsDescendantName(entrance, "venom")
            or containsDescendantName(entrance, "skull")
    end

    return true
end

--==================================================
-- INTERACTIONS
--==================================================

local function interact(object)
    if not object then return end

    for _, child in ipairs(object:GetDescendants()) do
        if child:IsA("ProximityPrompt") then
            pcall(function()
                if type(fireproximityprompt) == "function" then
                    fireproximityprompt(child, 1, true)
                else
                    child:InputHoldBegin()
                    task.wait(math.max(child.HoldDuration, 0.1))
                    child:InputHoldEnd()
                end
            end)
        end

        if child:IsA("ClickDetector") then
            pcall(function()
                if type(fireclickdetector) == "function" then
                    fireclickdetector(child)
                end
            end)
        end
    end

    local part = getPart(object)
    local root = getRoot()

    if part and root then
        if type(firetouchinterest) == "function" then
            pcall(function()
                firetouchinterest(root, part, 0)
                task.wait(0.08)
                firetouchinterest(root, part, 1)
            end)
        end
    end
end

--==================================================
-- BOAT SYSTEM
--==================================================

local function getBoatFolder()
    return Workspace:FindFirstChild("Boats")
end

local function getPlayerBoat()
    local boats = getBoatFolder()

    if not boats then return nil end

    for _, boat in ipairs(boats:GetChildren()) do
        local owner = boat:FindFirstChild("Owner", true)

        if owner then
            local value = tostring(owner.Value)

            if value == LocalPlayer.Name
                or value == tostring(LocalPlayer.UserId) then

                return boat
            end
        end
    end

    return nil
end

local function getBoatSeat(boat)
    if not boat then return nil end

    return boat:FindFirstChildWhichIsA("VehicleSeat", true)
        or boat:FindFirstChild("VehicleSeat", true)
end

local function buyBoat()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")

    if not remotes then
        return false
    end

    local comm = remotes:FindFirstChild("CommF_")

    if not comm then
        return false
    end

    local success, result = pcall(function()
        return comm:InvokeServer("BuyBoat", SelectedBoat)
    end)

    return success, result
end

local function configureBoat(seat)
    if not seat then return end

    pcall(function()
        seat.MaxSpeed = Config.BoatSpeed
        seat.Torque = 0.2
        seat.TurnSpeed = 5
    end)
end

local function stopBoatMovement()
    if BoatVelocity then
        BoatVelocity:Destroy()
        BoatVelocity = nil
    end

    if BoatGyro then
        BoatGyro:Destroy()
        BoatGyro = nil
    end
end

local function boardBoat(boat)
    local humanoid = getHumanoid()
    local root = getRoot()
    local seat = getBoatSeat(boat)

    if not humanoid or not root or not seat then
        return false
    end

    configureBoat(seat)

    if seat.Occupant ~= humanoid then
        root.CFrame = seat.CFrame * CFrame.new(0, 4, 0)

        task.wait(0.35)

        pcall(function()
            seat:Sit(humanoid)
        end)

        task.wait(1)
    end

    return humanoid.Sit or seat.Occupant == humanoid
end

local function moveBoatTo(targetPosition, interruptSearch)
    local boat = getPlayerBoat()
    local seat = getBoatSeat(boat)

    if not boat or not seat then
        return false
    end

    configureBoat(seat)
    stopBoatMovement()

    BoatVelocity = Instance.new("BodyVelocity")
    BoatVelocity.Name = "SakuraBoatVelocity"
    BoatVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    BoatVelocity.P = 90000
    BoatVelocity.Parent = seat

    BoatGyro = Instance.new("BodyGyro")
    BoatGyro.Name = "SakuraBoatGyro"
    BoatGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    BoatGyro.P = 90000
    BoatGyro.Parent = seat

    local destinationY =
        Config.TravelMode == "FLY"
        and math.max(targetPosition.Y, Config.FlyHeight)
        or seat.Position.Y

    local destination = Vector3.new(
        targetPosition.X,
        destinationY,
        targetPosition.Z
    )

    local found

    while isRunning() and seat.Parent do
        if interruptSearch and Config.AutoScan then
            found = findDungeonEntrance()

            if found then
                break
            end
        end

        local delta = destination - seat.Position

        if Config.TravelMode == "FAST SAIL" then
            delta = Vector3.new(delta.X, 0, delta.Z)
        end

        if delta.Magnitude <= 35 then
            break
        end

        local direction = delta.Unit

        BoatVelocity.Velocity = direction * Config.BoatSpeed

        if direction.Magnitude > 0 then
            BoatGyro.CFrame = CFrame.lookAt(
                seat.Position,
                seat.Position + direction
            )
        end

        task.wait(0.08)
    end

    stopBoatMovement()

    return found or true
end

--==================================================
-- SEARCH PATTERN
--==================================================

local function searchForDungeon()
    setStatus("SEARCHING FOR DUNGEON")
    setDetails("Scanning the Third Sea for " .. SelectedDungeon)

    local boat = getPlayerBoat()

    if not boat and Config.AutoBuyBoat then
        setStatus("BUYING BOAT")

        buyBoat()

        for _ = 1, 30 do
            if not isRunning() then return nil end

            boat = getPlayerBoat()

            if boat then break end

            task.wait(1)
        end
    end

    if not boat then
        setStatus("BOAT NOT FOUND")
        return nil
    end

    if not boardBoat(boat) then
        setStatus("BOARD YOUR BOAT")
        return nil
    end

    local seat = getBoatSeat(boat)

    if not seat then
        return nil
    end

    local origin = seat.Position

    for step = 0, 119 do
        if not isRunning() then return nil end

        local found = findDungeonEntrance()

        if found then
            return found
        end

        local ring = math.floor(step / 8) + 1
        local angle = (step % 8) * math.pi / 4
        local radius = ring * 3500

        local waypoint = Vector3.new(
            origin.X + math.cos(angle) * radius,
            30,
            origin.Z + math.sin(angle) * radius
        )

        setDetails(string.format(
            "Search ring %d / 15 | Target: %s",
            ring,
            SelectedDungeon
        ))

        local result = moveBoatTo(waypoint, true)

        if typeof(result) == "table" and result.Object then
            return result
        end
    end

    setStatus("SEARCH LIMIT REACHED")
    setDetails("No matching entrance was detected.")

    return nil
end

--==================================================
-- ENEMY SYSTEM
--==================================================

local function getEnemyFolder()
    return Workspace:FindFirstChild("Enemies")
end

local function getEnemyRoot(model)
    if not model then return nil end

    return model:FindFirstChild("HumanoidRootPart")
        or model.PrimaryPart
        or model:FindFirstChildWhichIsA("BasePart")
end

local function isValidEnemy(model)
    if not model or not model:IsA("Model") then
        return false
    end

    if Players:GetPlayerFromCharacter(model) then
        return false
    end

    local humanoid = model:FindFirstChildOfClass("Humanoid")
    local root = getEnemyRoot(model)

    return humanoid ~= nil
        and root ~= nil
        and humanoid.Health > 0
end

local function findNearestEnemy(position, maximumDistance)
    local folder = getEnemyFolder()

    if not folder then return nil end

    local best
    local bestDistance = maximumDistance or 2000

    for _, model in ipairs(folder:GetChildren()) do
        if isValidEnemy(model) then
            local root = getEnemyRoot(model)
            local distance = (root.Position - position).Magnitude

            if distance < bestDistance then
                bestDistance = distance
                best = model
            end
        end
    end

    return best
end

local function findBoss()
    local folder = getEnemyFolder()

    if not folder then return nil end

    local bossNames = Bosses[SelectedDungeon] or {}

    for _, model in ipairs(folder:GetChildren()) do
        for _, name in ipairs(bossNames) do
            if contains(model.Name, name) and isValidEnemy(model) then
                return model
            end
        end
    end

    return nil
end

--==================================================
-- ATTACK SYSTEM
--==================================================

local function equipWeapon()
    local character = getCharacter()
    local humanoid = getHumanoid()

    if not character or not humanoid then
        return
    end

    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") then
            return tool
        end
    end

    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")

    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") then
                pcall(function()
                    humanoid:EquipTool(tool)
                end)

                return tool
            end
        end
    end
end

local function clickAttack()
    if type(mouse1click) == "function" then
        pcall(mouse1click)
        return
    end

    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(
            0, 0, 0, true, game, 0
        )

        VirtualInputManager:SendMouseButtonEvent(
            0, 0, 0, false, game, 0
        )
    end)
end

local function attackModel(model)
    if not Config.AutoCombat then return end

    local root = getRoot()
    local targetRoot = getEnemyRoot(model)
    local humanoid = model and model:FindFirstChildOfClass("Humanoid")

    if not root or not targetRoot or not humanoid then
        return
    end

    equipWeapon()

    setStatus("ATTACKING")
    setDetails("Target: " .. model.Name)

    while isRunning()
        and model.Parent
        and humanoid.Health > 0 do

        root = getRoot()

        if not root or not targetRoot.Parent then
            break
        end

        if (root.Position - targetRoot.Position).Magnitude > 16 then
            root.CFrame = CFrame.lookAt(
                targetRoot.Position + Vector3.new(0, 7, 4),
                targetRoot.Position
            )
        end

        clickAttack()

        task.wait(Config.AttackDelay)
    end
end

local function clearNearbyEnemies(center, radius, maxTime)
    local start = os.clock()
    local emptySince

    while isRunning() and os.clock() - start < maxTime do
        local target = findNearestEnemy(center, radius)

        if target then
            emptySince = nil
            attackModel(target)
        else
            emptySince = emptySince or os.clock()

            if os.clock() - emptySince > 8 then
                return true
            end

            task.wait(0.25)
        end
    end

    return false
end

--==================================================
-- KEY COLLECTION
--==================================================

local function countInventoryKeys()
    local count = 0

    local containers = {
        LocalPlayer:FindFirstChildOfClass("Backpack"),
        getCharacter()
    }

    for _, container in ipairs(containers) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if contains(item.Name, "key") then
                    count += 1
                end
            end
        end
    end

    return count
end

local function readGuiKeyCount()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")

    if not playerGui then return 0 end

    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("TextLabel") or object:IsA("TextButton") then
            if contains(object.Text, "key") then
                local current, maximum = object.Text:match("(%d+)%s*/%s*(%d+)")

                if current and tonumber(maximum) == 2 then
                    return tonumber(current)
                end
            end
        end
    end

    return 0
end

local function findDungeonKeys()
    local results = {}

    for _, object in ipairs(Workspace:GetDescendants()) do
        if object:IsA("Model") and contains(object.Name, "key") then
            local part = getPart(object)

            if part then
                table.insert(results, {
                    Object = object,
                    Part = part
                })
            end
        end
    end

    return results
end

local function collectDungeonKey(entry)
    local object = entry.Object
    local part = entry.Part

    if not object.Parent or not part.Parent then
        return false
    end

    local lastAttempt = AttemptedKeys[object] or 0

    if os.clock() - lastAttempt < 3 then
        return false
    end

    AttemptedKeys[object] = os.clock()

    movePlayerTo(part.Position)

    task.wait(0.15)

    interact(object)

    task.wait(0.5)

    if not object.Parent then
        CollectedKeys = math.min(2, CollectedKeys + 1)
        return true
    end

    return false
end

local function collectTwoKeys()
    setStatus("COLLECTING KEYS")

    local deadline = os.clock() + 300

    while isRunning() and os.clock() < deadline do
        local progress = math.max(
            CollectedKeys,
            countInventoryKeys(),
            readGuiKeyCount()
        )

        CollectedKeys = math.min(progress, 2)

        if CollectedKeys >= 2 then
            return true
        end

        setDetails(string.format(
            "Keys: %d / 2",
            CollectedKeys
        ))

        if Config.AutoCollectKeys then
            for _, entry in ipairs(findDungeonKeys()) do
                if not isRunning() then return false end

                collectDungeonKey(entry)
            end
        end

        if CollectedKeys < 2 then
            local root = getRoot()

            if root then
                local enemy = findNearestEnemy(root.Position, 2000)

                if enemy then
                    attackModel(enemy)
                end
            end
        end

        task.wait(0.3)
    end

    return false
end

--==================================================
-- BOSS
--==================================================

local function fightBoss()
    setStatus("FINDING BOSS")

    local deadline = os.clock() + 180

    while isRunning() and os.clock() < deadline do
        local boss = findBoss()

        if boss then
            setStatus("BOSS FIGHT")
            attackModel(boss)

            task.wait(1)

            if not isValidEnemy(boss) then
                return true
            end
        else
            setDetails("Waiting for " .. SelectedDungeon .. " boss...")
            task.wait(0.5)
        end
    end

    return false
end

--==================================================
-- DUNGEON RUN
--==================================================

local function enterDungeon(entrance)
    local entranceObject = entrance.Object
    local entrancePart = entrance.Part

    setStatus("APPROACHING ENTRANCE")

    stopBoatMovement()

    local humanoid = getHumanoid()

    if humanoid then
        humanoid.Sit = false
    end

    movePlayerTo(entrancePart.Position)

    task.wait(0.5)

    setStatus("ACTIVATING ENTRANCE")
    interact(entranceObject)

    task.wait(2)

    setStatus("CLEARING ENTRANCE COPIES")

    clearNearbyEnemies(
        entrancePart.Position,
        1500,
        150
    )

    if not isRunning() then return "STOPPED" end

    setStatus("WAITING FOR PORTAL")

    local portal

    for _ = 1, 80 do
        if not isRunning() then return "STOPPED" end

        portal = findPortal(entrancePart.Position)

        if portal then break end

        task.wait(0.5)
    end

    if not portal then
        setStatus("PORTAL NOT FOUND")
        return "RETRY"
    end

    if not portalMatchesSelection(portal, entranceObject) then
        setStatus("WRONG DUNGEON VARIANT")
        setDetails("Waiting for the selected entrance variant.")
        return "RETRY"
    end

    local portalPart = getPart(portal)

    if not portalPart then
        return "RETRY"
    end

    movePlayerTo(portalPart.Position)
    interact(portal)

    task.wait(3)

    if not isRunning() then return "STOPPED" end

    setStatus("DUNGEON ENTERED")

    if not collectTwoKeys() then
        setStatus("KEY COLLECTION TIMEOUT")
        return "STOPPED"
    end

    if not isRunning() then return "STOPPED" end

    setStatus("BOSS ENCOUNTER")

    if fightBoss() then
        setStatus("DUNGEON CLEARED")
        setDetails("Boss defeated. Run finished.")
        return "COMPLETE"
    end

    setStatus("BOSS NOT FOUND")
    return "STOPPED"
end

--==================================================
-- MAIN AUTOMATION
--==================================================

local function runAutomation()
    IgnoredEntrances = {}
    AttemptedKeys = {}
    CollectedKeys = 0

    if not getRoot() or not getHumanoid() then
        setStatus("CHARACTER NOT READY")
        return
    end

    for attempt = 1, 20 do
        if not isRunning() then break end

        setStatus("SEARCHING")
        setDetails("Attempt " .. attempt .. " / 20")

        local entrance = searchForDungeon()

        if not isRunning() then break end

        if not entrance then
            setStatus("NO ENTRANCE FOUND")
            break
        end

        setStatus("DUNGEON FOUND")

        setDetails(string.format(
            "%s | %.0f studs away",
            SelectedDungeon,
            entrance.Distance
        ))

        local result = enterDungeon(entrance)

        if result == "COMPLETE" then
            break
        elseif result == "RETRY" then
            IgnoredEntrances[entrance.Object] = true
            task.wait(2)
        else
            break
        end
    end

    Active = false

    stopBoatMovement()

    if Alive then
        StartButton.Text = "START AUTOMATION"

        if Status.Text ~= "DUNGEON CLEARED" then
            Status.Text = "STOPPED"
            Status.TextColor3 = Theme.Muted
        end
    end
end

--==================================================
-- RECONNECT START BUTTON
--==================================================

StartButton.Activated:Connect(function()
    -- The initial button callback is replaced by this handler.
end)

-- Replace the initial callback with an explicit run handler.

local startingConnection

startingConnection = StartButton.Activated:Connect(function()
    if Active then
        Active = false
        stopBoatMovement()
        StartButton.Text = "START AUTOMATION"
        setStatus("STOPPED")
    else
        Active = true
        StartButton.Text = "STOP AUTOMATION"
        setStatus("INITIALIZING")

        task.spawn(function()
            local success, err = xpcall(
                runAutomation,
                debug.traceback
            )

            if not success then
                warn("[Sakura] " .. tostring(err))

                Active = false
                stopBoatMovement()

                if Alive then
                    StartButton.Text = "START AUTOMATION"
                    setStatus("ERROR - CHECK F8")
                end
            end
        end)
    end
end)

--==================================================
-- KEYBIND
--==================================================

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end

    if input.KeyCode == Enum.KeyCode.RightShift then
        Main.Visible = not Main.Visible
    end
end)

--==================================================
-- CLEANUP
--==================================================

local function unload()
    Alive = false
    Active = false

    stopBoatMovement()

    ScreenGui:Destroy()
end

print("[Sakura] Sea Dungeon v2 loaded.")
print("[Sakura] RightShift toggles the interface.")
