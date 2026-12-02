-- BSS Data Exporter v1  |  Solo LEE datos del juego, no automatiza nada
-- Botones: Quests / Tokens / Stickers / Espia de remotes
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

-- ========== utilidades ==========
local function ser(v, d, seen, cap)
	d = d or 0
	seen = seen or {}
	cap = cap or 40
	local t = typeof(v)
	if t == "string" then
		return '"' .. v:sub(1, 80) .. '"'
	elseif t == "table" then
		if seen[v] or d >= 4 then return "{...}" end
		seen[v] = true
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > cap then parts[#parts + 1] = "..." break end
			parts[#parts + 1] = tostring(k) .. "=" .. ser(x, d + 1, seen, cap)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif t == "Instance" then
		return "Inst<" .. v:GetFullName() .. ">"
	elseif t == "function" then
		return "fn"
	else
		return tostring(v)
	end
end

local function pos3(p)
	if not p then return "?" end
	return string.format("(%.0f,%.0f,%.0f)", p.X, p.Y, p.Z)
end

local function shown(g)
	local x = g
	while x and x ~= lp.PlayerGui do
		if x:IsA("GuiObject") and not x.Visible then return false end
		if x:IsA("ScreenGui") and not x.Enabled then return false end
		x = x.Parent
	end
	return true
end

local function clean(s)
	s = tostring(s):gsub("<[^>]+>", ""):gsub("[\r\n]+", " | ")
	return s
end

-- Lee ModuleScripts cuyo nombre coincida con los patrones (datos de quests, tokens, etc.)
local function modules(pats, o)
	local roots = { RS, lp:FindFirstChild("PlayerScripts"), game:GetService("StarterPlayer") }
	local count = 0
	for _, root in ipairs(roots) do
		if root then
			for _, m in ipairs(root:GetDescendants()) do
				if m:IsA("ModuleScript") then
					local ln = m.Name:lower()
					for _, p in ipairs(pats) do
						if ln:find(p) then
							count = count + 1
							if count > 15 then return end
							o[#o + 1] = "-- Module: " .. m:GetFullName()
							local ok, res = pcall(require, m)
							if ok then
								local s = ser(res)
								if #s > 12000 then s = s:sub(1, 12000) .. " ...(cortado)" end
								o[#o + 1] = s
							else
								o[#o + 1] = "(no se pudo leer: " .. tostring(res):sub(1, 80) .. ")"
							end
							break
						end
					end
				end
			end
		end
	end
end

-- ========== exportadores ==========
local function exportQuests()
	local o = {}
	o[#o + 1] = "== Textos en PlayerGui (visibles) =="
	local hidden = {}
	local dup = {}
	pcall(function()
		for _, d in ipairs(lp.PlayerGui:GetDescendants()) do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then
				local path = d:GetFullName():gsub("^.-PlayerGui%.", "")
				local txt = clean(d.Text)
				local key = path .. txt
				if not dup[key] and #txt > 5 then
					dup[key] = true
					if shown(d) then
						o[#o + 1] = path .. " = " .. txt
					elseif path:lower():find("quest") then
						hidden[#hidden + 1] = "[oculto] " .. path .. " = " .. txt
					end
				end
			end
		end
	end)
	o[#o + 1] = "\n== Textos ocultos de quests =="
	for _, h in ipairs(hidden) do o[#o + 1] = h end

	o[#o + 1] = "\n== Instancias con 'quest' en el nombre =="
	pcall(function()
		local n = 0
		for _, d in ipairs(lp.PlayerGui:GetDescendants()) do
			if d.Name:lower():find("quest") then
				n = n + 1
				if n > 60 then break end
				o[#o + 1] = d:GetFullName():gsub("^.-PlayerGui%.", "") .. " [" .. d.ClassName .. "]"
			end
		end
	end)

	o[#o + 1] = "\n== Remotes en ReplicatedStorage.Events =="
	pcall(function()
		local names = {}
		for _, e in ipairs(RS.Events:GetChildren()) do names[#names + 1] = e.Name .. " [" .. e.ClassName .. "]" end
		table.sort(names)
		o[#o + 1] = table.concat(names, "\n")
	end)

	o[#o + 1] = "\n== Datos de modulos (quests / npc) =="
	pcall(modules, { "quest", "npc" }, o)
	return table.concat(o, "\n")
end

local function exportTokens()
	local o = {}
	local folder = workspace:FindFirstChild("Collectibles")
	if not folder then return "No existe Workspace.Collectibles" end
	local kids = folder:GetChildren()
	o[#o + 1] = "Total tokens ahora: " .. #kids
	local groups, order = {}, {}
	for _, c in ipairs(kids) do
		local texs = {}
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("Decal") or d:IsA("Texture") then
				texs[#texs + 1] = d.Name .. ":" .. tostring(d.Texture)
			end
		end
		if c:IsA("MeshPart") then texs[#texs + 1] = "Mesh:" .. tostring(c.TextureID) end
		table.sort(texs)
		local key = c.Name .. " | " .. table.concat(texs, " | ")
		local g = groups[key]
		if not g then
			local attrs = {}
			pcall(function() attrs = c:GetAttributes() end)
			local p
			pcall(function() p = c:IsA("BasePart") and c.Position or c:GetPivot().Position end)
			g = { n = 0, pos = pos3(p), size = c:IsA("BasePart") and pos3(c.Size) or "?", attrs = ser(attrs) }
			groups[key] = g
			order[#order + 1] = key
		end
		g.n = g.n + 1
	end
	table.sort(order, function(a, b) return groups[a].n > groups[b].n end)
	o[#o + 1] = "\n== Tipos de token (agrupados por nombre + textura) =="
	for _, k in ipairs(order) do
		local g = groups[k]
		o[#o + 1] = "x" .. g.n .. "  " .. k .. "\n    ejemplo pos=" .. g.pos .. " size=" .. g.size .. " attrs=" .. g.attrs
	end
	o[#o + 1] = "\n== Datos de modulos (token / collectible / bee) =="
	pcall(modules, { "token", "collectible", "bee", "pickup", "loot" }, o)
	return table.concat(o, "\n")
end

local function exportStickers()
	local o = {}
	local f = workspace:FindFirstChild("HiddenStickers")
	if not f then return "No existe Workspace.HiddenStickers" end
	for i, p in ipairs(f:GetChildren()) do
		local pos
		pcall(function() pos = p:IsA("BasePart") and p.Position or p:GetPivot().Position end)
		local attrs = {}
		pcall(function() attrs = p:GetAttributes() end)
		local kids = {}
		for _, d in ipairs(p:GetDescendants()) do kids[#kids + 1] = d.Name .. "[" .. d.ClassName .. "]" end
		o[#o + 1] = i .. ". " .. p.Name .. " [" .. p.ClassName .. "] pos=" .. pos3(pos)
			.. " CanTouch=" .. tostring(p:IsA("BasePart") and p.CanTouch or "?")
			.. " attrs=" .. ser(attrs) .. " hijos=" .. table.concat(kids, ",")
	end
	o[#o + 1] = "\nHiddenStickerEvent existe: " .. tostring(pcall(function() return RS.Events.HiddenStickerEvent end))
	o[#o + 1] = "Tip: enciende el espia y recoge un sticker a mano para ver su ID junto a la posicion."
	return table.concat(o, "\n")
end

-- ========== espia de remotes ==========
local spyOn, spyAll = false, false
local spyLog = {}
local watch = {
	HiddenStickerEvent = true, GiveQuestFromPool = true, CompleteQuestFromPool = true,
	UpdatePlayerNPCState = true, ToyEvent = true, PlayerHiveCommand = true,
}
local skip = {
	ToolCollect = true, ParachuteCommand = true, RetrievePlayerStat = true,
	RetrieveCachedPlayerStat = true, RetrievePlayerStatsSummary = true, RetrievePlayerStats = true,
}

local spyOk = pcall(function()
	local old
	local wrap = newcclosure or function(f) return f end
	old = hookmetamethod(game, "__namecall", wrap(function(self, ...)
		local m = getnamecallmethod()
		if spyOn and (m == "FireServer" or m == "InvokeServer") and typeof(self) == "Instance" then
			local n = self.Name
			if watch[n] or (spyAll and not skip[n]) then
				local args = table.pack(...)
				pcall(function()
					local a = {}
					for i = 1, args.n do a[i] = ser(args[i]) end
					local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
					spyLog[#spyLog + 1] = n .. ":" .. m .. "(" .. table.concat(a, ", ") .. ")  pos="
						.. pos3(hrp and hrp.Position)
				end)
			end
		end
		return old(self, ...)
	end))
end)

-- ========== interfaz ==========
pcall(function()
	local parentGui = (gethui and gethui()) or game:GetService("CoreGui")
	local ex = parentGui:FindFirstChild("BSSExporter")
	if ex then ex:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "BSSExporter"
gui.ResetOnSpawn = false
local okParent = pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not okParent then gui.Parent = lp.PlayerGui end

local UIS = game:GetService("UserInputService")
local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 190, 0, 0)
frame.AutomaticSize = Enum.AutomaticSize.Y
frame.Position = UDim2.new(1, -200, 0.12, 0) -- arriba a la derecha, lejos del joystick y del salto
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
frame.BackgroundTransparency = 0.1
frame.Active = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local lay = Instance.new("UIListLayout", frame)
lay.Padding = UDim.new(0, 4)
lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
lay.SortOrder = Enum.SortOrder.LayoutOrder
local pad = Instance.new("UIPadding", frame)
pad.PaddingTop = UDim.new(0, 5)
pad.PaddingBottom = UDim.new(0, 5)

-- barra superior: arrastra desde aqui; el boton "-" minimiza
local header = Instance.new("Frame")
header.Size = UDim2.new(1, -10, 0, 28)
header.BackgroundTransparency = 1
header.LayoutOrder = 0
header.Parent = frame

local bar = Instance.new("TextButton")
bar.Size = UDim2.new(1, -34, 1, 0)
bar.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
bar.TextColor3 = Color3.new(1, 1, 1)
bar.TextScaled = true
bar.Text = "BSS  (arrastra)"
bar.AutoButtonColor = false
bar.Parent = header
Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 6)

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 30, 1, 0)
minBtn.Position = UDim2.new(1, -30, 0, 0)
minBtn.BackgroundColor3 = Color3.fromRGB(90, 50, 50)
minBtn.TextColor3 = Color3.new(1, 1, 1)
minBtn.TextScaled = true
minBtn.Text = "-"
minBtn.Parent = header
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local dragging, dragStart, startPos
bar.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
		dragging, dragStart, startPos = true, i.Position, frame.Position
		i.Changed:Connect(function()
			if i.UserInputState == Enum.UserInputState.End then dragging = false end
		end)
	end
end)
UIS.InputChanged:Connect(function(i)
	if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
		local d = i.Position - dragStart
		frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

local bodyBtns = {}
local collapsed = false
minBtn.MouseButton1Click:Connect(function()
	collapsed = not collapsed
	for _, b in ipairs(bodyBtns) do b.Visible = not collapsed end
	minBtn.Text = collapsed and "+" or "-"
end)

local function button(text, cb)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -10, 0, 32)
	b.LayoutOrder = #bodyBtns + 1
	b.BackgroundColor3 = Color3.fromRGB(55, 55, 70)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextScaled = true
	b.Text = text
	b.Parent = frame
	bodyBtns[#bodyBtns + 1] = b
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseButton1Click:Connect(function() cb(b) end)
	return b
end

local function deliver(file, text, b, label)
	pcall(function() if writefile then writefile(file, text) end end)
	local copied = false
	pcall(function() if setclipboard then setclipboard(text) copied = true end end)
	b.Text = label .. (copied and " OK " or " (archivo) ") .. #text
end

button("1. Exportar QUESTS", function(b)
	b.Text = "Leyendo..."
	local ok, res = pcall(exportQuests)
	deliver("bss_quests.txt", ok and res or ("ERROR: " .. tostring(res)), b, "1. Quests")
end)
button("2. Exportar TOKENS", function(b)
	b.Text = "Leyendo..."
	local ok, res = pcall(exportTokens)
	deliver("bss_tokens.txt", ok and res or ("ERROR: " .. tostring(res)), b, "2. Tokens")
end)
button("3. Exportar STICKERS", function(b)
	b.Text = "Leyendo..."
	local ok, res = pcall(exportStickers)
	deliver("bss_stickers.txt", ok and res or ("ERROR: " .. tostring(res)), b, "3. Stickers")
end)
button("4. Espia: OFF", function(b)
	if not spyOk then b.Text = "Espia no soportada" return end
	spyOn = not spyOn
	b.Text = "4. Espia: " .. (spyOn and "ON" or "OFF")
end)
button("5. Espia todos: OFF", function(b)
	spyAll = not spyAll
	b.Text = "5. Espia todos: " .. (spyAll and "ON" or "OFF")
end)
button("6. Copiar log espia", function(b)
	local s = #spyLog > 0 and table.concat(spyLog, "\n") or "(log vacio)"
	deliver("bss_spy.txt", s, b, "6. Log")
end)
button("Cerrar", function() gui:Destroy() end)
