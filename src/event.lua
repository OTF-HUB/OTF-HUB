return function(ctx)
	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm

	local page = ctx.pages["Event"] or ui.createTab("🎉", "Event")

	local running = false
	local runToken = 0
	local activeTween = nil
	local noclipConn = nil
	local lastClaimAt = {}
	local lastNpcAt = 0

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

	local function cancelTween()
		if activeTween then
			pcall(function() activeTween:Cancel() end)
			activeTween = nil
		end
	end

	local function setNoclip(enable)
		if noclipConn then
			noclipConn:Disconnect()
			noclipConn = nil
		end
		if not enable then return end
		noclipConn = RunService.Stepped:Connect(function()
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

	local function hasAnyKeyword(text, words)
		local n = string.lower(tostring(text or ""))
		for _, w in ipairs(words) do
			if string.find(n, w, 1, true) ~= nil then
				return true
			end
		end
		return false
	end

	local NPC_WORDS = { "santa", "elf", "christmas", "chimney", "deliver", "water", "quest", "gift", "present", "holiday" }
	local TARGET_WORDS = { "chimney", "water", "well", "fountain", "bucket", "drop", "present", "gift", "deliver" }

	local function getTargetPart(obj)
		if obj:IsA("BasePart") then return obj end
		if obj:IsA("Model") then
			if obj.PrimaryPart and obj.PrimaryPart:IsA("BasePart") then
				return obj.PrimaryPart
			end
			return obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart", true)
		end
		if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
			local p = obj.Parent
			if p and p:IsA("BasePart") then return p end
			if p and p:IsA("Model") then
				return p.PrimaryPart or p:FindFirstChild("HumanoidRootPart") or p:FindFirstChildWhichIsA("BasePart", true)
			end
		end
		return nil
	end

	local function findByFilter(originPos, kind)
		local found = {}
		local seen = {}
		local words = (kind == "npc") and NPC_WORDS or TARGET_WORDS

		local roots = {}
		if kind == "npc" then
			local npcs = workspace:FindFirstChild("NPCs")
			if npcs then table.insert(roots, npcs) end
		end
		local map = workspace:FindFirstChild("Map")
		if map then table.insert(roots, map) end
		if #roots == 0 then
			table.insert(roots, workspace)
		end

		local function scan(container, depth)
			if depth > 6 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local prompt = obj:IsA("ProximityPrompt") and obj or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
				local click = obj:IsA("ClickDetector") and obj or obj:FindFirstChildWhichIsA("ClickDetector", true)
				local labelText = obj.Name
				if prompt then
					labelText = labelText .. " " .. tostring(prompt.ObjectText) .. " " .. tostring(prompt.ActionText)
				end

				local matched = hasAnyKeyword(labelText, words)
				if kind == "npc" then
					local isNpcModel = obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") ~= nil
					matched = matched and (isNpcModel or prompt ~= nil or click ~= nil)
				else
					matched = matched and (obj:IsA("BasePart") or obj:IsA("Model") or prompt ~= nil or click ~= nil)
				end

				if matched then
					local part = getTargetPart(obj)
					if part and not seen[part] then
						seen[part] = true
						local dist = originPos and (part.Position - originPos).Magnitude or 0
						table.insert(found, {
							id = kind .. ":" .. tostring(part:GetDebugId()),
							name = obj.Name,
							part = part,
							prompt = prompt,
							click = click,
							dist = dist,
						})
					end
				end

				if depth < 6 and (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("Configuration")) then
					scan(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(roots) do
			scan(r, 1)
		end

		table.sort(found, function(a, b) return a.dist < b.dist end)
		return found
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

		local speed = 260
		local duration = math.clamp(dist / speed, 0.08, 4.5)
		cancelTween()
		activeTween = TweenService:Create(
			root,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ CFrame = targetCFrame }
		)
		activeTween:Play()

		local deadline = os.clock() + duration + 0.35
		while running and token == runToken and os.clock() < deadline do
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

	local function interact(root, item, isNpc)
		local prompt = item.prompt or (item.part and item.part:FindFirstChildWhichIsA("ProximityPrompt", true))
		if prompt and prompt.Enabled then
			pcall(function()
				if fireproximityprompt then
					fireproximityprompt(prompt)
				else
					prompt:InputHoldBegin()
					task.wait(math.clamp(prompt.HoldDuration or 0.1, 0.05, 1.2))
					prompt:InputHoldEnd()
				end
			end)
		end

		local click = item.click or (item.part and item.part:FindFirstChildWhichIsA("ClickDetector", true))
		if click and fireclickdetector then
			pcall(function() fireclickdetector(click) end)
		end

		if item.part and item.part:IsA("BasePart") and firetouchinterest then
			pcall(function()
				firetouchinterest(root, item.part, 0)
				task.wait(0.05)
				firetouchinterest(root, item.part, 1)
			end)
		end

		pcall(function()
			local remotes = RS:FindFirstChild("Remotes")
			local comm = remotes and remotes:FindFirstChild("CommF_")
			if comm and comm:IsA("RemoteFunction") then
				if isNpc then
					comm:InvokeServer("ChristmasEvent", item.name)
				else
					comm:InvokeServer("ChristmasChimney", item.part and item.part.Parent and item.part.Parent.Name or item.name)
				end
			end
		end)
	end

	local function stopLoop()
		running = false
		runToken += 1
		cancelTween()
		setNoclip(false)
	end

	ui.createToggle(page, "AutoChristmasChimney", "Auto Christmas Chimney", 2, function(on)
		stopLoop()
		ui.setFeature("Auto Christmas Chimney", on)
		if not on then
			setStatus("Đã tắt")
			return
		end

		running = true
		local token = runToken
		setNoclip(true)
		lastNpcAt = 0
		setStatus("Đang khởi động...")

		task.spawn(function()
			while running and token == runToken and gui.Parent do
				local hum, root = getRoot()
				if not hum or not root then
					setStatus("Chờ nhân vật hồi sinh...")
					task.wait(1)
					continue
				end

				local now = os.clock()

				-- Bước 1: Định kỳ ghé NPC nhận/trả nhiệm vụ (lúc mới bật hoặc mỗi 18s)
				if (now - lastNpcAt) >= 18 then
					local npcs = findByFilter(root.Position, "npc")
					if #npcs > 0 then
						local npc = npcs[1]
						local npcGoal = npc.part.CFrame * CFrame.new(0, 3, 3)
						setStatus(string.format("Gặp NPC %s (%dm)...", npc.name, math.floor(npc.dist)))
						if moveTo(root, npcGoal, token) and running and token == runToken then
							root.AssemblyLinearVelocity = Vector3.zero
							root.AssemblyAngularVelocity = Vector3.zero
							interact(root, npc, true)
							lastNpcAt = os.clock()
							task.wait(0.8)
						end
					else
						lastNpcAt = os.clock()
					end
				end

				if not running or token ~= runToken then break end

				-- Bước 2: Quét ống khói / điểm lấy nước / giao quà gần nhất
				local list = findByFilter(root.Position, "target")
				local chosen = nil
				for _, item in ipairs(list) do
					local cd = lastClaimAt[item.id]
					if not cd or (os.clock() - cd) >= 12 then
						chosen = item
						break
					end
				end

				if not chosen then
					setStatus(#list == 0 and "Không thấy mục tiêu, đang quét lại..." or "Các điểm đang hồi, chờ...")
					task.wait(1.5)
					continue
				end

				local goal = chosen.part.CFrame * CFrame.new(0, 4.5, 0)
				setStatus(string.format("Bay tới %s (%dm)...", chosen.name, math.floor(chosen.dist)))
				local reached = moveTo(root, goal, token)

				if not running or token ~= runToken then break end

				if reached then
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					setStatus("Đang tương tác: " .. chosen.name)
					interact(root, chosen, false)
					lastClaimAt[chosen.id] = os.clock()
					task.wait(0.8)
				else
					setStatus("Bị kẹt, thử lại...")
					task.wait(0.7)
				end
			end
			stopLoop()
		end)
	end)

	gui.Destroying:Connect(function()
		stopLoop()
	end)
end
