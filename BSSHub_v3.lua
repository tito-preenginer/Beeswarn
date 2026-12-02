--[[
  BSS Hub v3.0 - Bee Swarm Simulator (Delta / móvil)
  Pestañas: Farm | Quests | Boss | Misc | Player | ESP | Log
  Botón flotante 🐝 = mostrar/ocultar (RightControl en PC).
  Config se guarda en BSSHub_v3.json. Ponlo en autoexecute de Delta para que
  la reconexión reanude solo.
]]

if _G.BSSHubCleanup then pcall(_G.BSSHubCleanup) end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local lp = Players.LocalPlayer
local Events = RS:WaitForChild("Events")
local unpack = table.unpack or unpack

------------------------------------------------------------------
-- ESTADO / CONFIG
------------------------------------------------------------------
local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c; return c end

local S = {
    farm = false, autoQuest = false, autoBoss = false, autoSticker = false,
    autoDig = true, tokens = true, tokenSmart = true, convert = true, claimHive = true,
    sprinklers = true, instantConv = false,
    field = "Mountain Top Field", pattern = "Snake", move = "Fly",
    convertPct = 95, convertTimeout = 35, spread = 60, sprinklerCount = 1, sprinklerGap = 12,
    flySpeed = 110, tokenRadius = 60, glueEvery = 240, prioIds = "",
    fieldRed = "Pepper Patch", fieldBlue = "Pine Tree Forest", fieldWhite = "Coconut Field",
    fieldDefault = "Mountain Top Field",
    qPollen = true, qGoo = true, qToken = true, qDisp = true, qBoss = true,
    poolBucko = false, poolRiley = false, poolBrown = false, dispRetry = 300,
    bTN = true, bKB = true, bCC = true, bVB = true, bossMode = "Esquivar",
    bossFlee = 40, bossSafe = 30, bossRetry = 120, bossEnter = true, bossOrbit = 40, bossHover = 28,
    stickerMin = 30,
    walkOn = false, walkSpeed = 60, jumpOn = false, jumpPower = 80, infJump = false,
    noclip = false, god = false, antiAfk = true, noRender = false, fpsCap = 60,
    espMonsters = false, espPlayers = false,
    webhook = false, webhookUrl = "", webhookMin = 10, reconnect = true, resume = true,
}
local FILE = "BSSHub_v3.json"
local RUN_KEYS = { "farm", "autoQuest", "autoBoss", "autoSticker" }

do
    if isfile and readfile then
        local ok, d = pcall(function()
            if isfile(FILE) then return HttpService:JSONDecode(readfile(FILE)) end
        end)
        if ok and type(d) == "table" then
            for k, v in pairs(d) do
                if S[k] ~= nil and type(S[k]) == type(v) then S[k] = v end
            end
        end
    end
    if not S.resume then for _, k in ipairs(RUN_KEYS) do S[k] = false end end
end

local saving = false
local function saveCfg()
    if not writefile or saving then return end
    saving = true
    task.delay(1, function()
        saving = false
        pcall(function() writefile(FILE, HttpService:JSONEncode(S)) end)
    end)
end

-- flags enlazados (el mismo interruptor en varias pestañas)
local flagViews, flagCb = {}, {}
local function setFlag(key, v, silent)
    v = v and true or false
    if key == "noclip" and not v and S.autoBoss then v = true end -- Auto Boss lo necesita
    S[key] = v
    for _, f in ipairs(flagViews[key] or {}) do pcall(f, v) end
    if not silent then
        if flagCb[key] then pcall(flagCb[key], v) end
        saveCfg()
    end
end

