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
    {
        name = "Stalker",
        display = "Stalker anims",
        manualAnims = {
            Idle = "rbxassetid://135419935358802",
            Walk = "rbxassetid://108287960442206",
            Run  = "rbxassetid://109671225388655",
            animSpeed = 1,
        }
    },
    { name = "!Cat", display = "Cat", excludeFromRandom = true },
}

local skinList = {
    { path = {"Jason", "PursuerJason"},       display = "Pursuer" },
    { path = {"Noli", "NarratorNoli"},         display = "Narrator Noleh" },
    { path = {"1x1x1x1", "Hacklord1x1x1x1"}, display = "Haxlord" },
}

local customAnims = { Idle = nil, Walk = nil, Run = nil, animSpeed = 1 }
local customOn = false

-- ── gradient animation state ──────────────────────────────────────────────────
local gradTime = 0
local allGradients = {}

local function makeGrad(parent)
    local g = Instance.new("UIGradient")
    g.Rotation = 0
    g.Parent = parent
    table.insert(allGradients, g)
    return g
end

local function updateGradients(t)
    local cycle = (t * 0.1) % 1
    local keyframes = {
        {pos=0.00, h=0.75, s=1.0, v=0.75},
        {pos=0.25, h=0.00, s=1.0, v=0.50},
        {pos=0.50, h=0.78, s=1.0, v=0.60},
        {pos=0.75, h=0.80, s=0.6, v=0.90},
        {pos=1.00, h=0.75, s=1.0, v=0.75},
    }
    local function lerpKF(c)
        for i = 1, #keyframes - 1 do
            local a, b = keyframes[i], keyframes[i+1]
            if c >= a.pos and c <= b.pos then
                local t2 = (c - a.pos) / (b.pos - a.pos)
                return a.h+(b.h-a.h)*t2, a.s+(b.s-a.s)*t2, a.v+(b.v-a.v)*t2
            end
        end
        return keyframes[1].h, keyframes[1].s, keyframes[1].v
    end
    local h1,s1,v1 = lerpKF(cycle)
    local h2,s2,v2 = lerpKF((cycle+0.35)%1)
    local c1 = Color3.fromHSV(h1,s1,v1)
    local c2 = Color3.fromHSV(h2,s2,v2)
    local seq = ColorSequence.new({
        ColorSequenceKeypoint.new(0,c1),
        ColorSequenceKeypoint.new(1,c2),
    })
    local rot = (t*25)%360
    for _,g in ipairs(allGradients) do
        if g and g.Parent then
            g.Color = seq
            g.Rotation = rot
        end
    end
end

-- ── helpers ───────────────────────────────────────────────────────────────────
local function getCurrentSurvivorName()
    local ch = Players.LocalPlayer.Character
    return ch and ch.Name or nil
end

local function getKillerConfig(n)
    local k = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Killers")
    if not k then return nil end
    local f = k:FindFirstChild(n) if not f then return nil end
    local c = f:FindFirstChild("Config") if not c then return nil end
    local ok, t = pcall(require, c) return (ok and t) or nil
end

local function getSkinConfig(path)
    local cur = ReplicatedStorage:FindFirstChild("Assets") if not cur then return nil end
    cur = cur:FindFirstChild("Skins") if not cur then return nil end
    cur = cur:FindFirstChild("Killers") if not cur then return nil end
    for _,p in ipairs(path) do cur = cur:FindFirstChild(p) if not cur then return nil end end
    local c = cur:FindFirstChild("Config") if not c then return nil end
    local ok, t = pcall(require, c) return (ok and t) or nil
end

local function animsFromConfig(t)
    if not t or not t.Animations then return nil end
    local i,w,r = t.Animations.Idle, t.Animations.Walk, t.Animations.Run
    if type(i)~="string" or type(w)~="string" or type(r)~="string" then return nil end
    return { Idle=i, Walk=w, Run=r, animSpeed=t.MovementAnimSpeed or 1 }
end

