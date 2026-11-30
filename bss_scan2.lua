--[[
  BSS Scan 2 - solo LEE informacion (no farmea nada).
  Saca lo que falto en el primer escaneo: campos completos, NPCs, monstruos,
  toys, planters, colmenas, stats, tokens. Parte el resultado en pedazos
  de ~15000 caracteres: copia cada pedazo y pegalo en el chat por separado.
]]

if _G.BSSScan2Cleanup then pcall(_G.BSSScan2Cleanup) end

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer

local function ser(v)
    local t = typeof(v)
    if t == "string" then return string.format("%q", v) end
    if t == "Vector3" then return string.format("V3(%d,%d,%d)", v.X, v.Y, v.Z) end
    if t == "CFrame" then local p = v.Position; return string.format("CF(%d,%d,%d)", p.X, p.Y, p.Z) end
    if t == "Instance" then
        local ok, n = pcall(function() return v:GetFullName() end)
        return "Inst<" .. (ok and n or "?") .. ">"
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
local function fmtPos(p) return p and string.format(" @(%d,%d,%d)", p.X, p.Y, p.Z) or "" end
local function valueOf(inst)
    if inst:IsA("ValueBase") then
        local ok, v = pcall(function() return inst.Value end)
        if ok then return " = " .. ser(v) end
    end
    return ""
