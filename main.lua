local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FADE_TIME = 0.2
local WALK_THRESHOLD = 1.0
local RUN_THRESHOLD = 14

local loopConnection = nil
local currentTrack = nil
local currentState = nil
local activeKiller = nil

local bloxyShedOn = false
local kjGuestOn = false

local SHED_ORIGINAL = {
    Slash = "rbxassetid://116618003477002",
    EatChicken = "rbxassetid://121781457295101",
}

local SHED_BLOXY = {
    Slash = "rbxassetid://110400453990786",
    EatChicken = "rbxassetid://102343031936929",
}

local GUEST1337_ORIGINAL = {
    Charge = "rbxassetid://106014898528300",
}

local GUEST1337_KJ = {
    Charge = "rbxassetid://88600118696353",
}

local killerList = {
    { name = "c00lkidd",  display = "c00lkidd" },
    { name = "Noli",      display = "Noli" },
    { name = "Nosferatu", display = "Nosferatu" },
    { name = "JohnDoe",   display = "John Doe" },
    { name = "1x1x1x1",  display = "1x1x1x1" },
    { name = "!Cat",      display = "Cat", excludeFromRandom = true },
}

local skinList = {
    { path = {"Jason", "PursuerJason"},       display = "Pursuer" },
    { path = {"Noli", "NarratorNoli"},         display = "Narrator Noleh" },
    { path = {"1x1x1x1", "Hacklord1x1x1x1"}, display = "Haxlord" },
}

local function getCurrentSurvivorName()
    local character = Players.LocalPlayer.Character
    if not character then return nil end
    return character.Name
end

local function getKillerConfig(killerName)
    local killers = ReplicatedStorage:FindFirstChild("Assets") and
                    ReplicatedStorage.Assets:FindFirstChild("Killers")
    if not killers then return nil end
    local folder = killers:FindFirstChild(killerName)
    if not folder then return nil end
    local config = folder:FindFirstChild("Config")
    if not config then return nil end
    local ok, t = pcall(require, config)
    if not ok or not t then return nil end
    return t
end

local function getSkinConfig(pathTable)
    local current = ReplicatedStorage:FindFirstChild("Assets")
    if not current then return nil end
    current = current:FindFirstChild("Skins")
    if not current then return nil end
    current = current:FindFirstChild("Killers")
    if not current then return nil end
    for _, part in ipairs(pathTable) do
        current = current:FindFirstChild(part)
        if not current then return nil end
    end
    local config = current:FindFirstChild("Config")
    if not config then return nil end
    local ok, t = pcall(require, config)
    if not ok or not t then return nil end
    return t
end

local function animsFromConfig(t)
    if not t or not t.Animations then return nil end
    local idle = t.Animations.Idle
    local walk = t.Animations.Walk
    local run  = t.Animations.Run
    if type(idle) ~= "string" or type(walk) ~= "string" or type(run) ~= "string" then
        return nil
    end
    return {
        Idle = idle,
        Walk = walk,
        Run  = run,
        animSpeed = t.MovementAnimSpeed or 1,
    }
end

local function getKillerAnims(killerName)
    return animsFromConfig(getKillerConfig(killerName))
end

local function getSkinAnims(pathTable)
    return animsFromConfig(getSkinConfig(pathTable))
end

local function getShedConfig()
    local survivors = ReplicatedStorage:FindFirstChild("Assets") and
                      ReplicatedStorage.Assets:FindFirstChild("Survivors")
    if not survivors then return nil end
    local folder = survivors:FindFirstChild("Shedletsky")
    if not folder then return nil end
    local config = folder:FindFirstChild("Config")
    if not config then return nil end
    local ok, t = pcall(require, config)
    if not ok or not t then return nil end
    return t
end

local function getGuest1337Config()
    local survivors = ReplicatedStorage:FindFirstChild("Assets") and
                      ReplicatedStorage.Assets:FindFirstChild("Survivors")
    if not survivors then return nil end
    local folder = survivors:FindFirstChild("Guest1337")
    if not folder then return nil end
    local config = folder:FindFirstChild("Config")
    if not config then return nil end
    local ok, t = pcall(require, config)
    if not ok or not t then return nil end
    return t
end

local function applyBloxyAnims(on)
    local t = getShedConfig()
    if not t or not t.Animations then
        warn("Could not find Shedletsky config!")
        return false
    end
    if on then
        t.Animations.Slash = SHED_BLOXY.Slash
        t.Animations.EatChicken = SHED_BLOXY.EatChicken
    else
        t.Animations.Slash = SHED_ORIGINAL.Slash
        t.Animations.EatChicken = SHED_ORIGINAL.EatChicken
    end
    return true
