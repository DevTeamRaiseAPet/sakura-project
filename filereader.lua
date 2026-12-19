-- Project Sakura Recon v3 — pure polling, no hooks, no crash
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local RSVC = game:GetService("RunService")
local LP = Players.LocalPlayer

if _G.ProjectSakura and _G.ProjectSakura.Cleanup then pcall(_G.ProjectSakura.Cleanup) end

local L = {}
local function out(s) table.insert(L, s); print(s) end

out("========== SAKURA RECON v3 ==========")
out("Game: " .. game.Name .. " | PlaceId: " .. game.PlaceId)
out("Executor: " .. (function() local ok, n = pcall(getexecutorname); return (ok and n) or "?" end)())

-- Collect all humanoid models (you + dummies + any other players/mobs)
local watched = {}
local function addModel(m, label)
    if watched[m] then return end
    local hum = m:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    watched[m] = label or m.Name
end

addModel(LP, "LP")
if LP.Character then addModel(LP.Character, "LP.CHAR") end

for _, d in ipairs(WS:GetDescendants()) do
    if d:IsA("Model") then
        local h = d:FindFirstChildOfClass("Humanoid")
        if h and d ~= LP.Character then
            addModel(d)
        end
    end
end

local cnt = 0
for m, label in pairs(watched) do cnt = cnt + 1 end
out(string.format("Watching %d models:", cnt))
for m, label in pairs(watched) do out("  " .. label) end
out("")

local ATTRS = {
    "ParryWindow", "IFrames", "EvasiveFrames", "Swinging", "SwingCommitted",
    "Dashing", "Blocking", "ParryAnimating", "PostureBroken", "CurrentState",
    "Posture", "CombatTag", "PlayerCombatTag", "CombatTagEnd",
}
local LP_ATTRS = {
    "Stat_Parries", "Stat_PerfectParries", "Stat_Dodges",
    "Souls", "Level", "EXP",
}

local prev = {}
local t0 = tick()

local function snap(v)
    if type(v) == "number" then return string.format("%.2f", v) end
    return tostring(v)
end

local function poll()
    local t = tick() - t0
    for m, label in pairs(watched) do
        if m.Parent then
            for _, a in ipairs(ATTRS) do
                local cur = m:GetAttribute(a)
                local key = label .. "|" .. a
                if prev[key] ~= cur then
                    local dur = ""
                    if prev[key] ~= nil then
                        local last = prev[key .. "_t"]
                        if last then dur = string.format(" [dur=%.3fs]", t - last) end
                    end
                    out(string.format("[%.3f] %s.%s = %s%s", t, label, a, snap(cur), dur))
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
            out(string.format("[%.3f] LP.%s = %s", t, a, snap(cur)))
            prev[key] = cur
        end
    end
end

-- Seed initial values so we see deltas from the start
poll()

local conn = RSVC.Heartbeat:Connect(poll)

out("")
out("========== TEST (30s) ==========")
out("Do these in order, ~1s between each:")
out("  1. M1 once")
out("  2. Wait 1s, M1 again")
out("  3. Wait 1s, M1 third time")
out("  4. Wait 2s, press R (heavy)")
out("  5. Wait 2s, press Q (dash)")
out("  6. Wait 2s, press Q then RMB within 100ms (dash cancel)")
out("  7. Wait 2s, press RMB only (feint)")
out("  8. Wait 2s, press F (parry)")
out("  9. Wait 3s, press F again (test cooldown)")
out(" 10. Walk to a dummy, let it swing at you, press F right before it hits")
out(" 11. Walk to a dummy, let it swing at you, DON'T press F (see what happens when hit)")
out("")
out("Logging now...")
out("")

task.wait(30)

conn:Disconnect()

out("")
out("========== END RECON v3 ==========")
out("Total lines: " .. #L)

local text = table.concat(L, "\n")
if writefile then
    local ok = pcall(function() writefile("sakura_recon3.txt", text) end)
    out("Saved: " .. (ok and "OK" or "FAILED") .. " -> sakura_recon3.txt")
    if ok and readfile then
        out("Re-read: " .. #readfile("sakura_recon3.txt") .. " bytes")
    end
end
print("[RECON v3] Done.")
