-- Project Sakura v3.2 — fix: remove EnumItem type guard (Madium reports Enum.KeyCode as "userdata")
local P=game:GetService("Players") local R=game:GetService("RunService")
local VI=game:GetService("VirtualInputManager") local W=game:GetService("Workspace")
local U=game:GetService("UserInputService") local RS=game:GetService("ReplicatedStorage")
local ST=game:GetService("Stats") local LP=P.LocalPlayer
local PG=LP:WaitForChild("PlayerGui")

if _G.ProjectSakura and _G.ProjectSakura.Cleanup then pcall(_G.ProjectSakura.Cleanup) end

local C={
    PK=Enum.KeyCode.F,
    DK=Enum.KeyCode.Q,
    FB=Enum.UserInputType.MouseButton2,
    DCBtn=Enum.UserInputType.MouseButton2,
    POn=true, PPlyOn=true, PMobOn=true, PPingComp=true,
    PDist=28, PMinCooldown=1.1, PTapMs=40, PBaseDelayMs=250,
    DOn=false, DDist=20, DCooldown=1.5, DBaseDelayMs=280,
    DCOn=true, DCDelayMs=80,
    FOn=false, FDelay=0.12,
    EOn=true, EN=true, EL=true, EH=true, EMD=300,
    EC=Color3.fromRGB(255,255,255),
    Dbg=true,
}

local S={
    Char=nil, HRP=nil, Hum=nil, LP=0, LD=0, LF=0,
    Conns={}, Run=true, FPS=60,
    PendP={}, PendD={},
    StatP=0, StatPP=0, StatD=0,
    Ping=0, PingAt=0, AttN=0, ParryFired=0, ParrySkipped=0,
    GUI=nil, Main=nil,
    LastErr=nil,
}
local Un={list={}, ls=0}
local Obs, TrkA = {}, {}

local function isLoc(m)
    if not m then return true end
    if m==S.Char or m==LP.Character then return true end
    local ch=LP.Character
    return ch and (m==ch or m:IsDescendantOf(ch))
end

local function bindChar(ch)
    S.Char=ch
    S.HRP=ch:WaitForChild("HumanoidRootPart",5)
    S.Hum=ch:WaitForChild("Humanoid",5)
end
if LP.Character then bindChar(LP.Character) end
LP.CharacterAdded:Connect(function(ch)
    bindChar(ch)
    Un.list[ch]=nil
    if Obs[ch] then pcall(function() Obs[ch]:Disconnect() end); Obs[ch]=nil end
end)

local function getPing()
    local t=tick()
    if t-S.PingAt<1 then return S.Ping end
    S.PingAt=t
    local ok,v=pcall(function()
        local n=ST:FindFirstChild("Network")
        local s=n and n:FindFirstChild("ServerStatsItem")
        local d=s and s:FindFirstChild("Data Ping")
        return d and d:GetValue() or 0
    end)
    S.Ping=(ok and v)or 0
    return S.Ping
end

-- FIXED: no type check. pcall catches errors. Enum.KeyCode works in Madium.
local function sendKey(k,h)
    if not VI then S.LastErr="no VIM"; return false end
    local ok,err=pcall(function() VI:SendKeyEvent(true,k,false,game) end)
    if not ok then
        S.LastErr=tostring(err)
        return false, err
    end
    task.delay(h or 0.04,function()
        pcall(function() VI:SendKeyEvent(false,k,false,game) end)
    end)
    return true
end

local function sendMouse(it,h)
    if not VI then return false end
    local n=1
    if it==Enum.UserInputType.MouseButton2 then n=2
    elseif it==Enum.UserInputType.MouseButton3 then n=3 end
    local ok=pcall(function() VI:SendMouseButtonEvent(0,0,n,true,game,0) end)
    if not ok then return false end
    task.delay(h or 0.03,function()
        pcall(function() VI:SendMouseButtonEvent(0,0,n,false,game,0) end)
    end)
    return true
end

local function fireParryNow()
    local t=tick()
    if t-S.LP<C.PMinCooldown then
        S.ParrySkipped=S.ParrySkipped+1
        if C.Dbg then warn(string.format("[Sakura] PARRY skipped (cooldown %.2fs left)",C.PMinCooldown-(t-S.LP))) end
        return false
    end
    S.LP=t
    local ok,err=sendKey(C.PK,C.PTapMs/1000)
    S.ParryFired=S.ParryFired+1
    if C.Dbg then
        warn(string.format("[Sakura] PARRY fired=%s %s | totalFired=%d",
            tostring(ok), err or "", S.ParryFired))
    end
    return ok