end

local function applyKJAnims(on)
    local t = getGuest1337Config()
    if not t or not t.Animations then
        warn("Could not find Guest 1337 config!")
        return false
    end
    if on then
        t.Animations.Charge = GUEST1337_KJ.Charge
    else
        t.Animations.Charge = GUEST1337_ORIGINAL.Charge
    end
    return true
end

local function detectCurrentAnims()
    local character = Players.LocalPlayer.Character
    if character then
        local anims = getKillerAnims(character.Name)
        if anims then return anims end
    end
    return {
        Idle = "rbxassetid://507766388",
        Walk = "rbxassetid://507777826",
        Run  = "rbxassetid://507767714",
        animSpeed = 1,
    }
end

local savedOriginalAnims = detectCurrentAnims()

local function getComponents()
    local character = Players.LocalPlayer.Character
    if not character then return nil, nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return nil, nil end
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return nil, nil end
    return humanoid:FindFirstChildOfClass("Animator"), rootPart
end

local function nukeAllTracks()
    local animator = getComponents()
    if not animator then return end
    for _, track in pairs(animator:GetPlayingAnimationTracks()) do
        track:Stop(0)
    end
end

local function playAnim(animator, id, speed)
    local anim = Instance.new("Animation")
    anim.AnimationId = id
    local track = animator:LoadAnimation(anim)
    if currentTrack then currentTrack:Stop(FADE_TIME) end
    track:Play(FADE_TIME)
    track:AdjustSpeed(speed or 1)
    currentTrack = track
end

local function startLoop(anims)
    if loopConnection then loopConnection:Disconnect() end
    currentState = nil
    currentTrack = nil

    loopConnection = RunService.Heartbeat:Connect(function()
        local animator, rootPart = getComponents()
        if not animator or not rootPart then return end

        local vel = rootPart.AssemblyLinearVelocity
        local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude

        local state
        if speed < WALK_THRESHOLD then
            state = "idle"
        elseif speed < RUN_THRESHOLD then
            state = "walk"
        else
            state = "run"
        end

        if state == currentState then return end
        currentState = state

        local animSpeed = anims.animSpeed or 1
        if state == "idle" then
            playAnim(animator, anims.Idle, animSpeed)
        elseif state == "walk" then
            playAnim(animator, anims.Walk, animSpeed)
        else
            playAnim(animator, anims.Run, animSpeed)
        end
    end)
end

local function stopLoop()
    if loopConnection then loopConnection:Disconnect() end
    loopConnection = nil
    currentTrack = nil
    currentState = nil
end

local function getAllAnimPools()
    local idlePool, walkPool, runPool = {}, {}, {}
    for _, killer in ipairs(killerList) do
        if not killer.excludeFromRandom then
            local anims = getKillerAnims(killer.name)
            if anims then
                table.insert(idlePool, anims.Idle)
                table.insert(walkPool, anims.Walk)
                table.insert(runPool, anims.Run)
            end
        end
    end
    for _, skin in ipairs(skinList) do
        local anims = getSkinAnims(skin.path)
        if anims then
            table.insert(idlePool, anims.Idle)
            table.insert(walkPool, anims.Walk)
            table.insert(runPool, anims.Run)
        end
    end
    return idlePool, walkPool, runPool
end

