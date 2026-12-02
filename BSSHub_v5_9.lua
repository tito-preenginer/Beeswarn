--[[
  BSS Hub v5.9 - Bee Swarm Simulator (Delta / móvil)
  Botón flotante ◆ = mostrar/ocultar (RightControl en PC).
  Config en BSSHub_v4.json (si no existe, importa BSSHub_v3.json). Ponlo en autoexecute.

  ═══════════════ ÍNDICE DEL CÓDIGO (en orden) ═══════════════
   [1]  CONFIG ........ interruptores y valores (tabla S, agrupada por tema)
   [2]  UTILIDADES .... fire, path, stat, fmt, log
   [3]  MOVIMIENTO .... glide, tpTo, watchdog anti-atasco, walkPath, travelTo
   [4]  CAMPOS/TOKENS . campos, mejor token, patrón de farmeo, sprinklers
   [5]  COLMENA ....... reclamar colmena, convertir miel, toys
   [6]  STICKERS ...... hidden stickers + bloqueo de teletransporte
   [7]  AUTO MOB ...... recorre los fields, mata mobs (sin bosses) y recoge su loot
   [8]  QUESTS ........ leer UI, elegir tarea, osos por remote
   [9]  CEREBRO ....... farm() y step(): el bucle principal + auto dig
   [10] SISTEMA ....... player, anti-AFK, reconexión, ESP, webhook
   [11] UI BASE ....... ventana, header, barra lateral, componentes
   [12] UI PÁGINAS .... Farm · Quests · Mob · Items · Player · Config · Log
   [13] ARRANQUE ...... limpieza y carga

  ORDEN DE PRIORIDAD EN step() (arriba = primero):
   1 reclamar colmena → 2 convertir miel → 3 hatch → 4 stickers
   → 5 Auto Mob → 6 Auto Quest → 7 Auto Farm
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
-- [1] CONFIG  (estado, tabla S, guardado, log)
------------------------------------------------------------------
local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c; return c end
-- estado de quests (todo lo nuevo va como campo de Q para no pasar el limite de 200 locals de Lua)
local Q = { tasks = {}, cur = nil, doneCount = 0, hunt = false, convertPct = nil, bearOf = {}, retry = {}, fails = {}, lastHunt = -math.huge, hookDone = false }
Q.AVOID = { "Stump Field", "Coconut Field" } -- fields con boss (snail / coconut crab): Auto Mob y las quests de mobs no pelean ahi

local S = {
    -- ▸ Interruptores principales (lo que arranca cada módulo)
    farm = false, autoQuest = false, autoMob = false, autoSticker = false,

    -- ▸ FARM: recolección
    autoDig = true, tokens = true, tokenMode = "Caminar", gooItem = "Gumdrops", glueEvery = 240, cfgVer = 6,
    -- ▸ FARM: campo y patrón
    field = "Mountain Top Field", pattern = "Snake", spread = 60,
    -- ▸ FARM: movimiento entre zonas
    move = "Teleport", flySpeed = 110,
    -- ▸ FARM: conversión y colmena
    convert = true, convertPct = 95, convertTimeout = 35, claimHive = true,
    -- ▸ FARM: sprinklers
    sprinklers = true, sprinklerType = "Diamond", sprinklerGap = 4,

    -- ▸ QUESTS: tipos de tarea
    qPollen = true, qGoo = true, qToken = true, qDisp = true, dispRetry = 300, qSkipIdle = 10, qExtract = true, extractEvery = 300,
    qMob = true, qMobEvery = 300, qMobMax = 120, qHoney = true,
    -- ▸ QUESTS: campo según color
    fieldRed = "Pepper Patch", fieldBlue = "Pine Tree Forest", fieldWhite = "Coconut Field",
    fieldDefault = "Mountain Top Field",
    -- ▸ QUESTS: osos con quest por remote
    poolAll = false,

    -- ▸ MOB: auto mob (sin bosses)
    mobMode = "Flotar", mobSafe = 25, mobHover = 25, mobFlee = 40, mobDwell = 4,
    mobLootAll = true, lootRadius = 45, lootIds = "",

    -- ▸ ITEMS: stickers
    stickerMin = 30,
    -- ▸ ITEMS: dispensers, abejas y shop
    hatch = false, hatchDelay = 60, egg = "Basic", buyEgg = false, honeyReserve = 0,
    -- ▸ teleports
    tpField = "Mountain Top Field", tpNpc = "Bucko Bee",

    -- ▸ PLAYER
    walkOn = false, walkSpeed = 60, jumpOn = false, jumpPower = 80, infJump = false,
    noclip = false, god = false, antiAfk = true, noRender = false, fpsCap = 60,

    -- ▸ ESP
    espMonsters = false, espPlayers = false,

    -- ▸ CONFIG: webhook y conexión
    webhook = false, webhookUrl = "", webhookMin = 10, reconnect = true, resume = true,
}
-- osos con quest: npc = nombre en Workspace.NPCs, pools = nombres que se prueban en GiveQuestFromPool/CompleteQuestFromPool
-- (verificados: Bucko Bee y Brown Bear 2; en los demas se prueba el nombre y "nombre 2")
-- Solo NPCs que dan quests. Photon Bee, Tabby Bee y Stick Bug se quitaron: no son osos de quest.
local BEARS = {
    { label = "Bucko Bee", key = "bear_Bucko", npc = "Bucko Bee", pools = { "Bucko Bee" } },
    { label = "Riley Bee", key = "bear_Riley", npc = "Riley Bee", pools = { "Riley Bee" } },
    { label = "Brown Bear", key = "bear_Brown", npc = "Brown Bear", pools = { "Brown Bear 2" } },
    { label = "Black Bear", key = "bear_Black", npc = "Black Bear", pools = { "Black Bear", "Black Bear 2" } },
    { label = "Mother Bear", key = "bear_Mother", npc = "Mother Bear", pools = { "Mother Bear", "Mother Bear 2" } },
    { label = "Panda Bear", key = "bear_Panda", npc = "Panda Bear", pools = { "Panda Bear", "Panda Bear 2" } },
    { label = "Science Bear", key = "bear_Science", npc = "Science Bear", pools = { "Science Bear", "Science Bear 2" } },
    { label = "Polar Bear", key = "bear_Polar", npc = "Polar Bear", pools = { "Polar Bear", "Polar Bear 2" } },
    { label = "Dapper Bear", key = "bear_Dapper", npc = "Dapper Bear", pools = { "Dapper Bear", "Dapper Bear 2" } },
    { label = "Robo Bear", key = "bear_Robo", npc = "Robo Bear", pools = { "Robo Bear", "Robo Bear 2" } },
    { label = "Honey Bee", key = "bear_Honey", npc = "Honey Bee", pools = { "Honey Bee", "Honey Bee 2" } },
    { label = "Gummy Bear", key = "bear_Gummy", npc = "Gummy Bear", pools = { "Gummy Bear", "Gummy Bear 2" } },
    { label = "Spirit Bear", key = "bear_Spirit", npc = "Spirit Bear", pools = { "Spirit Bear", "Spirit Bear 2" } },
    { label = "Bee Bear", key = "bear_BeeBear", npc = "Bee Bear", pools = { "Bee Bear", "Bee Bear 2" } },
    { label = "Onett", key = "bear_Onett", npc = "Onett", pools = { "Onett", "Onett 2" } },
    { label = "Bubble Bee Man", key = "bear_Bubble", npc = "Bubble Bee Man 2", pools = { "Bubble Bee Man", "Bubble Bee Man 2", "Bubble Bee Man 6" } },
}
for _, b in ipairs(BEARS) do S[b.key] = b.on and true or false end
local FILE = "BSSHub_v4.json"
local RUN_KEYS = { "farm", "autoQuest", "autoMob", "autoSticker", "hatch" }

do
    if isfile and readfile then
        local ok, d = pcall(function()
            local f = isfile(FILE) and FILE or (isfile("BSSHub_v3.json") and "BSSHub_v3.json")
            if f then return HttpService:JSONDecode(readfile(f)) end
        end)
        if ok and type(d) == "table" then
            for k, v in pairs(d) do
                if S[k] ~= nil and type(S[k]) == type(v) then S[k] = v end
            end
        end
    end
    if S.cfgVer < 5 then -- migracion: viaje por teleport, goo = Gumdrops, sprinklers por tipo
        S.cfgVer, S.move, S.tokenMode, S.sprinklerGap = 5, "Teleport", "Caminar", 4
        if S.gooItem == "Glue" then S.gooItem = "Gumdrops" end
    end
    if S.cfgVer < 6 then -- v5.8: anti-atasco de quests activo por defecto
        S.cfgVer = 6
        if S.qSkipIdle == 0 then S.qSkipIdle = 10 end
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
    if key == "noclip" and not v and S.autoMob then v = true end -- Auto Mob lo necesita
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
-- [2] UTILIDADES  (fire, path, stat, fmt)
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
    n = tonumber(n) or 0
    local str = string.format("%.0f", math.abs(n)) -- evita "1e+15" con numeros grandes
    local r = str:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    r = r:gsub("^,", "")
    return (n < 0 and "-" or "") .. r
end
local function hdist(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
local function idle() return not (S.farm or S.autoQuest or S.autoMob or S.autoSticker or S.hatch) end

local travelling = false
local manualBusy = false -- una accion manual (boton) esta en curso: el bucle automatico espera
local STATE = "Detenido"

-- Bloqueo de teletransportes del juego (p.ej. portal al server de trades)
local blockTp, allowTp, lastTouched = false, false, "?"
function Q.installTpHook() -- solo se instala la primera vez que se usan los stickers
    if Q.hookDone then return end
    Q.hookDone = true
    pcall(function()
    if hookmetamethod and getnamecallmethod then
        local old
        local fn = function(self, ...)
            if alive and blockTp and not allowTp and self == TeleportService then
                local m = getnamecallmethod()
                if m == "Teleport" or m == "TeleportToPlaceInstance" or m == "TeleportAsync"
                    or m == "TeleportToSpawnByName" or m == "TeleportPartyAsync" then
                    return
                end
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(fn) or fn)
    end
    end)
end
track(lp.OnTeleport:Connect(function(st)
    if blockTp then log("Teletransporte detectado (" .. tostring(st) .. "). Última parte tocada: " .. tostring(lastTouched)) end
end))

------------------------------------------------------------------
-- [3] MOVIMIENTO  (glide, tpTo, watchdog, walkPath, travelTo)
------------------------------------------------------------------
local function glide(pos, speed)
    local hrp = hrpOf()
    if not hrp then return end
    local t0 = os.clock()
    local limit = (hrp.Position - pos).Magnitude / speed * 2 + 4
    while alive and not idle() and not manualBusy and os.clock() - t0 < limit do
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

local PathfindingService = game:GetService("PathfindingService")
local function near3(a, b, h, v) return hdist(a, b) <= h and math.abs(a.Y - b.Y) <= v end
local function tpTo(pos)
    local hrp = hrpOf()
    if not hrp then return end
    hrp.CFrame = CFrame.new(pos) * hrp.CFrame.Rotation
    hrp.AssemblyLinearVelocity = Vector3.zero
end
local function groundAt(pos, fallbackY)
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local ign = { lp.Character }
    for _, n in ipairs({ "Monsters", "Collectibles", "Particles" }) do
        local f = Workspace:FindFirstChild(n)
        if f then ign[#ign + 1] = f end
    end
    rp.FilterDescendantsInstances = ign
    local r = Workspace:Raycast(Vector3.new(pos.X, pos.Y + 60, pos.Z), Vector3.new(0, -300, 0), rp)
    return Vector3.new(pos.X, (r and r.Position.Y or fallbackY or pos.Y) + 3, pos.Z)
end

-- vigilante anti-atasco: salta, y si sigue sin moverse, reubica
local wd = { pos = nil, t = 0 }
local function watchdog(target)
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum then return false end
    if not wd.pos or (hrp.Position - wd.pos).Magnitude > 2 then wd.pos, wd.t = hrp.Position, os.clock() return false end
    local el = os.clock() - wd.t
    if el > 2 then hum.Jump = true end
    if el > 5 then
        logOnce("Atascado: reubicando")
        tpTo(groundAt(target, target.Y))
        wd.pos, wd.t = nil, 0
        return true
    end
    return false
end

-- camina siguiendo un camino real (escaleras, rampas); false si no pudo
local function walkPath(pos)
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum then return false end
    local ok, pth = pcall(function()
        local p = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
        p:ComputeAsync(hrp.Position, pos)
        return p
    end)
    if not ok or not pth or pth.Status ~= Enum.PathStatus.Success then return false end
    for _, wp in ipairs(pth:GetWaypoints()) do
        if not alive or idle() then return false end
        if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
        hum:MoveTo(wp.Position)
        local best, lt = math.huge, os.clock()
        while alive and not idle() do
            hrp = hrpOf()
            if not hrp then return false end
            if near3(hrp.Position, wp.Position, 4, 8) then break end
            local d = (hrp.Position - wp.Position).Magnitude
            if d < best - 1 then best, lt = d, os.clock() end
            if os.clock() - lt > 1.5 then hum.Jump = true end
            if os.clock() - lt > 3.5 then return false end
            task.wait(0.1)
        end
    end
    hrp = hrpOf()
    return hrp ~= nil and near3(hrp.Position, pos, 10, 14)
end

local function travelTo(pos)
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum then return end
    travelling = true
    if S.move == "Teleport" then
        tpTo(pos)
    elseif S.move == "Walk" then
        if not walkPath(pos) then
            local h2 = hrpOf()
            if h2 and not near3(h2.Position, pos, 10, 14) then
                logOnce("Camino bloqueado: usando vuelo")
                glide(pos, S.flySpeed)
            end
        end
    else
        glide(pos, S.flySpeed)
    end
    travelling = false
end

------------------------------------------------------------------
-- [4] CAMPOS Y TOKENS  (mejor token, patrón, sprinklers)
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

local function tokenId(p)
    local d = p:FindFirstChild("FrontDecal") or p:FindFirstChild("BackDecal")
    return d and d.Texture or "?"
end
local function idSet(str)
    local t = {}
    for id in (str or ""):gmatch("[^;]+") do t[id] = true end
    return t
end

-- TOKENS: sin prioridades. Va siempre al mas cercano dentro del field y se queda con ese
-- hasta recogerlo; si no lo logra en 3s lo ignora 6s (evita quedarse atascado).
local tokBad = setmetatable({}, { __mode = "k" })
local curTok, curTokT = nil, 0
local function pickToken(origin, fp)
    local folder = Workspace:FindFirstChild("Collectibles")
    if not folder then return nil end
    local best, bd = nil, math.huge
    local now = os.clock()
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and p.Transparency < 1 and now > (tokBad[p] or 0) and math.abs(p.Position.Y - origin.Y) < 30 then
            local ok = true
            if fp then
                local l = fp.CFrame:PointToObjectSpace(p.Position)
                ok = math.abs(l.X) <= fp.Size.X / 2 + 10 and math.abs(l.Z) <= fp.Size.Z / 2 + 10
            end
            if ok then
                local d = (p.Position - origin).Magnitude
                if d < bd then bd, best = d, p end
            end
        end
    end
    return best
end
local function nextToken(hrp, fp)
    if curTok and curTok.Parent and curTok.Transparency < 1 and os.clock() - curTokT < 3 then return curTok end
    if curTok and curTok.Parent then tokBad[curTok] = os.clock() + 6 end
    curTok = pickToken(hrp.Position, fp)
    curTokT = os.clock()
    return curTok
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
        local tk = nextToken(hrp, fp)
        if tk then
            if S.tokenMode == "Teleport" then
                hrp.CFrame = CFrame.new(tk.Position + Vector3.new(0, 2, 0))
                hrp.AssemblyLinearVelocity = Vector3.zero
            elseif not watchdog(tk.Position) then
                hum:MoveTo(tk.Position)
            end
            return
        end
    end
    genWaypoints(fp)
    local wp = wps[wpI]
    if not wp then return end
    if hdist(hrp.Position, wp) < 5 then
        wpI = wpI % #wps + 1
        wp = wps[wpI]
    end
    if not watchdog(wp) then hum:MoveTo(wp) end
end

-- cuantos sprinklers da cada tipo (el Supreme es 1 y cubre todo el mapa)
local SPR_COUNT = { Basic = 1, Silver = 2, Gold = 3, Diamond = 4, Supreme = 1 }
-- los pone juntos en el CENTRO del field para cubrirlo entero
local function placeSprinklers(fp)
    if not S.sprinklers then return end
    local g = S.sprinklerGap
    local n = SPR_COUNT[S.sprinklerType] or 1
    local layouts = {
        { Vector3.new(0, 0, 0) },
        { Vector3.new(g, 0, 0), Vector3.new(-g, 0, 0) },
        { Vector3.new(g, 0, g), Vector3.new(-g, 0, g), Vector3.new(0, 0, -g) },
        { Vector3.new(g, 0, g), Vector3.new(-g, 0, g), Vector3.new(g, 0, -g), Vector3.new(-g, 0, -g) },
    }
    local offs = layouts[n]
    STATE = "Sprinklers"
    for i = 1, n do
        if idle() or manualBusy then return end
        local w = fp.CFrame:PointToWorldSpace(offs[i])
        tpTo(groundAt(Vector3.new(w.X, fp.Position.Y, w.Z), fp.Position.Y))
        task.wait(0.5)
        local hum = humOf()
        if hum then hum.Jump = true end
        task.wait(0.35)
        fire("PlayerActivesCommand", { Name = "Sprinkler Builder" })
        task.wait(0.9)
    end
end

------------------------------------------------------------------
-- [5] COLMENA, CONVERSIÓN Y TOYS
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
    return cap > 0 and stat("Pollen") / cap * 100 >= (Q.convertPct or S.convertPct)
end
-- texto del boton de miel ("Make Honey" / "Stop Making Honey"); "" si no se pudo leer
local function makeHoneyText()
    local btn = path(lp, "PlayerGui.ScreenGui.ActivateButton")
    if not btn then return "" end
    local out = ""
    pcall(function() out = out .. " " .. btn.Text end)
    local tb = btn:FindFirstChild("TextBox")
    if tb then pcall(function() out = out .. " " .. tb.Text end) end
    return out:lower()
end

-- ===== TOYS =====
local function toyModel(name)
    local toys = Workspace:FindFirstChild("Toys")
    return toys and toys:FindFirstChild(name)
end
-- donde pararse: la plataforma del toy si existe, si no sobre el modelo
local function toyStandPos(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") and (d.Name == "Platform" or d.Name == "Circle") then
            return d.Position + Vector3.new(0, d.Size.Y / 2 + 3, 0)
        end
    end
    local ok, cf = pcall(function() return model:GetPivot() end)
    return ok and (cf.Position + Vector3.new(0, 4, 0)) or nil
end
local function useToy(name, noBack)
    local model = toyModel(name)
    local hrp = hrpOf()
    if not model or not hrp then logOnce("Toy no encontrado: " .. name) return end
    local pos = toyStandPos(model)
    if not pos then logOnce("No pude ubicar: " .. name) return end
    local back = hrp.CFrame
    hrp.CFrame = CFrame.new(pos)
    task.wait(0.6)
    fire("ToyEvent", name)
    task.wait(0.9)
    if not noBack then hrp = hrpOf() if hrp then hrp.CFrame = back end end
    log("Toy usado: " .. name)
end

-- sin los que cuestan tickets (Royal Jelly Dispenser de pago)
local DISPENSERS = { "Honey Dispenser", "Treat Dispenser", "Blueberry Dispenser", "Strawberry Dispenser",
    "Coconut Dispenser", "Glue Dispenser", "Free Royal Jelly Dispenser", "Wealth Clock" }
local function useAllDispensers()
    STATE = "Dispensers"
    for _, n in ipairs(DISPENSERS) do
        if not alive then return end
        if toyModel(n) then useToy(n) task.wait(1) end
    end
end

-- boton manual: corre en su propio hilo y pausa el bucle automatico mientras dura
local function manual(fn, ...)
    if manualBusy then log("Espera: hay otra accion manual en curso") return end
    manualBusy = true
    local a = { ... }
    local n = select("#", ...)
    task.spawn(function()
        local ok, err = pcall(fn, unpack(a, 1, n))
        manualBusy = false
        if not ok then logOnce("Accion manual: " .. tostring(err)) end
    end)
end

-- ===== ABEJAS: hatch de huevos en la colmena =====
local function hatchRound()
    local hrp, hive = hrpOf(), myHive()
    if not hrp or not hive then logOnce("Hatch: no tienes colmena") return end
    local sp = hive:FindFirstChild("SpawnPos")
    if sp and (hrp.Position - sp.Value.Position).Magnitude > 60 then
        STATE = "Yendo a la colmena"
        travelTo(sp.Value.Position + Vector3.new(0, 3, 0))
        task.wait(0.4)
    end
    STATE = "Hatch (" .. S.egg .. ")"
    for x = 1, 5 do
        for y = 1, 10 do
            if not S.hatch or not alive then return end
            fire("ConstructHiveCellFromEgg", x, y, S.egg, 1, false)
            task.wait(0.05)
        end
    end
end

-- ===== CONVERTIR MIEL =====
local function doConvert()
    local h = myHive()
    local hrp = hrpOf()
    if not h or not hrp then return end
    STATE = "Convirtiendo"
    local sp = h:FindFirstChild("SpawnPos")
    if not sp then return end
    travelTo(sp.Value.Position + Vector3.new(0, 3, 0))
    task.wait(0.6)
    local p0 = stat("Pollen")
    local tx = makeHoneyText()
    local known = tx:find("make", 1, true) or tx:find("stop", 1, true)
    -- texto legible: solo activa si dice "Make"; texto ilegible: activa igual y verifica abajo
    if not known or (tx:find("make", 1, true) and not tx:find("stop", 1, true)) then
        fire("PlayerHiveCommand", "ToggleHoneyMaking")
    end
    if not known then
        task.wait(2.5)
        if stat("Pollen") >= p0 * 0.99 then -- no bajo: ya estaba convirtiendo y lo apagamos; reactivar
            fire("PlayerHiveCommand", "ToggleHoneyMaking")
        end
    end
    local t0 = os.clock()
    while alive and not idle() and os.clock() - t0 < S.convertTimeout do
        if stat("Pollen") <= stat("Capacity") * 0.02 then break end
        task.wait(0.5)
    end
    tx = makeHoneyText()
    if tx:find("stop", 1, true) then fire("PlayerHiveCommand", "ToggleHoneyMaking") end
    task.wait(0.4)
end

------------------------------------------------------------------
-- [6] HIDDEN STICKERS
------------------------------------------------------------------
local BAD_WORDS = { "trade", "portal", "teleport", "hub", "lounge", "exit", "gate" }
local function badName(n)
    n = tostring(n):lower()
    for _, w in ipairs(BAD_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
local function collectStickers()
    local f = Workspace:FindFirstChild("HiddenStickers")
    local hrp = hrpOf()
    if not f or not hrp then log("HiddenStickers no disponible") return end
    local back = hrp.CFrame
    local list, skipped = {}, 0
    for _, p in ipairs(f:GetChildren()) do
        if p:IsA("BasePart") then
            local bad = (p.Name:lower() == "portal") or (p.Name:lower() == "tradeportal")
            if bad then skipped = skipped + 1 else list[#list + 1] = p end
        end
    end
    log("Hidden stickers: " .. #list .. " (omitidos por seguridad: " .. skipped .. ")")
    STATE = "Hidden stickers"
    Q.installTpHook()
    blockTp = true
    for _, p in ipairs(list) do
        if not alive then break end
        hrp = hrpOf()
        if not hrp then break end
        if p.Parent then
            lastTouched = p:GetFullName()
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
    task.wait(2)
    blockTp = false
end

------------------------------------------------------------------
-- [7] AUTO MOB  (recorre los fields, mata mobs, recoge su loot)
------------------------------------------------------------------
-- bosses: se ignoran siempre (Auto Mob solo ataca mobs normales)
local BOSS_WORDS = { "vicious", "tunnel", "king beetle", "coconut crab", "snail", "mondo", "commando", "stick bug", "windy" }
local function isBossName(n)
    n = tostring(n):lower()
    for _, w in ipairs(BOSS_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
local function findMonster(match)
    local f = Workspace:FindFirstChild("Monsters")
    if not f then return nil end
    for _, m in ipairs(f:GetChildren()) do
        if m.Name:lower():find(match, 1, true) then return m end
    end
end
local function mondoAlive() return findMonster("mondo") ~= nil end

local function monsterPos(m)
    local ok, p = pcall(function() return m:GetPivot().Position end)
    return ok and p or nil
end
local function isDead(m)
    if not m or not m.Parent then return true end
    local h = m:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health <= 0
end

-- true si la posicion cae dentro de un field a evitar (con margen)
function Q.inAvoid(pos)
    for _, n in ipairs(Q.AVOID) do
        local fp = fieldPart(n)
        if fp then
            local l = fp.CFrame:PointToObjectSpace(pos)
            if math.abs(l.X) <= fp.Size.X / 2 + 15 and math.abs(l.Z) <= fp.Size.Z / 2 + 15 and math.abs(l.Y) < 60 then return true end
        end
    end
    return false
end
local mobIgnore = {}
local function nearestMob(filter)
    local f = Workspace:FindFirstChild("Monsters")
    local hrp = hrpOf()
    if not f or not hrp then return nil end
    local best, bd = nil, math.huge
    for _, m in ipairs(f:GetChildren()) do
        if not isBossName(m.Name) and not isDead(m) and os.clock() > (mobIgnore[m] or 0) and (not filter or filter(m)) then
            local p = monsterPos(m)
            if p and not Q.inAvoid(p) then
                local d = (p - hrp.Position).Magnitude
                if d < bd then bd, best = d, m end
            end
        end
    end
    return best
end

-- loot del mob: todo lo cercano a donde murio (o solo ids aprendidos si "Recoger todo" esta apagado)
local function lootNear(center)
    STATE = "Recogiendo loot"
    task.wait(0.8)
    local ids = idSet(S.lootIds)
    local t0, empty, visited, got = os.clock(), 0, {}, 0
    while alive and os.clock() - t0 < 25 do
        local hrp = hrpOf()
        if not hrp then return end
        local folder = Workspace:FindFirstChild("Collectibles")
        local best, bd = nil, math.huge
        if folder then
            for _, p in ipairs(folder:GetChildren()) do
                if p:IsA("BasePart") and p.Transparency < 1 and not visited[p] then
                    local near = (p.Position - center).Magnitude
                    local want = (S.mobLootAll and near < S.lootRadius) or (ids[tokenId(p)] and near < 160)
                    if want then
                        local dd = (p.Position - hrp.Position).Magnitude
                        if dd < bd then bd, best = dd, p end
                    end
                end
            end
        end
        if not best then
            empty = empty + 1
            if empty >= 5 then break end
            task.wait(0.4)
        else
            empty = 0
            visited[best] = true
            got = got + 1
            hrp.CFrame = CFrame.new(best.Position + Vector3.new(0, 1.5, 0))
            hrp.AssemblyLinearVelocity = Vector3.zero
            task.wait(0.14)
        end
    end
    log("Loot recogido: " .. got)
end

local function fightMob(m)
    STATE = "Mob: " .. m.Name
    log("Atacando " .. m.Name)
    local start = os.clock()
    local angle = math.random() * 6.28
    local fleeUntil = 0
    local lastMp = monsterPos(m) or Vector3.zero
    local wdp, wdt = nil, os.clock()
    do
        local hrp, mp = hrpOf(), monsterPos(m)
        if hrp and mp and (hdist(hrp.Position, mp) > 60 or math.abs(hrp.Position.Y - mp.Y) > 25) then
            travelling = true
            tpTo(groundAt(Vector3.new(mp.X + S.mobSafe, mp.Y, mp.Z), mp.Y - 10))
            travelling = false
            task.wait(0.3)
        end
    end
    while alive and (S.autoMob or (Q.hunt and S.autoQuest)) and not manualBusy and not isDead(m) and os.clock() - start < 120 do
        local hrp, hum = hrpOf(), humOf()
        if not hrp or not hum or hum.Health <= 0 then break end
        local dt = RunService.Heartbeat:Wait()
        local mp = monsterPos(m)
        if not mp then break end
        lastMp = mp
        if hum.Health / math.max(hum.MaxHealth, 1) * 100 < S.mobFlee then fleeUntil = os.clock() + 3 end
        if S.mobMode == "Flotar" then
            local h = S.mobHover + (os.clock() < fleeUntil and 15 or 0)
            hrp.CFrame = CFrame.new(mp.X, mp.Y + h, mp.Z)
            hrp.AssemblyLinearVelocity = Vector3.zero
        else
            local R = S.mobSafe + (os.clock() < fleeUntil and 20 or 0)
            angle = angle + (35 / R) * dt
            local tgt = Vector3.new(mp.X + math.cos(angle) * R, mp.Y, mp.Z + math.sin(angle) * R)
            if hum.WalkSpeed < 50 then hum.WalkSpeed = 50 end
            if not wdp or (hrp.Position - wdp).Magnitude > 3 then
                wdp, wdt = hrp.Position, os.clock()
            elseif os.clock() - wdt > 2.5 then
                hum.Jump = true
                tpTo(groundAt(tgt, hrp.Position.Y))
                wdp, wdt = nil, os.clock()
            end
            hum:MoveTo(tgt)
        end
    end
    if isDead(m) then
        log(m.Name .. " muerto")
        lootNear(lastMp)
    else
        mobIgnore[m] = os.clock() + 60
        log(m.Name .. " abandonado")
    end
end

-- recorrido por todos los fields (sin Stump Field por el snail ni Coconut Field por el Coconut Crab)
local mobIdx = 0
local function tourFields()
    local out = {}
    for _, n in ipairs(FIELD_NAMES) do if n ~= "Stump Field" and n ~= "Coconut Field" then out[#out + 1] = n end end
    return out
end
local function mobStep(filter)
    local m = nearestMob(filter)
    if m then fightMob(m) return true end
    local names = tourFields()
    mobIdx = mobIdx % #names + 1
    local fp = fieldPart(names[mobIdx])
    if not fp then return true end
    STATE = "Mob: recorriendo " .. names[mobIdx]
    travelTo(Vector3.new(fp.Position.X, fp.Position.Y + 4, fp.Position.Z))
    local t0 = os.clock()
    while alive and (S.autoMob or (Q.hunt and S.autoQuest)) and not manualBusy and os.clock() - t0 < S.mobDwell do
        if nearestMob(filter) then break end
        task.wait(0.3)
    end
    return true
end

------------------------------------------------------------------
-- [8] QUESTS  (lee la UI en inglés; respaldo en español)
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

Q.MOB_KEYS = { -- texto de la quest -> pedazo del nombre del monstruo en Workspace.Monsters
    { "ladybug", "ladybug" }, { "mariquita", "ladybug" },
    { "rhino", "rhino" }, { "rinoceronte", "rhino" },
    { "spider", "spider" }, { "ara\195\177a", "spider" },
    { "scorpion", "scorpion" }, { "escorpi", "scorpion" },
    { "mantis", "mantis" },
}
-- espera minima entre intentos de cada dispenser (estimada: ajusta si el tuyo tarda mas/menos)
Q.DISP_MIN = { ["Glue Dispenser"] = 1800, ["Blueberry Dispenser"] = 900, ["Strawberry Dispenser"] = 900, ["Coconut Dispenser"] = 900 }

local function parseTask(raw)
    local text = raw:gsub("<[^>]->", "")
    local low = text:lower()
    local t = { raw = text, kind = "unsup" }
    local cur, mx = text:match("([%d,]+)%s*/%s*([%d,]+)")
    if cur then t.cur, t.max = num(cur), num(mx) end
    -- completa = el juego pone "Complete!" al final, o el progreso ya llego al maximo
    t.done = low:match("complet%a*!") ~= nil or (t.cur ~= nil and t.max ~= nil and t.max > 0 and t.cur >= t.max)
    if low:find("defeat", 1, true) or low:find("derrota", 1, true) or low:find("%f[%a]kill") or low:find("%f[%a]mata") then
        t.kind = "skip" -- bosses: se ignoran
        for _, bn in ipairs({ "tunnel bear", "king beetle", "coconut crab", "snail", "commando chick", "vicious bee", "mondo chick", "werewolf" }) do
            if low:find(bn, 1, true) then t.boss = true break end
        end
        if not t.boss then -- mob normal: lo hace el recorrido de mobs de la quest (cada qMobEvery s)
            t.kind = "mob"
            local words, seen = {}, {}
            for _, k in ipairs(Q.MOB_KEYS) do
                if low:find(k[1], 1, true) and not seen[k[2]] then seen[k[2]] = true words[#words + 1] = k[2] end
            end
            if #words > 0 then t.mobs = words end
        end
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
    elseif low:find("token", 1, true) or low:find("ficha", 1, true) then t.kind = "token"
    elseif low:find("honey", 1, true) or low:find("miel", 1, true) then t.kind = "honey" end
    -- "Pollen with Bombs / the Spark Staff / the Sticker-Seeker..." y tokens de habilidades raras
    -- no se consiguen farmeando un field: se ignoran para no quedarse atascado
    if (t.kind == "pollen" or t.kind == "goo" or t.kind == "token" or t.kind == "honey")
        and (low:find("pollen with", 1, true) or low:find("pollen using", 1, true)
            or low:find("honey with", 1, true) or low:find("honey using", 1, true)
            or low:find("duped", 1, true) or low:find("tokens from sparkles", 1, true)) then
        t.kind = "skip"
    end
    if t.kind == "pollen" or t.kind == "goo" or t.kind == "token" then
        t.field = findField(low)
        t.color = colorOf(low)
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

local seenDone = {}
local function readQuests()
    local out = {}
    local root = path(lp, "PlayerGui.ScreenGui.Menus.Children.Quests.Content.Frame")
    if not root then logOnce("No encuentro la UI de Quests (cambio la ruta o aun no carga)") return out end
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
local blocked, stall = {}, { key = nil, raw = nil, since = 0 }
-- la clave se calcula una sola vez por tarea (antes se recalculaba ~25 veces por segundo)
local function taskKey(t)
    if t.key then return t.key end
    local base = t.raw:gsub("%s+", " "):gsub("[%d,]+ ?/ ?[%d,]+", ""):gsub("[Cc]omplete!", ""):gsub("%s+", " ")
    t.key = (t.title or "") .. "|" .. base
    return t.key
end
-- tareas que el script sabe hacer
local function isDoable(t)
    return (t.kind == "dispenser" and S.qDisp) or (t.kind == "pollen" and S.qPollen)
        or (t.kind == "goo" and S.qGoo) or (t.kind == "token" and S.qToken)
        or (t.kind == "mob" and S.qMob) or (t.kind == "honey" and S.qHoney)
end
local function isBlocked(t)
    local k = taskKey(t)
    return blocked[k] and blocked[k] > os.clock()
end
local function questList()
    local list, idx = {}, {}
    for _, t in ipairs(Q.tasks) do
        local ti = t.title or "?"
        if not idx[ti] then idx[ti] = #list + 1 list[#list + 1] = { title = ti, tasks = {} } end
        local q = list[idx[ti]]
        q.tasks[#q.tasks + 1] = t
    end
    return list
end
local function pendingDoable(q)
    local n = 0
    for _, t in ipairs(q.tasks) do
        if not t.done and isDoable(t) and not isBlocked(t) then n = n + 1 end
    end
    return n
end
local function allDone(q)
    for _, t in ipairs(q.tasks) do if not t.done then return false end end
    return true
end
local function onlyBossesLeft(q)
    for _, t in ipairs(q.tasks) do
        if not t.done and not t.boss then return false end
    end
    return true
end

-- Se queda en UNA quest hasta completarla. Solo pasa a la siguiente si la completa
-- o si lo que queda son tareas que no puede hacer (bosses de respawn largo, etc.)
-- Devuelve la tarea de farmeo a hacer. Las de matar mobs NO se devuelven aqui:
-- las hace Q.huntMobs cada qMobEvery segundos (ver questStep).
local function pickTask()
    Q.focusQ = nil
    local list = questList()
    local focus
    for _, q in ipairs(list) do if q.title == Q.focus then focus = q end end
    if focus and pendingDoable(focus) == 0 then
        if allDone(focus) then
            Q.needTurnIn, Q.turnInTitle = true, focus.title
            log("Quest completa: " .. focus.title)
        elseif onlyBossesLeft(focus) then
            log("Quest " .. focus.title .. ": solo quedan bosses de respawn largo, paso a la siguiente")
        else
            log("Quest " .. focus.title .. ": solo quedan tareas que el script no hace, paso a la siguiente")
        end
        Q.focus, focus = nil, nil
    elseif not focus then
        Q.focus = nil
    end
    if not focus then
        for _, q in ipairs(list) do
            if pendingDoable(q) > 0 then
                focus, Q.focus = q, q.title
                log("Quest actual: " .. q.title)
                break
            end
        end
    end
    if not focus then return nil end
    Q.focusQ = focus
    local best, bestRank
    for _, t in ipairs(focus.tasks) do
        if not t.done and not isBlocked(t) then
            local rank
            if t.kind == "dispenser" and S.qDisp and os.clock() > (dispTry[t.toy] or 0) then rank = 1
            elseif t.kind == "pollen" and S.qPollen then rank = 3
            elseif t.kind == "goo" and S.qGoo then rank = 3
            elseif t.kind == "token" and S.qToken then rank = 3
            elseif t.kind == "honey" and S.qHoney then rank = 3 end
            if rank and (not bestRank or rank < bestRank) then best, bestRank = t, rank end
        end
    end
    return best
end

-- ===== OSOS: entregar y pedir =====
local lastPool = 0
function Q.markedBears()
    local n = 0
    for _, b in ipairs(BEARS) do if S[b.key] then n = n + 1 end end
    return n
end
function Q.titleSet()
    local s = {}
    local ok, list = pcall(readQuests)
    if ok then for _, t in ipairs(list) do s[t.title or "?"] = true end end
    return s
end
-- onlyTitle: titulo de la quest recien completada. Si ya se que oso la da, voy solo a ese
local function poolCycle(onlyTitle)
    local want = onlyTitle and Q.bearOf[onlyTitle]
    if want and not S[want] then want = nil end
    for _, b in ipairs(BEARS) do
        if not alive then return end
        if S[b.key] and (not want or b.key == want) then
            local npc = path(Workspace, "NPCs." .. b.npc)
            local pl = npc and (npc:FindFirstChild("Platform") or npc.PrimaryPart or npc:FindFirstChildWhichIsA("BasePart", true))
            if pl then
                STATE = "Quest: " .. b.label
                local before = Q.titleSet()
                local dest = pl.Position + Vector3.new(0, 4, 0)
                if idle() then tpTo(dest) else travelTo(dest) end
                task.wait(0.6)
                for _, pool in ipairs(b.pools) do
                    if b.npc == "Bucko Bee" then fire("UpdatePlayerNPCState", "Bucko Bee", 2, "Finish") end
                    fire("CompleteQuestFromPool", pool)
                    task.wait(0.5)
                    if b.npc == "Bucko Bee" then fire("UpdatePlayerNPCState", "Bucko Bee", 2, "Start") end
                    fire("GiveQuestFromPool", pool)
                    task.wait(0.8)
                end
                -- aprender: lo que aparece o desaparece despues de visitar al oso es de ese oso
                task.wait(1.2)
                local after = Q.titleSet()
                for ti in pairs(before) do if not after[ti] then Q.bearOf[ti] = b.key end end
                for ti in pairs(after) do if not before[ti] then Q.bearOf[ti] = b.key end end
            else
                logOnce("NPC no encontrado: " .. b.npc)
            end
        end
    end
    local ok, res = pcall(readQuests) -- refresca la lista ya, sin esperar al lector de 3 s
    if ok then Q.tasks = res end
    -- si el oso aprendido no la entrego (la quest sigue ahi), olvidarlo y reintentar con todos (max 2 veces)
    if onlyTitle and want and ok then
        for _, t in ipairs(res) do
            if t.title == onlyTitle then
                Q.bearOf[onlyTitle] = nil
                Q.retry[onlyTitle] = (Q.retry[onlyTitle] or 0) + 1
                if Q.retry[onlyTitle] <= 2 then Q.needTurnIn, Q.turnInTitle = true, nil end
                break
            end
        end
    end
end

local function doDispenser(t)
    dispTry[t.toy] = os.clock() + math.max(S.dispRetry, Q.DISP_MIN[t.toy] or 0)
    STATE = "Dispenser: " .. t.toy
    useToy(t.toy)
end

-- ===== MOBS DE LA QUEST: recorrido cada qMobEvery s (independiente de Auto Mob) =====
function Q.pendingMob()
    local f = Q.focusQ
    if not f or not S.qMob then return nil end
    for _, t in ipairs(f.tasks) do
        if t.kind == "mob" and not t.done and not isBlocked(t) then return t end
    end
end
function Q.mobFilter(words)
    return function(m)
        if not words then return true end
        local n = m.Name:lower()
        for _, w in ipairs(words) do if n:find(w, 1, true) then return true end end
        return false
    end
end
function Q.huntMobs(t)
    local key, before = taskKey(t), t.cur or 0
    local filter = Q.mobFilter(t.mobs)
    local t0 = os.clock()
    log("Quest: recorrido de mobs con Auto Mob (" .. (t.mobs and table.concat(t.mobs, "/") or "cualquiera") .. ")")
    Q.hunt = true
    local ok, err = pcall(function()
        while alive and S.autoQuest and not manualBusy and os.clock() - t0 < S.qMobMax do
            mobStep(filter) -- la misma rutina de Auto Mob (recorre fields sin Stump ni Coconut, pelea, recoge loot)
            task.wait()
        end
    end)
    Q.hunt = false
    if not ok then logOnce("Recorrido de mobs: " .. tostring(err)) end
    -- anti-atasco de mobs: 3 recorridos seguidos sin avance -> se salta la tarea 30 min
    task.wait(1)
    local okr, res = pcall(readQuests)
    if okr then
        local fresh
        for _, x in ipairs(res) do if taskKey(x) == key then fresh = x break end end
        if fresh and not fresh.done and (fresh.cur or 0) <= before then
            Q.fails[key] = (Q.fails[key] or 0) + 1
            if Q.fails[key] >= 3 then
                Q.fails[key] = 0
                blocked[key] = os.clock() + 30 * 60
                log("Mobs sin avance en 3 recorridos, salto la tarea 30 min: " .. (t.raw:gsub("%s+", " ")):sub(1, 70))
            end
        else
            Q.fails[key] = 0
        end
    end
end

local lastGlue, lastPollenSeen = 0, 0
local lastExtract = {}
local function questStep()
    Q.convertPct = nil
    local tk = pickTask()
    Q.cur = tk
    -- entregar quest completada
    if Q.needTurnIn then
        if not S.poolAll or Q.markedBears() == 0 then
            Q.needTurnIn = false
            logOnce("Quest completa pero NO se entrega: activa 'Osos: entregar y pedir' y marca al menos un oso")
        elseif os.clock() - lastPool > 10 then
            Q.needTurnIn = false
            lastPool = os.clock()
            poolCycle(Q.turnInTitle)
            return "handled"
        end -- si aun no pasaron 10 s se conserva el aviso y se reintenta en el siguiente ciclo
    end
    -- recorrido de mobs de la quest (cada qMobEvery s)
    local mt = Q.pendingMob()
    if mt and os.clock() - Q.lastHunt > S.qMobEvery then
        Q.lastHunt = os.clock()
        Q.huntMobs(mt)
        return "handled"
    end
    if not tk then
        -- hay quest en curso pero nada que farmear ahora (dispenser en cooldown / esperando mobs):
        -- farmea el field de quest en vez del de la pestana Farm
        if Q.focusQ then return defaultField(), false end
        if S.poolAll and Q.markedBears() > 0 and os.clock() - lastPool > 60 then lastPool = os.clock() poolCycle() return "handled" end
        return nil
    end
    if tk.kind == "dispenser" then doDispenser(tk) return "handled" end
    -- quest de honey: convierte antes (a ~60%) para que la miel suba mas rapido
    if tk.kind == "honey" then Q.convertPct = math.min(S.convertPct, 60) end
    -- polen de un color (rojo/azul): usa el Extract de ese color (Blue Extract / Red Extract)
    local extract
    if tk.kind == "pollen" and S.qExtract and (tk.color == "red" or tk.color == "blue") then
        extract = tk.color == "red" and "Red Extract" or "Blue Extract"
    end
    return taskField(tk), tk.kind == "goo", extract
end

task.spawn(function()
    while alive do
        local ok, res = pcall(readQuests)
        if ok then
            Q.tasks = res
            -- si la tarea actual no avanza en qSkipIdle minutos, se salta 30 min
            local cur = Q.cur
            if cur and cur.kind ~= "dispenser" and S.qSkipIdle > 0 then
                local k = taskKey(cur)
                local fresh
                for _, t in ipairs(res) do if taskKey(t) == k then fresh = t break end end
                if fresh and not fresh.done then
                    if stall.key ~= k or stall.raw ~= fresh.raw then
                        stall.key, stall.raw, stall.since = k, fresh.raw, os.clock()
                    elseif os.clock() - stall.since > S.qSkipIdle * 60 then
                        blocked[k] = os.clock() + 30 * 60
                        stall.key = nil
                        log("Tarea sin avance, la salto 30 min: " .. (fresh.raw:gsub("%s+", " ")):sub(1, 70))
                    end
                else
                    stall.key = nil
                end
            end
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
-- [9] CEREBRO  (farm + step = bucle principal, auto dig)
------------------------------------------------------------------
local lastClaim, lastSticker, lastHatch = 0, -math.huge, -math.huge
local fieldFails = {}
local function farm(fieldName, glue, extract)
    local fp = fieldPart(fieldName)
    if not fp then logOnce("Field no encontrado: " .. tostring(fieldName)) task.wait(1) return end
    if not inField(fp, 10) then
        STATE = "Yendo a " .. fieldName
        local dest = Vector3.new(fp.Position.X, fp.Position.Y + 4, fp.Position.Z)
        travelTo(dest)
        task.wait(0.4)
        if not inField(fp, 10) then
            fieldFails[fieldName] = (fieldFails[fieldName] or 0) + 1
            if fieldFails[fieldName] >= 2 then
                logOnce("No llego caminando a " .. fieldName .. ": teletransporte")
                tpTo(dest)
                task.wait(0.4)
            end
        else
            fieldFails[fieldName] = 0
        end
        if inField(fp, 10) then placeSprinklers(fp) end
        wpKey = nil
        return
    end
    STATE = "Farmeando " .. fieldName
    if glue and os.clock() - lastGlue > S.glueEvery then
        lastGlue = os.clock()
        fire("PlayerActivesCommand", { Name = S.gooItem })
    end
    if extract and os.clock() - (lastExtract[extract] or -math.huge) > S.extractEvery then
        lastExtract[extract] = os.clock()
        fire("PlayerActivesCommand", { Name = extract })
    end
    farmTick(fp)
end

local function step()
    if idle() then STATE = "Detenido" return end
    if manualBusy then task.wait(0.3) return end
    if not S.autoQuest then Q.convertPct = nil end
    local hrp, hum = hrpOf(), humOf()
    if not hrp or not hum or hum.Health <= 0 then STATE = "Esperando personaje" task.wait(1) return end
    if S.claimHive and not myHive() and os.clock() - lastClaim > 20 then
        lastClaim = os.clock()
        claimHive()
    end
    if S.convert and (S.farm or S.autoQuest or S.autoMob) and needConvert() then doConvert() return end
    if S.hatch and os.clock() - lastHatch > S.hatchDelay then
        lastHatch = os.clock()
        hatchRound()
        return
    end
    if S.autoSticker and os.clock() - lastSticker > S.stickerMin * 60 then
        lastSticker = os.clock()
        collectStickers()
        return
    end
    if S.autoMob and mobStep() then return end
    local fieldName, glue, extract
    if S.autoQuest then
        local r1, r2, r3 = questStep()
        if r1 == "handled" then return end
        fieldName, glue, extract = r1, r2, r3
    end
    if not (S.farm or S.autoQuest) then STATE = "En espera" return end
    farm(fieldName or S.field, glue, extract)
end

task.spawn(function()
    while alive do
        local ok, err = pcall(step)
        if not ok then logOnce("Error: " .. tostring(err)) task.wait(1) end
        task.wait(0.04)
    end
end)

-- auto comprar huevo Basic (si la miel supera la reserva)
task.spawn(function()
    while alive do
        if S.buyEgg and stat("Honey") > S.honeyReserve then
            fire("ItemPackageEvent", "Purchase", { Type = "Basic", Amount = 1, Category = "Eggs" })
        end
        task.wait(5)
    end
end)

-- auto dig
task.spawn(function()
    while alive do
        if S.autoDig and (S.farm or S.autoQuest or S.autoMob) then
            local c = lp.Character
            if c and not c:FindFirstChildOfClass("Tool") then
                local tool = lp.Backpack and lp.Backpack:FindFirstChildOfClass("Tool")
                local hum = humOf()
                if tool and hum then pcall(function() hum:EquipTool(tool) end) end
            end
            fire("ToolCollect")
            local tool = c and c:FindFirstChildOfClass("Tool")
            if tool then pcall(function() tool:Activate() end) end
        end
        task.wait(0.11)
    end
end)

------------------------------------------------------------------
-- [10] SISTEMA  (player, anti-AFK, reconexión, ESP, webhook)
------------------------------------------------------------------
track(RunService.Heartbeat:Connect(function()
    local hum = humOf()
    if not hum then return end
    if S.walkOn then hum.WalkSpeed = S.walkSpeed end
    if S.jumpOn then hum.UseJumpPower = true; hum.JumpPower = S.jumpPower end
    if S.god then pcall(function() hum.MaxHealth = math.huge; hum.Health = math.huge end) end
end))
track(RunService.Stepped:Connect(function()
    if S.noclip or travelling or Q.hunt then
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

local function rejoin() allowTp = true pcall(function() TeleportService:Teleport(game.PlaceId, lp) end) end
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
-- [11] UI BASE  (ventana, barra lateral, componentes)
------------------------------------------------------------------
local C = {
    bg = Color3.fromRGB(5, 3, 11), panel = Color3.fromRGB(9, 6, 19), item = Color3.fromRGB(16, 11, 31),
    item2 = Color3.fromRGB(31, 19, 58), stroke = Color3.fromRGB(96, 44, 180), accent = Color3.fromRGB(178, 82, 255),
    accent2 = Color3.fromRGB(112, 40, 255), off = Color3.fromRGB(38, 28, 62), text = Color3.fromRGB(238, 231, 255),
    sub = Color3.fromRGB(138, 122, 184), bad = Color3.fromRGB(255, 72, 124),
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

local WIN_W, WIN_H = 640, 370
local main = new("Frame", { Size = UDim2.fromOffset(WIN_W, WIN_H), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, BorderSizePixel = 0, ClipsDescendants = true }, gui)
corner(main, 12)
do
    local st = strokeOf(main, Color3.new(1, 1, 1), 1.5, 0.15)
    grad(st, C.accent, Color3.fromRGB(70, 20, 140), 45)
    grad(main, Color3.fromRGB(8, 5, 16), Color3.fromRGB(20, 7, 40), 90)
end
local uiScale = new("UIScale", {}, main)
do
    local cam = Workspace.CurrentCamera
    if cam then
        local vp = cam.ViewportSize
        uiScale.Scale = math.clamp(math.min(vp.X / (WIN_W + 40), vp.Y / (WIN_H + 40)), 0.6, 1)
    end
end

local header = new("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.panel, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, main)
local hl = new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, header)
grad(hl, C.accent, C.accent2, 0)
new("TextLabel", { Size = UDim2.fromOffset(200, 36), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
    Text = "◆ VOID HUB  <font color=\"#8A7AB8\" size=\"11\">Bee Swarm  v5.2</font>", RichText = true, TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left }, header)

local function headerBtn(text, xoff, color)
    local b = new("TextButton", { Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, xoff, 0, 7), BackgroundColor3 = C.item2,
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
    BackgroundColor3 = Color3.new(1, 1, 1), Text = "◆", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBlack,
    TextSize = 20, BorderSizePixel = 0, AutoButtonColor = false }, gui)
corner(launcher, 21)
grad(launcher, C.accent, Color3.fromRGB(60, 15, 120), 45)
strokeOf(launcher, C.accent, 2, 0.1)
makeDraggable(launcher, launcher, function() main.Visible = not main.Visible end)
track(UIS.InputBegan:Connect(function(i, gp)
    if not gp and i.KeyCode == Enum.KeyCode.RightControl then main.Visible = not main.Visible end
end))

local FOOT_H = 26
local sidebar = new("Frame", { Size = UDim2.new(0, 112, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(0, 36),
    BackgroundColor3 = C.panel, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, main)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, sidebar)
local content = new("Frame", { Size = UDim2.new(1, -113, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(113, 36),
    BackgroundTransparency = 1 }, main)
new("Frame", { Size = UDim2.new(0, 1, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(112, 36), BackgroundColor3 = C.stroke,
    BackgroundTransparency = 0.5, BorderSizePixel = 0 }, main)
local pageTitle = new("TextLabel", { Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(14, 6), BackgroundTransparency = 1,
    Text = "Farm", TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }, content)
local pageSub = new("TextLabel", { Size = UDim2.new(1, -20, 0, 14), Position = UDim2.fromOffset(14, 27), BackgroundTransparency = 1,
    Text = "", TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, content)
local footer = new("Frame", { Size = UDim2.new(1, 0, 0, FOOT_H), Position = UDim2.new(0, 0, 1, -FOOT_H),
    BackgroundColor3 = C.panel, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, main)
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
local SUBS = { Farm = "Farmea y convierte miel solo", Quests = "Completa las quests por ti", Mob = "Mata mobs recorriendo los fields",
    Items = "Stickers, convertidores, dispensers y abejas", Player = "Movimiento, teleports y extras",
    Config = "Conexión, guardado y avisos", Log = "Lo que está haciendo el script" }
local TABS = { { "Farm", "✿" }, { "Quests", "☰" }, { "Mob", "⚔" }, { "Items", "◈" }, { "Player", "☻" }, { "Config", "⚙" }, { "Log", "≡" } }
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    pageTitle.Text = name
    pageSub.Text = SUBS[name] or ""
    for n, t in pairs(tabBtns) do
        local on = (n == name)
        tween(t.btn, 0.18, { BackgroundTransparency = on and 0 or 1 })
        tween(t.bar, 0.18, { Size = on and UDim2.fromOffset(3, 18) or UDim2.fromOffset(3, 0) })
        t.lbl.TextColor3 = on and C.text or C.sub
        t.ico.TextColor3 = on and C.accent or C.sub
    end
end
for _, tab in ipairs(TABS) do
    local name, icon = tab[1], tab[2]
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.item2, BackgroundTransparency = 1,
        Text = "", AutoButtonColor = false, BorderSizePixel = 0 }, sidebar)
    corner(b, 8)
    local bar = new("Frame", { Size = UDim2.fromOffset(3, 0), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0),
        BackgroundColor3 = C.accent, BorderSizePixel = 0 }, b)
    corner(bar, 2)
    local ico = new("TextLabel", { Size = UDim2.fromOffset(24, 30), Position = UDim2.fromOffset(8, 0), BackgroundTransparency = 1, Text = icon,
        TextSize = 15, Font = Enum.Font.GothamBold, TextColor3 = C.sub }, b)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(34, 0), BackgroundTransparency = 1,
        Text = name, TextColor3 = C.sub, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, b)
    b.MouseButton1Click:Connect(function() showPage(name) end)
    tabBtns[name] = { btn = b, lbl = lbl, bar = bar, ico = ico }
    local p = new("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -52), Position = UDim2.fromOffset(8, 48), BackgroundTransparency = 1,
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
local GREEN = Color3.fromRGB(80, 230, 140)
local function card(page, h)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = C.item, BorderSizePixel = 0 }, page)
    corner(f, 8)
    strokeOf(f, C.stroke, 1, 0.6)
    return f
end
local function section(page, text)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, BorderSizePixel = 0 }, page)
    local bar = new("Frame", { Size = UDim2.fromOffset(3, 12), Position = UDim2.fromOffset(2, 8), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, f)
    corner(bar, 2)
    new("TextLabel", { Size = UDim2.new(1, -14, 1, 0), Position = UDim2.fromOffset(12, 2), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, f)
end
local function note(page, text)
    new("TextLabel", { Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = text,
        TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, page)
end
-- toggle(pagina, titulo, clave, callback, descripcion corta, destacado)
local function toggle(page, text, key, cb, desc, big)
    local rowH = big and 52 or (desc and 42 or 32)
    local row = card(page, rowH)
    if big then strokeOf(row, C.accent, 1.5, 0.35) end
    local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    local ty = desc and (big and 8 or 5) or 0
    new("TextLabel", { Size = UDim2.new(1, -64, 0, desc and 20 or rowH), Position = UDim2.fromOffset(12, ty), BackgroundTransparency = 1,
        Text = text, TextColor3 = C.text, Font = big and Enum.Font.GothamBold or Enum.Font.GothamMedium, TextSize = big and 14 or 12,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    if desc then
        new("TextLabel", { Size = UDim2.new(1, -64, 0, 14), Position = UDim2.fromOffset(12, ty + 20), BackgroundTransparency = 1,
            Text = desc, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd }, row)
    end
    local sw = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10), BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    corner(sw, 10)
    local glow = strokeOf(sw, C.accent, 1.5, 1)
    local knob = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
    corner(knob, 8)
    flagViews[key] = flagViews[key] or {}
    table.insert(flagViews[key], function(v)
        tween(sw, 0.15, { BackgroundColor3 = v and C.accent2 or C.off })
        tween(glow, 0.15, { Transparency = v and 0.1 or 1 })
        tween(knob, 0.15, { Position = v and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2) })
    end)
    if cb and not flagCb[key] then flagCb[key] = cb end
    btn.MouseButton1Click:Connect(function()
        local want = not S[key]
        setFlag(key, want)
        if key == "noclip" and not want and S[key] then log("Noclip bloqueado: Auto Mob lo necesita") end
    end)
    setFlag(key, S[key], true)
end
local function button(page, text, fn, primary)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = primary and C.accent2 or C.item2, Text = text, TextColor3 = C.text,
        Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0, AutoButtonColor = true }, page)
    corner(b, 8)
    strokeOf(b, C.accent, 1, 0.55)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(fn)
        if not ok then logOnce("Botón: " .. tostring(err)) end
    end)
end
local function choice(page, text, key, options, cb)
    local row = card(page, 32)
    local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
    new("TextLabel", { Size = UDim2.new(0.45, -8, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local val = new("TextLabel", { Size = UDim2.new(0.55, -14, 1, 0), Position = UDim2.new(0.45, 0, 0, 0), BackgroundTransparency = 1,
        Text = tostring(S[key]) .. "  ›", TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd }, row)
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
    local fill = new("Frame", { Size = UDim2.new(r0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, bar)
    corner(fill, 3)
    grad(fill, C.accent2, C.accent, 0)
    local knob = new("Frame", { Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(r0, 0, 0.5, 0),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2 }, bar)
    corner(knob, 6)
    strokeOf(knob, C.accent, 2, 0)
    local dragging = false
    local function scroller() return f:FindFirstAncestorOfClass("ScrollingFrame") end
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
            local sf = scroller()
            if sf then sf.ScrollingEnabled = false end
            setX(i.Position.X)
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setX(i.Position.X) end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            local sf = scroller()
            if sf then sf.ScrollingEnabled = true end
            saveCfg()
        end
    end))
end
local function textInput(page, text, key, ph)
    local row = card(page, 32)
    new("TextLabel", { Size = UDim2.new(0, 70, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local tb = new("TextBox", { Size = UDim2.new(1, -92, 0, 22), Position = UDim2.fromOffset(80, 5), BackgroundColor3 = C.bg, Text = S[key],
        PlaceholderText = ph or "", TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 11,
        ClearTextOnFocus = false, BorderSizePixel = 0, TextXAlignment = Enum.TextXAlignment.Left }, row)
    corner(tb, 4)
    tb.FocusLost:Connect(function() S[key] = tb.Text; saveCfg() end)
end
local function numInput(page, text, key)
    local row = card(page, 32)
    new("TextLabel", { Size = UDim2.new(0.55, -8, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local tb = new("TextBox", { Size = UDim2.new(0.45, -18, 0, 22), Position = UDim2.new(0.55, 0, 0, 5), BackgroundColor3 = C.bg,
        Text = tostring(S[key]), TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 11, ClearTextOnFocus = false,
        BorderSizePixel = 0 }, row)
    corner(tb, 4)
    tb.FocusLost:Connect(function()
        local n = tonumber((tb.Text:gsub(",", "")))
        if n then S[key] = n saveCfg() end
        tb.Text = tostring(S[key])
    end)
end
-- seccion plegable "Avanzado": devuelve el contenedor donde se agregan los controles
local function advanced(page, title)
    local wrap = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, BorderSizePixel = 0 }, page)
    new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, wrap)
    local head = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = C.item2, BackgroundTransparency = 0.45, Text = "",
        AutoButtonColor = false, BorderSizePixel = 0 }, wrap)
    corner(head, 8)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -14, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = "",
        TextColor3 = C.sub, Font = Enum.Font.GothamMedium, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, head)
    local body = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        BorderSizePixel = 0, Visible = false }, wrap)
    new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, body)
    local function paint() lbl.Text = (body.Visible and "▾  " or "▸  ") .. title end
    paint()
    head.MouseButton1Click:Connect(function() body.Visible = not body.Visible paint() end)
    return body
end

-- estado en el header
local statusLbl = new("TextLabel", { Size = UDim2.fromOffset(150, 36), Position = UDim2.new(1, -224, 0, 0), BackgroundTransparency = 1,
    Text = "○ Detenido", TextColor3 = C.sub, Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right }, header)
task.spawn(function()
    while alive do
        local on = not idle()
        statusLbl.Text = on and "● Activo" or "○ Detenido"
        statusLbl.TextColor3 = on and GREEN or C.sub
        task.wait(0.5)
    end
end)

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

------------------------------------------------------------------
-- [12] UI PÁGINAS  (lo esencial arriba; lo técnico dentro de "Avanzado")
------------------------------------------------------------------

-- ✿ FARM ----------------------------------------------------------
local P, A = pages.Farm, nil
section(P, "Farmear")
toggle(P, "Auto Farm", "farm", function(v) if v then setFlag("autoMob", false, true) end end,
    "Farmea, recoge tokens y convierte miel solo", true)
choice(P, "Field", "field", FIELD_NAMES)
choice(P, "Tus sprinklers", "sprinklerType", { "Basic", "Silver", "Gold", "Diamond", "Supreme" })
section(P, "Automático")
toggle(P, "Recoger tokens", "tokens", nil, "Va siempre al token más cercano")
toggle(P, "Convertir miel", "convert", nil, "Vuelve a tu colmena cuando el saco se llena")
toggle(P, "Reclamar colmena", "claimHive", nil, "Toma una colmena libre si no tienes")
toggle(P, "Poner sprinklers", "sprinklers", nil, "Los deja en el centro del field al llegar")
A = advanced(P, "Avanzado")
toggle(A, "Auto Dig", "autoDig", nil, "Cava solo con tu herramienta")
choice(A, "Recoger tokens", "tokenMode", { "Caminar", "Teleport" })
choice(A, "Patrón de farmeo", "pattern", { "Snake", "Spiral", "Random" }, function() wpKey = nil end)
slider(A, "Cobertura del field (%)", "spread", 20, 100, function() wpKey = nil end)
slider(A, "Convertir al (%)", "convertPct", 50, 100)
slider(A, "Separación de sprinklers", "sprinklerGap", 0, 12)
choice(A, "Viaje entre zonas", "move", { "Teleport", "Fly", "Walk" })
slider(A, "Velocidad de vuelo", "flySpeed", 40, 200)

-- ☰ QUESTS --------------------------------------------------------
P = pages.Quests
section(P, "Quests")
toggle(P, "Auto Quest", "autoQuest", function(v) if v then setFlag("farm", false, true) setFlag("autoMob", false, true) end end,
    "Hace las quests de farmeo que tengas", true)
toggle(P, "Osos: entregar y pedir", "poolAll", nil, "Pasa por los osos marcados abajo")
button(P, "Entregar y pedir en los osos ahora", function() manual(poolCycle) end)
section(P, "Qué osos")
for _, b in ipairs(BEARS) do toggle(P, b.label, b.key) end
button(P, "Marcar todos los osos", function() for _, b in ipairs(BEARS) do setFlag(b.key, true) end end)
button(P, "Desmarcar todos", function() for _, b in ipairs(BEARS) do setFlag(b.key, false) end end)
note(P, "Solo osos/NPCs que dan quests. Ninguno viene marcado. Todos usan la misma rutina; si un NPC no aparece en el mapa, el Log lo avisa.")
section(P, "Qué tareas hacer")
toggle(P, "Polen", "qPollen", nil, "Farmea el field que pida la quest")
toggle(P, "Goo", "qGoo", nil, "Usa tus Gumdrops")
toggle(P, "Tokens", "qToken", nil, "Recoge los tokens que pida")
toggle(P, "Dispensers", "qDisp", nil, "Va a usar el dispenser que pida")
toggle(P, "Honey", "qHoney", nil, "Si la quest pide hacer miel, convierte más seguido")
toggle(P, "Matar mobs (rutina de Auto Mob)", "qMob", nil, "Usa la rutina de Auto Mob para los mobs que pida la quest")
slider(P, "Recorrido de mobs cada (s)", "qMobEvery", 60, 900)
slider(P, "Duración del recorrido (s)", "qMobMax", 30, 300)
toggle(P, "Extract en polen de color", "qExtract", nil, "Usa Blue/Red Extract cuando la quest pide polen azul o rojo")
slider(P, "Usar extract cada (s)", "extractEvery", 60, 900)
slider(P, "Saltar tarea sin avance (min, 0 = nunca)", "qSkipIdle", 0, 30)
note(P, "Los bosses se ignoran. Los mobs normales los mata la rutina de Auto Mob (sin Stump Field ni Coconut Field) en un recorrido cada cierto tiempo; usa los ajustes de la pestaña Mob. Para entregar quests activa \"Osos: entregar y pedir\" y marca los osos.")
A = advanced(P, "Avanzado")
choice(A, "Field si pide polen rojo", "fieldRed", { "Pepper Patch", "Rose Field" })
choice(A, "Field si pide polen azul", "fieldBlue", { "Pine Tree Forest", "Blue Flower Field" })
choice(A, "Field si pide polen blanco", "fieldWhite", { "Coconut Field", "Spider Field", "Pineapple Patch", "Pumpkin Patch" })
choice(A, "Field si no dice cuál", "fieldDefault", { "Mountain Top Field", "Pine Tree Forest", "Rose Field", "Coconut Field", "Pepper Patch", "Sunflower Field" })
textInput(A, "Item goo", "gooItem", "Gumdrops")

-- ⚔ MOB ----------------------------------------------------------
P = pages.Mob
section(P, "Matar mobs")
toggle(P, "Auto Mob", "autoMob", function(v)
    if v then setFlag("farm", false, true) setFlag("autoQuest", false, true) setFlag("noclip", true) end
end, "Recorre los fields y mata mobs (no bosses)", true)
toggle(P, "Noclip", "noclip", nil, "Lo necesita Auto Mob (también está en Player)")
choice(P, "Cómo pelear", "mobMode", { "Flotar", "Esquivar" })
section(P, "Loot")
toggle(P, "Recoger loot del mob", "mobLootAll", nil, "Agarra todo lo que cae donde muere")
A = advanced(P, "Avanzado")
slider(A, "Altura al flotar", "mobHover", 15, 45)
slider(A, "Distancia al esquivar", "mobSafe", 10, 50)
slider(A, "Retroceder si vida < (%)", "mobFlee", 10, 90)
slider(A, "Segundos en cada field", "mobDwell", 1, 15)
slider(A, "Radio de loot", "lootRadius", 15, 90)
toggle(A, "Invulnerable (experimental)", "god")
button(A, "Aprender loot importante (tokens cercanos)", function()
    local hrp = hrpOf()
    local folder = Workspace:FindFirstChild("Collectibles")
    if not hrp or not folder then return end
    local ids, added = idSet(S.lootIds), 0
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - hrp.Position).Magnitude < 40 then
            local id = tokenId(p)
            if id ~= "?" and not ids[id] then
                ids[id] = true
                S.lootIds = S.lootIds .. id .. ";"
                added = added + 1
            end
        end
    end
    saveCfg()
    log("Loot aprendido: " .. added .. " tipos")
end)
button(A, "Ver tokens cercanos (log)", function()
    local hrp = hrpOf()
    local folder = Workspace:FindFirstChild("Collectibles")
    if not hrp or not folder then return end
    local n = 0
    for _, p in ipairs(folder:GetChildren()) do
        if p:IsA("BasePart") and (p.Position - hrp.Position).Magnitude < 50 and n < 15 then
            n = n + 1
            log(p.Name .. " | " .. tokenId(p))
        end
    end
end)
button(A, "Olvidar loot aprendido", function() S.lootIds = ""; saveCfg(); log("Loot aprendido borrado") end)

-- ◈ ITEMS ---------------------------------------------------------
P = pages.Items
section(P, "Hidden stickers")
toggle(P, "Auto Hidden Stickers", "autoSticker", function(v) if v then lastSticker = -math.huge end end, "Los visita cada cierto tiempo")
button(P, "Recoger hidden stickers ahora", function() manual(collectStickers) end)
section(P, "Convertir al instante (manual)")
button(P, "Usar Micro-Converter", function() fire("PlayerActivesCommand", { Name = "Micro-Converter" }) log("Micro-Converter usado") end)
button(P, "Usar Instant Converter", function() manual(useToy, "Instant Converter") end)
section(P, "Dispensers")
button(P, "Usar todos los dispensers (gratis)", function() manual(useAllDispensers) end)
section(P, "Abejas")
toggle(P, "Auto hatch", "hatch", function(v) if v then lastHatch = -math.huge end end, "Abre huevos en tu colmena")
choice(P, "Huevo", "egg", { "Basic", "Silver", "Gold", "Diamond", "Mythic" })
toggle(P, "Comprar huevos Basic", "buyEgg", nil, "Gasta miel por encima de tu reserva")
A = advanced(P, "Avanzado")
slider(A, "Hidden stickers cada (min)", "stickerMin", 5, 120)
slider(A, "Hatch cada (s)", "hatchDelay", 15, 600)
numInput(A, "Reserva de miel", "honeyReserve")
for _, n in ipairs({ "Instant Converter B", "Instant Converter C", "Field Booster", "Blue Field Booster", "Red Field Booster",
    "Honeystorm", "Mythic Meteor Shower", "Sprout Summoner" }) do
    button(A, "Usar " .. n, function() manual(useToy, n) end)
end
for _, n in ipairs({ "Red Cannon", "Blue Cannon", "Yellow Cannon", "Blue Portal", "Red Portal" }) do
    button(A, "Ir a " .. n .. " (no vuelve)", function() manual(useToy, n, true) end)
end

-- ☻ PLAYER --------------------------------------------------------
P = pages.Player
section(P, "Movimiento")
toggle(P, "Velocidad", "walkOn", nil, "Camina más rápido")
slider(P, "Walk speed", "walkSpeed", 16, 150)
toggle(P, "Salto alto", "jumpOn")
slider(P, "Jump power", "jumpPower", 50, 200)
toggle(P, "Salto infinito", "infJump", nil, "Salta en el aire")
toggle(P, "Noclip", "noclip", nil, "Atraviesa paredes")
section(P, "Teleports")
button(P, "Ir a mi colmena", function()
    manual(function()
        local h = myHive()
        local sp = h and h:FindFirstChild("SpawnPos")
        if sp then tpTo(sp.Value.Position + Vector3.new(0, 4, 0)) else log("No tienes colmena") end
    end)
end)
choice(P, "Field", "tpField", FIELD_NAMES)
button(P, "Ir al field elegido", function()
    manual(function()
        local fp = fieldPart(S.tpField)
        if fp then tpTo(Vector3.new(fp.Position.X, fp.Position.Y + 4, fp.Position.Z)) else log("Field no encontrado") end
    end)
end)
choice(P, "Oso / NPC", "tpNpc", { "Bucko Bee", "Riley Bee", "Brown Bear", "Black Bear", "Mother Bear", "Panda Bear", "Science Bear", "Polar Bear", "Dapper Bear", "Spirit Bear", "Robo Bear", "Honey Bee", "Gummy Bear", "Bee Bear", "Onett", "Bubble Bee Man 2" })
button(P, "Ir al NPC elegido", function()
    manual(function()
        local npc = path(Workspace, "NPCs." .. S.tpNpc)
        local pl = npc and (npc:FindFirstChild("Platform") or npc.PrimaryPart)
        if pl then tpTo(pl.Position + Vector3.new(0, 4, 0)) else log("NPC no encontrado: " .. S.tpNpc) end
    end)
end)
section(P, "Ver")
toggle(P, "Resaltar monstruos", "espMonsters")
toggle(P, "Resaltar jugadores", "espPlayers")
section(P, "Sistema")
toggle(P, "Anti-AFK", "antiAfk", nil, "Evita que te saquen por inactividad")
A = advanced(P, "Avanzado")
toggle(A, "Invulnerable (experimental)", "god")
toggle(A, "Sin render 3D (ahorra batería)", "noRender", function(v) pcall(function() RunService:Set3dRenderingEnabled(not v) end) end)
slider(A, "FPS cap", "fpsCap", 15, 120, function(v) if setfpscap then pcall(setfpscap, v) end end)

-- ⚙ CONFIG --------------------------------------------------------
P = pages.Config
section(P, "Conexión")
toggle(P, "Reconectar automático", "reconnect", nil, "Vuelve a entrar si te desconectan")
toggle(P, "Reanudar al volver a ejecutar", "resume", nil, "Retoma lo que tenías activado")
button(P, "Rejoin ahora", rejoin)
section(P, "Guardado")
button(P, "Guardar config ahora", function() saving = false; saveCfg(); log("Config guardada") end)
A = advanced(P, "Webhook de Discord")
textInput(A, "URL", "webhookUrl", "https://discord.com/api/webhooks/...")
toggle(A, "Enviar progreso automático", "webhook")
slider(A, "Cada (minutos)", "webhookMin", 1, 60)
button(A, "Enviar ahora (prueba)", function() task.spawn(sendWebhook) end)

-- ≡ LOG -----------------------------------------------------------
P = pages.Log
section(P, "Registro")
button(P, "Copiar log", function() if setclipboard then setclipboard(table.concat(logBuf, "\n")) end end)
for _, l in ipairs(logBuf) do logHook(l) end

------------------------------------------------------------------
-- [13] ARRANQUE  (limpieza y carga)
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
if S.autoMob then setFlag("noclip", true, true) end
if S.noRender then pcall(function() RunService:Set3dRenderingEnabled(false) end) end
log("VOID Hub v5.2 cargado")
if not idle() then log("Reanudando funciones guardadas") end