end

local function fireDodgeNow()
    local t=tick()
    if t-S.LD<C.DCooldown then return false end
    S.LD=t
    sendKey(C.DK,0.04)
    if C.DCOn then
        task.delay(C.DCDelayMs/1000,function() sendMouse(C.DCBtn,0.02) end)
    end
    if C.Dbg then warn("[Sakura] DODGE") end
    return true
end

local function fireFeintNow()
    local t=tick()
    if t-S.LF<0.45 then return false end
    S.LF=t
    sendMouse(C.FB,0.03)
    if C.Dbg then warn("[Sakura] FEINT") end
    return true
end

local function onAttr(inst,attr)
    if attr~="SwingCommitted" then return end
    if inst:GetAttribute(attr)~=true then return end
    if isLoc(inst) then return end
    local hum=inst:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health<=0 then return end
    task.delay(0.06,function()
        if not inst.Parent then return end
        if inst:GetAttribute("SwingCommitted")~=true then return end
        local root=inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChild("Head")
        if not root or not S.HRP then return end
        local d=(root.Position-S.HRP.Position).Magnitude
        local isPlayer=P:GetPlayerFromCharacter(inst)~=nil
        S.AttN=S.AttN+1
        if C.POn then
            local allow=(isPlayer and C.PPlyOn) or (not isPlayer and C.PMobOn)
            if allow and d<=C.PDist then
                local ping=(C.PPingComp and getPing()) or 0
                local delay=math.max(0.05,(C.PBaseDelayMs-ping/2)/1000)
                table.insert(S.PendP,{unit=inst,hitAt=tick()+delay,tickAt=tick()})
                if C.Dbg then
                    warn(string.format("[Sakura] ATK(attr) %s (%s) → parry +%.0fms",
                        inst.Name, isPlayer and "ply" or "mob", delay*1000))
                end
            end
        end
        if C.DOn and d<=C.DDist then
            local ping=(C.PPingComp and getPing()) or 0
            local delay=math.max(0.05,(C.DBaseDelayMs-ping/2)/1000)
            table.insert(S.PendD,{unit=inst,hitAt=tick()+delay,tickAt=tick()})
        end
    end)
end

local function isAtkAnim(n)
    if not n then return false end
    if n:match("^Swing%d+$") then return true end
    if n=="Critical" or n=="Crit" then return true end
    return false
end

local function observe(m,h)
    if isLoc(m) or Obs[m] then return end
    Obs[m]=m.AttributeChanged:Connect(function(a) onAttr(m,a) end)
    local an=h:FindFirstChildOfClass("Animator") or h:FindFirstChildWhichIsA("Animator")
    if an then
        TrkA[m]=an.AnimationPlayed:Connect(function(tr)
            if isLoc(m) then return end
            local a=tr.Animation
            local n=(a and a.Name) or ""
            if not isAtkAnim(n) then return end
            local root=m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head")
            if not root or not S.HRP then return end
            local d=(root.Position-S.HRP.Position).Magnitude
            local isPlayer=P:GetPlayerFromCharacter(m)~=nil
            S.AttN=S.AttN+1
            local len=tr.Length or 0.4
            local hitEst=len*0.7
            if C.POn then
                local allow=(isPlayer and C.PPlyOn) or (not isPlayer and C.PMobOn)
                if allow and d<=C.PDist then
                    local ping=(C.PPingComp and getPing()) or 0
                    local base=(hitEst*1000)-130
                    local delay=math.max(0.05,(base-ping/2)/1000)
                    table.insert(S.PendP,{unit=m,hitAt=tick()+delay,tickAt=tick()})
                    if C.Dbg then
                        warn(string.format("[Sakura] ATK(anim) %s %s (%s) → parry +%.0fms",
                            n, m.Name, isPlayer and "ply" or "mob", delay*1000))
                    end
                end
            end
        end)
    end
end

local function scanR(ct,out,depth)
    if depth>6 then return end
    for _,ch in ipairs(ct:GetChildren()) do
        if isLoc(ch) then continue end
        if ch:IsA("Model") then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then out[ch]=h else scanR(ch,out,depth+1) end
        elseif ch:IsA("Folder") then scanR(ch,out,depth+1) end
    end
end

local function refreshU()
    local f={}
    for _,p in ipairs(P:GetPlayers()) do
        local ch=p.Character
        if ch and not isLoc(ch) then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then f[ch]=h end
        end
    end
    scanR(W,f,0)
    for m,h in pairs(f) do
        if isLoc(m) or not h.Parent or h.Health<=0 then f[m]=nil
        else observe(m,h) end
    end
    Un.list=f
    Un.ls=tick()
