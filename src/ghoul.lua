return function(ctx)
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")

	local player = ctx.player or Players.LocalPlayer
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V
	local cfg = type(ctx.ghoulConfig) == "table" and ctx.ghoulConfig or {}

	local page = ctx.pages and ctx.pages["Race"] or (ui and ui.createTab and ui.createTab("🧬", "Race"))
	if not page or not gui or not ui or not Theme then return end

	local STATES = {
		IDLE = "IDLE",
		CHECK_PREREQUISITES = "CHECK_PREREQUISITES",
		WAIT_BOSS = "WAIT_BOSS",
		FIGHT_BOSS = "FIGHT_BOSS",
		ACQUIRE_TORCH = "ACQUIRE_TORCH",
		MOVE_TO_NPC = "MOVE_TO_NPC",
		INTERACT_NPC = "INTERACT_NPC",
		VERIFY_GHOUL = "VERIFY_GHOUL",
		RECOVERY = "RECOVERY",
		COMPLETED = "COMPLETED",
	}

	local manager = {
		enabled = false,
		token = 0,
		state = STATES.IDLE,
		stateEnteredAt = 0,
		activeTween = nil,
		noclipConn = nil,
		attempts = 0,
		retryAfter = 0,
		lastError = nil,
		returnState = STATES.CHECK_PREREQUISITES,
		blockedTargets = {},
		notifiedGhoul = false,
	}

	local statusLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = "Ghoul Race: IDLE",
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 10,
		ZIndex = 55,
	}, page)

	local function setStatus(text)
		if statusLabel and statusLabel.Parent then
			statusLabel.Text = "Ghoul Race: " .. tostring(text)
		end
	end

	local function notify(title, text)
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = title,
				Text = text,
				Duration = 5,
			})
		end)
	end

	local function transitionTo(nextState)
		manager.state = nextState
		manager.stateEnteredAt = os.clock()
	end

	local function cancelTween()
		if manager.activeTween then
			pcall(function() manager.activeTween:Cancel() end)
			manager.activeTween = nil
		end
	end

	local function setNoclip(enable)
		if manager.noclipConn then
			manager.noclipConn:Disconnect()
			manager.noclipConn = nil
		end
		if not enable then return end
		manager.noclipConn = RunService.Stepped:Connect(function()
			if not manager.enabled then return end
			local char = player.Character
			if not char then return end
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
				end
			end
		end)
	end

	local function getCharParts()
		local char = player.Character
		if not char then return nil, nil end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if not hum or hum.Health <= 0 or not root then return nil, nil end
		return hum, root
	end

	local function getAnchorPart(obj)
		if not obj then return nil end
		if obj:IsA("BasePart") then return obj end
		if obj:IsA("Model") then
			return obj.PrimaryPart
				or obj:FindFirstChild("HumanoidRootPart")
				or obj:FindFirstChild("Head")
				or obj:FindFirstChildWhichIsA("BasePart", true)
		end
		local parent = obj.Parent
		if parent then
			if parent:IsA("BasePart") then return parent end
			if parent:IsA("Model") then
				return parent.PrimaryPart
					or parent:FindFirstChild("HumanoidRootPart")
					or parent:FindFirstChild("Head")
					or parent:FindFirstChildWhichIsA("BasePart", true)
			end
		end
		return nil
	end

	local function getObjectKey(obj)
		local ok, full = pcall(function() return obj:GetFullName() end)
		return ok and full or tostring(obj.Name)
	end

	local function isTargetBlocked(key, now)
		local exp = manager.blockedTargets[key]
		return exp ~= nil and now < exp
	end

	local function blockTarget(key, durationSec)
		manager.blockedTargets[key] = os.clock() + (durationSec or 30)
	end

	local function isGhoulRace()
		if type(cfg.isGhoul) == "function" then
			local ok, res = pcall(cfg.isGhoul)
			if ok and type(res) == "boolean" then return res end
		end
		if V and type(V.raceName) == "function" then
			local ok, name = pcall(V.raceName)
			if ok and type(name) == "string" and string.lower(name) == "ghoul" then
				return true
			end
		end
		local data = player:FindFirstChild("Data")
		local raceVal = data and data:FindFirstChild("Race")
		if raceVal and type(raceVal.Value) == "string" and string.lower(raceVal.Value) == "ghoul" then
			return true
		end
		local attr = player:GetAttribute("Race")
		return type(attr) == "string" and string.lower(attr) == "ghoul"
	end

	local function getEctoplasmCount()
		if type(cfg.getEctoplasm) == "function" then
			local ok, count = pcall(cfg.getEctoplasm)
			if ok and type(count) == "number" then return count end
		end

		local data = player:FindFirstChild("Data")
		if data then
			for _, child in ipairs(data:GetChildren()) do
				if string.find(string.lower(child.Name), "ectoplasm", 1, true) then
					if child:IsA("IntValue") or child:IsA("NumberValue") then
						return child.Value
					end
				end
			end
		end

		local best = 0
		for _, container in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if container then
				for _, item in ipairs(container:GetChildren()) do
					if string.find(string.lower(item.Name), "ectoplasm", 1, true) then
						local attr = item:GetAttribute("Count") or item:GetAttribute("Quantity")
						if type(attr) == "number" then
							best = math.max(best, attr)
						else
							local val = item:FindFirstChildOfClass("IntValue") or item:FindFirstChildOfClass("NumberValue")
							if val then
								best = math.max(best, val.Value)
							end
						end
					end
				end
			end
		end
		return best
	end

	local function checkPrerequisites()
		if type(cfg.checkPrerequisites) == "function" then
			local ok, allowed, reason = pcall(cfg.checkPrerequisites)
			if ok then
				return allowed == true, reason
			end
		end

		local minEcto = tonumber(cfg.minEctoplasm) or 100
		local ecto = getEctoplasmCount()
		if ecto < minEcto then
			return false, string.format("Ectoplasm %d/%d", ecto, minEcto)
		end
		return true, nil
	end

	local function findBossTarget(originPos, now)
		if type(cfg.findBoss) == "function" then
			local ok, model, hum, part = pcall(cfg.findBoss)
			if ok and model and model.Parent and hum and hum.Health > 0 and part and part.Parent then
				return { key = getObjectKey(model), model = model, hum = hum, part = part }
			end
		end

		local roots = {}
		local enemies = workspace:FindFirstChild("Enemies")
		if enemies then table.insert(roots, enemies) end
		table.insert(roots, workspace)

		local best, bestDist = nil, math.huge
		for _, root in ipairs(roots) do
			for _, obj in ipairs(root:GetChildren()) do
				if obj:IsA("Model") and string.find(string.lower(obj.Name), "cursed captain", 1, true) then
					local key = getObjectKey(obj)
					if not isTargetBlocked(key, now) then
						local hum = obj:FindFirstChildOfClass("Humanoid")
						local part = getAnchorPart(obj)
						if hum and hum.Health > 0 and part and part.Parent then
							local dist = (part.Position - originPos).Magnitude
							if dist < bestDist then
								bestDist = dist
								best = { key = key, model = obj, hum = hum, part = part }
							end
						end
					end
				end
			end
		end
		return best
	end

	local function findTorchPickup(originPos, now)
		if type(cfg.hasTorch) == "function" then
			local ok, hasIt = pcall(cfg.hasTorch)
			if ok and hasIt == true then
				return { owned = true }
			end
		end

		for _, container in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if container then
				for _, item in ipairs(container:GetChildren()) do
					local lower = string.lower(item.Name)
					if string.find(lower, "hellfire", 1, true) or string.find(lower, "torch", 1, true) then
						return { owned = true, item = item }
					end
				end
			end
		end

		local best, bestDist = nil, math.huge
		for _, desc in ipairs(workspace:GetDescendants()) do
			local lower = string.lower(desc.Name)
			if (string.find(lower, "hellfire", 1, true) or string.find(lower, "torch", 1, true))
				and (desc:IsA("Tool") or desc:IsA("BasePart") or desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector"))
			then
				local key = getObjectKey(desc)
				if not isTargetBlocked(key, now) then
					local part = getAnchorPart(desc)
					if part and part.Parent then
						local dist = (part.Position - originPos).Magnitude
						if dist < bestDist then
							bestDist = dist
							best = { owned = false, key = key, instance = desc, part = part }
						end
					end
				end
			end
		end
		return best
	end

	local function findExperimenterNpc(originPos, now)
		if type(cfg.findNpc) == "function" then
			local ok, obj, part = pcall(cfg.findNpc)
			if ok and obj and obj.Parent and part and part.Parent then
				return { key = getObjectKey(obj), instance = obj, part = part }
			end
		end

		local roots = {}
		for _, name in ipairs({ "NPCs", "Map" }) do
			local folder = workspace:FindFirstChild(name)
			if folder then table.insert(roots, folder) end
		end
		if #roots == 0 then table.insert(roots, workspace) end

		local best, bestDist = nil, math.huge
		local function scan(container, depth)
			if depth > 5 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local lower = string.lower(obj.Name)
				if string.find(lower, "experimenter", 1, true) or string.find(lower, "ghoul", 1, true) then
					local key = getObjectKey(obj)
					if not isTargetBlocked(key, now) then
						local part = getAnchorPart(obj)
						if part and part.Parent then
							local dist = (part.Position - originPos).Magnitude
							if dist < bestDist then
								bestDist = dist
								best = { key = key, instance = obj, part = part }
							end
						end
					end
				end
				if depth < 5 and (obj:IsA("Folder") or obj:IsA("Model")) then
					scan(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(roots) do scan(r, 1) end
		return best
	end

	local function triggerValidInteraction(instance, part)
		local prompt = (instance and instance:IsA("ProximityPrompt") and instance)
			or (instance and instance:FindFirstChildWhichIsA("ProximityPrompt", true))
			or (part and part:FindFirstChildWhichIsA("ProximityPrompt", true))
		if prompt and prompt.Parent and prompt.Enabled then
			local ok = pcall(function()
				if type(fireproximityprompt) == "function" then
					fireproximityprompt(prompt)
				else
					prompt:InputHoldBegin()
					task.wait(math.clamp(prompt.HoldDuration or 0.15, 0.05, 1.0))
					prompt:InputHoldEnd()
				end
			end)
			if ok then return true, "prompt" end
		end

		local click = (instance and instance:IsA("ClickDetector") and instance)
			or (instance and instance:FindFirstChildWhichIsA("ClickDetector", true))
			or (part and part:FindFirstChildWhichIsA("ClickDetector", true))
		if click and click.Parent and type(fireclickdetector) == "function" then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then return true, "click" end
		end

		return false, "no_valid_interaction"
	end

	local function moveToTarget(root, targetCFrame, token, stopRadius, timeoutSec)
		if not root or not root.Parent then return false, "missing_root" end
		local radius = stopRadius or 12
		if (root.Position - targetCFrame.Position).Magnitude <= math.min(8, radius) then
			root.CFrame = targetCFrame
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			return true, nil
		end

		if farm and type(farm.hover) == "function" then
			local ok = pcall(function() farm.hover(root, targetCFrame) end)
			if ok and root.Parent and (root.Position - targetCFrame.Position).Magnitude <= (radius + 4) then
				return true, nil
			end
		end

		local dist = (root.Position - targetCFrame.Position).Magnitude
		local duration = math.clamp(dist / 240, 0.1, math.min(timeoutSec or 6.0, 6.0))
		cancelTween()
		local tween = TweenService:Create(
			root,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ CFrame = targetCFrame }
		)
		manager.activeTween = tween
		tween:Play()

		local deadline = os.clock() + duration + 0.5
		while manager.enabled and token == manager.token and os.clock() < deadline do
			if not root.Parent then
				cancelTween()
				return false, "root_lost"
			end
			if (root.Position - targetCFrame.Position).Magnitude <= radius then
				cancelTween()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				return true, nil
			end
			task.wait(0.05)
		end

		cancelTween()
		if root.Parent and (root.Position - targetCFrame.Position).Magnitude <= (radius + 6) then
			return true, nil
		end
		return false, "move_timeout"
	end

	local function stopAll()
		manager.enabled = false
		manager.token += 1
		transitionTo(STATES.IDLE)
		cancelTween()
		setNoclip(false)
	end

	local function enterRecovery(reason, returnState, targetKeyToBlock)
		cancelTween()
		manager.attempts += 1
		manager.lastError = tostring(reason or "Lỗi tạm thời")
		manager.returnState = returnState or STATES.CHECK_PREREQUISITES
		manager.retryAfter = os.clock() + math.min(60, 4 * manager.attempts)
		if targetKeyToBlock then
			blockTarget(targetKeyToBlock, 25)
		end
		transitionTo(STATES.RECOVERY)
	end

	local function runLoop(token)
		transitionTo(STATES.CHECK_PREREQUISITES)
		local activeBoss = nil
		local activeNpc = nil

		while manager.enabled and token == manager.token and gui.Parent do
			local hum, root = getCharParts()
			if not hum or not root then
				setStatus("RECOVERY (chờ nhân vật)")
				cancelTween()
				task.wait(1.0)
				continue
			end

			local now = os.clock()

			-- Nếu đã có tộc Ghoul sẵn thì vẫn bay tới NPC để tương tác rồi mới thông báo
			if isGhoulRace() and manager.state ~= STATES.MOVE_TO_NPC
				and manager.state ~= STATES.INTERACT_NPC
				and manager.state ~= STATES.VERIFY_GHOUL
				and manager.state ~= STATES.COMPLETED
				and manager.state ~= STATES.RECOVERY
			then
				transitionTo(STATES.MOVE_TO_NPC)
				continue
			end

			if (now - manager.stateEnteredAt) > 60 and manager.state ~= STATES.WAIT_BOSS and manager.state ~= STATES.COMPLETED then
				enterRecovery("Timeout trạng thái " .. manager.state, STATES.CHECK_PREREQUISITES, nil)
				continue
			end

			if manager.state == STATES.CHECK_PREREQUISITES then
				setStatus("CHECK_PREREQUISITES")
				local ok, reason = checkPrerequisites()
				if ok then
					manager.attempts = 0
					transitionTo(STATES.WAIT_BOSS)
				else
					setStatus("CHECK_PREREQUISITES (" .. tostring(reason) .. ")")
					task.wait(3.0)
				end

			elseif manager.state == STATES.WAIT_BOSS then
				setStatus("WAIT_BOSS")
				local torch = findTorchPickup(root.Position, now)
				if torch then
					transitionTo(STATES.ACQUIRE_TORCH)
					continue
				end
				local boss = findBossTarget(root.Position, now)
				if boss then
					activeBoss = boss
					transitionTo(STATES.FIGHT_BOSS)
				else
					task.wait(3.0)
				end

			elseif manager.state == STATES.FIGHT_BOSS then
				local boss = findBossTarget(root.Position, now) or activeBoss
				if not boss or not boss.model or not boss.model.Parent or not boss.hum or boss.hum.Health <= 0 then
					activeBoss = nil
					transitionTo(STATES.ACQUIRE_TORCH)
					continue
				end
				activeBoss = boss
				setStatus("FIGHT_BOSS: " .. boss.model.Name)

				local okMove, moveErr = moveToTarget(root, boss.part.CFrame * CFrame.new(0, 18, 0), token, 22, 6.0)
				if not manager.enabled or token ~= manager.token then break end
				if not okMove then
					enterRecovery(moveErr, STATES.WAIT_BOSS, boss.key)
					continue
				end

				if farm and type(farm.attack) == "function" then
					pcall(farm.attack, boss.model)
				end
				task.wait(0.35)

			elseif manager.state == STATES.ACQUIRE_TORCH then
				setStatus("ACQUIRE_TORCH")
				local torch = findTorchPickup(root.Position, now)
				if torch and torch.owned then
					transitionTo(STATES.MOVE_TO_NPC)
				elseif torch and torch.part and torch.part.Parent then
					local okMove, moveErr = moveToTarget(root, torch.part.CFrame * CFrame.new(0, 3, 0), token, 12, 5.0)
					if not manager.enabled or token ~= manager.token then break end
					if okMove then
						triggerValidInteraction(torch.instance, torch.part)
						task.wait(0.6)
					else
						enterRecovery(moveErr, STATES.ACQUIRE_TORCH, torch.key)
					end
				else
					local boss = findBossTarget(root.Position, now)
					if boss then
						activeBoss = boss
						transitionTo(STATES.FIGHT_BOSS)
					else
						task.wait(2.0)
					end
				end

			elseif manager.state == STATES.MOVE_TO_NPC then
				setStatus("MOVE_TO_NPC")
				local npc = findExperimenterNpc(root.Position, now)
				if not npc then
					enterRecovery("Không tìm thấy NPC", isGhoulRace() and STATES.MOVE_TO_NPC or STATES.ACQUIRE_TORCH, nil)
					continue
				end
				activeNpc = npc
				local okMove, moveErr = moveToTarget(root, npc.part.CFrame * CFrame.new(0, 3, 5), token, 14, 6.0)
				if not manager.enabled or token ~= manager.token then break end
				if okMove then
					transitionTo(STATES.INTERACT_NPC)
				else
					enterRecovery(moveErr, STATES.MOVE_TO_NPC, npc.key)
				end

			elseif manager.state == STATES.INTERACT_NPC then
				local npc = activeNpc or findExperimenterNpc(root.Position, now)
				if not npc or not npc.instance or not npc.instance.Parent or not npc.part or not npc.part.Parent then
					activeNpc = nil
					enterRecovery("NPC mất mục tiêu", STATES.MOVE_TO_NPC, nil)
					continue
				end
				setStatus("INTERACT_NPC: " .. npc.instance.Name)

				if (root.Position - npc.part.Position).Magnitude > 18 then
					transitionTo(STATES.MOVE_TO_NPC)
					continue
				end

				local interacted = false
				if type(cfg.claimGhoul) == "function" then
					local okClaim = pcall(cfg.claimGhoul, npc.instance, npc.part)
					interacted = okClaim == true
				end
				if not interacted then
					interacted = triggerValidInteraction(npc.instance, npc.part)
				end

				if interacted then
					task.wait(1.0)
					transitionTo(STATES.VERIFY_GHOUL)
				else
					enterRecovery("Không tương tác được với NPC", STATES.MOVE_TO_NPC, npc.key)
				end

			elseif manager.state == STATES.VERIFY_GHOUL then
				setStatus("VERIFY_GHOUL")
				if isGhoulRace() then
					manager.attempts = 0
					transitionTo(STATES.COMPLETED)
				else
					enterRecovery("Chưa xác nhận đã có tộc Quỷ", STATES.MOVE_TO_NPC, activeNpc and activeNpc.key or nil)
				end

			elseif manager.state == STATES.RECOVERY then
				setStatus("RECOVERY (" .. tostring(manager.lastError or "lỗi") .. ")")
				activeBoss = nil
				activeNpc = nil
				local remaining = manager.retryAfter - os.clock()
				if remaining > 0 then
					task.wait(math.min(remaining, 2.0))
				else
					transitionTo(manager.returnState or STATES.CHECK_PREREQUISITES)
				end

			elseif manager.state == STATES.COMPLETED then
				setStatus("Bạn đã lấy tộc Ghoul!")
				if not manager.notifiedGhoul then
					manager.notifiedGhoul = true
					notify("OTF HUB", "Bạn đã lấy tộc Ghoul!")
				end
				task.wait(3.0)
			end
		end

		stopAll()
		setStatus(STATES.IDLE)
	end

	ui.createToggle(page, "AutoGhoulRace", "Auto Ghoul Race", 11, function(on)
		stopAll()
		if not on then
			setStatus(STATES.IDLE)
			return
		end

		manager.enabled = true
		manager.attempts = 0
		manager.lastError = nil
		manager.notifiedGhoul = false
		table.clear(manager.blockedTargets)
		setNoclip(true)

		local token = manager.token
		task.spawn(function()
			runLoop(token)
		end)
	end)

	gui.Destroying:Connect(function()
		stopAll()
	end)
end