-- log
local logBuf, seenMsgs, logHook = {}, {}, nil
local function log(msg)
    local line = os.date("%H:%M:%S ") .. tostring(msg)
    logBuf[#logBuf + 1] = line
    if #logBuf > 80 then table.remove(logBuf, 1) end
    if logHook then pcall(logHook, line) end
end
local function logOnce(msg)
    local t = os.clock()
    if seenMsgs[msg] and t - seenMsgs[msg] < 20 then return end
    seenMsgs[msg] = t
    log(msg)
end

------------------------------------------------------------------
-- UTILIDADES
------------------------------------------------------------------
local function fire(name, ...)
    local r = Events:FindFirstChild(name)
    if not r then logOnce("Remote no existe: " .. name) return false end
    local a = { ... }
    local n = select("#", ...)
    return pcall(function() r:FireServer(unpack(a, 1, n)) end)
end
local function path(root, p)
    local o = root
    for seg in p:gmatch("[^%.]+") do o = o and o:FindFirstChild(seg) end
    return o
end
local function hrpOf() local c = lp.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function humOf() local c = lp.Character return c and c:FindFirstChildOfClass("Humanoid") end
local function stat(n)
    local cs = lp:FindFirstChild("CoreStats")
    local v = cs and cs:FindFirstChild(n)
    return v and v.Value or 0
end
local function fmt(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (r:gsub("^,", ""))
end
local function hdist(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
local function idle() return not (S.farm or S.autoQuest or S.autoBoss or S.autoSticker) end

local travelling = false
local STATE = "Detenido"

------------------------------------------------------------------
-- MOVIMIENTO
------------------------------------------------------------------
local function glide(pos, speed)
    local hrp = hrpOf()
    if not hrp then return end
    local t0 = os.clock()
    local limit = (hrp.Position - pos).Magnitude / speed * 2 + 4
    while alive and not idle() and os.clock() - t0 < limit do
        local dt = RunService.Heartbeat:Wait()
        hrp = hrpOf()
        if not hrp then return end
        local d = pos - hrp.Position
        if d.Magnitude < 4 then break end
        local step = math.min(d.Magnitude, speed * dt)
        hrp.CFrame = CFrame.new(hrp.Position + d.Unit * step) * hrp.CFrame.Rotation
        hrp.AssemblyLinearVelocity = Vector3.zero
    end
end

local function travelTo(pos)
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum then return end
    travelling = true
    if S.move == "Teleport" then
        hrp.CFrame = CFrame.new(pos)
    elseif S.move == "Walk" then
        local t0 = os.clock()
        local limit = (hrp.Position - pos).Magnitude / math.max(hum.WalkSpeed, 16) * 1.5 + 8
        local lastD, lastT = math.huge, os.clock()
        while alive and not idle() and os.clock() - t0 < limit do
            hrp = hrpOf()
            if not hrp then break end
            local d = hdist(hrp.Position, pos)
            if d < 6 then break end
            if d < lastD - 2 then lastD, lastT = d, os.clock() end
            if os.clock() - lastT > 3 then glide(pos, S.flySpeed) break end -- atascado
            hum:MoveTo(pos)
            task.wait(0.2)
        end
    else
        glide(pos, S.flySpeed)
    end
    travelling = false
end

------------------------------------------------------------------
-- CAMPOS / TOKENS
------------------------------------------------------------------
local FIELD_NAMES = { "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field", "Clover Field",
    "Spider Field", "Strawberry Field", "Bamboo Field", "Pineapple Patch", "Stump Field", "Cactus Field",
    "Pumpkin Patch", "Pine Tree Forest", "Rose Field", "Mountain Top Field", "Coconut Field", "Pepper Patch" }
local function fieldPart(name)
    local f = Workspace:FindFirstChild("FlowerZones")
    return f and f:FindFirstChild(name)
end
local function inField(fp, margin)
    local hrp = hrpOf()
    if not hrp or not fp then return false end
    local l = fp.CFrame:PointToObjectSpace(hrp.Position)
    return math.abs(l.X) <= fp.Size.X / 2 + margin and math.abs(l.Z) <= fp.Size.Z / 2 + margin and math.abs(l.Y) < 60
end

local function prioSet()
    local s = {}
    for id in (S.prioIds or ""):gmatch("[^;]+") do s[id] = true end
    return s
end
local function tokenId(p)
    local d = p:FindFirstChild("FrontDecal") or p:FindFirstChild("BackDecal")
    return d and d.Texture or "?"
end
-- elige el mejor token: prioridad marcada > ids raros (habilidades de abejas) > cercanía
local function bestToken(origin, radius, fp, avoidPos, avoidR)
    local folder = Workspace:FindFirstChild("Collectibles")
    if not folder then return nil end
    local list, counts = {}, {}
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and p.Parent and p.Transparency < 1 then
            local pos = p.Position
            if hdist(pos, origin) <= radius and math.abs(pos.Y - origin.Y) < 25 then
                local ok = true
                if fp then
                    local l = fp.CFrame:PointToObjectSpace(pos)
                    ok = math.abs(l.X) <= fp.Size.X / 2 + 8 and math.abs(l.Z) <= fp.Size.Z / 2 + 8
                end
                if ok and avoidPos and (pos - avoidPos).Magnitude < avoidR then ok = false end
                if ok then
                    local id = tokenId(p)
                    counts[id] = (counts[id] or 0) + 1
                    list[#list + 1] = { p = p, id = id, d = hdist(pos, origin) }
                end
            end
        end
    end
    if #list == 0 then return nil end
    local ps, best, bs = prioSet(), nil, -math.huge
    for _, e in ipairs(list) do
        local sc = -e.d
        if ps[e.id] then sc = sc + 2000
        elseif S.tokenSmart then sc = sc + 400 / counts[e.id] end
        if sc > bs then bs, best = sc, e.p end
    end
    return best
end

local wpKey, wps, wpI = nil, {}, 1
local function genWaypoints(fp)
    local key = fp.Name .. S.pattern .. S.spread
    if key == wpKey then return end
    wpKey, wpI, wps = key, 1, {}
    local hx = math.max(4, fp.Size.X / 2 * S.spread / 100 - 3)
    local hz = math.max(4, fp.Size.Z / 2 * S.spread / 100 - 3)
    local pts = {}
    if S.pattern == "Spiral" then
        for k = 0, 48 do
            local t, a = k / 48, k * 0.7
            pts[#pts + 1] = Vector3.new(math.cos(a) * hx * t, 0, math.sin(a) * hz * t)
        end
    elseif S.pattern == "Random" then
        for _ = 1, 10 do pts[#pts + 1] = Vector3.new((math.random() * 2 - 1) * hx, 0, (math.random() * 2 - 1) * hz) end
    else
        local row, z = 0, -hz
        while z <= hz + 0.1 do
            local a, b = -hx, hx
            if row % 2 == 1 then a, b = b, a end
            pts[#pts + 1] = Vector3.new(a, 0, z)
            pts[#pts + 1] = Vector3.new(b, 0, z)
            row = row + 1
            z = z + 10
        end
    end
    for _, v in ipairs(pts) do
        local w = fp.CFrame:PointToWorldSpace(v)
        wps[#wps + 1] = Vector3.new(w.X, fp.Position.Y + 3, w.Z)
    end
end

local function farmTick(fp)
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum then return end
    if S.tokens then
        local tk = bestToken(hrp.Position, S.tokenRadius, fp)
        if tk then hum:MoveTo(tk.Position) return end
    end
    genWaypoints(fp)
    local wp = wps[wpI]
    if not wp then return end
    if hdist(hrp.Position, wp) < 5 then
        wpI = wpI % #wps + 1
        wp = wps[wpI]
    end
    hum:MoveTo(wp)
end

local function placeSprinklers(fp)
    if not S.sprinklers then return end
    local hum = humOf()
    if not hum then return end
    local g = S.sprinklerGap
    local offs = { Vector3.new(0, 0, 0), Vector3.new(g, 0, 0), Vector3.new(-g, 0, 0), Vector3.new(0, 0, g), Vector3.new(0, 0, -g) }
    for i = 1, math.min(S.sprinklerCount, #offs) do
        if idle() then return end
        local w = fp.CFrame:PointToWorldSpace(offs[i])
        hum:MoveTo(Vector3.new(w.X, fp.Position.Y + 3, w.Z))
        task.wait(1.2)
        hum.Jump = true
        task.wait(0.4)
        fire("PlayerActivesCommand", { Name = "Sprinkler Builder" })
        task.wait(0.9)
    end
end

------------------------------------------------------------------
-- COLMENA / CONVERTIR / TOYS
------------------------------------------------------------------
local function myHive()
    local hc = Workspace:FindFirstChild("Honeycombs")
    if not hc then return nil end
    for _, h in ipairs(hc:GetChildren()) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == lp then return h end
    end
end
local function claimHive()
    if myHive() then return true end
    local hc = Workspace:FindFirstChild("Honeycombs")
    local hrp = hrpOf()
    if not hc or not hrp then return false end
    for _, h in ipairs(hc:GetChildren()) do
        local o, id, sp = h:FindFirstChild("Owner"), h:FindFirstChild("HiveID"), h:FindFirstChild("SpawnPos")
        if o and o.Value == nil and id and sp then
            hrp.CFrame = sp.Value + Vector3.new(0, 4, 0)
            task.wait(0.6)
            fire("ClaimHive", id.Value)
            task.wait(0.3)
            fire("ClaimHive", id.Value)
            task.wait(0.8)
            if myHive() then log("Colmena reclamada: " .. h.Name) return true end
        end
    end
    return false
end
local function needConvert()
    local cap = stat("Capacity")
    return cap > 0 and stat("Pollen") / cap * 100 >= S.convertPct
end
local function makeHoneyText()
    local t = path(lp, "PlayerGui.ScreenGui.ActivateButton.TextBox")
    return t and t.Text:lower() or ""
end

local function useToy(name, noBack)
    local toys = Workspace:FindFirstChild("Toys")
    local t = toys and toys:FindFirstChild(name)
    local hrp = hrpOf()
    if not t or not hrp then log("Toy no encontrado: " .. name) return end
    local back = hrp.CFrame
    hrp.CFrame = CFrame.new(t:GetPivot().Position + Vector3.new(0, 4, 0))
    task.wait(0.6)
    fire("ToyEvent", name)
    task.wait(0.9)
    if not noBack then hrp = hrpOf() if hrp then hrp.CFrame = back end end
end

local lastInstant = 0
local function doConvert()
    if S.instantConv and os.clock() - lastInstant > 900 then
        lastInstant = os.clock()
        STATE = "Instant Converter"
        useToy("Instant Converter")
        task.wait(1)
        if not needConvert() then return end
    end
    local h = myHive()
    local hrp = hrpOf()
    if not h or not hrp then return end
    STATE = "Convirtiendo"
    local sp = h:FindFirstChild("SpawnPos")
    if not sp then return end
    travelTo(sp.Value.Position + Vector3.new(0, 3, 0))
    task.wait(0.6)
    local t0 = os.clock()
    local tx = makeHoneyText()
    if tx:find("make") and not tx:find("stop") then fire("PlayerHiveCommand", "ToggleHoneyMaking") end
    while alive and not idle() and os.clock() - t0 < S.convertTimeout do
        if stat("Pollen") <= stat("Capacity") * 0.02 then break end
        task.wait(0.5)
    end
    tx = makeHoneyText()
    if tx:find("stop") then fire("PlayerHiveCommand", "ToggleHoneyMaking") end
    task.wait(0.4)
end

------------------------------------------------------------------
-- HIDDEN STICKERS (todos, cada pasada; el servidor decide cuáles cuentan)
------------------------------------------------------------------
local function collectStickers()
    local f = Workspace:FindFirstChild("HiddenStickers")
    local hrp = hrpOf()
    if not f or not hrp then log("HiddenStickers no disponible") return end
    local back = hrp.CFrame
    local list = {}
    for _, p in ipairs(f:GetChildren()) do if p:IsA("BasePart") then list[#list + 1] = p end end
    log("Hidden stickers: " .. #list)
    STATE = "Hidden stickers"
    for _, p in ipairs(list) do
        if not alive then break end
        hrp = hrpOf()
        if not hrp then break end
        if p.Parent then
            hrp.CFrame = CFrame.new(p.Position + Vector3.new(0, 3, 0))
            task.wait(0.35)
            pcall(function()
                if firetouchinterest then
                    firetouchinterest(hrp, p, 0); task.wait(); firetouchinterest(hrp, p, 1)
                end
            end)
            for _, d in ipairs(p:GetDescendants()) do
                if d:IsA("ProximityPrompt") and fireproximityprompt then pcall(fireproximityprompt, d)
                elseif d:IsA("ClickDetector") and fireclickdetector then pcall(fireclickdetector, d)
                elseif d:IsA("IntValue") or d:IsA("NumberValue") then fire("HiddenStickerEvent", d.Value) end
            end
            task.wait(0.45)
        end
    end
    hrp = hrpOf()
    if hrp then hrp.CFrame = back end
end

------------------------------------------------------------------
-- BOSSES
------------------------------------------------------------------
local BOSSES = {
    { key = "Tunnel Bear", flag = "bTN", match = "tunnel bear", spawner = "TunnelBear" },
    { key = "King Beetle", flag = "bKB", match = "king beetle", spawner = "King Beetle Cave" },
    { key = "Coconut Crab", flag = "bCC", match = "coconut crab", spawner = "CoconutCrab" },
    { key = "Vicious Bee", flag = "bVB", match = "vicious" },
}
local function bossByName(n)
    for _, b in ipairs(BOSSES) do if b.key == n then return b end end
end
local function findMonster(match)
    local f = Workspace:FindFirstChild("Monsters")
    if not f then return nil end
    for _, m in ipairs(f:GetChildren()) do
        if m.Name:lower():find(match, 1, true) then return m end
    end
end
local function mondoAlive() return findMonster("mondo") ~= nil end

local function clampTerritory(b, pos)
    local sp = b.spawner and path(Workspace, "MonsterSpawners." .. b.spawner)
    local tv = sp and sp:FindFirstChild("Territory")
    local t = tv and tv.Value
    if t and t:IsA("BasePart") then
        local l = t.CFrame:PointToObjectSpace(pos)
        local x = math.clamp(l.X, -t.Size.X / 2 + 6, t.Size.X / 2 - 6)
        local z = math.clamp(l.Z, -t.Size.Z / 2 + 6, t.Size.Z / 2 - 6)
        local w = t.CFrame:PointToWorldSpace(Vector3.new(x, l.Y, z))
        return Vector3.new(w.X, pos.Y, w.Z)
    end
    return pos
end

local function lootTokens()
    local t0 = os.clock()
    while alive and os.clock() - t0 < 6 do
        local hrp, hum = hrpOf(), humOf()
        if not hrp or not hum then return end
        local tk = bestToken(hrp.Position, 80, nil)
        if not tk then break end
        hum:MoveTo(tk.Position)
        task.wait(0.2)
    end
end

local function fight(b, m, forced)
    STATE = "Boss: " .. b.key
    log("Peleando " .. b.key)
    local start = os.clock()
    local angle = math.random() * 6.28
    local fleeUntil, lastTk = 0, 0
    while alive and m.Parent and (S.autoBoss or forced) and os.clock() - start < 240 do
        local hrp, hum = hrpOf(), humOf()
        if not hrp or not hum or hum.Health <= 0 then break end
        local dt = RunService.Heartbeat:Wait()
        local mp = m:GetPivot().Position
        if hum.Health / math.max(hum.MaxHealth, 1) * 100 < S.bossFlee then fleeUntil = os.clock() + 3 end
        local R = S.bossSafe
        if os.clock() < fleeUntil then R = R + 25 end
        angle = angle + (S.bossOrbit / R) * dt
        local tgt = clampTerritory(b, Vector3.new(mp.X + math.cos(angle) * R, mp.Y, mp.Z + math.sin(angle) * R))
        if S.bossMode == "Flotar" then
            hrp.CFrame = CFrame.new(tgt.X, mp.Y + S.bossHover, tgt.Z)
            hrp.AssemblyLinearVelocity = Vector3.zero
        else
            if hum.WalkSpeed < 50 then hum.WalkSpeed = 50 end
            if S.tokens and os.clock() - lastTk > 0.4 then
                lastTk = os.clock()
                local tk = bestToken(hrp.Position, 60, nil, mp, math.max(R - 10, 15))
                if tk then tgt = tk.Position end
            end
            hum:MoveTo(tgt)
            if math.random() < 0.02 then hum.Jump = true end
        end
    end
    log(b.key .. " terminado")
    lootTokens()
end

local nextTry = {}
local function enterBoss(b)
    local sp = b.spawner and path(Workspace, "MonsterSpawners." .. b.spawner)
    local hrp = hrpOf()
    if not sp or not hrp then return nil end
    STATE = "Entrando: " .. b.key
    local back = hrp.CFrame
    hrp.CFrame = CFrame.new(sp.Position + Vector3.new(0, 4, 0))
    for _ = 1, 12 do
        task.wait(0.5)
        local m = findMonster(b.match)
        if m then return m end
    end
    hrp = hrpOf()
    if hrp then hrp.CFrame = back end
    return nil
end

local function bossRun(b, forced)
    local m = findMonster(b.match)
    if not m and b.spawner and S.bossEnter and os.clock() > (nextTry[b.key] or 0) then
        nextTry[b.key] = os.clock() + S.bossRetry
        m = enterBoss(b)
    end
    if not m then return false end
    fight(b, m, forced)
    return true
end
local function bossStep()
    for _, b in ipairs(BOSSES) do
        if S[b.flag] and bossRun(b, false) then return true end
    end
    return false
end

------------------------------------------------------------------
-- QUESTS (lee la UI en inglés; respaldo mínimo en español)
------------------------------------------------------------------
local FIELD_KEYS = {
    { "sunflower field", "Sunflower Field" }, { "dandelion field", "Dandelion Field" },
    { "mushroom field", "Mushroom Field" }, { "blue flower field", "Blue Flower Field" },
    { "clover field", "Clover Field" }, { "spider field", "Spider Field" },
    { "strawberry field", "Strawberry Field" }, { "bamboo field", "Bamboo Field" },
    { "pineapple patch", "Pineapple Patch" }, { "stump field", "Stump Field" },
    { "cactus field", "Cactus Field" }, { "pumpkin patch", "Pumpkin Patch" },
    { "pine tree forest", "Pine Tree Forest" }, { "rose field", "Rose Field" },
    { "mountain top field", "Mountain Top Field" }, { "coconut field", "Coconut Field" },
    { "pepper patch", "Pepper Patch" },
    { "girasol", "Sunflower Field" }, { "fresa", "Strawberry Field" }, { "calabaza", "Pumpkin Patch" },
    { "campo de cactus", "Cactus Field" }, { "bamb", "Bamboo Field" }, { "campo de flores azules", "Blue Flower Field" },
}
local function findField(low)
    for _, k in ipairs(FIELD_KEYS) do if low:find(k[1], 1, true) then return k[2] end end
end
local function colorOf(low)
    if low:find("red pollen", 1, true) or low:find("red flowers", 1, true) or low:find("polen rojo", 1, true) or low:find("flores rojas", 1, true) then return "red" end
    if low:find("blue pollen", 1, true) or low:find("blue flowers", 1, true) or low:find("polen azul", 1, true) or low:find("flores azules", 1, true) then return "blue" end
    if low:find("white pollen", 1, true) or low:find("white flowers", 1, true) or low:find("polen blanco", 1, true) or low:find("flores blancas", 1, true) then return "white" end
end
local function num(s) return tonumber((s:gsub(",", ""))) end

local function parseTask(raw)
    local text = raw:gsub("<[^>]->", "")
    local low = text:lower()
    local t = { raw = text, kind = "unsup" }
    t.done = low:find("complet", 1, true) ~= nil
    local cur, mx = text:match("([%d,]+)%s*/%s*([%d,]+)")
    if cur then t.cur, t.max = num(cur), num(mx) end
    if low:find("defeat", 1, true) or low:find("derrota", 1, true) then
        t.kind = "boss"
        if low:find("tunnel bear", 1, true) or low:find("oso de t", 1, true) then t.boss = "Tunnel Bear"
        elseif low:find("king beetle", 1, true) or low:find("rey escarabajo", 1, true) then t.boss = "King Beetle"
        elseif low:find("vicious", 1, true) or low:find("viciosa", 1, true) then t.boss = "Vicious Bee"
        elseif low:find("coconut crab", 1, true) or low:find("cangrejo", 1, true) then t.boss = "Coconut Crab"
        else t.kind = "unsup" end
    elseif low:find("dispenser", 1, true) or low:find("dispensador", 1, true) then
        t.kind = "dispenser"
        if low:find("strawberry", 1, true) or low:find("fresa", 1, true) then t.toy = "Strawberry Dispenser"
        elseif low:find("blueberry", 1, true) or low:find("ar\195\161ndano", 1, true) then t.toy = "Blueberry Dispenser"
        elseif low:find("glue", 1, true) or low:find("pegamento", 1, true) then t.toy = "Glue Dispenser"
        elseif low:find("coconut", 1, true) or low:find("coco", 1, true) then t.toy = "Coconut Dispenser"
        elseif low:find("treat", 1, true) then t.toy = "Treat Dispenser"
        elseif low:find("honey", 1, true) or low:find("miel", 1, true) then t.toy = "Honey Dispenser"
        else t.kind = "unsup" end
    elseif low:find("goo", 1, true) then t.kind = "goo"
    elseif low:find("pollen", 1, true) or low:find("polen", 1, true) then t.kind = "pollen"
    elseif low:find("token", 1, true) or low:find("ficha", 1, true) then t.kind = "token" end
    if t.kind == "pollen" or t.kind == "goo" then
        t.field = findField(low)
        if not t.field then t.color = colorOf(low) end
    end
    return t
end

local function defaultField()
    if mondoAlive() then return "Pine Tree Forest" end
    return S.fieldDefault
end
local function taskField(t)
    if t.field then return t.field end
    if t.color == "red" then return S.fieldRed end
    if t.color == "blue" then return S.fieldBlue end
    if t.color == "white" then return S.fieldWhite end
    return defaultField()
end

local Q = { tasks = {}, cur = nil, doneCount = 0 }
local seenDone = {}
local function readQuests()
    local out = {}
    local root = path(lp, "PlayerGui.ScreenGui.Menus.Children.Quests.Content.Frame")
    if not root then return out end
    for _, qb in ipairs(root:GetChildren()) do
        if qb.Name == "QuestBox" then
            local tl = path(qb, "TitleBarBG.TitleBar")
            local title = tl and tl.Text or "?"
            for _, tb in ipairs(qb:GetChildren()) do
                if tb.Name == "TaskBar" then
                    local d = tb:FindFirstChild("Description")
                    if d and d.Text ~= "" then
                        local t = parseTask(d.Text)
                        t.title = title
                        out[#out + 1] = t
                    end
                end
            end
        end
    end
    return out
end

local dispTry = {}
local function pickTask()
    local best, bestRank
    for _, t in ipairs(Q.tasks) do
        if not t.done then
            local rank
            if t.kind == "dispenser" and S.qDisp and os.clock() > (dispTry[t.toy] or 0) then rank = 1
            elseif t.kind == "boss" and S.qBoss and t.boss then
                local b = bossByName(t.boss)
                if b and (findMonster(b.match) or (b.spawner and os.clock() > (nextTry[b.key] or 0))) then rank = 2 end
            elseif t.kind == "pollen" and S.qPollen then rank = 3
            elseif t.kind == "goo" and S.qGoo then rank = 3
            elseif t.kind == "token" and S.qToken then rank = 3 end
            if rank and (not bestRank or rank < bestRank) then best, bestRank = t, rank end
        end
    end
    return best
end

local POOL = {
    { "Bucko Bee", "Bucko Bee", "poolBucko" },
    { "Riley Bee", "Riley Bee", "poolRiley" },
    { "Brown Bear 2", "Brown Bear", "poolBrown" },
}
local lastPool = 0
local function poolCycle()
    for _, p in ipairs(POOL) do
        if S[p[3]] and not idle() then
            local npc = path(Workspace, "NPCs." .. p[2])
            local pl = npc and (npc:FindFirstChild("Platform") or npc.PrimaryPart)
            if pl then
                STATE = "Quest: " .. p[1]
                travelTo(pl.Position + Vector3.new(0, 4, 0))
                task.wait(0.6)
                if p[1] == "Bucko Bee" then fire("UpdatePlayerNPCState", "Bucko Bee", 2, "Finish") end
                fire("CompleteQuestFromPool", p[1])
                task.wait(0.8)
                if p[1] == "Bucko Bee" then fire("UpdatePlayerNPCState", "Bucko Bee", 2, "Start") end
                fire("GiveQuestFromPool", p[1])
                task.wait(1.2)
            end
        end
    end
end

local function doDispenser(t)
    dispTry[t.toy] = os.clock() + S.dispRetry
    STATE = "Dispenser: " .. t.toy
    useToy(t.toy)
end

local lastGlue, lastPollenSeen = 0, 0
local function questStep()
    local tk = pickTask()
    Q.cur = tk
    if not tk then
        if os.clock() - lastPool > 60 then lastPool = os.clock() poolCycle() return "handled" end
        return nil
    end
    if tk.kind == "dispenser" then doDispenser(tk) return "handled" end
    if tk.kind == "boss" then
        if bossRun(bossByName(tk.boss), true) then return "handled" end
        return nil
    end
    return taskField(tk), tk.kind == "goo"
end

task.spawn(function()
    while alive do
        local ok, res = pcall(readQuests)
        if ok then
            Q.tasks = res
            for _, t in ipairs(res) do
                local key = (t.title or "") .. t.raw:gsub("%s*|.*$", ""):gsub("[%d,]+/[%d,]+", "")
                if t.done and not seenDone[key] then
                    seenDone[key] = true
                    Q.doneCount = Q.doneCount + 1
                end
            end
        end
        task.wait(3)
    end
end)

------------------------------------------------------------------
-- CEREBRO
------------------------------------------------------------------
local lastClaim, lastSticker = 0, os.clock()
local function farm(fieldName, glue)
    local fp = fieldPart(fieldName)
    if not fp then logOnce("Field no encontrado: " .. tostring(fieldName)) task.wait(1) return end
    if not inField(fp, 10) then
        STATE = "Yendo a " .. fieldName
        travelTo(Vector3.new(fp.Position.X, fp.Position.Y + 4, fp.Position.Z))
        task.wait(0.4)
        placeSprinklers(fp)
        wpKey = nil
        return
    end
    STATE = "Farmeando " .. fieldName
    if glue and os.clock() - lastGlue > S.glueEvery then
        lastGlue = os.clock()
        fire("PlayerActivesCommand", { Name = "Glue" })
    end
    farmTick(fp)
end

local function step()
    if idle() then STATE = "Detenido" return end
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum or hum.Health <= 0 then STATE = "Esperando personaje" task.wait(1) return end
    if S.claimHive and not myHive() and os.clock() - lastClaim > 20 then
        lastClaim = os.clock()
        claimHive()
    end
    if S.autoBoss and bossStep() then return end
    if S.convert and (S.farm or S.autoQuest) and needConvert() then doConvert() return end
    if S.autoSticker and os.clock() - lastSticker > S.stickerMin * 60 then
        lastSticker = os.clock()
        collectStickers()
        return
    end
    local fieldName, glue
    if S.autoQuest then
        local r1, r2 = questStep()
        if r1 == "handled" then return end
        fieldName, glue = r1, r2
    end
    if not (S.farm or S.autoQuest) then STATE = "En espera" return end
    farm(fieldName or S.field, glue)
end

task.spawn(function()
    while alive do
        local ok, err = pcall(step)
        if not ok then logOnce("Error: " .. tostring(err)) task.wait(1) end
        task.wait(0.12)
    end
end)

-- auto dig
task.spawn(function()
    while alive do
        if S.autoDig and (S.farm or S.autoQuest or S.autoBoss) then
            local c = lp.Character
            if c and not c:FindFirstChildOfClass("Tool") then
                local tool = lp.Backpack and lp.Backpack:FindFirstChildOfClass("Tool")
                local hum = humOf()
                if tool and hum then pcall(function() hum:EquipTool(tool) end) end
            end
            fire("ToolCollect")
        end
        task.wait(0.11)
    end
end)

------------------------------------------------------------------
-- PLAYER / ANTI-AFK / RECONEXIÓN / ESP / WEBHOOK
------------------------------------------------------------------
track(RunService.Heartbeat:Connect(function()
    local hum = humOf()
    if not hum then return end
    if S.walkOn then hum.WalkSpeed = S.walkSpeed end
    if S.jumpOn then hum.UseJumpPower = true; hum.JumpPower = S.jumpPower end
    if S.god then pcall(function() hum.MaxHealth = math.huge; hum.Health = math.huge end) end
end))
track(RunService.Stepped:Connect(function()
    if S.noclip or travelling then
        local c = lp.Character
        if c then
            for _, p in ipairs(c:GetChildren()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end
    end
end))
track(UIS.JumpRequest:Connect(function()
    if S.infJump then
        local h = humOf()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))
track(lp.Idled:Connect(function()
    if S.antiAfk then
        pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end)
    end
end))

local function rejoin() pcall(function() TeleportService:Teleport(game.PlaceId, lp) end) end
track(GuiService.ErrorMessageChanged:Connect(function(msg)
    if S.reconnect and msg and msg ~= "" then
        log("Desconexión detectada, reconectando...")
        task.wait(3)
        rejoin()
    end
end))
task.spawn(function()
    pcall(function()
        local po = game:GetService("CoreGui"):WaitForChild("RobloxPromptGui", 10):WaitForChild("promptOverlay", 10)
        track(po.ChildAdded:Connect(function(c)
            if S.reconnect and c.Name == "ErrorPrompt" then task.wait(2) rejoin() end
        end))
    end)
end)

local espObjs = {}
local function clearEsp(prefix)
    for k, o in pairs(espObjs) do
        if not prefix or k:sub(1, #prefix) == prefix then
            pcall(function() o:Destroy() end)
            espObjs[k] = nil
        end
    end
end
local function espFor(model, tag, color)
    local key = tag .. tostring(model)
    if espObjs[key] and espObjs[key].Parent then return end
    local h = Instance.new("Highlight")
    h.FillColor = color
    h.FillTransparency = 0.6
    h.Adornee = model
    h.Parent = model
    espObjs[key] = h
end
task.spawn(function()
    while alive do
        if S.espMonsters then
            local f = Workspace:FindFirstChild("Monsters")
            if f then for _, m in ipairs(f:GetChildren()) do espFor(m, "m", Color3.fromRGB(255, 80, 80)) end end
        else clearEsp("m") end
        if S.espPlayers then
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= lp and p.Character then espFor(p.Character, "p", Color3.fromRGB(80, 200, 255)) end
            end
        else clearEsp("p") end
        task.wait(1)
    end
end)

local startHoney, lastHoney, startT = stat("Honey"), stat("Honey"), os.clock()
local function httpPost(url, body)
    local req = (syn and syn.request) or http_request or request or (http and http.request)
    if not req then return false end
    return pcall(req, { Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(body) })
end
local function sendWebhook()
    if S.webhookUrl == "" then log("Webhook: falta la URL") return end
    local h = stat("Honey")
    local mins = math.max((os.clock() - startT) / 60, 0.1)
    local msg = string.format("🐝 **BSS Hub**\nMiel: %s (+%s en este intervalo)\nMiel/hora (sesión): %s\nPolen: %s/%s\nQuests completadas: %d\nEstado: %s",
        fmt(h), fmt(h - lastHoney), fmt((h - startHoney) / mins * 60), fmt(stat("Pollen")), fmt(stat("Capacity")), Q.doneCount, STATE)
    lastHoney = h
    local ok = httpPost(S.webhookUrl, { content = msg })
    log(ok and "Webhook enviado" or "Webhook falló (¿executor sin request?)")
end
task.spawn(function()
    local last = os.clock()
    while alive do
        if S.webhook and os.clock() - last >= S.webhookMin * 60 then
            last = os.clock()
            pcall(sendWebhook)
        end
        task.wait(5)
    end
end)

------------------------------------------------------------------
-- UI
------------------------------------------------------------------
local C = {
    bg = Color3.fromRGB(12, 13, 22), panel = Color3.fromRGB(18, 20, 33), item = Color3.fromRGB(27, 30, 48),
    item2 = Color3.fromRGB(38, 42, 66), stroke = Color3.fromRGB(58, 63, 98), accent = Color3.fromRGB(255, 196, 56),
    accent2 = Color3.fromRGB(255, 138, 48), off = Color3.fromRGB(58, 62, 90), text = Color3.fromRGB(240, 241, 250),
    sub = Color3.fromRGB(143, 150, 180), bad = Color3.fromRGB(255, 94, 104),
}
local order = 0
local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then
        if o:IsA("GuiObject") and parent:FindFirstChildOfClass("UIListLayout") then
            order = order + 1
            o.LayoutOrder = order
        end
        o.Parent = parent
    end
    return o
end
local function corner(o, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function strokeOf(o, c, th, tr)
    return new("UIStroke", { Color = c or C.stroke, Thickness = th or 1, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function grad(o, c1, c2, rot) return new("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = rot or 0 }, o) end
local function tween(o, t, props)
    pcall(function() TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad), props):Play() end)
end

local gui = new("ScreenGui", { Name = "BSSHub", ResetOnSpawn = false, DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
do
    local ok = pcall(function()
        gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    end)
    if not ok or not gui.Parent then gui.Parent = lp:WaitForChild("PlayerGui") end
end

local WIN_W, WIN_H = 590, 350
local main = new("Frame", { Size = UDim2.fromOffset(WIN_W, WIN_H), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, BorderSizePixel = 0, ClipsDescendants = true }, gui)
corner(main, 8)
strokeOf(main, C.stroke, 1, 0.1)
local uiScale = new("UIScale", {}, main)
do
    local cam = Workspace.CurrentCamera
    if cam then
        local vp = cam.ViewportSize
        uiScale.Scale = math.clamp(math.min(vp.X / (WIN_W + 40), vp.Y / (WIN_H + 40)), 0.6, 1)
    end
end

local header = new("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
local hl = new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, header)
grad(hl, C.accent, C.accent2, 0)
new("TextLabel", { Size = UDim2.fromOffset(200, 36), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
    Text = "🐝 BSS HUB  v3.0", TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left }, header)

local function headerBtn(text, xoff, color)
    local b = new("TextButton", { Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, xoff, 0, 7), BackgroundColor3 = C.item,
        Text = text, TextColor3 = color or C.text, Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0,
        AutoButtonColor = false }, header)
    corner(b, 5)
    return b
end
local minBtn, closeBtn = headerBtn("–", -62), headerBtn("✕", -32, C.bad)
minBtn.MouseButton1Click:Connect(function() main.Visible = false end)

local function makeDraggable(frame, handle, onClick, scaleObj)
    local dragging, startPos, startFramePos, moved = false, nil, nil, false
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, moved, startPos, startFramePos = true, false, i.Position, frame.Position
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startPos
            if d.Magnitude > 6 then moved = true end
            if moved then
                local sc = scaleObj and scaleObj.Scale or 1
                frame.Position = UDim2.new(startFramePos.X.Scale, startFramePos.X.Offset + d.X / sc,
                    startFramePos.Y.Scale, startFramePos.Y.Offset + d.Y / sc)
            end
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            if not moved and onClick then onClick() end
        end
    end))
end
makeDraggable(main, header, nil, uiScale)

local launcher = new("TextButton", { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(0, 10, 0.5, -21),
    BackgroundColor3 = Color3.new(1, 1, 1), Text = "🐝", TextColor3 = Color3.new(0, 0, 0), Font = Enum.Font.GothamBold,
    TextSize = 20, BorderSizePixel = 0, AutoButtonColor = false }, gui)
corner(launcher, 10)
grad(launcher, C.accent, C.accent2, 45)
makeDraggable(launcher, launcher, function() main.Visible = not main.Visible end)
track(UIS.InputBegan:Connect(function(i, gp)
    if not gp and i.KeyCode == Enum.KeyCode.RightControl then main.Visible = not main.Visible end
end))

local FOOT_H = 26
local sidebar = new("Frame", { Size = UDim2.new(0, 104, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(0, 36),
    BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, sidebar)
local content = new("Frame", { Size = UDim2.new(1, -105, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(105, 36),
    BackgroundTransparency = 1 }, main)
local footer = new("Frame", { Size = UDim2.new(1, 0, 0, FOOT_H), Position = UDim2.new(0, 0, 1, -FOOT_H),
    BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
local footLbl = new("TextLabel", { Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(8, 0), BackgroundTransparency = 1,
    Text = "", TextColor3 = C.sub, Font = Enum.Font.Code, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd }, footer)
task.spawn(function()
    while alive do
        local cap = math.max(stat("Capacity"), 1)
        footLbl.Text = string.format("Miel %s | Polen %s/%s (%d%%) | %s", fmt(stat("Honey")), fmt(stat("Pollen")),
            fmt(cap), math.floor(stat("Pollen") / cap * 100), STATE)
        task.wait(0.5)
    end
end)

local pages, tabBtns = {}, {}
local TABS = { { "Farm", "🌻" }, { "Quests", "📜" }, { "Boss", "⚔" }, { "Misc", "🧰" }, { "Player", "🏃" }, { "ESP", "👁" }, { "Log", "📋" } }
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, t in pairs(tabBtns) do
        local on = (n == name)
        tween(t.btn, 0.15, { BackgroundColor3 = on and C.item2 or C.panel })
        t.lbl.TextColor3 = on and C.accent or C.sub
    end
end
for _, tab in ipairs(TABS) do
    local name, icon = tab[1], tab[2]
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = C.panel, Text = "", AutoButtonColor = false,
        BorderSizePixel = 0 }, sidebar)
    corner(b, 6)
    new("TextLabel", { Size = UDim2.fromOffset(22, 28), Position = UDim2.fromOffset(4, 0), BackgroundTransparency = 1, Text = icon,
        TextSize = 13, Font = Enum.Font.Gotham, TextColor3 = C.text }, b)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -30, 1, 0), Position = UDim2.fromOffset(28, 0), BackgroundTransparency = 1,
        Text = name, TextColor3 = C.sub, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, b)
    b.MouseButton1Click:Connect(function() showPage(name) end)
    tabBtns[name] = { btn = b, lbl = lbl }
    local p = new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -10), Position = UDim2.fromOffset(6, 5), BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = C.accent, AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(), Visible = false }, content)
    new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, p)
    new("UIPadding", { PaddingRight = UDim.new(0, 5), PaddingBottom = UDim.new(0, 6) }, p)
    pages[name] = p
end

-- log visible
logHook = function(line)
    new("TextLabel", { Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        TextColor3 = C.sub, Font = Enum.Font.Code, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
        Text = line, LayoutOrder = 100000 + #logBuf }, pages.Log)
end

-- componentes
local function card(page, h)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = C.item, BorderSizePixel = 0 }, page)
    corner(f, 6)
    strokeOf(f, C.stroke, 1, 0.55)
    return f
end
local function section(page, text)
    new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = text, TextColor3 = C.accent,
        Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, page)
end
local function toggle(page, text, key, cb)
    local row = card(page, 32)
    local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    new("TextLabel", { Size = UDim2.new(1, -64, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local sw = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10), BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    corner(sw, 10)
    local knob = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
    corner(knob, 8)
    flagViews[key] = flagViews[key] or {}
    table.insert(flagViews[key], function(v)
        tween(sw, 0.15, { BackgroundColor3 = v and C.accent or C.off })
        tween(knob, 0.15, { Position = v and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2) })
    end)
    if cb and not flagCb[key] then flagCb[key] = cb end
    btn.MouseButton1Click:Connect(function()
        setFlag(key, not S[key])
        if key == "noclip" and not S.noclip == false and S.autoBoss then log("Noclip bloqueado: Auto Boss lo necesita") end
    end)
    setFlag(key, S[key], true)
end
local function button(page, text, fn)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.item2, Text = text, TextColor3 = C.text,
        Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0, AutoButtonColor = true }, page)
    corner(b, 6)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(fn)
        if not ok then logOnce("Botón: " .. tostring(err)) end
    end)
end
local function choice(page, text, key, options, cb)
    local row = card(page, 32)
    local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    new("TextLabel", { Size = UDim2.new(0.5, -8, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local val = new("TextLabel", { Size = UDim2.new(0.5, -14, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundTransparency = 1,
        Text = tostring(S[key]) .. "  ›", TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right }, row)
    btn.MouseButton1Click:Connect(function()
        local idx = 1
        for i, o in ipairs(options) do if o == S[key] then idx = i end end
        S[key] = options[idx % #options + 1]
        val.Text = S[key] .. "  ›"
        if cb then pcall(cb, S[key]) end
        saveCfg()
    end)
end
local function slider(page, text, key, min, max, cb)
    local f = card(page, 46)
    new("TextLabel", { Size = UDim2.new(1, -80, 0, 20), Position = UDim2.fromOffset(12, 3), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, f)
    local val = new("TextLabel", { Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -72, 0, 3), BackgroundTransparency = 1,
        Text = tostring(S[key]), TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right }, f)
    local bar = new("Frame", { Size = UDim2.new(1, -24, 0, 6), Position = UDim2.fromOffset(12, 31), BackgroundColor3 = C.off, BorderSizePixel = 0 }, f)
    corner(bar, 3)
    local r0 = math.clamp((S[key] - min) / (max - min), 0, 1)
    local fill = new("Frame", { Size = UDim2.new(r0, 0, 1, 0), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, bar)
    corner(fill, 3)
    local knob = new("Frame", { Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(r0, 0, 0.5, 0),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2 }, bar)
    corner(knob, 6)
    local dragging = false
    local function setX(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        local v = math.floor(min + rel * (max - min) + 0.5)
        S[key] = v
        local r2 = (v - min) / (max - min)
        fill.Size = UDim2.new(r2, 0, 1, 0)
        knob.Position = UDim2.new(r2, 0, 0.5, 0)
        val.Text = tostring(v)
        if cb then pcall(cb, v) end
    end
    local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 22), BackgroundTransparency = 1, Text = "",
        AutoButtonColor = false }, f)
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            page.ScrollingEnabled = false
            setX(i.Position.X)
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setX(i.Position.X) end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            page.ScrollingEnabled = true
            saveCfg()
        end
    end))
end
local function textInput(page, text, key)
    local row = card(page, 32)
    new("TextLabel", { Size = UDim2.new(0, 70, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local tb = new("TextBox", { Size = UDim2.new(1, -92, 0, 22), Position = UDim2.fromOffset(80, 5), BackgroundColor3 = C.bg, Text = S[key],
        PlaceholderText = "https://discord.com/api/webhooks/...", TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 11,
        ClearTextOnFocus = false, BorderSizePixel = 0, TextXAlignment = Enum.TextXAlignment.Left }, row)
    corner(tb, 4)
    tb.FocusLost:Connect(function() S[key] = tb.Text; saveCfg() end)
end
local curLbl
do
    local row = card(pages.Quests, 44)
    curLbl = new("TextLabel", { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), BackgroundTransparency = 1,
        Text = "Tarea actual: –", TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    task.spawn(function()
        while alive do
            curLbl.Text = "Tarea actual: " .. (Q.cur and Q.cur.raw or "–") .. "\nQuests detectadas: " .. #Q.tasks .. " | completadas: " .. Q.doneCount
            task.wait(1)
        end
    end)
end

-- FARM
local P = pages.Farm
section(P, "AUTO FARM")
toggle(P, "Auto Farm", "farm", function() end)
toggle(P, "Auto Dig (ToolCollect)", "autoDig")
toggle(P, "Recoger tokens", "tokens")
toggle(P, "Priorizar tokens de abejas buenas", "tokenSmart")
toggle(P, "Convertir miel automático", "convert")
toggle(P, "Reclamar colmena automático", "claimHive")
toggle(P, "Sprinklers al llegar al field", "sprinklers")
choice(P, "Field", "field", FIELD_NAMES)
choice(P, "Patrón", "pattern", { "Snake", "Spiral", "Random" }, function() wpKey = nil end)
choice(P, "Movimiento (viajes)", "move", { "Fly", "Walk", "Teleport" })
slider(P, "Convertir al (%)", "convertPct", 50, 100)
slider(P, "Cobertura del field (%)", "spread", 20, 100, function() wpKey = nil end)
slider(P, "Sprinklers (cantidad)", "sprinklerCount", 1, 5)
slider(P, "Velocidad de vuelo", "flySpeed", 40, 200)
section(P, "PRIORIDAD DE TOKENS")
button(P, "Marcar tokens cercanos como prioridad", function()
    local hrp = hrpOf()
    local folder = Workspace:FindFirstChild("Collectibles")
    if not hrp or not folder then return end
    local ps, added = prioSet(), 0
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - hrp.Position).Magnitude < 40 then
            local id = tokenId(p)
            if id ~= "?" and not ps[id] then
                ps[id] = true
                S.prioIds = S.prioIds .. id .. ";"
                added = added + 1
            end
        end
    end
    saveCfg()
    log("Tokens marcados como prioridad: " .. added)
end)
button(P, "Limpiar prioridades", function() S.prioIds = ""; saveCfg(); log("Prioridades limpiadas") end)

-- QUESTS
P = pages.Quests
section(P, "AUTO QUEST")
toggle(P, "Auto Quest (todas las detectadas)", "autoQuest", function(v) if v then setFlag("farm", false, true) end end)
toggle(P, "Polen", "qPollen")
toggle(P, "Goo (usa Glue)", "qGoo")
toggle(P, "Tokens", "qToken")
toggle(P, "Dispensers", "qDisp")
toggle(P, "Bosses (Tunnel Bear, King Beetle, Vicious)", "qBoss")
section(P, "FIELDS POR COLOR")
choice(P, "Rojo", "fieldRed", { "Pepper Patch", "Rose Field" })
choice(P, "Azul", "fieldBlue", { "Stump Field", "Pine Tree Forest" }, function(v)
    if v == "Stump Field" then log("Aviso: Stump Field tiene el snail") end
end)
choice(P, "Blanco", "fieldWhite", { "Coconut Field", "Spider Field", "Pineapple Patch", "Pumpkin Patch" })
choice(P, "Sin color / bombas (Mondo -> Pino)", "fieldDefault", FIELD_NAMES)
section(P, "OSOS CON QUEST POR REMOTE (entrega y nueva)")
toggle(P, "Bucko Bee", "poolBucko")
toggle(P, "Riley Bee (experimental)", "poolRiley")
toggle(P, "Brown Bear 2 (experimental)", "poolBrown")

-- BOSS
P = pages.Boss
section(P, "AUTO BOSS")
toggle(P, "Auto Boss", "autoBoss", function(v) if v then setFlag("noclip", true) end end)
toggle(P, "Tunnel Bear", "bTN")
toggle(P, "King Beetle", "bKB")
toggle(P, "Coconut Crab", "bCC")
toggle(P, "Vicious Bee (cuando aparece)", "bVB")
toggle(P, "Entrar a la cueva/zona para invocarlos", "bossEnter")
choice(P, "Modo de combate", "bossMode", { "Esquivar", "Flotar" })
toggle(P, "Noclip (enlazado con Player)", "noclip")
toggle(P, "Invulnerable (experimental)", "god")
slider(P, "Distancia al boss", "bossSafe", 15, 60)
slider(P, "Retroceder si vida < (%)", "bossFlee", 10, 90)
slider(P, "Reintento de invocación (s)", "bossRetry", 30, 300)

-- MISC
P = pages.Misc
section(P, "HIDDEN STICKERS")
button(P, "Recoger hidden stickers ahora", function() task.spawn(collectStickers) end)
toggle(P, "Auto Hidden Stickers", "autoSticker")
slider(P, "Cada (minutos)", "stickerMin", 5, 120)
section(P, "CONVERTIDOR")
toggle(P, "Usar Instant Converter al llenarse", "instantConv")
section(P, "TOYS")
for _, n in ipairs({ "Instant Converter", "Strawberry Dispenser", "Blueberry Dispenser", "Coconut Dispenser", "Treat Dispenser",
    "Honey Dispenser", "Glue Dispenser", "Free Royal Jelly Dispenser" }) do
    button(P, "Usar " .. n, function() task.spawn(useToy, n) end)
end
for _, n in ipairs({ "Red Cannon", "Blue Cannon", "Yellow Cannon" }) do
    button(P, "Usar " .. n, function() task.spawn(useToy, n, true) end)
end
section(P, "WEBHOOK DISCORD")
textInput(P, "URL", "webhookUrl")
toggle(P, "Enviar progreso automático", "webhook")
slider(P, "Cada (minutos)", "webhookMin", 1, 60)
button(P, "Enviar ahora (prueba)", function() task.spawn(sendWebhook) end)
section(P, "CONFIG Y CONEXIÓN")
toggle(P, "Reconectar automático", "reconnect")
toggle(P, "Reanudar auto-funciones al volver a ejecutar", "resume")
button(P, "Guardar config ahora", function() saving = false; saveCfg(); log("Config guardada") end)
button(P, "Rejoin ahora", rejoin)

-- PLAYER
P = pages.Player
section(P, "JUGADOR")
toggle(P, "Velocidad", "walkOn")
slider(P, "Walk speed", "walkSpeed", 16, 150)
toggle(P, "Salto", "jumpOn")
slider(P, "Jump power", "jumpPower", 50, 200)
toggle(P, "Salto infinito", "infJump")
toggle(P, "Noclip", "noclip")
toggle(P, "Invulnerable (experimental)", "god")
toggle(P, "Anti-AFK", "antiAfk")
toggle(P, "Sin render 3D (ahorra batería)", "noRender", function(v) pcall(function() RunService:Set3dRenderingEnabled(not v) end) end)
slider(P, "FPS cap", "fpsCap", 15, 120, function(v) if setfpscap then pcall(setfpscap, v) end end)

-- ESP
P = pages.ESP
section(P, "ESP")
toggle(P, "Monstruos", "espMonsters")
toggle(P, "Jugadores", "espPlayers")

-- LOG
P = pages.Log
section(P, "LOG")
button(P, "Copiar log", function() if setclipboard then setclipboard(table.concat(logBuf, "\n")) end end)
for _, l in ipairs(logBuf) do logHook(l) end

------------------------------------------------------------------
-- LIMPIEZA / ARRANQUE
------------------------------------------------------------------
_G.BSSHubCleanup = function()
    alive = false
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    clearEsp()
    pcall(function() RunService:Set3dRenderingEnabled(true) end)
    pcall(function() gui:Destroy() end)
    _G.BSSHubCleanup = nil
end
do
    local armed = false
    closeBtn.MouseButton1Click:Connect(function()
        if armed then _G.BSSHubCleanup() return end
        armed = true
        closeBtn.Text = "?"
        task.delay(2, function() armed = false pcall(function() closeBtn.Text = "✕" end) end)
    end)
end

showPage("Farm")
if S.autoBoss then setFlag("noclip", true, true) end
if S.noRender then pcall(function() RunService:Set3dRenderingEnabled(false) end) end
log("BSS Hub v3.0 cargado")
if S.farm or S.autoQuest or S.autoBoss or S.autoSticker then log("Reanudando funciones guardadas") end