local function getKillerAnims(killer)
    if killer.manualAnims then return killer.manualAnims end
    return animsFromConfig(getKillerConfig(killer.name))
end

local function getSkinAnims(p) return animsFromConfig(getSkinConfig(p)) end

local function getSurvivorConfig(folder)
    local s = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Survivors")
    if not s then return nil end
    local f = s:FindFirstChild(folder) if not f then return nil end
    local c = f:FindFirstChild("Config") if not c then return nil end
    local ok, t = pcall(require, c) return (ok and t) or nil
end

-- applyBloxyAnims patches the live config table so ANY code reading it
-- (including the ability system) sees the new ID immediately.
local function applyBloxyAnims(on)
    local t = getSurvivorConfig("Shedletsky")
    if not t or not t.Animations then warn("No Shedletsky config") return false end
    t.Animations.Slash      = on and SHED_BLOXY.Slash      or SHED_ORIGINAL.Slash
    t.Animations.EatChicken = on and SHED_BLOXY.EatChicken or SHED_ORIGINAL.EatChicken
    return true
end

-- same for KJ Guest
local function applyKJAnims(on)
    local t = getSurvivorConfig("Guest1337")
    if not t or not t.Animations then warn("No Guest1337 config") return false end
    t.Animations.Charge = on and GUEST1337_KJ.Charge or GUEST1337_ORIGINAL.Charge
    return true
end

local function detectCurrentAnims()
    local ch = Players.LocalPlayer.Character
    if ch then
        for _,k in ipairs(killerList) do
            if k.name == ch.Name then
                local a = getKillerAnims(k)
                if a then return a end
            end
        end
    end
    return { Idle="rbxassetid://507766388", Walk="rbxassetid://507777826", Run="rbxassetid://507767714", animSpeed=1 }
end

local savedOriginalAnims = detectCurrentAnims()

local function getComponents()
    local ch = Players.LocalPlayer.Character if not ch then return nil,nil end
    local hum = ch:FindFirstChildOfClass("Humanoid") if not hum then return nil,nil end
    local rp = ch:FindFirstChild("HumanoidRootPart") if not rp then return nil,nil end
    return hum:FindFirstChildOfClass("Animator"), rp
end

local function nukeAllTracks()
    local a = getComponents() if not a then return end
    for _,tr in pairs(a:GetPlayingAnimationTracks()) do tr:Stop(0) end
end

local function playAnim(animator, id, speed)
    local anim = Instance.new("Animation") anim.AnimationId = id
    local track = animator:LoadAnimation(anim)
    if currentTrack then currentTrack:Stop(FADE_TIME) end
    track:Play(FADE_TIME) track:AdjustSpeed(speed or 1) currentTrack = track
end

local function startLoop(anims)
    if loopConnection then loopConnection:Disconnect() end
    currentState = nil currentTrack = nil
    loopConnection = RunService.Heartbeat:Connect(function()
        local animator, rp = getComponents() if not animator or not rp then return end
        local vel = rp.AssemblyLinearVelocity
        local spd = Vector3.new(vel.X,0,vel.Z).Magnitude
        local st = spd < WALK_THRESHOLD and "idle" or spd < RUN_THRESHOLD and "walk" or "run"
        if st == currentState then return end
        currentState = st
        local as = anims.animSpeed or 1
        if st=="idle" then playAnim(animator,anims.Idle,as)
        elseif st=="walk" then playAnim(animator,anims.Walk,as)
        else playAnim(animator,anims.Run,as) end
    end)
end

local function stopLoop()
    if loopConnection then loopConnection:Disconnect() end
    loopConnection=nil currentTrack=nil currentState=nil
end

local function getAllIdleAnims()
    local p={}
    for _,k in ipairs(killerList) do local a=getKillerAnims(k) if a then table.insert(p,{label=k.display,id=a.Idle}) end end
    for _,s in ipairs(skinList) do local a=getSkinAnims(s.path) if a then table.insert(p,{label=s.display,id=a.Idle}) end end
    return p
