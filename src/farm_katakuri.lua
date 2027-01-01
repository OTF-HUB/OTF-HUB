return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")
	local VirtualUser = game:GetService("VirtualUser")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local page = (ctx.pages and ctx.pages["Katakuri"]) or ctx.pages["Farm"]

	local SPEED, HEIGHT, WAIT_HEIGHT = 250, 30, 60
	local ARRIVE_DIST, SPOT_DWELL = 12, 4
	local ATTACK_DELAY, ATTACK_MAX_EXTRA = 0.045, 6
	local GATHER_RADIUS, GATHER_MAX, GATHER_SPACING = 160, 8, 4.5
	local BV_NAME = "OTF_Cake_BV"

	local ZONE_CAKE = {
		Default = CFrame.new(-2099, 70, -12142),
		Names = { "Cookie Crafter", "Cake Guard", "Baking Staff", "Head Baker" },
	}
	local SUMMON = {
		Args = { "CakePrinceSpawner" },
		Cooldown = 10,
		Bosses = { "Cake Prince", "Dough King", "Katakuri" },
	}

	local enabled, token = false, 0
	local summonToken = 0
	local noclipConn, beatConn
	local anchorCFrame, anchorMob, anchorPos, spotPos, spotSince, safeWaitPos
	local spotList, spotAt, spotIndex = {}, 0, 1
	local changed = {}
	local nextAttackAt, lastEquipAt, lastHitSentAt = 0, 0, 0
	local adaptiveDelay = ATTACK_DELAY
	local gatherRecords, gatherActive, gatherBanned = {}, {}, setmetatable({}, { __mode = "k" })
	local lastGatherTick, lastClaimAt, ownerWorks = 0, 0, false

	local function setStatus(text)
		if ui and ui.setFarmStatus then ui.setFarmStatus(text) end
		if ui and ui.refreshActive then ui.refreshActive() end
	end

	local function cleanName(n) return (n:gsub("%s*%[.-%]", ""):gsub("%s+$", "")) end
	local function isBossName(rawName)
		if rawName:find("Boss%]") ~= nil then return true end
		local low = string.lower(rawName)
		for _, b in ipairs(SUMMON.Bosses) do
			if string.find(low, string.lower(b), 1, true) then return true end
		end
		return false
	end
	local function nameIn(rawName, list)
		local low = string.lower(cleanName(rawName))
		for _, t in ipairs(list) do
			if string.find(low, string.lower(t), 1, true) then return true end
		end
		return false
	end

	local function getParts()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then return char, hum, root end
	end

	local function alive(m)
		if not (m and m.Parent) then return false end
		local hum = m:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0 and m:FindFirstChild("HumanoidRootPart") ~= nil
	end

	local function findMob(from)
		local folder = workspace:FindFirstChild("Enemies")
		local best, bestDist = nil, math.huge
		-- Ưu tiên boss Katakuri / Cake Prince / Dough King nếu đang spawn
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if alive(m) and nameIn(m.Name, SUMMON.Bosses) then
				local d = (m.HumanoidRootPart.Position - from).Magnitude
				if d < bestDist then best, bestDist = m, d end
			end
		end
		if best then return best end
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if alive(m) and not isBossName(m.Name) and nameIn(m.Name, ZONE_CAKE.Names) then
				local d = (m.HumanoidRootPart.Position - from).Magnitude
				if d < bestDist then best, bestDist = m, d end
			end
		end
		return best
	end

	local function findSpots()
		if os.clock() - spotAt <= 5 and #spotList > 0 then return spotList end
		spotAt = os.clock()
		local spots = {}
		local origin = workspace:FindFirstChild("_WorldOrigin")
		local spawns = origin and origin:FindFirstChild("EnemySpawns")
		for _, s in ipairs(spawns and spawns:GetChildren() or {}) do
			if s:IsA("PVInstance") and not isBossName(s.Name) and nameIn(s.Name, ZONE_CAKE.Names) then
				table.insert(spots, s:GetPivot().Position)
			end
		end
		if #spots == 0 then table.insert(spots, ZONE_CAKE.Default.Position) end
		spotList = spots
		return spots
	end

	local function releaseMob(mob)
		local rec = gatherRecords[mob]
		if not rec then return end
		gatherRecords[mob] = nil
		pcall(function()
			local hrp = mob:FindFirstChild("HumanoidRootPart")
			local hum = mob:FindFirstChildOfClass("Humanoid")
			for _, name in ipairs({ "OTF_GatherAlign", "OTF_GatherAtt" }) do
				local o = hrp and hrp:FindFirstChild(name)
				if o then o:Destroy() end
			end
			if hum then hum.WalkSpeed, hum.JumpPower = rec.walkSpeed, rec.jumpPower end
			if hrp then hrp.CanCollide = rec.canCollide end
		end)
	end

	local function cleanupGather()
		for mob in pairs(gatherRecords) do releaseMob(mob) end
		table.clear(gatherRecords)
		table.clear(gatherActive)
	end

	local function updateGather(centerPos, anchor)
		local V = ctx.V
		if not (V and V.gatherEnabled) or not centerPos or not alive(anchor) or isBossName(anchor.Name) then
			cleanupGather()
			return
		end
		local now = os.clock()
		if now - lastGatherTick < 0.12 then return end
		lastGatherTick = now

		if now - lastClaimAt >= 1 then
			lastClaimAt = now
			if type(sethiddenproperty) == "function" then pcall(sethiddenproperty, player, "SimulationRadius", math.huge) end
			if type(setsimulationradius) == "function" then pcall(setsimulationradius, math.huge, math.huge) end
		end

		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		local candidates = {}
		for _, m in ipairs(folder:GetChildren()) do
			if m ~= anchor and alive(m) and not isBossName(m.Name) and nameIn(m.Name, ZONE_CAKE.Names) then
				local dist = (m.HumanoidRootPart.Position - centerPos).Magnitude
				if dist <= GATHER_RADIUS then table.insert(candidates, { mob = m, dist = dist }) end
			end
		end
		table.sort(candidates, function(a, b) return a.dist < b.dist end)

		releaseMob(anchor)
		local keep = {}
		table.clear(gatherActive)
		local count = math.min(#candidates, GATHER_MAX)
		for i = 1, count do
			local mob = candidates[i].mob
			if (gatherBanned[mob] or 0) <= now then
				local angle = (i / count) * math.pi * 2
				local slot = centerPos + Vector3.new(math.cos(angle) * GATHER_SPACING, 0, math.sin(angle) * GATHER_SPACING)
				local okPull = false
				pcall(function()
					local hrp, hum = mob.HumanoidRootPart, mob.Humanoid
					local owned = true
					if type(isnetworkowner) == "function" then
						local ok, res = pcall(isnetworkowner, hrp)
						if ok then owned = res == true; if owned then ownerWorks = true end end
					end
					if not owned and ownerWorks then releaseMob(mob); return end
					local rec = gatherRecords[mob]
					if not rec then
						rec = { walkSpeed = hum.WalkSpeed, jumpPower = hum.JumpPower, canCollide = hrp.CanCollide, origin = hrp.Position, bad = 0, since = now }
						gatherRecords[mob] = rec
					end
					if rec.lastSlot and now - rec.since > 0.6 and (hrp.Position - rec.lastSlot).Magnitude > 25 then rec.bad += 1 end
					if rec.bad >= 5 or (rec.origin - slot).Magnitude > GATHER_RADIUS + 80 then
						releaseMob(mob); gatherBanned[mob] = now + 5; return
					end
					hum.WalkSpeed, hum.JumpPower, hrp.CanCollide = 0, 0, false
					local att = hrp:FindFirstChild("OTF_GatherAtt") or Instance.new("Attachment")
					att.Name, att.Parent = "OTF_GatherAtt", hrp
					local align = hrp:FindFirstChild("OTF_GatherAlign") or Instance.new("AlignPosition")
					align.Name, align.Mode, align.Attachment0, align.MaxForce, align.Responsiveness, align.Parent =
						"OTF_GatherAlign", Enum.PositionAlignmentMode.OneAttachment, att, 1e5, 60, hrp
					align.Position = slot
					if (hrp.Position - slot).Magnitude > 10 then hrp.CFrame = CFrame.new(slot) end
					hrp.AssemblyLinearVelocity = Vector3.zero
					rec.lastSlot = slot
					okPull = true
				end)
				if okPull then keep[mob] = true; table.insert(gatherActive, mob) end
			end
		end
		for mob in pairs(gatherRecords) do
			if not keep[mob] or not alive(mob) then releaseMob(mob) end
		end
	end

	local function equipWeapon()
		local char, hum = getParts()
		if not char then return nil end
		local V = ctx.V
		local wanted = (V and (V.override or V.weapon)) or "Melee"
		local pack = player:FindFirstChild("Backpack")
		local function findTool(kind)
			for _, holder in ipairs({ char, pack }) do
				for _, t in ipairs(holder and holder:GetChildren() or {}) do
					if t:IsA("Tool") and t.ToolTip == kind then return t end
				end
			end
		end
		local tool = findTool(wanted) or findTool("Melee")
		if tool and tool.Parent ~= char and os.clock() - lastEquipAt >= 0.3 then
			lastEquipAt = os.clock()
			pcall(function() hum:EquipTool(tool) end)
		end
		return tool
	end

	local function fastAttack()
		if not enabled then return end
		local now = os.clock()
		if now < nextAttackAt then return end
		local _, _, root = getParts()
		if not root then return end
		local target = alive(anchorMob) and anchorMob or findMob(root.Position)
		if not target then return end
		local tRoot = target:FindFirstChild("HumanoidRootPart")
		if not tRoot or (tRoot.Position - root.Position).Magnitude > 85 then return end
		local tool = equipWeapon()
		if not tool then return end

		nextAttackAt = now + adaptiveDelay
		pcall(function() tool:Activate() end)
		pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new()) end)

		if now - lastHitSentAt < math.max(0.035, adaptiveDelay * 0.8) then return end
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		if not net then return end
		lastHitSentAt = now

		local batch = {}
		for _, m in ipairs(gatherActive) do
			if m ~= target and alive(m) then
				table.insert(batch, { m, m.HumanoidRootPart })
				if #batch >= ATTACK_MAX_EXTRA then break end
			end
		end
		pcall(function()
			local atk = net:FindFirstChild("RE/RegisterAttack")
			if atk then atk:FireServer(adaptiveDelay) end
			local sender = getrenv()._G.SendHitsToServer
			if type(sender) == "function" then
				sender(tRoot, batch)
			else
				local hit = net:FindFirstChild("RE/RegisterHit")
				if hit then hit:FireServer(tRoot, batch) end
			end
		end)
	end

	local function hover(root, goal)
		local p = goal.Position
		local pos = Vector3.new(p.X, math.max(p.Y, 12), p.Z)
		anchorCFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
		return (root.Position - pos).Magnitude <= ARRIVE_DIST
	end

	local function onHeartbeat(dt)
		if not enabled then return end
		pcall(function()
			local _, hum, root = getParts()
			if not root then return end
			if hum.Sit then hum.Sit = false end
			local bv = root:FindFirstChild(BV_NAME) or Instance.new("BodyVelocity")
			bv.Name, bv.Velocity, bv.MaxForce, bv.Parent = BV_NAME, Vector3.zero, Vector3.new(1e5, 1e5, 1e5), root
			root.AssemblyLinearVelocity = Vector3.zero
			if anchorCFrame then
				local pos, goal = root.Position, anchorCFrame.Position
				local delta = goal - pos
				local step = math.min(delta.Magnitude, SPEED * math.min(dt, 0.1))
				local nextPos = delta.Magnitude > 0.05 and pos + delta.Unit * step or goal
				root.CFrame = CFrame.new(nextPos) * anchorCFrame.Rotation
			end
		end)
	end

	local function cleanup()
		anchorCFrame, anchorMob, anchorPos, spotPos, spotSince = nil, nil, nil, nil, nil
		cleanupGather()
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		if beatConn then beatConn:Disconnect(); beatConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
		local _, _, root = getParts()
		local bv = root and root:FindFirstChild(BV_NAME)
		if bv then bv:Destroy() end
	end

	local function step()
		local _, _, root = getParts()
		if not root then setStatus("Cake: chờ hồi sinh"); return end
		if anchorMob and not alive(anchorMob) then
			releaseMob(anchorMob)
			anchorMob, anchorPos = nil, nil
		end
		anchorMob = anchorMob or findMob(root.Position)
		if not anchorMob then
			cleanupGather()
			local spots = findSpots()
			spotPos = spots[(spotIndex - 1) % #spots + 1]
			hover(root, CFrame.new(spotPos + Vector3.new(0, WAIT_HEIGHT, 0)))
			spotSince = spotSince or os.clock()
			if os.clock() - spotSince > SPOT_DWELL * 2.5 then spotIndex += 1; spotSince = nil end
			setStatus("HighWait: Cake Island")
			return
		end
		spotSince, safeWaitPos = nil, anchorMob.HumanoidRootPart.Position
		local p = anchorMob.HumanoidRootPart.Position
		if isBossName(anchorMob.Name) or not anchorPos or (p - anchorPos).Magnitude > 30 then anchorPos = p end
		updateGather(anchorPos, anchorMob)
		local there = hover(root, CFrame.new(anchorPos + Vector3.new(0, HEIGHT, 0)))
		setStatus((there and "HoverFarm: " or "MoveMob: ") .. cleanName(anchorMob.Name))
	end

	local function setCakeEnabled(on)
		token += 1
		local myToken = token
		enabled = false
		cleanup()
		if not on then setStatus(""); return end
		enabled = true
		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
			end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function()
			while enabled and myToken == token and gui.Parent do
				pcall(step)
				task.wait(0.08)
			end
		end)
		task.spawn(function()
			while enabled and myToken == token and gui.Parent do
				pcall(fastAttack)
				task.wait(0.025)
			end
		end)
	end

	ui.createSection(page, "Katakuri", 10)
	ui.createToggle(page, "Cake", (ctx.MODE_LABEL and ctx.MODE_LABEL.Cake) or "Farm Katakuri", 12, setCakeEnabled)
	ui.createToggle(page, "Summon", "Summon Katakuri", 13, function(on)
		summonToken += 1
		local t = summonToken
		if on then
			task.spawn(function()
				while t == summonToken and gui.Parent do
					local remote = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("CommF_")
					if remote then pcall(function() remote:InvokeServer(unpack(SUMMON.Args)) end) end
					task.wait(SUMMON.Cooldown)
				end
			end)
		end
	end)

	gui.Destroying:Connect(function() setCakeEnabled(false) end)
	ctx.farmKatakuri = { setEnabled = setCakeEnabled, isEnabled = function() return enabled end }
end
