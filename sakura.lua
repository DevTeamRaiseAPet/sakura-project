-- Project Sakura v4.2 — facing + LOS check, attack-part watch, player detection
local P=game:GetService("Players") local R=game:GetService("RunService")
local VI=game:GetService("VirtualInputManager") local W=game:GetService("Workspace")
local U=game:GetService("UserInputService") local T=game:GetService("TweenService")
local RS=game:GetService("ReplicatedStorage") local ST=game:GetService("Stats")
local LP=P.LocalPlayer local PG=LP:WaitForChild("PlayerGui")

if _G.ProjectSakura and _G.ProjectSakura.Cleanup then pcall(_G.ProjectSakura.Cleanup) end

local C={
    BgId="rbxassetid://121138830524518", BgTr=0.30,
    Acc=Color3.fromRGB(255,132,168), Acc2=Color3.fromRGB(190,120,255),
    POn=true, PPly=true, PMob=true, PingComp=true,
    ParryCD=1.1, TapMs=40, BaseDelayMs=250,
    PK=Enum.KeyCode.F,
    UseRemoteFallback=true,
    AutoFeint=true, FeintCD=0.2,
    ShowHB=true, AttHBRange=15, PlrHBRange=3,
    FaceDot=0.0,         -- NEW: attacker must face player within this dot product
    UseLOS=true,          -- NEW: raycast check
    RecheckAtFire=true,   -- NEW: re-verify facing at fire time
    WatchParts=false,     -- NEW: diagnostic for projectile/hitbox parts
    DOn=false, DDist=20, DCD=1.5, DDelayMs=280,
    DCancelOn=true, DCancelMs=80,
    DK=Enum.KeyCode.Q, DCBtn=Enum.UserInputType.MouseButton2,
    FOn=false, FB=Enum.UserInputType.MouseButton2, FDelay=0.12,
    EOn=true, EN=true, EL=true, EH=true, EMD=300, EMobs=true,
    EC=Color3.new(1,1,1),
    Dbg=true, IntroOn=true,
    PlayerAnimDetect=true, AttackAnimHook=true,
}

local S={
    Char=nil, HRP=nil, Hum=nil,
    LP=0, LD=0, LF=0,
    Conns={}, Run=true, FPS=60,
    PendP={}, PendD={},
    AttHB={}, PlrHB=nil,
    ESP={}, Obs={}, AnimObs={},
    Units={list={}, ls=0},
    Stats={parries=0, perfect=0, dodges=0},
    Ping=0, PingAt=0,
    Atk=0, FireOK=0, FireFail=0, OverlapMiss=0, FeintCount=0,
    FaceSkip=0, LOSSkip=0, RecheckSkip=0,
    LastAtt={},
    GUI=nil, Main=nil,
    LastVimErr=nil, LastRemErr=nil,
    AttackAnimHooked=false, VfxHooked=false, AfterImgHooked=false,
    PartWatcher=nil,
}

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
    S.Units.list[ch]=nil
    if S.Obs[ch] then pcall(function() S.Obs[ch]:Disconnect() end); S.Obs[ch]=nil end
    if S.PlrHB then pcall(function() S.PlrHB:Destroy() end); S.PlrHB=nil end
    task.wait(1)
    if C.ShowHB then createPlrHB() end
end)

local function getPing()
    local t=tick()
    if t-S.PingAt<1 then return S.Ping end
    S.PingAt=t
    local ok,v=pcall(function()
        local n=ST:FindFirstChild("Network")
        local ss=n and n:FindFirstChild("ServerStatsItem")
        local dp=ss and ss:FindFirstChild("Data Ping")
        return dp and dp:GetValue() or 0
    end)
    S.Ping=(ok and v)or 0
    return S.Ping
end

local function fireVIM(key,hold)
    if not VI then S.LastVimErr="no VIM"; return false end
    local ok,err=pcall(function() VI:SendKeyEvent(true,key,false,game) end)
    if not ok then S.LastVimErr=tostring(err); return false end
    task.delay(hold or 0.04,function()
        pcall(function() VI:SendKeyEvent(false,key,false,game) end)
    end)
    S.LastVimErr=nil
    return true
end

local function fireBlockRem()
    local base=RS:FindFirstChild("Remotes")
    local glb=base and base:FindFirstChild("Global")
    local cmb=glb and glb:FindFirstChild("Combat")
    local blk=cmb and cmb:FindFirstChild("Block")
    if not blk then S.LastRemErr="no Block"; return false end
    local ok,err=pcall(function() blk:FireServer() end)
    if not ok then S.LastRemErr=tostring(err); return false end
    S.LastRemErr=nil
    return true
end

local function fireMouse(btn,hold)
    if not VI then return false end
    local n=1
    if btn==Enum.UserInputType.MouseButton2 then n=2
    elseif btn==Enum.UserInputType.MouseButton3 then n=3 end
    local ok=pcall(function() VI:SendMouseButtonEvent(0,0,n,true,game,0) end)
    if not ok then return false end
    task.delay(hold or 0.03,function()
        pcall(function() VI:SendMouseButtonEvent(0,0,n,false,game,0) end)
    end)
    return true
end

local function getHBCont()
    local c=W:FindFirstChild("SakuraHBViz")
    if not c then c=Instance.new("Folder"); c.Name="SakuraHBViz"; c.Parent=W end
    return c
end

local function createPart(hrp,radius,col)
    if not hrp then return nil end
    local p=Instance.new("Part")
    p.Shape=Enum.PartType.Ball
    p.Size=Vector3.new(radius*2,radius*2,radius*2)
    p.CFrame=hrp.CFrame
    p.CanCollide=false p.Anchored=false p.Massless=true
    p.Material=Enum.Material.Neon
    p.Transparency=0.55 p.Color=col
    p.CanTouch=false p.CanQuery=false
    p.Parent=getHBCont()
    local w=Instance.new("WeldConstraint")
    w.Part0=p w.Part1=hrp w.Parent=p
    return p
end

function createPlrHB()
    if not C.ShowHB then return end
    if S.PlrHB and S.PlrHB.Parent then return end
    if not S.HRP then return end
    S.PlrHB=createPart(S.HRP,C.PlrHBRange,Color3.fromRGB(50,255,50))
end

local function createAttHB(u)
    if not C.ShowHB then return end
    if S.AttHB[u] and S.AttHB[u].Parent then return end
    local hrp=u:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    S.AttHB[u]=createPart(hrp,C.AttHBRange,Color3.fromRGB(255,60,60))
end

local function removeAttHB(u)
    local p=S.AttHB[u]
    if p and p.Parent then pcall(function() p:Destroy() end) end
    S.AttHB[u]=nil
end

local function removeAllHB()
    for u,p in pairs(S.AttHB) do
        if p and p.Parent then pcall(function() p:Destroy() end) end
    end
    S.AttHB={}
    if S.PlrHB and S.PlrHB.Parent then pcall(function() S.PlrHB:Destroy() end) end
    S.PlrHB=nil
