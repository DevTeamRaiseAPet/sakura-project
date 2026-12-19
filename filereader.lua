-- Project Sakura v3.0 — Pixel Grounds
-- Parry-only path + independent dodge + dash cancel + player/mob split
local P=game:GetService("Players") local R=game:GetService("RunService")
local VI=game:GetService("VirtualInputManager") local W=game:GetService("Workspace")
local U=game:GetService("UserInputService") local T=game:GetService("TweenService")
local RS=game:GetService("ReplicatedStorage") local ST=game:GetService("Stats")
local LP=P.LocalPlayer local PG=LP:WaitForChild("PlayerGui")

local GID,GN,GC="pg","Pixel Grounds",1.1

local C={
    BGI="rbxassetid://121138830524518",BGT=0.3,AC=Color3.fromRGB(255,132,168),AC2=Color3.fromRGB(190,120,255),
    POn=false,PDist=24,
    PDelayMs=250,-- ms after SwingCommitted before F
    PPingComp=true,-- subtract ping/2
    PMinCooldown=1.1,-- seconds between parries
    PK="F",
    PPlyOn=true,PMobOn=true,-- separate toggles
    PTapMs=40,-- key hold
    FOn=false,-- feint
    FB=Enum.UserInputType.MouseButton2,
    FDelay=0.12,
    DOn=false,-- auto dodge (independent)
    DK="Q",
    DDist=20,
    DDelayMs=280,-- ms after SwingCommitted before Q
    DCooldown=1.5,-- between dodges
    DCOn=true,-- dash cancel (M2) after Q
    DCBtn=Enum.UserInputType.MouseButton2,
    DCDelayMs=80,
    EOn=true,EN=true,EL=true,EH=true,EMD=300,EC=Color3.new(1,1,1),
    Dbg=false,
}

local S={
    Char=nil,HRP=nil,Hum=nil,LastParry=0,LastDodge=0,LastFeint=0,
    Conns={},ESP={},Run=true,FPS=60,Fr=0,GUI=nil,Main=nil,
    PendingParries={},PendingDodges={},-- [unit] = {att,expiry}
    PWindows={},-- [unit] = true while ParryWindow active
    StatParries=0,StatPerfect=0,StatDodges=0,
    Ping=0,LastPingAt=0,
}

local Un={list={},ls=0}
local Obs,TrkA={},{}
local EXC={Swing="1",Critical="1",Block="1",-- attack anims
    Walk="1",Sprint="1",Idle="1",WeaponIdle="1",Equip="1"}
local function isAtkName(n)
    n=n or ""
    if n:match("^Swing%d")or n=="Critical"then return true end
    if n:match("Attack")or n:match("Slash")then return true end
    return false
end
local function isLoc(m)if not m then return true end
    if m==S.Char or m==LP.Character then return true end
    local ch=LP.Character return ch and(m==ch or m:IsDescendantOf(ch))
end

local function bindChar(ch)
    S.Char=ch
    S.HRP=ch:WaitForChild("HumanoidRootPart",5)
    S.Hum=ch:WaitForChild("Humanoid",5)
end
if LP.Character then bindChar(LP.Character)end
LP.CharacterAdded:Connect(function(ch)bindChar(ch)
    Un.list[ch]=nil
    if Obs[ch]then pcall(function()Obs[ch]:Disconnect()end)Obs[ch]=nil end
end)

local function getPing()
    local t=tick()
    if t-S.LastPingAt<1 then return S.Ping end
    S.LastPingAt=t
    local ok,v=pcall(function()
        local n=ST:FindFirstChild("Network")
        local s=n and n:FindFirstChild("ServerStatsItem")
        local d=s and s:FindFirstChild("Data Ping")
        if d then return d:GetValue() end
        return 0
    end)
    S.Ping=(ok and v)or 0
    return S.Ping
end

local function canIn()return true end
local function sendKey(k,h)
    if VI then
        VI:SendKeyEvent(true,k,false,game)
        task.delay(h or 0.04,function()pcall(function()VI:SendKeyEvent(false,k,false,game)end)end)
        return true
    end
    return false
end
local function sendMouse(it,h)
    local n=it==Enum.UserInputType.MouseButton2 and 2 or 1
    if VI then
        pcall(function()VI:SendMouseButtonEvent(0,0,n,true,game,0)end)
        task.delay(h or 0.03,function()pcall(function()VI:SendMouseButtonEvent(0,0,n,false,game,0)end)end)
        return true
    end
    return false
