--[[
  BSS Hub v1 - script propio para Bee Swarm Simulator
  Pestanas: Farm | Utils | ESP | Bees | Log
  UI ligera sin librerias externas (funciona en movil).

  IMPORTANTE: los nombres de remotes/objetos del juego estan en CFG (abajo).
  Si algo no funciona, pulsa "Exportar info del juego" en la pestana Log
  y pasame el texto: asi se ajusta CFG a la version actual del juego.
]]

if _G.BSSHubCleanup then pcall(_G.BSSHubCleanup) end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")
local lp = Players.LocalPlayer

------------------------------------------------------------------
-- CONFIG (ajustable si el juego cambia)
------------------------------------------------------------------
local CFG = {
    Remotes = {
        Collect   = "ToolCollect",
        Actives   = "PlayerActivesCommand",
        Hive      = "PlayerHiveCommand",
        ClaimHive = "ClaimHive",
        Hatch     = "ConstructHiveCellFromEgg",
        Shop      = "ItemPackageEvent",
        Toy       = "ToyEvent",
        GiveQuest = "GiveQuestFromPool",
        CompleteQuest = "CompleteQuestFromPool",
    },
    SprinklerName = "Sprinkler Builder",
    QuestNPCs = { "Bucko Bee", "Brown Bear 2" },
    EggTypes = { "Basic", "Silver", "Gold", "Diamond", "Mythic" },
    EggSlots = { x = 5, y = 10 },
    ShopEgg = { Type = "Basic", Amount = 1, Category = "Eggs" },
}

------------------------------------------------------------------
-- ESTADO
------------------------------------------------------------------
local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c; return c end

local S = {
    afk = false, farm = false, autoDig = false, tokens = false,
    sprinklers = false, convert = false, claimHive = false,
    pattern = "Snake", move = "Teleport", field = nil,
    convertPct = 95, convertTimeout = 30, spread = 60, delay = 4, sprinklerDelay = 6,
    walkOn = false, walkSpeed = 60, jumpOn = false, jumpPower = 80,
    infJump = false, noclip = false, antiAfk = true, noRender = false, fpsCap = 60,
    espPlayers = false, espMonsters = false, espChams = true, espDist = 600,
    egg = "Basic", hatch = false, hatchDelay = 6, buyEgg = false, honeyReserve = 0,
    toyReturn = true, autoDisp = false, dispMin = 10,
    autoQuest = false, questNpc = "Bucko Bee", questEvery = 20,
}

local C = {
    bg = Color3.fromRGB(18, 20, 28), item = Color3.fromRGB(30, 34, 46),
    accent = Color3.fromRGB(240, 180, 40), off = Color3.fromRGB(70, 74, 90),
    text = Color3.fromRGB(235, 235, 240), sub = Color3.fromRGB(150, 155, 170),
}

------------------------------------------------------------------
-- UI BASE
------------------------------------------------------------------
local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end

local function getGuiParent()
    if gethui then
        local ok, r = pcall(gethui)
        if ok and r then return r end
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    return lp:WaitForChild("PlayerGui")
end

local gui = new("ScreenGui", { Name = "BSSHub", ResetOnSpawn = false, DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
local okParent = pcall(function() gui.Parent = getGuiParent() end)
if not okParent or not gui.Parent then gui.Parent = lp:WaitForChild("PlayerGui") end

local main = new("Frame", { Size = UDim2.fromOffset(320, 300), Position = UDim2.new(0.5, -160, 0.5, -150),
    BackgroundColor3 = C.bg, BorderSizePixel = 0, Visible = true }, gui)
corner(main, 10)

local header = new("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = C.item, BorderSizePixel = 0 }, main)
corner(header, 10)
new("TextLabel", { Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(10, 0), BackgroundTransparency = 1,
    Text = "BSS Hub v1.1", TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left }, header)
local closeBtn = new("TextButton", { Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, -30, 0, 3),
    BackgroundColor3 = C.off, Text = "X", TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 12,
    BorderSizePixel = 0 }, header)
corner(closeBtn, 5)
closeBtn.MouseButton1Click:Connect(function() main.Visible = false end)

local function makeDraggable(frame, handle, onClick)
    local dragging, startPos, startFramePos, moved = false, nil, nil, false
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; moved = false
            startPos = i.Position; startFramePos = frame.Position
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startPos
            if d.Magnitude > 6 then moved = true end
            if moved then
                frame.Position = UDim2.new(startFramePos.X.Scale, startFramePos.X.Offset + d.X,
                    startFramePos.Y.Scale, startFramePos.Y.Offset + d.Y)
            end
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            if not moved and onClick then onClick() end
        end
    end))
end
makeDraggable(main, header)