end
local function getAllWalkAnims()
    local p={}
    for _,k in ipairs(killerList) do local a=getKillerAnims(k) if a then table.insert(p,{label=k.display,id=a.Walk}) end end
    for _,s in ipairs(skinList) do local a=getSkinAnims(s.path) if a then table.insert(p,{label=s.display,id=a.Walk}) end end
    return p
end
local function getAllRunAnims()
    local p={}
    for _,k in ipairs(killerList) do local a=getKillerAnims(k) if a then table.insert(p,{label=k.display,id=a.Run}) end end
    for _,s in ipairs(skinList) do local a=getSkinAnims(s.path) if a then table.insert(p,{label=s.display,id=a.Run}) end end
    return p
end

local function buildRandomAnims()
    local ip,wp,rp={},{},{}
    for _,k in ipairs(killerList) do
        if not k.excludeFromRandom then
            local a=getKillerAnims(k)
            if a then table.insert(ip,a.Idle) table.insert(wp,a.Walk) table.insert(rp,a.Run) end
        end
    end
    for _,s in ipairs(skinList) do
        local a=getSkinAnims(s.path)
        if a then table.insert(ip,a.Idle) table.insert(wp,a.Walk) table.insert(rp,a.Run) end
    end
    return { Idle=ip[math.random(1,#ip)], Walk=wp[math.random(1,#wp)], Run=rp[math.random(1,#rp)], animSpeed=1 }
end

-- ── GUI constants ─────────────────────────────────────────────────────────────
local GUI_W     = 360
local GUI_H     = 400
local SIDEBAR_W = 82
local TOPBAR_H  = 34
local BTN_H     = 28
local BTN_FS    = 11

-- ── Colors ────────────────────────────────────────────────────────────────────
-- Main background: deep violet-black-purple mix, static
local COL_BG         = Color3.fromRGB(22, 10, 35)   -- very dark violet-black
local COL_TOPBAR     = Color3.fromRGB(30, 15, 48)   -- dark purple-black
local COL_SIDEBAR    = Color3.fromRGB(28, 12, 44)   -- dark violet-purple-black
-- Tab button: violet+purple+black mix, static
local COL_TAB_OFF    = Color3.fromRGB(72, 28, 110)  -- violet-purple-black
-- Active tab: striped black + dark red effect via gradient
local COL_TAB_ON_A   = Color3.fromRGB(10, 0, 0)     -- near black
local COL_TAB_ON_B   = Color3.fromRGB(120, 10, 10)  -- dark red
-- Buttons: gray
local COL_BTN        = Color3.fromRGB(90, 90, 95)
-- Toggle ON: dark orange (unchanged)
local COLOR_ON       = Color3.fromRGB(210, 90, 0)

-- ── root gui ──────────────────────────────────────────────────────────────────
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "KillerAnimGUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = Players.LocalPlayer.PlayerGui

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0,GUI_W,0,GUI_H)
frame.Position = UDim2.new(0,20,0.3,0)
frame.BackgroundColor3 = COL_BG
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = screenGui
Instance.new("UICorner",frame).CornerRadius = UDim.new(0,10)

-- topbar (kept same style as before but static color)
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1,0,0,TOPBAR_H)
topBar.BackgroundColor3 = COL_TOPBAR
topBar.BorderSizePixel = 0
topBar.Parent = frame
Instance.new("UICorner",topBar).CornerRadius = UDim.new(0,10)
makeGrad(topBar)  -- topbar keeps animated gradient as requested ("keep the topbar the same")

local topLabel = Instance.new("TextLabel")
topLabel.Size = UDim2.new(1,-80,1,0)
topLabel.Position = UDim2.new(0,10,0,0)
topLabel.BackgroundTransparency = 1
topLabel.Text = "rak's ultimet animation chenger!!"
topLabel.TextColor3 = Color3.fromRGB(80, 0, 120)
topLabel.Font = Enum.Font.GothamBold
topLabel.TextSize = 12
topLabel.TextXAlignment = Enum.TextXAlignment.Left
topLabel.Parent = topBar

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.new(0,24,0,20)
minimizeBtn.Position = UDim2.new(1,-56,0.5,-10)
minimizeBtn.BackgroundColor3 = Color3.fromRGB(255,255,255)
minimizeBtn.TextColor3 = Color3.fromRGB(0,0,0)
minimizeBtn.Font = Enum.Font.GothamBold
minimizeBtn.TextSize = 12
minimizeBtn.Text = "—"
minimizeBtn.BorderSizePixel = 0
minimizeBtn.Parent = topBar
Instance.new("UICorner",minimizeBtn).CornerRadius = UDim.new(0,5)
makeGrad(minimizeBtn)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0,24,0,20)
closeBtn.Position = UDim2.new(1,-28,0.5,-10)
closeBtn.BackgroundColor3 = Color3.fromRGB(180,40,40)
closeBtn.TextColor3 = Color3.fromRGB(255,255,255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Text = "✕"
closeBtn.BorderSizePixel = 0
closeBtn.Parent = topBar
Instance.new("UICorner",closeBtn).CornerRadius = UDim.new(0,5)

-- body
local body = Instance.new("Frame")
body.Size = UDim2.new(1,0,1,-TOPBAR_H)
body.Position = UDim2.new(0,0,0,TOPBAR_H)
body.BackgroundTransparency = 1
body.Parent = frame

-- sidebar
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0,SIDEBAR_W,1,0)
sidebar.BackgroundColor3 = COL_SIDEBAR
sidebar.BorderSizePixel = 0
sidebar.Parent = body
Instance.new("UICorner",sidebar).CornerRadius = UDim.new(0,8)

