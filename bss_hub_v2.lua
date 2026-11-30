--[[
  BSS Hub v2.0 - script propio para Bee Swarm Simulator
  Pestañas: Farm | Tokens | Quests | Player | Bees | Toys | ESP | Log
  UI propia sin librerías externas (funciona en móvil). Tecla RightControl = mostrar/ocultar.

  Novedades v2.0
  - GUI rectangular nueva (sidebar, tarjetas, sliders animados, barra de polen).
  - Prioridad de tokens: Link (recoge todo) > Míticas > Bucko/Riley > resto.
  - Reclama la colmena automáticamente al ejecutar (si no la tienes).
  - Sprinklers solo al inicio, dentro del field, uno por salto (se colocan al caer).

  Si algo no funciona, pulsa "Exportar info del juego" en la pestaña Log y
  pásame el texto para ajustar CFG.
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
    sprinklers = false, convert = false, claimHive = true,
    pattern = "Snake", move = "Teleport", field = nil,
    convertPct = 95, convertTimeout = 30, spread = 60, delay = 4,
    tokenPriority = true,
    sprinklerCount = 1, sprinklerGap = 12, sprinklerRedo = 0,
    walkOn = false, walkSpeed = 60, jumpOn = false, jumpPower = 80,
    infJump = false, noclip = false, antiAfk = true, noRender = false, fpsCap = 60,
    espPlayers = false, espMonsters = false, espChams = true, espDist = 600,
    egg = "Basic", hatch = false, hatchDelay = 6, buyEgg = false, honeyReserve = 0,
    toyReturn = true, autoDisp = false, dispMin = 10,
    autoQuest = false, questNpc = "Bucko Bee", questEvery = 20,
    autoSticker = false, stickerMin = 30,
}

-- Paleta (azul noche + miel)
local C = {
    bg     = Color3.fromRGB(12, 13, 22),
    panel  = Color3.fromRGB(18, 20, 33),
    item   = Color3.fromRGB(27, 30, 48),
    item2  = Color3.fromRGB(38, 42, 66),
    stroke = Color3.fromRGB(58, 63, 98),
    accent = Color3.fromRGB(255, 196, 56),
    accent2 = Color3.fromRGB(255, 138, 48),
    off    = Color3.fromRGB(58, 62, 90),
    text   = Color3.fromRGB(240, 241, 250),
    sub    = Color3.fromRGB(143, 150, 180),
    good   = Color3.fromRGB(95, 224, 140),
    bad    = Color3.fromRGB(255, 94, 104),
}

------------------------------------------------------------------
-- UI BASE
------------------------------------------------------------------
local uiOrder = 0
local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then
        if o:IsA("GuiObject") and o.LayoutOrder == 0 and parent:FindFirstChildOfClass("UIListLayout") then
            uiOrder = uiOrder + 1
            o.LayoutOrder = uiOrder
        end
        o.Parent = parent
    end
    return o
end
local function corner(o, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function stroke(o, color, th, tr)
    return new("UIStroke", { Color = color or C.stroke, Thickness = th or 1, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function gradient(o, c1, c2, rot)
    return new("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = rot or 0 }, o)
end
local function tween(o, t, props)
    pcall(function()
        TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
    end)
end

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

-- Ventana principal (rectangular, horizontal)
local WIN_W, WIN_H = 590, 350
local main = new("Frame", { Size = UDim2.fromOffset(WIN_W, WIN_H), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, BorderSizePixel = 0,
    ClipsDescendants = true, Visible = true }, gui)
corner(main, 8)
stroke(main, C.stroke, 1, 0.1)
local uiScale = new("UIScale", { Scale = 1 }, main)
do
    local cam = Workspace.CurrentCamera
    if cam then
        local vp = cam.ViewportSize
        uiScale.Scale = math.clamp(math.min(vp.X / (WIN_W + 40), vp.Y / (WIN_H + 40)), 0.6, 1)
    end
end

-- Barra superior
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
local headLine = new("Frame", { Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2),
    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, header)
gradient(headLine, C.accent, C.accent2, 0)
local logoBox = new("Frame", { Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(10, 6),
    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, header)
corner(logoBox, 6)
gradient(logoBox, C.accent, C.accent2, 45)
new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "🐝", TextSize = 15,
    Font = Enum.Font.GothamBold, TextColor3 = Color3.new(0, 0, 0) }, logoBox)
new("TextLabel", { Size = UDim2.fromOffset(120, 36), Position = UDim2.fromOffset(42, 0), BackgroundTransparency = 1,
    Text = "BSS HUB", TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 15,
    TextXAlignment = Enum.TextXAlignment.Left }, header)
new("TextLabel", { Size = UDim2.fromOffset(60, 36), Position = UDim2.fromOffset(112, 1), BackgroundTransparency = 1,
    Text = "v2.0", TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left }, header)

local function headerBtn(text, xoff, color)
    local b = new("TextButton", { Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, xoff, 0, 7),
        BackgroundColor3 = C.item, Text = text, TextColor3 = color or C.text, Font = Enum.Font.GothamBold,
        TextSize = 12, BorderSizePixel = 0, AutoButtonColor = false }, header)
    corner(b, 5)
    b.MouseEnter:Connect(function() tween(b, 0.12, { BackgroundColor3 = C.item2 }) end)
    b.MouseLeave:Connect(function() tween(b, 0.12, { BackgroundColor3 = C.item }) end)
    return b
end
local minBtn = headerBtn("–", -62)
local closeBtn = headerBtn("✕", -32, C.bad)
minBtn.MouseButton1Click:Connect(function() main.Visible = false end)
do
    local armed = false
    closeBtn.MouseButton1Click:Connect(function()
        if armed then
            if _G.BSSHubCleanup then _G.BSSHubCleanup() end
            return
        end
        armed = true
        closeBtn.Text = "?"
        closeBtn.BackgroundColor3 = C.bad
        closeBtn.TextColor3 = Color3.new(1, 1, 1)
        task.delay(2, function()
            armed = false
            pcall(function()
                closeBtn.Text = "✕"
                closeBtn.BackgroundColor3 = C.item
                closeBtn.TextColor3 = C.bad
            end)
        end)
    end)
end

local function makeDraggable(frame, handle, onClick, scaleObj)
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
                local sc = scaleObj and scaleObj.Scale or 1
                frame.Position = UDim2.new(startFramePos.X.Scale, startFramePos.X.Offset + d.X / sc,
                    startFramePos.Y.Scale, startFramePos.Y.Offset + d.Y / sc)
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
makeDraggable(main, header, nil, uiScale)

-- botón flotante para abrir/cerrar
local launcher = new("TextButton", { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(0, 10, 0.5, -21),
    BackgroundColor3 = Color3.new(1, 1, 1), Text = "🐝", TextColor3 = Color3.new(0, 0, 0),
    Font = Enum.Font.GothamBold, TextSize = 20, BorderSizePixel = 0, AutoButtonColor = false }, gui)
corner(launcher, 10)
gradient(launcher, C.accent, C.accent2, 45)
stroke(launcher, Color3.new(1, 1, 1), 1, 0.7)
makeDraggable(launcher, launcher, function() main.Visible = not main.Visible end)

track(UIS.InputBegan:Connect(function(i, gp)
    if not gp and i.KeyCode == Enum.KeyCode.RightControl then main.Visible = not main.Visible end
end))

-- Sidebar + contenido + footer
local FOOT_H = 26
local sidebar = new("Frame", { Size = UDim2.new(0, 118, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(0, 36),
    BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, sidebar)
new("Frame", { Size = UDim2.new(0, 1, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(118, 36),
    BackgroundColor3 = C.stroke, BackgroundTransparency = 0.5, BorderSizePixel = 0 }, main)

local content = new("Frame", { Size = UDim2.new(1, -119, 1, -(36 + FOOT_H)), Position = UDim2.fromOffset(119, 36),
    BackgroundTransparency = 1 }, main)

local footer = new("Frame", { Size = UDim2.new(1, 0, 0, FOOT_H), Position = UDim2.new(0, 0, 1, -FOOT_H),
    BackgroundColor3 = C.panel, BorderSizePixel = 0 }, main)
new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.stroke, BackgroundTransparency = 0.5,
    BorderSizePixel = 0 }, footer)

-- pestañas y páginas
local pages, tabBtns = {}, {}
local TABS = {
    { "Farm", "🌻" }, { "Tokens", "🎯" }, { "Quests", "📜" }, { "Player", "🏃" },
    { "Bees", "🐝" }, { "Toys", "🧸" }, { "ESP", "👁" }, { "Log", "📋" },
}
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, t in pairs(tabBtns) do
        local on = (n == name)
        tween(t.btn, 0.15, { BackgroundColor3 = on and C.item2 or C.panel })
        t.lbl.TextColor3 = on and C.accent or C.sub
        t.bar.Visible = on
    end
end
for _, tab in ipairs(TABS) do
    local name, icon = tab[1], tab[2]
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = C.panel, Text = "",
        AutoButtonColor = false, BorderSizePixel = 0 }, sidebar)
    corner(b, 6)
    local bar = new("Frame", { Size = UDim2.fromOffset(3, 14), Position = UDim2.new(0, 0, 0.5, -7),
        BackgroundColor3 = C.accent, BorderSizePixel = 0, Visible = false }, b)
    corner(bar, 2)
    new("TextLabel", { Size = UDim2.fromOffset(22, 28), Position = UDim2.fromOffset(6, 0), BackgroundTransparency = 1,
        Text = icon, TextSize = 13, Font = Enum.Font.Gotham, TextColor3 = C.text }, b)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(30, 0),
        BackgroundTransparency = 1, Text = name, TextColor3 = C.sub, Font = Enum.Font.GothamBold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left }, b)
    b.MouseButton1Click:Connect(function() showPage(name) end)
    b.MouseEnter:Connect(function()
        if not bar.Visible then tween(b, 0.12, { BackgroundColor3 = C.item }) end
    end)
    b.MouseLeave:Connect(function()
        if not bar.Visible then tween(b, 0.12, { BackgroundColor3 = C.panel }) end
    end)
    tabBtns[name] = { btn = b, lbl = lbl, bar = bar }
    local p = new("ScrollingFrame", { Size = UDim2.new(1, -14, 1, -12), Position = UDim2.fromOffset(8, 6),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.accent, AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(), Visible = false }, content)
    new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, p)
    new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, p)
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
        Text = os.date("%H:%M:%S ") .. tostring(msg), LayoutOrder = 100000 + logCount }, pages.Log)
    logLines[#logLines + 1] = l
    if #logLines > 60 then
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
local ROW_W = UDim2.new(1, 0, 0, 34)

local function card(page, h)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = C.item, BorderSizePixel = 0 }, page)
    corner(f, 6)
    stroke(f, C.stroke, 1, 0.55)
    return f