local function buildRandomAnims()
    local idlePool, walkPool, runPool = getAllAnimPools()
    return {
        Idle = idlePool[math.random(1, #idlePool)],
        Walk = walkPool[math.random(1, #walkPool)],
        Run  = runPool[math.random(1, #runPool)],
        animSpeed = 1,
    }
end

-- GUI dimensions
local GUI_W = 440
local GUI_H = 60 + #killerList * 45
local SIDEBAR_W = 100
local TOPBAR_H = 40

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "KillerAnimGUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = Players.LocalPlayer.PlayerGui

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, GUI_W, 0, GUI_H)
frame.Position = UDim2.new(0, 20, 0.3, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = screenGui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, TOPBAR_H)
topBar.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
topBar.BorderSizePixel = 0
topBar.Parent = frame
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 10)

local topLabel = Instance.new("TextLabel")
topLabel.Size = UDim2.new(1, -90, 1, 0)
topLabel.Position = UDim2.new(0, 12, 0, 0)
topLabel.BackgroundTransparency = 1
topLabel.Text = "Killer Anim Swapper"
topLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
topLabel.Font = Enum.Font.GothamBold
topLabel.TextSize = 15
topLabel.TextXAlignment = Enum.TextXAlignment.Left
topLabel.Parent = topBar

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.new(0, 30, 0, 24)
minimizeBtn.Position = UDim2.new(1, -68, 0.5, -12)
minimizeBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
minimizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minimizeBtn.Font = Enum.Font.GothamBold
minimizeBtn.TextSize = 14
minimizeBtn.Text = "—"
minimizeBtn.BorderSizePixel = 0
minimizeBtn.Parent = topBar
Instance.new("UICorner", minimizeBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 24)
closeBtn.Position = UDim2.new(1, -34, 0.5, -12)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.Text = "✕"
closeBtn.BorderSizePixel = 0
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local body = Instance.new("Frame")
body.Size = UDim2.new(1, 0, 1, -TOPBAR_H)
body.Position = UDim2.new(0, 0, 0, TOPBAR_H)
body.BackgroundTransparency = 1
body.Parent = frame

local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, SIDEBAR_W, 1, 0)
sidebar.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
sidebar.BorderSizePixel = 0
sidebar.Parent = body
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -SIDEBAR_W - 10, 1, -10)
contentArea.Position = UDim2.new(0, SIDEBAR_W + 10, 0, 5)
contentArea.BackgroundTransparency = 1
contentArea.Parent = body

local dragging, dragStart, startPos = false, nil, nil
topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or
       input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
    end
end)
topBar.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or
       input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
game:GetService("UserInputService").InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or
                     input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

local minimized = false
minimizeBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    body.Visible = not minimized
    frame.Size = minimized and UDim2.new(0, GUI_W, 0, TOPBAR_H) or UDim2.new(0, GUI_W, 0, GUI_H)
    minimizeBtn.Text = minimized and "▲" or "—"
end)

closeBtn.MouseButton1Click:Connect(function()
    stopLoop()
    screenGui:Destroy()
end)

local tabNames = { "Killers", "Skins", "Other" }
local tabPages = {}
local tabScrollFrames = {}
local tabButtons = {}

local function switchTab(name)
    for _, page in pairs(tabPages) do page.Visible = false end
    for n, b in pairs(tabButtons) do
        b.BackgroundColor3 = n == name
            and Color3.fromRGB(0, 140, 255)
            or Color3.fromRGB(50, 50, 50)
    end
    if tabPages[name] then tabPages[name].Visible = true end
end

for i, tabName in ipairs(tabNames) do
    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1, -10, 0, 36)
    tabBtn.Position = UDim2.new(0, 5, 0, 10 + (i - 1) * 44)
    tabBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    tabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    tabBtn.Font = Enum.Font.GothamBold
    tabBtn.TextSize = 12
    tabBtn.Text = tabName
    tabBtn.BorderSizePixel = 0
    tabBtn.Parent = sidebar
    Instance.new("UICorner", tabBtn).CornerRadius = UDim.new(0, 6)
    tabButtons[tabName] = tabBtn

    local page = Instance.new("Frame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = contentArea
    tabPages[tabName] = page

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, 0, 1, 0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = Color3.fromRGB(100, 100, 100)
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = page
    tabScrollFrames[tabName] = scroll

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 8)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingLeft = UDim.new(0, 4)
    padding.PaddingRight = UDim.new(0, 4)
    padding.Parent = scroll

    tabBtn.MouseButton1Click:Connect(function()
        switchTab(tabName)
    end)
end

local allToggleButtons = {}

local function makeScrollBtn(scroll, label, layoutOrder)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 35)
    btn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Text = label .. ": OFF"
    btn.BorderSizePixel = 0
    btn.LayoutOrder = layoutOrder
    btn.Parent = scroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    table.insert(allToggleButtons, { btn = btn, label = label })
    return btn
end

local function resetAllButtons()
    for _, b in pairs(allToggleButtons) do
        b.btn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        b.btn.Text = b.label .. ": OFF"
    end
end