end

local function fireParryNow()
    local t=tick()
    if t-S.LastParry<C.PMinCooldown then return false end
    S.LastParry=t
    sendKey(C.PK,C.PTapMs/1000)
    if C.Dbg then warn(string.format("[Sakura] PARRY (cd until %.2f)",t+C.PMinCooldown))end
    return true
end

local function fireDodgeNow()
    local t=tick()
    if t-S.LastDodge<C.DCooldown then return false end
    S.LastDodge=t
    sendKey(C.DK,0.04)
    if C.DCOn then
        task.delay(C.DCDelayMs/1000,function()sendMouse(C.DCBtn,0.02)end)
    end
    if C.Dbg then warn("[Sakura] DODGE")end
    return true
end

local function fireFeintNow()
    local t=tick()
    if t-S.LastFeint<0.45 then return false end
    S.LastFeint=t
    sendMouse(C.FB,0.03)
    if C.Dbg then warn("[Sakura] FEINT")end
    return true
end

-- Detect SwingCommitted attribute → schedule parry/dodge
local function onAttr(inst,attr)
    if attr~="SwingCommitted"then return end
    local v=inst:GetAttribute(attr)
    if v~=true then return end
    if isLoc(inst)then return end
    local hum=inst:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health<=0 then return end
    local root=inst:FindFirstChild("HumanoidRootPart")or inst:FindFirstChild("Head")
    if not root or not S.HRP then return end
    local d=(root.Position-S.HRP.Position).Magnitude
    if d>C.PDist and d>C.DDist then return end

    -- validate duration: sample after 50ms, must still be true (filters dummy spam)
    local unit=inst
    task.delay(0.05,function()
        if not unit.Parent then return end
        if unit:GetAttribute("SwingCommitted")~=true then return end
        -- real attack detected
        local isPlayer=P:GetPlayerFromCharacter(unit)~=nil
        local allowParry=C.POn and((isPlayer and C.PPlyOn)or(not isPlayer and C.PMobOn))
        local allowDodge=C.DOn
        if not allowParry and not allowDodge then return end

        -- get current attack start time - we're ~50ms after start now
        local startAt=tick()-0.05

        -- PARRY pending
        if allowParry and d<=C.PDist then
            local ping=(C.PPingComp and getPing())or 0
            local delay=(C.PDelayMs-ping/2)/1000
            if delay<0.05 then delay=0.05 end
            local att={unit=unit,hitAt=startAt+delay,tickAt=tick()}
            table.insert(S.PendingParries,att)
            if C.Dbg then warn(string.format("[Sakura] attack detected from %s (player=%s) → parry in %.0fms",
                unit.Name,tostring(isPlayer),delay*1000))end
        end
        -- DODGE pending
        if allowDodge and d<=C.DDist then
            local ping=(C.PPingComp and getPing())or 0
            local delay=(C.DDelayMs-ping/2)/1000
            if delay<0.05 then delay=0.05 end
            table.insert(S.PendingDodges,{unit=unit,hitAt=startAt+delay,tickAt=tick()})
        end
    end)
end

local function observe(m,h)
    if isLoc(m)or Obs[m]then return end
    local c=m.AttributeChanged:Connect(function(a)onAttr(m,a)end)
    Obs[m]=c
    -- also observe animator for mobs (their SwingCommitted is broken)
    local an=h:FindFirstChildOfClass("Animator")or h:FindFirstChildWhichIsA("Animator")
    if an and not P:GetPlayerFromCharacter(m)then
        -- mobs: animation fallback
        TrkA[m]=an.AnimationPlayed:Connect(function(tr)
            if isLoc(m)then return end
            local a=tr.Animation
            local n=(a and a.Name)or""
            if not isAtkName(n)then return end
            local root=m:FindFirstChild("HumanoidRootPart")or m:FindFirstChild("Head")
            if not root or not S.HRP then return end
            if (root.Position-S.HRP.Position).Magnitude>C.PDist then return end
            local isPlayer=P:GetPlayerFromCharacter(m)~=nil
            local allowParry=C.POn and((isPlayer and C.PPlyOn)or(not isPlayer and C.PMobOn))
            if not allowParry then return end
            -- for mobs, infer hit time from anim length * 0.7 (heuristic)
            local len=tr.Length or 0.4
            local hitDelay=math.clamp(len*0.7,0.15,0.9)
            local ping=(C.PPingComp and getPing())or 0
            local delay=math.max(0.05,hitDelay-ping/2/1000)
            table.insert(S.PendingParries,{unit=m,hitAt=tick()+delay,tickAt=tick()})
            if C.Dbg then warn(string.format("[Sakura] MOB anim %s from %s → parry in %.0fms",n,m.Name,delay*1000))end
        end)
    end