end

local function addSection(page, text)
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, page)
    new("TextLabel", { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1,
        Text = text, TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left }, f)
    local line = new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -3),
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.5, BorderSizePixel = 0 }, f)
    gradient(line, C.accent, C.bg, 0)
    return f
end

local function addToggle(page, text, key, cb)
    local row = card(page, 34)
    local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "",
        AutoButtonColor = false }, row)
    local lbl = new("TextLabel", { Size = UDim2.new(1, -64, 1, 0), Position = UDim2.fromOffset(12, 0),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local sw = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, row)
    corner(sw, 10)
    local knob = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, sw)
    corner(knob, 8)
    local function set(v, silent)
        S[key] = v and true or false
        tween(sw, 0.15, { BackgroundColor3 = S[key] and C.accent or C.off })
        tween(knob, 0.15, { Position = S[key] and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2) })
        tween(row, 0.15, { BackgroundColor3 = S[key] and Color3.fromRGB(36, 38, 58) or C.item })
        if cb and not silent then
            local ok, err = pcall(cb, S[key])
            if not ok then logOnce("Toggle " .. key .. ": " .. tostring(err)) end
        end
    end
    btn.MouseButton1Click:Connect(function() set(not S[key]) end)
    toggles[key] = set
    set(S[key], true)
end