end

-- NEW: facing check
local function facingCheck(attacker)
    if not S.HRP then return false end
    local attHRP=attacker:FindFirstChild("HumanoidRootPart")
    if not attHRP then return false end
    local toPlayer=S.HRP.Position-attHRP.Position
    local dist=toPlayer.Magnitude
    if dist<1 then return true end -- overlapping, always allowed
    local dot=attHRP.CFrame.LookVector:Dot(toPlayer.Unit)
    return dot>=C.FaceDot
end

-- NEW: line of sight check
local function losCheck(attacker)
    if not C.UseLOS then return true end
    if not S.HRP then return false end
    local attHRP=attacker:FindFirstChild("HumanoidRootPart")
    if not attHRP then return false end
    local dir=S.HRP.Position-attHRP.Position
    if dir.Magnitude<1 then return true end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local filter={}
    if S.Char then table.insert(filter,S.Char) end
    if attacker then table.insert(filter,attacker) end
    params.FilterDescendantsInstances=filter
    local ray=W:Raycast(attHRP.Position,dir*1.05,params)
    return ray==nil
end

-- NEW: watch for attack parts spawned (diagnostic)
local function startPartWatch(attacker,duration)
    if not C.WatchParts then return end
    if S.PartWatcher then
        pcall(function() S.PartWatcher:Disconnect() end)
        S.PartWatcher=nil
    end
    local startT=tick()
    S.PartWatcher=W.DescendantAdded:Connect(function(inst)
        if tick()-startT>duration then
            pcall(function() S.PartWatcher:Disconnect() end)
            S.PartWatcher=nil
            return
        end
        if not inst:IsA("BasePart") then return end
        local attHRP=attacker:FindFirstChild("HumanoidRootPart")
        local dAtt=attHRP and(inst.Position-attHRP.Position).Magnitude or 999
        local dPlr=S.HRP and(inst.Position-S.HRP.Position).Magnitude or 999
        if dAtt<40 or dPlr<40 then
            if C.Dbg then
                warn(string.format("[Sakura] PART %s size=%.1f dAtt=%.1f dPlr=%.1f",
                    inst.Name,inst.Size.Magnitude,dAtt,dPlr))
            end
        end
    end)
    task.delay(duration+0.1,function()
        if S.PartWatcher then
            pcall(function() S.PartWatcher:Disconnect() end)
            S.PartWatcher=nil
        end
    end)
end

local function fireParryNow()
    local t=tick()
    if t-S.LP<C.ParryCD then return false end
    S.LP=t
    if C.AutoFeint and LP.Character then
        local sw=LP.Character:GetAttribute("SwingCommitted")==true
        local pw=LP.Character:GetAttribute("ParryWindow")==true
        if sw and not pw and (t-S.LF)>=C.FeintCD then
            S.LF=t
            S.FeintCount=S.FeintCount+1
            fireMouse(C.FB,0.03)
            if C.Dbg then warn("[Sakura] FEINT->PARRY") end
            task.delay(0.08,function()
                local ok=fireVIM(C.PK,C.TapMs/1000)
                if ok then S.FireOK=S.FireOK+1 end
            end)
            return true
        end
    end
    local ok=fireVIM(C.PK,C.TapMs/1000)
    if ok then
        S.FireOK=S.FireOK+1
        if C.Dbg then warn("[Sakura] PARRY via VIM") end
        return true
    end
    if C.UseRemoteFallback then
        if fireBlockRem() then
            S.FireOK=S.FireOK+1
            if C.Dbg then warn("[Sakura] PARRY via REMOTE") end
            return true
        end
    end
    S.FireFail=S.FireFail+1
    if C.Dbg then warn("[Sakura] PARRY FAIL vim="..tostring(S.LastVimErr).." rem="..tostring(S.LastRemErr)) end
    return false
end

local function fireDodgeNow()
    local t=tick()
    if t-S.LD<C.DCD then return false end
    S.LD=t
    fireVIM(C.DK,0.04)
    if C.DCancelOn then
        task.delay(C.DCancelMs/1000,function() fireMouse(C.DCBtn,0.02) end)
    end
    if C.Dbg then warn("[Sakura] DODGE") end
    return true
end

local function isOverlap(u)
    if not S.HRP then return false end
    local attHRP=u:FindFirstChild("HumanoidRootPart")
    if not attHRP then return false end
    local d=(attHRP.Position-S.HRP.Position).Magnitude
    return d<=(C.AttHBRange+C.PlrHBRange)
end

local function handleAttack(inst, source, len)
    local now=tick()
    if S.LastAtt[inst] and (now-S.LastAtt[inst])<0.15 then return end
    S.LastAtt[inst]=now
    local hum=inst:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health<=0 then return end
    S.Atk=S.Atk+1
    local isP=P:GetPlayerFromCharacter(inst)~=nil
    if C.ShowHB then
        createAttHB(inst)
        task.delay(0.5,function() removeAttHB(inst) end)
    end
    if C.WatchParts then
        startPartWatch(inst,0.4)
    end
    if not C.POn then return end
    local allow=(isP and C.PPly)or(not isP and C.PMob)
    if not allow then return end
    -- Facing check (behind filter)
    if not facingCheck(inst) then
        S.FaceSkip=S.FaceSkip+1
        if C.Dbg then
            local attHRP=inst:FindFirstChild("HumanoidRootPart")
            local dot=attHRP and attHRP.CFrame.LookVector:Dot((S.HRP.Position-attHRP.Position).Unit) or -1
            warn(string.format("[Sakura] %s ATK %s SKIP - attacker not facing (dot=%.2f < %.2f)",
                source,inst.Name,dot,C.FaceDot))
        end
        return
    end
    -- LOS check
    if not losCheck(inst) then
        S.LOSSkip=S.LOSSkip+1
        if C.Dbg then warn(string.format("[Sakura] %s ATK %s SKIP - LOS blocked",source,inst.Name)) end
        return
    end
    -- Overlap check
    if not isOverlap(inst) then
        S.OverlapMiss=S.OverlapMiss+1
        if C.Dbg then
            local hrp=inst:FindFirstChild("HumanoidRootPart")
            local d=hrp and S.HRP and(hrp.Position-S.HRP.Position).Magnitude or -1
            warn(string.format("[Sakura] %s ATK %s SKIP - out of range (%.1f > %.1f)",
                source,inst.Name,d,C.AttHBRange+C.PlrHBRange))
        end
        return
    end
    -- Auto-feint check
    if C.AutoFeint and LP.Character then
        local userSw=LP.Character:GetAttribute("SwingCommitted")==true
        local userPW=LP.Character:GetAttribute("ParryWindow")==true
        if userSw and not userPW and (now-S.LF)>=C.FeintCD then
            S.LF=now
            S.FeintCount=S.FeintCount+1
            fireMouse(C.FB,0.03)
            if C.Dbg then warn(string.format("[Sakura] FEINT (%s attack, user mid-swing)",inst.Name)) end
        end
    end
    local ping=(C.PingComp and getPing())or 0
    local delay
    if source=="AnimFallback" and len>0 then
        local hitEst=len*0.7*1000
        local fireAt=hitEst-130-ping/2
        delay=math.max(0.05,fireAt/1000)
    else
        delay=math.max(0.05,(C.BaseDelayMs-ping/2)/1000)
    end
    table.insert(S.PendP,{unit=inst,hitAt=now+delay,tickAt=now,source=source,recheck=C.RecheckAtFire})
    if C.Dbg then
        warn(string.format("[Sakura] %s ATK %s (%s) → parry +%.0fms",
            source,inst.Name,isP and "ply" or "mob",delay*1000))
    end