end

local function scanR(ct,out,d)if d>6 then return end
    for _,ch in ipairs(ct:GetChildren())do
        if isLoc(ch)then continue end
        if ch:IsA("Model")then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then out[ch]=h else scanR(ch,out,d+1)end
        elseif ch:IsA("Folder")then scanR(ch,out,d+1)end
    end
end
local function refreshU()
    local f={}
    for _,p in ipairs(P:GetPlayers())do
        local ch=p.Character
        if ch and not isLoc(ch)then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then f[ch]=h end
        end
    end
    scanR(W,f,0)
    for m,h in pairs(f)do
        if isLoc(m)or not h.Parent or h.Health<=0 then f[m]=nil else observe(m,h)end
    end
    Un.list=f Un.ls=tick()
end
refreshU()
local function attachP(p)
    if p==LP then return end
    if p.Character then
        local h=p.Character:FindFirstChildOfClass("Humanoid")
        if h then observe(p.Character,h)end
    end
    p.CharacterAdded:Connect(function(ch)
        local h=ch:WaitForChild("Humanoid",5)
        if h then observe(ch,h)Un.list[ch]=h end
    end)
end
for _,p in ipairs(P:GetPlayers())do attachP(p)end
P.PlayerAdded:Connect(attachP)

-- Track our own ParryWindow for confirmation
local ParryActive=false
LP.CharacterAdded:Connect(function(ch)
    task.wait(0.5)
    ch=LP.Character or ch
    if not ch then return end
    table.insert(S.Conns,ch.AttributeChanged:Connect(function(a)
        if a=="ParryWindow"then
            local v=ch:GetAttribute(a)
            ParryActive=v==true
            if C.Dbg and v then warn("[Sakura] OUR ParryWindow OPEN")end
        end
    end))
end)
task.delay(0.5,function()
    local ch=LP.Character
    if ch then
        table.insert(S.Conns,ch.AttributeChanged:Connect(function(a)
            if a=="ParryWindow"then
                ParryActive=ch:GetAttribute(a)==true
            end
        end))
    end
end)
-- Watch LP.Stat_Parries for confirmation
local function watchStats()
    local sp=LP:GetAttribute("Stat_Parries")or 0
    local spp=LP:GetAttribute("Stat_PerfectParries")or 0
    local sd=LP:GetAttribute("Stat_Dodges")or 0
    if sp~=S.StatParries or spp~=S.StatPerfect or sd~=S.StatDodges then
        if sp~=S.StatParries and C.Dbg then
            warn(string.format("[Sakura] Stat_Parries %d→%d (+%d)",S.StatParries,sp,sp-S.StatParries))
        end
        if spp~=S.StatPerfect and C.Dbg then
            warn(string.format("[Sakura] PERFECT PARRY +%d",spp-S.StatPerfect))
        end
        S.StatParries=sp S.StatPerfect=spp S.StatDodges=sd
    end
end

-- Main heartbeat: fire pending parries/dodges when time comes
table.insert(S.Conns,R.Heartbeat:Connect(function(dt)
    if not S.Run then return end
    if dt and dt>0 then S.FPS=S.FPS*0.9+(1/dt)*0.1 end
    local t=tick()
    if t-Un.ls>=0.4 then refreshU()end
    -- parries
    for i=#S.PendingParries,1,-1 do
        local a=S.PendingParries[i]
        if not a.unit or not a.unit.Parent or t-a.tickAt>3 then
            table.remove(S.PendingParries,i)
        elseif t>=a.hitAt then
            fireParryNow()
            table.remove(S.PendingParries,i)
        end
    end
    -- dodges
    for i=#S.PendingDodges,1,-1 do
        local a=S.PendingDodges[i]
        if not a.unit or not a.unit.Parent or t-a.tickAt>3 then
            table.remove(S.PendingDodges,i)
        elseif t>=a.hitAt then
            fireDodgeNow()
            table.remove(S.PendingDodges,i)
        end
    end
    watchStats()
end))

