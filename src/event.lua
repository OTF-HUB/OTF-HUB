return function(ctx)
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm

	-- Giữ nguyên tab Event và toggle Auto Christmas Chimney; không thêm chức năng/UI phụ
	local page = ctx.pages["Event"] or ui.createTab("🎉", "Event")

	local STATES = {
		IDLE = "IDLE",
		SCAN_NPC = "SCAN_NPC",
		SCAN_CHIMNEY = "SCAN_CHIMNEY",
		SELECT_CHIMNEY = "SELECT_CHIMNEY",
		MOVE_TO_CHIMNEY = "MOVE_TO_CHIMNEY",
		VERIFY_POSITION = "VERIFY_POSITION",
		EXECUTE_QUEST = "EXECUTE_QUEST",
		VERIFY_RESULT = "VERIFY_RESULT",
		SKIP_UNAVAILABLE = "SKIP_UNAVAILABLE",
		FIND_NEXT_CHIMNEY = "FIND_NEXT_CHIMNEY",
		RECOVERY = "RECOVERY",
		COMPLETE = "COMPLETE",
		WAIT_AND_RESCAN = "WAIT_AND_RESCAN",
	}

	local ROOM_STATES = {
		ENTER_CHIMNEY = "ENTER_CHIMNEY",
		VERIFY_INSIDE = "VERIFY_INSIDE",
		SCAN_ROOM_NPC = "SCAN_ROOM_NPC",
		WAIT = "WAIT",
		RESCAN_ROOM_NPC = "RESCAN_ROOM_NPC",
		SELECT_QUEST_NPC = "SELECT_QUEST_NPC",
		MOVE_TO_NPC = "MOVE_TO_NPC",
		VERIFY_DISTANCE = "VERIFY_DISTANCE",
		INTERACT_NPC = "INTERACT_NPC",
		VERIFY_QUEST_ACCEPTED = "VERIFY_QUEST_ACCEPTED",
		CONTINUE_QUEST = "CONTINUE_QUEST",
		RECOVERY = "RECOVERY",
	}

	local CHIMNEY_STATUS = {
		AVAILABLE = "AVAILABLE",
		SELECTED = "SELECTED",
		MOVING = "MOVING",
		EXECUTING = "EXECUTING",
		COMPLETED = "COMPLETED",
		UNAVAILABLE = "UNAVAILABLE",
		FAILED = "FAILED",
	}

	local NPC_KEYWORDS = { "santa", "elf", "christmas", "holiday", "north pole", "northpole", "quest", "npc" }
	local EXCLUDE_KEYWORDS = { "pillow", "bed", "chair", "table", "prop", "decor", "sock", "stocking", "tree" }
	local CHIMNEY_KEYWORDS = { "chimney" }
	local UNAVAILABLE_PHRASES = {
		"không có ai ở nhà",
		"thử ống khói khác",
		"no one is home",
		"try another chimney",
		"occupied",
		"unavailable",
	}

	local config = type(ctx.chimneyConfig) == "table" and ctx.chimneyConfig or {}
	local npcConfigMap = type(config.npcs) == "table" and config.npcs or {}
	local chimneyConfigMap = type(config.chimneys) == "table" and config.chimneys or {}

	local manager = {
		enabled = false,
		state = STATES.IDLE,
		roomState = ROOM_STATES.ENTER_CHIMNEY,
		stateEnteredAt = 0,
		token = 0,
		activeTween = nil,
		noclipConn = nil,
		uiWatchConns = {},

		npcs = {},
		chimneys = {},
		cycleId = 0,

		currentNpc = nil,
		currentNpcHandler = nil,
		currentChimney = nil,
		currentChimneyHandler = nil,

		lastError = nil,
		lastUnavailableAt = 0,
		lastUnavailableText = nil,
		nextStateAfterRecovery = STATES.FIND_NEXT_CHIMNEY,
		failedMovePositions = {},

		npcStates = {},
		chimneyStates = {},
		npcHandlers = {},
		chimneyHandlers = {},
	}

	local statusLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = "Auto Christmas Chimney: IDLE",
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
			statusLabel.Text = "Auto Christmas Chimney: " .. tostring(text)
		end
	end

	local function transitionTo(nextState)
		manager.state = nextState
		manager.stateEnteredAt = os.clock()
	end

	local function normalizeText(text)
		return string.lower(tostring(text or ""))
	end

	local function matchesUnavailablePhrase(text)
		local lower = normalizeText(text)
		for _, phrase in ipairs(UNAVAILABLE_PHRASES) do
			if string.find(lower, phrase, 1, true) ~= nil then
				return true
			end
		end
		return false
	end

	local function recordUnavailableText(text)
		if type(text) == "string" and matchesUnavailablePhrase(text) then
			manager.lastUnavailableAt = os.clock()
			manager.lastUnavailableText = text
		end
	end

	local function clearUiWatchers()
		for _, conn in ipairs(manager.uiWatchConns) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(manager.uiWatchConns)
	end

	local function hookTextInstance(inst)
		if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
			recordUnavailableText(inst.Text)
			local conn = inst:GetPropertyChangedSignal("Text"):Connect(function()
				if manager.enabled then
					recordUnavailableText(inst.Text)
				end
			end)
			table.insert(manager.uiWatchConns, conn)
		end
	end

	local function attachUnavailableWatcher()
		clearUiWatchers()
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		if not playerGui then return end

		for _, desc in ipairs(playerGui:GetDescendants()) do
			hookTextInstance(desc)
		end

		local addConn = playerGui.DescendantAdded:Connect(function(desc)
			if not manager.enabled then return end
			hookTextInstance(desc)
			if desc:IsA("TextLabel") or desc:IsA("TextButton") or desc:IsA("TextBox") then
				task.defer(function()
					if manager.enabled then
						recordUnavailableText(desc.Text)
					end
				end)
			end
		end)
		table.insert(manager.uiWatchConns, addConn)
	end

	local function getStateRecord(map, key, isChimney)
		local rec = map[key]
		if not rec then
			rec = {
				status = isChimney and CHIMNEY_STATUS.AVAILABLE or "IDLE",
				accepted = false,
				completed = false,
				lastCycleId = 0,
				attempts = 0,
				cooldownUntil = 0,
				retryAfter = 0,
				lastSignature = "",
				lastError = nil,
			}
			map[key] = rec
		end
		return rec
	end

	local function cancelMovement()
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

	local function getCharacterParts()
		local char = player.Character
		if not char then return nil, nil end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if not hum or hum.Health <= 0 or not root then return nil, nil end
		return hum, root
	end

	local function containsAny(text, keywords)
		local lower = normalizeText(text)
		for _, kw in ipairs(keywords) do
			if string.find(lower, kw, 1, true) ~= nil then
				return true
			end
		end
		return false
	end

	local function buildKey(obj)
		local ok, full = pcall(function() return obj:GetFullName() end)
		return ok and full or tostring(obj.Name)
	end

	local function coordKey(pos)
		return string.format("%d_%d_%d", math.floor(pos.X / 12), math.floor(pos.Y / 12), math.floor(pos.Z / 12))
	end

	local function resolveAnchorPart(obj)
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

	local function findPrompt(obj, part)
		if obj and obj:IsA("ProximityPrompt") then return obj end
		if obj then
			local p = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
			if p then return p end
		end
		if part then
			return part:FindFirstChildWhichIsA("ProximityPrompt", true)
		end
		return nil
	end

	local function findClickDetector(obj, part)
		if obj and obj:IsA("ClickDetector") then return obj end
		if obj then
			local c = obj:FindFirstChildWhichIsA("ClickDetector", true)
			if c then return c end
		end
		if part then
			return part:FindFirstChildWhichIsA("ClickDetector", true)
		end
		return nil
	end

	local function getPromptSignature(prompt)
		if not prompt or not prompt.Parent then return "" end
		return tostring(prompt.Enabled) .. "|" .. tostring(prompt.ActionText) .. "|" .. tostring(prompt.ObjectText)
	end

	local function triggerValidInteraction(entry)
		local prompt = findPrompt(entry.instance, entry.part)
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

		local click = findClickDetector(entry.instance, entry.part)
		if click and click.Parent and type(fireclickdetector) == "function" then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then return true, "click" end
		end

		return false, "no_valid_interaction"
	end

	local function moveToTarget(root, targetCFrame, token, timeoutSec, stopRadius)
		if not root or not root.Parent then return false, "missing_root" end
		local arriveRadius = stopRadius or 10
		local dist = (root.Position - targetCFrame.Position).Magnitude
		if dist <= math.min(8, arriveRadius) then
			root.CFrame = targetCFrame
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			return true, nil
		end

		if farm and type(farm.hover) == "function" then
			local ok = pcall(function() farm.hover(root, targetCFrame) end)
			if ok and root.Parent and (root.Position - targetCFrame.Position).Magnitude <= (arriveRadius + 4) then
				return true, nil
			end
		end

		local duration = math.clamp(dist / 220, 0.1, math.min(timeoutSec or 5.0, 6.0))
		cancelMovement()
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
				cancelMovement()
				return false, "root_lost"
			end
			if (root.Position - targetCFrame.Position).Magnitude <= arriveRadius then
				cancelMovement()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				return true, nil
			end
			task.wait(0.05)
		end

		cancelMovement()
		if root.Parent and (root.Position - targetCFrame.Position).Magnitude <= (arriveRadius + 5) then
			return true, nil
		end
		return false, "move_timeout"
	end

	local function getScanRoots()
		local roots = {}
		for _, folderName in ipairs({ "NPCs", "Map" }) do
			local f = workspace:FindFirstChild(folderName)
			if f then table.insert(roots, f) end
		end
		if #roots == 0 then table.insert(roots, workspace) end
		return roots
	end

	local function scanNpcs(originPos)
		local list = {}
		local seen = {}
		local roots = getScanRoots()

		local function walk(container, depth)
			if depth > 5 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local lower = normalizeText(obj.Name)
				local isHumanoidNpc = obj:IsA("Model") and (obj:FindFirstChildOfClass("Humanoid") ~= nil or obj:FindFirstChild("Head") ~= nil)
				local prompt = findPrompt(obj, nil)
				local click = findClickDetector(obj, nil)
				local label = obj.Name .. (prompt and (" " .. prompt.ObjectText .. " " .. prompt.ActionText) or "")

				if (isHumanoidNpc or prompt or click)
					and not containsAny(lower, EXCLUDE_KEYWORDS)
					and not containsAny(lower, CHIMNEY_KEYWORDS)
					and containsAny(label, NPC_KEYWORDS)
				then
					local part = resolveAnchorPart(obj)
					if part then
						local key = buildKey(obj)
						if not seen[key] then
							seen[key] = true
							table.insert(list, {
								key = key,
								name = obj.Name,
								instance = obj,
								part = part,
								dist = originPos and (part.Position - originPos).Magnitude or 0,
							})
						end
					end
				end

				if depth < 5 and (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("Configuration")) then
					walk(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(roots) do walk(r, 1) end
		table.sort(list, function(a, b) return a.dist < b.dist end)
		return list
	end

	local function scanRoomNpcs(originPos, maxRadius)
		local list = {}
		local seen = {}
		local radius = maxRadius or 95

		for _, desc in ipairs(workspace:GetDescendants()) do
			if desc:IsA("Model") and (desc:FindFirstChildOfClass("Humanoid") ~= nil or desc:FindFirstChild("Head") ~= nil) then
				if desc ~= player.Character then
					local lower = normalizeText(desc.Name)
					local prompt = findPrompt(desc, nil)
					local click = findClickDetector(desc, nil)
					if (prompt ~= nil or click ~= nil or containsAny(lower, NPC_KEYWORDS))
						and not containsAny(lower, EXCLUDE_KEYWORDS)
						and not containsAny(lower, CHIMNEY_KEYWORDS)
					then
						local part = resolveAnchorPart(desc)
						if part and part.Parent then
							local dist = (part.Position - originPos).Magnitude
							if dist <= radius then
								local key = buildKey(desc)
								if not seen[key] then
									seen[key] = true
									table.insert(list, {
										key = key,
										name = desc.Name,
										instance = desc,
										part = part,
										prompt = prompt,
										click = click,
										dist = dist,
									})
								end
							end
						end
					end
				end
			end
		end

		table.sort(list, function(a, b) return a.dist < b.dist end)
		return list
	end

	local function scanChimneys(originPos)
		local list = {}
		local seen = {}
		local roots = getScanRoots()

		local function walk(container, depth)
			if depth > 6 then return end
			for _, obj in ipairs(container:GetChildren()) do
				local prompt = findPrompt(obj, nil)
				local label = obj.Name .. (prompt and (" " .. prompt.ObjectText .. " " .. prompt.ActionText) or "")

				if containsAny(label, CHIMNEY_KEYWORDS) then
					local part = resolveAnchorPart(obj)
					if part then
						local key = buildKey(obj)
						if not seen[key] then
							seen[key] = true
							table.insert(list, {
								key = key,
								name = obj.Name,
								instance = obj,
								part = part,
								dist = originPos and (part.Position - originPos).Magnitude or 0,
							})
						end
					end
				end

				if depth < 6 and (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("Configuration")) then
					walk(obj, depth + 1)
				end
			end
		end

		for _, r in ipairs(roots) do walk(r, 1) end
		table.sort(list, function(a, b) return a.dist < b.dist end)
		return list
	end

	-- Giữ nguyên bộ xử lý riêng cho từng NPC
	local function getNpcHandler(npcEntry)
		local key = npcEntry.key
		if manager.npcHandlers[key] then
			return manager.npcHandlers[key]
		end

		local cfg = npcConfigMap[key] or npcConfigMap[npcEntry.name] or {}
		local cooldownSec = tonumber(cfg.cooldownSec) or 60
		local maxDistance = tonumber(cfg.maxDistance) or 20

		local handler = {
			checkQuest = function(entry, rec, now)
				if not entry.instance or not entry.instance.Parent or not entry.part or not entry.part.Parent then
					return false, "NPC không tồn tại"
				end
				if rec.completed and now < rec.cooldownUntil then
					return false, "NPC đã hoàn thành"
				end
				if now < rec.cooldownUntil then
					return false, "NPC đang chờ hồi"
				end
				if not findPrompt(entry.instance, entry.part) and not findClickDetector(entry.instance, entry.part) then
					return false, "NPC thiếu điểm tương tác"
				end
				return true, nil
			end,

			acceptQuest = function(root, entry, rec, token)
				local okMove, moveErr = moveToTarget(root, entry.part.CFrame * CFrame.new(0, 3, 4), token, 5.0)
				if not okMove then
					return false, moveErr or "Không tới được NPC"
				end
				if (root.Position - entry.part.Position).Magnitude > maxDistance then
					return false, "Ngoài tầm tương tác NPC"
				end

				local prompt = findPrompt(entry.instance, entry.part)
				rec.lastSignature = getPromptSignature(prompt)

				local okInteract, reason = triggerValidInteraction(entry)
				if not okInteract then
					return false, reason
				end

				task.wait(0.6)
				rec.accepted = true
				return true, nil
			end,

			onError = function(rec, errMsg)
				rec.attempts += 1
				rec.lastError = tostring(errMsg)
				rec.cooldownUntil = os.clock() + math.min(60, 6 * rec.attempts)
			end,
		}

		manager.npcHandlers[key] = handler
		return handler
	end

	-- Luồng xử lý bên trong phòng sau khi vào ống khói
	local function runRoomQuestFlow(root, chEntry, chRec, token, execStartedAt)
		local roomState = ROOM_STATES.ENTER_CHIMNEY
		local roomStartedAt = os.clock()
		local rescanCount = 0
		local maxRescans = 3
		local roomNpc = nil
		local roomNpcRec = nil
		local roomNpcHandler = nil
		local lastInteractAt = 0
		local roomTimeout = 35

		while manager.enabled and token == manager.token and gui.Parent do
			local hum, curRoot = getCharacterParts()
			if not hum or not curRoot then
				return "FAILED", "Mất nhân vật khi ở trong phòng"
			end
			root = curRoot

			if manager.lastUnavailableAt >= execStartedAt then
				return "UNAVAILABLE", manager.lastUnavailableText or "Giờ không có ai ở nhà, thử ống khói khác xem!"
			end

			if (os.clock() - roomStartedAt) > roomTimeout then
				return "NO_CONFIRM", "Timeout xử lý NPC trong phòng"
			end

			if roomState == ROOM_STATES.ENTER_CHIMNEY then
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (" .. roomState .. ")")
				local promptBefore = findPrompt(chEntry.instance, chEntry.part)
				chRec.lastSignature = getPromptSignature(promptBefore)
				local okInteract, reason = triggerValidInteraction(chEntry)
				if not okInteract then
					return "FAILED", reason
				end
				lastInteractAt = os.clock()
				roomState = ROOM_STATES.VERIFY_INSIDE

			elseif roomState == ROOM_STATES.VERIFY_INSIDE then
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (" .. roomState .. ")")
				local deadline = os.clock() + 2.5
				local insideOk = false
				while manager.enabled and token == manager.token and os.clock() < deadline do
					if manager.lastUnavailableAt >= execStartedAt then
						return "UNAVAILABLE", manager.lastUnavailableText or "Giờ không có ai ở nhà, thử ống khói khác xem!"
					end
					local _, r = getCharacterParts()
					if r then
						local distFromChimney = chEntry.part and chEntry.part.Parent and (r.Position - chEntry.part.Position).Magnitude or 999
						local roomFound = scanRoomNpcs(r.Position, 95)
						if distFromChimney >= 10 or #roomFound > 0 then
							insideOk = true
							break
						end
					end
					task.wait(0.25)
				end
				if insideOk then
					roomState = ROOM_STATES.SCAN_ROOM_NPC
				else
					roomState = ROOM_STATES.WAIT
				end

			elseif roomState == ROOM_STATES.SCAN_ROOM_NPC then
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (" .. roomState .. ")")
				local found = scanRoomNpcs(root.Position, 110)
				if #found > 0 then
					manager.npcs = found
					roomState = ROOM_STATES.SELECT_QUEST_NPC
				else
					roomState = ROOM_STATES.WAIT
				end

			elseif roomState == ROOM_STATES.WAIT then
				if rescanCount >= maxRescans then
					return "NO_CONFIRM", "Không tìm thấy NPC trong phòng sau khi quét lại"
				end
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (WAIT " .. tostring(rescanCount + 1) .. ")")
				task.wait(1.0)
				roomState = ROOM_STATES.RESCAN_ROOM_NPC

			elseif roomState == ROOM_STATES.RESCAN_ROOM_NPC then
				rescanCount += 1
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (" .. roomState .. ")")
				local found = scanRoomNpcs(root.Position, 130)
				if #found > 0 then
					manager.npcs = found
					roomState = ROOM_STATES.SELECT_QUEST_NPC
				else
					roomState = ROOM_STATES.WAIT
				end

			elseif roomState == ROOM_STATES.SELECT_QUEST_NPC then
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " (" .. roomState .. ")")
				local now = os.clock()
				local picked = nil
				for _, entry in ipairs(manager.npcs) do
					local rec = getStateRecord(manager.npcStates, entry.key, false)
					local handler = getNpcHandler(entry)
					local okCond = handler.checkQuest(entry, rec, now)
					if okCond and not rec.accepted then
						picked = entry
						roomNpcRec = rec
						roomNpcHandler = handler
						break
					end
				end

				if not picked then
					if rescanCount < maxRescans then
						roomState = ROOM_STATES.WAIT
					else
						return "NO_CONFIRM", "Không có NPC nhiệm vụ khả dụng trong phòng"
					end
				else
					roomNpc = picked
					manager.currentNpc = picked
					manager.currentNpcHandler = roomNpcHandler
					roomState = ROOM_STATES.MOVE_TO_NPC
				end

			elseif roomState == ROOM_STATES.MOVE_TO_NPC then
				if not roomNpc or not roomNpc.instance or not roomNpc.instance.Parent or not roomNpc.part or not roomNpc.part.Parent then
					roomState = ROOM_STATES.RECOVERY
					continue
				end
				setStatus("EXECUTE_QUEST: " .. chEntry.name .. " -> " .. roomNpc.name)
				local goal = roomNpc.part.CFrame * CFrame.new(0, 2.5, 3.5)
				local okMove, moveErr = moveToTarget(root, goal, token, 4.5, 11)
				if not manager.enabled or token ~= manager.token then
					return "FAILED", "cancelled"
				end
				if okMove then
					roomState = ROOM_STATES.VERIFY_DISTANCE
				else
					manager.lastError = moveErr or "Di chuyển tới NPC thất bại"
					roomState = ROOM_STATES.RECOVERY
				end

			elseif roomState == ROOM_STATES.VERIFY_DISTANCE then
				if not roomNpc or not roomNpc.instance or not roomNpc.instance.Parent or not roomNpc.part or not roomNpc.part.Parent then
					roomState = ROOM_STATES.SCAN_ROOM_NPC
					continue
				end
				setStatus("EXECUTE_QUEST: VERIFY_DISTANCE " .. roomNpc.name)
				local dist = (root.Position - roomNpc.part.Position).Magnitude
				if dist <= 16 then
					roomState = ROOM_STATES.INTERACT_NPC
				else
					roomState = ROOM_STATES.MOVE_TO_NPC
				end

			elseif roomState == ROOM_STATES.INTERACT_NPC then
				if not roomNpc or not roomNpc.instance or not roomNpc.instance.Parent or not roomNpc.part or not roomNpc.part.Parent then
					roomState = ROOM_STATES.SCAN_ROOM_NPC
					continue
				end
				setStatus("EXECUTE_QUEST: INTERACT_NPC " .. roomNpc.name)
				local prompt = findPrompt(roomNpc.instance, roomNpc.part)
				roomNpcRec.lastSignature = getPromptSignature(prompt)
				local okInteract, reason = triggerValidInteraction(roomNpc)
				if not okInteract then
					if roomNpcHandler and roomNpcRec then
						roomNpcHandler.onError(roomNpcRec, reason)
					end
					manager.lastError = reason
					roomState = ROOM_STATES.RECOVERY
				else
					lastInteractAt = os.clock()
					roomState = ROOM_STATES.VERIFY_QUEST_ACCEPTED
				end

			elseif roomState == ROOM_STATES.VERIFY_QUEST_ACCEPTED then
				setStatus("EXECUTE_QUEST: VERIFY_QUEST_ACCEPTED " .. (roomNpc and roomNpc.name or ""))
				local deadline = os.clock() + 2.0
				local accepted = false
				while manager.enabled and token == manager.token and os.clock() < deadline do
					if manager.lastUnavailableAt >= execStartedAt then
						return "UNAVAILABLE", manager.lastUnavailableText or "Giờ không có ai ở nhà, thử ống khói khác xem!"
					end
					if roomNpc and roomNpc.instance and roomNpc.instance.Parent then
						local promptAfter = findPrompt(roomNpc.instance, roomNpc.part)
						local sigAfter = getPromptSignature(promptAfter)
						if roomNpcRec.lastSignature ~= "" and sigAfter ~= roomNpcRec.lastSignature then
							accepted = true
							break
						end
						if promptAfter ~= nil and not promptAfter.Enabled then
							accepted = true
							break
						end
					end
					task.wait(0.25)
				end

				if accepted then
					roomNpcRec.accepted = true
					roomNpcRec.attempts = 0
					roomNpcRec.lastError = nil
					roomState = ROOM_STATES.CONTINUE_QUEST
				else
					if roomNpcRec then
						roomNpcRec.attempts += 1
						if roomNpcRec.attempts >= 2 then
							roomNpcHandler.onError(roomNpcRec, "Chưa xác nhận nhận nhiệm vụ")
							return "NO_CONFIRM", "Không xác nhận được phản hồi nhận nhiệm vụ từ NPC"
						end
					end
					roomState = ROOM_STATES.INTERACT_NPC
				end

			elseif roomState == ROOM_STATES.CONTINUE_QUEST then
				setStatus("EXECUTE_QUEST: CONTINUE_QUEST " .. (roomNpc and roomNpc.name or chEntry.name))
				return "COMPLETED", nil

			elseif roomState == ROOM_STATES.RECOVERY then
				setStatus("EXECUTE_QUEST: RECOVERY (" .. tostring(manager.lastError or "kiểm tra phòng") .. ")")
				cancelMovement()
				task.wait(0.8)
				local refreshed = scanRoomNpcs(root.Position, 130)
				if #refreshed > 0 then
					manager.npcs = refreshed
					roomState = ROOM_STATES.SELECT_QUEST_NPC
				elseif rescanCount < maxRescans then
					roomState = ROOM_STATES.WAIT
				else
					return "NO_CONFIRM", manager.lastError or "Không thể tiếp cận NPC trong phòng"
				end
			end
		end

		return "FAILED", "cancelled"
	end

	-- Giữ nguyên bộ xử lý riêng cho từng ống khói
	local function getChimneyHandler(chEntry)
		local key = chEntry.key
		if manager.chimneyHandlers[key] then
			return manager.chimneyHandlers[key]
		end

		local cfg = chimneyConfigMap[key] or chimneyConfigMap[chEntry.name] or {}
		local reachRadius = tonumber(cfg.reachRadius) or 18
		local completedCooldownSec = tonumber(cfg.completedCooldownSec) or 600
		local unavailableCooldownSec = tonumber(cfg.unavailableCooldownSec) or 90

		local handler = {
			canSelect = function(entry, rec, now)
				if not entry.instance or not entry.instance.Parent or not entry.part or not entry.part.Parent then
					return false, "missing"
				end
				if rec.lastCycleId == manager.cycleId then
					if rec.status == CHIMNEY_STATUS.COMPLETED or rec.status == CHIMNEY_STATUS.UNAVAILABLE then
						return false, "cycle_locked"
					end
				end
				if rec.status == CHIMNEY_STATUS.COMPLETED and now < rec.cooldownUntil then
					return false, "completed_cooldown"
				end
				if rec.status == CHIMNEY_STATUS.UNAVAILABLE and now < rec.retryAfter then
					return false, "unavailable_cooldown"
				end
				if now < rec.retryAfter then
					return false, "retry_cooldown"
				end
				local cKey = coordKey(entry.part.Position)
				local blockedUntil = manager.failedMovePositions[cKey]
				if blockedUntil and now < blockedUntil then
					return false, "position_blocked"
				end
				return true, nil
			end,

			getApproachCFrame = function(entry)
				return entry.part.CFrame * CFrame.new(0, 7, 0)
			end,

			verifyPosition = function(root, entry)
				if not root or not root.Parent or not entry.part or not entry.part.Parent then
					return false, "Mất mục tiêu hoặc nhân vật"
				end
				local dist = (root.Position - entry.part.Position).Magnitude
				if dist > reachRadius then
					return false, string.format("Ngoài tầm (%.1f)", dist)
				end
				return true, nil
			end,

			execute = function(root, entry, rec, token, execStartedAt)
				local okPos, posErr = handler.verifyPosition(root, entry)
				if not okPos then
					return "FAILED", posErr
				end
				if not manager.enabled or token ~= manager.token then
					return "FAILED", "cancelled"
				end

				manager.lastUnavailableAt = 0
				manager.lastUnavailableText = nil

				return runRoomQuestFlow(root, entry, rec, token, execStartedAt)
			end,

			verifyResult = function(root, entry, rec, execStartedAt)
				if manager.lastUnavailableAt >= execStartedAt then
					return "UNAVAILABLE", manager.lastUnavailableText or "Giờ không có ai ở nhà, thử ống khói khác xem!"
				end
				if rec.status == CHIMNEY_STATUS.COMPLETED then
					return "COMPLETED", nil
				end
				if root and root.Parent and entry.part and entry.part.Parent then
					return "NO_CONFIRM", "Không có phản hồi xác nhận hoàn thành"
				end
				return "FAILED", "Mất mục tiêu khi xác minh"
			end,

			markCompleted = function(rec)
				local now = os.clock()
				rec.status = CHIMNEY_STATUS.COMPLETED
				rec.completed = true
				rec.lastCycleId = manager.cycleId
				rec.attempts = 0
				rec.lastError = nil
				rec.cooldownUntil = now + completedCooldownSec
				rec.retryAfter = now + completedCooldownSec
			end,

			markUnavailable = function(entry, rec, reason)
				local now = os.clock()
				rec.status = CHIMNEY_STATUS.UNAVAILABLE
				rec.completed = false
				rec.lastCycleId = manager.cycleId
				rec.attempts += 1
				rec.lastError = tostring(reason)
				rec.retryAfter = now + math.min(300, unavailableCooldownSec * math.min(3, rec.attempts))
			end,

			markFailed = function(entry, rec, reason, blockPos)
				local now = os.clock()
				rec.status = CHIMNEY_STATUS.FAILED
				rec.lastCycleId = manager.cycleId
				rec.attempts += 1
				rec.lastError = tostring(reason)
				rec.retryAfter = now + math.min(180, 15 * rec.attempts)
				if blockPos and entry.part and entry.part.Parent then
					manager.failedMovePositions[coordKey(entry.part.Position)] = now + 45
				end
			end,
		}

		manager.chimneyHandlers[key] = handler
		return handler
	end

	local function stopToIdle()
		manager.enabled = false
		manager.token += 1
		manager.state = STATES.IDLE
		manager.stateEnteredAt = os.clock()
		manager.currentNpc = nil
		manager.currentNpcHandler = nil
		manager.currentChimney = nil
		manager.currentChimneyHandler = nil
		manager.lastError = nil
		cancelMovement()
		setNoclip(false)
		clearUiWatchers()
	end

	local function enterRecovery(reason, nextState, blockCurrentChimneyPos)
		cancelMovement()
		manager.lastError = tostring(reason or "Lỗi tạm thời")
		manager.nextStateAfterRecovery = nextState or STATES.FIND_NEXT_CHIMNEY

		if manager.currentChimney and manager.currentChimneyHandler then
			local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
			manager.currentChimneyHandler.markFailed(manager.currentChimney, rec, manager.lastError, blockCurrentChimneyPos)
		end

		transitionTo(STATES.RECOVERY)
	end

	local function selectNextAvailableChimney(now)
		for _, entry in ipairs(manager.chimneys) do
			local rec = getStateRecord(manager.chimneyStates, entry.key, true)
			local handler = getChimneyHandler(entry)
			local ok = handler.canSelect(entry, rec, now)
			if ok then
				rec.status = CHIMNEY_STATUS.SELECTED
				rec.lastCycleId = manager.cycleId
				manager.currentChimney = entry
				manager.currentChimneyHandler = handler
				return true
			end
		end
		manager.currentChimney = nil
		manager.currentChimneyHandler = nil
		return false
	end

	local function runStateMachine(token)
		manager.cycleId += 1
		transitionTo(STATES.SCAN_NPC)
		local execStartedAt = 0

		while manager.enabled and token == manager.token and gui.Parent do
			local hum, root = getCharacterParts()
			if not hum or not root then
				setStatus("RECOVERY (chờ nhân vật)")
				cancelMovement()
				task.wait(1.0)
				continue
			end

			local now = os.clock()
			local stateElapsed = now - manager.stateEnteredAt

			if stateElapsed > 45 and manager.state ~= STATES.WAIT_AND_RESCAN then
				enterRecovery("Timeout trạng thái " .. manager.state, STATES.WAIT_AND_RESCAN, false)
				continue
			end

			if manager.state == STATES.SCAN_NPC then
				setStatus("SCAN_NPC")
				manager.npcs = scanNpcs(root.Position)
				transitionTo(STATES.SCAN_CHIMNEY)

			elseif manager.state == STATES.SCAN_CHIMNEY then
				setStatus("SCAN_CHIMNEY")
				manager.cycleId += 1
				manager.chimneys = scanChimneys(root.Position)
				transitionTo(STATES.SELECT_CHIMNEY)

			elseif manager.state == STATES.SELECT_CHIMNEY then
				setStatus("SELECT_CHIMNEY")
				if selectNextAvailableChimney(now) then
					transitionTo(STATES.MOVE_TO_CHIMNEY)
				else
					transitionTo(STATES.WAIT_AND_RESCAN)
				end

			elseif manager.state == STATES.MOVE_TO_CHIMNEY then
				if not manager.currentChimney or not manager.currentChimneyHandler then
					transitionTo(STATES.FIND_NEXT_CHIMNEY)
					continue
				end
				local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
				rec.status = CHIMNEY_STATUS.MOVING
				setStatus("MOVE_TO_CHIMNEY: " .. manager.currentChimney.name)

				local goal = manager.currentChimneyHandler.getApproachCFrame(manager.currentChimney)
				local okMove, moveErr = moveToTarget(root, goal, token, 5.0, 10)
				if not manager.enabled or token ~= manager.token then break end

				if okMove then
					transitionTo(STATES.VERIFY_POSITION)
				else
					enterRecovery(moveErr or "Di chuyển thất bại", STATES.FIND_NEXT_CHIMNEY, true)
				end

			elseif manager.state == STATES.VERIFY_POSITION then
				if not manager.currentChimney or not manager.currentChimneyHandler then
					transitionTo(STATES.FIND_NEXT_CHIMNEY)
					continue
				end
				setStatus("VERIFY_POSITION: " .. manager.currentChimney.name)
				local okPos, posErr = manager.currentChimneyHandler.verifyPosition(root, manager.currentChimney)
				if okPos then
					transitionTo(STATES.EXECUTE_QUEST)
				else
					enterRecovery(posErr, STATES.FIND_NEXT_CHIMNEY, true)
				end

			elseif manager.state == STATES.EXECUTE_QUEST then
				if not manager.currentChimney or not manager.currentChimneyHandler then
					transitionTo(STATES.FIND_NEXT_CHIMNEY)
					continue
				end
				local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
				rec.status = CHIMNEY_STATUS.EXECUTING
				execStartedAt = os.clock()
				setStatus("EXECUTE_QUEST: " .. manager.currentChimney.name)

				local roomOutcome, roomDetail = manager.currentChimneyHandler.execute(root, manager.currentChimney, rec, token, execStartedAt)
				if not manager.enabled or token ~= manager.token then break end

				if roomOutcome == "COMPLETED" then
					rec.status = CHIMNEY_STATUS.COMPLETED
					transitionTo(STATES.VERIFY_RESULT)
				elseif roomOutcome == "UNAVAILABLE" then
					manager.lastError = roomDetail
					transitionTo(STATES.SKIP_UNAVAILABLE)
				else
					enterRecovery(roomDetail or "Xử lý trong phòng thất bại", STATES.FIND_NEXT_CHIMNEY, false)
				end

			elseif manager.state == STATES.VERIFY_RESULT then
				if not manager.currentChimney or not manager.currentChimneyHandler then
					transitionTo(STATES.FIND_NEXT_CHIMNEY)
					continue
				end
				setStatus("VERIFY_RESULT: " .. manager.currentChimney.name)
				local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
				local outcome, detail = manager.currentChimneyHandler.verifyResult(root, manager.currentChimney, rec, execStartedAt)
				if not manager.enabled or token ~= manager.token then break end

				if outcome == "COMPLETED" then
					transitionTo(STATES.COMPLETE)
				elseif outcome == "UNAVAILABLE" then
					manager.lastError = detail
					transitionTo(STATES.SKIP_UNAVAILABLE)
				else
					enterRecovery(detail or "Chưa xác nhận kết quả", STATES.FIND_NEXT_CHIMNEY, false)
				end

			elseif manager.state == STATES.SKIP_UNAVAILABLE then
				if manager.currentChimney and manager.currentChimneyHandler then
					local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
					manager.currentChimneyHandler.markUnavailable(manager.currentChimney, rec, manager.lastError or "Không có ai ở nhà")
					setStatus("SKIP_UNAVAILABLE: " .. manager.currentChimney.name)
				end
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				task.wait(0.35)
				transitionTo(STATES.FIND_NEXT_CHIMNEY)

			elseif manager.state == STATES.FIND_NEXT_CHIMNEY then
				setStatus("FIND_NEXT_CHIMNEY")
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				if selectNextAvailableChimney(os.clock()) then
					transitionTo(STATES.MOVE_TO_CHIMNEY)
				else
					transitionTo(STATES.WAIT_AND_RESCAN)
				end
				task.wait(0.3)

			elseif manager.state == STATES.COMPLETE then
				if manager.currentChimney and manager.currentChimneyHandler then
					local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key, true)
					manager.currentChimneyHandler.markCompleted(rec)
					setStatus("COMPLETE: " .. manager.currentChimney.name)
				end
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				task.wait(0.4)
				transitionTo(STATES.FIND_NEXT_CHIMNEY)

			elseif manager.state == STATES.RECOVERY then
				setStatus("RECOVERY (" .. tostring(manager.lastError or "lỗi") .. ")")
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				task.wait(1.0)
				transitionTo(manager.nextStateAfterRecovery or STATES.FIND_NEXT_CHIMNEY)

			elseif manager.state == STATES.WAIT_AND_RESCAN then
				setStatus("WAIT_AND_RESCAN (chờ mục tiêu khả dụng)")
				task.wait(3.0)
				transitionTo(STATES.SCAN_CHIMNEY)
			end
		end

		stopToIdle()
		setStatus("IDLE")
	end

	ui.createToggle(page, "AutoChristmasChimney", "Auto Christmas Chimney", 2, function(on)
		stopToIdle()
		ui.setFeature("Auto Christmas Chimney", on)
		if not on then
			setStatus("IDLE")
			return
		end

		manager.enabled = true
		manager.lastUnavailableAt = 0
		manager.lastUnavailableText = nil
		table.clear(manager.failedMovePositions)
		setNoclip(true)
		attachUnavailableWatcher()
		task.spawn(function()
			runStateMachine(manager.token)
		end)
	end)

	gui.Destroying:Connect(function()
		stopToIdle()
	end)
end
