-- Project Sakura v2.0 — Multi-Game Hub (Pixel Grounds Edition)
-- Auto game detection, parry cooldown enforcement, katana slice intro, fixed button clicks
-- ESP: left vertical HP bar green->yellow->red + overhead Name / Lv / HP

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local Http = game:GetService("HttpService")
local RepStorage = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local PGui = LP:WaitForChild("PlayerGui")

-- ============================================================
-- GAME DETECTION
-- ============================================================
local GAME_PROFILES = {
    pixelgrounds = {
        name = "Pixel Grounds",
        parryCooldown = 1.1,
        match = function()
            local n = game.Name:lower()
            if n:find("pixel") and n:find("ground") then return true end
            return false
        end,
    },
    linkstart = {
        name = "Link Start",
        parryCooldown = 0,
        match = function()
            local n = game.Name:lower()
            return n:find("link") and n:find("start")
        end,
    },
    deepwoken = {
        name = "Deepwoken",
        parryCooldown = 0,
        match = function()
            local n = game.Name:lower()
            return n:find("deepwoken")
        end,
    },
}

local ActiveGameId, ActiveGame = "generic", { name = "Generic", parryCooldown = 0 }
for id, profile in pairs(GAME_PROFILES) do
    if profile.match and profile.match() then
        ActiveGameId, ActiveGame = id, profile
        break
    end
end

-- ============================================================
-- CONFIG
-- ============================================================
local C = {
    BgId = "rbxassetid://121138830524518", BgTr = 0.30,
    Acc = Color3.fromRGB(255, 132, 168), Acc2 = Color3.fromRGB(190, 120, 255),
    ParryEnabled = false, ParryKey = Enum.KeyCode.F, ParryDistance = 30,
    ParryHitRatio = 0.65, ParryLeadTime = 0.08, ParryTapTime = 0.035,
    ParryFallback = 0.34, ParryDebounce = 0.035, ParryAggressive = false,
    FaintEnabled = false, FaintBtn = Enum.UserInputType.MouseButton2, FaintDelay = 0.12,
    DodgeEnabled = false, DodgeKey = Enum.KeyCode.Q, DodgeThreshold = 0.28,
    DodgeCooldown = 0.55, DodgeSpeed = 40,
    DodgeCancelEnabled = false, DodgeCancelKey = Enum.KeyCode.Q, DodgeCancelWindow = 0.15,
    ESPEnabled = true, ESPShowName = true, ESPShowLvl = true, ESPShowHP = true,
    ESPShowDist = true, ESPMaxDistance = 300, ESPColor = Color3.fromRGB(255,255,255),
    APMode = "Anim", APBreakerEnabled = false, APBreakerInterval = 0.06, APBreakerKey = Enum.KeyCode.G,
    APNukeEnabled = false, APNukeBurst = 6, APNukeInterval = 0.025, APNukeCycle = 0.8,
    APDistance = 35, FakeAnimWeight = 0.05, FakeAnimMinHold = 0.35, FakeAnimMaxHold = 1.5,
    AntiSelfGuard = true, Debug = false, SafeMode = true, AutoSave = true,
    IntroAnim = true,
}
local D = {}
for k,v in pairs(C) do D[k]=v end

local S = {
    Char=nil, HRP=nil, Hum=nil, Anim=nil, LastParry=0, LastDodge=0, LastFaint=0,
    LastAPBreak=0, LastNukeCycle=0, InCount=0, InStart=0, ESP={}, Conns={}, Running=true,
    FPS=60, Frames=0, Locked=nil, GUI=nil, Main=nil, KeyDown=false,
}
local Units = { list={}, lastScan=0 }
local Obs, Tracks, AttrActive = {}, {}, {}
local CFG_FILE = "project_sakura_config.json"
local VERSION = "2.0"

local GAMES_DISPLAY = {
    {"Link Start", ActiveGameId == "linkstart" and "Detected" or "Supported"},
    {"Pixel Grounds", ActiveGameId == "pixelgrounds" and "Detected • 1.1s CD" or "Supported • 1.1s CD"},
    {"Deepwoken", "Timing compatible"},
}
local NOTES = {
    "v2.0 — Auto game detection (Pixel Grounds 1.1s parry CD)",
    "v2.0 — Katana slice intro animation",
    "v2.0 — Fixed GUI button clicks",
    "v2.0 — Press K to print parry cooldown status",
    "v2.0 — Parry cooldown indicator in session panel",
    "v1.9 — Home tab, player parry fix, ESP HP bars",
    "v1.8 — Right-click feint, hit-timed parry",
}

local function log(...) if C.Debug then warn("[Sakura]", ...) end end
local function now() return tick() end
local function getParryCooldown()
    return math.max(ActiveGame.parryCooldown or 0, C.ParryDebounce)
end

-- ============================================================
-- CHARACTER
-- ============================================================
local function bindChar(ch)
    S.Char = ch
    S.HRP = ch:WaitForChild("HumanoidRootPart", 5)
    S.Hum = ch:WaitForChild("Humanoid", 5)
    S.Anim = S.Hum and S.Hum:FindFirstChildOfClass("Animator")
    if S.Hum and not S.Anim then
        S.Anim = Instance.new("Animator"); S.Anim.Parent = S.Hum
    end
end
if LP.Character then bindChar(LP.Character) end
LP.CharacterAdded:Connect(function(ch)
    bindChar(ch)
    Units.list[ch] = nil; Tracks[ch] = nil
    if Obs[ch] then pcall(function() Obs[ch]:Disconnect() end); Obs[ch] = nil end
end)

local function getLocalAnim()
    if S.Anim and S.Anim.Parent then return S.Anim end
    local ch = LP.Character; if not ch then return nil end
    local h = ch:FindFirstChildOfClass("Humanoid"); if not h then return nil end
    S.Hum = h; S.Anim = h:FindFirstChildOfClass("Animator")
    if not S.Anim then S.Anim = Instance.new("Animator"); S.Anim.Parent = h end
    return S.Anim
end

-- ============================================================
-- PERSISTENCE
-- ============================================================
local function saveCfg()
    if not C.AutoSave or not writefile then return end
    pcall(function()
        local o = {}
        for k,v in pairs(C) do
            if type(v)=="EnumItem" then o[k]={__e=true,t=v.EnumType.Name,n=v.Name}
            elseif type(v)=="Color3" then o[k]={__c=true,r=v.R,g=v.G,b=v.B}
            elseif type(v)~="Instance" and type(v)~="table" and type(v)~="function" then o[k]=v end
        end
        writefile(CFG_FILE, Http:JSONEncode(o))
    end)
end
local function loadCfg()
    if not isfile or not readfile or not isfile(CFG_FILE) then return end
    local ok, d = pcall(function() return Http:JSONDecode(readfile(CFG_FILE)) end)
    if not ok or type(d)~="table" then return end
    for k,v in pairs(d) do
        if type(v)=="table" and v.__e then local e=Enum[v.t]; if e then C[k]=e[v.n] end
        elseif type(v)=="table" and v.__c then C[k]=Color3.new(v.r,v.g,v.b)
        elseif D[k]~=nil and type(D[k])~="EnumItem" and type(D[k])~="Color3" then C[k]=v end
    end
    if C.APBreakerKey==C.ParryKey or C.APBreakerKey==C.DodgeKey or C.APBreakerKey==C.DodgeCancelKey then
        if C.APMode=="Key" or C.APMode=="Hybrid" then C.APMode="Anim" end
    end
end
loadCfg()

-- ============================================================
-- INPUT
-- ============================================================
local function canInput()
    local t=now()
    if t-S.InStart>1 then S.InStart=t; S.InCount=0 end
    if C.SafeMode and S.InCount>30 then return false end
    S.InCount+=1; return true
end
local function sendKey(key, hold)
    if not canInput() then return false end
    if VirtualInputManager then
        VirtualInputManager:SendKeyEvent(true, key, false, game)
        task.delay(hold or 0.01, function() pcall(function() VirtualInputManager:SendKeyEvent(false, key, false, game) end) end)
        return true
    end
    if keytap then keytap(key.Name); return true end
    return false
end
local function mouseNum(it)
    if it==Enum.UserInputType.MouseButton1 then return 1 end
    if it==Enum.UserInputType.MouseButton2 then return 2 end
    if it==Enum.UserInputType.MouseButton3 then return 3 end
    return 2