local function addSlider(page, text, key, min, max, cb)
    local f = card(page, 48)
    new("TextLabel", { Size = UDim2.new(1, -80, 0, 20), Position = UDim2.fromOffset(12, 4),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, f)
    local val = new("TextLabel", { Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -72, 0, 4),
        BackgroundTransparency = 1, Text = tostring(S[key]), TextColor3 = C.accent, Font = Enum.Font.GothamBold,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right }, f)
    local bar = new("Frame", { Size = UDim2.new(1, -24, 0, 6), Position = UDim2.fromOffset(12, 32),
        BackgroundColor3 = C.off, BorderSizePixel = 0 }, f)
    corner(bar, 3)
    local rel0 = math.clamp((S[key] - min) / (max - min), 0, 1)
    local fill = new("Frame", { Size = UDim2.new(rel0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0 }, bar)
    corner(fill, 3)
    gradient(fill, C.accent, C.accent2, 0)
    local knob = new("Frame", { Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(rel0, 0, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
        ZIndex = 2 }, bar)
    corner(knob, 6)
    stroke(knob, C.accent, 2, 0)
    local dragging = false
    local function setFromX(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        local v = math.floor(min + rel * (max - min) + 0.5)
        S[key] = v
        local r2 = (v - min) / (max - min)
        fill.Size = UDim2.new(r2, 0, 1, 0)
        knob.Position = UDim2.new(r2, 0, 0.5, 0)
        val.Text = tostring(v)
        if cb then pcall(cb, v) end
    end
    local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 24),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, f)
    hit.InputBegan:Connect(function(i)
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

local function addButton(page, text, cb, primary)
    local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = primary and Color3.new(1, 1, 1) or C.item2,
        Text = text, TextColor3 = primary and Color3.new(0, 0, 0) or C.text, Font = Enum.Font.GothamBold,
        TextSize = 12, BorderSizePixel = 0, AutoButtonColor = false }, page)
    corner(b, 6)
    if primary then gradient(b, C.accent, C.accent2, 0) else stroke(b, C.stroke, 1, 0.55) end
    b.MouseEnter:Connect(function()
        if not primary then tween(b, 0.12, { BackgroundColor3 = C.stroke }) end
    end)
    b.MouseLeave:Connect(function()
        if not primary then tween(b, 0.12, { BackgroundColor3 = C.item2 }) end
    end)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb, b)
        if not ok then logOnce(text .. ": " .. tostring(err)) end
    end)
    return b