local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1,-SIDEBAR_W-8,1,-8)
contentArea.Position = UDim2.new(0,SIDEBAR_W+6,0,4)
contentArea.BackgroundTransparency = 1
contentArea.Parent = body

-- drag
local dragging,dragStart,startPos=false,nil,nil
topBar.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        dragging=true dragStart=i.Position startPos=frame.Position end end)
topBar.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=false end end)
game:GetService("UserInputService").InputChanged:Connect(function(i)
    if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
        local d=i.Position-dragStart
        frame.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,startPos.Y.Scale,startPos.Y.Offset+d.Y) end end)

local minimized=false
minimizeBtn.MouseButton1Click:Connect(function()
    minimized=not minimized body.Visible=not minimized
    frame.Size=minimized and UDim2.new(0,GUI_W,0,TOPBAR_H) or UDim2.new(0,GUI_W,0,GUI_H)
    minimizeBtn.Text=minimized and "▲" or "—" end)
closeBtn.MouseButton1Click:Connect(function() stopLoop() screenGui:Destroy() end)

-- ── tabs ──────────────────────────────────────────────────────────────────────
local tabNames = {"Killers","Skins","Other","Customize"}
local tabPages,tabScrollFrames,tabButtons = {},{},{}
local allToggleButtons = {}
local currentTab = nil

local function setTabAppearance(name, isActive)
    local b = tabButtons[name]
    if not b then return end
    -- remove any existing gradient
    local old = b:FindFirstChildOfClass("UIGradient")
    if old then old:Destroy() end

    if isActive then
        -- striped black + dark red, static, diagonal
        b.BackgroundColor3 = COL_TAB_ON_A
        b.BackgroundTransparency = 0
        local g = Instance.new("UIGradient")
        g.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0,    COL_TAB_ON_A),
            ColorSequenceKeypoint.new(0.25, COL_TAB_ON_A),
            ColorSequenceKeypoint.new(0.26, COL_TAB_ON_B),
            ColorSequenceKeypoint.new(0.50, COL_TAB_ON_B),
            ColorSequenceKeypoint.new(0.51, COL_TAB_ON_A),
            ColorSequenceKeypoint.new(0.75, COL_TAB_ON_A),
            ColorSequenceKeypoint.new(0.76, COL_TAB_ON_B),
            ColorSequenceKeypoint.new(1.00, COL_TAB_ON_B),
        })
        g.Rotation = 45
        g.Parent = b
    else
        b.BackgroundColor3 = COL_TAB_OFF
        b.BackgroundTransparency = 0.15
    end