local nG
local function notify(txt,dur)
    if not nG then
        nG=Instance.new("ScreenGui")nG.Name="SakuraToasts"nG.ResetOnSpawn=false
        nG.ZIndexBehavior=Enum.ZIndexBehavior.Sibling nG.Parent=PG
    end
    local t=Instance.new("Frame")t.Size=UDim2.new(0,300,0,44)
    t.Position=UDim2.new(1,-320,0,20+#nG:GetChildren()*50)
    t.BackgroundColor3=Color3.fromRGB(22,16,28)t.BackgroundTransparency=0.08 t.Parent=nG
    Instance.new("UICorner",t).CornerRadius=UDim.new(0,10)
    local s=Instance.new("UIStroke",t)s.Color=C.AC s.Transparency=0.55
    local l=Instance.new("TextLabel")l.Size=UDim2.new(1,-20,1,0)l.Position=UDim2.new(0,14,0,0)
    l.BackgroundTransparency=1 l.Text=txt l.TextColor3=Color3.fromRGB(235,230,240)
    l.Font=Enum.Font.Gotham l.TextSize=13 l.TextXAlignment=Enum.TextXAlignment.Left l.Parent=t
    task.delay(dur or 2.5,function()
        local tw=T:Create(t,TweenInfo.new(0.25),{BackgroundTransparency=1})tw:Play()
        tw.Completed:Connect(function()t:Destroy()end)
    end)
end

-- ESP (left HP bar)
local function hpC(p)return Color3.fromHSV(math.clamp(p,0,1)*0.33,1,1)end
local function mkE(u)
    local h=u:FindFirstChildOfClass("Humanoid")
    local hd=u:FindFirstChild("Head")or u:FindFirstChild("HumanoidRootPart")
    if not h or not hd then return end
    local bb=Instance.new("BillboardGui")bb.Size=UDim2.new(0,150,0,68)
    bb.StudsOffset=Vector3.new(0,3.2,0)bb.AlwaysOnTop=true bb.Adornee=hd bb.Parent=hd
    local bg=Instance.new("Frame")bg.Size=UDim2.new(0,7,0,46)bg.Position=UDim2.new(0,2,0.5,-23)
    bg.BackgroundColor3=Color3.fromRGB(24,22,30)bg.BackgroundTransparency=0.2 bg.BorderSizePixel=0 bg.Parent=bb
    Instance.new("UICorner",bg).CornerRadius=UDim.new(0,2)
    local st=Instance.new("UIStroke",bg)st.Color=Color3.new(1,1,1)st.Transparency=0.55
    local fl=Instance.new("Frame")fl.AnchorPoint=Vector2.new(0,1)fl.Position=UDim2.new(0,0,1,0)
    fl.Size=UDim2.new(1,0,1,0)fl.BackgroundColor3=Color3.fromRGB(0,255,0)fl.BorderSizePixel=0 fl.Parent=bg
    Instance.new("UICorner",fl).CornerRadius=UDim.new(0,2)
    local info=Instance.new("Frame")info.Size=UDim2.new(1,-20,1,-8)info.Position=UDim2.new(0,14,0,4)
    info.BackgroundTransparency=1 info.Parent=bb
    local function lb(y,hh,f)local l=Instance.new("TextLabel")l.Size=UDim2.new(1,0,0,hh)
        l.Position=UDim2.new(0,0,0,y)l.BackgroundTransparency=1 l.TextStrokeTransparency=0.55
        l.TextScaled=true l.Font=f l.Parent=info return l end
    local nL=lb(0,18,Enum.Font.GothamBold)nL.TextColor3=C.EC
    local lL=lb(18,16,Enum.Font.GothamMedium)lL.TextColor3=Color3.fromRGB(255,220,230)
    local hL=lb(34,18,Enum.Font.GothamMedium)hL.TextColor3=Color3.new(1,1,1)
    return{bb=bb,fl=fl,nL=nL,lL=lL,hL=hL,u=u}
end
local function updE(e)
    local u=e.u if not u or not u.Parent or isLoc(u)then return end
    local h=u:FindFirstChildOfClass("Humanoid")if not h then return end
    local pct=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
    e.fl.Size=UDim2.new(1,0,pct,0)e.fl.BackgroundColor3=hpC(pct)
    local p=P:GetPlayerFromCharacter(u)
    local nm=u:GetAttribute("CharacterName")or u.Name
    if p and p.DisplayName and p.DisplayName~=""then nm=p.DisplayName end
    e.nL.Text=C.EN and nm or""e.nL.Visible=C.EN
    local lv=p and (p:GetAttribute("Level")or"?")or u:GetAttribute("Level")or"?"
    e.lL.Text=C.EL and("Lv. "..tostring(lv))or""e.lL.Visible=C.EL
    if C.EH then e.hL.Text=string.format("%d / %d",math.ceil(h.Health),math.ceil(h.MaxHealth))
        e.hL.TextColor3=hpC(pct)else e.hL.Text=""end
    e.hL.Visible=C.EH
end
local function rmE(u)local e=S.ESP[u]if not e then return end if e.bb then e.bb:Destroy()end S.ESP[u]=nil end
local function refESP()
    if not C.EOn then for u in pairs(S.ESP)do rmE(u)end return end
    for u in pairs(S.ESP)do if not u.Parent or isLoc(u)then rmE(u)end end
    if not S.HRP then return end
    for u in pairs(Un.list)do if u.Parent and not isLoc(u)then
        local h=u:FindFirstChildOfClass("Humanoid")if h and h.Health>0 then
            local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
            if r then local d=(r.Position-S.HRP.Position).Magnitude
                if d>C.EMD then if S.ESP[u]then rmE(u)end
                elseif not S.ESP[u]then S.ESP[u]=mkE(u)else updE(S.ESP[u])end end
        elseif S.ESP[u]then rmE(u)end end end end

-- GUI
local function buildGUI()
    local sg=Instance.new("ScreenGui")sg.Name="ProjectSakura"sg.ResetOnSpawn=false
    sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling sg.Parent=PG S.GUI=sg
    local main=Instance.new("Frame")main.AnchorPoint=Vector2.new(0.5,0.5)
    main.Position=UDim2.new(0.5,0,0.5,0)main.Size=UDim2.new(0,700,0,540)
    main.BackgroundColor3=Color3.fromRGB(15,10,20)main.BackgroundTransparency=0.04
    main.BorderSizePixel=0 main.Parent=sg S.Main=main
    Instance.new("UICorner",main).CornerRadius=UDim.new(0,16)
    local bg=Instance.new("ImageLabel",main)bg.Size=UDim2.new(1,0,1,0)bg.BackgroundTransparency=1
    bg.Image=C.BGI bg.ImageTransparency=C.BGT bg.ScaleType=Enum.ScaleType.Crop bg.ZIndex=0
    Instance.new("UICorner",bg).CornerRadius=UDim.new(0,16)
    local ov=Instance.new("Frame",main)ov.Size=UDim2.new(1,0,1,0)ov.BackgroundColor3=Color3.fromRGB(10,6,16)
    ov.BackgroundTransparency=0.3 ov.BorderSizePixel=0 ov.ZIndex=1
    Instance.new("UICorner",ov).CornerRadius=UDim.new(0,16)
    local hdr=Instance.new("Frame",main)hdr.Size=UDim2.new(1,0,0,60)
    hdr.BackgroundColor3=Color3.fromRGB(18,12,24)hdr.BackgroundTransparency=0.22
    hdr.BorderSizePixel=0 hdr.ZIndex=4
    local ico=Instance.new("Frame",hdr)ico.Size=UDim2.new(0,36,0,36)ico.Position=UDim2.new(0,16,0.5,-18)
    ico.BackgroundColor3=C.AC ico.BorderSizePixel=0 ico.ZIndex=6
    Instance.new("UICorner",ico).CornerRadius=UDim.new(0,10)
    local gl=Instance.new("TextLabel",ico)gl.Size=UDim2.new(1,0,1,0)gl.BackgroundTransparency=1 gl.Text="桜"
    gl.TextColor3=Color3.fromRGB(26,12,22)gl.Font=Enum.Font.GothamBold gl.TextSize=19 gl.ZIndex=7
    local bT=Instance.new("TextLabel",hdr)bT.Size=UDim2.new(0,240,0,20)bT.Position=UDim2.new(0,62,0,12)
    bT.BackgroundTransparency=1 bT.Text="PROJECT SAKURA"bT.TextColor3=Color3.fromRGB(255,225,235)
    bT.TextXAlignment=Enum.TextXAlignment.Left bT.Font=Enum.Font.GothamBold bT.TextSize=15 bT.ZIndex=6
    local bS=Instance.new("TextLabel",hdr)bS.Size=UDim2.new(0,320,0,14)bS.Position=UDim2.new(0,62,0,31)
    bS.BackgroundTransparency=1 bS.Text="v3.0  •  "..GN bS.TextColor3=Color3.fromRGB(170,150,185)
    bS.TextXAlignment=Enum.TextXAlignment.Left bS.Font=Enum.Font.Gotham bS.TextSize=9 bS.ZIndex=6
    local statL=Instance.new("TextLabel",hdr)statL.Size=UDim2.new(0,240,0,36)
    statL.Position=UDim2.new(1,-256,0.5,-18)statL.BackgroundTransparency=1
    statL.Text="FPS 60  |  Parries: 244"statL.TextColor3=C.AC
    statL.TextXAlignment=Enum.TextXAlignment.Right statL.Font=Enum.Font.GothamMedium
    statL.TextSize=11 statL.ZIndex=6
    local function wb(txt)local b=Instance.new("TextButton",hdr)b.Size=UDim2.new(0,28,0,26)
        b.BackgroundColor3=Color3.fromRGB(30,20,40)b.BackgroundTransparency=0.2 b.Text=txt
        b.TextColor3=Color3.fromRGB(220,200,230)b.Font=Enum.Font.GothamMedium b.TextSize=13
        b.AutoButtonColor=false b.ZIndex=7 b.Active=true
        Instance.new("UICorner",b).CornerRadius=UDim.new(0,7)return b end
    local closeB=wb("✕")closeB.Position=UDim2.new(1,-38,0.5,-13)
    local minB=wb("—")minB.Position=UDim2.new(1,-70,0.5,-13)
    local drag,ds,sp=false,nil,nil
    hdr.InputBegan:Connect(function(inp)if inp.UserInputType~=Enum.UserInputType.MouseButton1
        and inp.UserInputType~=Enum.UserInputType.Touch then return end
        local t=inp.Target while t and t~=hdr do if t:IsA("GuiButton")then return end t=t.Parent end
        drag=true ds=inp.Position sp=main.Position
        inp.Changed:Connect(function()if inp.UserInputState==Enum.UserInputState.End then drag=false end end)end)
    U.InputChanged:Connect(function(inp)if drag and(inp.UserInputType==Enum.UserInputType.MouseMovement
        or inp.UserInputType==Enum.UserInputType.Touch)then
        local d=inp.Position-ds
        main.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)end end)

    local content=Instance.new("Frame",main)content.Size=UDim2.new(1,-32,1,-76)
    content.Position=UDim2.new(0,16,0,68)content.BackgroundTransparency=1 content.ZIndex=4
    local scroll=Instance.new("ScrollingFrame",content)scroll.Size=UDim2.new(1,0,1,0)
    scroll.BackgroundTransparency=1 scroll.BorderSizePixel=0 scroll.ScrollBarThickness=3
    scroll.ScrollBarImageColor3=C.AC scroll.CanvasSize=UDim2.new(0,0,0,0)
    scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
    local lay=Instance.new("UIListLayout",scroll)lay.FillDirection=Enum.FillDirection.Vertical
    lay.Padding=UDim.new(0,8)lay.SortOrder=Enum.SortOrder.LayoutOrder

    local function card(title)
        local f=Instance.new("Frame",scroll)f.Size=UDim2.new(1,-10,0,0)
        f.AutomaticSize=Enum.AutomaticSize.Y f.BackgroundColor3=Color3.fromRGB(22,15,30)
        f.BackgroundTransparency=0.18 f.BorderSizePixel=0
        Instance.new("UICorner",f).CornerRadius=UDim.new(0,12)
        local p=Instance.new("UIPadding",f)p.PaddingTop=UDim.new(0,10)p.PaddingBottom=UDim.new(0,12)
        p.PaddingLeft=UDim.new(0,14)p.PaddingRight=UDim.new(0,14)
        local l=Instance.new("UIListLayout",f)l.FillDirection=Enum.FillDirection.Vertical
        l.Padding=UDim.new(0,7)l.SortOrder=Enum.SortOrder.LayoutOrder
        if title then
            local tl=Instance.new("TextLabel",f)tl.Size=UDim2.new(1,0,0,16)
            tl.BackgroundTransparency=1 tl.Text=string.upper(title)tl.TextColor3=C.AC
            tl.Font=Enum.Font.GothamBold tl.TextSize=10
            tl.TextXAlignment=Enum.TextXAlignment.Left tl.LayoutOrder=1
            f:SetAttribute("RO",1)
        end
        return f
    end
    local function addR(f,r)local o=(f:GetAttribute("RO")or 0)+1 f:SetAttribute("RO",o)
        r.LayoutOrder=o r.Parent=f end
    local function addT(f,lb,k)
        local r=Instance.new("Frame")r.Size=UDim2.new(1,0,0,30)r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)l.Size=UDim2.new(1,-60,1,0)l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)
        l.TextXAlignment=Enum.TextXAlignment.Left l.Font=Enum.Font.Gotham l.TextSize=13
        local b=Instance.new("TextButton",r)b.Size=UDim2.new(0,42,0,20)b.Position=UDim2.new(1,-42,0.5,-10)
        b.BackgroundColor3=C[k]and C.AC or Color3.fromRGB(52,42,68)b.Text=""
        b.AutoButtonColor=false b.Active=true
        Instance.new("UICorner",b).CornerRadius=UDim.new(1,0)
        local kn=Instance.new("Frame",b)kn.Size=UDim2.new(0,15,0,15)
        kn.Position=C[k]and UDim2.new(1,-18,0.5,-7.5)or UDim2.new(0,3,0.5,-7.5)
        kn.BackgroundColor3=Color3.new(1,1,1)kn.BorderSizePixel=0
        Instance.new("UICorner",kn).CornerRadius=UDim.new(1,0)
        b.MouseButton1Click:Connect(function()
            C[k]=not C[k]
            b.BackgroundColor3=C[k]and C.AC or Color3.fromRGB(52,42,68)
            kn.Position=C[k]and UDim2.new(1,-18,0.5,-7.5)or UDim2.new(0,3,0.5,-7.5)
        end)
    end
    local function addS(f,lb,k,mn,mx,st,fmt)
        local r=Instance.new("Frame")r.Size=UDim2.new(1,0,0,44)r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)l.Size=UDim2.new(0.6,0,0,16)l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)
        l.TextXAlignment=Enum.TextXAlignment.Left l.Font=Enum.Font.Gotham l.TextSize=12
        local v=Instance.new("TextLabel",r)v.Size=UDim2.new(0,64,0,18)v.Position=UDim2.new(1,-64,0,-1)
        v.BackgroundColor3=Color3.fromRGB(36,24,48)v.Text=(fmt or tostring)(C[k])v.TextColor3=C.AC
        v.Font=Enum.Font.GothamMedium v.TextSize=11
        Instance.new("UICorner",v).CornerRadius=UDim.new(0,6)
        local tr=Instance.new("Frame",r)tr.Size=UDim2.new(1,0,0,5)tr.Position=UDim2.new(0,0,0,28)
        tr.BackgroundColor3=Color3.fromRGB(52,42,68)tr.BorderSizePixel=0
        Instance.new("UICorner",tr).CornerRadius=UDim.new(1,0)
        local fl=Instance.new("Frame",tr)
        local pct=(C[k]-mn)/(mx-mn)fl.Size=UDim2.new(math.clamp(pct,0,1),0,1,0)
        fl.BackgroundColor3=C.AC fl.BorderSizePixel=0
        Instance.new("UICorner",fl).CornerRadius=UDim.new(1,0)
        local b=Instance.new("TextButton",r)b.Size=UDim2.new(1,0,0,32)b.Position=UDim2.new(0,0,0,12)
        b.BackgroundTransparency=1 b.Text=""b.Active=true
        local dr=false
        local function upd(x)
            local rel=math.clamp((x-tr.AbsolutePosition.X)/tr.AbsoluteSize.X,0,1)
            local val=mn+(mx-mn)*rel
            if st then val=math.floor(val/st+0.5)*st end
            C[k]=val fl.Size=UDim2.new(rel,0,1,0)v.Text=(fmt or tostring)(val)
        end
        b.InputBegan:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
                dr=true upd(inp.Position.X)
            end
        end)
        U.InputChanged:Connect(function(inp)
            if dr and(inp.UserInputType==Enum.UserInputType.MouseMovement
                or inp.UserInputType==Enum.UserInputType.Touch)then upd(inp.Position.X)end
        end)
        U.InputEnded:Connect(function(inp)
            if dr and(inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch)then dr=false end
        end)
    end

    -- PARRY section
    local pc=card("Auto Parry — F (parry only)")
    addT(pc,"Enable Auto Parry","POn")
    addT(pc,"Parry Players","PPlyOn")
    addT(pc,"Parry Mobs","PMobOn")
    addT(pc,"Ping Compensation","PPingComp")
    addS(pc,"Parry Distance (studs)","PDist",5,60,1,function(v)return string.format("%.0f",v)end)
    addS(pc,"Delay after SwingCommitted (ms)","PDelayMs",50,500,10,function(v)return string.format("%.0f",v)end)
    addS(pc,"Min Cooldown between parries (s)","PMinCooldown",0.5,2,0.05,function(v)return string.format("%.2f",v)end)

    -- DODGE section
    local dc=card("Auto Dodge — Q (independent)")
    addT(dc,"Enable Auto Dodge","DOn")
    addT(dc,"Dash Cancel via M2","DCOn")
    addS(dc,"Dodge Distance","DDist",5,60,1,function(v)return string.format("%.0f",v)end)
    addS(dc,"Dodge Delay (ms)","DDelayMs",50,500,10,function(v)return string.format("%.0f",v)end)
    addS(dc,"Dodge Cooldown (s)","DCooldown",0.5,3,0.05,function(v)return string.format("%.2f",v)end)
    addS(dc,"Dash Cancel Delay (ms)","DCDelayMs",20,300,10,function(v)return string.format("%.0f",v)end)

    -- FEINT section
    local fc=card("Feint — RMB")
    addT(fc,"Enable Auto Feint","FOn")
    addS(fc,"Feint Delay after SwingCommitted (s)","FDelay",0.02,0.5,0.01,function(v)return string.format("%.2f",v)end)

    -- ESP section
    local ec=card("ESP")
    addT(ec,"ESP Enabled","EOn")
    addT(ec,"Show Name","EN")
    addT(ec,"Show Level","EL")
    addT(ec,"Show HP","EH")
    addS(ec,"ESP Max Distance","EMD",50,1000,10,function(v)return string.format("%.0fm",v)end)

    -- Debug
    local dbg=card("Debug")
    addT(dbg,"Debug Logging","Dbg")

    local min=false
    closeB.MouseButton1Click:Connect(function()main.Visible=false end)
    minB.MouseButton1Click:Connect(function()
        min=not min
        main.Size=min and UDim2.new(0,700,0,60)or UDim2.new(0,700,0,540)
        content.Visible=not min
    end)

    task.spawn(function()
        while S.Run do
            task.wait(0.4)if not S.Run then break end
            statL.Text=string.format("FPS %.0f  |  Parries: %d  |  Perfect: %d  |  Dodges: %d",
                S.FPS,S.StatParries,S.StatPerfect,S.StatDodges)
        end
    end)
    local sc=Instance.new("UIScale",main)sc.Scale=0
    T:Create(sc,TweenInfo.new(0.4,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Scale=1}):Play()
    task.delay(1.2,function()if sc and sc.Parent then sc.Scale=1 end end)
    return sg