end
refreshU()

local function attachP(p)
    if p==LP then return end
    if p.Character then
        local h=p.Character:FindFirstChildOfClass("Humanoid")
        if h then observe(p.Character,h) end
    end
    p.CharacterAdded:Connect(function(ch)
        local h=ch:WaitForChild("Humanoid",5)
        if h then observe(ch,h); Un.list[ch]=h end
    end)
end
for _,p in ipairs(P:GetPlayers()) do attachP(p) end
P.PlayerAdded:Connect(attachP)

local function watchStats()
    local sp=LP:GetAttribute("Stat_Parries") or 0
    local spp=LP:GetAttribute("Stat_PerfectParries") or 0
    local sd=LP:GetAttribute("Stat_Dodges") or 0
    if sp~=S.StatP then
        if C.Dbg then warn(string.format("[Sakura] ✅ PARRY CONFIRMED (%d → %d)",S.StatP,sp)) end
        S.StatP=sp
    end
    if spp~=S.StatPP then
        if C.Dbg then warn(string.format("[Sakura] ⭐ PERFECT (%d → %d)",S.StatPP,spp)) end
        S.StatPP=spp
    end
    if sd~=S.StatD then
        if C.Dbg then warn(string.format("[Sakura] DODGE CONFIRMED (%d → %d)",S.StatD,sd)) end
        S.StatD=sd
    end
end

table.insert(S.Conns,R.Heartbeat:Connect(function(dt)
    if not S.Run then return end
    if dt and dt>0 then S.FPS=S.FPS*0.9+(1/dt)*0.1 end
    local t=tick()
    if t-Un.ls>=0.4 then refreshU() end
    for i=#S.PendP,1,-1 do
        local a=S.PendP[i]
        if not a.unit or not a.unit.Parent or t-a.tickAt>3 then
            table.remove(S.PendP,i)
        elseif t>=a.hitAt then
            fireParryNow()
            table.remove(S.PendP,i)
        end
    end
    for i=#S.PendD,1,-1 do
        local a=S.PendD[i]
        if not a.unit or not a.unit.Parent or t-a.tickAt>3 then
            table.remove(S.PendD,i)
        elseif t>=a.hitAt then
            fireDodgeNow()
            table.remove(S.PendD,i)
        end
    end
    watchStats()
end))

