-- Project Sakura Recon v2 — fireserver args + attribute transitions
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local LP = Players.LocalPlayer

-- Clean up old run
if _G.ProjectSakura and _G.ProjectSakura.Cleanup then pcall(_G.ProjectSakura.Cleanup) end

local L = {}
local function out(s) table.insert(L, s); print(s) end

out("========== SAKURA RECON v2 ==========")
out("Game: " .. game.Name .. " | PlaceId: " .. game.PlaceId)

-- Safe path builder — property access only, no :IsA or :GetFullName
local function path(inst)
    if not inst then return "nil" end
    local parts = {}
    local cur = inst
    local guard = 0
    while cur and cur ~= game and guard < 32 do
        local n = cur.Name
        parts[1] = n
        cur = cur.Parent
        guard = guard + 1
    end
    return table.concat(parts, ".")
end

-- [1] Dump ALL attributes on every Humanoid model in workspace (including Dummies)
out("=== ALL ATTRIBUTES on every Humanoid model ===")
local seenModels = {}
for _, d in ipairs(WS:GetDescendants()) do
    if d:IsA("Model") then
        local h = d:FindFirstChildOfClass("Humanoid")
        if h and not seenModels[d] then
            seenModels[d] = true
            local plr = Players:GetPlayerFromCharacter(d)
            out(string.format("--- %s (Player=%s) ---", path(d), plr and plr.Name or "nil"))
            local chars = d:GetAttributes()
            for k, v in pairs(chars) do
                out(string.format("  CHAR.%s = %s", k, tostring(v)))
            end
            if next(chars) == nil then out("  CHAR (no attributes)") end
            local hums = h:GetAttributes()
            for k, v in pairs(hums) do
                out(string.format("  HUM.%s = %s", k, tostring(v)))
            end
            if next(hums) == nil then out("  HUM (no attributes)") end
        end
    end
end
out("")

-- [2] Hook FireServer on all remotes under Remotes.Global (Combat + Movement + General)
out("=== LIVE REMOTE HOOK — FireServer/InvokeServer logging ===")
local hookedConns = {}

local function hookRemote(remote)
    if not remote then return end
    if not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent") or remote:IsA("RemoteFunction")) then return end
    if hookedConns[remote] then return end

    if remote:IsA("RemoteEvent") then
        local ok = pcall(function()
            local old = remote.FireServer
            local new = newcclosure(function(self, ...)
                local args = {...}
                local parts = {}
                for i, a in ipairs(args) do
                    local t = type(a)
                    if t == "string" or t == "number" or t == "boolean" then
                        parts[i] = tostring(a)
                    elseif t == "Instance" then
                        parts[i] = "<Inst:" .. path(a) .. ">"
                    elseif t == "table" then
                        local ks = {}
                        local cnt = 0
                        for k, v in pairs(a) do
                            cnt = cnt + 1
                            if cnt > 8 then break end
                            local vt = type(v)
                            if vt == "string" or vt == "number" or vt == "boolean" then
                                table.insert(ks, tostring(k) .. "=" .. tostring(v))
                            else
                                table.insert(ks, tostring(k) .. "=<" .. vt .. ">")
                            end
                        end
                        parts[i] = "{" .. table.concat(ks, ",") .. "}"
                    else
                        parts[i] = "<" .. t .. ">"
                    end
                end
                out(string.format("[FS] %s(%s)", path(self), table.concat(parts, ", ")))
                return old(self, ...)
            end)
            hookfunction(old, new)
        end)
        if ok then hookedConns[remote] = true end
    elseif remote:IsA("UnreliableRemoteEvent") then
        local ok = pcall(function()
            local old = remote.FireServer
            local new = newcclosure(function(self, ...)
                local args = {...}
                local parts = {}
                for i, a in ipairs(args) do
                    local t = type(a)
                    if t == "string" or t == "number" or t == "boolean" then
                        parts[i] = tostring(a)
                    elseif t == "Instance" then
                        parts[i] = "<Inst:" .. path(a) .. ">"
                    else
                        parts[i] = "<" .. t .. ">"
                    end
                end
                out(string.format("[UFS] %s(%s)", path(self), table.concat(parts, ", ")))
                return old(self, ...)
            end)
            hookfunction(old, new)
        end)
        if ok then hookedConns[remote] = true end
    end
end

local remotesRoot = RS:FindFirstChild("Remotes")
if remotesRoot then
    for _, d in ipairs(remotesRoot:GetDescendants()) do
        if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") then
            hookRemote(d)
        end
    end
    out("Hooked remotes under RS.Remotes")
end
out("")

-- [3] Attribute watcher — watch ALL attributes on ALL Humanoid models + LocalPlayer + LocalPlayer.Character
out("=== ATTRIBUTE WATCHER — watching for changes ===")
local watcherConns = {}

local function watchAttrs(inst, label)
    if not inst then return end
    local c = inst.AttributeChanged:Connect(function(attr)
        local v = inst:GetAttribute(attr)
        out(string.format("[ATTR] %s.%s = %s", label, attr, tostring(v)))
    end)
    table.insert(watcherConns, c)
end

watchAttrs(LP, "LP")
if LP.Character then
    watchAttrs(LP.Character, "LP.Char")
    local h = LP.Character:FindFirstChildOfClass("Humanoid")
    if h then watchAttrs(h, "LP.Hum") end
end
for _, d in ipairs(WS:GetDescendants()) do
    if d:IsA("Model") then
        local h = d:FindFirstChildOfClass("Humanoid")
        if h and d ~= LP.Character then
            watchAttrs(d, path(d))
        end
    end
end

-- Also watch children added/removed on workspace to catch new models
table.insert(watcherConns, WS.ChildAdded:Connect(function(child)
    if child:IsA("Model") then
        local h = child:FindFirstChildOfClass("Humanoid")
        if h then watchAttrs(child, path(child)) end
    end
end))
out("Watching attributes on all humanoid models + LP")
out("")

-- [4] Live test instruction
out("========== LIVE TEST (20s) ==========")
out("Do these in order, one at a time, with ~1s between each:")
out("  1. Press M1 (left click) — 3 separate clicks")
out("  2. Press R (heavy attack) once")
out("  3. Press Q (dash) once")
out("  4. Press Q then RMB within 100ms (dash cancel)")
out("  5. Press RMB (feint) once")
out("  6. Press F (parry) once")
out("  7. Press F again after 2s (test cooldown)")
out("  8. Walk toward a dummy and let it hit you")
out("  9. Press F when dummy hits (test parry success)")
out("Watch the [FS] and [ATTR] lines — that's what I need.")
out("")

task.wait(20)

-- Cleanup
for _, c in ipairs(watcherConns) do pcall(function() c:Disconnect() end) end
out("========== END RECON v2 ==========")

local text = table.concat(L, "\n")
if writefile then
    local ok = pcall(function() writefile("sakura_recon2.txt", text) end)
    out("Saved to sakura_recon2.txt: " .. (ok and "OK" or "FAILED"))
    if ok then
        out("Copy with: print(readfile('sakura_recon2.txt'))")
    end
end
print("[RECON v2] Done.")
