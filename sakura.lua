-- Project Sakura v2.3 — movement filter, CD→dodge fallback, dodge cancel (M2)
local P=game:GetService("Players")local R=game:GetService("RunService")local VI=game:GetService("VirtualInputManager")
local W=game:GetService("Workspace")local U=game:GetService("UserInputService")local T=game:GetService("TweenService")
local RS=game:GetService("ReplicatedStorage")local ST=game:GetService("Stats")
local LP=P.LocalPlayer local PG=LP:WaitForChild("PlayerGui")

local GID,GN,GC="gen","Generic",0
local nm=game.Name:lower()
if nm:find("pixel")and nm:find("ground")then GID,GN,GC="pg","Pixel Grounds",1.1
elseif nm:find("link")and nm:find("start")then GID,GN,GC="ls","Link Start",0
elseif nm:find("deepwoken")then GID,GN,GC="dw","Deepwoken",0 end

local C={BGI="rbxassetid://121138830524518",BGT=0.3,AC=Color3.fromRGB(255,132,168),AC2=Color3.fromRGB(190,120,255),
    POn=false,PK=Enum.KeyCode.F,PD=30,HR=0.65,Ld=0.08,Tp=0.035,Fb=0.34,Db=0.035,Ag=false,PC=true,CE=true,TH=true,
    FOn=false,FB=Enum.UserInputType.MouseButton2,FD=0.12,
    DOn=false,DK=Enum.KeyCode.Q,DT=0.28,DC=0.55,DS=40,
    Fbd=true,DCOn=true,DCBtn=Enum.UserInputType.MouseButton2,DCDelay=0.05,
    EOn=true,EN=true,EL=true,EH=true,EMD=300,EC=Color3.new(1,1,1),
    AM="Anim",ABOn=false,ABI=0.06,ABK=Enum.KeyCode.G,ANOn=false,ANB=6,ANI=0.025,ANC=0.8,AD=35,FW=0.05,FMin=0.35,FMax=1.5,
    Gd=true,Dbg=false,Sf=true}

local S={Char=nil,HRP=nil,Hum=nil,Anim=nil,LP=0,LD=0,LF=0,LAB=0,LNC=0,IC=0,IS=0,ESP={},Conns={},Run=true,
    FPS=60,Fr=0,Lk=nil,GUI=nil,Main=nil,KD=false,Busy=false,PC=0,PCA=0}
local Un={list={},ls=0}
local OB,TR,AA,AF={},{},{},{}
local function log(...)if C.Dbg then warn("[Sakura]",...)end end
local function now()return tick()end
local function getCD()return math.max(GC,C.Db)end
local function pingD()local t=now()if t-S.PCA<1 then return S.PC end S.PCA=t
    local ok,v=pcall(function()local n=ST:FindFirstChild("Network")local s=n and n:FindFirstChild("ServerStatsItem")
        local d=s and s:FindFirstChild("Data Ping")if d then return d:GetValue()/2000 end return 0 end)
    S.PC=(ok and v)or 0 return S.PC end
local function effLead()return C.Ld+(C.PC and pingD()or 0)end

local function isFreqMove(m,animId)
    local by=AF[m]if not by then by={}AF[m]=by end
    local t=now()local info=by[animId]
    if not info then by[animId]={count=1,start=t}return false end
    if t-info.start>1.5 then info.count=1 info.start=t return false end
    info.count=info.count+1 return info.count>2 end

local function bindChar(ch)S.Char=ch S.HRP=ch:WaitForChild("HumanoidRootPart",5)S.Hum=ch:WaitForChild("Humanoid",5)
    S.Anim=S.Hum and S.Hum:FindFirstChildOfClass("Animator")
    if S.Hum and not S.Anim then S.Anim=Instance.new("Animator")S.Anim.Parent=S.Hum end end
if LP.Character then bindChar(LP.Character)end
LP.CharacterAdded:Connect(function(ch)bindChar(ch)Un.list[ch]=nil TR[ch]=nil
    if OB[ch]then pcall(function()OB[ch]:Disconnect()end)OB[ch]=nil end end)

local function getLocAnim()
    if S.Anim and S.Anim.Parent then return S.Anim end
    local ch=LP.Character if not ch then return nil end
    local h=ch:FindFirstChildOfClass("Humanoid")if not h then return nil end
    S.Hum=h S.Anim=h:FindFirstChildOfClass("Animator")
    if not S.Anim then S.Anim=Instance.new("Animator")S.Anim.Parent=h end
    return S.Anim end

local function canIn()local t=now()if t-S.IS>1 then S.IS=t S.IC=0 end
    if C.Sf and S.IC>30 then return false end S.IC+=1 return true end
local function sendKey(k,h)if not canIn()then return false end
    if VI then VI:SendKeyEvent(true,k,false,game)
        task.delay(h or 0.01,function()pcall(function()VI:SendKeyEvent(false,k,false,game)end)end)return true end
    if keytap then keytap(k.Name)return true end return false end
local function mNum(it)if it==Enum.UserInputType.MouseButton1 then return 1 end
    if it==Enum.UserInputType.MouseButton2 then return 2 end
    if it==Enum.UserInputType.MouseButton3 then return 3 end return 2 end
local function sendMouse(it,h)if not canIn()then return false end local n=mNum(it)
    if VI then local ok=pcall(function()VI:SendMouseButtonEvent(0,0,n,true,game,0)end)
        if not ok then return false end
        task.delay(h or 0.03,function()pcall(function()VI:SendMouseButtonEvent(0,0,n,false,game,0)end)end)return true end
    if n==2 and mouse2click then mouse2click()return true end
    if n==1 and mouse1click then mouse1click()return true end return false end
local function apKeyDang()return C.ABK==C.PK or C.ABK==C.DK end

local function fireParry()if S.Busy then return false end
    local t=now()if t-S.LP<getCD()then return false end
    if S.KD or not canIn()then return false end
    S.LP=t S.KD=true local h=math.clamp(C.Tp,0.02,0.09)
    if VI then VI:SendKeyEvent(true,C.PK,false,game)
        task.delay(h,function()pcall(function()VI:SendKeyEvent(false,C.PK,false,game)end)S.KD=false end)
    elseif keytap then keytap(C.PK.Name)S.KD=false
    else S.KD=false return false end
    log("parry")return true end

local function fireDodge(cancel)local t=now()if t-S.LD<C.DC then return false end
    S.LD=t sendKey(C.DK,0.01)
    if cancel and C.DCOn then task.delay(C.DCDelay,function()sendMouse(C.DCBtn,0.02)end)end
    return true end