-- boton flotante para abrir/cerrar
local launcher = new("TextButton", { Size = UDim2.fromOffset(44, 44), Position = UDim2.new(0, 10, 0.5, -22),
    BackgroundColor3 = C.accent, Text = "BSS", TextColor3 = Color3.new(0, 0, 0), Font = Enum.Font.GothamBold,
    TextSize = 13, BorderSizePixel = 0, AutoButtonColor = false }, gui)
corner(launcher, 22)
makeDraggable(launcher, launcher, function() main.Visible = not main.Visible end)

-- pestanas y paginas
local pages, tabBtns = {}, {}
local TAB_NAMES = { "Farm", "Utils", "ESP", "Bees", "Extra", "Log" }
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabBtns) do
        b.BackgroundColor3 = (n == name) and C.accent or C.item
        b.TextColor3 = (n == name) and Color3.new(0, 0, 0) or C.text
    end
end
for idx, name in ipairs(TAB_NAMES) do
    local b = new("TextButton", { Size = UDim2.new(1 / #TAB_NAMES, -4, 0, 24),
        Position = UDim2.new((idx - 1) / #TAB_NAMES, 2, 0, 32), BackgroundColor3 = C.item,
        Text = name, TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0 }, main)
    corner(b, 5)
    b.MouseButton1Click:Connect(function() showPage(name) end)
    tabBtns[name] = b
    local p = new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -64), Position = UDim2.fromOffset(6, 60),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false }, main)
    new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, p)
    pages[name] = p
end

------------------------------------------------------------------
-- LOG
------------------------------------------------------------------
local logLines, logCount, seenMsgs = {}, 0, {}
local function log(msg)
    logCount = logCount + 1
    local l = new("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, TextColor3 = C.sub, Font = Enum.Font.Code, TextSize = 11,
        TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
        Text = os.date("%H:%M:%S ") .. tostring(msg), LayoutOrder = logCount }, pages.Log)
    logLines[#logLines + 1] = l
    if #logLines > 50 then
        local old = table.remove(logLines, 1)
        pcall(function() old:Destroy() end)
    end
end
local function logOnce(msg)
    local t = os.clock()
    if seenMsgs[msg] and t - seenMsgs[msg] < 15 then return end
    seenMsgs[msg] = t
    log(msg)
end

------------------------------------------------------------------
-- COMPONENTES DE UI
------------------------------------------------------------------
local toggles = {}

local function addToggle(page, text, key, cb)
    local row = new("TextButton", { Size = UDim2.new(1, -8, 0, 34), BackgroundColor3 = C.item, Text = "",
        AutoButtonColor = false, BorderSizePixel = 0 }, page)
    corner(row)
    new("TextLabel", { Size = UDim2.new(1, -60, 1, 0), Position = UDim2.fromOffset(10, 0),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local sw = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -46, 0.5, -10),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    corner(sw, 10)
    local knob = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
    corner(knob, 8)
    local function set(v, silent)
        S[key] = v and true or false
        sw.BackgroundColor3 = S[key] and C.accent or C.off
        knob.Position = S[key] and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)
        if cb and not silent then
            local ok, err = pcall(cb, S[key])
            if not ok then logOnce("Toggle " .. key .. ": " .. tostring(err)) end
        end
    end
    row.MouseButton1Click:Connect(function() set(not S[key]) end)
    toggles[key] = set
    set(S[key], true)
end

local function addSlider(page, text, key, min, max, cb)
    local f = new("Frame", { Size = UDim2.new(1, -8, 0, 46), BackgroundColor3 = C.item, BorderSizePixel = 0 }, page)
    corner(f)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 3),
        BackgroundTransparency = 1, Text = text .. ": " .. tostring(S[key]), TextColor3 = C.text,
        Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left }, f)
    local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 14), Position = UDim2.fromOffset(10, 26),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, f)
    corner(bar, 7)
    local rel0 = math.clamp((S[key] - min) / (max - min), 0, 1)
    local fill = new("Frame", { Size = UDim2.new(rel0, 0, 1, 0), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, bar)
    corner(fill, 7)
    local dragging = false
    local function setFromX(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        local v = math.floor(min + rel * (max - min) + 0.5)
        S[key] = v
        fill.Size = UDim2.new(rel, 0, 1, 0)
        lbl.Text = text .. ": " .. tostring(v)
        if cb then pcall(cb, v) end
    end
    bar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            page.ScrollingEnabled = false
            setFromX(i.Position.X)
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            setFromX(i.Position.X)
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            page.ScrollingEnabled = true
        end
    end))
end

local function addButton(page, text, cb)
    local b = new("TextButton", { Size = UDim2.new(1, -8, 0, 32), BackgroundColor3 = C.item, Text = text,
        TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0 }, page)
    corner(b)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb, b)
        if not ok then logOnce(text .. ": " .. tostring(err)) end
    end)
    return b