end
local function attrsOf(inst)
    local ok, a = pcall(function() return inst:GetAttributes() end)
    if not ok or next(a) == nil then return "" end
    local parts = {}
    for k, v in pairs(a) do parts[#parts + 1] = k .. "=" .. ser(v) end
    table.sort(parts)
    return " {" .. table.concat(parts, ", ") .. "}"
end

local function dump(inst, maxDepth, out, indent, budget, depth, withSize)
    depth = depth or 0
    indent = indent or ""
    if not inst or budget.n <= 0 then return end
    local kids = inst:GetChildren()
    table.sort(kids, function(a, b) return a.Name < b.Name end)
    for _, c in ipairs(kids) do
        if budget.n <= 0 then out[#out + 1] = indent .. "... (recortado)"; return end
        budget.n = budget.n - 1
        local line = indent .. c.Name .. " [" .. c.ClassName .. "]" .. fmtPos(posOf(c)) .. valueOf(c) .. attrsOf(c)
        if withSize and c:IsA("BasePart") then
            line = line .. string.format(" size(%d,%d,%d)", c.Size.X, c.Size.Y, c.Size.Z)
        end
        out[#out + 1] = line
        if depth + 1 < maxDepth then dump(c, maxDepth, out, indent .. "  ", budget, depth + 1, withSize) end
    end
end

local function section(out, title) out[#out + 1] = "\n===== " .. title .. " =====" end
local function sec(out, title, inst, depth, n, withSize)
    section(out, title)
    if inst then dump(inst, depth, out, "", { n = n }, 0, withSize) else out[#out + 1] = "(no existe)" end
end

local function scan()
    local out = {}
    local W = Workspace

    sec(out, "FlowerZones (TODOS los campos)", W:FindFirstChild("FlowerZones"), 1, 60, true)
    sec(out, "Player.CoreStats", lp:FindFirstChild("CoreStats"), 1, 60)
    sec(out, "Player (nivel 1)", lp, 1, 60)

    section(out, "Honeycombs (cada colmena: dueno y datos)")
    local hv = W:FindFirstChild("Honeycombs")
    if hv then
        local kids = hv:GetChildren()
        table.sort(kids, function(a, b) return a.Name < b.Name end)
        for _, h in ipairs(kids) do
            local o = h:FindFirstChild("Owner")
            out[#out + 1] = h.Name .. " [" .. h.ClassName .. "]" .. attrsOf(h) .. " owner=" .. (o and ser(o.Value) or "?")
            for _, c in ipairs(h:GetChildren()) do
                if c:IsA("ValueBase") then out[#out + 1] = "    " .. c.Name .. valueOf(c) end
            end
        end
        local first = kids[1]
        if first then
            out[#out + 1] = "-- estructura de " .. first.Name .. " (nivel 2) --"
            dump(first, 2, out, "", { n = 40 })
        end
    else out[#out + 1] = "(no existe)" end

    sec(out, "Workspace.NPCs (nivel 2)", W:FindFirstChild("NPCs"), 2, 90)
    sec(out, "Workspace.MonsterSpawners (nivel 2)", W:FindFirstChild("MonsterSpawners"), 2, 110)
    sec(out, "Workspace.Monsters", W:FindFirstChild("Monsters"), 1, 30)
    sec(out, "Workspace.Toys (nivel 1)", W:FindFirstChild("Toys"), 1, 100)
    sec(out, "Workspace.Planters (nivel 2)", W:FindFirstChild("Planters"), 2, 50)
    sec(out, "Workspace.Shops (nivel 1)", W:FindFirstChild("Shops"), 1, 40)
    sec(out, "Workspace.HiddenStickers (nivel 1)", W:FindFirstChild("HiddenStickers"), 1, 20)
    sec(out, "Workspace.Gates (nivel 1)", W:FindFirstChild("Gates"), 1, 30)
    sec(out, "Workspace.Territories (nivel 1)", W:FindFirstChild("Territories"), 1, 20)
    sec(out, "Workspace.Happenings (nivel 1)", W:FindFirstChild("Happenings"), 1, 20)

    section(out, "Workspace.Collectibles (primeros 6, con atributos)")
    local col = W:FindFirstChild("Collectibles")
    if col then
        out[#out + 1] = "total=" .. #col:GetChildren()
        local n = 0
        for _, c in ipairs(col:GetChildren()) do
            n = n + 1
            if n > 6 then break end
            out[#out + 1] = c.Name .. " [" .. c.ClassName .. "]" .. fmtPos(posOf(c)) .. attrsOf(c)
            for _, d in ipairs(c:GetChildren()) do
                out[#out + 1] = "    " .. d.Name .. " [" .. d.ClassName .. "]" .. valueOf(d) .. attrsOf(d)
            end
        end
    else out[#out + 1] = "(no existe)" end

    sec(out, "PlayerGui (nivel 2)", lp:FindFirstChild("PlayerGui"), 2, 90)

    section(out, "Posicion actual")
    local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    out[#out + 1] = r and ser(r.Position) or "(sin personaje)"
    return out
end

local function chunk(lines, size)
    local parts, cur, len = {}, {}, 0
    for _, l in ipairs(lines) do
        if len + #l + 1 > size and #cur > 0 then
            parts[#parts + 1] = table.concat(cur, "\n"); cur = {}; len = 0
        end
        cur[#cur + 1] = l; len = len + #l + 1
    end
    if #cur > 0 then parts[#parts + 1] = table.concat(cur, "\n") end
    return parts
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
gui.Name = "BSSScan2"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999
if not pcall(function() gui.Parent = getGuiParent() end) or not gui.Parent then
    gui.Parent = lp:WaitForChild("PlayerGui")
end

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(250, 0)
frame.AutomaticSize = Enum.AutomaticSize.Y
frame.Position = UDim2.new(0, 12, 0.5, -100)
frame.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
local pad = Instance.new("UIPadding", frame)
pad.PaddingTop = UDim.new(0, 8); pad.PaddingBottom = UDim.new(0, 8)
pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
local list = Instance.new("UIListLayout", frame)
list.Padding = UDim.new(0, 6); list.SortOrder = Enum.SortOrder.LayoutOrder

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, 0, 0, 0); status.AutomaticSize = Enum.AutomaticSize.Y
status.BackgroundTransparency = 1; status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.Font = Enum.Font.Gotham; status.TextSize = 12
status.TextColor3 = Color3.fromRGB(200, 205, 220)
status.Text = "BSS Scan 2 listo. Pulsa Escanear."
status.LayoutOrder = 1; status.Parent = frame

-- barra superior para arrastrar el panel (mouse o tactil)
local header = Instance.new("TextLabel")
header.Size = UDim2.new(1, 0, 0, 24)
header.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
header.BorderSizePixel = 0
header.Font = Enum.Font.GothamBold; header.TextSize = 12
header.TextColor3 = Color3.fromRGB(240, 180, 40)
header.Text = "= BSS Scan 2 (arrastra aqui) ="
header.LayoutOrder = 0
header.Parent = frame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 6)

local dragConns = {}
local dragging, dragStart, frameStart = false, nil, nil
header.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = i.Position
        frameStart = frame.Position
    end
end)
dragConns[#dragConns + 1] = UIS.InputChanged:Connect(function(i)
    if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
        or i.UserInputType == Enum.UserInputType.Touch) then
        local d = i.Position - dragStart
        frame.Position = UDim2.new(frameStart.X.Scale, frameStart.X.Offset + d.X,
            frameStart.Y.Scale, frameStart.Y.Offset + d.Y)
    end
end)
dragConns[#dragConns + 1] = UIS.InputEnded:Connect(function(i)
    if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.Touch) then
        dragging = false
    end
end)

local order = 10
local function button(text, cb)
    order = order + 1
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, 32)
    b.BackgroundColor3 = Color3.fromRGB(240, 180, 40)
    b.TextColor3 = Color3.new(0, 0, 0)
    b.Font = Enum.Font.GothamBold; b.TextSize = 13
    b.Text = text; b.BorderSizePixel = 0; b.LayoutOrder = order
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb, b)
        if not ok then status.Text = "Error: " .. tostring(err) end
    end)
    return b
end

local partButtons = {}
local scanBtn = button("Escanear", function()
    for _, b in ipairs(partButtons) do pcall(function() b:Destroy() end) end
    partButtons = {}
    status.Text = "Escaneando..."
    task.wait()
    local lines = scan()
    local parts = chunk(lines, 15000)
    status.Text = "Listo: " .. #parts .. " parte(s). Copia cada una y pegala en el chat."
    for i, text in ipairs(parts) do
        local b
        b = button("Copiar parte " .. i .. "/" .. #parts, function()
            local msg = "Parte " .. i .. "/" .. #parts .. " (" .. #text .. " car.)"
            if setclipboard then
                local ok = pcall(setclipboard, text)
                msg = msg .. (ok and " copiada." or " no pude copiar.")
            end
            if writefile then pcall(writefile, "bss_scan2_parte" .. i .. ".txt", text) end
            status.Text = msg
        end)
        partButtons[#partButtons + 1] = b
    end
    -- el boton de cerrar siempre al final
    order = order + 100
end)

local closeBtn = button("Cerrar", function() _G.BSSScan2Cleanup() end)
closeBtn.LayoutOrder = 9999

_G.BSSScan2Cleanup = function()
    for _, c in ipairs(dragConns) do pcall(function() c:Disconnect() end) end
    pcall(function() gui:Destroy() end)
    _G.BSSScan2Cleanup = nil
end
