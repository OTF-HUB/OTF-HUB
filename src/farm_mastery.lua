return function(ctx)
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")

	local player = ctx.player
	local gui = ctx.gui
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V
	local page = (ctx.pages and ctx.pages["Mastery"]) or ctx.pages["Farm"]

	if not (farm and V) then print("[OTF][Mastery] thiếu ctx.farm / ctx.V — nạp farm.lua trước") return end

	local SPEED, HEIGHT, WAIT_HEIGHT = 250, 30, 60
	local ARRIVE_DIST = 12
	local HIT_DIST = 70 -- trùng MAX_HIT_DIST của farm.lua
	local ATTACK_DELAY, ATTACK_MAX_EXTRA = 0.2, 6 -- trùng nhịp fastAttack của farm.lua
	local BV_NAME = "OTF_Mastery_BV"

	local activeKind, token = nil, 0
	local echoGuard = false
	local anchorCFrame, anchorMob, anchorPos
	local noclipConn, beatConn
	local changed = {}
	local nextAttackAt, lastHitSentAt = 0, 0
	local adaptiveDelay = ATTACK_DELAY

	local function setStatus(text)
		if ui and ui.setFarmStatus then ui.setFarmStatus(text) end
		if ui and ui.refreshActive then ui.refreshActive() end
	end
	local function alive(m)
		if not (m and m.Parent) then return false end
		local hum = m:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0 and m:FindFirstChild("HumanoidRootPart") ~= nil
	end
	local function hoverLook(root, pos, lookTarget)
		local clamped = Vector3.new(pos.X, math.max(pos.Y, 12), pos.Z)
		if (lookTarget - clamped).Magnitude < 0.1 then lookTarget = clamped + Vector3.new(0, 0, -1) end
		anchorCFrame = CFrame.lookAt(clamped, lookTarget)
		return (root.Position - clamped).Magnitude <= ARRIVE_DIST
	end
	local function onHeartbeat(dt)
		if not activeKind then return end
		pcall(function()
			local _, hum, root = farm.getParts()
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
	local function fastAttack()
		if not activeKind or not anchorMob then return end
		local now = os.clock()
		if now < nextAttackAt then return end
		local _, _, root = farm.getParts()
		if not root or not alive(anchorMob) then return end
		local tRoot = anchorMob:FindFirstChild("HumanoidRootPart")
		if not tRoot or (tRoot.Position - root.Position).Magnitude > HIT_DIST then return end
		local tool = farm.equipSpecificTool(farm.findToolByKind(activeKind))
		if not tool or tool.Parent ~= player.Character then return end -- chờ cầm xong mới đánh
		nextAttackAt = now + adaptiveDelay
		V.click(tool) -- auto click có nhịp, dùng chung throttle với farm.lua
		if activeKind ~= "Sword" then return end -- Fruit/Gun: mastery qua click, không gửi hit cận chiến (giữ đúng hành vi cũ)
		if now - lastHitSentAt < math.max(0.03, adaptiveDelay * 0.8) then return end
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		if not net then return end
		lastHitSentAt = now
		local batch = {} -- quái thường quanh TARGET ăn theo hit, đúng như fastAttack cũ của farm.lua
		local folder = workspace:FindFirstChild("Enemies")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if m ~= anchorMob and alive(m) and not farm.isBossName(m.Name) and (m.HumanoidRootPart.Position - root.Position).Magnitude <= HIT_DIST then
				table.insert(batch, { m, m.HumanoidRootPart })
				if #batch >= ATTACK_MAX_EXTRA then break end
			end
		end
		pcall(function()
			local atk = net:FindFirstChild("RE/RegisterAttack")
			if atk then atk:FireServer(adaptiveDelay) end
			local okEnv, send = pcall(function() return getrenv()._G.SendHitsToServer end)
			send = (okEnv and type(send) == "function") and send or nil
			local hit = net:FindFirstChild("RE/RegisterHit")
			if send then
				local ok, err = pcall(send, tRoot, batch)
				if not ok then if hit then hit:FireServer(tRoot, batch) end; print("[OTF][Mastery] SendHits " .. tostring(err)) end
			else
				if hit then hit:FireServer(tRoot, batch) end
			end
		end)
	end
	local function step()
		local _, _, root = farm.getParts()
		if not root then setStatus("Mastery " .. tostring(activeKind) .. ": chờ hồi sinh"); return end
		if anchorMob and not alive(anchorMob) then anchorMob, anchorPos = nil, nil end
		local tool = farm.findToolByKind(activeKind)
		if not tool then setStatus("Mastery " .. activeKind .. ": không có vũ khí " .. activeKind); return end
		local filter = function(m) return not farm.isBossName(m.Name) end
		local m = anchorMob or farm.findMob(filter, root.Position, math.huge)
		if not m then
			farm.gatherCleanup()
			local waitPos = farm.getWaitSpot() or root.Position
			hoverLook(root, waitPos + Vector3.new(0, WAIT_HEIGHT, 0), waitPos)
			setStatus("Mastery " .. activeKind .. ": HighWait")
			return
		end
		anchorMob = m
		local p = m.HumanoidRootPart.Position
		-- quái đã khóa thì giữ tâm gom; chưa khóa thì bám vị trí thật (đúng engine farm.lua)
		anchorPos = (farm.isMobLocked(m) and anchorPos) or p
		farm.gatherUpdate(anchorPos, m, filter) -- dùng lại engine gom spec VI, tôn trọng toggle GOM QUÁI
		local spot = farm.gatherPoint() or anchorPos
		hoverLook(root, spot + Vector3.new(0, HEIGHT, 0), spot)
		setStatus("Mastery " .. activeKind .. ": " .. farm.cleanName(m.Name) .. (V.gatherEnabled and (" gom " .. tostring(V.gom or "-")) or ""))
	end
	local function stopKind()
		token += 1
		activeKind = nil
		anchorCFrame, anchorMob, anchorPos = nil, nil, nil
		farm.gatherCleanup()
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		if beatConn then beatConn:Disconnect(); beatConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
		local _, _, root = farm.getParts()
		local bv = root and root:FindFirstChild(BV_NAME)
		if bv then bv:Destroy() end
		setStatus("")
	end
	local function startKind(kind)
		token += 1
		local myToken = token
		activeKind, anchorMob, anchorPos = kind, nil, nil
		adaptiveDelay = ATTACK_DELAY
		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
			end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function()
			while activeKind == kind and myToken == token and gui.Parent do
				local ok, err = pcall(step)
				if not ok then print("[OTF][Mastery] Step " .. tostring(err)) end
				task.wait(0.08)
			end
		end)
		task.spawn(function()
			while activeKind == kind and myToken == token and gui.Parent do
				local ok, err = pcall(fastAttack)
				if not ok then print("[OTF][Mastery] Attack " .. tostring(err)) end
				task.wait()
			end
		end)
	end
	-- bật kind: gọi setMode(nil) của farm.lua để tắt mode nội bộ; setMode lật mọi toggle
	-- trong MODE_LABEL (kể cả toggle này) — echoGuard nuốt echo về chính mình, rồi lật lại
	local function toggleCb(kind) return function(on)
		if on then
			if activeKind == kind then return end -- đang chạy: chỉ echo visual, không chạy lại
			echoGuard = true
			farm.setMode(nil, true)
			echoGuard = false
			if activeKind and activeKind ~= kind then stopKind() end -- kind khác đang chạy: echo có thể bị nuốt, dừng tay
			startKind(kind)
			ui.setToggleState("Mastery" .. kind, true, true)
		elseif not echoGuard then
			if activeKind == kind then stopKind() end
		end
	end end

	ui.createSection(page, "Mastery Farm", 19)
	ui.createToggle(page, "MasteryFruit", (ctx.MODE_LABEL and ctx.MODE_LABEL.MasteryFruit) or "MASTERY FRUIT", 22, toggleCb("Fruit"))
	ui.createToggle(page, "MasteryGun", (ctx.MODE_LABEL and ctx.MODE_LABEL.MasteryGun) or "MASTERY GUN", 23, toggleCb("Gun"))
	ui.createToggle(page, "MasterySword", (ctx.MODE_LABEL and ctx.MODE_LABEL.MasterySword) or "MASTERY SWORD", 25, toggleCb("Sword"))

	gui.Destroying:Connect(function() if activeKind then stopKind() end end)
	ctx.farmMastery = {
		setEnabled = function(on, kind)
			if on then toggleCb(kind or "Sword")(true)
			elseif not echoGuard and activeKind then stopKind() end
		end,
		isEnabled = function() return activeKind ~= nil end,
	}
end