end

local function onSwing(inst)
    if inst:GetAttribute("SwingCommitted")~=true then return end
    if isLoc(inst) then return end
    task.delay(0.06,function()
        if not inst.Parent then return end
        if inst:GetAttribute("SwingCommitted")~=true then return end
        handleAttack(inst,"Attr",0.45)
    end)
end

local function isAtkAnim(n)
    if not n then return false end
    if n:match("^Swing%d+$") then return true end
    if n=="Critical" or n=="Crit" then return true end
    return false
end

local function findAttacker(args)
    for _,a in ipairs(args)do
        if typeof(a)=="Instance" then
            if a:IsA("Player") then
                if a~=LP and a.Character then return a.Character end
            elseif a:IsA("Model") and not isLoc(a) then
                if a:FindFirstChildOfClass("Humanoid") then return a end
            elseif a:IsA("Humanoid") then
                if a.Parent and not isLoc(a.Parent) then return a.Parent end
            end
        end
    end
    return nil
end

local function hookAttackAnim()
    if not C.AttackAnimHook then return end
    local base=RS:FindFirstChild("Remotes")
    local glb=base and base:FindFirstChild("Global")
    local cmb=glb and glb:FindFirstChild("Combat")
    if not cmb then return end
    -- AttackAnim
    local rem=cmb:FindFirstChild("AttackAnim")
    if rem and rem:IsA("RemoteEvent") then
        S.AttackAnimHooked=true
        if C.Dbg then warn("[Sakura] AttackAnim hooked") end
        table.insert(S.Conns,rem.OnClientEvent:Connect(function(...)
            local args={...}
            if C.Dbg and S.Atk<3 then
                local parts={}
                for i=1,select("#",...)do
                    local v=select(i,...)
                    if typeof(v)=="Instance" then parts[i]=v.ClassName..":"..v:GetFullName()
                    elseif typeof(v)=="table" then
                        local tk={} local c=0
                        for k,vv in pairs(v)do c=c+1 if c>5 then break end
                            if typeof(vv)=="Instance" then tk[#tk+1]=tostring(k).."="..vv:GetFullName()
                            else tk[#tk+1]=tostring(k).."="..tostring(vv) end end
                        parts[i]="{"..table.concat(tk,",").."}"
                    else parts[i]=typeof(v)..":"..tostring(v) end
                end
                warn("[Sakura] AttackAnim args: "..table.concat(parts," | "))
            end
            local att=findAttacker(args)
            if att then handleAttack(att,"Remote",0.45) end
        end))
    end
    -- VFX (also fires on attack)
    local vfx=cmb:FindFirstChild("VFX")
    if vfx and vfx:IsA("RemoteEvent") then
        S.VfxHooked=true
        if C.Dbg then warn("[Sakura] VFX hooked") end
        table.insert(S.Conns,vfx.OnClientEvent:Connect(function(...)
            local args={...}
            if C.Dbg and S.Atk<3 then
                local info={}
                for i=1,math.min(select("#",...),3)do
                    local v=select(i,...)
                    if typeof(v)=="Instance" then info[i]=v.ClassName..":"..v:GetFullName()
                    else info[i]=tostring(v) end
                end
                warn("[Sakura] VFX args: "..table.concat(info," | "))
            end
        end))
    end
    -- AfterImage
    local ai=cmb:FindFirstChild("AfterImage")
    if ai and ai:IsA("RemoteEvent") then
        S.AfterImgHooked=true
    end
end

local function observe(m,h)
    if isLoc(m) or S.Obs[m] then return end
    S.Obs[m]=m.AttributeChanged:Connect(function(a)
        if a=="SwingCommitted" then onSwing(m) end
    end)
    local an=h:FindFirstChildOfClass("Animator") or h:FindFirstChildWhichIsA("Animator")
    if an then
        S.AnimObs[m]=an.AnimationPlayed:Connect(function(tr)
            if isLoc(m) then return end
            local isP=P:GetPlayerFromCharacter(m)~=nil
            if isP then
                if not C.PlayerAnimDetect then return end
                if tr.Looped then return end
                local pv=0
                pcall(function() pv=tr.Priority.Value end)
                if pv<Enum.AnimationPriority.Action.Value then return end
                local len=tr.Length or 0
                if len<0.15 or len>3.0 then return end
                handleAttack(m,"AnimFallback",len)
            else
                local a=tr.Animation
                local n=(a and a.Name)or""
                if not isAtkAnim(n) then return end
                local len=tr.Length or 0.4
                handleAttack(m,"NPC",len)
            end
        end)
    end
end

local function scanRec(ct,out,depth)
    if depth>6 then return end
    for _,ch in ipairs(ct:GetChildren())do
        if isLoc(ch) then continue end
        if ch:IsA("Model") then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then out[ch]=h else scanRec(ch,out,depth+1) end
        elseif ch:IsA("Folder") then scanRec(ch,out,depth+1) end
    end
end

local function refreshU()
    local f={}
    for _,p in ipairs(P:GetPlayers())do
        local ch=p.Character
        if ch and not isLoc(ch) then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then f[ch]=h end
        end
    end
    scanRec(W,f,0)
    for m,h in pairs(f)do
        if isLoc(m) or not h.Parent or h.Health<=0 then f[m]=nil
        else observe(m,h) end
    end
    for m,conn in pairs(S.Obs)do
        if not f[m] then
            pcall(function() conn:Disconnect() end)
            S.Obs[m]=nil
            removeAttHB(m)
        end
    end
    for m,conn in pairs(S.AnimObs)do
        if not f[m] then pcall(function() conn:Disconnect() end); S.AnimObs[m]=nil end
    end
    S.Units.list=f S.Units.ls=tick()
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
        if h then observe(ch,h) end
    end)
end
for _,p in ipairs(P:GetPlayers())do attachP(p) end
P.PlayerAdded:Connect(attachP)

local function watchStats()
    local sp=LP:GetAttribute("Stat_Parries")or 0
    local spp=LP:GetAttribute("Stat_PerfectParries")or 0
    local sd=LP:GetAttribute("Stat_Dodges")or 0
    if sp~=S.Stats.parries then
        if C.Dbg then warn(string.format("[Sakura] ✅ PARRY CONFIRMED (%d→%d)",S.Stats.parries,sp)) end
        S.Stats.parries=sp
    end
    if spp~=S.Stats.perfect then
        if C.Dbg then warn(string.format("[Sakura] ⭐ PERFECT (%d→%d)",S.Stats.perfect,spp)) end
        S.Stats.perfect=spp
    end
    if sd~=S.Stats.dodges then
        if C.Dbg then warn(string.format("[Sakura] DODGE (%d→%d)",S.Stats.dodges,sd)) end
        S.Stats.dodges=sd
    end
end

table.insert(S.Conns,R.Heartbeat:Connect(function(dt)
    if not S.Run then return end
    if dt and dt>0 then S.FPS=S.FPS*0.9+(1/dt)*0.1 end
    local t=tick()
    if t-S.Units.ls>=0.4 then refreshU() end
    for i=#S.PendP,1,-1 do
        local p=S.PendP[i]
        if not p.unit or not p.unit.Parent or t-p.tickAt>3 then
            table.remove(S.PendP,i)
        elseif t>=p.hitAt then
            -- Recheck at fire time
            if p.recheck and p.unit.Parent then
                if not facingCheck(p.unit) then
                    S.RecheckSkip=S.RecheckSkip+1
                    if C.Dbg then warn(string.format("[Sakura] SKIP parry at fire: %s turned away",p.unit.Name)) end
                    table.remove(S.PendP,i)
                    goto continue
                end
            end
            fireParryNow()
            table.remove(S.PendP,i)
        end
        ::continue::
    end
    for i=#S.PendD,1,-1 do
        local p=S.PendD[i]
        if not p.unit or not p.unit.Parent or t-p.tickAt>3 then
            table.remove(S.PendD,i)
        elseif t>=p.hitAt then
            fireDodgeNow()
            table.remove(S.PendD,i)
        end
    end
    watchStats()
end))

local function hpCol(p) return Color3.fromHSV(math.clamp(p,0,1)*0.33,1,1) end
local function mkESP(u)
    local h=u:FindFirstChildOfClass("Humanoid")
    local hd=u:FindFirstChild("Head")or u:FindFirstChild("HumanoidRootPart")
    if not h or not hd then return end
    local bb=Instance.new("BillboardGui")
    bb.Size=UDim2.new(0,150,0,68)
    bb.StudsOffset=Vector3.new(0,3.2,0)
    bb.AlwaysOnTop=true bb.Adornee=hd bb.Parent=hd
    local bg=Instance.new("Frame",bb)
    bg.Size=UDim2.new(0,7,0,46) bg.Position=UDim2.new(0,2,0.5,-23)
    bg.BackgroundColor3=Color3.fromRGB(24,22,30) bg.BackgroundTransparency=0.2 bg.BorderSizePixel=0
    Instance.new("UICorner",bg).CornerRadius=UDim.new(0,2)
    local st=Instance.new("UIStroke",bg)
    st.Color=Color3.new(1,1,1) st.Transparency=0.55
    local fl=Instance.new("Frame",bg)
    fl.AnchorPoint=Vector2.new(0,1) fl.Position=UDim2.new(0,0,1,0)
    fl.Size=UDim2.new(1,0,1,0) fl.BackgroundColor3=Color3.fromRGB(0,255,0) fl.BorderSizePixel=0
    Instance.new("UICorner",fl).CornerRadius=UDim.new(0,2)
    local info=Instance.new("Frame",bb)
    info.Size=UDim2.new(1,-20,1,-8) info.Position=UDim2.new(0,14,0,4) info.BackgroundTransparency=1
    local function lbl(y,hh,f)
        local l=Instance.new("TextLabel",info)
        l.Size=UDim2.new(1,0,0,hh) l.Position=UDim2.new(0,0,0,y)
        l.BackgroundTransparency=1 l.TextStrokeTransparency=0.55 l.TextScaled=true l.Font=f
        l.TextColor3=Color3.new(1,1,1) return l
    end
    local nL=lbl(0,18,Enum.Font.GothamBold)
    local lL=lbl(18,16,Enum.Font.GothamMedium) lL.TextColor3=Color3.fromRGB(255,220,230)
    local hL=lbl(34,18,Enum.Font.GothamMedium)
    return{bb=bb,fl=fl,nL=nL,lL=lL,hL=hL,u=u}
end

local function updESP(e)
    local u=e.u if not u or not u.Parent or isLoc(u) then return end
    local h=u:FindFirstChildOfClass("Humanoid") if not h then return end
    local pct=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
    e.fl.Size=UDim2.new(1,0,pct,0) e.fl.BackgroundColor3=hpCol(pct)
    local p=P:GetPlayerFromCharacter(u)
    local nm=u:GetAttribute("CharacterName")or u.Name
    if p and p.DisplayName and p.DisplayName~="" then nm=p.DisplayName end
    e.nL.Text=C.EN and nm or"" e.nL.Visible=C.EN
    e.lL.Text=C.EL and("Lv. "..tostring(u:GetAttribute("Level")or"?"))or"" e.lL.Visible=C.EL
    if C.EH then
        e.hL.Text=string.format("%d / %d",math.ceil(h.Health),math.ceil(h.MaxHealth))
        e.hL.TextColor3=hpCol(pct)
    else e.hL.Text="" end
    e.hL.Visible=C.EH
end

local function rmESP(u)
    local e=S.ESP[u] if not e then return end
    if e.bb then e.bb:Destroy() end
    S.ESP[u]=nil
end

local function refESP()
    if not C.EOn then
        for u in pairs(S.ESP)do rmESP(u) end
        return
    end
    for u in pairs(S.ESP)do
        if not u.Parent or isLoc(u) then rmESP(u) end
    end
    if not S.HRP then return end
    for u in pairs(S.Units.list)do
        if u.Parent and not isLoc(u) then
            local isP=P:GetPlayerFromCharacter(u)~=nil
            if isP or C.EMobs then
                local h=u:FindFirstChildOfClass("Humanoid")
                if h and h.Health>0 then
                    local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
                    if r and(r.Position-S.HRP.Position).Magnitude<=C.EMD then
                        if not S.ESP[u] then S.ESP[u]=mkESP(u) else updESP(S.ESP[u]) end
                    elseif S.ESP[u] then rmESP(u) end
                elseif S.ESP[u] then rmESP(u) end
            end
        end
    end
end

local function notify(txt,dur)
    local ng=PG:FindFirstChild("SakuraToast") or Instance.new("ScreenGui")
    if not ng.Parent then ng.Name="SakuraToast" ng.ResetOnSpawn=false ng.Parent=PG end
    local t=Instance.new("Frame",ng)
    t.Size=UDim2.new(0,300,0,42) t.Position=UDim2.new(1,-320,0,20+#ng:GetChildren()*48)
    t.BackgroundColor3=Color3.fromRGB(22,16,28) t.BackgroundTransparency=0.08
    Instance.new("UICorner",t).CornerRadius=UDim.new(0,10)
    local s=Instance.new("UIStroke",t) s.Color=C.Acc s.Transparency=0.55
    local l=Instance.new("TextLabel",t) l.Size=UDim2.new(1,-20,1,0) l.Position=UDim2.new(0,14,0,0)
    l.BackgroundTransparency=1 l.Text=txt l.TextColor3=Color3.fromRGB(235,230,240)
    l.Font=Enum.Font.Gotham l.TextSize=13 l.TextXAlignment=Enum.TextXAlignment.Left
    task.delay(dur or 2.5,function()
        local tw=T:Create(t,TweenInfo.new(0.25),{BackgroundTransparency=1}) tw:Play()
        tw.Completed:Connect(function() t:Destroy() end)
    end)
end

local function katanaIntro(sg,main)
    if not C.IntroOn then return end
    local scale=Instance.new("UIScale",main)
    scale.Scale=0
    local blade=Instance.new("Frame",sg)
    blade.Size=UDim2.new(0,0,0,6)
    blade.Position=UDim2.new(-0.5,0,0.5,0)
    blade.AnchorPoint=Vector2.new(0,0.5)
    blade.Rotation=25
    blade.BackgroundColor3=Color3.fromRGB(255,240,250)
    blade.BorderSizePixel=0
    blade.ZIndex=1000
    local glow=Instance.new("Frame",blade)
    glow.Size=UDim2.new(1,0,3,0) glow.Position=UDim2.new(0,0,-1,0)
    glow.BackgroundColor3=C.Acc glow.BackgroundTransparency=0.35 glow.BorderSizePixel=0 glow.ZIndex=999
    local flash=Instance.new("Frame",sg)
    flash.Size=UDim2.new(1,0,1,0) flash.BackgroundColor3=Color3.fromRGB(255,230,240)
    flash.BackgroundTransparency=1 flash.BorderSizePixel=0 flash.ZIndex=998
    task.spawn(function()
        T:Create(blade,TweenInfo.new(0.28,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{
            Size=UDim2.new(2,0,0,6),
        }):Play()
        task.wait(0.22)
        flash.BackgroundTransparency=0.1
        T:Create(flash,TweenInfo.new(0.2),{BackgroundTransparency=1}):Play()
        T:Create(scale,TweenInfo.new(0.45,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Scale=1}):Play()
        task.wait(0.15)
        T:Create(blade,TweenInfo.new(0.3),{BackgroundTransparency=1}):Play()
        T:Create(glow,TweenInfo.new(0.3),{BackgroundTransparency=1}):Play()
        task.wait(0.4)
        blade:Destroy() flash:Destroy()
        if scale and scale.Parent then scale.Scale=1 end
    end)
    task.delay(1.5,function() if scale and scale.Parent then scale.Scale=1 end end)
end

local function corner(p,r) local c=Instance.new("UICorner") c.CornerRadius=UDim.new(0,r) c.Parent=p return c end
local function stroke(p,col,tr,th) local s=Instance.new("UIStroke") s.Color=col s.Transparency=tr or 0 s.Thickness=th or 1 s.Parent=p return s end

local function buildGUI()
    local sg=Instance.new("ScreenGui")
    sg.Name="ProjectSakura" sg.ResetOnSpawn=false sg.Parent=PG
    S.GUI=sg
    local main=Instance.new("Frame",sg)
    main.AnchorPoint=Vector2.new(0.5,0.5)
    main.Position=UDim2.new(0.5,0,0.5,0)
    main.Size=UDim2.new(0,720,0,560)
    main.BackgroundColor3=Color3.fromRGB(15,10,20)
    main.BackgroundTransparency=0.04
    main.BorderSizePixel=0
    S.Main=main
    corner(main,16) stroke(main,Color3.fromRGB(255,120,160),0.72,1)
    local bg=Instance.new("ImageLabel",main)
    bg.Size=UDim2.new(1,0,1,0) bg.BackgroundTransparency=1 bg.Image=C.BgId
    bg.ImageTransparency=C.BgTr bg.ScaleType=Enum.ScaleType.Crop bg.ZIndex=0
    corner(bg,16)
    local ov=Instance.new("Frame",main)
    ov.Size=UDim2.new(1,0,1,0) ov.BackgroundColor3=Color3.fromRGB(10,6,16)
    ov.BackgroundTransparency=0.3 ov.BorderSizePixel=0 ov.ZIndex=1
    corner(ov,16)
    local hdr=Instance.new("Frame",main)
    hdr.Size=UDim2.new(1,0,0,60)
    hdr.BackgroundColor3=Color3.fromRGB(18,12,24) hdr.BackgroundTransparency=0.22
    hdr.BorderSizePixel=0 hdr.ZIndex=4
    local ico=Instance.new("Frame",hdr)
    ico.Size=UDim2.new(0,36,0,36) ico.Position=UDim2.new(0,16,0.5,-18)
    ico.BackgroundColor3=C.Acc ico.BorderSizePixel=0 ico.ZIndex=6
    corner(ico,10)
    local gl=Instance.new("TextLabel",ico)
    gl.Size=UDim2.new(1,0,1,0) gl.BackgroundTransparency=1 gl.Text="桜"
    gl.TextColor3=Color3.fromRGB(26,12,22) gl.Font=Enum.Font.GothamBold gl.TextSize=19 gl.ZIndex=7
    local bT=Instance.new("TextLabel",hdr)
    bT.Size=UDim2.new(0,240,0,20) bT.Position=UDim2.new(0,62,0,12)
    bT.BackgroundTransparency=1 bT.Text="PROJECT SAKURA"
    bT.TextColor3=Color3.fromRGB(255,225,235)
    bT.TextXAlignment=Enum.TextXAlignment.Left bT.Font=Enum.Font.GothamBold bT.TextSize=15 bT.ZIndex=6
    local bS=Instance.new("TextLabel",hdr)
    bS.Size=UDim2.new(0,340,0,14) bS.Position=UDim2.new(0,62,0,31)
    bS.BackgroundTransparency=1 bS.Text="v4.2  •  FACING + LOS + PLAYERS"
    bS.TextColor3=Color3.fromRGB(170,150,185)
    bS.TextXAlignment=Enum.TextXAlignment.Left bS.Font=Enum.Font.Gotham bS.TextSize=9 bS.ZIndex=6
    local statL=Instance.new("TextLabel",hdr)
    statL.Size=UDim2.new(0,220,0,30) statL.Position=UDim2.new(1,-230,0.5,-15)
    statL.BackgroundTransparency=1 statL.Text=""
    statL.TextColor3=C.Acc statL.TextXAlignment=Enum.TextXAlignment.Right
    statL.Font=Enum.Font.GothamMedium statL.TextSize=11 statL.ZIndex=6
    local function wb(txt) local b=Instance.new("TextButton",hdr)
        b.Size=UDim2.new(0,28,0,26)
        b.BackgroundColor3=Color3.fromRGB(30,20,40) b.BackgroundTransparency=0.2
        b.Text=txt b.TextColor3=Color3.fromRGB(220,200,230)
        b.Font=Enum.Font.GothamMedium b.TextSize=13 b.AutoButtonColor=false b.ZIndex=7 b.Active=true
        corner(b,7) return b end
    local closeB=wb("✕") closeB.Position=UDim2.new(1,-38,0.5,-13)
    local minB=wb("—") minB.Position=UDim2.new(1,-70,0.5,-13)
    local drag,ds,sp=false,nil,nil
    hdr.InputBegan:Connect(function(inp)
        if inp.UserInputType~=Enum.UserInputType.MouseButton1 and inp.UserInputType~=Enum.UserInputType.Touch then return end
        local t=inp.Target while t and t~=hdr do if t:IsA("GuiButton") then return end t=t.Parent end
        drag=true ds=inp.Position sp=main.Position
        inp.Changed:Connect(function() if inp.UserInputState==Enum.UserInputState.End then drag=false end end)
    end)
    U.InputChanged:Connect(function(inp)
        if drag and(inp.UserInputType==Enum.UserInputType.MouseMovement or inp.UserInputType==Enum.UserInputType.Touch) then
            local d=inp.Position-ds
            main.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
        end
    end)
    local tb=Instance.new("Frame",main)
    tb.Size=UDim2.new(1,-32,0,34) tb.Position=UDim2.new(0,16,0,66)
    tb.BackgroundColor3=Color3.fromRGB(22,15,30) tb.BackgroundTransparency=0.3 tb.BorderSizePixel=0 tb.ZIndex=4
    corner(tb,9)
    local tl=Instance.new("UIListLayout",tb)
    tl.FillDirection=Enum.FillDirection.Horizontal tl.Padding=UDim.new(0,4)
    tl.VerticalAlignment=Enum.VerticalAlignment.Center tl.HorizontalAlignment=Enum.HorizontalAlignment.Center
    local cont=Instance.new("Frame",main)
    cont.Size=UDim2.new(1,-32,1,-108) cont.Position=UDim2.new(0,16,0,104)
    cont.BackgroundTransparency=1 cont.ZIndex=4
    local pages={}
    local tabs={"Combat","Hitbox","ESP","Config"}
    for i,tn in ipairs(tabs) do
        local pg=Instance.new("ScrollingFrame",cont)
        pg.Name=tn pg.Size=UDim2.new(1,0,1,0) pg.BackgroundTransparency=1 pg.BorderSizePixel=0
        pg.ScrollBarThickness=3 pg.ScrollBarImageColor3=C.Acc
        pg.CanvasSize=UDim2.new(0,0,0,0) pg.AutomaticCanvasSize=Enum.AutomaticSize.Y
        pg.Visible=(i==1) pg.ZIndex=5 pages[tn]=pg
        local pl=Instance.new("UIListLayout",pg)
        pl.FillDirection=Enum.FillDirection.Vertical pl.Padding=UDim.new(0,8) pl.SortOrder=Enum.SortOrder.LayoutOrder
        local nb=Instance.new("TextButton",tb)
        nb.Size=UDim2.new(0,110,0,26)
        nb.BackgroundColor3=(i==1)and C.Acc or Color3.fromRGB(40,28,52)
        nb.BackgroundTransparency=(i==1)and 0.15 or 0.3
        nb.Text=tn nb.TextColor3=(i==1)and Color3.fromRGB(20,12,24)or Color3.fromRGB(220,210,230)
        nb.Font=Enum.Font.GothamMedium nb.TextSize=12 nb.AutoButtonColor=false nb.Active=true
        corner(nb,7)
        nb.MouseButton1Click:Connect(function()
            for nm,p in pairs(pages) do p.Visible=(nm==tn) end
            for _,b in ipairs(tb:GetChildren()) do
                if b:IsA("TextButton") then
                    b.BackgroundColor3=Color3.fromRGB(40,28,52) b.BackgroundTransparency=0.3
                    b.TextColor3=Color3.fromRGB(220,210,230)
                end
            end
            nb.BackgroundColor3=C.Acc nb.BackgroundTransparency=0.15
            nb.TextColor3=Color3.fromRGB(20,12,24)
        end)
    end
    local function card(pg,title)
        local f=Instance.new("Frame",pg)
        f.Size=UDim2.new(1,-10,0,0) f.AutomaticSize=Enum.AutomaticSize.Y
        f.BackgroundColor3=Color3.fromRGB(22,15,30) f.BackgroundTransparency=0.18
        f.BorderSizePixel=0
        corner(f,12) stroke(f,C.Acc,0.86,1)
        local p=Instance.new("UIPadding",f)
        p.PaddingTop=UDim.new(0,10) p.PaddingBottom=UDim.new(0,12)
        p.PaddingLeft=UDim.new(0,14) p.PaddingRight=UDim.new(0,14)
        local l=Instance.new("UIListLayout",f)
        l.FillDirection=Enum.FillDirection.Vertical l.Padding=UDim.new(0,7) l.SortOrder=Enum.SortOrder.LayoutOrder
        if title then
            local tt=Instance.new("TextLabel",f)
            tt.Size=UDim2.new(1,0,0,16) tt.BackgroundTransparency=1
            tt.Text=string.upper(title) tt.TextColor3=C.Acc
            tt.Font=Enum.Font.GothamBold tt.TextSize=10
            tt.TextXAlignment=Enum.TextXAlignment.Left tt.LayoutOrder=1
            f:SetAttribute("RO",1)
        end
        return f
    end
    local function addR(f,r)
        local o=(f:GetAttribute("RO")or 0)+1
        f:SetAttribute("RO",o) r.LayoutOrder=o r.Parent=f
    end
    local function addT(f,lb,k)
        local r=Instance.new("Frame") r.Size=UDim2.new(1,0,0,30) r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)
        l.Size=UDim2.new(1,-60,1,0) l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)
        l.TextXAlignment=Enum.TextXAlignment.Left l.Font=Enum.Font.Gotham l.TextSize=13
        local b=Instance.new("TextButton",r)
        b.Size=UDim2.new(0,42,0,20) b.Position=UDim2.new(1,-42,0.5,-10)
        b.BackgroundColor3=C[k]and C.Acc or Color3.fromRGB(52,42,68)
        b.Text="" b.AutoButtonColor=false b.Active=true
        corner(b,99)
        local kn=Instance.new("Frame",b)
        kn.Size=UDim2.new(0,15,0,15)
        kn.Position=C[k]and UDim2.new(1,-18,0.5,-7.5)or UDim2.new(0,3,0.5,-7.5)
        kn.BackgroundColor3=Color3.new(1,1,1) kn.BorderSizePixel=0 corner(kn,99)
        b.MouseButton1Click:Connect(function()
            C[k]=not C[k]
            b.BackgroundColor3=C[k]and C.Acc or Color3.fromRGB(52,42,68)
            kn.Position=C[k]and UDim2.new(1,-18,0.5,-7.5)or UDim2.new(0,3,0.5,-7.5)
        end)
    end
    local function addS(f,lb,k,mn,mx,st,fmt)
        local r=Instance.new("Frame") r.Size=UDim2.new(1,0,0,44) r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)
        l.Size=UDim2.new(0.6,0,0,16) l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)
        l.TextXAlignment=Enum.TextXAlignment.Left l.Font=Enum.Font.Gotham l.TextSize=12
        local v=Instance.new("TextLabel",r)
        v.Size=UDim2.new(0,64,0,18) v.Position=UDim2.new(1,-64,0,-1)
        v.BackgroundColor3=Color3.fromRGB(36,24,48)
        v.Text=(fmt or tostring)(C[k]) v.TextColor3=C.Acc
        v.Font=Enum.Font.GothamMedium v.TextSize=11 corner(v,6)
        local tr=Instance.new("Frame",r)
        tr.Size=UDim2.new(1,0,0,5) tr.Position=UDim2.new(0,0,0,28)
        tr.BackgroundColor3=Color3.fromRGB(52,42,68) tr.BorderSizePixel=0 corner(tr,99)
        local fl=Instance.new("Frame",tr)
        local pct=(C[k]-mn)/(mx-mn)
        fl.Size=UDim2.new(math.clamp(pct,0,1),0,1,0)
        fl.BackgroundColor3=C.Acc fl.BorderSizePixel=0 corner(fl,99)
        local b=Instance.new("TextButton",r)
        b.Size=UDim2.new(1,0,0,32) b.Position=UDim2.new(0,0,0,12)
        b.BackgroundTransparency=1 b.Text="" b.Active=true
        local dr=false
        local function upd(x)
            local rel=math.clamp((x-tr.AbsolutePosition.X)/tr.AbsoluteSize.X,0,1)
            local val=mn+(mx-mn)*rel
            if st then val=math.floor(val/st+0.5)*st end
            C[k]=val fl.Size=UDim2.new(rel,0,1,0) v.Text=(fmt or tostring)(val)
        end
        b.InputBegan:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
                dr=true upd(inp.Position.X)
            end
        end)
        U.InputChanged:Connect(function(inp)
            if dr and(inp.UserInputType==Enum.UserInputType.MouseMovement or inp.UserInputType==Enum.UserInputType.Touch) then
                upd(inp.Position.X)
            end
        end)
        U.InputEnded:Connect(function(inp)
            if dr and(inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch) then dr=false end
        end)
    end
    local pc=card(pages["Combat"],"Auto Parry")
    addT(pc,"Auto Parry (F, fully auto)","POn")
    addT(pc,"Parry Players","PPly")
    addT(pc,"Parry Mobs","PMob")
    addT(pc,"Ping Compensation","PingComp")
    addT(pc,"Use Remote Fallback","UseRemoteFallback")
    addT(pc,"Auto Feint on M1","AutoFeint")
    addT(pc,"Player Anim Detection","PlayerAnimDetect")
    addT(pc,"Hook AttackAnim Remote","AttackAnimHook")
    addS(pc,"Parry CD (s)","ParryCD",0.5,2,0.05,function(v) return string.format("%.2f",v) end)
    addS(pc,"Base Delay (ms)","BaseDelayMs",100,400,10,function(v) return string.format("%.0f",v) end)
    addS(pc,"Key Tap (ms)","TapMs",20,100,5,function(v) return string.format("%.0f",v) end)
    addS(pc,"Feint CD (s)","FeintCD",0.05,0.5,0.05,function(v) return string.format("%.2f",v) end)
    local dc=card(pages["Combat"],"Auto Dodge (separate)")
    addT(dc,"Auto Dodge (Q)","DOn")
    addT(dc,"Dash Cancel via M2","DCancelOn")
    addS(dc,"Dodge CD (s)","DCD",0.5,3,0.05,function(v) return string.format("%.2f",v) end)
    addS(dc,"Dodge Delay (ms)","DDelayMs",100,400,10,function(v) return string.format("%.0f",v) end)
    local hb=card(pages["Hitbox"],"Hitbox Detection")
    addT(hb,"Show Hitboxes","ShowHB")
    addT(hb,"Require Attacker Facing","UseFacingCheck")-- will be mapped below
    addT(hb,"Line of Sight Check","UseLOS")
    addT(hb,"Recheck at Fire Time","RecheckAtFire")
    addT(hb,"Watch Attack Parts (diag)","WatchParts")
    addS(hb,"Attack HB Radius","AttHBRange",3,40,1,function(v) return string.format("%.0f",v) end)
    addS(hb,"Your HB Radius","PlrHBRange",1,15,0.5,function(v) return string.format("%.1f",v) end)
    addS(hb,"Facing Dot Threshold","FaceDot",-0.5,0.8,0.05,function(v) return string.format("%.2f",v) end)
    local info=Instance.new("TextLabel",hb)
    info.Size=UDim2.new(1,0,0,80) info.BackgroundTransparency=1
    info.Text="Green sphere = your hitbox\nRed sphere = attacker hitbox\n\nFacing dot: 0.0 = attacker must face you (front half)\nHigher = stricter cone (0.5 = narrow)\nLower = looser (negative = allow behind)"
    info.TextColor3=Color3.fromRGB(200,190,210) info.Font=Enum.Font.Gotham info.TextSize=11
    info.TextWrapped=true info.TextXAlignment=Enum.TextXAlignment.Left addR(hb,info)
    local ep=card(pages["ESP"],"ESP")
    addT(ep,"ESP Enabled","EOn")
    addT(ep,"Show Name","EN")
    addT(ep,"Show Level","EL")
    addT(ep,"Show HP Numbers","EH")
    addT(ep,"Show for Mobs","EMobs")
    addS(ep,"ESP Max Distance","EMD",50,1000,10,function(v) return string.format("%.0fm",v) end)
    local cp=card(pages["Config"],"System")
    addT(cp,"Debug Logging","Dbg")
    addT(cp,"Katana Intro","IntroOn")
    local info2=Instance.new("TextLabel",cont)
    info2.Size=UDim2.new(1,-260,0,20) info2.Position=UDim2.new(0,0,1,-26)
    info2.BackgroundTransparency=1 info2.Text="RightShift hide | K status"
    info2.TextColor3=Color3.fromRGB(150,140,170) info2.Font=Enum.Font.Gotham info2.TextSize=10
    info2.TextXAlignment=Enum.TextXAlignment.Left info2.ZIndex=5
    local min=false
    closeB.MouseButton1Click:Connect(function() main.Visible=false end)
    minB.MouseButton1Click:Connect(function()
        min=not min
        main.Size=min and UDim2.new(0,720,0,60)or UDim2.new(0,720,0,560)
        cont.Visible=not min tb.Visible=not min
    end)
    task.spawn(function()
        while S.Run do
            task.wait(0.4)
            if not S.Run then break end
            statL.Text=string.format("Parry:%d Perf:%d Atk:%d F:%d L:%d",
                S.Stats.parries,S.Stats.perfect,S.Atk,S.FaceSkip,S.LOSSkip)
        end
    end)
    katanaIntro(sg,main)
    return sg