end

local function addCycle(page, label, key, getOptions, cb)
    local row = card(page, 34)
    new("TextLabel", { Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromOffset(12, 0),
        BackgroundTransparency = 1, Text = label, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local b = new("TextButton", { Size = UDim2.new(0.5, -20, 0, 24), Position = UDim2.new(0.5, 8, 0.5, -12),
        BackgroundColor3 = C.item2, Text = tostring(S[key] or "-") .. "  ›", TextColor3 = C.accent,
        Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0, AutoButtonColor = false,
        TextTruncate = Enum.TextTruncate.AtEnd }, row)
    corner(b, 5)
    b.MouseButton1Click:Connect(function()
        local opts = getOptions()
        if #opts == 0 then return end
        local idx = 0
        for i, o in ipairs(opts) do if o == S[key] then idx = i end end
        idx = (idx % #opts) + 1
        S[key] = opts[idx]
        b.Text = tostring(S[key]) .. "  ›"
        if cb then pcall(cb, S[key]) end
    end)
    return b
end

local function addInput(page, text, key)
    local row = card(page, 34)
    new("TextLabel", { Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromOffset(12, 0),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left }, row)
    local box = new("TextBox", { Size = UDim2.new(0.4, -20, 0, 24), Position = UDim2.new(0.6, 8, 0.5, -12),
        BackgroundColor3 = C.item2, Text = tostring(S[key]), TextColor3 = C.accent, Font = Enum.Font.GothamBold,
        TextSize = 12, ClearTextOnFocus = false, BorderSizePixel = 0 }, row)
    corner(box, 5)
    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then S[key] = n end
        box.Text = tostring(S[key])
    end)
end

local function addNote(page, text)
    return new("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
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

------------------------------------------------------------------
-- PRIORIDAD DE TOKENS
-- Tier: 3 = Link (recoge todo) | 2 = Míticas | 1 = Bucko/Riley | 0 = normal
-- Cada token se identifica por la textura de su decal. Los tiers se asignan
-- desde la pestaña "Tokens" (Escanear -> tocar el botón de cada token) y se
-- guardan en bss_hub_tokens.json si tu executor soporta writefile.
------------------------------------------------------------------
local TIER_FILE = "bss_hub_tokens.json"
local TIERS = { ["1629547638"] = 3 } -- Token Link (sin verificar: confirma con el escáner)
pcall(function()
    if isfile and readfile and isfile(TIER_FILE) then
        local d = HttpService:JSONDecode(readfile(TIER_FILE))
        if type(d) == "table" then TIERS = d end
    end
end)
local function saveTiers()
    pcall(function()
        if writefile then writefile(TIER_FILE, HttpService:JSONEncode(TIERS)) end
    end)
end

local tokenIdCache = setmetatable({}, { __mode = "k" })
local function tokenTexId(t)
    local c = tokenIdCache[t]
    if c then return c end
    local d = t:FindFirstChild("FrontDecal") or t:FindFirstChildWhichIsA("Decal", true)
        or t:FindFirstChildWhichIsA("Texture", true)
    local tex = d and d.Texture
    if (not tex or tex == "") and t:IsA("MeshPart") then tex = t.TextureID end
    if tex and tex ~= "" then
        local id = tostring(tonumber(tostring(tex):match("%d+")) or tex)
        tokenIdCache[t] = id
        return id
    end
    return nil
end
local function tokenTier(t)
    local id = tokenTexId(t)
    return id and TIERS[id] or 0
end

local visited = setmetatable({}, { __mode = "k" })
local function bestToken(f)
    local folder = Workspace:FindFirstChild("Collectibles")
    local h = hrp()
    if not folder or not h then return nil end
    local center = f.Position
    local rad = math.max(f.Size.X, f.Size.Z) / 2 + 10
    local best, bs
    for _, t in ipairs(folder:GetChildren()) do
        if t:IsA("BasePart") and (not visited[t] or os.clock() - visited[t] > 4) then
            local flat = Vector3.new(t.Position.X - center.X, 0, t.Position.Z - center.Z).Magnitude
            if flat <= rad then
                local tier = S.tokenPriority and tokenTier(t) or 0
                local score = tier * 10000 - (t.Position - h.Position).Magnitude
                if not bs or score > bs then best, bs = t, score end
            end
        end
    end
    return best
end

------------------------------------------------------------------
-- CONVERTIR
------------------------------------------------------------------
local converting = false
local toyBusy = false
local placing = false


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

------------------------------------------------------------------
-- SPRINKLERS (solo al inicio, dentro del field, uno por salto)
-- Se coloca cada sprinkler justo cuando el personaje va cayendo, para
-- evitar el bug que impide poner otro cerca.
------------------------------------------------------------------
local LAYOUTS = {
    [1] = { { 0, 0 } },
    [2] = { { -1, 0 }, { 1, 0 } },
    [3] = { { -1, -1 }, { 1, -1 }, { 0, 1 } },
    [4] = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } },
    [5] = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, 0 } },
    [6] = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 1 }, { 0, 1 }, { 1, 1 } },
}
local placedFor, placedAt = nil, 0

