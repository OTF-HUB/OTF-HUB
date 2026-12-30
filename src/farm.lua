return function(ctx)
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")
	local StarterGui = game:GetService("StarterGui")

	local player = ctx.player or Players.LocalPlayer
	local gui = ctx.gui
	local V = ctx.V or {}
	local farm = ctx.farm or {}
	ctx.farm = farm

	local modes = farm.modes or {}
	farm.modes = modes

	local runners = {
		GetRace = { enabled = false, token = 0 },
		Race = { enabled = false, token = 0 },
	}

	local activeTween = nil
	local noclipConn = nil
	local noclipUsers = 0

	local function cancelTween()
		if activeTween then
			pcall(function() activeTween:Cancel() end)
			activeTween = nil
		end
	end

	local function setNoclip(enable)
		if enable then
			noclipUsers += 1
			if noclipConn then return end
			noclipConn = RunService.Stepped:Connect(function()
				if noclipUsers <= 0 then return end
				local char = player.Character
				if not char then return end
				for _, part in ipairs(char:GetDescendants()) do
					if part:IsA("BasePart") and part.CanCollide then
						part.CanCollide = false
					end
				end
			end)
		else
			noclipUsers = math.max(0, noclipUsers - 1)
			if noclipUsers == 0 and noclipConn then
				noclipConn:Disconnect()
				noclipConn = nil
			end
		end
	end

	local function setRaceLabel(msg)
		if V.raceLabel and V.raceLabel.Parent then
			V.raceLabel.Text = tostring(msg)
		end
	end

	local function notify(title, text)
		pcall(function()
			StarterGui:SetCore("SendNotification", {
				Title = title,
				Text = text,
				Duration = 5,
			})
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
		return nil
	end

	local function moveToTarget(root, targetCFrame, runner, stopRadius, timeoutSec)
		if not root or not root.Parent then return false, "missing_root" end
		local radius = stopRadius or 12
		if (root.Position - targetCFrame.Position).Magnitude <= math.min(8, radius) then
			root.CFrame = targetCFrame
			root.AssemblyLinearVelocity = Vector3.zero
			return true, nil
		end

		if type(farm.hover) == "function" then
			local ok = pcall(function() farm.hover(root, targetCFrame) end)
			if ok and root.Parent and (root.Position - targetCFrame.Position).Magnitude <= (radius + 4) then
				return true, nil
			end
		end

		local dist = (root.Position - targetCFrame.Position).Magnitude
		local duration = math.clamp(dist / 240, 0.1, math.min(timeoutSec or 6.0, 6.0))
		cancelTween()
		local tw = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = targetCFrame })
		activeTween = tw
		tw:Play()

		local deadline = os.clock() + duration + 0.5
		while runner.enabled and gui.Parent and os.clock() < deadline do
			if not root.Parent then
				cancelTween()
				return false, "root_lost"
			end
			if (root.Position - targetCFrame.Position).Magnitude <= radius then
				cancelTween()
				root.AssemblyLinearVelocity = Vector3.zero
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

	local function triggerInteraction(instance, part)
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
			if ok then return true end
		end

		local click = (instance and instance:IsA("ClickDetector") and instance)
			or (instance and instance:FindFirstChildWhichIsA("ClickDetector", true))
			or (part and part:FindFirstChildWhichIsA("ClickDetector", true))
		if click and click.Parent and type(fireclickdetector) == "function" then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then return true end
		end
		return false
	end

	local function findNpcByKeywords(keywords, originPos)
		local roots = {}
		for _, name in ipairs({ "NPCs", "Map" }) do
			local f = workspace:FindFirstChild(name)
			if f then table.insert(roots, f) end
		end
		if #roots == 0 then table.insert(roots, workspace) end

		local best, bestDist = nil, math.huge
		local function scan(container, depth)
			if depth > 5 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local lower = string.lower(obj.Name)
				local matched = false
				for _, kw in ipairs(keywords) do
					if string.find(lower, kw, 1, true) then
						matched = true
						break
					end
				end
				if matched then
					local part = getAnchorPart(obj)
					if part and part.Parent then
						local dist = originPos and (part.Position - originPos).Magnitude or 0
						if dist < bestDist then
							bestDist = dist
							best = { instance = obj, part = part }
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

	local function detectRaceAndVersion()
		local cfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local raceName, version = nil, 1

		if type(cfg.getRaceState) == "function" then
			local ok, r, v = pcall(cfg.getRaceState)
			if ok then
				raceName = r
				if type(v) == "number" then version = math.clamp(math.floor(v), 1, 4) end
			end
		end

		if not raceName and type(V.raceName) == "function" then
			local ok, r = pcall(V.raceName)
			if ok then raceName = r end
		end

		local data = player:FindFirstChild("Data")
		if data then
			if not raceName then
				local rObj = data:FindFirstChild("Race")
				if rObj then raceName = rObj.Value end
			end
			local vObj = data:FindFirstChild("RaceVersion") or data:FindFirstChild("RaceTier")
			if vObj and type(vObj.Value) == "number" then
				version = math.max(version, math.clamp(math.floor(vObj.Value), 1, 4))
			end
		end

		local canonical = nil
		if type(raceName) == "string" then
			local lower = string.lower(raceName)
			for _, name in ipairs({ "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg", "Draco" }) do
				if string.find(lower, string.lower(name), 1, true) then
					canonical = name
					break
				end
			end
		end
		return canonical, version
	end

	local function isGhoulRace()
		local r = detectRaceAndVersion()
		return r == "Ghoul"
	end

	local function runGetRaceGhoul(runner)
		local gcfg = type(ctx.ghoulConfig) == "table" and ctx.ghoulConfig or {}
		local state = "CHECK_PREREQUISITES"
		local notified = false

		local function hasMaterials()
			if type(gcfg.checkPrerequisites) == "function" then
				local ok, res = pcall(gcfg.checkPrerequisites)
				return ok and res == true
			end
			local minEcto = tonumber(gcfg.minEctoplasm) or 100
			local data = player:FindFirstChild("Data")
			if data then
				for _, c in ipairs(data:GetChildren()) do
					if string.find(string.lower(c.Name), "ectoplasm", 1, true) and (c:IsA("IntValue") or c:IsA("NumberValue")) then
						return c.Value >= minEcto
					end
				end
			end
			for _, bag in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
				if bag then
					for _, item in ipairs(bag:GetChildren()) do
						if string.find(string.lower(item.Name), "ectoplasm", 1, true) then
							return true
						end
					end
				end
			end
			return false
		end

		local function findBoss()
			local enemies = workspace:FindFirstChild("Enemies")
			local roots = enemies and { enemies, workspace } or { workspace }
			for _, root in ipairs(roots) do
				for _, obj in ipairs(root:GetChildren()) do
					if obj:IsA("Model") and string.find(string.lower(obj.Name), "cursed captain", 1, true) then
						local hum = obj:FindFirstChildOfClass("Humanoid")
						local part = getAnchorPart(obj)
						if hum and hum.Health > 0 and part and part.Parent then
							return obj, hum, part
						end
					end
				end
			end
			return nil
		end

		local function hasTorch()
			for _, bag in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
				if bag then
					for _, item in ipairs(bag:GetChildren()) do
						local n = string.lower(item.Name)
						if string.find(n, "hellfire", 1, true) or string.find(n, "torch", 1, true) then
							return true
						end
					end
				end
			end
			return false
		end

		while runner.enabled and gui.Parent do
			local hum, root = getCharParts()
			if not hum or not root then
				setRaceLabel("GetRace: chờ nhân vật...")
				task.wait(1)
				continue
			end

			-- Đã có tộc Ghoul thì vẫn bay tới NPC rồi thông báo
			if isGhoulRace() and state ~= "MOVE_TO_NPC" and state ~= "INTERACT_NPC" and state ~= "COMPLETED" then
				state = "MOVE_TO_NPC"
			end

			if state == "CHECK_PREREQUISITES" then
				setRaceLabel("GetRace: kiểm tra nguyên liệu")
				if hasMaterials() or hasTorch() then
					state = "WAIT_BOSS"
				else
					task.wait(3)
				end

			elseif state == "WAIT_BOSS" then
				setRaceLabel("GetRace: chờ Cursed Captain")
				if hasTorch() then
					state = "MOVE_TO_NPC"
				elseif findBoss() then
					state = "FIGHT_BOSS"
				else
					task.wait(3)
				end

			elseif state == "FIGHT_BOSS" then
				local boss, bossHum, bossPart = findBoss()
				if not boss or not bossHum or bossHum.Health <= 0 then
					state = "ACQUIRE_TORCH"
					continue
				end
				setRaceLabel("GetRace: đánh Cursed Captain")
				moveToTarget(root, bossPart.CFrame * CFrame.new(0, 18, 0), runner, 22, 6)
				if type(farm.attack) == "function" then
					pcall(farm.attack, boss)
				end
				task.wait(0.35)

			elseif state == "ACQUIRE_TORCH" then
				setRaceLabel("GetRace: kiểm tra Hellfire Torch")
				if hasTorch() then
					state = "MOVE_TO_NPC"
				elseif findBoss() then
					state = "FIGHT_BOSS"
				else
					task.wait(2)
				end

			elseif state == "MOVE_TO_NPC" then
				setRaceLabel("GetRace: bay tới NPC Experimenter")
				local npc = findNpcByKeywords({ "experimenter", "ghoul" }, root.Position)
				if npc and moveToTarget(root, npc.part.CFrame * CFrame.new(0, 3, 5), runner, 14, 6) then
					state = "INTERACT_NPC"
				else
					task.wait(2)
				end

			elseif state == "INTERACT_NPC" then
				setRaceLabel("GetRace: tương tác NPC Ghoul")
				local npc = findNpcByKeywords({ "experimenter", "ghoul" }, root.Position)
				if npc then
					if type(gcfg.claimGhoul) == "function" then
						pcall(gcfg.claimGhoul, npc.instance, npc.part)
					else
						triggerInteraction(npc.instance, npc.part)
					end
				end
				task.wait(1)
				if isGhoulRace() then
					state = "COMPLETED"
				else
					state = "MOVE_TO_NPC"
				end

			elseif state == "COMPLETED" then
				setRaceLabel("Bạn đã lấy tộc Ghoul!")
				if not notified then
					notified = true
					notify("OTF HUB", "Bạn đã lấy tộc Ghoul!")
				end
				task.wait(3)
			end
		end
	end

	local function runUpgradeRaceV2V3(runner)
		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local state = "CHECK_RACE"
		local raceName, version = nil, 1

		while runner.enabled and gui.Parent do
			local hum, root = getCharParts()
			if not hum or not root then
				setRaceLabel("Race V2-V3: chờ nhân vật...")
				task.wait(1)
				continue
			end

			if state == "CHECK_RACE" then
				raceName, version = detectRaceAndVersion()
				if not raceName then
					setRaceLabel("Race V2-V3: không đọc được tộc")
					task.wait(2)
					continue
				end
				state = "CHECK_REQUIREMENTS"

			elseif state == "CHECK_REQUIREMENTS" then
				setRaceLabel(string.format("Race V2-V3: %s V%d", raceName, version))
				if version >= 3 then
					state = "COMPLETE"
				elseif version < 2 then
					state = "UPGRADE_V2"
				else
					state = "UPGRADE_V3"
				end

			elseif state == "UPGRADE_V2" then
				setRaceLabel("Race V2-V3: nâng " .. raceName .. " -> V2")
				local custom = type(ucfg.races) == "table" and ucfg.races[raceName]
				if custom and type(custom.upgradeV2) == "function" then
					pcall(custom.upgradeV2, root, runner)
				else
					local npc = findNpcByKeywords({ "alchemist" }, root.Position)
					if npc and moveToTarget(root, npc.part.CFrame * CFrame.new(0, 3, 5), runner, 14, 6) then
						triggerInteraction(npc.instance, npc.part)
					end
				end
				task.wait(1.2)
				state = "VERIFY_V2"

			elseif state == "VERIFY_V2" then
				local _, vNow = detectRaceAndVersion()
				version = vNow
				if version >= 2 then
					state = "UPGRADE_V3"
				else
					setRaceLabel("Race V2-V3: chưa xác nhận V2")
					task.wait(2)
					state = "CHECK_REQUIREMENTS"
				end

			elseif state == "UPGRADE_V3" then
				setRaceLabel("Race V2-V3: nâng " .. raceName .. " -> V3")
				local custom = type(ucfg.races) == "table" and ucfg.races[raceName]
				if custom and type(custom.upgradeV3) == "function" then
					pcall(custom.upgradeV3, root, runner)
				else
					local npc = findNpcByKeywords({ "arowe" }, root.Position)
					if npc and moveToTarget(root, npc.part.CFrame * CFrame.new(0, 3, 5), runner, 14, 6) then
						triggerInteraction(npc.instance, npc.part)
					end
				end
				task.wait(1.2)
				state = "VERIFY_V3"

			elseif state == "VERIFY_V3" then
				local _, vNow = detectRaceAndVersion()
				version = vNow
				if version >= 3 then
					state = "COMPLETE"
				else
					setRaceLabel("Race V2-V3: chưa xác nhận V3")
					task.wait(2)
					state = "CHECK_REQUIREMENTS"
				end

			elseif state == "COMPLETE" then
				setRaceLabel("Race V2-V3: hoàn tất (" .. raceName .. " V" .. tostring(version) .. ")")
				task.wait(3)
			end
		end
	end

	local function stopRunner(modeName)
		local runner = runners[modeName]
		if not runner then return end
		if runner.enabled then
			runner.enabled = false
			runner.token += 1
			cancelTween()
			setNoclip(false)
		end
	end

	local function startRunner(modeName, fn)
		stopRunner(modeName)
		local runner = runners[modeName]
		runner.enabled = true
		runner.token += 1
		setNoclip(true)
		task.spawn(function()
			fn(runner)
			stopRunner(modeName)
		end)
	end

	function farm.modeCallback(modeName)
		return function(on)
			modes[modeName] = on == true
			if not on then
				stopRunner(modeName)
				setRaceLabel("Đã tắt " .. tostring(modeName))
				return
			end

			if modeName == "GetRace" then
				local target = V.getTarget or "Ghoul"
				if string.lower(tostring(target)) == "ghoul" then
					startRunner("GetRace", runGetRaceGhoul)
				elseif type(farm.onGetRace) == "function" then
					pcall(farm.onGetRace, target)
				end
			elseif modeName == "Race" then
				startRunner("Race", runUpgradeRaceV2V3)
			end
		end
	end

	if gui and gui.Destroying then
		gui.Destroying:Connect(function()
			stopRunner("GetRace")
			stopRunner("Race")
			cancelTween()
		end)
	end
end
