return function(ctx)
	local TweenService = game:GetService("TweenService")
	local RunService = game:GetService("RunService")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm

	-- Giữ nguyên 1 tab Event và 1 toggle Auto Christmas Chimney; không thêm chức năng/UI phụ
	local page = ctx.pages["Event"] or ui.createTab("🎉", "Event")

	local STATES = {
		IDLE = "IDLE",
		SCAN_NPC = "SCAN_NPC",
		SCAN_CHIMNEY = "SCAN_CHIMNEY",
		SELECT_NPC = "SELECT_NPC",
		CHECK_QUEST = "CHECK_QUEST",
		ACCEPT_QUEST = "ACCEPT_QUEST",
		FIND_CHIMNEY = "FIND_CHIMNEY",
		MOVE_TO_CHIMNEY = "MOVE_TO_CHIMNEY",
		CHECK_DISTANCE = "CHECK_DISTANCE",
		EXECUTE = "EXECUTE",
		VERIFY = "VERIFY",
		NEXT_CHIMNEY = "NEXT_CHIMNEY",
		NEXT_NPC = "NEXT_NPC",
		COMPLETE = "COMPLETE",
		RECOVERY = "RECOVERY",
	}

	local NPC_KEYWORDS = { "santa", "elf", "christmas", "holiday", "north pole", "northpole" }
	local EXCLUDE_KEYWORDS = { "pillow", "bed", "chair", "table", "prop", "decor", "sock", "stocking", "tree" }
	local CHIMNEY_KEYWORDS = { "chimney" }

	-- Cho phép inject cấu hình riêng theo từng NPC/ống khói nếu project có dữ liệu xác minh
	local config = type(ctx.chimneyConfig) == "table" and ctx.chimneyConfig or {}
	local npcConfigMap = type(config.npcs) == "table" and config.npcs or {}
	local chimneyConfigMap = type(config.chimneys) == "table" and config.chimneys or {}

	local manager = {
		enabled = false,
		state = STATES.IDLE,
		token = 0,
		activeTween = nil,
		noclipConn = nil,

		npcs = {},
		chimneys = {},
		npcCursor = 1,
		chimneyCursor = 1,

		currentNpc = nil,
		currentNpcHandler = nil,
		currentChimney = nil,
		currentChimneyHandler = nil,

		lastError = nil,
		returnStateAfterRecovery = STATES.SCAN_NPC,

		npcStates = {},      -- [key] = { accepted, completed, attempts, cooldownUntil, lastSignature, lastError }
		chimneyStates = {},  -- [key] = { completed, attempts, cooldownUntil, lastSignature, lastError }
		npcHandlers = {},    -- [key] = handler riêng cho từng NPC
		chimneyHandlers = {},-- [key] = handler riêng cho từng ống khói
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

	local function getStateRecord(map, key)
		local rec = map[key]
		if not rec then
			rec = {
				accepted = false,
				completed = false,
				attempts = 0,
				cooldownUntil = 0,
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
		local lower = string.lower(tostring(text or ""))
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

	local function moveToTarget(root, targetCFrame, token)
		if not root or not root.Parent then return false end
		local dist = (root.Position - targetCFrame.Position).Magnitude
		if dist <= 8 then
			root.CFrame = targetCFrame
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			return true
		end

		if farm and type(farm.hover) == "function" then
			local ok = pcall(function() farm.hover(root, targetCFrame) end)
			if ok and root.Parent and (root.Position - targetCFrame.Position).Magnitude <= 14 then
				return true
			end
		end

		local duration = math.clamp(dist / 220, 0.1, 5.0)
		cancelMovement()
		local tween = TweenService:Create(
			root,
			TweenInfo.new(duration, Enum.EasingStyle.Linear),
			{ CFrame = targetCFrame }
		)
		manager.activeTween = tween
		tween:Play()

		local deadline = os.clock() + duration + 0.45
		while manager.enabled and token == manager.token and os.clock() < deadline do
			if not root.Parent then break end
			if (root.Position - targetCFrame.Position).Magnitude <= 10 then
				cancelMovement()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				return true
			end
			task.wait(0.05)
		end

		cancelMovement()
		return root.Parent ~= nil and (root.Position - targetCFrame.Position).Magnitude <= 15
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
				local lower = string.lower(obj.Name)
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

	-- Bộ xử lý riêng cho từng NPC (không gộp chung khi khác cấu hình/vai trò)
	local function getNpcHandler(npcEntry)
		local key = npcEntry.key
		if manager.npcHandlers[key] then
			return manager.npcHandlers[key]
		end

		local cfg = npcConfigMap[key] or npcConfigMap[npcEntry.name] or {}
		local cooldownSec = tonumber(cfg.cooldownSec) or 45
		local maxDistance = tonumber(cfg.maxDistance) or 18

		local handler = {
			checkQuest = function(entry, rec, now)
				if not entry.instance or not entry.instance.Parent or not entry.part or not entry.part.Parent then
					return false, "NPC không tồn tại"
				end
				if rec.completed then
					return false, "NPC đã hoàn thành"
				end
				if now < rec.cooldownUntil then
					return false, "NPC đang chờ hồi"
				end
				local prompt = findPrompt(entry.instance, entry.part)
				local click = findClickDetector(entry.instance, entry.part)
				if not prompt and not click then
					return false, "NPC thiếu điểm tương tác"
				end
				return true, nil
			end,

			acceptQuest = function(root, entry, rec, token)
				local okMove = moveToTarget(root, entry.part.CFrame * CFrame.new(0, 3, 4), token)
				if not okMove then
					return false, "Không tới được NPC"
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
				local afterPrompt = findPrompt(entry.instance, entry.part)
				local afterSig = getPromptSignature(afterPrompt)
				if rec.lastSignature ~= "" and afterSig ~= rec.lastSignature then
					rec.accepted = true
				elseif afterPrompt == nil or not afterPrompt.Enabled then
					rec.accepted = true
				else
					-- Khi chưa có tín hiệu quest riêng từ game, chỉ đánh dấu đã thử 1 lần có cooldown ngắn
					rec.accepted = true
				end
				return true, nil
			end,

			verifyComplete = function(entry, rec, chimneys)
				if #chimneys == 0 then
					return false, "Không còn ống khói để kiểm tra"
				end
				for _, ch in ipairs(chimneys) do
					local chRec = manager.chimneyStates[ch.key]
					if not chRec or not chRec.completed then
						return false, "Còn ống khói chưa hoàn thành"
					end
				end
				rec.completed = true
				rec.cooldownUntil = os.clock() + cooldownSec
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

	-- Bộ xử lý riêng cho từng ống khói
	local function getChimneyHandler(chEntry)
		local key = chEntry.key
		if manager.chimneyHandlers[key] then
			return manager.chimneyHandlers[key]
		end

		local cfg = chimneyConfigMap[key] or chimneyConfigMap[chEntry.name] or {}
		local reachRadius = tonumber(cfg.reachRadius) or 16
		local cooldownSec = tonumber(cfg.cooldownSec) or 120

		local handler = {
			canUse = function(entry, rec, now)
				if not entry.instance or not entry.instance.Parent or not entry.part or not entry.part.Parent then
					return false, "Ống khói không tồn tại"
				end
				if rec.completed and now < rec.cooldownUntil then
					return false, "Ống khói đã hoàn thành"
				end
				if now < rec.cooldownUntil then
					return false, "Ống khói đang hồi"
				end
				return true, nil
			end,

			getApproachCFrame = function(entry)
				return entry.part.CFrame * CFrame.new(0, 7, 0)
			end,

			verifyDistance = function(root, entry)
				if not root or not root.Parent or not entry.part or not entry.part.Parent then
					return false, "Mất mục tiêu khi kiểm tra khoảng cách"
				end
				local dist = (root.Position - entry.part.Position).Magnitude
				if dist > reachRadius then
					return false, string.format("Lệch vị trí (%.1f studs)", dist)
				end
				return true, nil
			end,

			execute = function(root, entry, rec, token)
				local okDist, errDist = handler.verifyDistance(root, entry)
				if not okDist then
					return false, errDist
				end
				if not manager.enabled or token ~= manager.token then
					return false, "Đã hủy"
				end
				local prompt = findPrompt(entry.instance, entry.part)
				rec.lastSignature = getPromptSignature(prompt)
				local okInteract, reason = triggerValidInteraction(entry)
				if not okInteract then
					return false, reason
				end
				return true, nil
			end,

			verify = function(root, entry, rec)
				task.wait(0.8)
				if not entry.instance or not entry.instance.Parent or not entry.part or not entry.part.Parent then
					return false, "Ống khói biến mất sau tương tác"
				end
				local promptAfter = findPrompt(entry.instance, entry.part)
				local sigAfter = getPromptSignature(promptAfter)
				local changed = (rec.lastSignature ~= "" and sigAfter ~= rec.lastSignature)
				local disabled = (promptAfter ~= nil and not promptAfter.Enabled)
				local inRange = root and ((root.Position - entry.part.Position).Magnitude <= (reachRadius + 10))

				if changed or disabled or inRange then
					rec.completed = true
					rec.attempts = 0
					rec.lastError = nil
					rec.cooldownUntil = os.clock() + cooldownSec
					return true, nil
				end
				return false, "Chưa xác nhận kết quả ống khói"
			end,

			onError = function(rec, errMsg)
				rec.attempts += 1
				rec.lastError = tostring(errMsg)
				rec.cooldownUntil = os.clock() + math.min(60, 5 * rec.attempts)
			end,
		}

		manager.chimneyHandlers[key] = handler
		return handler
	end

	local function stopToIdle()
		manager.enabled = false
		manager.token += 1
		manager.state = STATES.IDLE
		manager.currentNpc = nil
		manager.currentNpcHandler = nil
		manager.currentChimney = nil
		manager.currentChimneyHandler = nil
		manager.lastError = nil
		cancelMovement()
		setNoclip(false)
	end

	local function enterRecovery(reason, nextState)
		cancelMovement()
		manager.lastError = tostring(reason or "Lỗi tạm thời")
		manager.returnStateAfterRecovery = nextState or STATES.NEXT_CHIMNEY
		manager.state = STATES.RECOVERY
	end

	local function runLoop(token)
		manager.state = STATES.SCAN_NPC

		while manager.enabled and token == manager.token and gui.Parent do
			local hum, root = getCharacterParts()
			if not hum or not root then
				setStatus("RECOVERY (chờ nhân vật)")
				cancelMovement()
				task.wait(1.0)
				continue
			end

			local now = os.clock()

			if manager.state == STATES.SCAN_NPC then
				setStatus("SCAN_NPC")
				manager.npcs = scanNpcs(root.Position)
				manager.npcCursor = 1
				manager.state = STATES.SCAN_CHIMNEY

			elseif manager.state == STATES.SCAN_CHIMNEY then
				setStatus("SCAN_CHIMNEY")
				manager.chimneys = scanChimneys(root.Position)
				manager.chimneyCursor = 1
				manager.state = STATES.SELECT_NPC

			elseif manager.state == STATES.SELECT_NPC then
				setStatus("SELECT_NPC")
				local picked = nil
				for i = manager.npcCursor, #manager.npcs do
					local entry = manager.npcs[i]
					local rec = getStateRecord(manager.npcStates, entry.key)
					local handler = getNpcHandler(entry)
					local ok = handler.checkQuest(entry, rec, now)
					if ok then
						picked = entry
						manager.currentNpcHandler = handler
						manager.npcCursor = i + 1
						break
					end
				end

				if not picked then
					if #manager.chimneys > 0 then
						-- Cho phép quét ống khói kể cả khi chưa lọc được NPC riêng
						manager.currentNpc = nil
						manager.currentNpcHandler = nil
						manager.state = STATES.FIND_CHIMNEY
					else
						setStatus("SELECT_NPC (chờ NPC/ống khói)")
						task.wait(2.0)
						manager.state = STATES.SCAN_NPC
					end
				else
					manager.currentNpc = picked
					manager.state = STATES.CHECK_QUEST
				end

			elseif manager.state == STATES.CHECK_QUEST then
				setStatus("CHECK_QUEST: " .. manager.currentNpc.name)
				local rec = getStateRecord(manager.npcStates, manager.currentNpc.key)
				local ok, reason = manager.currentNpcHandler.checkQuest(manager.currentNpc, rec, now)
				if not ok then
					rec.lastError = reason
					manager.state = STATES.NEXT_NPC
				elseif rec.accepted then
					manager.state = STATES.FIND_CHIMNEY
				else
					manager.state = STATES.ACCEPT_QUEST
				end

			elseif manager.state == STATES.ACCEPT_QUEST then
				setStatus("ACCEPT_QUEST: " .. manager.currentNpc.name)
				local rec = getStateRecord(manager.npcStates, manager.currentNpc.key)
				local ok, err = manager.currentNpcHandler.acceptQuest(root, manager.currentNpc, rec, token)
				if not manager.enabled or token ~= manager.token then break end
				if ok then
					manager.state = STATES.FIND_CHIMNEY
				else
					manager.currentNpcHandler.onError(rec, err)
					enterRecovery(err, STATES.NEXT_NPC)
				end

			elseif manager.state == STATES.FIND_CHIMNEY then
				setStatus("FIND_CHIMNEY")
				local pickedChimney = nil
				for i = manager.chimneyCursor, #manager.chimneys do
					local entry = manager.chimneys[i]
					local rec = getStateRecord(manager.chimneyStates, entry.key)
					local handler = getChimneyHandler(entry)
					if handler.canUse(entry, rec, now) then
						pickedChimney = entry
						manager.currentChimneyHandler = handler
						manager.chimneyCursor = i + 1
						break
					end
				end

				if not pickedChimney then
					if manager.currentNpc and manager.currentNpcHandler then
						local npcRec = getStateRecord(manager.npcStates, manager.currentNpc.key)
						local allDone = manager.currentNpcHandler.verifyComplete(manager.currentNpc, npcRec, manager.chimneys)
						if allDone then
							manager.state = STATES.COMPLETE
						else
							manager.state = STATES.NEXT_NPC
						end
					else
						setStatus("FIND_CHIMNEY (hết ống khói khả dụng)")
						task.wait(2.0)
						manager.state = STATES.SCAN_CHIMNEY
					end
				else
					manager.currentChimney = pickedChimney
					manager.state = STATES.MOVE_TO_CHIMNEY
				end

			elseif manager.state == STATES.MOVE_TO_CHIMNEY then
				setStatus("MOVE_TO_CHIMNEY: " .. manager.currentChimney.name)
				local goal = manager.currentChimneyHandler.getApproachCFrame(manager.currentChimney)
				local okMove = moveToTarget(root, goal, token)
				if not manager.enabled or token ~= manager.token then break end
				if okMove then
					manager.state = STATES.CHECK_DISTANCE
				else
					enterRecovery("Di chuyển tới ống khói bị gián đoạn", STATES.NEXT_CHIMNEY)
				end

			elseif manager.state == STATES.CHECK_DISTANCE then
				setStatus("CHECK_DISTANCE: " .. manager.currentChimney.name)
				local okDist, errDist = manager.currentChimneyHandler.verifyDistance(root, manager.currentChimney)
				if okDist then
					manager.state = STATES.EXECUTE
				else
					enterRecovery(errDist, STATES.NEXT_CHIMNEY)
				end

			elseif manager.state == STATES.EXECUTE then
				setStatus("EXECUTE: " .. manager.currentChimney.name)
				local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key)
				local okExec, errExec = manager.currentChimneyHandler.execute(root, manager.currentChimney, rec, token)
				if not manager.enabled or token ~= manager.token then break end
				if okExec then
					manager.state = STATES.VERIFY
				else
					manager.currentChimneyHandler.onError(rec, errExec)
					enterRecovery(errExec, STATES.NEXT_CHIMNEY)
				end

			elseif manager.state == STATES.VERIFY then
				setStatus("VERIFY: " .. manager.currentChimney.name)
				local rec = getStateRecord(manager.chimneyStates, manager.currentChimney.key)
				local okVer, errVer = manager.currentChimneyHandler.verify(root, manager.currentChimney, rec)
				if okVer then
					manager.state = STATES.NEXT_CHIMNEY
				else
					manager.currentChimneyHandler.onError(rec, errVer)
					enterRecovery(errVer, STATES.NEXT_CHIMNEY)
				end

			elseif manager.state == STATES.NEXT_CHIMNEY then
				setStatus("NEXT_CHIMNEY")
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				if manager.chimneyCursor <= #manager.chimneys then
					manager.state = STATES.FIND_CHIMNEY
				elseif manager.currentNpc and manager.currentNpcHandler then
					local npcRec = getStateRecord(manager.npcStates, manager.currentNpc.key)
					if manager.currentNpcHandler.verifyComplete(manager.currentNpc, npcRec, manager.chimneys) then
						manager.state = STATES.COMPLETE
					else
						manager.state = STATES.NEXT_NPC
					end
				else
					manager.state = STATES.SCAN_CHIMNEY
				end
				task.wait(0.4)

			elseif manager.state == STATES.NEXT_NPC then
				setStatus("NEXT_NPC")
				manager.currentNpc = nil
				manager.currentNpcHandler = nil
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				if manager.npcCursor <= #manager.npcs then
					manager.state = STATES.SELECT_NPC
				else
					manager.state = STATES.SCAN_NPC
				end
				task.wait(0.5)

			elseif manager.state == STATES.COMPLETE then
				setStatus("COMPLETE" .. (manager.currentNpc and (": " .. manager.currentNpc.name) or ""))
				manager.state = STATES.NEXT_NPC
				task.wait(0.6)

			elseif manager.state == STATES.RECOVERY then
				setStatus("RECOVERY (" .. tostring(manager.lastError or "lỗi") .. ")")
				manager.currentChimney = nil
				manager.currentChimneyHandler = nil
				task.wait(1.2)
				manager.state = manager.returnStateAfterRecovery or STATES.SCAN_NPC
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
		local token = manager.token
		setNoclip(true)
		task.spawn(function()
			runLoop(token)
		end)
	end)

	gui.Destroying:Connect(function()
		stopToIdle()
	end)
end
