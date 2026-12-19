-- Project Sakura Recon v1
-- Run ALONE — reload the game, don't load other scripts first.
-- Captures: service structure, remotes, folders, attributes, animations, and a live spy.
-- At the end, if writefile is available: sakura_recon.txt in workspace folder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

-- Clean up if Project Sakura was running
if _G.ProjectSakura and _G.ProjectSakura.Cleanup then
    warn("[RECON] Cleaning up running Project Sakura first...")
    pcall(_G.ProjectSakura.Cleanup)
end

local LP = Players.LocalPlayer
local L = {}
local function out(s) table.insert(L, s); print(s) end

out("========== SAKURA RECON v1 ==========")
out("Game: " .. game.Name .. " | PlaceId: " .. game.PlaceId)
out("Time: " .. os.date("%Y-%m-%d %H:%M:%S"))
out("Executor: " .. (function() local ok,n=pcall(getexecutorname) return (ok and n) or "unknown" end)())
out("LocalPlayer: " .. LP.Name .. " (" .. LP.UserId .. ")")
out("")

-- [1] Key paths
out("=== KEY PATHS ===")
local paths = {
    "ReplicatedStorage.Requests",
    "ReplicatedStorage.Requests.ClientEffect",
    "ReplicatedStorage.Requests.ClientEffectDirect",
    "ReplicatedStorage.EffectReplicator",
    "ReplicatedStorage.Modules",
    "ReplicatedStorage.Assets",
    "ReplicatedStorage.Assets.Anims",
    "ReplicatedStorage.Sounds",
    "ReplicatedStorage.Debris",
    "ReplicatedStorage.CharacterHashes",
    "ReplicatedStorage.ClientEffectModules",
    "ReplicatedStorage.MarkerWorkspace",
    "Workspace.Live",
    "Workspace.Thrown",
    "Workspace.NPCs",
    "Workspace.Map",
}
local function resolvePath(path)
    local cur = game
    for part in path:gmatch("[^.]+") do
        cur = (cur == game) and cur:GetService(part) or (cur and cur:FindFirstChild(part))
        if not cur then return nil end
    end
    return cur
end
for _, p in ipairs(paths) do
    local inst = resolvePath(p)
    out(string.format("  %-48s %s", p, inst and inst.ClassName or "MISSING"))
end
out("")