local function jumpAndPlace()
    local m, h = hum(), hrp()
    if not (m and h) then return false end
    -- esperar a estar en el suelo
    local t0 = os.clock()
    while alive and m.FloorMaterial == Enum.Material.Air and os.clock() - t0 < 1.5 do task.wait(0.05) end
    m:ChangeState(Enum.HumanoidStateType.Jumping)
    -- esperar a que empiece a caer
    local t1 = os.clock()
    while alive and os.clock() - t1 < 1.5 do
        task.wait(0.03)
        h = hrp()
        if not h then return false end
        if h.AssemblyLinearVelocity.Y < -2 then break end
    end
    -- esperar a estar a punto de tocar el suelo
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { lp.Character }
    rp.RespectCanCollide = true
    while alive and os.clock() - t1 < 2.5 do
        h = hrp()
        if not h then return false end
        local r = Workspace:Raycast(h.Position, Vector3.new(0, -14, 0), rp)
        local stand = m.HipHeight + h.Size.Y / 2
        if r and (h.Position.Y - r.Position.Y) <= stand + 1.5 then break end
        task.wait()
    end
    remote(CFG.Remotes.Actives, { Name = CFG.SprinklerName })
    return true
end

local function placeSprinklers(f, force)
    if placing then return end
    placing = true
    local ok, err = pcall(function()
        local c = f.Position
        local y = fieldTop(f).Y
        local n = math.clamp(S.sprinklerCount, 1, 6)
        local gapX = math.max(f.Size.X * 0.22, 12)
        local gapZ = math.max(f.Size.Z * 0.22, 12)
        for i, o in ipairs(LAYOUTS[n]) do
            if not alive or (not force and not S.sprinklers) then break end
            local h = hrp()
            if not h then break end
            h.CFrame = CFrame.new(c.X + o[1] * gapX, y, c.Z + o[2] * gapZ)
            task.wait(0.6)
            jumpAndPlace()
            log("Sprinkler " .. i .. "/" .. n .. " colocado en " .. f.Name)
            task.wait(S.sprinklerGap / 10)
        end
    end)
    if not ok then logOnce("Sprinklers: " .. tostring(err)) end
    placing = false
    placedFor, placedAt = f.Name, os.clock()
end

------------------------------------------------------------------
-- COLMENA (se reclama sola al ejecutar si no tienes una)
------------------------------------------------------------------
local function claimHiveNow()
    local hv = Workspace:WaitForChild("Honeycombs", 10)
    if not hv then log("Colmena: no encuentro Workspace.Honeycombs"); return false end
    if myHive() then return true, true end
    local function freeHives()
        local t = {}
        for _, c in ipairs(hv:GetChildren()) do
            local o = c:FindFirstChild("Owner")
            if o and o.Value == nil then t[#t + 1] = c end
        end
        return t
    end
    local function idOf(c)
        local id = c:FindFirstChild("HiveID")
        return (id and id.Value) or tonumber(tostring(c.Name):match("%d+"))
    end
    -- 1) solo con el remote
    for _, c in ipairs(freeHives()) do
        local idx = idOf(c)
        if idx then
            remote(CFG.Remotes.ClaimHive, idx)
            task.wait(1.2)
            if myHive() then return true end
        end
    end
    -- 2) acercándose a la colmena
    for _, c in ipairs(freeHives()) do
        local idx, cf, h = idOf(c), hiveCFrame(c), hrp()
        if idx and cf and h then
            h.CFrame = cf + Vector3.new(0, 3, 0)
            task.wait(0.5)
            remote(CFG.Remotes.ClaimHive, idx)
            task.wait(1.2)
            if myHive() then return true end
        end
    end
    return false
end

task.spawn(function()
    task.wait(1)
    if not (alive and S.claimHive) then return end
    local ok, res, already = pcall(claimHiveNow)
    if not ok then logOnce("Colmena: " .. tostring(res)); return end
    if res and already then log("Colmena: ya la tenías reclamada ✔")
    elseif res then log("Colmena: reclamada ✔")
    else log("Colmena: no pude reclamarla (¿están todas ocupadas?)") end
end)