end
local function sendMouse(it, hold)
    if not canInput() then return false end
    local n = mouseNum(it)
    if VirtualInputManager then
        local ok = pcall(function() VirtualInputManager:SendMouseButtonEvent(0,0,n,true,game,0) end)
        if not ok then return false end
        task.delay(hold or 0.03, function() pcall(function() VirtualInputManager:SendMouseButtonEvent(0,0,n,false,game,0) end) end)
        return true
    end
    if n==2 and mouse2click then mouse2click(); return true end
    if n==1 and mouse1click then mouse1click(); return true end
    return false
end
local function apKeyDangerous()
    return C.APBreakerKey==C.ParryKey or C.APBreakerKey==C.DodgeKey or C.APBreakerKey==C.DodgeCancelKey
end

local function fireParryTap()
    local t=now()
    local cd = getParryCooldown()
    if t-S.LastParry < cd then return false end
    if S.KeyDown or not canInput() then return false end
    S.LastParry=t; S.KeyDown=true
    local hold=math.clamp(C.ParryTapTime,0.02,0.09)
    if VirtualInputManager then
        VirtualInputManager:SendKeyEvent(true,C.ParryKey,false,game)
        task.delay(hold,function()
            pcall(function() VirtualInputManager:SendKeyEvent(false,C.ParryKey,false,game) end)
            S.KeyDown=false
        end)
    elseif keytap then
        keytap(C.ParryKey.Name); S.KeyDown=false
    else
        S.KeyDown=false; return false
    end
    log("parry")
    return true
end

-- ============================================================
-- ATTACK DETECTION (priority + distance + one-per-unit)
-- ============================================================
local EXCL = {
    "roll","cancel","crouch","slide","freefall","jump","land","idle","walk","run","sprint",
    "swim","climb","emote","gesture","dodge","waterdash","flip","equip","unequip","spawn",
    "respawn","block","parry","feint","guard","shield","stance","hitreact","flinch","stun",
    "death","die","fall","getup","sit","sleep","wave","point","cheer","laugh",
}
local ATK_PAT = {
    "deathblow","telegraph","attack","slash","swing","heavy","crit","critical","m1",
    "combo","strike","punch","kick","skill","ability","mantra","stab","shoot","cast",
}
local function excluded(n)
    n=(n or ""):lower()
    for _,p in ipairs(EXCL) do if n:find(p,1,true) then return true end end
    return false
end
local function isAtkName(n)
    if excluded(n) then return false end
    n=(n or ""):lower()
    for _,p in ipairs(ATK_PAT) do if n:find(p,1,true) then return true end end
    return false
end
local function isLocal(m)
    if not m then return true end
    if m==S.Char or m==LP.Character then return true end
    local ch=LP.Character
    return ch and (m==ch or m:IsDescendantOf(ch))
end

local function regTrack(model, track, name, elapsed)
    if isLocal(model) then return end
    local by = Tracks[model]
    if by then
        for _, info in pairs(by) do
            if not info.done then return end
        end
    end
    local len=0; pcall(function() len=track.Length end)
    local spd=1; pcall(function() spd=track.Speed or 1 end)
    if not spd or spd<=0.05 then spd=1 end
    local dur = (len and len>0.04) and (len/spd) or C.ParryFallback
    local rem = dur*C.ParryHitRatio - (elapsed or 0)
    if rem < -0.25 then return end
    local hitAt = now()+rem
    if not by then by={}; Tracks[model]=by end
    by[track]={hitAt=hitAt,done=false,name=name,created=now(),track=track}
    log("attack",model.Name,name,string.format("%.2fs",rem))
end

local function observe(model, hum)
    if isLocal(model) or Obs[model] then return end
    local anim = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
    if not anim then return end
    local function handle(tr, elapsed)
        if not tr then return end
        local a=tr.Animation
        local name=(a and a.Name) or tr.Name or ""
        if name=="" then return end
        if excluded(name) then return end
        local prio=nil; pcall(function() prio=tr.Priority end)
        if not prio or prio<Enum.AnimationPriority.Action then return end
        if S.HRP and S.HRP.Parent then
            local root=model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
            if root and (root.Position-S.HRP.Position).Magnitude>C.ParryDistance then return end
        end
        local plr=Players:GetPlayerFromCharacter(model)
        if not plr and not isAtkName(name) then return end
        regTrack(model,tr,name,elapsed or 0)
    end
    Obs[model] = anim.AnimationPlayed:Connect(function(tr) handle(tr,0) end)
    pcall(function()
        for _,tr in ipairs(anim:GetPlayingAnimationTracks()) do
            local tp=0; pcall(function() tp=tr.TimePosition or 0 end)
            handle(tr,tp)
        end
    end)
end

local function scanRec(cont, out, depth)
    if depth>8 then return end
    for _,ch in ipairs(cont:GetChildren()) do
        if isLocal(ch) then continue end
        if ch:IsA("Model") then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then out[ch]=h else scanRec(ch,out,depth+1) end
        elseif ch:IsA("Folder") then scanRec(ch,out,depth+1) end
    end
end

local function refreshUnits()
    local f={}
    for _,p in ipairs(Players:GetPlayers()) do
        local ch=p.Character
        if ch and not isLocal(ch) then
            local h=ch:FindFirstChildOfClass("Humanoid")
            if h then f[ch]=h end
        end
    end
    scanRec(Workspace,f,0)
    for m,h in pairs(f) do
        if isLocal(m) or not h.Parent or h.Health<=0 then f[m]=nil else observe(m,h) end
    end
    Units.list=f; Units.lastScan=now()
    for m in pairs(Tracks) do if not f[m] then Tracks[m]=nil end end
    for m in pairs(AttrActive) do if not f[m] then AttrActive[m]=nil end end
end
refreshUnits()

local function attachPlr(p)
    if p==LP then return end
    if p.Character then
        local h=p.Character:FindFirstChildOfClass("Humanoid")
        if h then observe(p.Character,h) end
    end
    p.CharacterAdded:Connect(function(ch)
        local h=ch:WaitForChild("Humanoid",5)
        if h then observe(ch,h); Units.list[ch]=h end
    end)
end
for _,p in ipairs(Players:GetPlayers()) do attachPlr(p) end
Players.PlayerAdded:Connect(attachPlr)

local function hasAttr(u)
    if not u or not u.Parent or isLocal(u) then return false end
    if u:GetAttribute("Deathblow")==true or u:GetAttribute("Telegraph")==true
        or u:GetAttribute("Parryable")==true or u:GetAttribute("Attacking")==true then return true end
    local hl=u:FindFirstChildOfClass("Highlight")
    if hl and hl.FillColor then
        local c=hl.FillColor
        if c.R>0.35 and c.B>0.35 and c.G<0.40 then return true end
    end
    return false
end

local function hasPending(u)
    local by=Tracks[u]; if not by then return false end
    for _,info in pairs(by) do
        if not info.done and (info.hitAt-now())>-0.2 then return true end
    end
    return false
end

local function findTarget(maxD)
    if not S.HRP or not S.HRP.Parent then return nil end
    local md=maxD or C.ParryDistance
    if S.Locked and S.Locked.Parent and not isLocal(S.Locked) then
        local r=S.Locked:FindFirstChild("HumanoidRootPart") or S.Locked:FindFirstChild("Head")
        if r and (r.Position-S.HRP.Position).Magnitude<=md*2 then return S.Locked end
        S.Locked=nil
    end
    local best,bd=nil,md
    for u in pairs(Units.list) do
        if u.Parent and not isLocal(u) then
            local h=u:FindFirstChildOfClass("Humanoid")
            if h and h.Health>0 then
                local r=u:FindFirstChild("HumanoidRootPart") or u:FindFirstChild("Head")
                if r then
                    local d=(r.Position-S.HRP.Position).Magnitude
                    if d<=bd and (C.ParryAggressive or hasAttr(u) or hasPending(u)) then best,bd=u,d end
                end
            end
        end
    end
    return best
end

local function nearestLiving(maxD)
    if not S.HRP or not S.HRP.Parent then return nil end
    local best,bd=nil,maxD
    for u in pairs(Units.list) do
        if u.Parent and not isLocal(u) then
            local h=u:FindFirstChildOfClass("Humanoid")
            if h and h.Health>0 then
                local r=u:FindFirstChild("HumanoidRootPart") or u:FindFirstChild("Head")
                if r then
                    local d=(r.Position-S.HRP.Position).Magnitude
                    if d<=bd then best,bd=u,d end
                end
            end
        end
    end
    return best
end