-- [2] shared.GetKey
out("=== shared.GetKey ===")
out("  shared.GetKey = " .. tostring(shared.GetKey))
out("  shared.Lycoris = " .. tostring(shared.Lycoris))
if shared.GetKey then
    local names = {"Block","Unblock","Dodge","StopDodge","LeftClick","RightClick","FeintClick","FeintRelease","ServerSlide","ServerSlideStop","ServerCrouch","Vent","Jump","CriticalClick","OffhandAttack","ServerAirDashCancel","ServerSprint","Parry","Roll","Dash","Feint","Attack","Guard"}
    local found, missing = 0, 0
    for _, n in ipairs(names) do
        local ok, r = pcall(function() return shared.GetKey(n) end)
        if ok and r then
            found = found + 1
            out(string.format("  GetKey('%s') -> %s (%s)", n, r:GetFullName(), r.ClassName))
        else
            missing = missing + 1
        end
    end
    out(string.format("  Found: %d | Missing: %d | Tested: %d", found, missing, #names))
else
    out("  shared.GetKey NOT AVAILABLE")
end
out("")

-- [3] Requests folder full listing
out("=== ReplicatedStorage.Requests ===")
local req = ReplicatedStorage:FindFirstChild("Requests")
if req then
    for _, c in ipairs(req:GetChildren()) do
        out(string.format("  %s (%s)", c.Name, c.ClassName))
        if c:IsA("Folder") then
            for _, c2 in ipairs(c:GetChildren()) do
                out(string.format("    └─ %s (%s)", c2.Name, c2.ClassName))
            end
        end
    end
else
    out("  MISSING")
end
out("")

-- [4] Workspace top-level
out("=== Workspace top-level ===")
for _, c in ipairs(Workspace:GetChildren()) do
    out(string.format("  %-45s %-18s (%d children)", c.Name, c.ClassName, #c:GetChildren()))
end
out("")

-- [5] Humanoid models sample
out("=== HUMANOID MODELS in Workspace (sample 20) ===")
local cnt = 0
for _, d in ipairs(Workspace:GetDescendants()) do
    if d:IsA("Model") then
        local hum = d:FindFirstChildOfClass("Humanoid")
        if hum then
            cnt = cnt + 1
            if cnt <= 20 then
                local plr = Players:GetPlayerFromCharacter(d)
                out(string.format("  [%s] %s | Player=%s", d.Parent and d.Parent.Name or "?", d:GetFullName(), plr and plr.Name or "nil"))
            end
        end
    end
end
out(string.format("  Total humanoid models: %d", cnt))
out("")

-- [6] Attributes
out("=== ATTRIBUTES ===")
local function dumpAttrs(inst, prefix)
    if not inst then return end
    local any = false
    for k, v in pairs(inst:GetAttributes()) do
        any = true
        out(string.format("  %s.%s = %s (%s)", prefix, k, tostring(v), typeof(v)))
    end
    if not any then out("  " .. prefix .. " (no attributes)") end
end
dumpAttrs(LP, "LocalPlayer")
if LP.Character then
    dumpAttrs(LP.Character, "LocalPlayer.Character")
    local hum = LP.Character:FindFirstChildOfClass("Humanoid")
    if hum then dumpAttrs(hum, "LocalPlayer.Humanoid") end
end
for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LP and p.Character then
        dumpAttrs(p, p.Name)
        dumpAttrs(p.Character, p.Name .. ".Character")
        local h = p.Character:FindFirstChildOfClass("Humanoid")
        if h then dumpAttrs(h, p.Name .. ".Humanoid") end
        break
    end
end
out("")

-- [7] All remotes in ReplicatedStorage
out("=== ALL REMOTES in ReplicatedStorage ===")
local rCount = 0
for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
    if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction") then
        rCount = rCount + 1
        if rCount <= 100 then
            out(string.format("  %s (%s)", d:GetFullName(), d.ClassName))
        end
    end
end
out(string.format("  Total remotes: %d", rCount))
out("")

-- [8] Sounds & Animations in ReplicatedStorage
out("=== Sounds (first 30) ===")
local scount = 0
for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
    if d:IsA("Sound") then
        scount = scount + 1
        if scount <= 30 then
            out(string.format("  %s | %s", d.Name, d.SoundId))
        end
    end
end
out(string.format("  Total sounds: %d", scount))
out("")

out("=== Animations (first 50) ===")
local acount = 0
for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
    if d:IsA("Animation") then
        acount = acount + 1
        if acount <= 50 then
            out(string.format("  %s | %s", d:GetFullName(), d.AnimationId))
        end
    end
end
out(string.format("  Total animations: %d", acount))
out("")

-- [9] CollectionService tags
out("=== CollectionService tags (top-level workspace) ===")
local tagSet = {}
for _, t in ipairs(CollectionService:GetTags(Workspace)) do
    tagSet[t] = (tagSet[t] or 0) + 1
end
for t, c in pairs(tagSet) do
    out(string.format("  %s (%d)", t, c))
end
out("")

-- [10] Live spy — 15s window
out("========== LIVE SPY: 15 SECONDS ==========")
out("NOW: do these actions in order:")
out("  1. Walk forward 3 steps (2 sec)")
out("  2. Attack (M1) once")
out("  3. Heavy attack (R) once")
out("  4. Dash (Q) once")
out("  5. Feint (RMB) once")
out("  6. If another player is nearby, have them attack you")
out("  7. Press F (parry) manually")
out("  8. Stand still (2 sec)")
out("")
out("Logging all AnimationPlayed + FireServer + AttributeChanged events...")

local events = {}
local t0 = tick()
local DURATION = 15
local seenAnim = {}

-- Hook remote fires (best-effort)
local hooked = false
local oldNameCall
if hookfunction and getrawmetatable then
    pcall(function()
        local mt = getrawmetatable(game)
        oldNameCall = mt.__namecall
        hooked = true
        hookfunction(oldNameCall, newcclosure(function(self, ...)
            if tick() - t0 <= DURATION then
                local method = getnamecallmethod()
                if method == "FireServer" or method == "InvokeServer" then
                    local info
                    if self:IsA("RemoteEvent") or self:IsA("UnreliableRemoteEvent") or self:IsA("RemoteFunction") then
                        info = self:GetFullName()
                    elseif self:IsA("Instance") then
                        info = self.ClassName .. "::" .. tostring(self.Name)
                    end
                    if info then
                        table.insert(events, string.format("OUT [%s] %s | args=%d", method, info, select("#", ...)))
                    end
                end
            end
            return oldNameCall(self, ...)
        end))
    end)
end

-- Hook animations on all humanoids
local animConns = {}
local function hookHumanoid(model, hum)
    local an = hum:FindFirstChildOfClass("Animator") or hum:FindFirstChildWhichIsA("Animator")
    if not an then return end
    table.insert(animConns, an.AnimationPlayed:Connect(function(tr)
        if tick() - t0 > DURATION then return end
        local a = tr.Animation
        local name = (a and a.Name) or tr.Name or "?"
        local aid = a and a.AnimationId or "nil"
        local prio = tr.Priority and tr.Priority.Value or -1
        local len = tr.Length or 0
        local key = model.Name .. "|" .. aid
        local stamp = seenAnim[key] or 0
        seenAnim[key] = stamp + 1
        if seenAnim[key] <= 3 then
            table.insert(events, string.format("ANIM %s | name=%s | id=%s | prio=%d | len=%.2f | loop=%s | #%d",
                model.Name, name, aid, prio, len, tostring(tr.Looped), seenAnim[key]))
        end
    end))
end

for _, p in ipairs(Players:GetPlayers()) do
    if p.Character then
        local h = p.Character:FindFirstChildOfClass("Humanoid")
        if h then hookHumanoid(p.Character, h) end
    end
end
local wpCount = 0
for _, d in ipairs(Workspace:GetDescendants()) do
    if d:IsA("Model") then
        local h = d:FindFirstChildOfClass("Humanoid")
        if h and not Players:GetPlayerFromCharacter(d) then
            wpCount = wpCount + 1
            if wpCount <= 8 then
                hookHumanoid(d, h)
            end
        end
    end
end

-- Hook attribute changes on all characters
local attrConns = {}
local function hookAttr(model)
    table.insert(attrConns, model.AttributeChanged:Connect(function(attr)
        if tick() - t0 > DURATION then return end
        local v = model:GetAttribute(attr)
        if type(v) == "boolean" then
            table.insert(events, string.format("ATTR %s.%s = %s", model.Name, attr, tostring(v)))
        end
    end))
end
for _, p in ipairs(Players:GetPlayers()) do
    if p.Character then hookAttr(p.Character) end
end
-- also attribute changes on ReplicatedStorage? maybe for game state
table.insert(attrConns, ReplicatedStorage.AttributeChanged:Connect(function(attr)
    if tick() - t0 > DURATION then return end
    table.insert(events, string.format("ATTR RS.%s = %s", attr, tostring(ReplicatedStorage:GetAttribute(attr))))
end))

-- Wait
task.wait(DURATION + 0.5)

-- Cleanup
for _, c in ipairs(animConns) do pcall(function() c:Disconnect() end) end
for _, c in ipairs(attrConns) do pcall(function() c:Disconnect() end) end
if hooked and oldNameCall then
    pcall(function() hookfunction(getrawmetatable(game).__namecall, oldNameCall) end)
end

out("========== LIVE SPY RESULTS (deduped) ==========")
local seen = {}
local uCount = 0
for _, e in ipairs(events) do
    if not seen[e] then
        seen[e] = true
        uCount = uCount + 1
        out("  " .. e)
    end
end
out(string.format("  Unique: %d | Total events: %d", uCount, #events))
out("")

-- Final
out("========== END RECON ==========")
local text = table.concat(L, "\n")
out("Total lines: " .. #L .. " | Bytes: " .. #text)
if writefile then
    local ok = pcall(function() writefile("sakura_recon.txt", text) end)
    out("Saved to sakura_recon.txt: " .. (ok and "OK" or "FAILED"))
    if ok and readfile then
        out("Verify with: print(#readfile('sakura_recon.txt'))")
    end
end
print("[SAKURA RECON] Complete — copy the output above and send it.")