task.spawn(function()
    while alive do
        task.wait(5)
        if S.claimHive and not myHive() and not converting and not toyBusy and not placing then
            pcall(claimHiveNow)
        end
    end
end)

------------------------------------------------------------------
-- BUCLE PRINCIPAL (movimiento / sprinklers / tokens / conversión)
------------------------------------------------------------------
task.spawn(function()
    while alive do
        local ok, err = pcall(function()
            if not (S.farm or S.tokens or S.convert) then return end
            local h = hrp()
            if not h or converting or toyBusy or placing then return end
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
                -- sprinklers: solo una vez al inicio en este field
                if S.sprinklers then
                    local due = placedFor ~= f.Name
                        or (S.sprinklerRedo > 0 and os.clock() - placedAt > S.sprinklerRedo * 60)
                    if due then placeSprinklers(f); return end
                end
            end
            if S.tokens then
                local t = bestToken(f)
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
    if toyBusy or placing then log("Espera: hay otro toy en uso"); return false end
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
    if toyBusy or placing then log("Espera: hay otro toy en uso"); return end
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

------------------------------------------------------------------
-- BARRA DE ESTADO (footer)
------------------------------------------------------------------
local function fmt(n)
    if not n then return "-" end
    local units = { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
    for _, u in ipairs(units) do
        if math.abs(n) >= u[1] then return string.format("%.2f%s", n / u[1], u[2]) end
    end
    return tostring(math.floor(n))
end

local pollenBar = new("Frame", { Size = UDim2.fromOffset(190, 14), Position = UDim2.fromOffset(10, 6),
    BackgroundColor3 = C.item, BorderSizePixel = 0 }, footer)
corner(pollenBar, 7)
local pollenFill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0 }, pollenBar)
corner(pollenFill, 7)
gradient(pollenFill, C.accent, C.accent2, 0)
local pollenTxt = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "Polen -",
    TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 10, ZIndex = 2 }, pollenBar)
pollenTxt.TextStrokeTransparency = 0.6
local statusTxt = new("TextLabel", { Size = UDim2.new(1, -220, 1, 0), Position = UDim2.fromOffset(210, 0),
    BackgroundTransparency = 1, Text = "", TextColor3 = C.sub, Font = Enum.Font.GothamMedium, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd }, footer)

task.spawn(function()
    while alive do
        pcall(function()
            local p, cap = coreStat("Pollen"), coreStat("Capacity")
            local rel = (p and cap and cap > 0) and math.clamp(p / cap, 0, 1) or 0
            tween(pollenFill, 0.3, { Size = UDim2.new(rel, 0, 1, 0) })
            pollenTxt.Text = "Polen " .. fmt(p) .. " / " .. fmt(cap)
            local on = S.farm or S.tokens
            statusTxt.Text = string.format("🍯 %s   •   Colmena %s   •   %s   •   Farm %s",
                fmt(coreStat("Honey")), myHive() and "✔" or "✘", tostring(S.field or "-"), on and "ON" or "OFF")
            statusTxt.TextColor3 = on and C.good or C.sub
        end)
        task.wait(0.4)
    end
end)

------------------------------------------------------------------
-- PÁGINA: FARM
------------------------------------------------------------------
local pf = pages.Farm
addSection(pf, "AUTOFARM")
addToggle(pf, "⚡ AFK Farm completo", "afk", function(v)
    for _, k in ipairs({ "autoDig", "tokens", "sprinklers", "convert", "farm" }) do
        if toggles[k] then toggles[k](v) end
    end
    if v and toggles.claimHive then toggles.claimHive(true) end
end)
addCycle(pf, "Campo", "field", fieldNames, function() placedFor = nil end)
addCycle(pf, "Patrón", "pattern", function() return { "Snake", "Random", "Center" } end)
addCycle(pf, "Movimiento", "move", function() return { "Teleport", "Walk" } end)
addToggle(pf, "Moverse por el campo", "farm")
addToggle(pf, "Auto dig", "autoDig")
addToggle(pf, "Recoger tokens", "tokens")
addToggle(pf, "Convertir miel", "convert")
addToggle(pf, "Reclamar colmena automáticamente", "claimHive")

addSection(pf, "SPRINKLERS")
addToggle(pf, "Colocar sprinklers al inicio", "sprinklers", function(v)
    if v then placedFor = nil end
end)
addSlider(pf, "Cantidad de sprinklers (según tu item)", "sprinklerCount", 1, 6)
addSlider(pf, "Pausa entre sprinklers (x0.1s)", "sprinklerGap", 5, 40)
addSlider(pf, "Re-colocar cada (min, 0 = nunca)", "sprinklerRedo", 0, 30)
addButton(pf, "Colocar sprinklers ahora", function()
    local f = curField()
    if not f then log("No hay campo seleccionado"); return end
    task.spawn(placeSprinklers, f, true)
end, true)