end

local function switchTab(name)
    for _,p in pairs(tabPages) do p.Visible=false end
    currentTab = name
    for n,_ in pairs(tabButtons) do
        setTabAppearance(n, n==name)
    end
    if tabPages[name] then tabPages[name].Visible=true end
end

for i,tabName in ipairs(tabNames) do
    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1,-8,0,30)
    tabBtn.Position = UDim2.new(0,4,0,6+(i-1)*36)
    tabBtn.BackgroundColor3 = COL_TAB_OFF
    tabBtn.BackgroundTransparency = 0.15
    tabBtn.TextColor3 = Color3.fromRGB(220,200,255)
    tabBtn.Font = Enum.Font.GothamBold
    tabBtn.TextSize = 10
    tabBtn.Text = tabName
    tabBtn.BorderSizePixel = 0
    tabBtn.Parent = sidebar
    Instance.new("UICorner",tabBtn).CornerRadius = UDim.new(0,6)
    tabButtons[tabName]=tabBtn

    local page = Instance.new("Frame")
    page.Size = UDim2.new(1,0,1,0)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = contentArea
    tabPages[tabName]=page

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1,0,1,0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 3
    scroll.ScrollBarImageColor3 = Color3.fromRGB(160,80,220)
    scroll.CanvasSize = UDim2.new(0,0,0,0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = page
    tabScrollFrames[tabName]=scroll

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0,5)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingTop=UDim.new(0,4) pad.PaddingLeft=UDim.new(0,3) pad.PaddingRight=UDim.new(0,3)
    pad.Parent=scroll

    tabBtn.MouseButton1Click:Connect(function() switchTab(tabName) end)
end

-- ── button factory ────────────────────────────────────────────────────────────
local function makeScrollBtn(scroll, label, layoutOrder)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,0,BTN_H)
    btn.BackgroundColor3 = COL_BTN
    btn.BackgroundTransparency = 0.1
    btn.TextColor3 = Color3.fromRGB(230,230,230)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = BTN_FS
    btn.Text = label..": OFF"
    btn.BorderSizePixel = 0
    btn.LayoutOrder = layoutOrder
    btn.Parent = scroll
    Instance.new("UICorner",btn).CornerRadius = UDim.new(0,5)
    table.insert(allToggleButtons, {btn=btn, label=label})
    return btn
end

local function resetAllButtons()
    for _,b in pairs(allToggleButtons) do
        b.btn.BackgroundColor3 = COL_BTN
        b.btn.BackgroundTransparency = 0.1
        b.btn.Text = b.label..": OFF"
    end
end

local function setButtonON(btn)
    btn.BackgroundColor3 = COLOR_ON
    btn.BackgroundTransparency = 0
end

-- ── Killers tab ───────────────────────────────────────────────────────────────
for i,killer in ipairs(killerList) do
    local btn = makeScrollBtn(tabScrollFrames["Killers"], killer.display, i)
    btn.MouseButton1Click:Connect(function()
        local isOn = activeKiller==killer.name
        resetAllButtons() stopLoop()
        if isOn then
            activeKiller=nil nukeAllTracks() task.wait(0.05) startLoop(savedOriginalAnims)
        else
            activeKiller=killer.name
            local anims=getKillerAnims(killer)
            if not anims then warn("No anims for "..killer.name) activeKiller=nil return end
            setButtonON(btn) btn.Text=killer.display..": ON"
            startLoop(anims)
        end
    end)
end

-- ── Skins tab ─────────────────────────────────────────────────────────────────
for i,skin in ipairs(skinList) do
    local btn = makeScrollBtn(tabScrollFrames["Skins"], skin.display, i)
    btn.MouseButton1Click:Connect(function()
        local key="skin_"..skin.display
        local isOn=activeKiller==key
        resetAllButtons() stopLoop()
        if isOn then
            activeKiller=nil nukeAllTracks() task.wait(0.05) startLoop(savedOriginalAnims)
        else
            activeKiller=key
            local anims=getSkinAnims(skin.path)
            if not anims then warn("No anims for "..skin.display) activeKiller=nil return end
            setButtonON(btn) btn.Text=skin.display..": ON"
            startLoop(anims)
        end
    end)
