-- Project Sakura Recon v4 — input logging + throttled attrs + safe remote hook
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local RSVC = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer

if _G.ProjectSakura and _G.ProjectSakura.Cleanup then pcall(_G.ProjectSakura.Cleanup) end

local L = {}
local function out(s) table.insert(L, s); print(s) end

out("========== SAKURA RECON v4 ==========")
out("Game: " .. game.Name .. " | PlaceId: " .. game.PlaceId)
out("Executor: " .. (function() local ok, n = pcall(getexecutorname); return (ok and n) or "?" end)())

local t0 = tick()

-- [1] Input logger
out("=== INPUT LOG ACTIVE ===")
local inputConn = UIS.InputBegan:Connect(function(inp, gp)
    if gp then return end
    local t = tick() - t0
    if inp.UserInputType == Enum.UserInputType.Keyboard then
        out(string.format("[%.3f] KEY %s", t, inp.KeyCode.Name))
    elseif inp.UserInputType == Enum.UserInputType.MouseButton1 then
        out(string.format("[%.3f] MOUSE1", t))
    elseif inp.UserInputType == Enum.UserInputType.MouseButton2 then
        out(string.format("[%.3f] MOUSE2", t))
    end
end)

-- [2] Attribute polling — throttle + skip dummy Swinging spam
local ATTRS = {
    "ParryWindow", "IFrames", "EvasiveFrames", "Swinging", "SwingCommitted",
    "Dashing", "Blocking", "ParryAnimating", "PostureBroken", "CurrentState", "Posture",
}
local LP_ATTRS = { "Stat_Parries", "Stat_PerfectParries", "Stat_Dodges" }

local tracked = {}
local prev = {}
local lastLogAt = {}
local THROTTLE = 0.4  -- skip duplicate (entity,attr) logs within this many seconds

local function addTracked(inst, label, skipDummySpam)
    if not inst or tracked[inst] then return end
    tracked[inst] = { label = label, skipDummySpam = skipDummySpam }
end

-- Only LP + LP.CHAR + real players (skip dummies entirely)
addTracked(LP, "LP")
if LP.Character then addTracked(LP.Character, "LP.CHAR") end
for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LP and p.Character then addTracked(p.Character, "P." .. p.Name) end
end

local function poll()
    local t = tick() - t0
    for inst, info in pairs(tracked) do
        if inst.Parent ~= nil then
            for _, a in ipairs(ATTRS) do
                local cur = inst:GetAttribute(a)
                local key = info.label .. "|" .. a
                if prev[key] ~= cur then
                    local last = lastLogAt[key]
                    if not last or (t - last) >= THROTTLE then
                        local dur = ""
                        if prev[key] ~= nil and prev[key .. "_t"] then
                            dur = string.format(" [dur=%.3f]", t - prev[key .. "_t"])
                        end
                        local v = cur
                        if type(v) == "number" then v = string.format("%.2f", v) end
                        out(string.format("[%.3f] %s.%s = %s%s", t, info.label, a, tostring(v), dur))
                        lastLogAt[key] = t
                    end
                    prev[key] = cur
                    prev[key .. "_t"] = t
                end
            end
        end
    end
    for _, a in ipairs(LP_ATTRS) do
        local cur = LP:GetAttribute(a)
        local key = "LP|" .. a
        if prev[key] ~= cur then
            out(string.format("[%.3f] LP.%s = %s", t, a, tostring(cur)))
            prev[key] = cur
        end
    end
end

-- [3] Safe remote hook — hookfunction without newcclosure
local remoteHooked = false
local oldFire
pcall(function()
    oldFire = Instance.new("RemoteEvent").FireServer
    hookfunction(oldFire, function(self, ...)
        if self and self:IsA("RemoteEvent") then
            local ok, path = pcall(function()
                local p = self
                local parts = {}
                local g = 0
                while p and p ~= game and g < 10 do
                    table.insert(parts, 1, p.Name)
                    p = p.Parent
                    g = g + 1
                end
                return table.concat(parts, ".")
            end)
            if ok and path and (path:find("Combat") or path:find("Movement")) then
                local args = {...}
                local s = {}
                for i, a in ipairs(args) do
                    local tp = type(a)
                    if tp == "string" or tp == "number" or tp == "boolean" then
                        s[i] = tostring(a)
                    elseif tp == "Instance" then
                        s[i] = "<" .. a.Name .. ">"
                    else
                        s[i] = "<" .. tp .. ">"
                    end
                end
                out(string.format("[%.3f] FS %s(%s)", tick() - t0, path, table.concat(s, ", ")))
            end
        end
        return oldFire(self, ...)
    end)
    remoteHooked = true
end)
out("Remote hook: " .. (remoteHooked and "ACTIVE" or "failed (ok, we have attribute data)"))

poll()
local pollConn = RSVC.Heartbeat:Connect(poll)

out("")
out("=== TEST (35s) — do each action ~1s apart ===")
out("  1. M1 (left click) once")
out("  2. Wait 1s, M1 again")
out("  3. Wait 1s, press R (heavy)")
out("  4. Wait 2s, press Q (dash)")
out("  5. Wait 2s, Q then RMB fast (dash cancel)")
out("  6. Wait 2s, RMB only (feint)")
out("  7. Wait 2s, press F (block/parry)")
out("  8. Wait 3s, press F again (cooldown check)")
out("  9. Get next to a dummy and let it swing at you, press F just before")
out("  10. Let a dummy hit you without pressing F")
out("")

task.wait(35)

pollConn:Disconnect()
inputConn:Disconnect()

out("========== END RECON v4 ==========")
out("Total lines: " .. #L)

local text = table.concat(L, "\n")
if writefile then
    local ok = pcall(function() writefile("sakura_recon4.txt", text) end)
    out("Saved sakura_recon4.txt: " .. (ok and "OK" or "FAIL"))
end
print("[RECON v4] Done.")