local function tryDefend()
    local t=now()
    if t-S.LP<getCD()then
        if C.Fbd then return fireDodge(true)end
        return false end
    return fireParry()end

local function fireParryAfter(d)S.Busy=true task.wait(d)fireParry()S.Busy=false end

local EXCL={"roll","cancel","crouch","slide","freefall","jump","land","idle","walk","run","sprint","swim","climb","emote","gesture","dodge","waterdash","flip","equip","unequip","spawn","respawn","block","parry","feint","guard","shield","stance","hitreact","flinch","stun","death","die","fall","getup","sit","sleep","wave","point","cheer","laugh"}
local ATK={"deathblow","telegraph","attack","slash","swing","heavy","crit","critical","m1","combo","strike","punch","kick","skill","ability","mantra","stab","shoot","cast"}
local function excl(n)n=(n or ""):lower()for _,p in ipairs(EXCL)do if n:find(p,1,true)then return true end end return false end
local function isAtk(n)if excl(n)then return false end n=(n or ""):lower()for _,p in ipairs(ATK)do if n:find(p,1,true)then return true end end return false end
local function isLoc(m)if not m then return true end if m==S.Char or m==LP.Character then return true end
    local ch=LP.Character return ch and(m==ch or m:IsDescendantOf(ch))end

local function regTrack(m,tr,name,el)if isLoc(m)then return end
    local len=0 pcall(function()len=tr.Length end)
    local sp=1 pcall(function()sp=tr.Speed or 1 end)
    if not sp or sp<=0.05 then sp=1 end
    local dur=(len and len>0.04)and(len/sp)or C.Fb
    if dur>3 then return end
    if dur<0.15 then return end
    local rem=dur*C.HR-(el or 0)
    if rem<-0.25 or rem>2 then return end
    local hitAt=now()+rem
    local list=TR[m]if not list then list={}TR[m]=list end
    for _,i in ipairs(list)do if i.tr==tr and not i.done then i.hitAt=hitAt return end end
    table.insert(list,{tr=tr,hitAt=hitAt,done=false,name=name,created=now()})
    log("attack",m.Name,name,string.format("%.2fs",rem))end

local function observe(m,h)if isLoc(m)or OB[m]then return end
    local an=h:FindFirstChildOfClass("Animator")or h:FindFirstChildWhichIsA("Animator")if not an then return end
    local function handle(tr,el)if not tr then return end
        local a=tr.Animation local name=(a and a.Name)or tr.Name or ""
        local animId=a and a.AnimationId or name
        local pv=0 pcall(function()local p=tr.Priority if p then pv=p.Value end end)
        local dur0=0 pcall(function()dur0=tr.Length or 0 end)
        local loop=false pcall(function()loop=tr.Looped end)
        if C.Dbg then log("T",m.Name.."|"..name.."|P"..pv.."|L"..string.format("%.2f",dur0).."|"..tostring(loop))end
        if name==""or excl(name)then return end
        if loop then return end
        if pv<Enum.AnimationPriority.Action.Value then return end
        if isFreqMove(m,animId)then return end
        if S.HRP and S.HRP.Parent then
            local root=m:FindFirstChild("HumanoidRootPart")or m:FindFirstChild("Head")if not root then return end
            if(root.Position-S.HRP.Position).Magnitude>C.PD then return end
            if root.AssemblyLinearVelocity.Magnitude>10 then return end end
        if not P:GetPlayerFromCharacter(m)and not isAtk(name)then return end
        regTrack(m,tr,name,el or 0)end
    OB[m]=an.AnimationPlayed:Connect(function(tr)handle(tr,0)end)
    pcall(function()for _,tr in ipairs(an:GetPlayingAnimationTracks())do local tp=0
        pcall(function()tp=tr.TimePosition or 0 end)handle(tr,tp)end end)end

local function scanR(ct,out,d)if d>8 then return end
    for _,ch in ipairs(ct:GetChildren())do
        if isLoc(ch)then continue end
        if ch:IsA("Model")then local h=ch:FindFirstChildOfClass("Humanoid")
            if h then out[ch]=h else scanR(ch,out,d+1)end
        elseif ch:IsA("Folder")then scanR(ch,out,d+1)end end end
local function refreshU()local f={}
    for _,p in ipairs(P:GetPlayers())do local ch=p.Character
        if ch and not isLoc(ch)then local h=ch:FindFirstChildOfClass("Humanoid")if h then f[ch]=h end end end
    scanR(W,f,0)
    for m,h in pairs(f)do if isLoc(m)or not h.Parent or h.Health<=0 then f[m]=nil else observe(m,h)end end
    Un.list=f Un.ls=now()
    for m in pairs(TR)do if not f[m]then TR[m]=nil end end
    for m in pairs(AF)do if not f[m]then AF[m]=nil end end end
refreshU()
local function attachP(p)if p==LP then return end
    if p.Character then local h=p.Character:FindFirstChildOfClass("Humanoid")if h then observe(p.Character,h)end end
    p.CharacterAdded:Connect(function(ch)local h=ch:WaitForChild("Humanoid",5)if h then observe(ch,h)Un.list[ch]=h end end)end
for _,p in ipairs(P:GetPlayers())do attachP(p)end
P.PlayerAdded:Connect(attachP)

local CEH=false
if C.CE then local req=RS:FindFirstChild("Requests")local ce=req and req:FindFirstChild("ClientEffect")
    if ce and ce:IsA("RemoteEvent")then CEH=true
        table.insert(S.Conns,ce.OnClientEvent:Connect(function(ename,data)
            if not C.POn or type(data)~="table"then return end
            if data.Character==S.Char then
                local t=tonumber(data.Time)or 0 local w=tonumber(data.Window)or 0
                local wt=math.max(0,t-w)if wt>0 then fireParryAfter(wt)else fireParry()end end end))end end
local THH=false
if C.TH then local th=W:FindFirstChild("Thrown")
    if th then THH=true
        table.insert(S.Conns,th.ChildAdded:Connect(function(obj)
            if not C.POn then return end
            task.spawn(function()local st=tick()
                while obj.Parent and tick()-st<5 do
                    if not S.HRP then task.wait(0.02)continue end
                    if(S.HRP.Position-obj.Position).Magnitude<=C.PD then fireParry()return end
                    task.wait(0.01)end end)end))end end

local function hasAttr(u)if not u or not u.Parent or isLoc(u)then return false end
    if u:GetAttribute("Deathblow")==true or u:GetAttribute("Telegraph")==true
       or u:GetAttribute("Parryable")==true or u:GetAttribute("Attacking")==true then return true end
    local hl=u:FindFirstChildOfClass("Highlight")
    if hl and hl.FillColor then local c=hl.FillColor if c.R>0.35 and c.B>0.35 and c.G<0.4 then return true end end
    return false end