end
local gui=buildGUI()

table.insert(S.Conns,U.InputBegan:Connect(function(inp,gp)
    if gp then return end
    if inp.KeyCode==Enum.KeyCode.RightShift then
        if S.Main then S.Main.Visible=not S.Main.Visible end
    elseif inp.KeyCode==Enum.KeyCode.K then
        print(string.format("[Sakura] v3.0 | Game: %s | Ping: %.0fms | Parries: %d | Perfect: %d",
            game.Name,getPing(),S.StatParries,S.StatPerfect))
        print(string.format("[Sakura] Pending parries: %d | Pending dodges: %d",
            #S.PendingParries,#S.PendingDodges))
    end
end))

local function cleanup()
    S.Run=false
    for _,c in ipairs(S.Conns)do pcall(function()c:Disconnect()end)end
    S.Conns={}
    for _,c in pairs(Obs)do pcall(function()c:Disconnect()end)end
    Obs={}
    for _,c in pairs(TrkA)do pcall(function()c:Disconnect()end)end
    TrkA={}
    for u in pairs(S.ESP)do rmE(u)end
    if gui then gui:Destroy()end
    if nG then nG:Destroy()end
end

_G.ProjectSakura={Config=C,State=S,Cleanup=cleanup,Notify=notify,
    FireParry=fireParryNow,FireDodge=fireDodgeNow,FireFeint=fireFeintNow,RefreshUnits=refreshU}
notify("Sakura v3.0 — "..GN)
print(string.format("[Project Sakura] v3.0 | %s | 1.1s parry CD | ping comp ON",game.Name))