end

local gui=buildGUI()
task.delay(1,function() if C.ShowHB then createPlrHB() end end)

table.insert(S.Conns,U.InputBegan:Connect(function(inp,gp)
    if gp then return end
    if inp.KeyCode==Enum.KeyCode.F then
        S.LP=tick()
    elseif inp.KeyCode==Enum.KeyCode.Q then
        S.LD=tick()
    elseif inp.KeyCode==Enum.KeyCode.RightShift then
        if S.Main then S.Main.Visible=not S.Main.Visible end
    elseif inp.KeyCode==Enum.KeyCode.K then
        print(string.format("[Sakura v4.2] Ping=%.0f Parries=%d Perfect=%d Feints=%d",
            getPing(),S.Stats.parries,S.Stats.perfect,S.FeintCount))
        print(string.format("[Sakura] Atk=%d FireOK=%d FireFail=%d OverlapMiss=%d",
            S.Atk,S.FireOK,S.FireFail,S.OverlapMiss))
        print(string.format("[Sakura] SKIPs: Face=%d LOS=%d Recheck=%d",
            S.FaceSkip,S.LOSSkip,S.RecheckSkip))
        print(string.format("[Sakura] Hooks: AttackAnim=%s VFX=%s AfterImage=%s",
            tostring(S.AttackAnimHooked),tostring(S.VfxHooked),tostring(S.AfterImgHooked)))
        print(string.format("[Sakura] HB: attack=%d player=%d total=%.1f faceDot=%.2f LOS=%s",
            C.AttHBRange,C.PlrHBRange,C.AttHBRange+C.PlrHBRange,C.FaceDot,tostring(C.UseLOS)))
    end
end))