local function hasPend(u)local l=TR[u]if not l then return false end
    for _,i in ipairs(l)do if not i.done and(i.hitAt-now())>-0.2 then return true end end return false end
local function findTarget(md)if not S.HRP or not S.HRP.Parent then return nil end md=md or C.PD
    if S.Lk and S.Lk.Parent and not isLoc(S.Lk)then
        local r=S.Lk:FindFirstChild("HumanoidRootPart")or S.Lk:FindFirstChild("Head")
        if r and(r.Position-S.HRP.Position).Magnitude<=md*2 then return S.Lk end S.Lk=nil end
    local best,bd=nil,md
    for u in pairs(Un.list)do if u.Parent and not isLoc(u)then
        local h=u:FindFirstChildOfClass("Humanoid")
        if h and h.Health>0 then local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
            if r then local d=(r.Position-S.HRP.Position).Magnitude
                if d<=bd and(C.Ag or hasAttr(u)or hasPend(u))then best,bd=u,d end end end end end
    return best end
local function nearL(md)if not S.HRP or not S.HRP.Parent then return nil end
    local best,bd=nil,md
    for u in pairs(Un.list)do if u.Parent and not isLoc(u)then
        local h=u:FindFirstChildOfClass("Humanoid")
        if h and h.Health>0 then local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
            if r then local d=(r.Position-S.HRP.Position).Magnitude if d<=bd then best,bd=u,d end end end end end
    return best end

local function procTracks(t)if not S.HRP or not S.HRP.Parent then return end
    for u,l in pairs(TR)do
        if not u.Parent or isLoc(u)then TR[u]=nil
        else local h=u:FindFirstChildOfClass("Humanoid")if not h or h.Health<=0 then TR[u]=nil
            else local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
                local inR=r and(r.Position-S.HRP.Position).Magnitude<=C.PD
                if inR then local lead=effLead()
                    table.sort(l,function(a,b)return(a.hitAt or 9e9)<(b.hitAt or 9e9)end)
                    for _,i in ipairs(l)do if not i.done then
                        if t-i.created>3 then i.done=true
                        else local rem=i.hitAt-t
                            if rem<-0.16 then i.done=true
                            elseif rem<=lead then if tryDefend()then i.done=true end end end end end
                    for k=#l,1,-1 do local i=l[k]if i.done or t-i.created>5 then table.remove(l,k)end end end end end end end
local function procAttrs(t)if not S.HRP or not S.HRP.Parent then return end
    for u,h in pairs(Un.list)do
        if u.Parent and not isLoc(u)and h.Health>0 then
            local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
            local inR=r and(r.Position-S.HRP.Position).Magnitude<=C.PD
            if inR and hasAttr(u)then if not AA[u]then AA[u]=true tryDefend()end else AA[u]=false end
        else AA[u]=nil end end end
local function fireFeint()local t=now()if t-S.LF<0.45 then return end S.LF=t sendMouse(C.FB,0.03)task.delay(C.FD,function()fireParry()end)end

local APB={Anims={},Seen={},Tracks={},Obs={},Folder=nil,Cursor=0,Conns={}}
local APE={"roll","cancel","crouch","slide","freefall","jump","land","idle","walk","run","sprint","swim","climb","emote","gesture","dodge","waterdash","flip","equip","unequip","spawn","respawn"}
local function apEx(n)n=(n or ""):lower()for _,p in ipairs(APE)do if n:find(p,1,true)then return true end end return false end
local function apReg(a)if typeof(a)~="Instance"or not a:IsA("Animation")then return end
    local id=a.AnimationId if not id or id==""or apEx(a.Name)then return end
    if APB.Seen[id]then return end APB.Seen[id]=true table.insert(APB.Anims,{id=id,name=a.Name})end
local function apObs(an)if not an or APB.Obs[an]then return end APB.Obs[an]=true
    table.insert(APB.Conns,an.AnimationPlayed:Connect(function(tr)local a=tr and tr.Animation if a then apReg(a)end end))end
local function apScan()
    for _,d in ipairs(RS:GetDescendants())do if d:IsA("Animation")then apReg(d)end end
    for _,p in ipairs(P:GetPlayers())do local ch=p.Character
        if ch and not isLoc(ch)then
            for _,d in ipairs(ch:GetDescendants())do if d:IsA("Animation")then apReg(d)end end
            local h=ch:FindFirstChildOfClass("Humanoid")
            local an=h and(h:FindFirstChildOfClass("Animator")or h:FindFirstChildWhichIsA("Animator"))
            if an then apObs(an)end end end
    for u,h in pairs(Un.list)do if not isLoc(u)then
        local an=h:FindFirstChildOfClass("Animator")or h:FindFirstChildWhichIsA("Animator")
        if an then apObs(an)
            local ok,ts=pcall(function()return an:GetPlayingAnimationTracks()end)
            if ok and ts then for _,tr in ipairs(ts)do if tr.Animation then apReg(tr.Animation)end end end end end end end
local function apLoad(an,d)local b=APB.Tracks[an]if not b then b={}APB.Tracks[an]=b end
    if b[d.id]then return b[d.id]end
    if not APB.Folder or not APB.Folder.Parent then APB.Folder=Instance.new("Folder")APB.Folder.Name="SakuraFakeAnims"APB.Folder.Parent=RS end
    local a=Instance.new("Animation")a.AnimationId=d.id a.Name=d.name a.Parent=APB.Folder
    local ok,tr=pcall(function()return an:LoadAnimation(a)end)if not ok or not tr then return nil end
    b[d.id]=tr return tr end
local function apPlay()local an=getLocAnim()if not an then return false end
    if #APB.Anims==0 then apScan()if #APB.Anims==0 then return false end end
    APB.Cursor+=1 if APB.Cursor>#APB.Anims then APB.Cursor=1 end
    local d=APB.Anims[APB.Cursor]local tr=apLoad(an,d)if not tr then return false end
    pcall(function()tr.Priority=Enum.AnimationPriority.Action4 tr.Looped=false tr:Play(0.01,C.FW,1)end)
    local h=C.FMin local ok,l=pcall(function()return tr.Length end)
    if ok and type(l)=="number"and l>0 then h=math.clamp(l,C.FMin,C.FMax)end
    task.delay(h,function()if tr and tr.IsPlaying then pcall(function()tr:Stop(0)end)end end)return true end
