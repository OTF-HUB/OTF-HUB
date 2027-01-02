return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")
	local VirtualUser = game:GetService("VirtualUser")

	local player = ctx.player
	local gui = ctx.gui
	local Hooks = ctx.Hooks
	local MODE_LABEL = ctx.MODE_LABEL or {}
	local ui = ctx.ui
	local farmPage = ctx.pages and ctx.pages["Farm"]

	local SPEED, HEIGHT = 250, 30
	local WAIT_HEIGHT = 60
	local ARRIVE_DIST = 12
	local ATTACK_DELAY = 0.2
	local ATTACK_DELAY_MAX = 0.6
	local ATTACK_MAX_EXTRA = 6
	local MAX_HIT_DIST = 70
	local NO_DAMAGE_TIMEOUT = 3
	local GATHER_RADIUS = 300
	local GATHER_MAX = 12
	local CLUSTER_RADIUS = 6
	local LOCK_TOLERANCE = 2
	local DONE_DEBOUNCE = 1.2
	local START_COOLDOWN = 3
	local QUEST_CONFIRM_TIMEOUT = 45.0
	local NO_QUEST_GRACE = 2.5
	local KILL_CONFIRM_HIDDEN = 3
	local QUEST_LOST_TIMEOUT = math.huge
	local DONE_PHRASES = { "hoàn thành nhiệm vụ", "nhiệm vụ hoàn thành", "quest completed", "quest complete" }
	local SPOT_DWELL = 4
	local BV_NAME = "OTF_LockBV"
	local COUNTER = "%((%d+)%s*/%s*(%d+)%)"

	local HAKI = { Args = { "Buso" }, Marker = "HasBuso", Cooldown = 5 }
	local WEAPON = {
		Order = { "Melee", "Sword", "Fruit", "Gun" },
		Tips = {
			Melee = { "Melee" },
			Sword = { "Sword" },
			Fruit = { "Blox Fruit", "Demon Fruit" },
			Gun = { "Gun" },
		},
	}

	local SeaIds = {
		[2753915549] = 1, [85211729168715] = 1,
		[4442272183] = 2, [79091703265657] = 2,
		[7449423635] = 3, [100117331123089] = 3,
	}
	local MobAlias = {
		["Water Fighter"] = { "Võ Sĩ Thủy Quyền", "Võ Sĩ Thuỷ Quyền", "Thủy Quyền", "Thuỷ Quyền" },
		["Skull Slayer"] = { "Kẻ Giết Sọ", "Đầu Lâu Kẻ Tiêu Diệt" },
	}
	local FORGOTTEN_NPC = Vector3.new(-3054.4, 236.9, -10142.8)
	local FORGOTTEN_SPOT = Vector3.new(-3261.5, 291.3, -10596.4)

	local function entry(level, questName, index, mob, npcPos, mobPos, needCount)
		return {
			Level = level, QuestName = questName, LevelQuest = index,
			MobName = mob, CFrameQuest = CFrame.new(npcPos),
			CFrameMob = mobPos and CFrame.new(mobPos), NeedCount = needCount or 5,
		}
	end

	local QuestData = {
		[1] = {
			entry(625, "FountainQuest", 1, "Galley Pirate", Vector3.new(5259.8, 37.4, 4050), Vector3.new(5551, 78.9, 3930.4), 6),
			entry(650, "FountainQuest", 2, "Galley Captain", Vector3.new(5259.8, 37.4, 4050), Vector3.new(5556.1, 113.5, 4819.1), 6),
		},
		[2] = {
			entry(1425, "ForgottenQuest", 1, "Sea Soldier", FORGOTTEN_NPC, Vector3.new(-3032.2, 70, -9779.6), 5),
			entry(1450, "ForgottenQuest", 2, "Water Fighter", FORGOTTEN_NPC, FORGOTTEN_SPOT, 8),
		},
		[3] = {
			entry(2525, "TikiQuest2", 2, "Isle Champion", Vector3.new(-16541, 54.8, 1051.5), nil, 5),
			entry(2575, "TikiQuest3", 2, "Skull Slayer", Vector3.new(-16665.2, 104.6, 1579.7), nil, 5),
		},
	}
	local SkipQuest = { BartiloQuest = true, CitizenQuest = true }

	local LEVEL_STATES = {
		CHECK_QUEST = "CHECK_QUEST",
		ACCEPT_QUEST = "ACCEPT_QUEST",
		FIND_MONSTERS = "FIND_MONSTERS",
		ATTACK_MONSTERS = "ATTACK_MONSTERS",
		VERIFY_QUEST_COMPLETE = "VERIFY_QUEST_COMPLETE",
		RETURN_TO_QUEST_NPC = "RETURN_TO_QUEST_NPC",
	}
	local NO_ATTACK = {
		CHECK_QUEST = true, ACCEPT_QUEST = true, RETURN_TO_QUEST_NPC = true,
		VERIFY_QUEST_COMPLETE = true,
	}

	local activeMode, modeToken = nil, 0
	ctx.getActiveMode = function() return activeMode end
	ctx.getModeToken = function() return modeToken end

	local V = ctx.V or {}
	V.weapon = V.weapon or "Melee"
	V.gatherEnabled = V.gatherEnabled == true
	V.attackAuraEnabled = V.attackAuraEnabled ~= false
	V.autoClickEnabled = V.autoClickEnabled ~= false
	V.meleeFarmEnabled = V.meleeFarmEnabled == true
	V.auraRange = V.auraRange or MAX_HIT_DIST
	V.reply = V.reply or {}
	V.dmg = V.dmg or { hp = setmetatable({}, { __mode = "k" }), since = nil, lastSend = 0, fails = 0, rechecks = 0 }
	ctx.V = V

	local noclipConn, beatConn
	local anchorCFrame, anchorMob, anchorPos, spotPos, safeWaitPos
	local changed = {}
	local currentQuest, lockedQuest, hiddenSince
	local levelState = LEVEL_STATES.CHECK_QUEST
	local questEverSeen = false
	local lastStart, acceptedAt, kills = 0, 0, 0
	local questAcceptPending = false
	local trackedAliveSet = {}
	local spotIndex, spotSince = 1, nil
	local lastEquipAt = 0

	local hitQueue, hitQueuedSet = {}, {}
	local adaptiveDelay = ATTACK_DELAY
	local lastHitSentAt = 0

	local Quests
	task.spawn(function()
		pcall(function() Quests = require(RS:FindFirstChild("Quests")) end)
	end)

	local function setStatus(state, info)
		local text = state .. (info and (": " .. info) or "")
		if ui and ui.setFarmStatus and text ~= (ui.getFarmStatus and ui.getFarmStatus() or "") then
			ui.setFarmStatus(text)
			if ui.refreshActive then ui.refreshActive() end
		end
	end

	local function cleanName(n) return (n:gsub("%s*%[.-%]", ""):gsub("%s+$", "")) end
	local function isBossName(rawName) return rawName:find("Boss%]") ~= nil end
	local function nameIn(rawName, targetNames)
		local name = string.lower(cleanName(rawName))
		for _, target in ipairs(targetNames) do
			if string.find(name, string.lower(target), 1, true) then return true end
		end
		return false
	end
	local function isTarget(rawName, targetNames) return not isBossName(rawName) and nameIn(rawName, targetNames) end

	local function namesFor(mob)
		local names = { mob }
		for _, alias in ipairs(MobAlias[mob] or {}) do table.insert(names, alias) end
		for canonical, aliases in pairs(MobAlias) do
			for _, alias in ipairs(aliases) do
				if string.lower(alias) == string.lower(mob) then
					table.insert(names, canonical)
					for _, other in ipairs(aliases) do table.insert(names, other) end
					break
				end
			end
		end
		return names
	end

	local function getSea()
		return SeaIds[game.PlaceId] or tonumber(tostring(workspace:GetAttribute("MAP")):match("Sea(%d)"))
	end
	local function getParts()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then return char, hum, root end
	end
	local function shown(obj, pg)
		local node = obj
		while node and node ~= pg do
			if node:IsA("GuiObject") and not node.Visible then return false end
			if node:IsA("ScreenGui") and not node.Enabled then return false end
			node = node.Parent
		end
		return true
	end
	local function parseCounter(text)
		local done, need = text:match(COUNTER)
		if done and need then return tonumber(done), tonumber(need) end
	end
	local function counterDone(text)
		local done, need = parseCounter(text)
		return done ~= nil and need ~= nil and done >= need
	end
	local function parseQuestMobName(text)
		local raw = text:match("Đánh%s+bại%s+%d+%s+([^\n%(]+)") or text:match("Defeat%s+%d+%s+([^\n%(]+)")
		if raw then return (cleanName(raw):gsub("%s+$", ""):gsub("s$", "")) end
	end
	local function hasDonePhrase(text)
		local low = string.lower(text)
		for _, phrase in ipairs(DONE_PHRASES) do
			if low:find(phrase, 1, true) then return true end
		end
		return false
	end
	local function alive(m)
		if not (m and m.Parent) then return false end
		local hum = m:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0 and m:FindFirstChild("HumanoidRootPart") ~= nil
	end
	local function findMob(accept, from, radius, exclude)
		local folder = workspace:FindFirstChild("Enemies")
		local best, bestDist = nil, radius
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if m ~= exclude and alive(m) and accept(m) then
				local d = (m.HumanoidRootPart.Position - from).Magnitude
				if d < bestDist then best, bestDist = m, d end
			end
		end
		return best
	end
	local function findSpots(names)
		local spots = {}
		local origin = workspace:FindFirstChild("_WorldOrigin")
		local spawns = origin and origin:FindFirstChild("EnemySpawns")
		for _, s in ipairs(spawns and spawns:GetChildren() or {}) do
			if s:IsA("PVInstance") and isTarget(s.Name, names) then table.insert(spots, s:GetPivot().Position) end
		end
		if #spots == 0 then
			local folder = workspace:FindFirstChild("Enemies")
			for _, m in ipairs(folder and folder:GetChildren() or {}) do
				if m:IsA("Model") and isTarget(m.Name, names) and m:FindFirstChild("HumanoidRootPart") then
					table.insert(spots, m.HumanoidRootPart.Position)
				end
			end
		end
		return spots
	end

	-- Gom quái phục vụ Farm Level
	local gatherModule = { records = {}, activeList = {}, lastTick = 0, point = nil, total = 0, clustered = 0 }
	function gatherModule.isQuestMob(mob, questMobName)
		if not mob or type(questMobName) ~= "string" or questMobName == "" then return false end
		local names = namesFor(questMobName)
		if isTarget(mob.Name, names) then return true end
		local hum = mob:FindFirstChildOfClass("Humanoid")
		return not isBossName(mob.Name) and hum ~= nil and isTarget(hum.DisplayName, names)
	end
	function gatherModule.releaseMob(mob)
		local rec = gatherModule.records[mob]
		if not rec then return end
		gatherModule.records[mob] = nil
		pcall(function()
			local hrp = mob:FindFirstChild("HumanoidRootPart")
			local hum = mob:FindFirstChildOfClass("Humanoid")
			for _, name in ipairs({ "OTF_GatherAlign", "OTF_GatherAtt" }) do
				local o = hrp and hrp:FindFirstChild(name)
				if o then o:Destroy() end
			end
			if hum then hum.WalkSpeed, hum.JumpPower = rec.walkSpeed, rec.jumpPower end
			for part in pairs(rec.parts) do if part.Parent then part.CanCollide = true end end
		end)
	end
	function gatherModule.cleanup()
		for mob in pairs(gatherModule.records) do gatherModule.releaseMob(mob) end
		table.clear(gatherModule.records)
		table.clear(gatherModule.activeList)
		gatherModule.point, gatherModule.total, gatherModule.clustered = nil, 0, 0
		V.gom = "-"
	end
	function gatherModule.owns(hrp)
		if type(isnetworkowner) ~= "function" then return true, false end
		local ok, result = pcall(isnetworkowner, hrp)
		return ok and result == true, true
	end
	function gatherModule.isLocked(mob)
		local rec = gatherModule.records[mob]
		return rec ~= nil and rec.owned == true
	end
	function gatherModule.hold()
		for mob, rec in pairs(gatherModule.records) do
			if not alive(mob) or not gatherModule.owns(mob.HumanoidRootPart) then
				gatherModule.releaseMob(mob)
			else
				pcall(function()
					local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
					hum.WalkSpeed, hum.JumpPower = 0, 0
					for part in pairs(rec.parts) do part.CanCollide = false end
					hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
					if rec.lastSlot and (hrp.Position - rec.lastSlot).Magnitude > LOCK_TOLERANCE then
						hrp.CFrame = CFrame.new(rec.lastSlot) * hrp.CFrame.Rotation
					end
				end)
			end
		end
	end
	function gatherModule.pullMob(mob, slotPos)
		if not alive(mob) or isBossName(mob.Name) then gatherModule.releaseMob(mob); return false end
		local state = false
		pcall(function()
			local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
			if not gatherModule.owns(hrp) then gatherModule.releaseMob(mob); return end
			local rec = gatherModule.records[mob]
			if not rec then
				rec = { walkSpeed = hum.WalkSpeed, jumpPower = hum.JumpPower, origin = hrp.Position, parts = {}, owned = true }
				for _, p in ipairs(mob:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide then rec.parts[p] = true end
				end
				gatherModule.records[mob] = rec
			end
			if (rec.origin - slotPos).Magnitude > GATHER_RADIUS + 80 then gatherModule.releaseMob(mob); return end
			hum.WalkSpeed, hum.JumpPower = 0, 0
			for part in pairs(rec.parts) do part.CanCollide = false end
			hrp.AssemblyLinearVelocity = Vector3.zero
			rec.lastSlot = slotPos
			local att = hrp:FindFirstChild("OTF_GatherAtt") or Instance.new("Attachment")
			att.Name, att.Parent = "OTF_GatherAtt", hrp
			local align = hrp:FindFirstChild("OTF_GatherAlign") or Instance.new("AlignPosition")
			align.Name, align.Mode, align.Attachment0, align.MaxForce, align.Responsiveness, align.RigidityEnabled, align.Parent =
				"OTF_GatherAlign", Enum.PositionAlignmentMode.OneAttachment, att, 1e5, 200, true, hrp
			align.Position = slotPos
			if (hrp.Position - slotPos).Magnitude > 3 then hrp.CFrame = CFrame.new(slotPos) * hrp.CFrame.Rotation end
			state = true
		end)
		return state
	end
	function gatherModule.update(centerPos, anchor, questMobName)
		if not centerPos or not alive(anchor) then gatherModule.cleanup(); return end
		local match = function(m) return gatherModule.isQuestMob(m, questMobName) end
		if not match(anchor) then gatherModule.cleanup(); return end
		local now = os.clock()
		if now - gatherModule.lastTick < 0.12 then return end
		gatherModule.lastTick = now
		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		local keep = {}
		table.clear(gatherModule.activeList)
		if not V.gatherEnabled then
			gatherModule.point, gatherModule.total, gatherModule.clustered = nil, 0, 0
			if gatherModule.pullMob(anchor, centerPos) then keep[anchor] = true; table.insert(gatherModule.activeList, anchor) end
			for mob in pairs(gatherModule.records) do if not keep[mob] then gatherModule.releaseMob(mob) end end
			V.gom = "-"
			return
		end
		gatherModule.point = centerPos
		local candidates = {}
		for _, m in ipairs(folder:GetChildren()) do
			if alive(m) and not isBossName(m.Name) and match(m) then
				local dist = (m.HumanoidRootPart.Position - centerPos).Magnitude
				if dist <= GATHER_RADIUS then table.insert(candidates, { mob = m, dist = dist }) end
			end
		end
		table.sort(candidates, function(a, b) return a.dist < b.dist end)
		local count = math.min(#candidates, GATHER_MAX)
		local clustered = 0
		for i = 1, count do
			local m = candidates[i].mob
			if gatherModule.pullMob(m, centerPos) then
				keep[m] = true
				table.insert(gatherModule.activeList, m)
				local owned, checkable = gatherModule.owns(m.HumanoidRootPart)
				if (m.HumanoidRootPart.Position - centerPos).Magnitude <= CLUSTER_RADIUS and (owned or not checkable) then
					clustered += 1
				end
			end
		end
		for mob in pairs(gatherModule.records) do if not keep[mob] or not alive(mob) then gatherModule.releaseMob(mob) end end
		gatherModule.total, gatherModule.clustered = count, clustered
		V.gom = clustered .. "/" .. count
	end

	local function isKind(t, kind) return t:IsA("Tool") and table.find(WEAPON.Tips[kind], t.ToolTip) ~= nil end
	local function findToolByKind(kind)
		local char, pack = player.Character, player:FindFirstChild("Backpack")
		for _, holder in ipairs({ char, pack }) do
			for _, t in ipairs(holder and holder:GetChildren() or {}) do if isKind(t, kind) then return t end end
		end
	end
	local function equipSpecificTool(tool)
		local char, hum = getParts()
		if not char or not tool or not tool.Parent then return nil end
		if tool.Parent ~= char and os.clock() - lastEquipAt >= 0.3 then
			lastEquipAt = os.clock()
			pcall(function() hum:EquipTool(tool) end)
		end
		return tool
	end
	local function equipWeapon(force)
		local char, hum = getParts()
		if not char then return nil end
		local kind = V.meleeFarmEnabled and "Melee" or (V.weapon or "Melee")
		local tool = findToolByKind(kind)
		if not tool then tool, kind = findToolByKind("Melee"), "Melee" end
		if tool and tool.Parent ~= char and (force or os.clock() - lastEquipAt >= 0.3) then
			lastEquipAt = os.clock()
			pcall(function() hum:EquipTool(tool) end)
		end
		return tool, kind
	end

	local function clearForces(root)
		for _, c in ipairs(root:GetChildren()) do
			if c.Name:sub(1, 4) == "OTF_" then c:Destroy() end
		end
	end
	local function lockVelocity(root)
		local bv = root:FindFirstChild(BV_NAME)
		if not bv then
			bv = Instance.new("BodyVelocity")
			bv.Name = BV_NAME
			bv.Parent = root
		end
		bv.Velocity, bv.MaxForce = Vector3.zero, Vector3.new(1e5, 1e5, 1e5)
		root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	end

	local function onHeartbeat(dt)
		if activeMode ~= "Level" then return end
		pcall(function()
			local _, hum, root = getParts()
			if not root then return end
			if hum.Sit then hum.Sit = false end
			lockVelocity(root)
			gatherModule.hold()
			if anchorCFrame then
				local pos, goal = root.Position, anchorCFrame.Position
				local delta = goal - pos
				local step = math.min(delta.Magnitude, SPEED * math.min(dt, 0.1))
				local nextPos = delta.Magnitude > 0.05 and pos + delta.Unit * step or goal
				root.CFrame = CFrame.new(nextPos) * anchorCFrame.Rotation
			end
		end)
	end

	local function clickTool(tool)
		local now = os.clock()
		if now - (V.lastActivateAt or 0) >= 0.1 then V.lastActivateAt = now; pcall(function() tool:Activate() end) end
		if now - (V.lastVuAt or 0) >= 0.14 then V.lastVuAt = now; pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new()) end) end
	end
	local function inHitRange(part, customRange)
		local _, _, root = getParts()
		local limit = customRange or MAX_HIT_DIST
		return root ~= nil and part ~= nil and part.Parent ~= nil and (part.Position - root.Position).Magnitude <= limit
	end
	local function sendHits(part, others)
		local now = os.clock()
		if now - lastHitSentAt < math.max(0.03, adaptiveDelay * 0.8) then return false end
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		if not net or not part then return false end
		local batch = {}
		for _, entry in ipairs(others or {}) do
			local m, p = entry[1], entry[2]
			if #batch >= ATTACK_MAX_EXTRA then break end
			if p and p.Parent and p ~= part and m and m:IsA("Model") then table.insert(batch, { m, p }) end
		end
		lastHitSentAt = now
		return pcall(function()
			local atkRemote = net:FindFirstChild("RE/RegisterAttack")
			if atkRemote then atkRemote:FireServer(adaptiveDelay) end
			local hitRemote = net:FindFirstChild("RE/RegisterHit")
			if hitRemote then hitRemote:FireServer(part, batch) end
		end)
	end
	local function checkDamage(models)
		local d, now = V.dmg, os.clock()
		local dropped = false
		for _, m in ipairs(models) do
			local hum = m:FindFirstChildOfClass("Humanoid")
			if hum then
				if d.hp[m] and hum.Health < d.hp[m] then dropped = true end
				d.hp[m] = hum.Health
			end
		end
		if now - d.lastSend > 1 then d.since = nil end
		d.lastSend = now
		if dropped then
			d.since, d.rechecks = nil, 0
			adaptiveDelay = math.max(ATTACK_DELAY, adaptiveDelay - 0.02)
			return
		end
		d.since = d.since or now
		if now - d.since >= NO_DAMAGE_TIMEOUT then
			d.since = now
			adaptiveDelay = math.min(ATTACK_DELAY_MAX, adaptiveDelay + 0.12)
			local _, hum = getParts()
			if hum then pcall(function() hum:UnequipTools() end) end
			lastEquipAt = 0
		end
	end

	local function fastAttack()
		if activeMode ~= "Level" or not lockedQuest or NO_ATTACK[levelState] then return end
		local now = os.clock()
		if now < (V.nextAttackAt or 0) then return end
		local char, _, root = getParts()
		if not root then return end
		local target = anchorMob
		if not (alive(target) and gatherModule.isQuestMob(target, lockedQuest.MobName)) then return end
		local tRoot = target:FindFirstChild("HumanoidRootPart")
		if not tRoot or not inHitRange(tRoot, V.auraRange) then return end
		local tool, kind = equipWeapon(false)
		if not tool or tool.Parent ~= char then return end
		V.nextAttackAt = now + adaptiveDelay
		if V.autoClickEnabled then
			clickTool(tool)
		end
		if kind ~= "Melee" and kind ~= "Sword" then return end
		local others, models, added = {}, { target }, { [target] = true }
		local function pushMob(m)
			if #others >= ATTACK_MAX_EXTRA then return end
			if not added[m] and alive(m) and gatherModule.isQuestMob(m, lockedQuest.MobName) then
				local hrp = m:FindFirstChild("HumanoidRootPart")
				if hrp and inHitRange(hrp, V.auraRange) then
					added[m] = true
					table.insert(others, { m, hrp })
					table.insert(models, m)
				end
			end
		end
		for _, m in ipairs(gatherModule.activeList) do pushMob(m) end
		if V.attackAuraEnabled then
			local folder = workspace:FindFirstChild("Enemies")
			for _, m in ipairs(folder and folder:GetChildren() or {}) do
				pushMob(m)
				if #others >= ATTACK_MAX_EXTRA then break end
			end
		end
		if sendHits(target:FindFirstChild("Head") or tRoot, others) then checkDamage(models) end
	end

	local function hover(root, goal)
		local p = goal.Position
		local pos = Vector3.new(p.X, math.max(p.Y, 12), p.Z)
		local look = goal.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
		anchorCFrame = CFrame.lookAt(pos, pos + look.Unit)
		return (root.Position - pos).Magnitude <= ARRIVE_DIST
	end
	local function resetCombat()
		anchorCFrame, spotPos, spotSince, anchorMob, anchorPos, safeWaitPos = nil, nil, nil, nil, nil, nil
		gatherModule.cleanup()
	end
	local function highWaitGoal(root, basePos)
		local center = safeWaitPos or basePos or root.Position
		safeWaitPos = center
		return CFrame.new(center + Vector3.new(0, WAIT_HEIGHT, 0))
	end

	local function invokeComm(args)
		local remote = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("CommF_")
		if not remote then return false, "không thấy CommF_" end
		return pcall(function() return remote:InvokeServer(table.unpack(args)) end)
	end
	local function ensureHaki()
		local char = getParts()
		if not char or char:FindFirstChild(HAKI.Marker) then return end
		if os.clock() - (V.hakiAt or -math.huge) < HAKI.Cooldown then return end
		V.hakiAt = os.clock()
		invokeComm(HAKI.Args)
	end

	local function readQuestGui()
		local pg = player:FindFirstChild("PlayerGui")
		local main = pg and pg:FindFirstChild("Main")
		local qFrame = main and main:FindFirstChild("Quest")
		if not (qFrame and qFrame:IsA("GuiObject") and shown(qFrame, pg)) then return false, false, nil, nil, nil end
		local done, qDone, qNeed, qMob = false, nil, nil, nil
		for _, obj in ipairs(qFrame:GetDescendants()) do
			if obj:IsA("TextLabel") and obj.Text and obj.Text ~= "" and shown(obj, pg) then
				local cur, need = parseCounter(obj.Text)
				if cur and need then qDone, qNeed = cur, need end
				if not qMob then qMob = parseQuestMobName(obj.Text) end
				local low = string.lower(obj.Text)
				if counterDone(obj.Text) or low:find("completed", 1, true) or hasDonePhrase(obj.Text) then
					done = true
				end
			end
		end
		return true, done, qDone, qNeed, qMob
	end

	local function getQuest()
		local ok, level = pcall(function() return player.Data.Level.Value end)
		if not ok then return nil end
		local manual
		for _, q in ipairs(QuestData[getSea()] or {}) do if q.Level <= level then manual = q end end
		if manual then return table.clone(manual) end
		if type(Quests) == "table" then
			local bestLevel, bestEntry = -1, nil
			for qName, qList in pairs(Quests) do
				if type(qList) == "table" and not SkipQuest[qName] then
					for idx, info in pairs(qList) do
						if type(info) == "table" then
							local req, taskMap = info.LevelReq or info.level, info.Task or info.task
							if type(req) == "number" and req <= level and req > bestLevel and type(taskMap) == "table" then
								local mobName, need = next(taskMap)
								if mobName and need ~= 1 then
									bestLevel = req
									bestEntry = {
										Level = req, QuestName = tostring(qName), LevelQuest = tonumber(idx) or 1,
										MobName = cleanName(tostring(mobName)), NeedCount = tonumber(need) or 5,
									}
								end
							end
						end
					end
				end
			end
			if bestEntry then return bestEntry end
		end
		return nil
	end

	local function syncTrackedKills(accept)
		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		for _, m in ipairs(folder:GetChildren()) do if alive(m) and accept(m) then trackedAliveSet[m] = true end end
		for m in pairs(trackedAliveSet) do
			if not alive(m) then
				trackedAliveSet[m] = nil
				local hum = m:FindFirstChildOfClass("Humanoid")
				if lockedQuest and hum and hum.Health <= 0 then
					lockedQuest.Deaths = (lockedQuest.Deaths or 0) + 1
					if not lockedQuest.HasGuiCounter then
						lockedQuest.KillCount = math.min(lockedQuest.NeedCount or 5, (lockedQuest.KillCount or 0) + 1)
					end
				end
			end
		end
	end

	local function engageLevelMob(root, mobFilter, spots, label)
		if anchorMob and not alive(anchorMob) then
			kills += 1
			gatherModule.releaseMob(anchorMob)
			anchorMob, anchorPos = nil, nil
		end
		if not anchorMob then
			anchorMob = findMob(mobFilter, root.Position, math.huge)
			anchorPos = anchorMob and anchorMob.HumanoidRootPart.Position
		end
		if not anchorMob then
			gatherModule.cleanup()
			if #spots == 0 then
				if not safeWaitPos then setStatus("NoSpot", label); return end
				hover(root, highWaitGoal(root, safeWaitPos))
				setStatus("HighWait", label)
				return
			end
			spotPos = spots[(spotIndex - 1) % #spots + 1]
			hover(root, highWaitGoal(root, spotPos))
			spotSince = spotSince or os.clock()
			if os.clock() - spotSince > SPOT_DWELL * 2.5 then spotIndex += 1; spotSince = nil end
			setStatus("HighWait", label)
			return
		end
		spotPos, spotSince, safeWaitPos = nil, nil, anchorMob.HumanoidRootPart.Position
		local p = anchorMob.HumanoidRootPart.Position
		if not gatherModule.isLocked(anchorMob) and (p - anchorPos).Magnitude > 8 then anchorPos = p end
		gatherModule.update(anchorPos, anchorMob, label)
		local aim = gatherModule.point or anchorPos
		local there = hover(root, CFrame.new(aim + Vector3.new(0, HEIGHT, 0)))
		setStatus(there and "HoverFarm" or "MoveMob", cleanName(anchorMob.Name))
	end

	local function stepLevel(root, token)
		if not root then return end
		ensureHaki()
		local now = os.clock()
		local visible, guiDone, guiCur, guiNeed, guiMob = readQuestGui()
		local fetched = getQuest()

		if levelState == LEVEL_STATES.CHECK_QUEST then
			resetCombat()
			currentQuest = fetched or currentQuest
			if visible and guiDone then setStatus(levelState, "chờ GUI quest đóng"); return end
			if not currentQuest then setStatus("Idle", "chờ quest"); return end
			if visible then
				lockedQuest = {
					QuestName = currentQuest.QuestName, LevelQuest = currentQuest.LevelQuest,
					MobName = (guiMob and #namesFor(guiMob) > 1 and guiMob) or currentQuest.MobName,
					CFrameQuest = currentQuest.CFrameQuest, CFrameMob = currentQuest.CFrameMob,
					NeedCount = guiNeed or currentQuest.NeedCount or 5, KillCount = guiCur or 0,
					HasGuiCounter = guiCur ~= nil, Completed = false,
				}
				questEverSeen, hiddenSince = true, nil
				levelState = LEVEL_STATES.FIND_MONSTERS
			else
				V.noQuestSince = V.noQuestSince or now
				if now - V.noQuestSince < NO_QUEST_GRACE then setStatus(levelState, "đang đọc khung quest"); return end
				V.noQuestSince, lockedQuest, hiddenSince = nil, nil, nil
				levelState = LEVEL_STATES.ACCEPT_QUEST
			end
			return
		end

		if levelState == LEVEL_STATES.ACCEPT_QUEST or levelState == LEVEL_STATES.RETURN_TO_QUEST_NPC then
			if visible then levelState = LEVEL_STATES.CHECK_QUEST; return end
			local targetQ = fetched or currentQuest or lockedQuest
			if not targetQ then resetCombat(); setStatus("Idle", "chờ quest"); return end
			currentQuest = targetQ
			resetCombat()
			if targetQ.CFrameQuest and targetQ.CFrameQuest.Position.Magnitude > 5 and not hover(root, targetQ.CFrameQuest * CFrame.new(0, 3.5, 0)) then
				setStatus(levelState, targetQ.QuestName); return
			end
			if not questAcceptPending and (now - lastStart > START_COOLDOWN) then
				lastStart, questAcceptPending = now, true
				task.spawn(function()
					local ok, res = invokeComm({ "StartQuest", targetQ.QuestName, targetQ.LevelQuest })
					if token ~= modeToken then return end
					questAcceptPending = false
					if ok and res ~= false then
						lockedQuest = {
							QuestName = targetQ.QuestName, LevelQuest = targetQ.LevelQuest,
							MobName = targetQ.MobName, CFrameQuest = targetQ.CFrameQuest, CFrameMob = targetQ.CFrameMob,
							NeedCount = targetQ.NeedCount or 5, KillCount = 0, HasGuiCounter = false, Completed = false,
						}
						table.clear(trackedAliveSet)
						questEverSeen, hiddenSince, acceptedAt = false, nil, os.clock()
						levelState = LEVEL_STATES.FIND_MONSTERS
					else
						lockedQuest = nil
					end
				end)
			end
			setStatus(levelState, targetQ.QuestName)
			return
		end

		if not lockedQuest or not lockedQuest.MobName or lockedQuest.MobName == "" then
			resetCombat()
			levelState = visible and LEVEL_STATES.CHECK_QUEST or LEVEL_STATES.ACCEPT_QUEST
			return
		end

		local mobFilter = function(m) return gatherModule.isQuestMob(m, lockedQuest.MobName) end
		syncTrackedKills(mobFilter)

		if visible then
			questEverSeen, hiddenSince = true, nil
			if guiMob and guiMob ~= "" then lockedQuest.MobName = guiMob end
			if guiNeed then lockedQuest.NeedCount = guiNeed end
			if guiCur ~= nil then lockedQuest.HasGuiCounter, lockedQuest.KillCount = true, guiCur end
			if guiDone then lockedQuest.Completed = true end
		else
			hiddenSince = hiddenSince or now
			if not lockedQuest.Completed and questEverSeen and (now - hiddenSince) >= KILL_CONFIRM_HIDDEN then
				local total = lockedQuest.HasGuiCounter and (lockedQuest.KillCount or 0) + (lockedQuest.Deaths or 0) or (lockedQuest.KillCount or 0)
				if total >= (lockedQuest.NeedCount or 5) then lockedQuest.Completed = true end
			end
			if lockedQuest.Completed then
				levelState = LEVEL_STATES.VERIFY_QUEST_COMPLETE
			elseif (not questEverSeen and now - acceptedAt > QUEST_CONFIRM_TIMEOUT) or (questEverSeen and (now - hiddenSince) > QUEST_LOST_TIMEOUT) then
				lockedQuest, hiddenSince = nil, nil
				levelState = LEVEL_STATES.ACCEPT_QUEST
				return
			end
		end

		if levelState == LEVEL_STATES.VERIFY_QUEST_COMPLETE then
			resetCombat()
			if not visible and (now - (hiddenSince or now)) >= DONE_DEBOUNCE then
				lockedQuest, questEverSeen, hiddenSince = nil, false, nil
				levelState = LEVEL_STATES.RETURN_TO_QUEST_NPC
			end
			setStatus(LEVEL_STATES.VERIFY_QUEST_COMPLETE, currentQuest and currentQuest.QuestName or "Quest")
			return
		end

		local spots = findSpots(namesFor(lockedQuest.MobName))
		if #spots == 0 and lockedQuest.CFrameMob then spots = { lockedQuest.CFrameMob.Position } end
		engageLevelMob(root, mobFilter, spots, lockedQuest.MobName)
		levelState = LEVEL_STATES.ATTACK_MONSTERS
	end

	local function cleanup()
		anchorCFrame = nil
		resetCombat()
		table.clear(hitQueue); table.clear(hitQueuedSet)
		local _, _, root = getParts()
		if root then clearForces(root) end
		spotIndex = 1
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		if beatConn then beatConn:Disconnect(); beatConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
	end

	local function setMode(mode)
		if activeMode and ui and ui.setFeature then ui.setFeature(MODE_LABEL[activeMode], false) end
		modeToken += 1
		local token = modeToken
		activeMode = nil
		lockedQuest, currentQuest, hiddenSince = nil, nil, nil
		questEverSeen, questAcceptPending = false, false
		table.clear(trackedAliveSet)
		levelState = LEVEL_STATES.CHECK_QUEST
		cleanup()

		activeMode = mode
		if ui and ui.setToggleState then
			for k in pairs(MODE_LABEL) do ui.setToggleState(k, k == mode, true) end
		end
		if ui and ui.setFarmStatus then ui.setFarmStatus("") end
		if not mode then return end

		if ui and ui.setFeature then ui.setFeature(MODE_LABEL[mode], true) end
		if type(Hooks) == "table" and type(Hooks.onFarmStart) == "function" then
			pcall(Hooks.onFarmStart, mode, token, MODE_LABEL[mode] or mode)
		end

		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
			end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function()
			while token == modeToken and gui.Parent do
				pcall(stepLevel, select(3, getParts()), token)
				task.wait(0.08)
			end
		end)
		task.spawn(function()
			while token == modeToken and gui.Parent do
				pcall(fastAttack)
				task.wait()
			end
		end)
	end

	local function modeCallback(mode)
		return function(on)
			if on then setMode(mode) elseif activeMode == mode then setMode(nil) end
		end
	end

	-- Tương thích ngược cho các module khác trong OTF-HUB loader
	V.invoke = invokeComm
	V.report = function(key, ok, res)
		local text = (ok and "" or "ERR ") .. tostring(res)
		if V.reply[key] == text then return end
		V.reply[key] = text
		print("[OTF][" .. tostring(key) .. "] " .. text)
	end
	V.has = function(name)
		local char, pack = player.Character, player:FindFirstChild("Backpack")
		return (char and char:FindFirstChild(name)) ~= nil or (pack and pack:FindFirstChild(name)) ~= nil
	end
	V.raceName = function()
		local ok, race = pcall(function() return player.Data.Race.Value end)
		return (ok and race ~= "") and tostring(race) or nil
	end
	V.findNpc = function(from, word)
		local best, bestDist, lower = nil, math.huge, string.lower(tostring(word))
		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			for _, npc in ipairs(holder and holder:GetChildren() or {}) do
				if npc:IsA("PVInstance") and string.find(string.lower(npc.Name), lower, 1, true) then
					local d = (npc:GetPivot().Position - from).Magnitude
					if d < bestDist then best, bestDist = npc:GetPivot().Position, d end
				end
			end
		end
		return best
	end
	V.isBoss = isBossName
	V.ensureHaki = ensureHaki
	V.click = clickTool
	V.sendHits = sendHits
	V.checkDamage = checkDamage
	V.stopAura = function(root) if root then clearForces(root) end end
	V.dry = function() return false end

	ctx.farm = {
		getSea = getSea,
		getParts = getParts,
		cleanName = cleanName,
		isBossName = isBossName,
		nameIn = nameIn,
		isTarget = isTarget,
		findMob = findMob,
		findSpots = findSpots,
		hover = hover,
		engage = engageLevelMob,
		leaveCombat = resetCombat,
		setStatus = setStatus,
		equipWeapon = equipWeapon,
		equipSpecificTool = equipSpecificTool,
		findToolByKind = findToolByKind,
		setMode = setMode,
		modeCallback = modeCallback,
		shown = shown,
		onExternalMode = function() end,
		setWaitHeight = function(h) if type(h) == "number" and h >= 0 then WAIT_HEIGHT = h end end,
		getWaitSpot = function() return safeWaitPos end,
	}

	if farmPage and ui then
		ui.createCycle(farmPage, "Farm Weapon", WEAPON.Order, 0, function(kind) V.weapon = kind end)
		ui.createToggle(farmPage, "Level", MODE_LABEL.Level or "Auto Farm Level", 1, modeCallback("Level"))
		ui.createToggle(farmPage, "MeleeFarm", "MELEE FARM", 1.2, function(on)
			V.meleeFarmEnabled = on
			lastEquipAt = 0
			if ui.setFeature then ui.setFeature("MELEE FARM", on) end
		end)
		ui.createToggle(farmPage, "AttackAura", "ATTACK AURA", 1.4, function(on)
			V.attackAuraEnabled = on
			if ui.setFeature then ui.setFeature("ATTACK AURA", on) end
		end)
		ui.createToggle(farmPage, "AutoClick", "AUTO CLICK", 1.6, function(on)
			V.autoClickEnabled = on
			if ui.setFeature then ui.setFeature("AUTO CLICK", on) end
		end)
		ui.createToggle(farmPage, "GatherMobs", "GOM QUÁI", 2, function(on)
			V.gatherEnabled = on
			if ui.setFeature then ui.setFeature("GOM QUÁI", on) end
			if not on then gatherModule.cleanup() end
		end)
	end

	if gui and gui.Destroying then
		gui.Destroying:Connect(function() setMode(nil) end)
	end
end
