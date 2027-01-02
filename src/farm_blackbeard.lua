return function(ctx)
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")

	local player = ctx.player
	local gui = ctx.gui
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V
	local page = (ctx.pages and ctx.pages["Blackbeard"]) or ctx.pages["Farm"]

	if not (farm and V) then print("[OTF][Blackbeard] thiếu ctx.farm / ctx.V — nạp farm.lua trước") return end

	local SPEED, HEIGHT, WAIT_HEIGHT = 250, 30, 60
	local ARRIVE_DIST = 12
	local HIT_DIST = 70 -- trùng MAX_HIT_DIST của farm.lua
	local ATTACK_DELAY, ATTACK_MAX_EXTRA = 0.2, 6 -- trùng nhịp fastAttack của farm.lua
	local BV_NAME = "OTF_Blackbeard_BV"
	local BOSS_NAMES = { "Darkbeard", "Blackbeard" }
	local BOSS_SPOT = Vector3.new(3779.6, 22.7, -3501.6) -- hang Râu Đen, giữ đúng điểm cũ trong farm.lua

	local enabled, token = false, 0
	local echoGuard = false
	local anchorCFrame, anchorMob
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
	local function hoverAt(root, goal)
		local p = goal.Position
		local pos = Vector3.new(p.X, math.max(p.Y, 12), p.Z)
		anchorCFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
		return (root.Position - pos).Magnitude <= ARRIVE_DIST
	end
	local function onHeartbeat(dt)
		if not enabled then return end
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
		if not enabled or not anchorMob then return end
		local now = os.clock()
		if now < nextAttackAt then return end
		local _, _, root = farm.getParts()
		if not root or not alive(anchorMob) then return end
		local tRoot = anchorMob:FindFirstChild("HumanoidRootPart")
		if not tRoot or (tRoot.Position - root.Position).Magnitude > HIT_DIST then return end
		local tool, kind = farm.equipWeapon(false) -- theo Farm Weapon của hub, fallback Melee
		if not tool or tool.Parent ~= player.Character then return end -- chờ cầm xong mới đánh
		nextAttackAt = now + adaptiveDelay
		V.click(tool) -- auto click có nhịp, dùng chung throttle với farm.lua
		if kind ~= "Melee" and kind ~= "Sword" then return end -- Fruit/Gun: chỉ auto click, không gửi hit cận chiến
		if now - lastHitSentAt < math.max(0.03, adaptiveDelay * 0.8) then return end
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		if not net then return end
		lastHitSentAt = now
		local batch = {} -- quái thường quanh boss ăn theo hit, đúng hành vi farm.lua cũ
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
				if not ok then if hit then hit:FireServer(tRoot, batch) end; print("[OTF][Blackbeard] SendHits " .. tostring(err)) end
			else
				if hit then hit:FireServer(tRoot, batch) end
			end
		end)
	end
	local function step()
		local _, _, root = farm.getParts()
		if not root then setStatus("Blackbeard: chờ hồi sinh"); return end
		if anchorMob and not alive(anchorMob) then anchorMob = nil end
		anchorMob = anchorMob or farm.findMob(function(m) return farm.nameIn(m.Name, BOSS_NAMES) end, root.Position, math.huge)
		if not anchorMob then
			hoverAt(root, CFrame.new(BOSS_SPOT + Vector3.new(0, WAIT_HEIGHT, 0)))
			setStatus("Blackbeard: HighWait (chờ boss)")
			return
		end
		-- boss không bao giờ bị khóa: mỗi nhịp lấy lại vị trí thật (đúng nhánh Blackbeard cũ trong step)
		local p = anchorMob.HumanoidRootPart.Position
		local there = hoverAt(root, CFrame.new(p + Vector3.new(0, HEIGHT, 0)))
		setStatus((there and "HoverFarm: " or "MoveMob: ") .. farm.cleanName(anchorMob.Name))
	end
	local function stopFarm()
		token += 1
		enabled = false
		anchorCFrame, anchorMob = nil, nil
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
	local function startFarm()
		token += 1
		local myToken = token
		enabled, anchorMob = true, nil
		adaptiveDelay = ATTACK_DELAY
		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end
			end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function()
			while enabled and myToken == token and gui.Parent do
				local ok, err = pcall(step)
				if not ok then print("[OTF][Blackbeard] Step " .. tostring(err)) end
				task.wait(0.08)
			end
		end)
		task.spawn(function()
			while enabled and myToken == token and gui.Parent do
				local ok, err = pcall(fastAttack)
				if not ok then print("[OTF][Blackbeard] Attack " .. tostring(err)) end
				task.wait()
			end
		end)
	end
	-- bật: gọi setMode(nil) của farm.lua để tắt mode nội bộ; setMode lật mọi toggle
	-- trong MODE_LABEL (kể cả toggle này) — echoGuard nuốt echo về chính mình, rồi lật lại
	local function setEnabled(on)
		if on then
			if enabled then return end
			echoGuard = true
			farm.setMode(nil, true)
			echoGuard = false
			startFarm()
			ui.setToggleState("Blackbeard", true, true)
		elseif not echoGuard then
			if enabled then stopFarm() end
		end
	end

	ui.createSection(page, "Râu Đen (Blackbeard)", 7)
	ui.createToggle(page, "Blackbeard", (ctx.MODE_LABEL and ctx.MODE_LABEL.Blackbeard) or "FARM RÂU ĐEN", 9, setEnabled)

	gui.Destroying:Connect(function() if enabled then stopFarm() end end)
	ctx.farmBlackbeard = { setEnabled = setEnabled, isEnabled = function() return enabled end }
end