addSection(pf, "AJUSTES")
addSlider(pf, "Convertir al (%)", "convertPct", 10, 100)
addSlider(pf, "Espera conversión (s)", "convertTimeout", 10, 90)
addSlider(pf, "Spread del patrón (%)", "spread", 10, 100)
addSlider(pf, "Delay del patrón (x0.1s)", "delay", 1, 20)

------------------------------------------------------------------
-- PÁGINA: TOKENS (prioridad)
------------------------------------------------------------------
local pk = pages.Tokens
addSection(pk, "PRIORIDAD DE TOKENS")
addToggle(pk, "Priorizar tokens", "tokenPriority")
addNote(pk, "Orden al recoger: Link (recoge todo) > Míticas > Bucko/Riley > resto. "
    .. "Pulsa Escanear estando en el campo; verás el icono de cada token y con un toque "
    .. "eliges su prioridad. Se guarda solo.")

local TIER_NAMES = { [0] = "Normal", [1] = "Bucko/Riley", [2] = "Mítica", [3] = "Link (todo)" }
local TIER_COL = {
    [0] = C.off, [1] = Color3.fromRGB(70, 130, 230), [2] = Color3.fromRGB(160, 90, 235), [3] = C.accent,
}
local resHolder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1 }, pk)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, resHolder)