-- Killers tab
for i, killer in ipairs(killerList) do
    local btn = makeScrollBtn(tabScrollFrames["Killers"], killer.display, i)

    btn.MouseButton1Click:Connect(function()
        local isOn = activeKiller == killer.name
        resetAllButtons()
        stopLoop()

        if isOn then
            activeKiller = nil
            nukeAllTracks()
            task.wait(0.05)
            startLoop(savedOriginalAnims)
        else
            activeKiller = killer.name
            local anims = getKillerAnims(killer.name)
            if not anims then
                warn("Could not find " .. killer.name .. " in game files!")
                activeKiller = nil
                return
            end
            btn.BackgroundColor3 = Color3.fromRGB(0, 160, 0)
            btn.Text = killer.display .. ": ON"
            startLoop(anims)
        end
    end)
end

-- Skins tab
for i, skin in ipairs(skinList) do
    local btn = makeScrollBtn(tabScrollFrames["Skins"], skin.display, i)

    btn.MouseButton1Click:Connect(function()
        local skinKey = "skin_" .. skin.display
        local isOn = activeKiller == skinKey
        resetAllButtons()
        stopLoop()

        if isOn then
            activeKiller = nil
            nukeAllTracks()
            task.wait(0.05)
            startLoop(savedOriginalAnims)
        else
            activeKiller = skinKey
            local anims = getSkinAnims(skin.path)
            if not anims then
                warn("Could not find " .. skin.display .. " in game files!")
                activeKiller = nil
                return
            end
            btn.BackgroundColor3 = Color3.fromRGB(0, 160, 0)
            btn.Text = skin.display .. ": ON"
            startLoop(anims)
        end
    end)
end

-- Other tab
local randBtn = makeScrollBtn(tabScrollFrames["Other"], "🎲 Randomizer", 1)

randBtn.MouseButton1Click:Connect(function()
    local isOn = activeKiller == "Randomizer"
    resetAllButtons()
    stopLoop()

    if isOn then
        activeKiller = nil
        nukeAllTracks()
        task.wait(0.05)
        startLoop(savedOriginalAnims)
    else
        activeKiller = "Randomizer"
        local anims = buildRandomAnims()
        randBtn.BackgroundColor3 = Color3.fromRGB(120, 0, 180)
        randBtn.Text = "🎲 Randomizer: ON"
        startLoop(anims)
    end
end)

-- Bloxy Shed button (only works when playing as Shedletsky)
local bloxyShedBtn = makeScrollBtn(tabScrollFrames["Other"], "bloxy shed anims", 2)

bloxyShedBtn.MouseButton1Click:Connect(function()
    if getCurrentSurvivorName() ~= "Shedletsky" then
        bloxyShedBtn.Text = "bloxy shed anims: Need Shedletsky!"
        task.delay(2, function()
            bloxyShedBtn.Text = bloxyShedOn and "bloxy shed anims: ON" or "bloxy shed anims: OFF"
        end)
        return
    end

    bloxyShedOn = not bloxyShedOn

    if bloxyShedOn then
        local ok = applyBloxyAnims(true)
        if not ok then
            bloxyShedOn = false
            return
        end
        nukeAllTracks()
        bloxyShedBtn.BackgroundColor3 = Color3.fromRGB(0, 160, 0)
        bloxyShedBtn.Text = "bloxy shed anims: ON"
    else
        applyBloxyAnims(false)
        nukeAllTracks()
        bloxyShedBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        bloxyShedBtn.Text = "bloxy shed anims: OFF"
    end
end)

-- KJ Guest 1337 button (only works when playing as Guest1337)
local kjGuestBtn = makeScrollBtn(tabScrollFrames["Other"], "KJ Guest 1337 anims", 3)

kjGuestBtn.MouseButton1Click:Connect(function()
    if getCurrentSurvivorName() ~= "Guest1337" then
        kjGuestBtn.Text = "KJ Guest 1337 anims: Need Guest1337!"
        task.delay(2, function()
            kjGuestBtn.Text = kjGuestOn and "KJ Guest 1337 anims: ON" or "KJ Guest 1337 anims: OFF"
        end)
        return
    end

    kjGuestOn = not kjGuestOn

    if kjGuestOn then
        local ok = applyKJAnims(true)
        if not ok then
            kjGuestOn = false
            return
        end
        nukeAllTracks()
        kjGuestBtn.BackgroundColor3 = Color3.fromRGB(0, 160, 0)
        kjGuestBtn.Text = "KJ Guest 1337 anims: ON"
    else
        applyKJAnims(false)
        nukeAllTracks()
        kjGuestBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        kjGuestBtn.Text = "KJ Guest 1337 anims: OFF"
    end
end)

switchTab("Killers")