end

-- ── Other tab ─────────────────────────────────────────────────────────────────
local randBtn = makeScrollBtn(tabScrollFrames["Other"],"🎲 Randomizer",1)
randBtn.MouseButton1Click:Connect(function()
    local isOn=activeKiller=="Randomizer"
    resetAllButtons() stopLoop()
    if isOn then
        activeKiller=nil nukeAllTracks() task.wait(0.05) startLoop(savedOriginalAnims)
    else
        activeKiller="Randomizer"
        setButtonON(randBtn) randBtn.Text="🎲 Randomizer: ON"
        startLoop(buildRandomAnims())
    end
end)

local bloxyShedBtn = makeScrollBtn(tabScrollFrames["Other"],"bloxy shed anims",2)
local kjGuestBtn   = makeScrollBtn(tabScrollFrames["Other"],"KJ Guest 1337 anims",3)

-- ── character-swap watcher ────────────────────────────────────────────────────
-- Re-applies special anims when you become the right character mid-game
local lastCharName = ""

local function tryApplySpecialAnims(charName)
    if bloxyShedOn and charName == "Shedletsky" then
        task.delay(0.4, function()
            if bloxyShedOn then applyBloxyAnims(true) end
        end)
    end
    if kjGuestOn and charName == "Guest1337" then
        task.delay(0.4, function()
            if kjGuestOn then applyKJAnims(true) end
        end)
    end
end

Players.LocalPlayer.CharacterAdded:Connect(function(ch)
    savedOriginalAnims = detectCurrentAnims()
    tryApplySpecialAnims(ch.Name)
end)

RunService.Heartbeat:Connect(function()
    local ch = Players.LocalPlayer.Character
    if not ch then return end
    if ch.Name == lastCharName then return end
    lastCharName = ch.Name
    tryApplySpecialAnims(ch.Name)
end)

-- ── Bloxy Shed toggle ─────────────────────────────────────────────────────────
-- KEY FIX: applyBloxyAnims patches the shared config table in ReplicatedStorage.
-- This means the game's own ability code will read the new asset ID next time
-- it fires the Charge/Slash anim — no reset needed. Works whether you toggle
-- before OR after becoming Shedletsky.
bloxyShedBtn.MouseButton1Click:Connect(function()
    bloxyShedOn = not bloxyShedOn
    if bloxyShedOn then
        -- Patch the config right now regardless of current character.
        -- If you're already Shedletsky the game will use the new ID on next ability use.
        -- If you're not Shedletsky yet, tryApplySpecialAnims will patch it when you become one.
        local ok = applyBloxyAnims(true)
        if not ok then bloxyShedOn=false return end
        setButtonON(bloxyShedBtn)
        bloxyShedBtn.Text="bloxy shed anims: ON"
    else
        applyBloxyAnims(false)
        bloxyShedBtn.BackgroundColor3 = COL_BTN
        bloxyShedBtn.BackgroundTransparency = 0.1
        bloxyShedBtn.Text="bloxy shed anims: OFF"
    end
end)

-- ── KJ Guest toggle ───────────────────────────────────────────────────────────
-- Same fix: patch config immediately on click. Works mid-round as Guest1337.
kjGuestBtn.MouseButton1Click:Connect(function()
    kjGuestOn = not kjGuestOn
    if kjGuestOn then
        local ok = applyKJAnims(true)
        if not ok then kjGuestOn=false return end
        setButtonON(kjGuestBtn)
        kjGuestBtn.Text="KJ Guest 1337 anims: ON"
    else
        applyKJAnims(false)
        kjGuestBtn.BackgroundColor3 = COL_BTN
        kjGuestBtn.BackgroundTransparency = 0.1
        kjGuestBtn.Text="KJ Guest 1337 anims: OFF"
    end
end)