end

local function addCycle(page, label, key, getOptions, cb)
    local b = new("TextButton", { Size = UDim2.new(1, -8, 0, 32), BackgroundColor3 = C.item,
        Text = label .. ": " .. tostring(S[key] or "-"), TextColor3 = C.text, Font = Enum.Font.Gotham,
        TextSize = 13, BorderSizePixel = 0 }, page)
    corner(b)
    b.MouseButton1Click:Connect(function()
        local opts = getOptions()
        if #opts == 0 then return end
        local idx = 0
        for i, o in ipairs(opts) do if o == S[key] then idx = i end end
        idx = (idx % #opts) + 1
        S[key] = opts[idx]
        b.Text = label .. ": " .. tostring(S[key])
        if cb then pcall(cb, S[key]) end
    end)
    return b
end

local function addInput(page, text, key)
    local row = new("Frame", { Size = UDim2.new(1, -8, 0, 34), BackgroundColor3 = C.item, BorderSizePixel = 0 }, page)
    corner(row)
    new("TextLabel", { Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromOffset(10, 0),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local box = new("TextBox", { Size = UDim2.new(0.4, -14, 0, 24), Position = UDim2.new(0.6, 4, 0.5, -12),
        BackgroundColor3 = C.off, Text = tostring(S[key]), TextColor3 = C.text, Font = Enum.Font.Gotham,
        TextSize = 12, ClearTextOnFocus = false, BorderSizePixel = 0 }, row)
    corner(box, 5)
    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then S[key] = n end
        box.Text = tostring(S[key])
    end)
end

local function addNote(page, text)
    return new("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Text = text, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextSize = 11,
        TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, page)
end

------------------------------------------------------------------
-- HELPERS DEL JUEGO
------------------------------------------------------------------
local function hrp() local c = lp.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = lp.Character; return c and c:FindFirstChildOfClass("Humanoid") end

local function ev(name)
    local e = RS:FindFirstChild("Events")
    return e and e:FindFirstChild(name)
end

local function remote(name, ...)
    local e = ev(name)
    if not e then logOnce("Falta remote: " .. tostring(name)); return false end
    local args = table.pack(...)
    local ok, res = pcall(function()
        if e:IsA("RemoteFunction") then
            return e:InvokeServer(table.unpack(args, 1, args.n))
        else
            e:FireServer(table.unpack(args, 1, args.n))
        end
    end)
    if not ok then logOnce(name .. ": " .. tostring(res)) end
    return ok, res
end

local function coreStat(name)
    local cs = lp:FindFirstChild("CoreStats")
    local v = cs and cs:FindFirstChild(name)
    return v and v.Value or nil
end

local function fields()
    local t = {}
    local z = Workspace:FindFirstChild("FlowerZones")
    if z then
        for _, f in ipairs(z:GetChildren()) do
            if f:IsA("BasePart") and f.Name ~= "Hub Field" and not f.Name:find("Brick Field", 1, true) then
                t[#t + 1] = f
            end
        end
    end
    table.sort(t, function(a, b) return a.Name < b.Name end)
    return t
end
local function fieldNames()
    local n = {}
    for _, f in ipairs(fields()) do n[#n + 1] = f.Name end
    return n
end
local function curField()
    local list = fields()
    for _, f in ipairs(list) do if f.Name == S.field then return f end end
    return list[1]
end
local function fieldTop(f) return f.Position + Vector3.new(0, f.Size.Y / 2 + 3, 0) end

do
    local list = fields()
    for _, f in ipairs(list) do if f.Name == "Sunflower Field" then S.field = f.Name end end
    if not S.field and list[1] then S.field = list[1].Name end
end

local function myHive()
    local hv = Workspace:FindFirstChild("Honeycombs")
    if not hv then return nil end
    for _, c in ipairs(hv:GetChildren()) do
        local o = c:FindFirstChild("Owner")
        if o and o.Value == lp then return c end
    end
end
local function hiveCFrame(hive)
    local sp = hive:FindFirstChild("SpawnPos")
    if sp then
        if sp:IsA("CFrameValue") then return sp.Value end
        if sp:IsA("BasePart") then return sp.CFrame end
    end
    if hive:IsA("Model") then return hive:GetPivot() end
end

local function moveTo(pos)
    local h, m = hrp(), hum()
    if not h then return end
    if S.move == "Teleport" then
        h.CFrame = CFrame.new(pos)
    elseif m then
        m:MoveTo(pos)
        local t = 0
        while alive and t < 2 and ((h.Position - pos) * Vector3.new(1, 0, 1)).Magnitude > 3 do
            t = t + task.wait(0.1)
        end
    end
end

------------------------------------------------------------------
-- FARM
------------------------------------------------------------------
local snakeStep = 0
local function patternPos(f)
    local sx, sz = f.Size.X * S.spread / 100, f.Size.Z * S.spread / 100
    local c = f.Position
    local y = c.Y + f.Size.Y / 2 + 3
    if S.pattern == "Center" then
        return Vector3.new(c.X, y, c.Z)
    elseif S.pattern == "Random" then
        return Vector3.new(c.X + (math.random() - 0.5) * sx, y, c.Z + (math.random() - 0.5) * sz)
    end
    snakeStep = snakeStep + 1
    local rows, cols = 6, 8
    local idx = (snakeStep - 1) % (rows * cols)
    local r = math.floor(idx / cols)
    local col = idx % cols
    if r % 2 == 1 then col = cols - 1 - col end
    return Vector3.new(c.X - sx / 2 + sx * (col / (cols - 1)), y, c.Z - sz / 2 + sz * (r / (rows - 1)))
end

local visited = setmetatable({}, { __mode = "k" })
local function nearestToken(f)
    local folder = Workspace:FindFirstChild("Collectibles")
    local h = hrp()
    if not folder or not h then return nil end
    local center = f.Position
    local rad = math.max(f.Size.X, f.Size.Z) / 2 + 10
    local best, bd
    for _, t in ipairs(folder:GetChildren()) do
        if t:IsA("BasePart") and (not visited[t] or os.clock() - visited[t] > 4) then
            local flat = Vector3.new(t.Position.X - center.X, 0, t.Position.Z - center.Z).Magnitude
            if flat <= rad then
                local d = (t.Position - h.Position).Magnitude
                if not bd or d < bd then best, bd = t, d end
            end
        end
    end
    return best
end

local converting = false
local toyBusy = false
local function doConvert(f)
    if converting then return end
    converting = true
    local ok, err = pcall(function()
        local hive = myHive()
        if not hive then logOnce("Convertir: no tienes colmena (activa 'Reclamar colmena')"); return end
        local cf = hiveCFrame(hive)
        local h = hrp()
        if cf and h then h.CFrame = cf + Vector3.new(0, 3, 0) end
        task.wait(0.6)
        remote(CFG.Remotes.Hive, "ToggleHoneyMaking")
        local t0 = os.clock()
        while alive and (os.clock() - t0) < S.convertTimeout do
            task.wait(0.5)
            local p = coreStat("Pollen")
            if p and p <= 1 then break end
        end
        task.wait(1)
        if f and hrp() then hrp().CFrame = CFrame.new(fieldTop(f)) end
    end)
    if not ok then logOnce("Convertir: " .. tostring(err)) end
    converting = false
end

-- bucle principal de movimiento / tokens / conversion
task.spawn(function()
    while alive do
        local ok, err = pcall(function()
            if not (S.farm or S.tokens or S.convert) then return end
            local h = hrp()
            if not h or converting or toyBusy then return end
            local f = curField()
            if S.convert then
                local p, cap = coreStat("Pollen"), coreStat("Capacity")
                if p and cap and cap > 0 and p >= cap * S.convertPct / 100 then
                    doConvert(f)
                    return
                end
            end
            if not f then return end
            if S.farm or S.tokens then
                local c = f.Position
                local flat = (Vector3.new(h.Position.X, 0, h.Position.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude
                if flat > math.max(f.Size.X, f.Size.Z) / 2 + 25 then
                    h.CFrame = CFrame.new(fieldTop(f))
                end
            end
            if S.tokens then
                local t = nearestToken(f)
                if t then
                    visited[t] = os.clock()
                    moveTo(t.Position + Vector3.new(0, 3, 0))
                    task.wait(0.05)
                    return
                end
            end
            if S.farm then
                moveTo(patternPos(f))
                task.wait(S.delay / 10)
            end
        end)
        if not ok then logOnce("Farm: " .. tostring(err)) end
        task.wait(0.05)
    end
end)

-- auto dig
task.spawn(function()
    while alive do
        if S.autoDig then
            remote(CFG.Remotes.Collect)
            local c = lp.Character
            local tool = c and c:FindFirstChildOfClass("Tool")
            if tool then pcall(function() tool:Activate() end) end
        end
        task.wait(0.12)
    end
end)

-- sprinklers
task.spawn(function()
    while alive do
        if S.sprinklers then remote(CFG.Remotes.Actives, { Name = CFG.SprinklerName }) end
        task.wait(S.sprinklerDelay)
    end
end)

-- reclamar colmena
task.spawn(function()
    while alive do
        if S.claimHive then
            pcall(function()
                if myHive() then return end
                local hv = Workspace:FindFirstChild("Honeycombs")
                if not hv then return end
                for _, c in ipairs(hv:GetChildren()) do
                    local o = c:FindFirstChild("Owner")
                    if o and o.Value == nil then
                        local id = c:FindFirstChild("HiveID")
                        local idx = (id and id.Value) or tonumber(tostring(c.Name):match("%d+"))
                        if idx then
                            remote(CFG.Remotes.ClaimHive, idx)
                            task.wait(1.5)
                            if myHive() then break end
                        end
                    end
                end
            end)
        end
        task.wait(3)
    end
end)

------------------------------------------------------------------
-- UTILIDADES
------------------------------------------------------------------
track(RunService.Heartbeat:Connect(function()
    local m = hum()
    if not m then return end
    if S.walkOn then m.WalkSpeed = S.walkSpeed end
    if S.jumpOn then
        pcall(function() m.UseJumpPower = true end)
        m.JumpPower = S.jumpPower
    end
end))

track(RunService.Stepped:Connect(function()
    if not S.noclip then return end
    local c = lp.Character
    if not c then return end
    for _, p in ipairs(c:GetDescendants()) do
        if p:IsA("BasePart") then p.CanCollide = false end
    end
end))

track(UIS.JumpRequest:Connect(function()
    if S.infJump then
        local m = hum()
        if m then m:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

track(lp.Idled:Connect(function()
    if S.antiAfk then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

------------------------------------------------------------------
-- ESP
------------------------------------------------------------------
local espFolder = new("Folder", { Name = "ESP" }, gui)
local esp = {}

local function adorneeOf(m)
    return m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head") or m.PrimaryPart
        or m:FindFirstChildWhichIsA("BasePart", true)
end
local function removeESP(model)
    local e = esp[model]
    if e then
        pcall(function() e.bb:Destroy() end)
        pcall(function() e.hl:Destroy() end)
        esp[model] = nil
    end
end
local function makeESP(model, color)
    local a = adorneeOf(model)
    if not a then return nil end
    local bb = new("BillboardGui", { Adornee = a, Size = UDim2.fromOffset(160, 34),
        StudsOffset = Vector3.new(0, 3, 0), AlwaysOnTop = true }, espFolder)
    local tl = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextColor3 = color,
        TextStrokeTransparency = 0, Font = Enum.Font.GothamBold, TextSize = 12, Text = "" }, bb)
    local hl = new("Highlight", { Adornee = model, FillColor = color, OutlineColor = color, FillTransparency = 0.8,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop }, espFolder)
    esp[model] = { bb = bb, tl = tl, hl = hl, adornee = a }
    return esp[model]
end

task.spawn(function()
    while alive do
        pcall(function()
            local wanted = {}
            if S.espPlayers then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= lp and p.Character then
                        wanted[p.Character] = { color = Color3.fromRGB(80, 200, 255), name = p.DisplayName }
                    end
                end
            end
            if S.espMonsters then
                local mf = Workspace:FindFirstChild("Monsters")
                if mf then
                    for _, m in ipairs(mf:GetChildren()) do
                        if m:IsA("Model") then wanted[m] = { color = Color3.fromRGB(255, 90, 90), name = m.Name } end
                    end
                end
            end
            local h = hrp()
            for model, info in pairs(wanted) do
                local a = adorneeOf(model)
                local d = (h and a) and (a.Position - h.Position).Magnitude or math.huge
                if a and d <= S.espDist then
                    local e = esp[model] or makeESP(model, info.color)
                    if e then
                        local txt = info.name .. " [" .. math.floor(d) .. "m]"
                        local hm = model:FindFirstChildOfClass("Humanoid")
                        if hm then txt = txt .. "\nHP " .. math.floor(hm.Health) .. "/" .. math.floor(hm.MaxHealth) end
                        e.tl.Text = txt
                        e.hl.Enabled = S.espChams
                    end
                else
                    removeESP(model)
                end
            end
            for model in pairs(esp) do
                if not wanted[model] or not model.Parent then removeESP(model) end
            end
        end)
        task.wait(0.3)
    end
end)

------------------------------------------------------------------
-- BEES / SHOP
------------------------------------------------------------------
task.spawn(function()
    while alive do
        if S.hatch then
            pcall(function()
                local hive = myHive()
                local h = hrp()
                if hive and h then
                    local cf = hiveCFrame(hive)
                    if cf and (h.Position - cf.Position).Magnitude > 60 then h.CFrame = cf + Vector3.new(0, 3, 0) end
                end
                for x = 1, CFG.EggSlots.x do
                    for y = 1, CFG.EggSlots.y do
                        if not (S.hatch and alive) then return end
                        remote(CFG.Remotes.Hatch, x, y, S.egg, 1, false)
                        task.wait(0.05)
                    end
                end
            end)
        end
        task.wait(S.hatchDelay)
    end
end)

task.spawn(function()
    while alive do
        if S.buyEgg then
            pcall(function()
                local honey = coreStat("Honey") or 0
                if honey > (S.honeyReserve or 0) then
                    remote(CFG.Remotes.Shop, "Purchase", {
                        Type = CFG.ShopEgg.Type, Amount = CFG.ShopEgg.Amount, Category = CFG.ShopEgg.Category })
                end
            end)
        end
        task.wait(5)
    end
end)

------------------------------------------------------------------
-- PAGINAS
------------------------------------------------------------------
-- Toys: ToyEvent("<nombre del modelo en Workspace.Toys>")
local TOYS = {
    converters = { "Instant Converter", "Instant Converter B", "Instant Converter C" },
    dispensers = { "Honey Dispenser", "Treat Dispenser", "Blueberry Dispenser", "Strawberry Dispenser",
        "Coconut Dispenser", "Royal Jelly Dispenser", "Free Royal Jelly Dispenser", "Wealth Clock" },
    boosters = { "Field Booster", "Blue Field Booster", "Red Field Booster" },
    events = { "Honeystorm", "Mythic Meteor Shower", "Sprout Summoner" },
    travel = { "Red Cannon", "Blue Cannon", "Yellow Cannon", "Blue Portal", "Red Portal" },
}

local function toyModel(name)
    local t = Workspace:FindFirstChild("Toys")
    return t and t:FindFirstChild(name)
end
local function modelPos(m)
    if m:IsA("BasePart") then return m.Position end
    local ok, cf = pcall(function() return m:GetPivot() end)
    if ok then return cf.Position end
end
local function toyStandPos(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") and (d.Name == "Platform" or d.Name == "Circle") then
            return d.Position + Vector3.new(0, d.Size.Y / 2 + 3, 0)
        end
    end
    local p = modelPos(model)
    return p and (p + Vector3.new(0, 4, 0))
end

-- va al toy, lo activa y (opcional) vuelve a tu posicion
local function useToy(name, noReturn)
    if toyBusy then log("Espera: hay otro toy en uso"); return false end
    local model = toyModel(name)
    if not model then log("Toy no encontrado: " .. name); return false end
    local pos = toyStandPos(model)
    local h = hrp()
    if not (pos and h) then log("No pude ubicar: " .. name); return false end
    toyBusy = true
    local back = h.CFrame
    local ok, err = pcall(function()
        h.CFrame = CFrame.new(pos)
        task.wait(0.6)
        remote(CFG.Remotes.Toy, name)
        task.wait(0.8)
    end)
    local h2 = hrp()
    if h2 and S.toyReturn and not noReturn then h2.CFrame = back end
    toyBusy = false
    if ok then log("Toy activado: " .. name) else logOnce("Toy " .. name .. ": " .. tostring(err)) end
    return ok
end

local function useAllDispensers()
    for _, n in ipairs(TOYS.dispensers) do
        if not alive then return end
        useToy(n)
        task.wait(1)
    end
end

-- auto dispensers (cada N minutos, tras la primera ronda)
task.spawn(function()
    local last = {}
    while alive do
        if S.autoDisp and not toyBusy and not converting then
            for _, n in ipairs(TOYS.dispensers) do
                if not (S.autoDisp and alive) then break end
                if not last[n] or os.clock() - last[n] >= S.dispMin * 60 then
                    last[n] = os.clock()
                    useToy(n)
                    task.wait(1)
                end
            end
        end
        task.wait(5)
    end
end)

-- Auto quest: entrega y pide la quest del NPC elegido cada N segundos
task.spawn(function()
    while alive do
        if S.autoQuest then
            pcall(function()
                remote(CFG.Remotes.CompleteQuest, S.questNpc)
                task.wait(0.5)
                remote(CFG.Remotes.GiveQuest, S.questNpc)
            end)
        end
        task.wait(S.questEvery)
    end
end)

-- Hidden stickers: visita cada punto e intenta activarlo (sin verificar)
local function collectStickers()
    local f = Workspace:FindFirstChild("HiddenStickers")
    if not f then log("No existe Workspace.HiddenStickers"); return end
    if toyBusy then log("Espera: hay otro toy en uso"); return end
    toyBusy = true
    local h0 = hrp()
    local back = h0 and h0.CFrame
    local n = 0
    local ok, err = pcall(function()
        for _, p in ipairs(f:GetChildren()) do
            if not alive then break end
            if p:IsA("BasePart") and hrp() then
                n = n + 1
                hrp().CFrame = CFrame.new(p.Position + Vector3.new(0, 3, 0))
                task.wait(0.4)
                local r = hrp()
                if r and firetouchinterest then
                    pcall(firetouchinterest, r, p, 0)
                    pcall(firetouchinterest, r, p, 1)
                end
                for _, d in ipairs(p:GetDescendants()) do
                    if d:IsA("ProximityPrompt") and fireproximityprompt then pcall(fireproximityprompt, d) end
                    if d:IsA("ClickDetector") and fireclickdetector then pcall(fireclickdetector, d) end
                end
                task.wait(0.8)
            end
        end
    end)
    if hrp() and back and S.toyReturn then hrp().CFrame = back end
    toyBusy = false
    log("Stickers: visite " .. n .. " puntos" .. (ok and "" or (" (error: " .. tostring(err) .. ")")))
end

-- Farm
local pf = pages.Farm
addToggle(pf, "AFK Farm completo", "afk", function(v)
    for _, k in ipairs({ "claimHive", "autoDig", "tokens", "sprinklers", "convert", "farm" }) do
        if toggles[k] then toggles[k](v) end
    end
end)
addCycle(pf, "Campo", "field", fieldNames)
addCycle(pf, "Patron", "pattern", function() return { "Snake", "Random", "Center" } end)
addCycle(pf, "Movimiento", "move", function() return { "Teleport", "Walk" } end)
addToggle(pf, "Moverse por el campo", "farm")
addToggle(pf, "Auto dig", "autoDig")
addToggle(pf, "Recoger tokens", "tokens")
addToggle(pf, "Colocar sprinklers", "sprinklers")
addToggle(pf, "Convertir miel", "convert")
addToggle(pf, "Reclamar colmena", "claimHive")
addSlider(pf, "Convertir al (%)", "convertPct", 10, 100)
addSlider(pf, "Espera conversion (s)", "convertTimeout", 10, 90)
addSlider(pf, "Spread del patron (%)", "spread", 10, 100)
addSlider(pf, "Delay del patron (x0.1s)", "delay", 1, 20)
addSlider(pf, "Sprinkler cada (s)", "sprinklerDelay", 2, 30)

-- Utils
local pu = pages.Utils
addToggle(pu, "Walk speed", "walkOn")
addSlider(pu, "Velocidad", "walkSpeed", 16, 120)
addToggle(pu, "Jump power", "jumpOn")
addSlider(pu, "Salto", "jumpPower", 50, 200)
addToggle(pu, "Salto infinito", "infJump")
addToggle(pu, "Noclip", "noclip")
addToggle(pu, "Anti AFK", "antiAfk")
addToggle(pu, "Desactivar render 3D", "noRender", function(v)
    RunService:Set3dRenderingEnabled(not v)
end)
addSlider(pu, "FPS cap", "fpsCap", 15, 240, function(v)
    if setfpscap then setfpscap(v) end
end)
addButton(pu, "TP a mi colmena", function()
    local hive = myHive()
    local cf = hive and hiveCFrame(hive)
    if cf and hrp() then hrp().CFrame = cf + Vector3.new(0, 3, 0) else log("No tienes colmena") end
end)
addButton(pu, "Rejoin", function() TeleportService:Teleport(game.PlaceId, lp) end)
addNote(pu, "Teleports a campos:")
for _, f in ipairs(fields()) do
    addButton(pu, "TP: " .. f.Name, function()
        local h = hrp()
        if h then h.CFrame = CFrame.new(fieldTop(f)) end
    end)
end

addNote(pu, "Teleports a NPCs:")
do
    local npcs = Workspace:FindFirstChild("NPCs")
    if npcs then
        local list = npcs:GetChildren()
        table.sort(list, function(a, b) return a.Name < b.Name end)
        for _, n in ipairs(list) do
            local plat = n:FindFirstChild("Platform")
            if plat and plat:IsA("BasePart") and math.abs(plat.Position.Y) < 2000 then
                addButton(pu, "TP: " .. n.Name, function()
                    local h = hrp()
                    if h then h.CFrame = CFrame.new(plat.Position + Vector3.new(0, plat.Size.Y / 2 + 3, 0)) end
                end)
            end
        end
    end
end

-- ESP
local pe = pages.ESP
addToggle(pe, "ESP jugadores", "espPlayers")
addToggle(pe, "ESP monstruos", "espMonsters")
addToggle(pe, "Chams (resaltado)", "espChams")
addSlider(pe, "Distancia maxima", "espDist", 100, 2000)

-- Bees
local pb = pages.Bees
addCycle(pb, "Huevo", "egg", function() return CFG.EggTypes end)
addToggle(pb, "Auto hatch", "hatch")
addSlider(pb, "Hatch cada (s)", "hatchDelay", 2, 30)
addToggle(pb, "Auto comprar huevo Basic", "buyEgg")
addInput(pb, "Reserva de miel", "honeyReserve")
addNote(pb, "Aun no incluido: feed de abejas, quests, combate, webhook.")

-- Toys
local pt = pages.Extra
addNote(pt, "Cada boton te lleva al toy, lo activa y te devuelve. Sin verificar todavia: Instant Converter, boosters, Honeystorm y Meteor (el resto salio de tus logs).")
addToggle(pt, "Volver a mi posicion", "toyReturn")
addNote(pt, "Convertir al instante (para farm manual):")
addButton(pt, "Usar Micro-Converter (item)", function()
    remote(CFG.Remotes.Actives, { Name = "Micro-Converter" })
    log("Micro-Converter usado")
end)
addNote(pt, "Instant Converter del mapa:")
for _, n in ipairs(TOYS.converters) do
    addButton(pt, "Usar " .. n, function() task.spawn(useToy, n) end)
end
addNote(pt, "Dispensers:")
addButton(pt, "Usar todos los dispensers ahora", function() task.spawn(useAllDispensers) end)
addToggle(pt, "Auto dispensers", "autoDisp")
addSlider(pt, "Reintentar cada (min)", "dispMin", 1, 60)
for _, n in ipairs(TOYS.dispensers) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
addNote(pt, "Boosters y eventos:")
for _, n in ipairs(TOYS.boosters) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
for _, n in ipairs(TOYS.events) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
addNote(pt, "Viajes (no vuelven a tu posicion):")
for _, n in ipairs(TOYS.travel) do
    addButton(pt, n, function() task.spawn(useToy, n, true) end)
end

addNote(pt, "Quests. Bucko Bee: pedir y entregar verificados. Brown Bear 2: solo pedir verificado. Tu farm cumple los objetivos.")
addCycle(pt, "Quest NPC", "questNpc", function() return CFG.QuestNPCs end)
addToggle(pt, "Auto quest", "autoQuest")
addSlider(pt, "Entregar/pedir cada (s)", "questEvery", 5, 120)
addButton(pt, "Pedir quest ahora", function()
    remote(CFG.Remotes.GiveQuest, S.questNpc)
    log("Quest pedida: " .. S.questNpc)
end)
addButton(pt, "Entregar quest ahora", function()
    remote(CFG.Remotes.CompleteQuest, S.questNpc)
    log("Entrega enviada: " .. S.questNpc)
end)
addNote(pt, "Hidden stickers (sin verificar):")
addButton(pt, "Visitar hidden stickers", function() task.spawn(collectStickers) end)

-- Log
local pl = pages.Log
addButton(pl, "Exportar info del juego (debug)", function()
    local function names(inst)
        local t = {}
        if inst then
            for _, c in ipairs(inst:GetChildren()) do t[#t + 1] = c.Name .. " (" .. c.ClassName .. ")" end
        end
        return table.concat(t, "\n")
    end
    local hv = Workspace:FindFirstChild("Honeycombs")
    local first = hv and hv:GetChildren()[1]
    local out = "== ReplicatedStorage.Events ==\n" .. names(RS:FindFirstChild("Events"))
        .. "\n\n== Workspace ==\n" .. names(Workspace)
        .. "\n\n== Player ==\n" .. names(lp)
        .. "\n\n== CoreStats ==\n" .. names(lp:FindFirstChild("CoreStats"))
        .. "\n\n== FlowerZones ==\n" .. names(Workspace:FindFirstChild("FlowerZones"))
        .. "\n\n== Honeycombs[1] ==\n" .. names(first)
    if writefile then
        local ok = pcall(writefile, "bss_debug.txt", out)
        if ok then log("Guardado bss_debug.txt en workspace") end
    end
    if setclipboard then
        local ok = pcall(setclipboard, out)
        if ok then log("Info copiada al portapapeles: pegala en el chat") end
    end
end)
addButton(pl, "Cerrar script por completo", function() _G.BSSHubCleanup() end)

------------------------------------------------------------------
-- LIMPIEZA E INICIO
------------------------------------------------------------------
_G.BSSHubCleanup = function()
    alive = false
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for m in pairs(esp) do removeESP(m) end
    pcall(function() RunService:Set3dRenderingEnabled(true) end)
    pcall(function() gui:Destroy() end)
    _G.BSSHubCleanup = nil
end

showPage("Farm")
log("BSS Hub v1.1 cargado. Campo: " .. tostring(S.field))
if not ev(CFG.Remotes.Collect) then
    log("Aviso: no encuentro ReplicatedStorage.Events." .. CFG.Remotes.Collect .. " (estas en el juego correcto?)")
end
