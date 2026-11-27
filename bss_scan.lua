--[[
  BSS Scan v1 - solo LEE informacion del juego (no farmea nada).
  1) Ejecutalo dentro de Bee Swarm Simulator.
  2) Boton "Copiar escaneo": campos, osos/NPCs, monstruos, planters, dispensers, remotes, etc.
  3) Boton "Copiar remotes": registra lo que tu cliente envia al servidor mientras
     haces las acciones A MANO (aceptar quest, entregar quest, comprar huevo, sprinkler, etc.).
  Pega aqui en el chat el texto copiado de cada boton.
]]

if _G.BSSScanCleanup then pcall(_G.BSSScanCleanup) end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer

------------------------------------------------------------------
-- UTILIDADES
------------------------------------------------------------------
local function ser(v, d)
    d = d or 0
    local t = typeof(v)
    if t == "string" then return string.format("%q", v)
    elseif t == "table" then
        if d > 3 then return "{...}" end
        local parts, n = {}, 0
        for k, val in pairs(v) do
            n = n + 1
            if n > 12 then parts[#parts + 1] = "..."; break end
            parts[#parts + 1] = "[" .. ser(k, d + 1) .. "]=" .. ser(val, d + 1)
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    elseif t == "Instance" then
        local ok, n = pcall(function() return v:GetFullName() end)
        return "Inst<" .. (ok and n or "?") .. ">"
    elseif t == "Vector3" then
        return string.format("V3(%d,%d,%d)", v.X, v.Y, v.Z)
    elseif t == "CFrame" then
        local p = v.Position
        return string.format("CF(%d,%d,%d)", p.X, p.Y, p.Z)
    end
    return tostring(v)
end

local function posOf(inst)
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        local ok, cf = pcall(function() return inst:GetPivot() end)
        if ok then return cf.Position end
    end
    if inst:IsA("CFrameValue") then return inst.Value.Position end
    if inst:IsA("Vector3Value") then return inst.Value end
end
local function fmtPos(p)
    if not p then return "" end
    return string.format(" @(%d,%d,%d)", p.X, p.Y, p.Z)
end
local function valueOf(inst)
    if inst:IsA("ValueBase") then
        local ok, v = pcall(function() return inst.Value end)
        if ok then return " = " .. ser(v) end
    end
    return ""
end

-- lista hijos hasta maxDepth, con tope de lineas
local function dump(inst, maxDepth, out, indent, budget, depth)
    depth = depth or 0
    indent = indent or ""
    if not inst or budget.n <= 0 then return end
    local kids = inst:GetChildren()
    table.sort(kids, function(a, b) return a.Name < b.Name end)
    for _, c in ipairs(kids) do
        if budget.n <= 0 then out[#out + 1] = indent .. "... (recortado)"; return end
        budget.n = budget.n - 1
        local line = indent .. c.Name .. " [" .. c.ClassName .. "]" .. fmtPos(posOf(c)) .. valueOf(c)
        if c:IsA("BasePart") and c.Size then
            line = line .. string.format(" size(%d,%d,%d)", c.Size.X, c.Size.Y, c.Size.Z)
        end
        out[#out + 1] = line
        if depth + 1 < maxDepth then
            dump(c, maxDepth, out, indent .. "  ", budget, depth + 1)
        end
    end
end

local function section(out, title) out[#out + 1] = "\n===== " .. title .. " =====" end

------------------------------------------------------------------
-- ESCANEO ESTATICO
------------------------------------------------------------------
local function scan()
    local out = {}
    out[#out + 1] = "PlaceId=" .. tostring(game.PlaceId) .. " GameId=" .. tostring(game.GameId)

    section(out, "ReplicatedStorage (nivel 1)")
    dump(RS, 1, out, "", { n = 80 })

    section(out, "ReplicatedStorage.Events (TODOS los remotes)")
    local ev = RS:FindFirstChild("Events")
    if ev then dump(ev, 1, out, "", { n = 400 }) else out[#out + 1] = "(no existe)" end

    section(out, "Workspace (nivel 1)")
    do
        local kids = Workspace:GetChildren()
        table.sort(kids, function(a, b) return a.Name < b.Name end)
        for _, c in ipairs(kids) do
            if not c:IsA("Terrain") and not Players:GetPlayerFromCharacter(c) then
                out[#out + 1] = c.Name .. " [" .. c.ClassName .. "] hijos=" .. #c:GetChildren() .. fmtPos(posOf(c))
            end
        end
    end

    section(out, "FlowerZones (campos)")
    local fz = Workspace:FindFirstChild("FlowerZones")
    if fz then dump(fz, 1, out, "", { n = 80 }) else out[#out + 1] = "(no existe)" end

    -- contenedores de interes (nombre contiene alguno de estos patrones)
    local patterns = { "npc", "monster", "spawner", "dispenser", "toy", "planter", "gate", "boost",
        "sticker", "hidden", "shop", "quest", "bear", "machine", "ant", "badge", "cannon", "event" }
    local seen = {}
    for _, c in ipairs(Workspace:GetChildren()) do
        local lname = c.Name:lower()
        for _, p in ipairs(patterns) do
            if lname:find(p, 1, true) and not seen[c] then
                seen[c] = true
                section(out, "Workspace." .. c.Name .. " (nivel 2)")
                dump(c, 2, out, "", { n = 140 })
            end
        end
    end

    section(out, "Workspace.Honeycombs[1] (estructura de colmena)")
    local hv = Workspace:FindFirstChild("Honeycombs")
    local first = hv and hv:GetChildren()[1]
    if first then
        out[#out + 1] = "(primera colmena: " .. first.Name .. ")"
        dump(first, 2, out, "", { n = 60 })
        local mine
        for _, h in ipairs(hv:GetChildren()) do
            local o = h:FindFirstChild("Owner")
            if o and o.Value == lp then mine = h end
        end
        out[#out + 1] = "MI colmena: " .. (mine and mine.Name or "ninguna reclamada")
    else
        out[#out + 1] = "(no existe)"
    end

    section(out, "Player")
    dump(lp, 1, out, "", { n = 80 })
    section(out, "Player.CoreStats")
    local cs = lp:FindFirstChild("CoreStats")
    if cs then dump(cs, 1, out, "", { n = 60 }) else out[#out + 1] = "(no existe)" end
    section(out, "PlayerGui (nivel 2)")
    local pg = lp:FindFirstChild("PlayerGui")
    if pg then dump(pg, 2, out, "", { n = 120 }) end

    section(out, "Posicion actual del jugador")
    local c = lp.Character
    local r = c and c:FindFirstChild("HumanoidRootPart")
    out[#out + 1] = r and ser(r.Position) or "(sin personaje)"

    return table.concat(out, "\n")
end

------------------------------------------------------------------
-- REMOTE SPY (registra lo que TU cliente envia)
------------------------------------------------------------------
local spy = {}       -- name -> { count, samples = {} }
local spyOrder = {}
local spyActive = false
local spyOk, spyErr = false, nil

local function record(remote, method, args)
    local name = remote.Name
    local e = spy[name]
    if not e then
        e = { count = 0, samples = {}, class = remote.ClassName, path = remote:GetFullName() }
        spy[name] = e
        spyOrder[#spyOrder + 1] = name
    end
    e.count = e.count + 1
    if #e.samples < 4 then
        local parts = {}
        for i = 1, args.n do parts[i] = ser(args[i]) end
        local s = method .. "(" .. table.concat(parts, ", ") .. ")"
        for _, x in ipairs(e.samples) do if x == s then return end end
        e.samples[#e.samples + 1] = s
    end
end

pcall(function()
    local getnm = getnamecallmethod
    local hook = hookmetamethod
    if not (getnm and hook) then error("tu executor no soporta hookmetamethod/getnamecallmethod") end
    local old
    old = hook(game, "__namecall", newcclosure and newcclosure(function(self, ...)
        local m = getnm()
        if spyActive and (m == "FireServer" or m == "InvokeServer") and typeof(self) == "Instance" then
            local args = table.pack(...)
            pcall(record, self, m, args)
        end
        return old(self, ...)
    end) or function(self, ...)
        local m = getnm()
        if spyActive and (m == "FireServer" or m == "InvokeServer") and typeof(self) == "Instance" then
            local args = table.pack(...)
            pcall(record, self, m, args)
        end
        return old(self, ...)
    end)
    spyOk = true
end)
if not spyOk then spyErr = "Remote spy no disponible en este executor" end

local function spyReport()
    local out = { "== REMOTES DISPARADOS POR TU CLIENTE ==" }
    if not spyOk then out[#out + 1] = spyErr; return table.concat(out, "\n") end
    if #spyOrder == 0 then out[#out + 1] = "(nada registrado todavia)" end
    for _, name in ipairs(spyOrder) do
        local e = spy[name]
        out[#out + 1] = string.format("%s [%s] x%d  (%s)", name, e.class, e.count, e.path)
        for _, s in ipairs(e.samples) do out[#out + 1] = "    " .. s end
    end
    return table.concat(out, "\n")
end

------------------------------------------------------------------
-- UI
------------------------------------------------------------------
local function getGuiParent()
    if gethui then
        local ok, r = pcall(gethui)
        if ok and r then return r end
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    return lp:WaitForChild("PlayerGui")
end

local gui = Instance.new("ScreenGui")
gui.Name = "BSSScan"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999
if not pcall(function() gui.Parent = getGuiParent() end) or not gui.Parent then
    gui.Parent = lp:WaitForChild("PlayerGui")
end

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(250, 214)
frame.Position = UDim2.new(0, 12, 0.5, -107)
frame.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -16, 0, 56)
status.Position = UDim2.fromOffset(8, 6)
status.BackgroundTransparency = 1
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.TextColor3 = Color3.fromRGB(200, 205, 220)
status.Text = "BSS Scan listo." .. (spyOk and "" or ("\n" .. tostring(spyErr)))
status.Parent = frame

local function button(text, y, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 32)
    b.Position = UDim2.fromOffset(8, y)
    b.BackgroundColor3 = Color3.fromRGB(240, 180, 40)
    b.TextColor3 = Color3.new(0, 0, 0)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.Text = text
    b.BorderSizePixel = 0
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb, b)
        if not ok then status.Text = "Error: " .. tostring(err) end
    end)
    return b
end

local function deliver(text, fileName, label)
    local msg = label .. ": " .. #text .. " caracteres."
    if setclipboard then
        local ok = pcall(setclipboard, text)
        msg = msg .. (ok and " Copiado al portapapeles, pegalo en el chat." or " No pude copiar.")
    end
    if writefile then
        local ok = pcall(writefile, fileName, text)
        if ok then msg = msg .. " Guardado tambien como " .. fileName .. "." end
    end
    status.Text = msg
end

button("1) Copiar escaneo del juego", 66, function()
    status.Text = "Escaneando..."
    task.wait()
    deliver(scan(), "bss_scan.txt", "Escaneo")
end)

local spyBtn
spyBtn = button("2) Iniciar registro de remotes", 104, function()
    spyActive = not spyActive
    spyBtn.Text = spyActive and "2) Registrando... (toca para pausar)" or "2) Reanudar registro de remotes"
    status.Text = spyActive and "Registrando. Haz las acciones a mano en el juego." or "Registro en pausa."
end)

button("3) Copiar remotes registrados", 142, function()
    deliver(spyReport(), "bss_remotes.txt", "Remotes")
end)

button("Cerrar escaner", 180, function() _G.BSSScanCleanup() end)

_G.BSSScanCleanup = function()
    spyActive = false
    pcall(function() gui:Destroy() end)
    _G.BSSScanCleanup = nil
end
