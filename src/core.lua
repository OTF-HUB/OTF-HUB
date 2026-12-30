return function(ctx)
	local Players = game:GetService("Players")
	local Lighting = game:GetService("Lighting")
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local Stats = game:GetService("Stats")
	local VirtualUser = game:GetService("VirtualUser")

	local player = Players.LocalPlayer
	print("[OTF] core loaded")

	local function getGuiParent()
		local ok, hui = pcall(function() return gethui and gethui() end)
		if ok and hui then return hui end
		local okCore, core = pcall(function() return game:GetService("CoreGui") end)
		if okCore and core then
			local testOk = pcall(function()
				local f = Instance.new("Folder")
				f.Parent = core
				f:Destroy()
			end)
			if testOk then return core end
		end
		return player:WaitForChild("PlayerGui")
	end

	local guiParent = getGuiParent()
	if guiParent:FindFirstChild("OTFGlassV4") then
		guiParent.OTFGlassV4:Destroy()
	end

	local Theme = {
		Bg = Color3.fromRGB(22, 23, 28),
		BgTrans = 0.25,
		Glass = Color3.fromRGB(48, 50, 58),
		GlassTrans = 0.48,
		Stroke = Color3.fromRGB(255, 255, 255),
		StrokeTrans = 0.72,
		Accent = Color3.fromRGB(255, 255, 255),
		Text = Color3.fromRGB(248, 249, 252),
		Muted = Color3.fromRGB(175, 180, 192),
		Online = Color3.fromRGB(52, 211, 153),
		Active = Color3.fromRGB(255, 70, 70),
	}

	local function make(class, props, parent)
		local inst = Instance.new(class)
		for k, v in pairs(props) do inst[k] = v end
		if parent then inst.Parent = parent end
		return inst
	end
	local function corner(parent, r)
		return make("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
	end
	local function glassStroke(parent, color, trans, thickness)
		local s = make("UIStroke", {
			Color = color or Theme.Stroke,
			Thickness = thickness or 1,
			Transparency = trans or Theme.StrokeTrans,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, parent)
		make("UIGradient", {
			Rotation = 135,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(0.55, 0.72),
				NumberSequenceKeypoint.new(1, 0.92),
			}),
		}, s)
		return s
	end
	local function tween(obj, t, props, style, dir)
		local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
		tw:Play()
		return tw
	end
	local function makeDraggable(handle, target)
		local dragging, dragStart, startPos
		handle.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, dragStart, startPos = true, input.Position, target.Position
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - dragStart
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	local blur
	pcall(function()
		blur = Lighting:FindFirstChild("OTFIOSBlur") or Instance.new("BlurEffect")
		blur.Name = "OTFIOSBlur"
		blur.Size = 0
		blur.Parent = Lighting
	end)
	local function setBlur(active)
		if blur and blur.Parent then
			pcall(function() tween(blur, 0.25, { Size = active and 6 or 0 }) end)
		end
	end

	local gui = make("ScreenGui", {
		Name = "OTFGlassV4", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = 999999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, guiParent)

	local floatBtn = make("TextButton", {
		Size = UDim2.fromOffset(56, 56), Position = UDim2.fromScale(0.06, 0.30),
		BackgroundColor3 = Theme.Glass, BackgroundTransparency = 0.25, Text = "OTF",
		Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Theme.Text,
		Visible = false, AutoButtonColor = false, ZIndex = 100,
	}, gui)
	corner(floatBtn, 28)
	glassStroke(floatBtn, Theme.Stroke, 0.4, 1.3)
	local floatScale = make("UIScale", { Scale = 1 }, floatBtn)
	makeDraggable(floatBtn, floatBtn)

	local mainSize = UDim2.fromOffset(560, 360)
	local mainCenterPos = UDim2.fromScale(0.5, 0.5)
	local main = make("Frame", {
		Size = mainSize, Position = mainCenterPos, AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = Theme.BgTrans,
		ClipsDescendants = true, Visible = false, ZIndex = 50,
	}, gui)
	corner(main, 22)
	glassStroke(main, Theme.Stroke, 0.72, 1.2)
	local mainScale = make("UIScale", { Scale = 1 }, main)
	make("UISizeConstraint", { MinSize = Vector2.new(320, 220), MaxSize = Vector2.new(640, 420) }, main)

	local topbar = make("Frame", {
		Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Theme.Glass,
		BackgroundTransparency = 0.65, BorderSizePixel = 0, ZIndex = 52,
	}, main)
	makeDraggable(topbar, main)

	local topBadge = make("Frame", {
		Size = UDim2.fromOffset(42, 26), Position = UDim2.fromOffset(14, 11),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.35, ZIndex = 53,
	}, topbar)
	corner(topBadge, 8)
	glassStroke(topBadge, Theme.Stroke, 0.55, 1)
	make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "OTF",
		Font = Enum.Font.GothamBlack, TextSize = 12, TextColor3 = Theme.Text, ZIndex = 54,
	}, topBadge)
	make("TextLabel", {
		Size = UDim2.new(0, 240, 1, 0), Position = UDim2.fromOffset(64, 0),
		BackgroundTransparency = 1, Text = "OTF GLASS // v4.0", Font = Enum.Font.GothamBlack,
		TextSize = 14, TextColor3 = Theme.Text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 53,
	}, topbar)

	local function topBtn(text, offsetX)
		local b = make("TextButton", {
			Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, offsetX, 0.5, -15),
			BackgroundColor3 = Theme.Glass, BackgroundTransparency = 0.4, Text = text,
			Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Theme.Text,
			AutoButtonColor = false, ZIndex = 54,
		}, topbar)
		corner(b, 15)
		glassStroke(b, Theme.Stroke, 0.78, 0.9)
		return b
	end
	local minBtn = topBtn("–", -74)
	local closeBtn = topBtn("×", -38)

	local Hooks = {}
	local transitioning = false

	local function collapseToLogo()
		if transitioning or not main.Visible then return end
		transitioning = true
		setBlur(false)
		local targetCenter = Vector2.new(
			floatBtn.AbsolutePosition.X + floatBtn.AbsoluteSize.X * 0.5,
			floatBtn.AbsolutePosition.Y + floatBtn.AbsoluteSize.Y * 0.5
		)
		tween(main, 0.3, { Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y), BackgroundTransparency = 0.95 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		local twScale = tween(mainScale, 0.3, { Scale = 0.08 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		twScale.Completed:Wait()
		main.Visible = false
		main.Position, main.BackgroundTransparency, mainScale.Scale = mainCenterPos, Theme.BgTrans, 1
		floatScale.Scale, floatBtn.Visible = 0.3, true
		tween(floatScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		transitioning = false
	end

	local function showMainDirect()
		floatBtn.Visible = false
		main.Position, main.BackgroundTransparency, mainScale.Scale, main.Visible = mainCenterPos, 0.9, 0.9, true
		tween(main, 0.25, { BackgroundTransparency = Theme.BgTrans })
		tween(mainScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		if Hooks.refresh then Hooks.refresh() end
	end

	local function openMenuWithIntro()
		if transitioning or not gui.Parent then return end
		transitioning = true
		floatBtn.Visible = false
		setBlur(false)
		local intro = make("Frame", {
			Size = UDim2.fromOffset(290, 74), Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.28, ZIndex = 200,
		}, gui)
		corner(intro, 18)
		local introStroke = glassStroke(intro, Theme.Stroke, 0.45, 1.2)
		local introScale = make("UIScale", { Scale = 0.94 }, intro)
		tween(introScale, 0.25, { Scale = 1 })
		local typeLbl = make("TextLabel", {
			Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0),
			BackgroundTransparency = 1, Text = "|", Font = Enum.Font.GothamBlack, TextSize = 28, TextColor3 = Theme.Text, ZIndex = 201,
		}, intro)
		task.spawn(function()
			local target, current, cursorOn = "OTF HUB", "", true
			for i = 1, #target do
				if not (intro and intro.Parent) then return end
				current = string.sub(target, 1, i)
				typeLbl.Text = current .. "|"
				task.wait(string.sub(target, i, i) == " " and 0.28 or 0.24)
			end
			for _ = 1, 3 do
				if not (intro and intro.Parent) then return end
				cursorOn = not cursorOn
				typeLbl.Text = current .. (cursorOn and "|" or " ")
				task.wait(0.22)
			end
			if intro and intro.Parent then
				typeLbl.Text = current
				tween(intro, 0.24, { BackgroundTransparency = 1 })
				tween(introStroke, 0.24, { Transparency = 1 })
				tween(typeLbl, 0.24, { TextTransparency = 1 })
				task.wait(0.26)
				intro:Destroy()
			end
			showMainDirect()
			transitioning = false
		end)
	end

	minBtn.MouseButton1Click:Connect(collapseToLogo)
	floatBtn.MouseButton1Click:Connect(openMenuWithIntro)
	closeBtn.MouseButton1Click:Connect(function()
		setBlur(false)
		task.delay(0.25, function()
			if blur and blur.Parent then pcall(function() blur:Destroy() end) end
		end)
		gui:Destroy()
	end)

	local sidebar = make("Frame", {
		Size = UDim2.new(0, 156, 1, -60), Position = UDim2.fromOffset(10, 54),
		BackgroundColor3 = Theme.Glass, BackgroundTransparency = 0.62, ZIndex = 52,
	}, main)
	corner(sidebar, 18)
	glassStroke(sidebar, Theme.Stroke, 0.82, 1)

	local tabList = make("Frame", {
		Size = UDim2.new(1, -16, 1, -74), Position = UDim2.fromOffset(8, 12), BackgroundTransparency = 1, ZIndex = 53,
	}, sidebar)
	make("UIListLayout", { Padding = UDim.new(0, 3) }, tabList)

	local userCard = make("Frame", {
		Size = UDim2.new(1, -16, 0, 48), Position = UDim2.new(0, 8, 1, -56),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.45, ZIndex = 53,
	}, sidebar)
	corner(userCard, 14)
	glassStroke(userCard, Theme.Stroke, 0.82, 0.9)
	make("TextLabel", {
		Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(10, 7), BackgroundTransparency = 1,
		Text = player.DisplayName, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 54,
	}, userCard)
	local statusRow = make("Frame", {
		Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(10, 25), BackgroundTransparency = 1, ZIndex = 54,
	}, userCard)
	local statusDot = make("Frame", {
		Size = UDim2.fromOffset(7, 7), Position = UDim2.new(0, 0, 0.5, -3.5),
		BackgroundColor3 = Theme.Online, BorderSizePixel = 0, ZIndex = 55,
	}, statusRow)
	corner(statusDot, 4)
	make("TextLabel", {
		Size = UDim2.new(1, -13, 1, 0), Position = UDim2.fromOffset(13, 0), BackgroundTransparency = 1,
		Text = "OTF Ready", Font = Enum.Font.GothamSemibold, TextSize = 10, TextColor3 = Theme.Online,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 55,
	}, statusRow)

	local content = make("Frame", {
		Size = UDim2.new(1, -182, 1, -60), Position = UDim2.fromOffset(174, 54), BackgroundTransparency = 1, ZIndex = 52,
	}, main)

	local tabs, pages, toggles = {}, {}, {}
	local function paintToggle(ui, instant)
		local on = ui.state
		local track = { BackgroundColor3 = on and Theme.Accent or Theme.Bg }
		local knob = { Position = UDim2.fromOffset(on and 23 or 3, 3), BackgroundColor3 = on and Theme.Bg or Theme.Accent }
		if instant then
			for k, v in pairs(track) do ui.track[k] = v end
			for k, v in pairs(knob) do ui.knob[k] = v end
		else
			tween(ui.track, 0.2, track)
			tween(ui.knob, 0.2, knob)
		end
	end
	local function setToggleState(name, value, skipCallback)
		local ui = toggles[name]
		if not ui then return end
		ui.state = value == true
		paintToggle(ui)
		if skipCallback then return end
		local ok, err = pcall(ui.callback, ui.state)
		if not ok then warn("[OTF][UI]", name, err) end
	end
	Hooks.toggle = setToggleState
	Hooks.refresh = function()
		for _, ui in pairs(toggles) do paintToggle(ui, true) end
	end

	local function selectTab(name)
		for k, p in pairs(pages) do
			local active = (k == name)
			p.Visible = active
			local t = tabs[k]
			tween(t.btn, 0.2, {
				BackgroundColor3 = active and Theme.Accent or Theme.Bg,
				BackgroundTransparency = active and 0.80 or 0.95,
				TextColor3 = active and Theme.Text or Theme.Muted,
			})
		end
		Hooks.refresh()
	end

	local function createTab(icon, name)
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.95,
			Text = "   " .. icon .. "   " .. name, Font = Enum.Font.GothamMedium, TextSize = 12,
			TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false, ZIndex = 54,
		}, tabList)
		corner(btn, 12)
		local page = make("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
			ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Accent, AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(), Visible = false, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 53,
		}, content)
		make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, page)
		make("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 2) }, page)
		tabs[name], pages[name] = { btn = btn }, page
		btn.MouseButton1Click:Connect(function() selectTab(name) end)
		return page
	end

	local function tapButton(parent, text, props)
		local base = {
			Text = text, Active = true, AutoButtonColor = false, BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text, ZIndex = 60,
		}
		for k, v in pairs(props) do base[k] = v end
		return make("TextButton", base, parent)
	end
	local function createRow(page, text, order)
		local row = make("Frame", {
			Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = Theme.Glass,
			BackgroundTransparency = 0.45, LayoutOrder = order, ZIndex = 54,
		}, page)
		corner(row, 12)
		glassStroke(row, Theme.Stroke, 0.8, 1)
		make("TextLabel", {
			Size = UDim2.new(1, -70, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
			Text = text, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 55,
		}, row)
		return row
	end
	local function createCycle(page, title, options, order, onPick, defaultIdx)
		local row = createRow(page, title, order)
		local index = defaultIdx or 1
		local btn = tapButton(row, options[index] .. "  ⇄", {
			Size = UDim2.new(0, 128, 0, 32), Position = UDim2.new(1, -136, 0.5, -16),
			BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.35, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		corner(btn, 10)
		btn.Activated:Connect(function()
			index = index % #options + 1
			btn.Text = options[index] .. "  ⇄"
			onPick(options[index])
		end)
	end
	local function createToggle(page, name, text, order, callback)
		local row = createRow(page, text, order)
		local track = make("Frame", {
			Size = UDim2.fromOffset(44, 24), Position = UDim2.new(1, -54, 0.5, -12), BackgroundColor3 = Theme.Bg, ZIndex = 55,
		}, row)
		corner(track, 12)
		local knob = make("Frame", {
			Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Theme.Accent, ZIndex = 56,
		}, track)
		corner(knob, 9)
		toggles[name] = { track = track, knob = knob, state = false, callback = callback }
		local hit = tapButton(row, "", { Size = UDim2.fromScale(1, 1) })
		hit.Activated:Connect(function() setToggleState(name, not toggles[name].state) end)
	end
	local function createSection(page, title, order)
		make("Frame", { Size = UDim2.new(1, -8, 0, 10), BackgroundTransparency = 1, LayoutOrder = order }, page)
		make("TextLabel", {
			Size = UDim2.new(1, -8, 0, 22), BackgroundTransparency = 1, LayoutOrder = order + 1,
			Text = "—  " .. title, Font = Enum.Font.GothamBlack, TextSize = 13,
			TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 55,
		}, page)
	end
	local function createCard(page, title, order)
		local card = make("Frame", {
			Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme.Glass, BackgroundTransparency = 0.55, LayoutOrder = order, ZIndex = 54,
		}, page)
		corner(card, 12)
		make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, card)
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, card)
		local function label(text, color, font, layout)
			return make("TextLabel", {
				Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				Text = text, Font = font, TextSize = 12, TextColor3 = color, TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = layout, ZIndex = 55,
			}, card)
		end
		label(title, Theme.Text, Enum.Font.GothamBlack, 1)
		return label("...", Theme.Muted, Enum.Font.GothamMedium, 2)
	end

	local MODE_LABEL = {
		Level = "Auto Farm Level", Bone = "Auto Farm Bone", Blackbeard = "Auto Blackbeard",
		Cake = "Farm Cake / Katakuri", Race = "Auto Race V2-V3", GetRace = "Get Race",
		Raid = "Auto Raid Farm", ObsFarm = "Auto Farm Observation",
		MasteryFruit = "Auto Mastery Fruits", MasteryGun = "Auto Mastery Gun",
		MasterySword = "Auto Mastery All Sword", Materials = "Auto Materials",
	}
	local active, farmStatus = {}, ""
	local function formatTime(s)
		local n = math.floor(s)
		return string.format("%02d:%02d:%02d", n // 3600, n % 3600 // 60, n % 60)
	end

	local mainPage = createTab("⚡", "Main")
	createTab("⚔️", "Farm")
	createTab("👁️", "ESP")
	local playerInfo = createCard(mainPage, "NGƯỜI CHƠI", 1)
	local serverInfo = createCard(mainPage, "SERVER", 2)
	local activeInfo = createCard(mainPage, "CHỨC NĂNG ĐANG BẬT", 3)

	local function refreshActive()
		local lines = {}
		local activeMode = ctx.getActiveMode and ctx.getActiveMode()
		for _, f in ipairs(active) do
			local line = "● " .. f.name .. "  " .. formatTime(os.clock() - f.since)
			if activeMode and f.name == MODE_LABEL[activeMode] then line = line .. "\n   " .. farmStatus end
			table.insert(lines, line)
		end
		activeInfo.Text = #lines > 0 and table.concat(lines, "\n") or "Chưa bật chức năng nào"
		activeInfo.TextColor3 = #lines > 0 and Theme.Active or Theme.Muted
	end
	local function setFeature(name, on)
		for i = #active, 1, -1 do
			if active[i].name == name then table.remove(active, i) end
		end
		if on then table.insert(active, { name = name, since = os.clock() }) end
		refreshActive()
	end

	local idleConn = player.Idled:Connect(function()
		pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.new()) end)
	end)
	setFeature("Anti AFK", true)
	gui.Destroying:Connect(function() idleConn:Disconnect() end)

	ctx.player, ctx.gui, ctx.guiParent, ctx.Theme, ctx.Hooks = player, gui, guiParent, Theme, Hooks
	ctx.pages, ctx.tabs, ctx.toggles, ctx.tabList = pages, tabs, toggles, tabList
	ctx.MODE_LABEL = MODE_LABEL
	ctx.ui = {
		make = make, corner = corner, glassStroke = glassStroke, tween = tween,
		createTab = createTab, selectTab = selectTab, createSection = createSection,
		createCard = createCard, createRow = createRow, createCycle = createCycle,
		createToggle = createToggle, tapButton = tapButton, setToggleState = setToggleState,
		setFeature = setFeature, refreshActive = refreshActive,
		setFarmStatus = function(s) farmStatus = s or "" end,
		getFarmStatus = function() return farmStatus end,
		formatTime = formatTime,
	}

	ctx.boot = function()
		local executorName = "Không rõ"
		pcall(function() executorName = identifyexecutor() end)
		local startTime = os.clock()
		task.spawn(function()
			while gui.Parent do
				local data = player:FindFirstChild("Data")
				local level = data and data:FindFirstChild("Level")
				local beli = data and data:FindFirstChild("Beli")
				playerInfo.Text = table.concat({
					"Tên: " .. player.DisplayName .. " (@" .. player.Name .. ")",
					"UserId: " .. player.UserId,
					"Tuổi acc: " .. player.AccountAge .. " ngày",
					"Level: " .. (level and tostring(level.Value) or "?"),
					"Beli: " .. (beli and tostring(beli.Value) or "?"),
					"Executor: " .. tostring(executorName),
					"Thời gian dùng script: " .. formatTime(os.clock() - startTime),
				}, "\n")
				local ping = "?"
				pcall(function() ping = Stats.Network.ServerStatsItem["Data Ping"]:GetValueString() end)
				serverInfo.Text = table.concat({
					"Số người: " .. #Players:GetPlayers() .. "/" .. Players.MaxPlayers,
					"Ping: " .. ping, "PlaceId: " .. game.PlaceId, "JobId: " .. game.JobId,
				}, "\n")
				refreshActive()
				task.wait(1)
			end
		end)
		selectTab("Main")
		openMenuWithIntro()
		local hakiConn = player.CharacterAdded:Connect(function()
			if ctx.V then ctx.V.hakiChar, ctx.V.hakiAt = nil, os.clock() - 3 end
		end)
		local toggleConn = UserInputService.InputBegan:Connect(function(input, gp)
			if not gp and input.KeyCode == Enum.KeyCode.LeftControl then
				if main.Visible then collapseToLogo() else openMenuWithIntro() end
			end
		end)
		gui.Destroying:Connect(function() hakiConn:Disconnect(); toggleConn:Disconnect() end)
		task.spawn(function()
			while gui.Parent do
				if ctx.V and ctx.V.busoOn ~= false and ctx.V.ensureHaki then
					pcall(ctx.V.ensureHaki)
				end
				task.wait(1)
			end
		end)
	end
end