local function sendAPK()if C.Gd and apKeyDang()then return false end return sendKey(C.ABK,0.008)end
local function runAPB(t)if not C.ABOn or t-S.LAB<C.ABI or not nearL(C.AD)then return end S.LAB=t
    if C.AM=="Anim"or C.AM=="Hybrid"then apPlay()end
    if C.AM=="Key"or C.AM=="Hybrid"then sendAPK()end end
local function runNuke(t)if not C.ANOn or t-S.LNC<C.ANC or not nearL(C.AD)then return end S.LNC=t
    task.spawn(function()for _=1,C.ANB do if not C.ANOn or not nearL(C.AD)then break end
        if C.AM=="Anim"or C.AM=="Hybrid"then apPlay()end
        if C.AM=="Key"or C.AM=="Hybrid"then sendAPK()end task.wait(C.ANI)end end)end

local function hpC(p)return Color3.fromHSV(math.clamp(p,0,1)*0.33,1,1)end
local function mkE(u)local h=u:FindFirstChildOfClass("Humanoid")
    local hd=u:FindFirstChild("Head")or u:FindFirstChild("HumanoidRootPart")if not h or not hd then return end
    local bb=Instance.new("BillboardGui")bb.Size=UDim2.new(0,150,0,68)bb.StudsOffset=Vector3.new(0,3.2,0)
    bb.AlwaysOnTop=true bb.Adornee=hd bb.Parent=hd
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
    local btn=Instance.new("TextButton")btn.Size=UDim2.new(1,0,1,0)btn.BackgroundTransparency=1 btn.Text=""btn.Active=true btn.Parent=bb
    btn.MouseButton1Click:Connect(function()if not isLoc(u)then S.Lk=(S.Lk==u)and nil or u end end)
    return{bb=bb,fl=fl,nL=nL,lL=lL,hL=hL,u=u}end
local function updE(e)local u=e.u if not u or not u.Parent or isLoc(u)then return end
    local h=u:FindFirstChildOfClass("Humanoid")if not h then return end
    local pct=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
    e.fl.Size=UDim2.new(1,0,pct,0)e.fl.BackgroundColor3=hpC(pct)
    local p=P:GetPlayerFromCharacter(u)local nm2=u:GetAttribute("MOB_rich_name")or u.Name
    local cn=h:GetAttribute("CharacterName")if cn and cn~=""then nm2=cn end
    if p and p.DisplayName and p.DisplayName~=""then nm2=p.DisplayName end
    e.nL.Text=C.EN and nm2 or""e.nL.Visible=C.EN
    local lv=u:GetAttribute("Level")or u:GetAttribute("Lvl")or"?"
    e.lL.Text=C.EL and("Lv. "..tostring(lv))or""e.lL.Visible=C.EL
    if C.EH then e.hL.Text=string.format("%d / %d",math.ceil(h.Health),math.ceil(h.MaxHealth))
        e.hL.TextColor3=hpC(pct)else e.hL.Text=""end e.hL.Visible=C.EH end
local function rmE(u)local e=S.ESP[u]if not e then return end if e.bb then e.bb:Destroy()end S.ESP[u]=nil end
local function refESP()if not C.EOn then for u in pairs(S.ESP)do rmE(u)end return end
    for u in pairs(S.ESP)do if not u.Parent or isLoc(u)then rmE(u)end end
    if not S.HRP then return end
    for u in pairs(Un.list)do if u.Parent and not isLoc(u)then
        local h=u:FindFirstChildOfClass("Humanoid")if h and h.Health>0 then
            local r=u:FindFirstChild("HumanoidRootPart")or u:FindFirstChild("Head")
            if r then local d=(r.Position-S.HRP.Position).Magnitude
                if d>C.EMD then if S.ESP[u]then rmE(u)end
                elseif not S.ESP[u]then S.ESP[u]=mkE(u)else updE(S.ESP[u])end end
        elseif S.ESP[u]then rmE(u)end end end end

table.insert(S.Conns,R.Heartbeat:Connect(function(dt)
    if not S.Run or not S.HRP or not S.HRP.Parent then return end
    if dt and dt>0 then S.FPS=S.FPS*0.9+(1/dt)*0.1 end
    local t=now()
    if t-Un.ls>=0.35 then refreshU()end
    if C.POn then procTracks(t)procAttrs(t)
        if C.Ag then local tg=nearL(C.PD)if tg then fireParry()end end end
    if C.FOn then local tg=findTarget(C.PD)if tg then fireFeint()end end
    if C.DOn then local tg=findTarget(C.PD)if tg then
        local r=tg:FindFirstChild("HumanoidRootPart")or tg:FindFirstChild("Head")
        if r and((r.Position-S.HRP.Position).Magnitude/math.max(C.DS,1))<=C.DT then fireDodge(false)end end end
    runAPB(t)runNuke(t)
    if C.EOn then S.Fr+=1 local st=S.FPS<30 and 4 or(S.FPS<50 and 2 or 1)
        if S.Fr>=st then S.Fr=0 refESP()end end end))

