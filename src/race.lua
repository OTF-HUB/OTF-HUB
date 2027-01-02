return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")
	local StarterGui = game:GetService("StarterGui")

	local player = ctx.player
	local gui, Theme, ui, farm, V = ctx.gui, ctx.Theme, ctx.ui, ctx.farm, ctx.V
	local MODE_LABEL = ctx.MODE_LABEL or {}

	if not (player and gui and ui and farm and V) then
		warn("[OTF][Race] Thiếu ctx bắt buộc (player/gui/ui/farm/V)")
		return
	end

	-- Giữ nguyên UI hiện tại
	local page = ui.createTab("🧬", "Race")

	local current = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "Race: ?", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme and Theme.Muted or Color3.fromRGB(180, 180, 190),
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 55,
	}, page)

	V.raceLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme and Theme.Muted or Color3.fromRGB(180, 180, 190),
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 5, ZIndex = 55,
	}, page)

	-- Danh sách đủ 6 tộc cho Auto Upgrade Race V2 + V3
	local ALL_SIX_RACES = { "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg" }
	local RACE_ALIAS = {
		human = "Human",
		rabbit = "Rabbit", mink = "Rabbit",
		shark = "Shark", fishman = "Shark",
		angel = "Angel", skypiea = "Angel",
		ghoul = "Ghoul",
		cyborg = "Cyborg",
	}

	-- Auto Get Race CHỈ hỗ trợ 2 tộc: Cyborg và Ghoul
	local GET_RACE_TARGETS = { Ghoul = true, Cyborg = true }

	local RACE_CONFIG = {
		V2_NPC = { "Alchemist", "Nhà Giả Kim", "Alchemist NPC" },
		V3_NPC = { "Arowe", "arowe", "Wenlocktoad" },
		V2_COST_BELI = 500000,
		V3_COST_BELI = 2000000,
		GHOUL_ECTO_NEED = 100,
		QUEST = { Query = "1", Accept = "2", Submit = "3", CanAccept = 0, Active = 1, Ready = 2, Done = -2 },
		FLOWERS = { "Blue Flower", "Red Flower", "Yellow Flower" },
		FLOWER_ALIAS = { ["Blue Flower"] = "Flower1", ["Red Flower"] = "Flower2", ["Yellow Flower"] = "Flower3" },
		GET_REMOTES = {
			Ghoul = {
				{ "Ectoplasm", "BuyCheck", 4 },
				{ "Ectoplasm", "Change", 4 },
			},
			Cyborg = {
				{ "CyborgTrainer", "Buy" },
			},
		},
		V2_REQUIREMENTS = {
			Human = "Alchemist V2 + 3 Hoa + 500k Beli",
			Rabbit = "Alchemist V2 + 3 Hoa + 500k Beli",
			Shark = "Alchemist V2 + 3 Hoa + 500k Beli",
			Angel = "Alchemist V2 + 3 Hoa + 500k Beli",
			Ghoul = "Alchemist V2 + 3 Hoa + 500k Beli",
			Cyborg = "Alchemist V2 + 3 Hoa + 500k Beli",
		},
		V3_REQUIREMENTS = {
			Human = "Arowe V3 + 2M Beli (nhiệm vụ tộc Người)",
			Rabbit = "Arowe V3 + 2M Beli (nhiệm vụ tộc Thỏ)",
			Shark = "Arowe V3 + 2M Beli (nhiệm vụ tộc Cá)",
			Angel = "Arowe V3 + 2M Beli (nhiệm vụ tộc Thiên Thần)",
			Ghoul = "Arowe V3 + 2M Beli (nhiệm vụ tộc Quỷ)",
			Cyborg = "Arowe V3 + 2M Beli (nhiệm vụ tộc Máy)",
		},
	}

	local STATES = {
		CHECK_RACE = "CHECK_RACE",
		DETECT_VERSION = "DETECT_VERSION",
		CHECK_V2_REQ = "CHECK_V2_REQ",
		UPGRADE_V2 = "UPGRADE_V2",
		VERIFY_V2 = "VERIFY_V2",
		CHECK_V3_REQ = "CHECK_V3_REQ",
		UPGRADE_V3 = "UPGRADE_V3",
		VERIFY_V3 = "VERIFY_V3",
		RECOVERY = "RECOVERY",
		COMPLETE = "COMPLETE",
	}

	local MAX_RETRY_PER_STAGE = 5
	local RACE_LOCK_KEY = "RaceModule"

	local state = {
		mode = nil, -- nil | "GetRace" | "Race"
		token = 0,
		stage = STATES.CHECK_RACE,
		stageEnteredAt = 0,
		raceName = nil,
		version = 1,
		serverVersion = 1,
		v2Verified = false,
		v3Verified = false,
		v2QuestAccepted = false,
		v3QuestAccepted = false,
		v2Progress = "0/3 hoa",
		v3Progress = "chờ nhiệm vụ",
		retries = {},
		returnStage = STATES.CHECK_RACE,
		retryAfter = 0,
		lastError = nil,
		lastInteractAt = 0,
		lastQuestCallAt = 0,
		verifyStartedAt = 0,
		verifyBaselineVer = 1,
		npc = nil,
		npcCache = {},
		flower = nil,
		flowerAt = 0,
		touchAt = 0,
		getRaceTries = 0,
		getRaceNextAt = 0,
		getRaceVerified = false,
		ghoulNotified = false,
		lastChar = nil,
		respawnUntil = 0,
	}

	local echoGuard = false
	local noclipConn
	local changedParts = {}

	local function setStatus(text)
		local msg = tostring(text or "")
		if ui and ui.setFarmStatus then ui.setFarmStatus(msg) end
		if V.raceLabel and V.raceLabel.Parent then V.raceLabel.Text = msg end
		if ui and ui.refreshActive then ui.refreshActive() end
	end

	local function normalizeRace(raw)
		if type(raw) ~= "string" or raw == "" then return nil end
		local low = string.lower(raw)
		for key, canonical in pairs(RACE_ALIAS) do
			if string.find(low, key, 1, true) then
				return canonical
			end
		end
		return nil
	end

	local function getBeli()
		local data = player:FindFirstChild("Data")
		local beli = data and data:FindFirstChild("Beli")
		return (beli and type(beli.Value) == "number") and beli.Value or 0
	end

	local function hasItem(name)
		if type(V.has) == "function" then
			local ok, res = pcall(V.has, name)
			if ok and res == true then return true end
		end
		for _, holder in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
			if holder and holder:FindFirstChild(name) then return true end
		end
		return false
	end

	local function invokeComm(args)
		if type(V.invoke) == "function" then
			return pcall(V.invoke, args)
		end
		local remote = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("CommF_")
		if not remote then return false, "missing CommF_" end
		return pcall(function() return remote:InvokeServer(table.unpack(args)) end)
	end

	local function detectRaceAndVersion()
		local raceName = nil
		local ver = state.serverVersion or 1

		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or nil
		if ucfg and type(ucfg.getRaceState) == "function" then
			local ok, r, v = pcall(ucfg.getRaceState)
			if ok then
				raceName = normalizeRace(r)
				if type(v) == "number" then
					ver = math.max(ver, math.clamp(math.floor(v), 1, 4))
				end
			end
		end

		if not raceName and type(V.raceName) == "function" then
			local ok, r = pcall(V.raceName)
			if ok then raceName = normalizeRace(r) end
		end

		local data = player:FindFirstChild("Data")
		if data then
			local rObj = data:FindFirstChild("Race")
			if rObj then
				if not raceName then raceName = normalizeRace(tostring(rObj.Value)) end
				if rObj:FindFirstChild("Evolved") then ver = math.max(ver, 2) end
			end
			for _, attrName in ipairs({ "RaceVersion", "RaceTier", "Evolution" }) do
				local vObj = data:FindFirstChild(attrName)
				if vObj and type(vObj.Value) == "number" then
					ver = math.max(ver, math.clamp(math.floor(vObj.Value), 1, 4))
				end
			end
		end

		for _, bag in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
			if bag then
				for _, item in ipairs(bag:GetChildren()) do
					local low = string.lower(item.Name)
					if string.find(low, "v3", 1, true) then
						ver = math.max(ver, 3)
					elseif string.find(low, "v2", 1, true) then
						ver = math.max(ver, 2)
					end
				end
			end
		end

		return raceName, ver
	end

	local function isSupportedSixRace(raceName)
		for _, r in ipairs(ALL_SIX_RACES) do
			if r == raceName then return true end
		end
		return false
	end

	local function inPlayerCharacter(obj)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and (obj == p.Character or obj:IsDescendantOf(p.Character)) then
				return true
			end
		end
		return false
	end

	local function findNpcObject(names, fromPos)
		local cacheKey = names[1] or "npc"
		local cached = state.npcCache[cacheKey]
		if cached and os.clock() - cached.at < 2 and cached.npc and cached.npc.Parent then
			return cached.npc
		end
		local lowerNames = {}
		for _, n in ipairs(names) do table.insert(lowerNames, string.lower(n)) end
		local function matchName(raw)
			local low = string.lower(tostring(raw))
			for _, kw in ipairs(lowerNames) do
				if string.find(low, kw, 1, true) then return true end
			end
			return false
		end
		local best, bestDist = nil, math.huge
		local function consider(obj)
			local ok, piv = pcall(function() return obj:GetPivot().Position end)
			if ok and typeof(piv) == "Vector3" then
				local d = (piv - fromPos).Magnitude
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
		state.npcCache[cacheKey] = { npc = best, at = os.clock() }
		return best
	end

	local function missingFlowers()
		local missing = {}
		for _, name in ipairs(RACE_CONFIG.FLOWERS) do
			local alias = RACE_CONFIG.FLOWER_ALIAS[name]
			if not hasItem(name) and (not alias or not hasItem(alias)) then
				table.insert(missing, name)
			end
		end
		return missing
	end

	local function updateV2Progress()
		local missing = missingFlowers()
		local done = math.clamp(3 - #missing, 0, 3)
		state.v2Progress = string.format("%d/3 hoa", done)
		return missing
	end

	local function findFlower(root, wanted)
		local cached = state.flower
		if os.clock() - state.flowerAt < 0.7 then
			if cached and cached.Parent and not inPlayerCharacter(cached) then return cached end
			return nil
		end
		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if ((obj:IsA("BasePart") and obj.Transparency < 1) or obj:IsA("Model")) and not inPlayerCharacter(obj) then
				local lowName = string.lower(obj.Name)
				for _, fname in ipairs(wanted) do
					local alias = RACE_CONFIG.FLOWER_ALIAS[fname]
					if string.find(lowName, string.lower(fname), 1, true) or (alias and obj.Name == alias) then
						local ok, piv = pcall(function() return obj:GetPivot().Position end)
						if ok and typeof(piv) == "Vector3" then
							local d = (piv - root.Position).Magnitude
							if d < bestDist then best, bestDist = obj, d end
						end
					end
				end
			end
		end
		state.flower, state.flowerAt = best, os.clock()
		return best
	end

	local function touchFlower(root, flower)
		if os.clock() - state.touchAt < 0.5 then return end
		state.touchAt = os.clock()
		local part = flower:IsA("BasePart") and flower or flower:FindFirstChildWhichIsA("BasePart", true)
		if part and type(firetouchinterest) == "function" then
			pcall(function()
				firetouchinterest(root, part, 0)
				task.wait(0.03)
				firetouchinterest(root, part, 1)
			end)
		end
		local prompt = flower:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			pcall(function() fireproximityprompt(prompt) end)
		end
	end

	local function handleRaceQuest(tier)
		if os.clock() - state.lastQuestCallAt < 3.5 then return false end
		state.lastQuestCallAt = os.clock()
		local npcName = (tier == 2) and "Alchemist" or "Wenlocktoad"
		local flag = (tier == 2) and "v2QuestAccepted" or "v3QuestAccepted"
		local q = RACE_CONFIG.QUEST
		local ok, status = invokeComm({ npcName, q.Query })
		if not ok then return false end

		if status == q.CanAccept then
			local sent = invokeComm({ npcName, q.Accept })
			state[flag] = sent == true
			if tier == 3 then state.v3Progress = sent and "đã nhận nhiệm vụ V3" or "chờ nhận V3" end
			return sent == true
		elseif status == q.Active then
			state[flag] = true
			if tier == 3 then state.v3Progress = "đang làm nhiệm vụ V3" end
			return true
		elseif status == q.Ready then
			local submitted = invokeComm({ npcName, q.Submit })
			if submitted then
				state[flag] = false
				state.serverVersion = math.max(state.serverVersion, tier)
				if tier == 3 then state.v3Progress = "đã nộp nhiệm vụ V3" end
			end
			return submitted == true
		elseif status == q.Done then
			state.serverVersion = math.max(state.serverVersion, tier)
			if tier == 3 then state.v3Progress = "hoàn tất V3" end
			return true
		end
		return false
	end

	local function interactNpc(names, root, tier)
		local npc = findNpcObject(names, root.Position)
		if not npc then return false, "không thấy NPC" end
		state.npc = npc
		if not farm.hover(root, npc:GetPivot() * CFrame.new(0, 3.5, 0)) then
			state.stageEnteredAt = os.clock()
			setStatus(string.format("Race V%d: đang bay tới %s", tier, npc.Name))
			return nil
		end
		if os.clock() - state.lastInteractAt < 2.2 then return nil end
		state.lastInteractAt = os.clock()

		handleRaceQuest(tier)

		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			local ok = pcall(function() fireproximityprompt(prompt) end)
			if ok then return true end
		end
		local click = npc:FindFirstChildWhichIsA("ClickDetector", true)
		if click and type(fireclickdetector) == "function" then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then return true end
		end
		if (root.Position - npc:GetPivot().Position).Magnitude <= 14 then
			return true
		end
		return false, "không tương tác được NPC"
	end

	local function setStage(nextStage)
		state.stage = nextStage
		state.stageEnteredAt = os.clock()
		if nextStage == STATES.VERIFY_V2 or nextStage == STATES.VERIFY_V3 then
			state.verifyStartedAt = os.clock()
			local _, v = detectRaceAndVersion()
			state.verifyBaselineVer = math.max(state.version, v)
		end
	end

	local function recoverStage(reason, returnStage)
		local key = tostring(returnStage or state.stage)
		local count = (state.retries[key] or 0) + 1
		state.retries[key] = count
		state.lastError = tostring(reason or "lỗi không xác định")
		state.returnStage = returnStage or STATES.CHECK_RACE

		if count > MAX_RETRY_PER_STAGE then
			setStatus(string.format("Race: dừng sau %d lần thử (%s)", MAX_RETRY_PER_STAGE, state.lastError))
			state.mode = nil
			state.token += 1
			if ui and ui.setToggleState then ui.setToggleState("Race", false, true) end
			return
		end

		state.retryAfter = os.clock() + math.min(20, 3 * count)
		setStage(STATES.RECOVERY)
	end

	local function resetOnRespawn(char)
		state.lastChar = char
		state.respawnUntil = os.clock() + 2
		state.npc = nil
		state.flower = nil
		table.clear(state.npcCache)
		if farm and farm.leaveCombat then farm.leaveCombat() end
	end

	local function stepUpgradeRace(root)
		local now = os.clock()
		if player.Character and player.Character ~= state.lastChar then
			resetOnRespawn(player.Character)
			setStatus("Race: chờ hồi sinh ổn định...")
			return
		end
		if now < state.respawnUntil then
			setStatus("Race: đang hồi sinh...")
			return
		end

		if now - state.stageEnteredAt > 120 and state.stage ~= STATES.COMPLETE then
			if state.v2QuestAccepted or state.v3QuestAccepted then
				state.stageEnteredAt = now
			else
				recoverStage("timeout " .. state.stage, STATES.CHECK_RACE)
				return
			end
		end

		if state.stage == STATES.CHECK_RACE then
			local raceName, ver = detectRaceAndVersion()
			if not raceName or not isSupportedSixRace(raceName) then
				recoverStage("không nhận diện được 1 trong 6 tộc", STATES.CHECK_RACE)
				return
			end
			state.raceName = raceName
			state.version = ver
			setStage(STATES.DETECT_VERSION)

		elseif state.stage == STATES.DETECT_VERSION then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			state.version = ver

			if ver >= 3 then
				state.v2Verified = true
				state.v3Verified = true
				setStage(STATES.COMPLETE)
			elseif ver == 2 then
				state.v2Verified = true
				setStage(STATES.CHECK_V3_REQ)
			else
				state.v2Verified = false
				setStage(STATES.CHECK_V2_REQ)
			end

		elseif state.stage == STATES.CHECK_V2_REQ then
			local _, ver = detectRaceAndVersion()
			if ver >= 2 then
				state.version = ver
				state.v2Verified = true
				setStage(STATES.CHECK_V3_REQ)
				return
			end
			if getBeli() < RACE_CONFIG.V2_COST_BELI then
				setStatus(string.format("Race V2 (%s): thiếu Beli (<500k)", tostring(state.raceName)))
				return
			end
			state.retries[STATES.CHECK_V2_REQ] = 0
			setStage(STATES.UPGRADE_V2)

		elseif state.stage == STATES.UPGRADE_V2 then
			local missing = updateV2Progress()
			if state.v2QuestAccepted and #missing > 0 then
				local flower = findFlower(root, missing)
				if flower then
					farm.leaveCombat()
					if farm.hover(root, flower:GetPivot() * CFrame.new(0, 1.5, 0)) then
						touchFlower(root, flower)
					end
					setStatus(string.format("Race V2 (%s): nhặt hoa (%s)", tostring(state.raceName), state.v2Progress))
					return
				end
				farm.hover(root, CFrame.new(root.Position + Vector3.new(0, 60, 0)))
				setStatus(string.format("Race V2 (%s): chờ hoa (%s)", tostring(state.raceName), state.v2Progress))
				return
			end

			local ok, err = interactNpc(RACE_CONFIG.V2_NPC, root, 2)
			if ok then
				setStage(STATES.VERIFY_V2)
			elseif ok == false then
				recoverStage(err, STATES.CHECK_V2_REQ)
			end

		elseif state.stage == STATES.VERIFY_V2 then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			state.version = ver
			if ver >= 2 then
				state.v2Verified = true
				state.retries[STATES.UPGRADE_V2] = 0
				setStage(STATES.CHECK_V3_REQ)
			elseif now - state.verifyStartedAt >= 10 then
				setStatus(string.format("Race V2 (%s): chưa xác minh được V2", tostring(state.raceName)))
				recoverStage("xác minh V2 thất bại", STATES.UPGRADE_V2)
			else
				setStatus(string.format("Race V2 (%s): đang xác minh V2...", tostring(state.raceName)))
			end

		elseif state.stage == STATES.CHECK_V3_REQ then
			local _, ver = detectRaceAndVersion()
			if ver < 2 then
				state.v2Verified = false
				setStage(STATES.CHECK_V2_REQ)
				return
			end
			if ver >= 3 then
				state.v3Verified = true
				setStage(STATES.COMPLETE)
				return
			end
			if getBeli() < RACE_CONFIG.V3_COST_BELI then
				setStatus(string.format("Race V3 (%s): thiếu Beli (<2M)", tostring(state.raceName)))
				return
			end
			state.retries[STATES.CHECK_V3_REQ] = 0
			setStage(STATES.UPGRADE_V3)

		elseif state.stage == STATES.UPGRADE_V3 then
			if not state.v2Verified then
				setStage(STATES.DETECT_VERSION)
				return
			end
			local ok, err = interactNpc(RACE_CONFIG.V3_NPC, root, 3)
			if ok then
				setStage(STATES.VERIFY_V3)
			elseif ok == false then
				recoverStage(err, STATES.CHECK_V3_REQ)
			end

		elseif state.stage == STATES.VERIFY_V3 then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			state.version = ver
			if ver >= 3 then
				state.v3Verified = true
				state.retries[STATES.UPGRADE_V3] = 0
				setStage(STATES.COMPLETE)
			elseif now - state.verifyStartedAt >= 10 then
				setStatus(string.format("Race V3 (%s): %s", tostring(state.raceName), state.v3Progress))
				recoverStage("xác minh V3 thất bại", STATES.UPGRADE_V3)
			else
				setStatus(string.format("Race V3 (%s): đang xác minh V3...", tostring(state.raceName)))
			end

		elseif state.stage == STATES.RECOVERY then
			local left = math.max(0, math.ceil(state.retryAfter - now))
			setStatus(string.format("Race: %s (%ds)", tostring(state.lastError), left))
			if now >= state.retryAfter then
				state.lastInteractAt = 0
				setStage(state.returnStage)
			end

		elseif state.stage == STATES.COMPLETE then
			local raceName, ver = detectRaceAndVersion()
			state.raceName = raceName or state.raceName
			state.version = math.max(ver, 3)
			setStatus(string.format("Race COMPLETE: %s V%d", tostring(state.raceName), state.version))
		end
	end

	local function stepGetRace(root, myToken)
		if myToken ~= state.token or state.mode ~= "GetRace" then return end
		if player.Character and player.Character ~= state.lastChar then
			resetOnRespawn(player.Character)
			setStatus("GetRace: chờ hồi sinh...")
			return
		end
		if os.clock() < state.respawnUntil then return end

		local target = V.getTarget
		if not GET_RACE_TARGETS[target] then
			setStatus("GetRace: chỉ hỗ trợ Ghoul hoặc Cyborg")
			return
		end

		local currentRace = normalizeRace(select(1, detectRaceAndVersion()))
		if currentRace == target then
			if not state.ghoulNotified and target == "Ghoul" then
				state.ghoulNotified = true
				pcall(function()
					StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 })
				end)
			end
			state.getRaceVerified = true
			setStatus(string.format("GetRace COMPLETE: %s", target))
			return
		end

		if type(V.stepGetRace) == "function" then
			V.stepGetRace(root, myToken)
			setStatus(string.format("GetRace (%s): đang xử lý...", target))
			return
		end

		local now = os.clock()
		if now < state.getRaceNextAt then return end
		state.getRaceNextAt = now + 4
		state.getRaceTries += 1

		if state.getRaceTries > MAX_RETRY_PER_STAGE * 2 then
			setStatus(string.format("GetRace (%s): đạt giới hạn thử lại", target))
			return
		end

		local seq = RACE_CONFIG.GET_REMOTES[target]
		if seq then
			for _, args in ipairs(seq) do
				invokeComm(args)
			end
		end
		setStatus(string.format("GetRace (%s): thử lần %d", target, state.getRaceTries))
	end

	local function stopRace()
		state.token += 1
		state.mode = nil
		if farm and farm.leaveCombat then farm.leaveCombat() end
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		for part in pairs(changedParts) do
			if part and part.Parent then part.CanCollide = true end
		end
		table.clear(changedParts)
		setStatus("")
	end

	local function startRace(mode)
		stopRace()
		state.mode = mode
		local myToken = state.token
		state.lastChar = player.Character
		state.respawnUntil = 0
		state.getRaceTries = 0
		state.getRaceNextAt = 0
		state.getRaceVerified = false
		state.ghoulNotified = false
		table.clear(state.retries)
		table.clear(state.npcCache)
		state.npc, state.flower, state.flowerAt, state.touchAt = nil, nil, 0, 0
		state.v2QuestAccepted, state.v3QuestAccepted = false, false
		state.v2Verified, state.v3Verified = false, false
		state.lastQuestCallAt, state.verifyStartedAt = 0, 0
		state.serverVersion = 1
		setStage(STATES.CHECK_RACE)

		noclipConn = RunService.Stepped:Connect(function()
			if state.token ~= myToken or not state.mode then return end
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then
					changedParts[p] = true
					p.CanCollide = false
				end
			end
		end)

		task.spawn(function()
			while state.mode == mode and state.token == myToken and gui.Parent do
				local ok, err = pcall(function()
					local char, _, root = farm.getParts()
					if not char or not root then
						setStatus(mode .. ": chờ hồi sinh")
						return
					end
					if mode == "Race" then
						stepUpgradeRace(root)
					elseif mode == "GetRace" then
						stepGetRace(root, myToken)
					end
				end)
				if not ok then
					warn("[OTF][Race] " .. tostring(err))
				end
				task.wait(0.12)
			end
		end)
	end

	local function setModeEnabled(mode, on)
		if on then
			if state.mode == mode then return end
			echoGuard = true
			if farm and farm.setMode then farm.setMode(nil, true) end
			echoGuard = false
			startRace(mode)
			if ui and ui.setToggleState then
				ui.setToggleState("Race", mode == "Race", true)
				ui.setToggleState("GetRace", mode == "GetRace", true)
			end
		elseif not echoGuard then
			if state.mode == mode then stopRace() end
		end
	end

	-- Giữ nguyên các control hiện có trên tab Race
	ui.createCycle(page, "Target Race", { "Ghoul", "Cyborg" }, 2, function(name)
		if not GET_RACE_TARGETS[name] then name = "Ghoul" end
		V.getTarget, V.buyAt, V.lastReply, V.tries, V.fails = name, nil, nil, 0, 0
		state.getRaceTries = 0
		state.getRaceVerified = false
		state.ghoulNotified = false
	end)
	ui.createToggle(page, "GetRace", MODE_LABEL.GetRace or "Get Race", 3, function(on) setModeEnabled("GetRace", on) end)
	ui.createToggle(page, "Race", MODE_LABEL.Race or "Auto Race V2-V3", 4, function(on) setModeEnabled("Race", on) end)

	ctx.farmRace = {
		setEnabled = function(on) if not on then stopRace() end end,
		isEnabled = function() return state.mode ~= nil end,
		getMode = function() return state.mode end,
		getState = function() return state.stage, state.raceName, state.version end,
		callback = function(mode) return function(on) setModeEnabled(mode, on) end end,
	}

	if type(ctx.registerExternalLock) == "function" then
		pcall(ctx.registerExternalLock, RACE_LOCK_KEY, function()
			if state.mode then stopRace() end
		end)
	end

	gui.Destroying:Connect(function()
		if state.mode then stopRace() end
	end)

	task.spawn(function()
		while gui.Parent do
			local rName = normalizeRace(select(1, detectRaceAndVersion()))
			current.Text = "Race: " .. (rName or (V.raceName and V.raceName()) or "?")
			task.wait(2)
		end
	end)
end