-- ── Customize tab ─────────────────────────────────────────────────────────────
local customScroll = tabScrollFrames["Customize"]

local customHeader = Instance.new("TextLabel")
customHeader.Size = UDim2.new(1,0,0,22)
customHeader.BackgroundTransparency = 1
customHeader.Text = "Customize thee animations"
customHeader.TextColor3 = Color3.fromRGB(180,140,220)
customHeader.TextTransparency = 0.3
customHeader.Font = Enum.Font.GothamBold
customHeader.TextSize = 10
customHeader.LayoutOrder = 0
customHeader.Parent = customScroll

-- picker overlay
local pickerOverlay = Instance.new("Frame")
pickerOverlay.Size = UDim2.new(1,0,1,0)
pickerOverlay.BackgroundColor3 = Color3.fromRGB(18,8,30)
pickerOverlay.BackgroundTransparency = 0.05
pickerOverlay.BorderSizePixel = 0
pickerOverlay.ZIndex = 10
pickerOverlay.Visible = false
pickerOverlay.Parent = contentArea
Instance.new("UICorner",pickerOverlay).CornerRadius = UDim.new(0,8)

local pickerTopBar = Instance.new("Frame")
pickerTopBar.Size = UDim2.new(1,0,0,30)
pickerTopBar.BackgroundColor3 = COL_TOPBAR
pickerTopBar.BorderSizePixel = 0
pickerTopBar.ZIndex = 11
pickerTopBar.Parent = pickerOverlay
Instance.new("UICorner",pickerTopBar).CornerRadius = UDim.new(0,8)
makeGrad(pickerTopBar)

local pickerTitle = Instance.new("TextLabel")
pickerTitle.Size = UDim2.new(1,-38,1,0)
pickerTitle.Position = UDim2.new(0,8,0,0)
pickerTitle.BackgroundTransparency = 1
pickerTitle.Text = "Choose Animation"
pickerTitle.TextColor3 = Color3.fromRGB(255,255,255)
pickerTitle.Font = Enum.Font.GothamBold
pickerTitle.TextSize = 11
pickerTitle.TextXAlignment = Enum.TextXAlignment.Left
pickerTitle.ZIndex = 12
pickerTitle.Parent = pickerTopBar

local pickerCloseBtn = Instance.new("TextButton")
pickerCloseBtn.Size = UDim2.new(0,24,0,20)
pickerCloseBtn.Position = UDim2.new(1,-28,0.5,-10)
pickerCloseBtn.BackgroundColor3 = Color3.fromRGB(180,40,40)
pickerCloseBtn.TextColor3 = Color3.fromRGB(255,255,255)
pickerCloseBtn.Font = Enum.Font.GothamBold
pickerCloseBtn.TextSize = 11
pickerCloseBtn.Text = "✕"
pickerCloseBtn.BorderSizePixel = 0
pickerCloseBtn.ZIndex = 12
pickerCloseBtn.Parent = pickerTopBar
Instance.new("UICorner",pickerCloseBtn).CornerRadius = UDim.new(0,5)

local pickerScroll = Instance.new("ScrollingFrame")
pickerScroll.Size = UDim2.new(1,-6,1,-36)
pickerScroll.Position = UDim2.new(0,3,0,32)
pickerScroll.BackgroundTransparency = 1
pickerScroll.BorderSizePixel = 0
pickerScroll.ScrollBarThickness = 3
pickerScroll.ScrollBarImageColor3 = Color3.fromRGB(160,80,220)
pickerScroll.CanvasSize = UDim2.new(0,0,0,0)
pickerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
pickerScroll.ZIndex = 11
pickerScroll.Parent = pickerOverlay

local pickerLayout = Instance.new("UIListLayout")
pickerLayout.Padding = UDim.new(0,5)
pickerLayout.SortOrder = Enum.SortOrder.LayoutOrder
pickerLayout.Parent = pickerScroll

