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
    hd.Size=UDim2.new(1,0,0,44); hd.BackgroundTransparency=1
    hd.Text=string.format("Multi-game automation hub. Detected: %s. Parry cooldown: %s. Ping comp: %s.", ActiveGame.name, ActiveGame.parryCooldown>0 and (ActiveGame.parryCooldown.."s") or "none", tostring(C.PingComp))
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
    ml.Size=UDim2.new(1,0,0,18); ml.BackgroundTransparency=1; ml.Text="More games coming in future updates."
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
    addToggle(cc,"Ping Compensation","PingComp")
    addToggle(cc,"Hook ClientEffect","UseClientEffect")
    addToggle(cc,"Hook Thrown Projectiles","UseThrown")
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
    addToggle(ec,"Show Ping","ESPShowPing")
    addToggle(ec,"Show Danger Timer","ESPShowDanger")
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

    local min=false
    closeB.MouseButton1Click:Connect(function() main.Visible=false end)
    minB.MouseButton1Click:Connect(function()
        min=not min
        main.Size=min and UDim2.new(0,760,0,64) or UDim2.new(0,760,0,580)
        side.Visible=not min; ca.Visible=not min
    end)

    task.spawn(function()
        while S.Running do
            task.wait(0.3); if not S.Running then break end
            fpsP.Text=string.format("FPS %.0f",S.FPS)
            cacheP.Text=string.format("CACHE %d",#APB.Anims)
            local cd = getParryCooldown()
            local rem = math.max(0, (S.LastParry + cd) - now())
            if rem > 0.01 then cdP.Text = string.format("CD %.2fs", rem) else cdP.Text = "CD READY" end
            fStat.Text = string.format("Game: %s\nCache: %d\nTarget: %s\nParry CD: %.2fs\nPing: %.0fms\nGuard: %s",
                ActiveGame.name, #APB.Anims, S.Locked and S.Locked.Name or "none",
                rem, pingDelay()*2000, C.AntiSelfGuard and "ON" or "OFF")
        end
    end)
    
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
        local t = now()
        local cd = getParryCooldown()
        local since = t - S.LastParry
        print(string.format("[Sakura] Game: %s | PlaceId: %d | Detected: %s (CD %.2fs)", game.Name, game.PlaceId, ActiveGame.name, ActiveGame.parryCooldown or 0))
        print(string.format("[Sakura] Last parry: %.2fs ago | CD remaining: %.2fs | Ping: %.0fms", since, math.max(0, cd - since), pingDelay()*2000))
        print(string.format("[Sakura] Hooks: ClientEffect=%s Thrown=%s", tostring(ClientEffectHooked), tostring(ThrownHooked)))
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

-- ============================================================
-- INIT
-- ============================================================
setupClientEffect()
setupThrown()
APB.init()
_G.ProjectSakura = { Config=C, State=S, Game=ActiveGame, GameId=ActiveGameId, Cleanup=cleanup, Notify=notify, APBreaker=APB, FireParry=fireParryTap, FireDodge=fireDodge, FireFaint=fireFaint, RefreshUnits=refreshUnits, GetParryCooldown=getParryCooldown }
notify(string.format("Sakura v%s loaded — %s", VERSION, ActiveGame.name))
print(string.format("[Project Sakura] v%s | Game: %s (ID: %d) | Parry CD: %.2fs", VERSION, game.Name, game.PlaceId, ActiveGame.parryCooldown or 0))