local nG
local function notify(txt,dur)if not nG then nG=Instance.new("ScreenGui")nG.Name="SakuraToasts"nG.ResetOnSpawn=false
        nG.ZIndexBehavior=Enum.ZIndexBehavior.Sibling nG.Parent=PG end
    local t=Instance.new("Frame")t.Size=UDim2.new(0,300,0,44)
    t.Position=UDim2.new(1,-320,0,20+#nG:GetChildren()*50)
    t.BackgroundColor3=Color3.fromRGB(22,16,28)t.BackgroundTransparency=0.08 t.Parent=nG
    Instance.new("UICorner",t).CornerRadius=UDim.new(0,10)
    local s=Instance.new("UIStroke",t)s.Color=C.AC s.Transparency=0.55
    local l=Instance.new("TextLabel")l.Size=UDim2.new(1,-20,1,0)l.Position=UDim2.new(0,14,0,0)
    l.BackgroundTransparency=1 l.Text=txt l.TextColor3=Color3.fromRGB(235,230,240)
    l.Font=Enum.Font.Gotham l.TextSize=13 l.TextXAlignment=Enum.TextXAlignment.Left l.Parent=t
    task.delay(dur or 2.5,function()local tw=T:Create(t,TweenInfo.new(0.25),{BackgroundTransparency=1})tw:Play()
        tw.Completed:Connect(function()t:Destroy()end)end)end

local function buildGUI()
    local sg=Instance.new("ScreenGui")sg.Name="ProjectSakura"sg.ResetOnSpawn=false
    sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling sg.Parent=PG S.GUI=sg
    local main=Instance.new("Frame")main.AnchorPoint=Vector2.new(0.5,0.5)main.Position=UDim2.new(0.5,0,0.5,0)
    main.Size=UDim2.new(0,760,0,580)main.BackgroundColor3=Color3.fromRGB(15,10,20)main.BackgroundTransparency=0.04
    main.BorderSizePixel=0 main.Parent=sg S.Main=main
    Instance.new("UICorner",main).CornerRadius=UDim.new(0,16)
    local bg=Instance.new("ImageLabel",main)bg.Size=UDim2.new(1,0,1,0)bg.BackgroundTransparency=1 bg.Image=C.BGI
    bg.ImageTransparency=C.BGT bg.ScaleType=Enum.ScaleType.Crop bg.ZIndex=0
    Instance.new("UICorner",bg).CornerRadius=UDim.new(0,16)
    local ov=Instance.new("Frame",main)ov.Size=UDim2.new(1,0,1,0)ov.BackgroundColor3=Color3.fromRGB(10,6,16)
    ov.BackgroundTransparency=0.3 ov.BorderSizePixel=0 ov.ZIndex=1
    Instance.new("UICorner",ov).CornerRadius=UDim.new(0,16)
    local hdr=Instance.new("Frame",main)hdr.Size=UDim2.new(1,0,0,64)hdr.BackgroundColor3=Color3.fromRGB(18,12,24)
    hdr.BackgroundTransparency=0.22 hdr.BorderSizePixel=0 hdr.ZIndex=4
    local ico=Instance.new("Frame",hdr)ico.Size=UDim2.new(0,38,0,38)ico.Position=UDim2.new(0,18,0.5,-19)
    ico.BackgroundColor3=C.AC ico.BorderSizePixel=0 ico.ZIndex=6
    Instance.new("UICorner",ico).CornerRadius=UDim.new(0,11)
    local gl=Instance.new("TextLabel",ico)gl.Size=UDim2.new(1,0,1,0)gl.BackgroundTransparency=1 gl.Text="桜"
    gl.TextColor3=Color3.fromRGB(26,12,22)gl.Font=Enum.Font.GothamBold gl.TextSize=20 gl.ZIndex=7
    local bT=Instance.new("TextLabel",hdr)bT.Size=UDim2.new(0,240,0,20)bT.Position=UDim2.new(0,68,0,13)
    bT.BackgroundTransparency=1 bT.Text="PROJECT SAKURA"bT.TextColor3=Color3.fromRGB(255,225,235)
    bT.TextXAlignment=Enum.TextXAlignment.Left bT.Font=Enum.Font.GothamBold bT.TextSize=15 bT.ZIndex=6
    local bS=Instance.new("TextLabel",hdr)bS.Size=UDim2.new(0,340,0,14)bS.Position=UDim2.new(0,68,0,33)
    bS.BackgroundTransparency=1 bS.Text="v2.3  •  "..GN bS.TextColor3=Color3.fromRGB(170,150,185)
    bS.TextXAlignment=Enum.TextXAlignment.Left bS.Font=Enum.Font.Gotham bS.TextSize=9 bS.ZIndex=6
    local stat=Instance.new("Frame",hdr)stat.Size=UDim2.new(0,260,0,26)stat.Position=UDim2.new(1,-360,0.5,-13)
    stat.BackgroundTransparency=1 stat.ZIndex=6
    local sll=Instance.new("UIListLayout",stat)sll.FillDirection=Enum.FillDirection.Horizontal
    sll.HorizontalAlignment=Enum.HorizontalAlignment.Right sll.VerticalAlignment=Enum.VerticalAlignment.Center sll.Padding=UDim.new(0,6)
    local function pill(txt,col)local p=Instance.new("Frame",stat)p.Size=UDim2.new(0,84,0,24)
        p.BackgroundColor3=Color3.fromRGB(26,18,34)p.BackgroundTransparency=0.15 p.BorderSizePixel=0
        Instance.new("UICorner",p).CornerRadius=UDim.new(0,12)
        local s=Instance.new("UIStroke",p)s.Color=col or C.AC s.Transparency=0.75
        local l=Instance.new("TextLabel",p)l.Size=UDim2.new(1,0,1,0)l.BackgroundTransparency=1 l.Text=txt
        l.TextColor3=col or C.AC l.Font=Enum.Font.GothamMedium l.TextSize=10 return l end
    local fpsP=pill("FPS 60")local cacheP=pill("CACHE 0",C.AC2)local cdP=pill("CD READY",Color3.fromRGB(255,190,120))
    local function wb(txt)local b=Instance.new("TextButton",hdr)b.Size=UDim2.new(0,30,0,28)
        b.BackgroundColor3=Color3.fromRGB(30,20,40)b.BackgroundTransparency=0.2 b.Text=txt
        b.TextColor3=Color3.fromRGB(220,200,230)b.Font=Enum.Font.GothamMedium b.TextSize=14 b.AutoButtonColor=false
        b.ZIndex=7 b.Active=true Instance.new("UICorner",b).CornerRadius=UDim.new(0,8)return b end
    local closeB=wb("✕")closeB.Position=UDim2.new(1,-42,0.5,-14)
    local minB=wb("—")minB.Position=UDim2.new(1,-80,0.5,-14)
    local drag,ds,sp=false,nil,nil
    hdr.InputBegan:Connect(function(inp)if inp.UserInputType~=Enum.UserInputType.MouseButton1
        and inp.UserInputType~=Enum.UserInputType.Touch then return end
        local t=inp.Target while t and t~=hdr do if t:IsA("GuiButton")then return end t=t.Parent end
        drag=true ds=inp.Position sp=main.Position
        inp.Changed:Connect(function()if inp.UserInputState==Enum.UserInputState.End then drag=false end end)end)
    U.InputChanged:Connect(function(inp)if drag and(inp.UserInputType==Enum.UserInputType.MouseMovement
        or inp.UserInputType==Enum.UserInputType.Touch)then
        local d=inp.Position-ds main.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)end end)
    local side=Instance.new("Frame",main)side.Size=UDim2.new(0,172,1,-84)side.Position=UDim2.new(0,16,0,74)
    side.BackgroundColor3=Color3.fromRGB(20,14,28)side.BackgroundTransparency=0.22 side.BorderSizePixel=0 side.ZIndex=4
    Instance.new("UICorner",side).CornerRadius=UDim.new(0,12)
    local nav=Instance.new("Frame",side)nav.Size=UDim2.new(1,-16,0,280)nav.Position=UDim2.new(0,8,0,14)
    nav.BackgroundTransparency=1 nav.ZIndex=5
    local nl2=Instance.new("UIListLayout",nav)nl2.FillDirection=Enum.FillDirection.Vertical
    nl2.Padding=UDim.new(0,6)nl2.SortOrder=Enum.SortOrder.LayoutOrder
    local fSt=Instance.new("TextLabel",side)fSt.Size=UDim2.new(1,-16,0,90)fSt.Position=UDim2.new(0,8,1,-100)
    fSt.BackgroundColor3=Color3.fromRGB(28,20,38)fSt.BackgroundTransparency=0.25 fSt.TextColor3=Color3.fromRGB(190,180,205)
    fSt.TextXAlignment=Enum.TextXAlignment.Left fSt.TextYAlignment=Enum.TextYAlignment.Top fSt.Font=Enum.Font.Gotham
    fSt.TextSize=10 fSt.ZIndex=5 Instance.new("UICorner",fSt).CornerRadius=UDim.new(0,10)
    local ca=Instance.new("Frame",main)ca.Size=UDim2.new(1,-208,1,-82)ca.Position=UDim2.new(0,200,0,72)
    ca.BackgroundTransparency=1 ca.ZIndex=4
    local pT=Instance.new("TextLabel",ca)pT.Size=UDim2.new(1,0,0,26)pT.BackgroundTransparency=1 pT.Text="Home"
    pT.TextColor3=Color3.fromRGB(255,230,238)pT.TextXAlignment=Enum.TextXAlignment.Left pT.Font=Enum.Font.GothamBold pT.TextSize=19 pT.ZIndex=5
    local pS=Instance.new("TextLabel",ca)pS.Size=UDim2.new(1,0,0,16)pS.Position=UDim2.new(0,0,0,27)
    pS.BackgroundTransparency=1 pS.Text="Welcome"pS.TextColor3=Color3.fromRGB(165,150,185)
    pS.TextXAlignment=Enum.TextXAlignment.Left pS.Font=Enum.Font.Gotham pS.TextSize=11 pS.ZIndex=5
    local holder=Instance.new("Frame",ca)holder.Size=UDim2.new(1,0,1,-52)holder.Position=UDim2.new(0,0,0,52)
    holder.BackgroundTransparency=1 holder.ZIndex=5
    local pages={}
    local tabs={"Home","Combat","ESP","AP"}
    local icons={Home="❀",Combat="⚔",ESP="◈",AP="⚡"}
    local subs={Home="Welcome",Combat="Precision parry",ESP="HP bars",AP="AP breaker"}
    for i,tn in ipairs(tabs)do
        local pg=Instance.new("ScrollingFrame",holder)pg.Name=tn pg.Size=UDim2.new(1,0,1,0)
        pg.BackgroundTransparency=1 pg.BorderSizePixel=0 pg.ScrollBarThickness=3
        pg.ScrollBarImageColor3=C.AC pg.ScrollBarImageTransparency=0.25
        pg.CanvasSize=UDim2.new(0,0,0,0)pg.AutomaticCanvasSize=Enum.AutomaticSize.Y
        pg.Active=false pg.ScrollingEnabled=true pg.Visible=(i==1)pg.ZIndex=5 pages[tn]=pg
        local pl=Instance.new("UIListLayout",pg)pl.FillDirection=Enum.FillDirection.Vertical
        pl.Padding=UDim.new(0,10)pl.SortOrder=Enum.SortOrder.LayoutOrder
        local nb=Instance.new("TextButton",nav)nb.Size=UDim2.new(1,0,0,40)
        nb.BackgroundColor3=(i==1)and Color3.fromRGB(48,28,58)or Color3.fromRGB(30,22,42)
        nb.BackgroundTransparency=(i==1)and 0.15 or 0.4 nb.Text=""nb.AutoButtonColor=false nb.LayoutOrder=i nb.ZIndex=6 nb.Active=true
        Instance.new("UICorner",nb).CornerRadius=UDim.new(0,9)
        local ind=Instance.new("Frame",nb)ind.Size=UDim2.new(0,3,0.6,0)ind.Position=UDim2.new(0,0,0.2,0)
        ind.BackgroundColor3=C.AC ind.BorderSizePixel=0 ind.Visible=(i==1)ind.ZIndex=7
        local ic=Instance.new("TextLabel",nb)ic.Size=UDim2.new(0,24,0,24)ic.Position=UDim2.new(0,12,0.5,-12)
        ic.BackgroundTransparency=1 ic.Text=icons[tn]ic.TextColor3=(i==1)and C.AC or Color3.fromRGB(185,170,205)
        ic.Font=Enum.Font.GothamBold ic.TextSize=15 ic.ZIndex=7
        local tx=Instance.new("TextLabel",nb)tx.Size=UDim2.new(1,-44,1,0)tx.Position=UDim2.new(0,38,0,0)
        tx.BackgroundTransparency=1 tx.Text=tn tx.TextColor3=(i==1)and Color3.fromRGB(255,225,235)or Color3.fromRGB(200,185,215)
        tx.TextXAlignment=Enum.TextXAlignment.Left tx.Font=(i==1)and Enum.Font.GothamBold or Enum.Font.GothamMedium
        tx.TextSize=13 tx.ZIndex=7
        nb.MouseButton1Click:Connect(function()
            for nm3,p in pairs(pages)do p.Visible=(nm3==tn)end
            pT.Text=tn pS.Text=subs[tn] or""
            for _,b in ipairs(nav:GetChildren())do if b:IsA("TextButton")then
                b.BackgroundColor3=Color3.fromRGB(30,22,42)b.BackgroundTransparency=0.4
                for _,ch in ipairs(b:GetChildren())do
                    if ch:IsA("Frame")then ch.Visible=false
                    elseif ch:IsA("TextLabel")then
                        if ch.TextSize==15 then ch.TextColor3=Color3.fromRGB(185,170,205)
                        else ch.TextColor3=Color3.fromRGB(200,185,215)ch.Font=Enum.Font.GothamMedium end end end end end
            nb.BackgroundColor3=Color3.fromRGB(48,28,58)nb.BackgroundTransparency=0.15
            ind.Visible=true ic.TextColor3=C.AC tx.TextColor3=Color3.fromRGB(255,225,235)tx.Font=Enum.Font.GothamBold end)end

    local function card(pg,title)local f=Instance.new("Frame",pg)f.Size=UDim2.new(1,-10,0,0)
        f.AutomaticSize=Enum.AutomaticSize.Y f.BackgroundColor3=Color3.fromRGB(22,15,30)f.BackgroundTransparency=0.18
        f.BorderSizePixel=0 f.ZIndex=5 Instance.new("UICorner",f).CornerRadius=UDim.new(0,12)
        local pd=Instance.new("UIPadding",f)pd.PaddingTop=UDim.new(0,10)pd.PaddingBottom=UDim.new(0,12)
        pd.PaddingLeft=UDim.new(0,14)pd.PaddingRight=UDim.new(0,14)
        local ly=Instance.new("UIListLayout",f)ly.FillDirection=Enum.FillDirection.Vertical
        ly.Padding=UDim.new(0,8)ly.SortOrder=Enum.SortOrder.LayoutOrder
        local tl=Instance.new("TextLabel",f)tl.Size=UDim2.new(1,0,0,16)tl.BackgroundTransparency=1
        tl.Text=string.upper(title or"")tl.TextColor3=C.AC tl.Font=Enum.Font.GothamBold tl.TextSize=10
        tl.TextXAlignment=Enum.TextXAlignment.Left tl.LayoutOrder=1 f:SetAttribute("RO",1)return f end
    local function addR(f,r)local o=(f:GetAttribute("RO")or 1)+1 f:SetAttribute("RO",o)r.LayoutOrder=o r.Parent=f end
    local function addT(f,lb,k)local r=Instance.new("Frame")r.Size=UDim2.new(1,0,0,32)r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)l.Size=UDim2.new(1,-60,1,0)l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham l.TextSize=13
        local b=Instance.new("TextButton",r)b.Size=UDim2.new(0,44,0,22)b.Position=UDim2.new(1,-44,0.5,-11)
        b.BackgroundColor3=C[k]and C.AC or Color3.fromRGB(52,42,68)b.Text=""b.AutoButtonColor=false b.Active=true b.ZIndex=5
        Instance.new("UICorner",b).CornerRadius=UDim.new(1,0)
        local kn=Instance.new("Frame",b)kn.Size=UDim2.new(0,16,0,16)
        kn.Position=C[k]and UDim2.new(1,-19,0.5,-8)or UDim2.new(0,3,0.5,-8)
        kn.BackgroundColor3=Color3.new(1,1,1)kn.BorderSizePixel=0 Instance.new("UICorner",kn).CornerRadius=UDim.new(1,0)
        local function rf()b.BackgroundColor3=C[k]and C.AC or Color3.fromRGB(52,42,68)
            kn.Position=C[k]and UDim2.new(1,-19,0.5,-8)or UDim2.new(0,3,0.5,-8)end
        b.MouseButton1Click:Connect(function()C[k]=not C[k]rf()end)end
    local function addS(f,lb,k,mn,mx,st,fmt)local r=Instance.new("Frame")r.Size=UDim2.new(1,0,0,48)
        r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)l.Size=UDim2.new(0.6,0,0,18)l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham l.TextSize=12
        local v=Instance.new("TextLabel",r)v.Size=UDim2.new(0,64,0,20)v.Position=UDim2.new(1,-64,0,-1)
        v.BackgroundColor3=Color3.fromRGB(36,24,48)v.Text=(fmt or tostring)(C[k])v.TextColor3=C.AC
        v.Font=Enum.Font.GothamMedium v.TextSize=11 Instance.new("UICorner",v).CornerRadius=UDim.new(0,6)
        local tr=Instance.new("Frame",r)tr.Size=UDim2.new(1,0,0,5)tr.Position=UDim2.new(0,0,0,30)
        tr.BackgroundColor3=Color3.fromRGB(52,42,68)tr.BorderSizePixel=0 Instance.new("UICorner",tr).CornerRadius=UDim.new(1,0)
        local fl=Instance.new("Frame",tr)local pct=(C[k]-mn)/(mx-mn)
        fl.Size=UDim2.new(math.clamp(pct,0,1),0,1,0)fl.BackgroundColor3=C.AC fl.BorderSizePixel=0
        Instance.new("UICorner",fl).CornerRadius=UDim.new(1,0)
        local b=Instance.new("TextButton",r)b.Size=UDim2.new(1,0,0,34)b.Position=UDim2.new(0,0,0,14)
        b.BackgroundTransparency=1 b.Text=""b.ZIndex=6 b.Active=true
        local function rf()local rel=math.clamp((C[k]-mn)/(mx-mn),0,1)
            fl.Size=UDim2.new(rel,0,1,0)v.Text=(fmt or tostring)(C[k])end
        local dr=false
        local function upd(x)local rel=math.clamp((x-tr.AbsolutePosition.X)/tr.AbsoluteSize.X,0,1)
            local val=mn+(mx-mn)*rel if st then val=math.floor(val/st+0.5)*st end C[k]=val rf()end
        b.InputBegan:Connect(function(inp)if inp.UserInputType==Enum.UserInputType.MouseButton1
            or inp.UserInputType==Enum.UserInputType.Touch then dr=true upd(inp.Position.X)end end)
        U.InputChanged:Connect(function(inp)if dr and(inp.UserInputType==Enum.UserInputType.MouseMovement
            or inp.UserInputType==Enum.UserInputType.Touch)then upd(inp.Position.X)end end)
        U.InputEnded:Connect(function(inp)if dr and(inp.UserInputType==Enum.UserInputType.MouseButton1
            or inp.UserInputType==Enum.UserInputType.Touch)then dr=false end end)end
    local function addC(f,lb,k,opt)local r=Instance.new("Frame")r.Size=UDim2.new(1,0,0,32)
        r.BackgroundTransparency=1 addR(f,r)
        local l=Instance.new("TextLabel",r)l.Size=UDim2.new(1,-140,1,0)l.BackgroundTransparency=1
        l.Text=lb l.TextColor3=Color3.fromRGB(232,225,240)l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham l.TextSize=13
        local b=Instance.new("TextButton",r)b.Size=UDim2.new(0,130,0,24)b.Position=UDim2.new(1,-130,0.5,-12)
        b.BackgroundColor3=Color3.fromRGB(36,24,48)b.Text=tostring(C[k])b.TextColor3=C.AC
        b.Font=Enum.Font.GothamMedium b.TextSize=12 b.AutoButtonColor=false b.Active=true b.ZIndex=5
        Instance.new("UICorner",b).CornerRadius=UDim.new(0,6)
        b.MouseButton1Click:Connect(function()local i=table.find(opt,C[k])or 0 i=(i%#opt)+1
            C[k]=opt[i]b.Text=tostring(C[k])end)end

    local hc=card(pages["Home"],"Project Sakura")
    local ht=Instance.new("TextLabel",hc)ht.Size=UDim2.new(1,0,0,30)ht.BackgroundTransparency=1
    ht.Text="PROJECT SAKURA — 桜"ht.TextColor3=Color3.fromRGB(255,220,235)
    ht.TextXAlignment=Enum.TextXAlignment.Left ht.Font=Enum.Font.GothamBold ht.TextSize=20 addR(hc,ht)
    local hd=Instance.new("TextLabel",hc)hd.Size=UDim2.new(1,0,0,50)hd.BackgroundTransparency=1
    hd.Text=string.format("Detected: %s. Cooldown: %s. Ping comp: %s. Fallback dodge: %s.",GN,GC>0 and(GC.."s")or"none",tostring(C.PC),tostring(C.Fbd))
    hd.TextColor3=Color3.fromRGB(200,190,215)hd.TextXAlignment=Enum.TextXAlignment.Left
    hd.TextYAlignment=Enum.TextYAlignment.Top hd.TextWrapped=true hd.Font=Enum.Font.Gotham hd.TextSize=12 addR(hc,hd)

    local cc=card(pages["Combat"],"Auto Parry")
    addT(cc,"Auto Parry (players + mobs)","POn")
    addT(cc,"Aggressive Parry Spam","Ag")
    addT(cc,"Ping Compensation","PC")
    addT(cc,"Hook ClientEffect","CE")
    addT(cc,"Hook Thrown","TH")
    addT(cc,"Fallback Dodge on Parry CD","Fbd")
    addT(cc,"Dodge Cancel via M2","DCOn")
    addS(cc,"Parry Distance","PD",5,60,1,function(v)return string.format("%.0f",v)end)
    addS(cc,"Hit Ratio","HR",0.4,1,0.01,function(v)return string.format("%.2f",v)end)
    addS(cc,"Lead Time","Ld",0,0.25,0.005,function(v)return string.format("%.3fs",v)end)
    addS(cc,"Tap Time","Tp",0.02,0.12,0.005,function(v)return string.format("%.3fs",v)end)
    local fc=card(pages["Combat"],"Auto Feint")
    addT(fc,"Auto Feint → Parry","FOn")
    addS(fc,"Feint Delay","FD",0.02,0.5,0.01,function(v)return string.format("%.2fs",v)end)
    local dc=card(pages["Combat"],"Auto Dodge")
    addT(dc,"Auto Dodge","DOn")
    addS(dc,"Dodge Threshold","DT",0.05,1,0.01,function(v)return string.format("%.2fs",v)end)
    addS(dc,"Dodge Cooldown","DC",0.1,2,0.05,function(v)return string.format("%.2fs",v)end)

    local ec=card(pages["ESP"],"ESP")
    addT(ec,"ESP Enabled","EOn")
    addT(ec,"Show Name","EN")
    addT(ec,"Show Level","EL")
    addT(ec,"Show HP","EH")
    addS(ec,"ESP Max Distance","EMD",50,1000,10,function(v)return string.format("%.0fm",v)end)

    local ac=card(pages["AP"],"AP Breaker")
    addC(ac,"AP Mode","AM",{"Anim","Key","Hybrid"})
    addT(ac,"AP Breaker","ABOn")
    addS(ac,"Breaker Interval","ABI",0.02,0.5,0.01,function(v)return string.format("%.2fs",v)end)
    addT(ac,"AP Nuke","ANOn")
    addS(ac,"Nuke Burst","ANB",1,20,1,function(v)return string.format("%.0f",v)end)
    addS(ac,"Nuke Interval","ANI",0.01,0.2,0.005,function(v)return string.format("%.3fs",v)end)
    addS(ac,"AP Distance","AD",5,80,1,function(v)return string.format("%.0f",v)end)
    addT(ac,"Anti Self Guard","Gd")

    local cfg=card(pages["AP"],"Debug")
    addT(cfg,"Debug + Trace Log","Dbg")

    local min=false
    closeB.MouseButton1Click:Connect(function()main.Visible=false end)
    minB.MouseButton1Click:Connect(function()min=not min
        main.Size=min and UDim2.new(0,760,0,64)or UDim2.new(0,760,0,580)
        side.Visible=not min ca.Visible=not min end)

    task.spawn(function()
        while S.Run do task.wait(0.3)if not S.Run then break end
            fpsP.Text=string.format("FPS %.0f",S.FPS)
            cacheP.Text=string.format("CACHE %d",#APB.Anims)
            local cd=getCD()local rem=math.max(0,(S.LP+cd)-now())
            if rem>0.01 then cdP.Text=string.format("CD %.2fs",rem)else cdP.Text="CD READY"end
            fSt.Text=string.format("Game: %s\nCache: %d\nTarget: %s\nCD: %.2fs\nPing: %.0fms\nFbd: %s",
                GN,#APB.Anims,S.Lk and S.Lk.Name or"none",rem,pingD()*2000,tostring(C.Fbd))end end)
    
    local sc=Instance.new("UIScale",main)sc.Scale=0
    T:Create(sc,TweenInfo.new(0.4,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Scale=1}):Play()
    task.delay(1.2,function()if sc and sc.Parent then sc.Scale=1 end end)
    return sg end

local gui=buildGUI()

table.insert(S.Conns,U.InputBegan:Connect(function(inp,gp)if gp then return end
    if inp.KeyCode==Enum.KeyCode.RightShift then
        if S.Main then S.Main.Visible=not S.Main.Visible end
    elseif inp.KeyCode==Enum.KeyCode.L then
        local n=nearL(C.PD*2)if n then S.Lk=(S.Lk==n)and nil or n notify(S.Lk and("Locked: "..n.Name)or"Unlocked.")end
    elseif inp.KeyCode==Enum.KeyCode.K then
        local t=now()local cd=getCD()local since=t-S.LP
        print(string.format("[Sakura] %s | Game: %s (%d) | CD: %.2fs | Since: %.2fs | Ping: %.0fms",
            GN,game.Name,game.PlaceId,cd,since,pingD()*2000))
        print(string.format("[Sakura] Hooks: CE=%s TH=%s | Fbd=%s DCOn=%s",tostring(CEH),tostring(THH),tostring(C.Fbd),tostring(C.DCOn)))end end))

local function cleanup()S.Run=false
    for _,c in ipairs(S.Conns)do pcall(function()c:Disconnect()end)end
    S.Conns={}
    for _,c in ipairs(APB.Conns)do pcall(function()c:Disconnect()end)end
    APB.Conns={}
    for u in pairs(S.ESP)do rmE(u)end
    if gui then gui:Destroy()end
    if nG then nG:Destroy()end end

apScan()
_G.ProjectSakura={Config=C,State=S,Game=GN,Cleanup=cleanup,Notify=notify,APBreaker=APB,
    FireParry=fireParry,FireDodge=fireDodge,FireFeint=fireFeint,RefreshUnits=refreshU}
notify("Project Sakura v2.3 — "..GN)
print(string.format("[Project Sakura] v2.3 | %s | CD: %.2fs",game.Name,GC))
