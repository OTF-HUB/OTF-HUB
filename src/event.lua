return function(ctx)
	local RS = game:GetService("ReplicatedStorage")
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm

	local page = ctx.pages["Event"] or ui.createTab("🎉", "Event")

	local KEYWORDS = { "chimney", "santa", "elf", "christmas", "holiday", "gift", "present" }

	local stateStore = {
		running = false,
		token = 0,
		activeTween = nil,
		noclipConn = nil,
		activeNpcId = nil,
		records = {}, -- [npcId] = { status, lastAttempt, cooldownUntil, attempts, completedCount, lastError }
	}

	local statusLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = "Christmas Chimney: Đang tắt",
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
		ZIndex = 55,
	}, page)

	local function setStatus(text)
		if statusLabel and statusLabel.Parent then
			statusLabel.Text = "Christmas Chimney: " .. text
		end
		print("[OTF][Chimney] " .. text)
	end

	local function getRecord(npcId)
		local rec = stateStore.records[npcId]
		if not rec then
			rec = {
				status = "idle", -- idle | ready | in_progress | completed | backoff | error
				lastAttempt = 0,
				cooldownUntil = 0,
				attempts = 0,
				completedCount = 0,
				lastError = nil,
			}
			stateStore.records[npcId] = rec
		end
		return rec
	end

	local function cancelTween()
		if stateStore.activeTween then
			pcall(function() stateStore.activeTween:Cancel() end)
			stateStore.activeTween = nil
		end
	end

	local function setNoclip(enable)
		if stateStore.noclipConn then
			stateStore.noclipConn:Disconnect()
			stateStore.noclipConn = nil
		end
		if not enable then return end
		stateStore.noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			if not char then return end
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
				end
			end
		end)
	end

	local function getRoot()
		local char = player.Character
		if not char then return nil, nil end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if not hum or hum.Health <= 0 or not root then return nil, nil end
		return hum, root
	end

	local function matchesChimneyKeyword(text)
		local lower = string.lower(tostring(text or ""))
		for _, kw in ipairs(KEYWORDS) do
			if string.find(lower, kw, 1, true) ~= nil then
				return true
			end
		end
		return false
	end

	local function resolvePart(obj)
		if obj:IsA("BasePart") then return obj end
		if obj:IsA("Model") then
			return obj.PrimaryPart
				or obj:FindFirstChild("HumanoidRootPart")
				or obj:FindFirstChildWhichIsA("BasePart", true)
		end
		local parent = obj.Parent
		if parent then
			if parent:IsA("BasePart") then return parent end
			if parent:IsA("Model") then
				return parent.PrimaryPart
					or parent:FindFirstChild("HumanoidRootPart")
					or parent:FindFirstChildWhichIsA("BasePart", true)
			end
		end
		return nil
	end

	local function discoverChimneyNpcs(originPos)
		local results = {}
		local seenIds = {}

		local roots = {}
		local npcsFolder = workspace:FindFirstChild("NPCs")
		if npcsFolder then table.insert(roots, npcsFolder) end
		local mapFolder = workspace:FindFirstChild("Map")
		if mapFolder then table.insert(roots, mapFolder) end
		if #roots == 0 then table.insert(roots, workspace) end

		local function scan(container, depth)
			if depth > 5 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local prompt = obj:IsA("ProximityPrompt") and obj or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
				local click = obj:IsA("ClickDetector") and obj or obj:FindFirstChildWhichIsA("ClickDetector", true)
				local isHumanoidNpc = obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") ~= nil

				local label = obj.Name
				if prompt then
					label = label .. " " .. tostring(prompt.ObjectText) .. " " .. tostring(prompt.ActionText)
				end

				if (isHumanoidNpc or prompt or click) and matchesChimneyKeyword(label) then
					local part = resolvePart(obj)
					if part then
						local okId, debugId = pcall(function() return obj:GetDebugId() end)
						local npcId = (okId and tostring(debugId) or obj:GetFullName())
						if not seenIds[npcId] then
							seenIds[npcId] = true
							table.insert(results, {
								npcId = npcId,
								name = obj.Name,
								instance = obj,
								part = part,
								prompt = prompt,
								click = click,
								dist = originPos and (part.Position - originPos).Magnitude or 0,
							})
						end
					end
				end

				if depth < 5 and (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("Configuration")) then
					scan(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(roots) do
			scan(r, 1)
		end

		table.sort(results, function(a, b) return a.dist < b.dist end)
		return results
	end

	local function moveTo(root, targetCFrame, token)
		if not root or not root.Parent then return false end
		local dist = (root.Position - targetCFrame.Position).Magnitude
		if dist <= 9 then
			root.CFrame = targetCFrame
			return true
		end

		if farm and farm.hover then
			local ok = pcall(function() farm.hover(root, targetCFrame) end)
			if ok and (root.Position - targetCFrame.Position).Magnitude <= 14 then
				return true
			end
		end

		local duration = math.clamp(dist / 260, 0.08, 4.5)
		cancelTween()
		local tween = TweenService:Create(
			root,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ CFrame = targetCFrame }
		)
		stateStore.activeTween = tween
		tween:Play()

		local deadline = os.clock() + duration + 0.35
		while stateStore.running and token == stateStore.token and os.clock() < deadline do
			if not root.Parent then break end
			if (root.Position - targetCFrame.Position).Magnitude <= 10 then
				cancelTween()
				return true
			end
			task.wait(0.05)
		end
		cancelTween()
		return root.Parent ~= nil and (root.Position - targetCFrame.Position).Magnitude <= 16
	end

	local function triggerInteraction(root, npc)
		local used = false

		local prompt = npc.prompt or (npc.part and npc.part:FindFirstChildWhichIsA("ProximityPrompt", true))
		if prompt and prompt.Enabled then
			local ok = pcall(function()
				if fireproximityprompt then
					fireproximityprompt(prompt)
				else
					prompt:InputHoldBegin()
					task.wait(math.clamp(prompt.HoldDuration or 0.1, 0.05, 1.2))
					prompt:InputHoldEnd()
				end
			end)
			if ok then used = true end
		end

		local click = npc.click or (npc.part and npc.part:FindFirstChildWhichIsA("ClickDetector", true))
		if click and fireclickdetector then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then used = true end
		end

		if npc.part and npc.part:IsA("BasePart") and firetouchinterest then
			local ok = pcall(function()
				firetouchinterest(root, npc.part, 0)
				task.wait(0.05)
				firetouchinterest(root, npc.part, 1)
			end)
			if ok then used = true end
		end

		if not used then
			local remotes = RS:FindFirstChild("Remotes")
			local comm = remotes and remotes:FindFirstChild("CommF_")
			if comm and comm:IsA("RemoteFunction") then
				local ok = pcall(function()
					comm:InvokeServer("ChristmasChimney", npc.name)
				end)
				if ok then used = true end
			end
		end

		return used
	end

	-- Bộ xử lý riêng theo từng npcId (mỗi thực thể nhận diện được có handler độc lập)
	local handlers = {}

	local function getOrCreateNpcHandler(npcId)
		if handlers[npcId] then
			return handlers[npcId]
		end

		local handler = {
			canAccept = function(npc, rec, now)
				if not npc.part or not npc.part.Parent then
					return false, "Thiếu BasePart hợp lệ"
				end
				if now < rec.cooldownUntil then
					return false, "Đang hồi"
				end
				return true, nil
			end,

			execute = function(root, npc, token)
				local reached = moveTo(root, npc.part.CFrame * CFrame.new(0, 3.5, 3), token)
				if not reached then
					return false, "Không tới được vị trí NPC"
				end
				if not stateStore.running or token ~= stateStore.token then
					return false, "Đã hủy lượt"
				end
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero

				local ok = triggerInteraction(root, npc)
				if not ok then
					return false, "Không có cơ chế tương tác khả dụng"
				end
				return true, nil
			end,

			confirmCompleted = function(npc, rec)
				local prompt = npc.prompt
				if prompt and prompt.Parent and prompt.Enabled then
					-- Không có tín hiệu hoàn tất riêng từ game nên ghi nhận 1 chu kỳ tương tác và đặt cooldown
					rec.cooldownUntil = os.clock() + 12
					return true
				end
				rec.cooldownUntil = os.clock() + 15
				return true
			end,

			onError = function(rec, errMsg)
				rec.attempts += 1
				rec.status = "error"
				rec.lastError = tostring(errMsg)
				local backoff = math.min(60, 8 * rec.attempts)
				rec.cooldownUntil = os.clock() + backoff
			end,
		}

		handlers[npcId] = handler
		return handler
	end

	local function stopAll()
		stateStore.running = false
		stateStore.token += 1
		stateStore.activeNpcId = nil
		cancelTween()
		setNoclip(false)
	end

	ui.createToggle(page, "AutoChristmasChimney", "Auto Christmas Chimney", 2, function(on)
		stopAll()
		ui.setFeature("Auto Christmas Chimney", on)
		if not on then
			setStatus("Đã tắt")
			return
		end

		stateStore.running = true
		local token = stateStore.token
		setNoclip(true)
		setStatus("Đang quét NPC ống khói...")

		task.spawn(function()
			while stateStore.running and token == stateStore.token and gui.Parent do
				local hum, root = getRoot()
				if not hum or not root then
					setStatus("Chờ nhân vật hồi sinh...")
					task.wait(1)
					continue
				end

				local now = os.clock()
				local npcs = discoverChimneyNpcs(root.Position)
				local selectedNpc, selectedHandler, selectedRec = nil, nil, nil

				for _, npc in ipairs(npcs) do
					if stateStore.activeNpcId == nil or stateStore.activeNpcId == npc.npcId then
						local rec = getRecord(npc.npcId)
						local handler = getOrCreateNpcHandler(npc.npcId)
						local okCond = handler.canAccept(npc, rec, now)
						if okCond then
							selectedNpc = npc
							selectedHandler = handler
							selectedRec = rec
							break
						end
					end
				end

				if not selectedNpc then
					setStatus(#npcs == 0 and "Không thấy NPC ống khói" or "Tất cả NPC đang chờ/hồi")
					task.wait(1.5)
					continue
				end

				stateStore.activeNpcId = selectedNpc.npcId
				selectedRec.status = "in_progress"
				selectedRec.lastAttempt = now
				setStatus(string.format("Xử lý %s (%dm)", selectedNpc.name, math.floor(selectedNpc.dist)))

				local okExec, errExec = selectedHandler.execute(root, selectedNpc, token)
				if not stateStore.running or token ~= stateStore.token then
					break
				end

				if okExec then
					selectedHandler.confirmCompleted(selectedNpc, selectedRec)
					selectedRec.completedCount += 1
					selectedRec.attempts = 0
					selectedRec.lastError = nil
					selectedRec.status = "completed"
					setStatus("Hoàn tất chu kỳ: " .. selectedNpc.name)
				else
					selectedHandler.onError(selectedRec, errExec)
					setStatus(string.format("Lỗi %s: %s", selectedNpc.name, tostring(errExec)))
				end

				stateStore.activeNpcId = nil
				task.wait(0.6)
			end
			stopAll()
		end)
	end)

	gui.Destroying:Connect(function()
		stopAll()
	end)
end