table.insert(S.Conns,U.InputBegan:Connect(function(inp,gp)
    if gp then return end
    if inp.KeyCode==Enum.KeyCode.F then
        S.LP=tick()
        if C.Dbg then warn("[Sakura] manual F (cooldown reset)") end
    elseif inp.KeyCode==Enum.KeyCode.Q then
        S.LD=tick()
    elseif inp.KeyCode==Enum.KeyCode.RightShift then
        if S.Main then S.Main.Visible=not S.Main.Visible end
    elseif inp.KeyCode==Enum.KeyCode.K then
        print(string.format("[Sakura v3.2] Ping=%.0f Parries=%d Perfect=%d Dodge=%d Att=%d Pend=%d Fired=%d Skipped=%d",
            getPing(),S.StatP,S.StatPP,S.StatD,S.AttN,#S.PendP,S.ParryFired,S.ParrySkipped))
        print(string.format("[Sakura] PK=%s (type=%s) | DK=%s (type=%s) | LastErr=%s",
            tostring(C.PK),type(C.PK),tostring(C.DK),type(C.DK),tostring(S.LastErr or "none")))
    end
end))

local function buildGUI()
    local sg=Instance.new("ScreenGui")
    sg.Name="ProjectSakura" sg.ResetOnSpawn=false sg.Parent=PG
    S.GUI=sg
    local main=Instance.new("Frame",sg)
    main.AnchorPoint=Vector2.new(0.5,0.5) main.Position=UDim2.new(0.5,0,0.5,0)
    main.Size=UDim2.new(0,340,0,210) main.BackgroundColor3=Color3.fromRGB(15,10,20)
    main.BackgroundTransparency=0.04 main.BorderSizePixel=0 main.Parent=sg S.Main=main
    Instance.new("UICorner",main).CornerRadius=UDim.new(0,14)
    local st=Instance.new("UIStroke",main) st.Color=Color3.fromRGB(255,120,160) st.Transparency=0.72
    local ico=Instance.new("Frame",main) ico.Size=UDim2.new(0,32,0,32) ico.Position=UDim2.new(0,14,0,14)
    ico.BackgroundColor3=Color3.fromRGB(255,132,168) ico.BorderSizePixel=0
    Instance.new("UICorner",ico).CornerRadius=UDim.new(0,9)
    local gl=Instance.new("TextLabel",ico) gl.Size=UDim2.new(1,0,1,0) gl.BackgroundTransparency=1
    gl.Text="桜" gl.TextColor3=Color3.fromRGB(26,12,22) gl.Font=Enum.Font.GothamBold gl.TextSize=17
    local bT=Instance.new("TextLabel",main) bT.Size=UDim2.new(1,-60,0,18) bT.Position=UDim2.new(0,54,0,15)
    bT.BackgroundTransparency=1 bT.Text="PROJECT SAKURA v3.2"
    bT.TextColor3=Color3.fromRGB(255,225,235) bT.TextXAlignment=Enum.TextXAlignment.Left
    bT.Font=Enum.Font.GothamBold bT.TextSize=13
    local bS=Instance.new("TextLabel",main) bS.Size=UDim2.new(1,-60,0,14) bS.Position=UDim2.new(0,54,0,33)
    bS.BackgroundTransparency=1 bS.Text="Auto-Parry: ON | Auto-Dodge: "..(C.DOn and "ON" or "OFF")
    bS.TextColor3=Color3.fromRGB(170,150,185) bS.TextXAlignment=Enum.TextXAlignment.Left
    bS.Font=Enum.Font.Gotham bS.TextSize=9
    local status=Instance.new("TextLabel",main)
    status.Size=UDim2.new(1,-28,0,120) status.Position=UDim2.new(0,14,0,62)
    status.BackgroundTransparency=1 status.TextColor3=Color3.fromRGB(220,210,230)
    status.TextXAlignment=Enum.TextXAlignment.Left status.TextYAlignment=Enum.TextYAlignment.Top
    status.Font=Enum.Font.Gotham status.TextSize=11
    local closeB=Instance.new("TextButton",main)
    closeB.Size=UDim2.new(0,26,0,22) closeB.Position=UDim2.new(1,-36,0,16)
    closeB.BackgroundColor3=Color3.fromRGB(30,20,40) closeB.BackgroundTransparency=0.2
    closeB.Text="✕" closeB.TextColor3=Color3.fromRGB(220,200,230)
    closeB.Font=Enum.Font.GothamMedium closeB.TextSize=12 closeB.AutoButtonColor=false
    Instance.new("UICorner",closeB).CornerRadius=UDim.new(0,6)
    closeB.MouseButton1Click:Connect(function() main.Visible=false end)
    task.spawn(function()
        while S.Run do
            task.wait(0.4)
            if not S.Run then break end
            status.Text=string.format(
                "Parries: %d  |  Perfect: %d\nAttacks: %d  |  Pending: %d\nFired: %d  |  Skipped: %d\nPing: %.0fms  |  FPS: %.0f\nPK: %s  |  CD: %.1fs",
                S.StatP, S.StatPP, S.AttN, #S.PendP,
                S.ParryFired, S.ParrySkipped,
                getPing(), S.FPS, tostring(C.PK), C.PMinCooldown)
        end
    end)
    return sg
end
local gui=buildGUI()

local function cleanup()
    S.Run=false
    for _,c in ipairs(S.Conns) do pcall(function() c:Disconnect() end) end
    S.Conns={}
    for _,c in pairs(Obs) do pcall(function() c:Disconnect() end) end
    Obs={}
    for _,c in pairs(TrkA) do pcall(function() c:Disconnect() end) end
    TrkA={}
    if gui then gui:Destroy() end
end

_G.ProjectSakura={
    Config=C, State=S, Cleanup=cleanup,
    TestF=function()
        print("[TestF] Sending F...")
        local ok,err=sendKey(C.PK,0.04)
        print("[TestF] sendKey:",ok,err or "")
        if not ok then
            print("[TestF] Trying keypress fallback...")
            if keypress then
                pcall(function() keypress(0.04) keyrelease() end)
                print("[TestF] keypress attempted (verify in game)")
            else
                print("[TestF] keypress not available")
            end
        end
    end,
    TestQ=function()
        local ok,err=sendKey(C.DK,0.04)
        print("[TestQ] sendKey:",ok,err or "")
    end,
}

print("[Project Sakura] v3.2 | Auto-Parry: ON | Mobs: ON | Players: ON | Dbg: ON")
print("[Project Sakura] ENUM TYPE CHECK FIXED — F will now fire")
print("[Project Sakura] Press K for status | _G.ProjectSakura.TestF() to test")