local function procTracks(t)
    if not S.HRP or not S.HRP.Parent then return end
    for u,by in pairs(Tracks) do
        if not u.Parent or isLocal(u) then Tracks[u]=nil
        else
            local h=u:FindFirstChildOfClass("Humanoid")
            if not h or h.Health<=0 then Tracks[u]=nil
            else
                local r=u:FindFirstChild("HumanoidRootPart") or u:FindFirstChild("Head")
                local inR = r and (r.Position-S.HRP.Position).Magnitude<=C.ParryDistance
                if inR then
                    for tr,info in pairs(by) do
                        if t-info.created>3.0 then by[tr]=nil
                        elseif not info.done then
                            local rem=info.hitAt-t
                            if rem<-0.16 then info.done=true
                            elseif rem<=C.ParryLeadTime and fireParryTap() then info.done=true end
                        end
                    end
                end
            end
        end
    end
end

local function procAttrs(t)
    if not S.HRP or not S.HRP.Parent then return end
    for u,h in pairs(Units.list) do
        if u.Parent and not isLocal(u) and h.Health>0 then
            local r=u:FindFirstChild("HumanoidRootPart") or u:FindFirstChild("Head")
            local inR = r and (r.Position-S.HRP.Position).Magnitude<=C.ParryDistance
            local active = inR and hasAttr(u)
            if active then
                if not AttrActive[u] then AttrActive[u]=true; fireParryTap() end
            else AttrActive[u]=false end
        else AttrActive[u]=nil end
    end
end

local function fireDodge()
    local t=now()
    if t-S.LastDodge<C.DodgeCooldown then return end
    S.LastDodge=t; sendKey(C.DodgeKey,0.01)
end

local function fireFaint()
    local t=now()
    if t-S.LastFaint<0.45 then return end
    S.LastFaint=t
    sendMouse(C.FaintBtn,0.03)
    task.delay(C.FaintDelay,function() fireParryTap() end)
end

-- ============================================================
-- AP BREAKER
-- ============================================================
local APB = { Anims={}, Seen={}, Tracks={}, Obs={}, Folder=nil, Cursor=0, Conns={} }
local AP_EX = {"roll","cancel","crouch","slide","freefall","jump","land","idle","walk","run","sprint","swim","climb","emote","gesture","dodge","waterdash","flip","equip","unequip","spawn","respawn"}
local function apEx(n)
    n=(n or ""):lower()
    for _,p in ipairs(AP_EX) do if n:find(p,1,true) then return true end end
    return false
end
local function apReg(a)
    if typeof(a)~="Instance" or not a:IsA("Animation") then return end
    local id=a.AnimationId; if not id or id=="" or apEx(a.Name) then return end
    if APB.Seen[id] then return end
    APB.Seen[id]=true; table.insert(APB.Anims,{id=id,name=a.Name})
end
local function apObs(anim)
    if not anim or APB.Obs[anim] then return end
    APB.Obs[anim]=true
    table.insert(APB.Conns, anim.AnimationPlayed:Connect(function(tr)
        local a=tr and tr.Animation; if a then apReg(a) end
    end))
end
local function apScan()
    for _,d in ipairs(RepStorage:GetDescendants()) do if d:IsA("Animation") then apReg(d) end end
    for _,p in ipairs(Players:GetPlayers()) do
        local ch=p.Character
        if ch and not isLocal(ch) then
            for _,d in ipairs(ch:GetDescendants()) do if d:IsA("Animation") then apReg(d) end end
            local h=ch:FindFirstChildOfClass("Humanoid")
            local an=h and (h:FindFirstChildOfClass("Animator") or h:FindFirstChildWhichIsA("Animator"))
            if an then apObs(an) end
        end
    end
    for u,h in pairs(Units.list) do
        if not isLocal(u) then
            local an=h:FindFirstChildOfClass("Animator") or h:FindFirstChildWhichIsA("Animator")
            if an then
                apObs(an)
                local ok,trs=pcall(function() return an:GetPlayingAnimationTracks() end)
                if ok and trs then for _,tr in ipairs(trs) do if tr.Animation then apReg(tr.Animation) end end end
            end
        end
    end
end
local function apLoad(anim, data)
    local by=APB.Tracks[anim]; if not by then by={}; APB.Tracks[anim]=by end
    if by[data.id] then return by[data.id] end
    if not APB.Folder or not APB.Folder.Parent then
        APB.Folder=Instance.new("Folder"); APB.Folder.Name="SakuraFakeAnims"; APB.Folder.Parent=RepStorage
    end
    local a=Instance.new("Animation"); a.AnimationId=data.id; a.Name=data.name; a.Parent=APB.Folder
    local ok,tr=pcall(function() return anim:LoadAnimation(a) end)
    if not ok or not tr then return nil end
    by[data.id]=tr; return tr
end
function APB.playFake()
    local an=getLocalAnim(); if not an then return false end
    if #APB.Anims==0 then apScan(); if #APB.Anims==0 then return false end end
    APB.Cursor+=1; if APB.Cursor>#APB.Anims then APB.Cursor=1 end
    local data=APB.Anims[APB.Cursor]
    local tr=apLoad(an,data); if not tr then return false end
    pcall(function()
        tr.Priority=Enum.AnimationPriority.Action4; tr.Looped=false
        tr:Play(0.01,C.FakeAnimWeight,1)
    end)
    local hold=C.FakeAnimMinHold
    local ok,l=pcall(function() return tr.Length end)
    if ok and type(l)=="number" and l>0 then hold=math.clamp(l,C.FakeAnimMinHold,C.FakeAnimMaxHold) end
    task.delay(hold,function() if tr and tr.IsPlaying then pcall(function() tr:Stop(0) end) end end)
    return true
end
function APB.init()
    apScan()
    task.spawn(function()
        while S.Running do
            task.wait(6); if not S.Running then break end; apScan()
        end
    end)
end
function APB.destroy()
    for _,c in ipairs(APB.Conns) do pcall(function() c:Disconnect() end) end
    APB.Conns={}
end
local function sendAPKey()
    if C.AntiSelfGuard and apKeyDangerous() then return false end
    return sendKey(C.APBreakerKey,0.008)
end
local function runAPB(t)
    if not C.APBreakerEnabled or t-S.LastAPBreak<C.APBreakerInterval or not nearestLiving(C.APDistance) then return end
    S.LastAPBreak=t
    if C.APMode=="Anim" or C.APMode=="Hybrid" then APB.playFake() end
    if C.APMode=="Key" or C.APMode=="Hybrid" then sendAPKey() end
end
local function runNuke(t)
    if not C.APNukeEnabled or t-S.LastNukeCycle<C.APNukeCycle or not nearestLiving(C.APDistance) then return end
    S.LastNukeCycle=t
    task.spawn(function()
        for _=1,C.APNukeBurst do
            if not C.APNukeEnabled or not nearestLiving(C.APDistance) then break end
            if C.APMode=="Anim" or C.APMode=="Hybrid" then APB.playFake() end
            if C.APMode=="Key" or C.APMode=="Hybrid" then sendAPKey() end
            task.wait(C.APNukeInterval)
        end
    end)
end

-- ============================================================
-- ESP
-- ============================================================
local function hpCol(p) return Color3.fromHSV(math.clamp(p,0,1)*0.33,1,1) end
local function mkESP(u)
    local h=u:FindFirstChildOfClass("Humanoid")
    local head=u:FindFirstChild("Head") or u:FindFirstChild("HumanoidRootPart")
    if not h or not head then return end
    local bb=Instance.new("BillboardGui")
    bb.Size=UDim2.new(0,150,0,68); bb.StudsOffset=Vector3.new(0,3.2,0)
    bb.AlwaysOnTop=true; bb.Adornee=head; bb.Parent=head

    local barBg=Instance.new("Frame")
    barBg.Size=UDim2.new(0,7,0,46); barBg.Position=UDim2.new(0,2,0.5,-23)
    barBg.BackgroundColor3=Color3.fromRGB(24,22,30); barBg.BackgroundTransparency=0.2
    barBg.BorderSizePixel=0; barBg.Parent=bb
    Instance.new("UICorner",barBg).CornerRadius=UDim.new(0,2)
    local st=Instance.new("UIStroke",barBg); st.Color=Color3.new(1,1,1); st.Transparency=0.55

    local fill=Instance.new("Frame")
    fill.AnchorPoint=Vector2.new(0,1); fill.Position=UDim2.new(0,0,1,0)
    fill.Size=UDim2.new(1,0,1,0); fill.BackgroundColor3=Color3.fromRGB(0,255,0)
    fill.BorderSizePixel=0; fill.Parent=barBg
    Instance.new("UICorner",fill).CornerRadius=UDim.new(0,2)

    local info=Instance.new("Frame")
    info.Size=UDim2.new(1,-20,1,-8); info.Position=UDim2.new(0,14,0,4)
    info.BackgroundTransparency=1; info.Parent=bb

    local function lbl(y,hh,font)
        local l=Instance.new("TextLabel")
        l.Size=UDim2.new(1,0,0,hh); l.Position=UDim2.new(0,0,0,y)
        l.BackgroundTransparency=1; l.TextStrokeTransparency=0.55
        l.TextScaled=true; l.Font=font; l.Parent=info; return l
    end
    local nL=lbl(0,18,Enum.Font.GothamBold); nL.TextColor3=C.ESPColor
    local lL=lbl(18,16,Enum.Font.GothamMedium); lL.TextColor3=Color3.fromRGB(255,220,230)
    local hL=lbl(34,18,Enum.Font.GothamMedium); hL.TextColor3=Color3.new(1,1,1)

    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(1,0,1,0); btn.BackgroundTransparency=1; btn.Text=""; btn.Parent=bb
    btn.MouseButton1Click:Connect(function()
        if not isLocal(u) then S.Locked=(S.Locked==u) and nil or u end
    end)
    return {bb=bb,fill=fill,nL=nL,lL=lL,hL=hL,u=u}