local pickerPad = Instance.new("UIPadding")
pickerPad.PaddingTop=UDim.new(0,3) pickerPad.PaddingLeft=UDim.new(0,3) pickerPad.PaddingRight=UDim.new(0,3)
pickerPad.Parent = pickerScroll

pickerCloseBtn.MouseButton1Click:Connect(function() pickerOverlay.Visible=false end)

local idleBtnRef,walkBtnRef,runBtnRef = nil,nil,nil

local function openPicker(animType, pool)
    for _,c in pairs(pickerScroll:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
    pickerTitle.Text = "Choose "..animType.." Animation"
    pickerOverlay.Visible = true
    for idx,entry in ipairs(pool) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1,0,0,BTN_H)
        btn.BackgroundColor3 = COL_BTN
        btn.BackgroundTransparency = 0.1
        btn.TextColor3 = Color3.fromRGB(230,230,230)
        btn.Font = Enum.Font.Gotham
        btn.TextSize = BTN_FS
        btn.Text = entry.label
        btn.BorderSizePixel = 0
        btn.LayoutOrder = idx
        btn.ZIndex = 12
        btn.Parent = pickerScroll
        Instance.new("UICorner",btn).CornerRadius = UDim.new(0,5)
        btn.MouseButton1Click:Connect(function()
            customAnims[animType] = entry.id
            if animType=="Idle" and idleBtnRef then idleBtnRef.Text="Idle: "..entry.label
            elseif animType=="Walk" and walkBtnRef then walkBtnRef.Text="Walk: "..entry.label
            elseif animType=="Run" and runBtnRef then runBtnRef.Text="Run: "..entry.label end
            pickerOverlay.Visible=false
        end)
    end
end

local function makeCustomPickBtn(label, lo)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,0,BTN_H)
    btn.BackgroundColor3 = COL_BTN
    btn.BackgroundTransparency = 0.1
    btn.TextColor3 = Color3.fromRGB(230,230,230)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = BTN_FS
    btn.Text = label
    btn.BorderSizePixel = 0
    btn.LayoutOrder = lo
    btn.Parent = customScroll
    Instance.new("UICorner",btn).CornerRadius = UDim.new(0,5)
    return btn
end

local idlePickBtn = makeCustomPickBtn("Idle",1)
idleBtnRef = idlePickBtn
idlePickBtn.MouseButton1Click:Connect(function() openPicker("Idle",getAllIdleAnims()) end)

local walkPickBtn = makeCustomPickBtn("Walk",2)
walkBtnRef = walkPickBtn
walkPickBtn.MouseButton1Click:Connect(function() openPicker("Walk",getAllWalkAnims()) end)

local runPickBtn = makeCustomPickBtn("Run",3)
runBtnRef = runPickBtn
runPickBtn.MouseButton1Click:Connect(function() openPicker("Run",getAllRunAnims()) end)

local applyCustomBtn = makeScrollBtn(customScroll,"Apply Custom",4)

applyCustomBtn.MouseButton1Click:Connect(function()
    customOn = not customOn
    if customOn then
        local fb = savedOriginalAnims
        local anims = {
            Idle = customAnims.Idle or fb.Idle,
            Walk = customAnims.Walk or fb.Walk,
            Run  = customAnims.Run  or fb.Run,
            animSpeed = 1,
        }
        resetAllButtons()
        setButtonON(applyCustomBtn) applyCustomBtn.Text="Apply Custom: ON"
        activeKiller="Custom"
        stopLoop() nukeAllTracks() task.wait(0.05) startLoop(anims)
    else
        customOn=false
        applyCustomBtn.BackgroundColor3 = COL_BTN
        applyCustomBtn.BackgroundTransparency = 0.1
        applyCustomBtn.Text="Apply Custom: OFF"
        activeKiller=nil stopLoop() nukeAllTracks() task.wait(0.05) startLoop(savedOriginalAnims)
    end
end)

-- ── master gradient heartbeat (topbar only now) ───────────────────────────────
RunService.Heartbeat:Connect(function(dt)
    gradTime = gradTime + dt
    updateGradients(gradTime)
end)

switchTab("Killers")
