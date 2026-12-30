-- AUTO CHRISTMAS CHIMNEY v2. Giữ nguyên hợp đồng: return function(ctx)
return function(ctx)
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")
	local VirtualUser = game:GetService("VirtualUser")

	local player, gui, Theme, ui, farm = ctx.player, ctx.gui, ctx.Theme, ctx.ui, ctx.farm
	local page = ctx.pages["Event"] or ui.createTab("🎉", "Event")
	local config = type(ctx.chimneyConfig) == "table" and ctx.chimneyConfig or {}

	local CFG = {
		Points = config.points or {},        -- thêm CFrame miệng ống khói nếu quét tên không ra
		InsideDistance = config.insideDistance or 150, -- giả định: nội thất nằm xa mái nhà
		Speed = 220,
		BatchSize = 8,
		HouseTimeout = 150,
		MaxFailStreak = 5,
		Choices = { "special delivery", "here's your present", "hand over", "deliver" },
	}

	local run = { token = 0, on = false, tween = nil, noclip = nil, parts = {} }
	local progress = { batch = -1, done = 0, used = {} }

	local status = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Text = "Auto Christmas Chimney: IDLE", TextWrapped = true, Font = Enum.Font.GothamMedium,
		TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 3, ZIndex = 55,
	}, page)

	local lastStatus
	local function say(state, detail)
		local text = state .. (detail and (": " .. detail) or "")
		if text ~= lastStatus then
			lastStatus = text
			print("[OTF][Chimney] " .. text)
		end
		status.Text = string.format("Auto Christmas Chimney: %s\nĐã giao: %d/%d", text, progress.done, CFG.BatchSize)
	end

	local function alive(token)
		return run.on and token == run.token and gui.Parent ~= nil
	end

	local function parts()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then return hum, root, char end
	end

	--// ĐỌC CHỮ TRÊN MÀN HÌNH
	local function visible(obj, pg)
		local node = obj
		while node and node ~= pg do
			if node:IsA("GuiObject") and not node.Visible then return false end
			if node:IsA("ScreenGui") and not node.Enabled then return false end
			node = node.Parent
		end
		return true
	end

	local function screenTexts()
		local list = {}
		local pg = player:FindFirstChildOfClass("PlayerGui")
		for _, o in ipairs(pg and pg:GetDescendants() or {}) do
			if (o:IsA("TextLabel") or o:IsA("TextButton")) and o.Text ~= ""
				and not o:IsDescendantOf(gui) and o.TextTransparency < 0.9 and visible(o, pg) then
				local text = string.lower(o.Text):gsub("\226\128\153", "'")
				table.insert(list, { obj = o, text = text })
			end
		end
		return list
	end

	local function find(texts, ...)
		for _, t in ipairs(texts) do
			local all = true
			for _, needle in ipairs({ ... }) do
				if not t.text:find(needle, 1, true) then all = false break end
			end
			if all then return t end
		end
	end

	-- chỉ chữ MỚI xuất hiện sau khi vào nhà mới được tính là hoàn thành
	local function completed(texts, base)
		for _, t in ipairs(texts) do
			if not base[t.text] then
				local candy = t.text:match("%d+%s*candy")
				if candy and (t.text:find("obtain") or t.text:find("receiv") or t.text:find("earn")
					or t.text:find("got") or t.text:find("%+%s*%d")) then
					return true
				end
				if t.text:find("back up the chimney", 1, true) or t.text:find("all done here", 1, true) then
					return true
				end
			end
		end
		return false
	end

	--// DI CHUYỂN
	local function setNoclip(on)
		if run.noclip then run.noclip:Disconnect() run.noclip = nil end
		if on then
			run.noclip = RunService.Stepped:Connect(function()
				local _, root, char = parts()
				if not char then return end
				root.AssemblyLinearVelocity = Vector3.zero
				for _, p in ipairs(char:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide then
						run.parts[p] = true
						p.CanCollide = false
					end
				end
			end)
		else
			for p in pairs(run.parts) do
				if p.Parent then p.CanCollide = true end
			end
			table.clear(run.parts)
		end
	end

	local function fly(token, goal)
		local _, root = parts()
		if not root then return false end
		local duration = math.max((root.Position - goal.Position).Magnitude / CFG.Speed, 0.1)
		setNoclip(true)
		run.tween = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = goal })
		run.tween:Play()
		local deadline = os.clock() + duration + 2
		while alive(token) and root.Parent and os.clock() < deadline
			and run.tween.PlaybackState ~= Enum.PlaybackState.Completed do
			task.wait(0.1)
		end
		run.tween:Cancel()
		run.tween = nil
		setNoclip(false)
		return alive(token) and root.Parent and (root.Position - goal.Position).Magnitude < 12
	end

	--// QUANH NHÂN VẬT
	local function around(root, radius)
		return workspace:GetPartBoundsInRadius(root.Position, radius)
	end

	local function partNamed(root, radius, word)
		for _, p in ipairs(around(root, radius)) do
			local model = p:FindFirstAncestorOfClass("Model")
			if p.Name:lower():find(word, 1, true) or (model and model.Name:lower():find(word, 1, true)) then
				return p
			end
		end
	end

	-- vòng giao quà: phần phẳng, sáng màu (nhận dạng theo phỏng đoán)
	local function deliveryCircle(root)
		for _, p in ipairs(around(root, 90)) do
			local name = p.Name:lower()
			local flat = p.Size.Y < 2 and math.min(p.Size.X, p.Size.Z) >= 4 and math.max(p.Size.X, p.Size.Z) <= 16
			local white = p.Color.R > 0.85 and p.Color.G > 0.85 and p.Color.B > 0.85
			if name:find("circle", 1, true) or name:find("deliver", 1, true)
				or (flat and white and p.Material == Enum.Material.Neon) then
				return p
			end
		end
	end

	local function click(obj, attempt)
		local button = obj:IsA("GuiButton") and obj or obj:FindFirstAncestorWhichIsA("GuiButton")
		if not (button and firesignal) then return false end
		return pcall(firesignal, attempt % 2 == 0 and button.MouseButton1Click or button.Activated)
	end

	local function swing(hum, char)
		local tool = char:FindFirstChildOfClass("Tool")
		if not tool or tool.ToolTip ~= "Melee" then
			local pack = player:FindFirstChild("Backpack")
			for _, t in ipairs(pack and pack:GetChildren() or {}) do
				if t:IsA("Tool") and t.ToolTip == "Melee" then hum:EquipTool(t) tool = t break end
			end
		end
		if tool then pcall(function() tool:Activate() end) end
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton1(Vector2.new())
		end)
	end

	local function enemyNear(root)
		local folder = workspace:FindFirstChild("Enemies")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			local hum = m:FindFirstChildOfClass("Humanoid")
			local hrp = m:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and hrp and (hrp.Position - root.Position).Magnitude < 150 then
				return m, hrp
			end
		end
	end

	--// MỘT BƯỚC TRONG NHÀ: hội thoại -> quái -> đồ đặc biệt -> vòng trắng -> NPC
	local function houseStep(memo, texts, hum, root, char)
		local now = os.clock()
		for _, choice in ipairs(CFG.Choices) do
			local hit = find(texts, choice)
			if hit and now - (memo.clickAt or 0) > 2 then
				memo.clickAt, memo.clicks = now, (memo.clicks or 0) + 1
				click(hit.obj, memo.clicks)
				return "chọn hội thoại"
			end
		end

		local enemy, hrp = enemyNear(root)
		if enemy then
			if farm and type(farm.fight) == "function" then
				pcall(farm.fight, enemy)
			else
				hum:MoveTo(hrp.Position - (hrp.Position - root.Position).Unit * 4)
				swing(hum, char)
			end
			return "đánh " .. enemy.Name
		end

		-- biệt thự quản gia: đập bình để đánh lạc hướng rồi mới tới ghế
		local vase = not memo.vaseDone and partNamed(root, 120, "vase")
		if vase then
			hum:MoveTo(vase.Position)
			if (vase.Position - root.Position).Magnitude < 8 then
				swing(hum, char)
				memo.vaseHits = (memo.vaseHits or 0) + 1
				memo.vaseDone = memo.vaseHits >= 4
			end
			return "đập bình"
		end

		-- nhà tuyết: mang mũi cà rốt cho Mrs. Snowman
		if find(texts, "carrot") then memo.carrot = true end
		local carrot = memo.carrot and not memo.gotCarrot and partNamed(root, 120, "carrot")
		if carrot then
			hum:MoveTo(carrot.Position)
			if (carrot.Position - root.Position).Magnitude < 6 then memo.gotCarrot = true end
			return "lấy cà rốt"
		end

		local circle = deliveryCircle(root)
		if circle and not memo.circleDone then
			hum:MoveTo(circle.Position)
			if (circle.Position - root.Position).Magnitude < 6 then
				memo.circleAt = memo.circleAt or now
				if now - memo.circleAt > 4 then memo.circleDone = true end
			end
			return "vào vòng giao quà"
		end

		-- NPC gần nhất: đi tới rồi bấm prompt / click detector
		local best, bestDist = nil, math.huge
		for _, p in ipairs(around(root, 120)) do
			local m = p:FindFirstAncestorOfClass("Model")
			if m and m ~= char and m:FindFirstChildOfClass("Humanoid") then
				local d = (p.Position - root.Position).Magnitude
				if d < bestDist then best, bestDist = m, d end
			end
		end
		if best then
			local pos = best:GetPivot().Position
			if (pos - root.Position).Magnitude > 7 then
				hum:MoveTo(pos)
				return "đi tới " .. best.Name
			end
			if now - (memo.useAt or 0) > 3 then
				memo.useAt = now
				local prompt = best:FindFirstChildWhichIsA("ProximityPrompt", true)
				local detector = best:FindFirstChildWhichIsA("ClickDetector", true)
				if prompt and fireproximityprompt then pcall(fireproximityprompt, prompt) end
				if detector and fireclickdetector then pcall(fireclickdetector, detector) end
			end
			return "nói chuyện " .. best.Name
		end
		return "không thấy mục tiêu, có thể phải tự làm"
	end

	--// RỜI NHÀ QUA LÒ SƯỞI
	local function leaveHouse(token)
		local start = os.clock()
		local _, first = parts()
		local from = first and first.Position
		while alive(token) and from and os.clock() - start < 40 do
			local hum, root = parts()
			if not hum then return false end
			if (root.Position - from).Magnitude > CFG.InsideDistance then return true end
			local exit = partNamed(root, 150, "fireplace") or partNamed(root, 150, "arrow")
			if exit then
				hum:MoveTo(exit.Position)
				say("EXIT", "đi vào lò sưởi")
			else
				say("EXIT", "không thấy lò sưởi, tự đi vào")
			end
			task.wait(0.4)
		end
		return false
	end

	--// ỐNG KHÓI
	local function chimneys()
		local list, seen = {}, {}
		local function add(pos)
			local key = string.format("%d_%d", pos.X // 8, pos.Z // 8)
			if not seen[key] then
				seen[key] = true
				table.insert(list, { key = key, top = pos })
			end
		end
		for _, cf in ipairs(CFG.Points) do add(cf.Position) end
		local map = workspace:FindFirstChild("Map") or workspace
		for _, o in ipairs(map:GetDescendants()) do
			if o.Name:lower():find("chimney", 1, true) then
				if o:IsA("Model") then
					local cf, size = o:GetBoundingBox()
					add(cf.Position + Vector3.new(0, size.Y / 2, 0))
				elseif o:IsA("BasePart") and not o:FindFirstAncestorOfClass("Model"):GetFullName():lower():find("chimney", 1, true) then
					add(o.Position + Vector3.new(0, o.Size.Y / 2, 0))
				end
			end
		end
		return list
	end

	--// MỘT LƯỢT GIAO. Trả về "done" | "nobody" | "fail"
	local function deliverOne(token, chimney)
		say("MOVE_TO_CHIMNEY")
		if not fly(token, CFrame.new(chimney.top + Vector3.new(0, 8, 0))) then return "fail", "không tới được ống khói" end
		local _, root = parts()
		if not root then return "fail", "mất nhân vật" end

		local base = {}
		for _, t in ipairs(screenTexts()) do base[t.text] = true end

		-- vào nhà bằng cách rơi xuống ống khói, không phải bấm prompt
		say("ENTER_CHIMNEY")
		root.CFrame = CFrame.new(chimney.top + Vector3.new(0, 2, 0))
		local start = os.clock()
		while alive(token) do
			task.wait(0.25)
			local _, r = parts()
			if not r then return "fail", "mất nhân vật" end
			local nobody = find(screenTexts(), "nobody", "home")
			if nobody and not base[nobody.text] then return "nobody" end
			if (r.Position - chimney.top).Magnitude > CFG.InsideDistance then break end
			if os.clock() - start > 5 then return "fail", "ống khói không nhận" end
		end
		task.wait(1)

		local memo = {}
		start = os.clock()
		while alive(token) and os.clock() - start < CFG.HouseTimeout do
			local hum, r, char = parts()
			if not hum then return "fail", "chết trong nhà" end
			local texts = screenTexts()
			if completed(texts, base) then
				progress.done += 1
				say("DELIVERY_CONFIRMED")
				task.wait(1.5)
				if not leaveHouse(token) then say("EXIT", "chưa ra được nhà") end
				return "done"
			end
			say("EXECUTE_QUEST", houseStep(memo, texts, hum, r, char))
			task.wait(0.35)
		end
		return "fail", "không có tín hiệu hoàn thành"
	end

	local function stop()
		run.on = false
		run.token += 1
		if run.tween then run.tween:Cancel() run.tween = nil end
		setNoclip(false)
	end

	local function loop(token)
		local streak = 0
		while alive(token) do
			local batch = os.time() // 1800 -- đợt mới lúc :00 và :30
			if batch ~= progress.batch or find(screenTexts(), "fresh batch") then
				if batch ~= progress.batch then
					progress.batch, progress.done, progress.used = batch, 0, {}
				end
			end
			local _, root = parts()
			local target
			if root and progress.done < CFG.BatchSize then
				local best = math.huge
				for _, c in ipairs(chimneys()) do
					local d = (c.top - root.Position).Magnitude
					if not progress.used[c.key] and d < best then target, best = c, d end
				end
			end
			if not target then
				local left = 1800 - os.time() % 1800
				say("WAIT_NEXT_WAVE", string.format("%02d:%02d", left // 60, left % 60))
				task.wait(3)
			else
				local ok, result, why = pcall(deliverOne, token, target)
				if not ok then result, why = "fail", tostring(result) end
				if not alive(token) then break end
				progress.used[target.key] = true
				if result == "fail" then
					streak += 1
					say("RECOVERY", why)
					if streak >= CFG.MaxFailStreak then
						stop()
						ui.setFeature("Auto Christmas Chimney", false)
						say("STOPPED", "lỗi liên tiếp, lỗi cuối: " .. tostring(why) .. " (tắt rồi bật lại)")
						return
					end
					task.wait(2)
				else
					streak = 0
				end
				task.wait(0.5)
			end
		end
	end

	ui.createToggle(page, "AutoChristmasChimney", "Auto Christmas Chimney", 2, function(on)
		stop()
		ui.setFeature("Auto Christmas Chimney", on)
		if not on then say("IDLE") return end
		run.on = true
		local token = run.token
		task.spawn(loop, token)
	end)

	gui.Destroying:Connect(stop)
end
