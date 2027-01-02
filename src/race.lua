return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")
	local StarterGui = game:GetService("StarterGui")

	local player = ctx.player
	local gui, Theme, ui, farm, V = ctx.gui, ctx.Theme, ctx.ui, ctx.farm, ctx.V
	local MODE_LABEL = ctx.MODE_LABEL or {}

	if not (farm and V) then
		print("[OTF][Race] thiếu ctx.farm / ctx.V — nạp farm.lua trước")
		return
	end

	local RACE = {
		Poll = 4, V2 = "Alchemist", V3 = "Wenlocktoad",
		V2Npc = { "Alchemist", "Nhà Giả Kim", "Alchemist NPC" },
		V3Npc = { "arowe", "Arowe", "Wenlocktoad" },
		Quest = { Query = "1", Accept = "2", Submit = "3", CanAccept = 0, Active = 1, Ready = 2, Done = -2 },
		FlowerAlias = { ["Blue Flower"] = "Flower1", ["Red Flower"] = "Flower2", ["Yellow Flower"] = "Flower3" },
		Get = {
			Ghoul = { { "Ectoplasm", "BuyCheck", 4 }, { "Ectoplasm", "Change", 4 } },
			Cyborg = { { "CyborgTrainer", "Buy" } },
		},
		Bosses = { "Jeremy", "Diamond", "Fajita" },
		FlowerMob = { "Swan Pirate" },
		Flowers = { "Blue Flower", "Red Flower", "Yellow Flower" },
		Manual = {
			Mink = "gom 30 rương (làm tay)", Fishman = "giết Sea Beast (làm tay)",
			Skypiea = "hạ người chơi tộc Sky (làm tay)", Ghoul = "hạ 5 người chơi (làm tay)",
			Cyborg = "đưa 1 Blox Fruit cho NPC (làm tay)",
		},
	}

	local RACE_STATES = {
		CHECK_RACE = "CHECK_RACE",
		CHECK_REQUIREMENTS = "CHECK_REQUIREMENTS",
		SELECT_TARGET_VERSION = "SELECT_TARGET_VERSION",
		UPGRADE_V2 = "UPGRADE_V2",
		VERIFY_V2 = "VERIFY_V2",
		UPGRADE_V3 = "UPGRADE_V3",
		VERIFY_V3 = "VERIFY_V3",
		RECOVERY = "RECOVERY",
		COMPLETE = "COMPLETE",
	}

	local raceUpgrade = {
		token = 0, state = RACE_STATES.CHECK_RACE, stateEnteredAt = 0, raceName = nil, version = 1, targetVersion = 3,
		attempts = 0, retryAfter = 0, returnState = RACE_STATES.CHECK_RACE, lastError = nil, lastInteractAt = 0,
		v2QuestAccepted = false, v3QuestAccepted = false, lastQuestCallAt = 0, verifyStartedAt = 0, serverVersion = 1,
		npc = nil, npcCache = {}, flower = nil, flowerAt = 0, touchAt = 0,
	}

	local activeRaceMode, runToken = nil, 0 -- nil | "Race" | "GetRace"
	local echoGuard = false
	local noclipConn
	local changed = {}

	-- UI Tab
	local page = ui.createTab("🧬", "Race")

	local current = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "Race: ?", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 55,
	}, page)

	V.raceLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 5, ZIndex = 55,
	}, page)

	local function setStatus(text)
		local msg = tostring(text or "")
		if ui and ui.setFarmStatus then ui.setFarmStatus(msg) end
		if V.raceLabel and V.raceLabel.Parent then V.raceLabel.Text = msg end
		if ui and ui.refreshActive then ui.refreshActive() end
	end

	local function normalizeRace(raw)
		if type(raw) ~= "string" or raw == "" then return nil end
		local low = string.lower(raw)
		for _, name in ipairs({ "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg", "Draco" }) do
			if string.find(low, string.lower(name), 1, true) then return name end
		end
		for name in pairs(RACE.Manual) do
			if string.find(low, string.lower(name), 1, true) then return name end
		end
		return nil
	end

	local function detectRaceVersion()
		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local race, ver = nil, raceUpgrade.serverVersion
		if type(ucfg.getRaceState) == "function" then
			local ok, r, v = pcall(ucfg.getRaceState)
			if ok then
				race = normalizeRace(r)
				if type(v) == "number" then ver = math.max(ver, math.clamp(math.floor(v), 1, 4)) end
			end
		end
		if not race then race = normalizeRace(V.raceName and V.raceName()) end
		local data = player:FindFirstChild("Data")
		if data then
			local rObj = data:FindFirstChild("Race")
			if rObj then
				if not race then race = normalizeRace(rObj.Value) end
				if rObj:FindFirstChild("Evolved") then ver = math.max(ver, 2) end
			end
			local vObj = data:FindFirstChild("RaceVersion") or data:FindFirstChild("RaceTier")
			if vObj and type(vObj.Value) == "number" then ver = math.max(ver, math.clamp(math.floor(vObj.Value), 1, 4)) end
		end
		for _, bag in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if bag then
				for _, item in ipairs(bag:GetChildren()) do
					local low = string.lower(item.Name)
					if string.find(low, "v3", 1, true) then ver = math.max(ver, 3)
					elseif string.find(low, "v2", 1, true) then ver = math.max(ver, 2) end
				end
			end
		end
		return race, ver
	end

	local function getBeli()
		local b = player:FindFirstChild("Data") and player.Data:FindFirstChild("Beli")
		return (b and type(b.Value) == "number") and b.Value or 0
	end

	local function inPlayerCharacter(obj)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and (obj == p.Character or obj:IsDescendantOf(p.Character)) then return true end
		end
		return false
	end

	local function findRaceNpcObject(names, from)
		local cached = raceUpgrade.npcCache[names[1]]
		if cached and os.clock() - cached.at < 2 and (not cached.npc or cached.npc.Parent) then return cached.npc end
		local best, bestDist, lowerNames = nil, math.huge, {}
		for _, n in ipairs(names) do table.insert(lowerNames, string.lower(n)) end
		local function matchName(raw)
			local low = string.lower(tostring(raw))
			for _, kw in ipairs(lowerNames) do
				if string.find(low, kw, 1, true) then return true end
			end
			return false
		end
		local function consider(obj)
			local ok, piv = pcall(function() return obj:GetPivot().Position end)
			if ok and piv then
				local d = (piv - from).Magnitude
				if d < bestDist then best, bestDist = obj, d end
			end
		end
		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			for _, npc in ipairs(holder and holder:GetChildren() or {}) do
				if npc:IsA("PVInstance") and matchName(npc.Name) then consider(npc) end
			end
		end
		if not best then
			for _, desc in ipairs(workspace:GetDescendants()) do
				if (desc:IsA("Model") or desc:IsA("BasePart")) and matchName(desc.Name) and not inPlayerCharacter(desc) then
					consider(desc)
				end
			end
		end
		raceUpgrade.npcCache[names[1]] = { npc = best, at = os.clock() }
		return best
	end

	local function missingFlowers()
		local missing = {}
		for _, name in ipairs(RACE.Flowers) do
			local alias = RACE.FlowerAlias[name]
			if not V.has(name) and (not alias or not V.has(alias)) then table.insert(missing, name) end
		end
		return missing
	end

	local function touchFlower(root, flower)
		if os.clock() - raceUpgrade.touchAt < 0.4 then return end
		raceUpgrade.touchAt = os.clock()
		local targetPart = flower:IsA("BasePart") and flower or flower:FindFirstChildWhichIsA("BasePart", true)
		if targetPart and type(firetouchinterest) == "function" then
			pcall(function()
				firetouchinterest(root, targetPart, 0)
				task.wait(0.03)
				firetouchinterest(root, targetPart, 1)
			end)
		end
		local prompt = flower:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			pcall(function() fireproximityprompt(prompt) end)
		end
	end

	local function findSpawnedFlower(root, wanted)
		local cached = raceUpgrade.flower
		if os.clock() - raceUpgrade.flowerAt < 0.7 then
			if cached and cached.Parent and not inPlayerCharacter(cached) then return cached end
			return nil
		end
		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if ((obj:IsA("BasePart") and obj.Transparency < 1) or obj:IsA("Model")) and not inPlayerCharacter(obj) then
				local lowName = string.lower(obj.Name)
				for _, fname in ipairs(wanted) do
					local alias = RACE.FlowerAlias[fname]
					if string.find(lowName, string.lower(fname), 1, true) or (alias and obj.Name == alias) then
						local ok, piv = pcall(function() return obj:GetPivot().Position end)
						if ok and piv then
							local d = (piv - root.Position).Magnitude
							if d < bestDist then best, bestDist = obj, d end
						end
					end
				end
			end
		end
		raceUpgrade.flower, raceUpgrade.flowerAt = best, os.clock()
		return best
	end

	local function acceptRaceQuest(tier)
		if os.clock() - raceUpgrade.lastQuestCallAt < 3.5 then return false end
		raceUpgrade.lastQuestCallAt = os.clock()
		local name = (tier == 2) and RACE.V2 or RACE.V3
		local flag = (tier == 2) and "v2QuestAccepted" or "v3QuestAccepted"
		local q = RACE.Quest
		local ok, status = V.invoke({ name, q.Query })
		if not ok then return false end
		if status == q.CanAccept then
			local accepted = V.invoke({ name, q.Accept })
			raceUpgrade[flag] = accepted
			return accepted
		elseif status == q.Active then
			raceUpgrade[flag] = true
			return true
		elseif status == q.Ready then
			local sent = V.invoke({ name, q.Submit })
			if sent then raceUpgrade[flag] = false end
			return sent
		elseif status == q.Done then
			raceUpgrade.serverVersion = math.max(raceUpgrade.serverVersion, tier)
			return true
		end
		return false
	end

	local function nearRaceNpc(root)
		local npc = raceUpgrade.npc
		return npc ~= nil and npc.Parent ~= nil and (root.Position - npc:GetPivot().Position).Magnitude <= 14
	end

	local function interactRaceNpc(names, root, tier)
		local npc = findRaceNpcObject(names, root.Position)
		if not npc then return false, "không thấy NPC" end
		raceUpgrade.npc = npc
		if not farm.hover(root, npc:GetPivot() * CFrame.new(0, 3.5, 0)) then
			raceUpgrade.stateEnteredAt = os.clock()
			setStatus("Race: đang bay tới " .. npc.Name)
			return nil
		end
		if os.clock() - raceUpgrade.lastInteractAt < 2.2 then return nil end
		raceUpgrade.lastInteractAt = os.clock()
		acceptRaceQuest(tier)
		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and pcall(function()
			if type(fireproximityprompt) == "function" then fireproximityprompt(prompt)
			else prompt:InputHoldBegin(); task.wait(0.15); prompt:InputHoldEnd() end
		end) then return true end
		local click = npc:FindFirstChildWhichIsA("ClickDetector", true)
		if click and type(fireclickdetector) == "function" and pcall(function() fireclickdetector(click) end) then return true end
		if nearRaceNpc(root) then return true end
		return false, "không tương tác được NPC"
	end

	local function transitionRace(nextState)
		raceUpgrade.state, raceUpgrade.stateEnteredAt = nextState, os.clock()
		if nextState == RACE_STATES.VERIFY_V2 or nextState == RACE_STATES.VERIFY_V3 then
			raceUpgrade.verifyStartedAt = os.clock()
		end
	end

	local function recoverRace(reason, returnState)
		raceUpgrade.attempts += 1
		raceUpgrade.lastError = tostring(reason or "lỗi")
		raceUpgrade.returnState = returnState or RACE_STATES.CHECK_RACE
		raceUpgrade.retryAfter = os.clock() + math.min(20, 3 * raceUpgrade.attempts)
		transitionRace(RACE_STATES.RECOVERY)
	end

	local function stepRaceUpgrade(root)
		local now = os.clock()
		if now - raceUpgrade.stateEnteredAt > 90 and raceUpgrade.state ~= RACE_STATES.COMPLETE then
			if raceUpgrade.v2QuestAccepted or raceUpgrade.v3QuestAccepted or nearRaceNpc(root) then
				raceUpgrade.stateEnteredAt = now
			else
				recoverRace("timeout " .. raceUpgrade.state, RACE_STATES.CHECK_RACE)
			end
		end
		if raceUpgrade.state == RACE_STATES.CHECK_RACE then
			local r, v = detectRaceVersion()
			if not r then recoverRace("không đọc được tộc", RACE_STATES.CHECK_RACE); return end
			raceUpgrade.raceName, raceUpgrade.version = r, v
			transitionRace(RACE_STATES.CHECK_REQUIREMENTS)
		elseif raceUpgrade.state == RACE_STATES.CHECK_REQUIREMENTS then
			if raceUpgrade.version < 2 and getBeli() < 500000 then setStatus("Race: Thiếu Beli V2 (<500k)"); return end
			if raceUpgrade.targetVersion >= 3 and raceUpgrade.version < 3 and getBeli() < 2000000 then setStatus("Race: Thiếu Beli V3 (<2M)"); return end
			raceUpgrade.attempts = 0
			transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
		elseif raceUpgrade.state == RACE_STATES.SELECT_TARGET_VERSION then
			local r, v = detectRaceVersion()
			if r then raceUpgrade.raceName = r end
			raceUpgrade.version = v
			transitionRace(v >= raceUpgrade.targetVersion and RACE_STATES.COMPLETE or (v < 2 and RACE_STATES.UPGRADE_V2 or RACE_STATES.UPGRADE_V3))
		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V2 then
			if raceUpgrade.v2QuestAccepted and #missingFlowers() > 0 then
				local flower = findSpawnedFlower(root, missingFlowers())
				if flower then
					farm.leaveCombat()
					if farm.hover(root, flower:GetPivot() * CFrame.new(0, 1.5, 0)) then touchFlower(root, flower) end
					return
				end
				farm.hover(root, CFrame.new(root.Position + Vector3.new(0, 60, 0)))
				setStatus("Race: V2: chờ hoa")
				return
			end
			local ok, err = interactRaceNpc(RACE.V2Npc, root, 2)
			if ok then transitionRace(RACE_STATES.VERIFY_V2)
			elseif ok == false then recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS) end
		elseif raceUpgrade.state == RACE_STATES.VERIFY_V2 then
			local _, v = detectRaceVersion()
			raceUpgrade.version = v
			if v >= 2 then raceUpgrade.attempts = 0; transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
			elseif now - raceUpgrade.verifyStartedAt >= 8 then transitionRace(RACE_STATES.UPGRADE_V2) end
		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V3 then
			local ok, err = interactRaceNpc(RACE.V3Npc, root, 3)
			if ok then transitionRace(RACE_STATES.VERIFY_V3)
			elseif ok == false then recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS) end
		elseif raceUpgrade.state == RACE_STATES.VERIFY_V3 then
			local _, v = detectRaceVersion()
			raceUpgrade.version = v
			if v >= 3 then raceUpgrade.attempts = 0; transitionRace(RACE_STATES.COMPLETE)
			elseif now - raceUpgrade.verifyStartedAt >= 8 then transitionRace(RACE_STATES.UPGRADE_V3) end
		elseif raceUpgrade.state == RACE_STATES.RECOVERY then
			local left = math.max(0, math.ceil(raceUpgrade.retryAfter - now))
			setStatus("Race: " .. tostring(raceUpgrade.lastError) .. (left > 0 and (" (" .. left .. "s)") or ""))
			if now >= raceUpgrade.retryAfter then
				raceUpgrade.lastInteractAt = 0
				transitionRace(raceUpgrade.returnState)
			end
		elseif raceUpgrade.state == RACE_STATES.COMPLETE then
			setStatus("Race: COMPLETE (" .. tostring(raceUpgrade.raceName) .. " V" .. tostring(raceUpgrade.version) .. ")")
		end
	end

	local function stopRace()
		runToken += 1
		activeRaceMode = nil
		farm.leaveCombat()
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
		setStatus("")
	end

	local function startRace(mode)
		runToken += 1
		local myToken = runToken
		activeRaceMode = mode
		if mode == "Race" then
			raceUpgrade.token += 1
			raceUpgrade.attempts = 0
			raceUpgrade.lastError = nil
			raceUpgrade.lastInteractAt = 0
			raceUpgrade.v2QuestAccepted, raceUpgrade.v3QuestAccepted = false, false
			raceUpgrade.lastQuestCallAt = 0
			raceUpgrade.verifyStartedAt = 0
			raceUpgrade.serverVersion = 1
			raceUpgrade.npc, raceUpgrade.flower, raceUpgrade.flowerAt, raceUpgrade.touchAt = nil, nil, 0, 0
			table.clear(raceUpgrade.npcCache)
			transitionRace(RACE_STATES.CHECK_RACE)
		elseif mode == "GetRace" then
			V.ghoulNotified = false
		end

		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
			end
		end)

		task.spawn(function()
			while activeRaceMode == mode and myToken == runToken and gui.Parent do
				local ok, err = pcall(function()
					local char, _, root = farm.getParts()
					if not char or not root then setStatus("Race: chờ hồi sinh"); return end
					if mode == "Race" then
						stepRaceUpgrade(root)
					elseif mode == "GetRace" and V.stepGetRace then
						V.stepGetRace(root, myToken)
						if string.lower(tostring(V.getTarget)) == "ghoul" and string.lower(tostring(V.raceName())) == "ghoul" and not V.ghoulNotified then
							V.ghoulNotified = true
							pcall(function()
								StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 })
							end)
						end
					end
				end)
				if not ok then print("[OTF][Race] Step " .. tostring(err)) end
				task.wait(0.1)
			end
		end)
	end

	local function setModeEnabled(mode, on)
		if on then
			if activeRaceMode == mode then return end
			echoGuard = true
			farm.setMode(nil, true)
			echoGuard = false
			stopRace()
			startRace(mode)
			if ui and ui.setToggleState then
				ui.setToggleState("Race", mode == "Race", true)
				ui.setToggleState("GetRace", mode == "GetRace", true)
			end
		elseif not echoGuard then
			if activeRaceMode == mode then stopRace() end
		end
	end

	ui.createCycle(page, "Target Race", { "Ghoul", "Cyborg" }, 2, function(name)
		V.getTarget, V.buyAt, V.lastReply, V.tries, V.fails = name, nil, nil, 0, 0
	end)
	ui.createToggle(page, "GetRace", MODE_LABEL.GetRace or "Get Race", 3, function(on) setModeEnabled("GetRace", on) end)
	ui.createToggle(page, "Race", MODE_LABEL.Race or "Auto Upgrade Race", 4, function(on) setModeEnabled("Race", on) end)

	ctx.farmRace = {
		setEnabled = function(on) if not on then stopRace() end end,
		isEnabled = function() return activeRaceMode ~= nil end,
		getMode = function() return activeRaceMode end,
		callback = function(mode) return function(on) setModeEnabled(mode, on) end end,
	}

	gui.Destroying:Connect(function() if activeRaceMode then stopRace() end end)

	task.spawn(function()
		while gui.Parent do
			current.Text = "Race: " .. (V.raceName and V.raceName() or "?")
			task.wait(2)
		end
	end)
end