local function cleanup()
    S.Run=false
    for _,c in ipairs(S.Conns) do pcall(function() c:Disconnect() end) end
    S.Conns={}
    for _,c in pairs(S.Obs) do pcall(function() c:Disconnect() end) end
    S.Obs={}
    for _,c in pairs(S.AnimObs) do pcall(function() c:Disconnect() end) end
    S.AnimObs={}
    for u in pairs(S.ESP) do rmESP(u) end
    removeAllHB()
    if S.PartWatcher then pcall(function() S.PartWatcher:Disconnect() end) S.PartWatcher=nil end
    if gui then gui:Destroy() end
end

hookAttackAnim()

_G.ProjectSakura={
    Config=C, State=S, Cleanup=cleanup,
    RefreshUnits=refreshU, Notify=notify,
    TestVIM=function()
        local b=LP:GetAttribute("Stat_Parries") or 0
        local ok,err=pcall(function() VI:SendKeyEvent(true,Enum.KeyCode.F,false,game) end)
        print("[TestVIM]",ok,err or"")
        task.delay(0.04,function() pcall(function() VI:SendKeyEvent(false,Enum.KeyCode.F,false,game) end) end)
        task.delay(0.4,function()
            local a=LP:GetAttribute("Stat_Parries") or 0
            print(string.format("[TestVIM] %d → %d %s",b,a,a>b and"✅"or"❌"))
        end)
    end,
    TestRemote=function()
        local b=LP:GetAttribute("Stat_Parries") or 0
        local ok=fireBlockRem()
        print("[TestRemote]",ok,S.LastRemErr or"")
        task.delay(0.4,function()
            local a=LP:GetAttribute("Stat_Parries") or 0
            print(string.format("[TestRemote] %d → %d %s",b,a,a>b and"✅"or"❌"))
        end)
    end,
    TestPlayerDetect=function()
        local found=0
        for p,ch in pairs(S.Units.list) do
            if P:GetPlayerFromCharacter(p) then
                found=found+1
                local hrp=p:FindFirstChild("HumanoidRootPart")
                local d=hrp and (hrp.Position-S.HRP.Position).Magnitude or -1
                local dot=hrp and hrp.CFrame.LookVector:Dot((S.HRP.Position-hrp.Position).Unit) or -1
                print(string.format("  Player: %s dist=%.1f facingDot=%.2f",
                    p.Name,d,dot))
                handleAttack(p,"Test",0.45)
            end
        end
        print("[TestPlayerDetect] Triggered on",found,"players")
    end,
    DumpPlayerAnims=function()
        for p,ch in pairs(S.Units.list) do
            if P:GetPlayerFromCharacter(p) then
                local an=ch:FindFirstChildOfClass("Animator") or ch:FindFirstChildWhichIsA("Animator")
                if an then
                    print("[Anims]",p.Name)
                    for _,tr in ipairs(an:GetPlayingAnimationTracks()) do
                        local a=tr.Animation
                        print(string.format("  name=%s prio=%s len=%.2f loop=%s",
                            a and a.Name or"?", tostring(tr.Priority and tr.Priority.Name or"?"),
                            tr.Length or 0, tostring(tr.Looped)))
                    end
                end
            end
        end
    end,
    -- Diagnostic: what's the current facing / LOS state to nearby attackers?
    DumpFacing=function()
        print("[DumpFacing]")
        for u,h in pairs(S.Units.list) do
            local hrp=u:FindFirstChild("HumanoidRootPart")
            if hrp then
                local toPlayer=S.HRP.Position-hrp.Position
                local d=toPlayer.Magnitude
                local dot=hrp.CFrame.LookVector:Dot(toPlayer.Unit)
                local isP=P:GetPlayerFromCharacter(u)~=nil
                print(string.format("  %s (%s) dist=%.1f dot=%.2f facing=%s LOS=%s inRange=%s",
                    u.Name,isP and"ply"or"mob",d,dot,
                    facingCheck(u) and"✅"or"❌",
                    losCheck(u) and"✅"or"❌",
                    isOverlap(u) and"✅"or"❌"))
            end
        end
    end,
}

print("[Project Sakura] v4.2 loaded")
print(string.format("[Project Sakura] AttackAnim=%s VFX=%s AfterImage=%s",
    tostring(S.AttackAnimHooked),tostring(S.VfxHooked),tostring(S.AfterImgHooked)))
print("[Project Sakura] Facing=%.2f LOS=%s AttHB=%d PlrHB=%d",
    C.FaceDot,tostring(C.UseLOS),C.AttHBRange,C.PlrHBRange)
print("[Project Sakura] Tests: TestVIM / TestRemote / TestPlayerDetect / DumpFacing / DumpPlayerAnims")
notify("Sakura v4.2 — facing + LOS + player detection")