local function scanTokens()
    for _, c in ipairs(resHolder:GetChildren()) do
        if c:IsA("GuiObject") then c:Destroy() end
    end
    local counts = {}
    local folder = Workspace:FindFirstChild("Collectibles")
    if folder then
        for _, t in ipairs(folder:GetChildren()) do
            if t:IsA("BasePart") then
                local id = tokenTexId(t)
                if id then counts[id] = (counts[id] or 0) + 1 end
            end
        end
    end
    for k in pairs(TIERS) do counts[k] = counts[k] or 0 end
    local list = {}
    for k, n in pairs(counts) do list[#list + 1] = { id = k, n = n } end
    table.sort(list, function(a, b)
        local ta, tb = TIERS[a.id] or 0, TIERS[b.id] or 0
        if ta ~= tb then return ta > tb end
        if a.n ~= b.n then return a.n > b.n end
        return a.id < b.id
    end)
    if #list == 0 then log("Escáner: no veo tokens ahora mismo, ve a un campo y vuelve a escanear") end
    for _, e in ipairs(list) do
        local row = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = C.item,
            BorderSizePixel = 0 }, resHolder)
        corner(row, 6)
        stroke(row, C.stroke, 1, 0.55)
        new("ImageLabel", { Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(6, 5),
            BackgroundColor3 = C.item2, BorderSizePixel = 0, Image = "rbxassetid://" .. e.id,
            ScaleType = Enum.ScaleType.Fit }, row)
        new("TextLabel", { Size = UDim2.new(1, -170, 1, 0), Position = UDim2.fromOffset(44, 0),
            BackgroundTransparency = 1, Text = "ID " .. e.id .. "\nen mapa: " .. e.n, TextColor3 = C.text,
            Font = Enum.Font.Gotham, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left }, row)
        local tb = new("TextButton", { Size = UDim2.fromOffset(112, 24), Position = UDim2.new(1, -118, 0.5, -12),
            BackgroundColor3 = TIER_COL[TIERS[e.id] or 0], Text = TIER_NAMES[TIERS[e.id] or 0],
            TextColor3 = (TIERS[e.id] or 0) == 3 and Color3.new(0, 0, 0) or Color3.new(1, 1, 1),
            Font = Enum.Font.GothamBold, TextSize = 11, BorderSizePixel = 0, AutoButtonColor = false }, row)
        corner(tb, 5)
        tb.MouseButton1Click:Connect(function()
            local nt = ((TIERS[e.id] or 0) + 1) % 4
            TIERS[e.id] = nt > 0 and nt or nil
            tb.Text = TIER_NAMES[nt]
            tb.BackgroundColor3 = TIER_COL[nt]
            tb.TextColor3 = nt == 3 and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
            saveTiers()
        end)
    end
    log("Escáner: " .. #list .. " tipos de token")
end
addButton(pk, "🔍 Escanear tokens del mapa", scanTokens, true)

------------------------------------------------------------------
-- PÁGINA: PLAYER
------------------------------------------------------------------
local pu = pages.Player
addSection(pu, "MOVIMIENTO")
addToggle(pu, "Walk speed", "walkOn")
addSlider(pu, "Velocidad", "walkSpeed", 16, 120)
addToggle(pu, "Jump power", "jumpOn")
addSlider(pu, "Salto", "jumpPower", 50, 200)
addToggle(pu, "Salto infinito", "infJump")
addToggle(pu, "Noclip", "noclip")
addSection(pu, "SISTEMA")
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
addSection(pu, "TELEPORTS A CAMPOS")
for _, f in ipairs(fields()) do
    addButton(pu, "TP: " .. f.Name, function()
        local h = hrp()
        if h then h.CFrame = CFrame.new(fieldTop(f)) end
    end)
end
addSection(pu, "TELEPORTS A NPCs")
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

------------------------------------------------------------------
-- PÁGINA: ESP
------------------------------------------------------------------
local pe = pages.ESP
addSection(pe, "ESP")
addToggle(pe, "ESP jugadores", "espPlayers")
addToggle(pe, "ESP monstruos", "espMonsters")
addToggle(pe, "Chams (resaltado)", "espChams")
addSlider(pe, "Distancia máxima", "espDist", 100, 2000)

------------------------------------------------------------------
-- PÁGINA: BEES
------------------------------------------------------------------
local pb = pages.Bees
addSection(pb, "HATCH")
addCycle(pb, "Huevo", "egg", function() return CFG.EggTypes end)
addToggle(pb, "Auto hatch", "hatch")
addSlider(pb, "Hatch cada (s)", "hatchDelay", 2, 30)
addToggle(pb, "Auto comprar huevo Basic", "buyEgg")
addInput(pb, "Reserva de miel", "honeyReserve")
addNote(pb, "Aún no incluido: feed de abejas, combate, webhook.")

------------------------------------------------------------------
-- PÁGINA: QUESTS
------------------------------------------------------------------
local pq = pages.Quests
addSection(pq, "QUESTS")
addNote(pq, "Bucko Bee: pedir y entregar verificados. Brown Bear 2: solo pedir verificado. Tu farm cumple los objetivos.")
addCycle(pq, "Quest NPC", "questNpc", function() return CFG.QuestNPCs end)
addToggle(pq, "Auto quest", "autoQuest")
addSlider(pq, "Entregar/pedir cada (s)", "questEvery", 5, 120)
addButton(pq, "Pedir quest ahora", function()
    remote(CFG.Remotes.GiveQuest, S.questNpc)
    log("Quest pedida: " .. S.questNpc)
end)
addButton(pq, "Entregar quest ahora", function()
    remote(CFG.Remotes.CompleteQuest, S.questNpc)
    log("Entrega enviada: " .. S.questNpc)
end)
addSection(pq, "HIDDEN STICKERS (sin verificar)")
addButton(pq, "Visitar hidden stickers", function() task.spawn(collectStickers) end)

------------------------------------------------------------------
-- PÁGINA: TOYS
------------------------------------------------------------------
local pt = pages.Toys
addNote(pt, "Cada botón te lleva al toy, lo activa y te devuelve. Sin verificar todavía: Instant Converter, boosters, Honeystorm y Meteor (el resto salió de tus logs).")
addToggle(pt, "Volver a mi posición", "toyReturn")
addSection(pt, "CONVERTIR AL INSTANTE")
addButton(pt, "Usar Micro-Converter (item)", function()
    remote(CFG.Remotes.Actives, { Name = "Micro-Converter" })
    log("Micro-Converter usado")
end)
for _, n in ipairs(TOYS.converters) do
    addButton(pt, "Usar " .. n, function() task.spawn(useToy, n) end)
end
addSection(pt, "DISPENSERS")
addButton(pt, "Usar todos los dispensers ahora", function() task.spawn(useAllDispensers) end, true)
addToggle(pt, "Auto dispensers", "autoDisp")
addSlider(pt, "Reintentar cada (min)", "dispMin", 1, 60)
for _, n in ipairs(TOYS.dispensers) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
addSection(pt, "BOOSTERS Y EVENTOS")
for _, n in ipairs(TOYS.boosters) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
for _, n in ipairs(TOYS.events) do
    addButton(pt, n, function() task.spawn(useToy, n) end)
end
addSection(pt, "VIAJES (no vuelven a tu posición)")
for _, n in ipairs(TOYS.travel) do
    addButton(pt, n, function() task.spawn(useToy, n, true) end)
end

------------------------------------------------------------------
-- PÁGINA: LOG
------------------------------------------------------------------
local pl = pages.Log
addSection(pl, "DEBUG")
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
        if ok then log("Info copiada al portapapeles: pégala en el chat") end
    end
end)
addButton(pl, "Cerrar script por completo", function() _G.BSSHubCleanup() end)
addSection(pl, "REGISTRO")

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
log("BSS Hub v2.0 cargado. Campo: " .. tostring(S.field))
if not ev(CFG.Remotes.Collect) then
    log("Aviso: no encuentro ReplicatedStorage.Events." .. CFG.Remotes.Collect .. " (¿estás en el juego correcto?)")
end