end
local function updESP(e)
    local u=e.u; if not u or not u.Parent or isLocal(u) then return end
    local h=u:FindFirstChildOfClass("Humanoid"); if not h then return end
    local pct=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
    e.fill.Size=UDim2.new(1,0,pct,0); e.fill.BackgroundColor3=hpCol(pct)
    local p=Players:GetPlayerFromCharacter(u)
    local nm=u.Name
    if p and p.DisplayName and p.DisplayName~="" then nm=p.DisplayName end
    e.nL.Text=C.ESPShowName and nm or ""; e.nL.Visible=C.ESPShowName
    local lv=u:GetAttribute("Level") or u:GetAttribute("Lvl") or "?"
    e.lL.Text=C.ESPShowLvl and ("Lv. "..tostring(lv)) or ""; e.lL.Visible=C.ESPShowLvl
    if C.ESPShowHP then
        e.hL.Text=string.format("%d / %d",math.ceil(h.Health),math.ceil(h.MaxHealth))
        e.hL.TextColor3=hpCol(pct)
    else e.hL.Text="" end
    e.hL.Visible=C.ESPShowHP
end
local function rmESP(u)
    local e=S.ESP[u]; if not e then return end
    if e.bb then e.bb:Destroy() end; S.ESP[u]=nil
end
local function refreshESP()
    if not C.ESPEnabled then for u in pairs(S.ESP) do rmESP(u) end return end
    for u in pairs(S.ESP) do if not u.Parent or isLocal(u) then rmESP(u) end end
    if not S.HRP then return end
    for u in pairs(Units.list) do
        if u.Parent and not isLocal(u) then
            local h=u:FindFirstChildOfClass("Humanoid")
            if h and h.Health>0 then
                local r=u:FindFirstChild("HumanoidRootPart") or u:FindFirstChild("Head")
                if r then
                    local d=(r.Position-S.HRP.Position).Magnitude
                    if d>C.ESPMaxDistance then if S.ESP[u] then rmESP(u) end
                    elseif not S.ESP[u] then S.ESP[u]=mkESP(u)
                    else updESP(S.ESP[u]) end
                end
            elseif S.ESP[u] then rmESP(u) end
        end
    end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
table.insert(S.Conns, RunService.Heartbeat:Connect(function(dt)
    if not S.Running or not S.HRP or not S.HRP.Parent then return end
    if dt and dt>0 then S.FPS=S.FPS*0.9+(1/dt)*0.1 end
    local t=now()
    if t-Units.lastScan>=0.35 then refreshUnits() end
    if C.ParryEnabled then
        procTracks(t); procAttrs(t)
        if C.ParryAggressive then local tg=nearestLiving(C.ParryDistance); if tg then fireParryTap() end end
    end
    if C.FaintEnabled then local tg=findTarget(C.ParryDistance); if tg then fireFaint() end end
    if C.DodgeEnabled then
        local tg=findTarget(C.ParryDistance)
        if tg then
            local r=tg:FindFirstChild("HumanoidRootPart") or tg:FindFirstChild("Head")
            if r and ((r.Position-S.HRP.Position).Magnitude/math.max(C.DodgeSpeed,1))<=C.DodgeThreshold then fireDodge() end
        end
    end
    if C.DodgeCancelEnabled and t-S.LastDodge<C.DodgeCancelWindow then sendKey(C.DodgeCancelKey,0.008) end
    runAPB(t); runNuke(t)
    if C.ESPEnabled then
        S.Frames+=1
        local stride = S.FPS<30 and 4 or (S.FPS<50 and 2 or 1)
        if S.Frames>=stride then S.Frames=0; refreshESP() end
    end
end))

