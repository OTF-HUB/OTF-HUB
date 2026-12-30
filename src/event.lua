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

	local state = {
		running = false,
		token = 0,
		activeTween = nil,
		noclipConn = nil,
		completedChimneys = {}, -- [id] = expireAt
		lastSantaAt = 0,
		deliveryCount = 0,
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

	local function cancelTween()
		if state.activeTween then
			pcall(function() state.activeTween:Cancel() end)
			state.activeTween = nil
		end
	end

	local function setNoclip(enable)
		if state.noclipConn then
			state.noclipConn:Disconnect()
			state.noclipConn = nil
		end
		if not enable then return end
		state.noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			if not char then return end
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
				end
			end
			local root = char:FindFirstChild("HumanoidRootPart")
			if root and state.running then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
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

	local function containsAny(str, words)
		local s = string.lower(tostring(str or ""))
		for _, w in ipairs(words) do
			if string.find(s, w, 1, true) ~= nil then
				return true
			end
		end
		return false
	end

	local function partOf(obj)
		if not obj then return nil end
		if obj:IsA("BasePart") then return obj end
		if obj:IsA("Model") then
			return obj.PrimaryPart or obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart", true)
		end
		local p = obj.Parent
		if p and p:IsA("BasePart") then return p end
		if p and p:IsA("Model") then
			return p.PrimaryPart or p:FindFirstChild("HumanoidRootPart") or p:FindFirstChildWhichIsA("BasePart", true)
		end
		return nil
	end

	local ISLAND_WORDS = { "north pole", "northpole", "christmas", "winter", "holiday" }
	local NPC_IGNORE_WORDS = { "pillow", "bed", "chair", "table", "prop", "decor", "gift", "present", "claws", "tree", "sock", "stocking" }

	local function findChristmasIsland()
		local map = workspace:FindFirstChild("Map")
		local roots = map and map:GetChildren() or workspace:GetChildren()
		for _, obj in ipairs(roots) do
			if (obj:IsA("Model") or obj:IsA("Folder")) and containsAny(obj.Name, ISLAND_WORDS) then
				return obj
			end
		end
		return nil
	end

	local function findSantaNpc(originPos)
		local best = nil
		local searchRoots = {}
		for _, name in ipairs({ "NPCs", "Map" }) do
			local f = workspace:FindFirstChild(name)
			if f then table.insert(searchRoots, f) end
		end
		if #searchRoots == 0 then table.insert(searchRoots, workspace) end

		local function scan(container, depth)
			if depth > 4 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local n = string.lower(obj.Name)
				local isNpcLike = obj:IsA("Model") and (obj:FindFirstChildOfClass("Humanoid") ~= nil or obj:FindFirstChild("Head") ~= nil)
				if isNpcLike
					and string.find(n, "santa", 1, true)
					and not containsAny(n, NPC_IGNORE_WORDS)
				then
					local p = partOf(obj)
					if p then
						local d = (p.Position - originPos).Magnitude
						if not best or d < best.dist then
							best = { name = obj.Name, part = p, dist = d, obj = obj }
						end
					end
				end
				if depth < 4 and (obj:IsA("Folder") or obj:IsA("Model")) then
					scan(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(searchRoots) do scan(r, 1) end
		return best
	end

	local function findAvailableChimneys(rootContainer, originPos)
		local list = {}
		local seen = {}
		local now = os.clock()
		local root = rootContainer or workspace

		local function scan(container, depth)
			if depth > 6 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local prompt = obj:IsA("ProximityPrompt") and obj or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
				local label = obj.Name .. (prompt and (" " .. prompt.ObjectText .. " " .. prompt.ActionText) or "")
				if string.find(string.lower(label), "chimney", 1, true) then
					local p = partOf(obj)
					if p then
						local okId, id = pcall(function() return p:GetDebugId() end)
						local key = okId and tostring(id) or p:GetFullName()
						local exp = state.completedChimneys[key]
						if not seen[key] and (not exp or now >= exp) then
							seen[key] = true
							table.insert(list, {
								id = key,
								name = obj.Name,
								part = p,
								prompt = prompt,
								dist = (p.Position - originPos).Magnitude,
							})
						end
					end
				end
				if depth < 6 and (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("Configuration")) then
					scan(obj, depth + 1)
				end
			end
		end

		scan(root, 1)
		table.sort(list, function(a, b) return a.dist < b.dist end)
		return list
	end

	local function computeIslandCenter(islandObj)
		if not islandObj then return nil end
		local sum = Vector3.zero
		local count = 0
		for _, obj in ipairs(islandObj:GetDescendants()) do
			if obj:IsA("BasePart") and string.find(string.lower(obj.Name), "chimney", 1, true) then
				sum += obj.Position
				count += 1
			end
		end
		return count > 0 and (sum / count) or nil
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
		local tw = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = targetCFrame })
		state.activeTween = tw
		tw:Play()

		local deadline = os.clock() + duration + 0.35
		while state.running and token == state.token and os.clock() < deadline do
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

	local function fireAnyInteract(root, targetPart, prompt)
		local used = false
		local pr = prompt or (targetPart and targetPart:FindFirstChildWhichIsA("ProximityPrompt", true))
		if pr and pr.Enabled then
			pcall(function()
				if fireproximityprompt then
					fireproximityprompt(pr)
				else
					pr:InputHoldBegin()
					task.wait(math.clamp(pr.HoldDuration or 0.1, 0.05, 1.0))
					pr:InputHoldEnd()
				end
				used = true
			end)
		end
		local cd = targetPart and targetPart:FindFirstChildWhichIsA("ClickDetector", true)
		if cd and fireclickdetector then
			pcall(function() fireclickdetector(cd); used = true end)
		end
		return used
	end

	local INSIDE_WORDS = { "circle", "ring", "deliver", "gift", "present", "npc", "snow", "water", "bucket", "drop" }

	local function handleInsideHouse(root, token)
		local interactedAny = false
		local deadline = os.clock() + 6.5

		while state.running and token == state.token and os.clock() < deadline do
			local bestTarget, bestDist = nil, 45
			for _, obj in ipairs(workspace:GetDescendants()) do
				if obj:IsA("ProximityPrompt") and obj.Enabled then
					local p = partOf(obj)
					if p then
						local d = (p.Position - root.Position).Magnitude
						if d < bestDist then
							bestDist = d
							bestTarget = { part = p, prompt = obj }
						end
					end
				elseif obj:IsA("BasePart") and containsAny(obj.Name, INSIDE_WORDS) then
					local d = (obj.Position - root.Position).Magnitude
					if d < bestDist then
						bestDist = d
						bestTarget = { part = obj, prompt = nil }
					end
				end
			end

			if bestTarget then
				moveTo(root, bestTarget.part.CFrame * CFrame.new(0, 2.2, 0), token)
				if fireAnyInteract(root, bestTarget.part, bestTarget.prompt) then
					interactedAny = true
				end
				task.wait(0.8)
			else
				task.wait(0.5)
			end
		end

		return interactedAny
	end

	local function stopAll()
		state.running = false
		state.token += 1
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

		state.running = true
		local token = state.token
		setNoclip(true)
		setStatus("Đang quét ống khói gần nhất...")

		task.spawn(function()
			while state.running and token == state.token and gui.Parent do
				local hum, root = getRoot()
				if not hum or not root then
					setStatus("Chờ hồi sinh...")
					task.wait(1)
					continue
				end

				local islandObj = findChristmasIsland()
				local chimneys = findAvailableChimneys(islandObj, root.Position)
				if #chimneys == 0 then
					chimneys = findAvailableChimneys(workspace, root.Position)
				end

				local hasNearbyChimney = (#chimneys > 0 and chimneys[1].dist <= 700)
				if not hasNearbyChimney then
					local center = computeIslandCenter(islandObj)
					if center and (root.Position - center).Magnitude > 260 then
						setStatus("Bay tới khu ống khói đảo Giáng Sinh...")
						moveTo(root, CFrame.new(center + Vector3.new(0, 45, 0)), token)
						task.wait(0.5)
						continue
					end
				end

				local now = os.clock()
				if state.deliveryCount >= 8 or (state.lastSantaAt > 0 and (now - state.lastSantaAt) >= 240) then
					local santa = findSantaNpc(root.Position)
					if santa and santa.dist <= 350 then
						setStatus("Gặp " .. santa.name .. " nhận nhiệm vụ...")
						if moveTo(root, santa.part.CFrame * CFrame.new(0, 3, 4), token) then
							fireAnyInteract(root, santa.part, nil)
							pcall(function()
								local comm = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("CommF_")
								if comm and comm:IsA("RemoteFunction") then
									comm:InvokeServer("ChristmasEvent", "SantaQuest")
								end
							end)
							state.lastSantaAt = os.clock()
							state.deliveryCount = 0
							task.wait(0.8)
						end
					end
				end

				if #chimneys == 0 then
					setStatus("Không thấy ống khói chưa làm, chờ...")
					task.wait(2)
					continue
				end

				local target = chimneys[1]
				setStatus(string.format("Bay tới %s (%dm)", target.name, math.floor(target.dist)))
				if moveTo(root, target.part.CFrame * CFrame.new(0, 8, 0), token) then
					local pos = target.part.Position
					fireAnyInteract(root, target.part, target.prompt)
					moveTo(root, CFrame.new(pos - Vector3.new(0, 6, 0)), token)
					setStatus("Đang xử lý trong nhà...")
					local okInside = handleInsideHouse(root, token)

					-- Nếu không có tương tác nào trong nhà (vd nhà trống), chỉ nghỉ ngắn để thử lại
					state.completedChimneys[target.id] = os.clock() + (okInside and 1800 or 35)
					if okInside then
						state.deliveryCount += 1
					end
					setStatus(okInside and "Xong ống khói, đổi cái tiếp..." or "Nhà trống/chưa có prompt, thử lại sau...")
				end

				task.wait(0.6)
			end
			stopAll()
		end)
	end)

	gui.Destroying:Connect(function()
		stopAll()
	end)
end