-- ============================================================
-- NOTIFY
-- ============================================================
local nGui
local function notify(txt, dur)
    if not nGui then
        nGui=Instance.new("ScreenGui"); nGui.Name="SakuraToasts"; nGui.ResetOnSpawn=false
        nGui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; nGui.Parent=PGui
    end
    local t=Instance.new("Frame")
    t.Size=UDim2.new(0,300,0,44); t.Position=UDim2.new(1,-320,0,20+#nGui:GetChildren()*50)
    t.BackgroundColor3=Color3.fromRGB(22,16,28); t.BackgroundTransparency=0.08; t.Parent=nGui
    Instance.new("UICorner",t).CornerRadius=UDim.new(0,10)
    local st=Instance.new("UIStroke",t); st.Color=C.Acc; st.Transparency=0.55
    local l=Instance.new("TextLabel")
    l.Size=UDim2.new(1,-20,1,0); l.Position=UDim2.new(0,14,0,0); l.BackgroundTransparency=1
    l.Text=txt; l.TextColor3=Color3.fromRGB(235,230,240); l.Font=Enum.Font.Gotham; l.TextSize=13
    l.TextXAlignment=Enum.TextXAlignment.Left; l.Parent=t
    task.delay(dur or 2.5,function()
        local tw=Tween:Create(t,TweenInfo.new(0.25),{BackgroundTransparency=1}); tw:Play()
        tw.Completed:Connect(function() t:Destroy() end)
    end)
end

-- ============================================================
-- GUI
-- ============================================================
local refs={}
local function corner(p,r) local c=Instance.new("UICorner"); c.CornerRadius=UDim.new(0,r); c.Parent=p; return c end
local function stroke(p,col,tr,th) local s=Instance.new("UIStroke"); s.Color=col; s.Transparency=tr or 0; s.Thickness=th or 1; s.Parent=p; return s end

local function playKatanaIntro(sg, main)
    if not C.IntroAnim then return end
    -- Initial state
    local scale = Instance.new("UIScale")
    scale.Scale = 0
    scale.Parent = main
    
    -- Blade (diagonal sweep)
    local blade = Instance.new("Frame")
    blade.Size = UDim2.new(0, 0, 0, 6)
    blade.Position = UDim2.new(-0.5, 0, 0.5, 0)
    blade.AnchorPoint = Vector2.new(0, 0.5)
    blade.Rotation = 25
    blade.BackgroundColor3 = Color3.fromRGB(255, 240, 250)
    blade.BorderSizePixel = 0
    blade.ZIndex = 1000
    blade.Parent = sg
    
    local glow = Instance.new("Frame")
    glow.Size = UDim2.new(1, 0, 3, 0)
    glow.Position = UDim2.new(0, 0, -1, 0)
    glow.BackgroundColor3 = C.Acc
    glow.BackgroundTransparency = 0.35
    glow.BorderSizePixel = 0
    glow.ZIndex = 999
    glow.Parent = blade
    
    -- Flash
    local flash = Instance.new("Frame")
    flash.Size = UDim2.new(1, 0, 1, 0)
    flash.BackgroundColor3 = Color3.fromRGB(255, 230, 240)
    flash.BackgroundTransparency = 1
    flash.BorderSizePixel = 0
    flash.ZIndex = 998
    flash.Parent = sg
    
    task.spawn(function()
        -- Phase 1: blade sweep
        Tween:Create(blade, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            Size = UDim2.new(2, 0, 0, 6),
        }):Play()
        
        task.wait(0.22)
        
        -- Phase 2: flash
        flash.BackgroundTransparency = 0.1
        Tween:Create(flash, TweenInfo.new(0.2), {
            BackgroundTransparency = 1,
        }):Play()
        
        -- Phase 3: GUI reveal (Back ease = snappy pop)
        Tween:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Scale = 1,
        }):Play()
        
        -- Phase 4: blade fade
        task.wait(0.15)
        Tween:Create(blade, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
        Tween:Create(glow, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
        
        task.wait(0.4)
        blade:Destroy()
        flash:Destroy()
    end)
end

local function buildGUI()
    local sg=Instance.new("ScreenGui")
    sg.Name="ProjectSakura"; sg.ResetOnSpawn=false
    sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; sg.Parent=PGui
    S.GUI=sg
    
    local main=Instance.new("Frame")
    main.Name="Main"
    main.AnchorPoint=Vector2.new(0.5, 0.5)
    main.Position=UDim2.new(0.5, 0, 0.5, 0)
    main.Size=UDim2.new(0, 760, 0, 580)
    main.BackgroundColor3=Color3.fromRGB(15,10,20)
    main.BackgroundTransparency=0.04
    main.BorderSizePixel=0
    main.Parent=sg
    S.Main=main
    corner(main,16); stroke(main,Color3.fromRGB(255,120,160),0.72,1)

    local bg=Instance.new("ImageLabel")
    bg.Size=UDim2.new(1,0,1,0); bg.BackgroundTransparency=1; bg.Image=C.BgId
    bg.ImageTransparency=C.BgTr; bg.ScaleType=Enum.ScaleType.Crop; bg.ZIndex=0; bg.Parent=main
    corner(bg,16)
    
    local ov=Instance.new("Frame")
    ov.Size=UDim2.new(1,0,1,0); ov.BackgroundColor3=Color3.fromRGB(10,6,16)
    ov.BackgroundTransparency=0.3; ov.BorderSizePixel=0; ov.ZIndex=1; ov.Parent=main
    corner(ov,16)

    -- Header
    local hdr=Instance.new("Frame")
    hdr.Size=UDim2.new(1,0,0,64); hdr.BackgroundColor3=Color3.fromRGB(18,12,24)
    hdr.BackgroundTransparency=0.22; hdr.BorderSizePixel=0; hdr.ZIndex=4; hdr.Parent=main

    local ico=Instance.new("Frame")
    ico.Size=UDim2.new(0,38,0,38); ico.Position=UDim2.new(0,18,0.5,-19)
    ico.BackgroundColor3=C.Acc; ico.BorderSizePixel=0; ico.ZIndex=6; ico.Parent=hdr; corner(ico,11)
    local gl=Instance.new("TextLabel")
    gl.Size=UDim2.new(1,0,1,0); gl.BackgroundTransparency=1; gl.Text="桜"
    gl.TextColor3=Color3.fromRGB(26,12,22); gl.Font=Enum.Font.GothamBold; gl.TextSize=20
    gl.ZIndex=7; gl.Parent=ico

    local bT=Instance.new("TextLabel")
    bT.Size=UDim2.new(0,240,0,20); bT.Position=UDim2.new(0,68,0,13); bT.BackgroundTransparency=1
    bT.Text="PROJECT SAKURA"; bT.TextColor3=Color3.fromRGB(255,225,235)
    bT.TextXAlignment=Enum.TextXAlignment.Left; bT.Font=Enum.Font.GothamBold; bT.TextSize=15
    bT.ZIndex=6; bT.Parent=hdr

    local bS=Instance.new("TextLabel")
    bS.Size=UDim2.new(0,340,0,14); bS.Position=UDim2.new(0,68,0,33); bS.BackgroundTransparency=1
    bS.Text=string.format("v%s  •  %s", VERSION, ActiveGame.name)
    bS.TextColor3=Color3.fromRGB(170,150,185)
    bS.TextXAlignment=Enum.TextXAlignment.Left; bS.Font=Enum.Font.Gotham; bS.TextSize=9
    bS.ZIndex=6; bS.Parent=hdr

    -- Stat pills
    local stat=Instance.new("Frame")
    stat.Size=UDim2.new(0,260,0,26); stat.Position=UDim2.new(1,-360,0.5,-13)
    stat.BackgroundTransparency=1; stat.ZIndex=6; stat.Parent=hdr
    local sl=Instance.new("UIListLayout",stat)
    sl.FillDirection=Enum.FillDirection.Horizontal; sl.HorizontalAlignment=Enum.HorizontalAlignment.Right
    sl.VerticalAlignment=Enum.VerticalAlignment.Center; sl.Padding=UDim.new(0,6)
    
    local function pill(txt,col)
        local p=Instance.new("Frame"); p.Size=UDim2.new(0,84,0,24)
        p.BackgroundColor3=Color3.fromRGB(26,18,34); p.BackgroundTransparency=0.15
        p.BorderSizePixel=0; p.ZIndex=1; p.Parent=stat; corner(p,12); stroke(p,col or C.Acc,0.75,1)
        local l=Instance.new("TextLabel"); l.Size=UDim2.new(1,0,1,0); l.BackgroundTransparency=1
        l.Text=txt; l.TextColor3=col or C.Acc; l.Font=Enum.Font.GothamMedium; l.TextSize=10; l.Parent=p
        return l
    end
    local fpsP=pill("FPS 60")
    local cacheP=pill("CACHE 0",C.Acc2)
    local cdP=pill("CD 0.0s",Color3.fromRGB(255,190,120))

    local function wbtn(txt)
        local b=Instance.new("TextButton")
        b.Size=UDim2.new(0,30,0,28)
        b.BackgroundColor3=Color3.fromRGB(30,20,40); b.BackgroundTransparency=0.2
        b.Text=txt; b.TextColor3=Color3.fromRGB(220,200,230); b.Font=Enum.Font.GothamMedium
        b.TextSize=14; b.AutoButtonColor=false; b.ZIndex=7; b.Parent=hdr; corner(b,8)
        stroke(b,Color3.fromRGB(255,180,210),0.8,1)
        b.Active = true
        return b
    end
    local closeB=wbtn("✕"); closeB.Position=UDim2.new(1,-42,0.5,-14)
    local minB=wbtn("—"); minB.Position=UDim2.new(1,-80,0.5,-14)

    -- Drag (only if target is not a button)
    local drag, ds, sp = false, nil, nil
    hdr.InputBegan:Connect(function(inp)
        if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then return end
        local t = inp.Target
        while t and t ~= hdr do
            if t:IsA("GuiButton") then return end
            t = t.Parent
        end
        drag = true; ds = inp.Position; sp = main.Position
        inp.Changed:Connect(function()
            if inp.UserInputState == Enum.UserInputState.End then drag = false end
        end)
    end)
    UIS.InputChanged:Connect(function(inp)
        if drag and (inp.UserInputType==Enum.UserInputType.MouseMovement or inp.UserInputType==Enum.UserInputType.Touch) then
            local d=inp.Position-ds
            main.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
        end
    end)

    -- Sidebar
    local side=Instance.new("Frame")
    side.Size=UDim2.new(0,172,1,-84); side.Position=UDim2.new(0,16,0,74)
    side.BackgroundColor3=Color3.fromRGB(20,14,28); side.BackgroundTransparency=0.22
    side.BorderSizePixel=0; side.ZIndex=4; side.Parent=main; corner(side,12)
    stroke(side,Color3.fromRGB(255,150,185),0.85,1)

    local nav=Instance.new("Frame")
    nav.Size=UDim2.new(1,-16,0,280); nav.Position=UDim2.new(0,8,0,14)
    nav.BackgroundTransparency=1; nav.ZIndex=5; nav.Parent=side
    local nl=Instance.new("UIListLayout",nav)
    nl.FillDirection=Enum.FillDirection.Vertical; nl.Padding=UDim.new(0,6); nl.SortOrder=Enum.SortOrder.LayoutOrder

    local fStat=Instance.new("TextLabel")
    fStat.Size=UDim2.new(1,-16,0,74); fStat.Position=UDim2.new(0,8,1,-84)
    fStat.BackgroundColor3=Color3.fromRGB(28,20,38); fStat.BackgroundTransparency=0.25
    fStat.TextColor3=Color3.fromRGB(190,180,205); fStat.TextXAlignment=Enum.TextXAlignment.Left
    fStat.TextYAlignment=Enum.TextYAlignment.Top; fStat.Font=Enum.Font.Gotham; fStat.TextSize=10
    fStat.ZIndex=5; fStat.Parent=side; corner(fStat,10); stroke(fStat,Color3.fromRGB(255,150,185),0.88,1)
    local fPad = Instance.new("UIPadding", fStat)
    fPad.PaddingLeft = UDim.new(0, 8); fPad.PaddingTop = UDim.new(0, 6)

    -- Content area
    local ca=Instance.new("Frame")
    ca.Size=UDim2.new(1,-208,1,-82); ca.Position=UDim2.new(0,200,0,72)
    ca.BackgroundTransparency=1; ca.ZIndex=4; ca.Parent=main

    local pTitle=Instance.new("TextLabel")
    pTitle.Size=UDim2.new(1,0,0,26); pTitle.BackgroundTransparency=1
    pTitle.Text="Home"; pTitle.TextColor3=Color3.fromRGB(255,230,238)
    pTitle.TextXAlignment=Enum.TextXAlignment.Left; pTitle.Font=Enum.Font.GothamBold
    pTitle.TextSize=19; pTitle.ZIndex=5; pTitle.Parent=ca

    local pSub=Instance.new("TextLabel")
    pSub.Size=UDim2.new(1,0,0,16); pSub.Position=UDim2.new(0,0,0,27); pSub.BackgroundTransparency=1
    pSub.Text="Welcome to Project Sakura"; pSub.TextColor3=Color3.fromRGB(165,150,185)
    pSub.TextXAlignment=Enum.TextXAlignment.Left; pSub.Font=Enum.Font.Gotham; pSub.TextSize=11
    pSub.ZIndex=5; pSub.Parent=ca

    local holder=Instance.new("Frame")
    holder.Size=UDim2.new(1,0,1,-52); holder.Position=UDim2.new(0,0,0,52)
    holder.BackgroundTransparency=1; holder.ZIndex=5; holder.Parent=ca

    local pages={}
    local tabs={"Home","Combat","ESP","AP","Config"}
    local icons={Home="❀",Combat="⚔",ESP="◈",AP="⚡",Config="⚙"}
    local subs={
        Home="Welcome to Project Sakura",
        Combat="Precision parry (respects game cooldown)",
        ESP="Left HP bar + overhead Name/Lv/HP",
        AP="Auto-parry breaker and nuke tools",
        Config="Keybinds and system settings",
    }

    for i,tn in ipairs(tabs) do
        local pg=Instance.new("ScrollingFrame")
        pg.Name=tn; pg.Size=UDim2.new(1,0,1,0); pg.BackgroundTransparency=1; pg.BorderSizePixel=0
        pg.ScrollBarThickness=3; pg.ScrollBarImageColor3=C.Acc; pg.ScrollBarImageTransparency=0.25
        pg.CanvasSize=UDim2.new(0,0,0,0); pg.AutomaticCanvasSize=Enum.AutomaticSize.Y
        pg.Active=true; pg.ScrollingEnabled=true
        pg.Visible=(i==1); pg.ZIndex=5; pg.Parent=holder; pages[tn]=pg
        local pl=Instance.new("UIListLayout",pg)
        pl.FillDirection=Enum.FillDirection.Vertical; pl.Padding=UDim.new(0,10); pl.SortOrder=Enum.SortOrder.LayoutOrder

        local nb=Instance.new("TextButton")
        nb.Size=UDim2.new(1,0,0,40); nb.BackgroundColor3=(i==1) and Color3.fromRGB(48,28,58) or Color3.fromRGB(30,22,42)
        nb.BackgroundTransparency=(i==1) and 0.15 or 0.4; nb.Text=""; nb.AutoButtonColor=false
        nb.LayoutOrder=i; nb.ZIndex=6; nb.Active=true; nb.Parent=nav; corner(nb,9)

        local ind=Instance.new("Frame")
        ind.Size=UDim2.new(0,3,0.6,0); ind.Position=UDim2.new(0,0,0.2,0)
        ind.BackgroundColor3=C.Acc; ind.BorderSizePixel=0; ind.Visible=(i==1); ind.ZIndex=7; ind.Parent=nb
        corner(ind,2)

        local ic=Instance.new("TextLabel")
        ic.Size=UDim2.new(0,24,0,24); ic.Position=UDim2.new(0,12,0.5,-12); ic.BackgroundTransparency=1
        ic.Text=icons[tn] or "•"; ic.TextColor3=(i==1) and C.Acc or Color3.fromRGB(185,170,205)
        ic.Font=Enum.Font.GothamBold; ic.TextSize=15; ic.ZIndex=7; ic.Parent=nb

        local tx=Instance.new("TextLabel")
        tx.Size=UDim2.new(1,-44,1,0); tx.Position=UDim2.new(0,38,0,0); tx.BackgroundTransparency=1
        tx.Text=tn; tx.TextColor3=(i==1) and Color3.fromRGB(255,225,235) or Color3.fromRGB(200,185,215)
        tx.TextXAlignment=Enum.TextXAlignment.Left; tx.Font=(i==1) and Enum.Font.GothamBold or Enum.Font.GothamMedium
        tx.TextSize=13; tx.ZIndex=7; tx.Parent=nb

        nb.MouseButton1Click:Connect(function()
            for nm,p in pairs(pages) do p.Visible=(nm==tn) end
            pTitle.Text=tn; pSub.Text=subs[tn] or ""
            for _,b in ipairs(nav:GetChildren()) do
                if b:IsA("TextButton") then
                    b.BackgroundColor3=Color3.fromRGB(30,22,42); b.BackgroundTransparency=0.4
                    for _,ch in ipairs(b:GetChildren()) do
                        if ch:IsA("Frame") then ch.Visible=false
                        elseif ch:IsA("TextLabel") then
                            if ch.TextSize==15 then ch.TextColor3=Color3.fromRGB(185,170,205)
                            else ch.TextColor3=Color3.fromRGB(200,185,215); ch.Font=Enum.Font.GothamMedium end
                        end
                    end
                end
            end
            nb.BackgroundColor3=Color3.fromRGB(48,28,58); nb.BackgroundTransparency=0.15
            ind.Visible=true; ic.TextColor3=C.Acc; tx.TextColor3=Color3.fromRGB(255,225,235); tx.Font=Enum.Font.GothamBold
        end)
    end

    local function card(pg,title)
        local f=Instance.new("Frame")
        f.Size=UDim2.new(1,-10,0,0); f.AutomaticSize=Enum.AutomaticSize.Y
        f.BackgroundColor3=Color3.fromRGB(22,15,30); f.BackgroundTransparency=0.18
        f.BorderSizePixel=0; f.ZIndex=5; f.Parent=pg; corner(f,12); stroke(f,C.Acc,0.86,1)
        local pad=Instance.new("UIPadding",f)
        pad.PaddingTop=UDim.new(0,10); pad.PaddingBottom=UDim.new(0,12)
        pad.PaddingLeft=UDim.new(0,14); pad.PaddingRight=UDim.new(0,14)
        local lay=Instance.new("UIListLayout",f)
        lay.FillDirection=Enum.FillDirection.Vertical; lay.Padding=UDim.new(0,8); lay.SortOrder=Enum.SortOrder.LayoutOrder
        local tl=Instance.new("TextLabel",f)
        tl.Size=UDim2.new(1,0,0,16); tl.BackgroundTransparency=1
        tl.Text=string.upper(title or ""); tl.TextColor3=C.Acc
        tl.Font=Enum.Font.GothamBold; tl.TextSize=10; tl.TextXAlignment=Enum.TextXAlignment.Left; tl.LayoutOrder=1
        f:SetAttribute("RO",1)
        return f
    end
    local function addRow(f,row)
        local o=(f:GetAttribute("RO") or 1)+1; f:SetAttribute("RO",o); row.LayoutOrder=o; row.Parent=f
    end
    local function addToggle(f,label,key)
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,32); r.BackgroundTransparency=1; addRow(f,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(1,-60,1,0); l.BackgroundTransparency=1
        l.Text=label; l.TextColor3=Color3.fromRGB(232,225,240); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=13
        local b=Instance.new("TextButton",r); b.Size=UDim2.new(0,44,0,22); b.Position=UDim2.new(1,-44,0.5,-11)
        b.BackgroundColor3=C[key] and C.Acc or Color3.fromRGB(52,42,68); b.Text=""; b.AutoButtonColor=false
        b.Active=true; b.ZIndex=5; corner(b,99)
        local k=Instance.new("Frame",b); k.Size=UDim2.new(0,16,0,16)
        k.Position=C[key] and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)
        k.BackgroundColor3=Color3.new(1,1,1); k.BorderSizePixel=0; corner(k,99)
        local function rf()
            b.BackgroundColor3=C[key] and C.Acc or Color3.fromRGB(52,42,68)
            k.Position=C[key] and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)
        end
        table.insert(refs,rf)
        b.MouseButton1Click:Connect(function()
            C[key]=not C[key]; rf(); saveCfg()
            if C.Debug then print("[Sakura] toggle", key, "=", tostring(C[key])) end
        end)
    end
    local function addSlider(f,label,key,mn,mx,st,fmt)
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,48); r.BackgroundTransparency=1; addRow(f,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(0.6,0,0,18); l.BackgroundTransparency=1
        l.Text=label; l.TextColor3=Color3.fromRGB(232,225,240); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=12
        local v=Instance.new("TextLabel",r); v.Size=UDim2.new(0,64,0,20); v.Position=UDim2.new(1,-64,0,-1)
        v.BackgroundColor3=Color3.fromRGB(36,24,48); v.Text=(fmt or tostring)(C[key]); v.TextColor3=C.Acc
        v.Font=Enum.Font.GothamMedium; v.TextSize=11; corner(v,6)
        local tr=Instance.new("Frame",r); tr.Size=UDim2.new(1,0,0,5); tr.Position=UDim2.new(0,0,0,30)
        tr.BackgroundColor3=Color3.fromRGB(52,42,68); tr.BorderSizePixel=0; corner(tr,99)
        local fl=Instance.new("Frame",tr); local pct=(C[key]-mn)/(mx-mn)
        fl.Size=UDim2.new(math.clamp(pct,0,1),0,1,0); fl.BackgroundColor3=C.Acc; fl.BorderSizePixel=0; corner(fl,99)
        local b=Instance.new("TextButton",r); b.Size=UDim2.new(1,0,0,34); b.Position=UDim2.new(0,0,0,14)
        b.BackgroundTransparency=1; b.Text=""; b.ZIndex=6; b.Active=true
        local function rf()
            local rel=math.clamp((C[key]-mn)/(mx-mn),0,1)
            fl.Size=UDim2.new(rel,0,1,0); v.Text=(fmt or tostring)(C[key])
        end
        table.insert(refs,rf)
        local dr=false
        local function upd(x)
            local rel=math.clamp((x-tr.AbsolutePosition.X)/tr.AbsoluteSize.X,0,1)
            local val=mn+(mx-mn)*rel
            if st then val=math.floor(val/st+0.5)*st end
            C[key]=val; rf()
        end
        b.InputBegan:Connect(function(inp)
            if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
                dr=true; upd(inp.Position.X)
            end
        end)
        UIS.InputChanged:Connect(function(inp)
            if dr and (inp.UserInputType==Enum.UserInputType.MouseMovement or inp.UserInputType==Enum.UserInputType.Touch) then upd(inp.Position.X) end
        end)
        UIS.InputEnded:Connect(function(inp)
            if dr and (inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch) then dr=false; saveCfg() end
        end)
    end
    local function addKeybind(f,label,key)
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,32); r.BackgroundTransparency=1; addRow(f,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(1,-140,1,0); l.BackgroundTransparency=1
        l.Text=label; l.TextColor3=Color3.fromRGB(232,225,240); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=13
        local b=Instance.new("TextButton",r); b.Size=UDim2.new(0,130,0,24); b.Position=UDim2.new(1,-130,0.5,-12)
        b.BackgroundColor3=Color3.fromRGB(36,24,48); b.Text=C[key].Name; b.TextColor3=C.Acc
        b.Font=Enum.Font.GothamMedium; b.TextSize=12; b.AutoButtonColor=false; b.Active=true; b.ZIndex=5
        corner(b,6); stroke(b,C.Acc,0.7,1)
        b.MouseButton1Click:Connect(function()
            b.Text="..."
            local cn; cn=UIS.InputBegan:Connect(function(inp,gp)
                if gp then return end
                if inp.UserInputType==Enum.UserInputType.Keyboard then
                    C[key]=inp.KeyCode; b.Text=inp.KeyCode.Name; cn:Disconnect(); saveCfg()
                end
            end)
        end)
    end
    local function addMouse(f,label,key)
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,32); r.BackgroundTransparency=1; addRow(f,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(1,-140,1,0); l.BackgroundTransparency=1
        l.Text=label; l.TextColor3=Color3.fromRGB(232,225,240); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=13
        local b=Instance.new("TextButton",r); b.Size=UDim2.new(0,130,0,24); b.Position=UDim2.new(1,-130,0.5,-12)
        b.BackgroundColor3=Color3.fromRGB(36,24,48); b.Text=C[key].Name; b.TextColor3=C.Acc
        b.Font=Enum.Font.GothamMedium; b.TextSize=12; b.AutoButtonColor=false; b.Active=true; b.ZIndex=5
        corner(b,6); stroke(b,C.Acc,0.7,1)
        b.MouseButton1Click:Connect(function()
            b.Text="..."
            local cn; cn=UIS.InputBegan:Connect(function(inp,gp)
                if gp then return end
                if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.MouseButton2 or inp.UserInputType==Enum.UserInputType.MouseButton3 then
                    C[key]=inp.UserInputType; b.Text=inp.UserInputType.Name; cn:Disconnect(); saveCfg()
                end
            end)
        end)
    end
    local function addCycle(f,label,key,opts)
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,32); r.BackgroundTransparency=1; addRow(f,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(1,-140,1,0); l.BackgroundTransparency=1
        l.Text=label; l.TextColor3=Color3.fromRGB(232,225,240); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=13
        local b=Instance.new("TextButton",r); b.Size=UDim2.new(0,130,0,24); b.Position=UDim2.new(1,-130,0.5,-12)
        b.BackgroundColor3=Color3.fromRGB(36,24,48); b.Text=tostring(C[key]); b.TextColor3=C.Acc
        b.Font=Enum.Font.GothamMedium; b.TextSize=12; b.AutoButtonColor=false; b.Active=true; b.ZIndex=5
        corner(b,6); stroke(b,C.Acc,0.7,1)
        b.MouseButton1Click:Connect(function()
            local idx=table.find(opts,C[key]) or 0; idx=(idx%#opts)+1
            C[key]=opts[idx]; b.Text=tostring(C[key]); saveCfg()
        end)
    end

    -- HOME
    local hc=card(pages["Home"],"Project Sakura")
    local ht=Instance.new("TextLabel",hc)
    ht.Size=UDim2.new(1,0,0,30); ht.BackgroundTransparency=1; ht.Text="PROJECT SAKURA — 桜"
    ht.TextColor3=Color3.fromRGB(255,220,235); ht.TextXAlignment=Enum.TextXAlignment.Left
    ht.Font=Enum.Font.GothamBold; ht.TextSize=20; addRow(hc,ht)
    local hd=Instance.new("TextLabel",hc)
    hd.Size=UDim2.new(1,0,0,42); hd.BackgroundTransparency=1
    hd.Text=string.format("Multi-game automation hub. Detected: %s. Auto-parry respects game cooldown (%s). ESP shows left vertical HP bar + overhead stats.", ActiveGame.name, tostring(ActiveGame.parryCooldown > 0 and ActiveGame.parryCooldown.."s" or "none"))
    hd.TextColor3=Color3.fromRGB(200,190,215); hd.TextXAlignment=Enum.TextXAlignment.Left
    hd.TextYAlignment=Enum.TextYAlignment.Top; hd.TextWrapped=true; hd.Font=Enum.Font.Gotham
    hd.TextSize=12; addRow(hc,hd)

    local gc=card(pages["Home"],"Supported Games")
    for _,g in ipairs(GAMES_DISPLAY) do
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,24); r.BackgroundTransparency=1; addRow(gc,r)
        local n=Instance.new("TextLabel",r); n.Size=UDim2.new(0.6,0,1,0); n.BackgroundTransparency=1
        n.Text="•  "..g[1]; n.TextColor3=Color3.fromRGB(235,225,245); n.TextXAlignment=Enum.TextXAlignment.Left
        n.Font=Enum.Font.GothamMedium; n.TextSize=12
        local s=Instance.new("TextLabel",r); s.Size=UDim2.new(0.4,0,1,0); s.Position=UDim2.new(0.6,0,0,0)
        s.BackgroundTransparency=1; s.Text=g[2]; s.TextColor3=C.Acc2; s.TextXAlignment=Enum.TextXAlignment.Right
        s.Font=Enum.Font.Gotham; s.TextSize=11
    end
    local ml=Instance.new("TextLabel",gc)
    ml.Size=UDim2.new(1,0,0,18); ml.BackgroundTransparency=1; ml.Text="More games coming. Send game name to add support."
    ml.TextColor3=Color3.fromRGB(150,140,170); ml.TextXAlignment=Enum.TextXAlignment.Left
    ml.Font=Enum.Font.Gotham; ml.TextSize=11; addRow(gc,ml)

    local pc=card(pages["Home"],"Patch Notes")
    for _,nt in ipairs(NOTES) do
        local r=Instance.new("Frame"); r.Size=UDim2.new(1,0,0,20); r.BackgroundTransparency=1; addRow(pc,r)
        local l=Instance.new("TextLabel",r); l.Size=UDim2.new(1,0,1,0); l.BackgroundTransparency=1
        l.Text="•  "..nt; l.TextColor3=Color3.fromRGB(220,210,235); l.TextXAlignment=Enum.TextXAlignment.Left
        l.Font=Enum.Font.Gotham; l.TextSize=11
    end

    -- COMBAT
    local cc=card(pages["Combat"],"Auto Parry")
    addToggle(cc,"Auto Parry (players + mobs)","ParryEnabled")
    addToggle(cc,"Aggressive Parry Spam","ParryAggressive")
    addSlider(cc,"Parry Distance","ParryDistance",5,60,1,function(v) return string.format("%.0f",v) end)
    addSlider(cc,"Hit Ratio","ParryHitRatio",0.4,1.0,0.01,function(v) return string.format("%.2f",v) end)
    addSlider(cc,"Lead Time","ParryLeadTime",0,0.25,0.005,function(v) return string.format("%.3fs",v) end)
    addSlider(cc,"Tap Time","ParryTapTime",0.02,0.12,0.005,function(v) return string.format("%.3fs",v) end)
    addSlider(cc,"Debounce","ParryDebounce",0.01,0.2,0.005,function(v) return string.format("%.3fs",v) end)

    local fc=card(pages["Combat"],"Auto Feint")
    addToggle(fc,"Auto Feint -> Parry","FaintEnabled")
    addSlider(fc,"Feint Delay","FaintDelay",0.02,0.5,0.01,function(v) return string.format("%.2fs",v) end)

    local dc=card(pages["Combat"],"Auto Dodge")
    addToggle(dc,"Auto Dodge","DodgeEnabled")
    addSlider(dc,"Dodge Threshold","DodgeThreshold",0.05,1,0.01,function(v) return string.format("%.2fs",v) end)
    addSlider(dc,"Dodge Cooldown","DodgeCooldown",0.1,2,0.05,function(v) return string.format("%.2fs",v) end)
    addToggle(dc,"Auto Dodge Cancel","DodgeCancelEnabled")
    addSlider(dc,"Dodge Cancel Window","DodgeCancelWindow",0.02,0.5,0.01,function(v) return string.format("%.2fs",v) end)

    -- ESP
    local ec=card(pages["ESP"],"ESP")
    addToggle(ec,"ESP Enabled","ESPEnabled")
    addToggle(ec,"Show Name","ESPShowName")
    addToggle(ec,"Show Level","ESPShowLvl")
    addToggle(ec,"Show HP Numbers","ESPShowHP")
    addToggle(ec,"Show Distance","ESPShowDist")
    addSlider(ec,"ESP Max Distance","ESPMaxDistance",50,1000,10,function(v) return string.format("%.0fm",v) end)

    -- AP
    local ac=card(pages["AP"],"Auto-Parry Breaker")
    addCycle(ac,"AP Mode","APMode",{"Anim","Key","Hybrid"})
    addToggle(ac,"AP Breaker","APBreakerEnabled")
    addSlider(ac,"Breaker Interval","APBreakerInterval",0.02,0.5,0.01,function(v) return string.format("%.2fs",v) end)
    addToggle(ac,"AP Nuke (Burst)","APNukeEnabled")
    addSlider(ac,"Nuke Burst","APNukeBurst",1,20,1,function(v) return string.format("%.0f",v) end)
    addSlider(ac,"Nuke Interval","APNukeInterval",0.01,0.2,0.005,function(v) return string.format("%.3fs",v) end)
    addSlider(ac,"Nuke Cycle","APNukeCycle",0.2,3,0.05,function(v) return string.format("%.2fs",v) end)
    addSlider(ac,"AP Distance","APDistance",5,80,1,function(v) return string.format("%.0f",v) end)
    addToggle(ac,"Anti Self-Parry Guard","AntiSelfGuard")

    -- CONFIG
    local kc=card(pages["Config"],"Keybinds")
    addKeybind(kc,"Parry Key (F)","ParryKey")
    addMouse(kc,"Feint Button (RMB)","FaintBtn")
    addKeybind(kc,"Dodge Key (Q)","DodgeKey")
    addKeybind(kc,"AP Breaker Key","APBreakerKey")

    local sc=card(pages["Config"],"System")
    addToggle(sc,"Safe Mode","SafeMode")
    addToggle(sc,"Auto Save Config","AutoSave")
    addToggle(sc,"Debug Logging","Debug")
    addToggle(sc,"Intro Animation","IntroAnim")

    local rr=Instance.new("Frame"); rr.Size=UDim2.new(1,0,0,40); rr.BackgroundTransparency=1; addRow(sc,rr)
    local rb=Instance.new("TextButton",rr)
    rb.Size=UDim2.new(0,170,0,30); rb.Position=UDim2.new(0.5,-85,0.5,-15)
    rb.BackgroundColor3=Color3.fromRGB(120,32,48); rb.Text="RESET CONFIG"; rb.TextColor3=Color3.fromRGB(255,225,230)
    rb.Font=Enum.Font.GothamBold; rb.TextSize=11; rb.AutoButtonColor=false; rb.Active=true; rb.ZIndex=5
    corner(rb,8)
    rb.MouseButton1Click:Connect(function()
        for k,v in pairs(D) do C[k]=v end
        for _,fn in ipairs(refs) do pcall(fn) end
        saveCfg(); notify("Config reset.")
    end)

    -- Window buttons
    local min=false
    closeB.MouseButton1Click:Connect(function() main.Visible=false end)
    minB.MouseButton1Click:Connect(function()
        min=not min
        main.Size=min and UDim2.new(0,760,0,64) or UDim2.new(0,760,0,580)
        side.Visible=not min; ca.Visible=not min
    end)

    -- Live status update
    task.spawn(function()
        while S.Running do
            task.wait(0.3); if not S.Running then break end
            fpsP.Text=string.format("FPS %.0f",S.FPS)
            cacheP.Text=string.format("CACHE %d",#APB.Anims)
            local cd = getParryCooldown()
            local rem = math.max(0, (S.LastParry + cd) - now())
            if rem > 0.01 then
                cdP.Text = string.format("CD %.2fs", rem)
            else
                cdP.Text = "CD READY"
            end
            fStat.Text = string.format("Game: %s\nCache: %d\nTarget: %s\nParry CD: %.2fs\nGuard: %s",
                ActiveGame.name, #APB.Anims,
                S.Locked and S.Locked.Name or "none",
                rem,
                C.AntiSelfGuard and "ON" or "OFF")
        end
    end)
    
    -- Intro animation
    playKatanaIntro(sg, main)
    
    return sg
end

local gui=buildGUI()

-- ============================================================
-- HOTKEYS
-- ============================================================
table.insert(S.Conns, UIS.InputBegan:Connect(function(inp,gp)
    if gp then return end
    if inp.KeyCode==Enum.KeyCode.RightShift then
        if S.Main then S.Main.Visible=not S.Main.Visible end
    elseif inp.KeyCode==Enum.KeyCode.L then
        local n=nearestLiving(C.ParryDistance*2)
        if n then
            S.Locked=(S.Locked==n) and nil or n
            notify(S.Locked and ("Locked: "..n.Name) or "Unlocked.")
        end
    elseif inp.KeyCode==Enum.KeyCode.K then
        -- Debug: parry status
        local t = now()
        local cd = getParryCooldown()
        local since = t - S.LastParry
        local inCD = since < cd
        print(string.format("[Sakura] Game: %s | PlaceId: %d", game.Name, game.PlaceId))
        print(string.format("[Sakura] Detected: %s (parry CD %.2fs)", ActiveGame.name, ActiveGame.parryCooldown or 0))
        print(string.format("[Sakura] Last parry: %.2fs ago | CD remaining: %.2fs | in cooldown: %s",
            since, math.max(0, cd - since), tostring(inCD)))
    end
end))

-- ============================================================
-- CLEANUP
-- ============================================================
local function cleanup()
    S.Running=false
    for _,c in ipairs(S.Conns) do pcall(function() c:Disconnect() end) end
    S.Conns={}; APB.destroy()
    for u in pairs(S.ESP) do rmESP(u) end
    if gui then gui:Destroy() end
    if nGui then nGui:Destroy() end
end

APB.init()
_G.ProjectSakura = { Config=C, State=S, Game=ActiveGame, GameId=ActiveGameId, Cleanup=cleanup, Notify=notify, APBreaker=APB, FireParry=fireParryTap, FireDodge=fireDodge, FireFaint=fireFaint, RefreshUnits=refreshUnits, GetParryCooldown=getParryCooldown }
notify(string.format("Sakura v%s loaded — %s", VERSION, ActiveGame.name))
print(string.format("[Project Sakura] v%s | Game: %s (ID: %d) | Parry CD: %.2fs", VERSION, game.Name, game.PlaceId, ActiveGame.parryCooldown or 0))
