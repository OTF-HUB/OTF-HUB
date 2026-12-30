return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V

	local espPage = ctx.pages["ESP"]
	local pvpPage = ui.createTab("⚔️", "PvP")

	local state = {
		playerEsp = false,
		fruitEsp = false,
		chestEsp = false,
		aimbot = false,
		hitBox = false,
		aura = false,
		hitSize = 18,
		aimRange = 350,
	}

	local espObjects = {}
	local function clearEsp()
		for _, obj in ipairs(espObjects) do
			pcall(function() obj:Destroy() end)
		end
		table.clear(espObjects)
	end

	local function makeTag(parent, text, color)
		local bb = ui.make("BillboardGui", {
			Size = UDim2.fromOffset(140, 28),
			StudsOffset = Vector3.new(0, 3.2, 0),
			AlwaysOnTop = true,
		}, parent)
		ui.make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.35,
			BackgroundColor3 = Theme.Bg,
			Text = text,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = color or Theme.Text,
			TextStrokeTransparency = 0.4,
		}, bb)
		table.insert(espObjects, bb)
		return bb
	end

	local function refreshEsp()
		clearEsp()
		if state.playerEsp then
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player and p.Character then
					local root = p.Character:FindFirstChild("HumanoidRootPart")
					local hum = p.Character:FindFirstChildOfClass("Humanoid")
					if root and hum and hum.Health > 0 then
						local dist = 0
						local _, _, myRoot = farm.getParts()
						if myRoot then dist = math.floor((root.Position - myRoot.Position).Magnitude) end
						makeTag(root, string.format("%s [%dHP | %dm]", p.DisplayName, math.floor(hum.Health), dist), Theme.Active)
					end
				end
			end
		end
		if state.fruitEsp then
			for _, obj in ipairs(workspace:GetChildren()) do
				if obj:IsA("Tool") and string.find(string.lower(obj.Name), "fruit") then
					local handle = obj:FindFirstChild("Handle")
					if handle then makeTag(handle, "🍎 " .. obj.Name, Theme.Online) end
				end
			end
		end
		if state.chestEsp then
			for _, obj in ipairs(workspace:GetDescendants()) do
				if obj:IsA("BasePart") and string.find(string.lower(obj.Name), "chest") then
					makeTag(obj, "📦 Chest", Color3.fromRGB(250, 204, 21))
				end
			end
		end
	end

	local function getClosestEnemy(maxDist)
		local _, _, myRoot = farm.getParts()
		if not myRoot then return nil end
		local best, bestDist = nil, maxDist or state.aimRange
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player and p.Character then
				local root = p.Character:FindFirstChild("HumanoidRootPart")
				local hum = p.Character:FindFirstChildOfClass("Humanoid")
				if root and hum and hum.Health > 0 then
					local d = (root.Position - myRoot.Position).Magnitude
					if d < bestDist then best, bestDist = root, d end
				end
			end
		end
		return best
	end

	local function applyHitBox()
		if not state.hitBox then return end
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player and p.Character then
				local root = p.Character:FindFirstChild("HumanoidRootPart")
				if root then
					pcall(function()
						root.Size = Vector3.new(state.hitSize, state.hitSize, state.hitSize)
						root.Transparency = 0.75
						root.CanCollide = false
					end)
				end
			end
		end
	end

	local pvpStatus = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "PvP: Sẵn sàng",
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 99, ZIndex = 55,
	}, pvpPage)

	ui.createToggle(espPage, "EspPlayer", "ESP Players", 1, function(on)
		state.playerEsp = on
		ui.setFeature("ESP Players", on)
		refreshEsp()
	end)
	ui.createToggle(espPage, "EspFruit", "ESP Fruits", 2, function(on)
		state.fruitEsp = on
		ui.setFeature("ESP Fruits", on)
		refreshEsp()
	end)
	ui.createToggle(espPage, "EspChest", "ESP Chests", 3, function(on)
		state.chestEsp = on
		ui.setFeature("ESP Chests", on)
		refreshEsp()
	end)

	ui.createCycle(pvpPage, "Hitbox Size", { "10", "18", "26", "34" }, 1, function(val)
		state.hitSize = tonumber(val) or 18
		applyHitBox()
	end, 2)
	ui.createToggle(pvpPage, "HitBox", "Expand Hitbox", 2, function(on)
		state.hitBox = on
		ui.setFeature("Expand Hitbox", on)
		applyHitBox()
	end)
	ui.createToggle(pvpPage, "Aimbot", "PvP Aimbot / Lock", 3, function(on)
		state.aimbot = on
		ui.setFeature("PvP Aimbot", on)
	end)
	ui.createToggle(pvpPage, "Aura", "PvP Aura Attack", 4, function(on)
		state.aura = on
		ui.setFeature("PvP Aura", on)
		V.raidAura = on
	end)

	local lastEspAt, lastHitAt = 0, 0
	local loopConn = RunService.RenderStepped:Connect(function()
		if not gui.Parent then return end
		local now = os.clock()
		if now - lastEspAt > 1.5 and (state.playerEsp or state.fruitEsp or state.chestEsp) then
			lastEspAt = now
			pcall(refreshEsp)
		end
		if now - lastHitAt > 1.0 and state.hitBox then
			lastHitAt = now
			pcall(applyHitBox)
		end
		if state.aimbot then
			local target = getClosestEnemy(state.aimRange)
			local cam = workspace.CurrentCamera
			if target and cam then
				cam.CFrame = CFrame.lookAt(cam.CFrame.Position, target.Position)
				pvpStatus.Text = "PvP: Đang khóa " .. target.Parent.Name
			else
				pvpStatus.Text = "PvP: Không có mục tiêu gần"
			end
		end
		if state.aura then
			local target = getClosestEnemy(80)
			local tool = farm.equipWeapon and farm.equipWeapon(false)
			if target and tool and V.click then
				pcall(V.click, tool)
				if V.sendHits then pcall(V.sendHits, target, {}) end
			end
		end
	end)

	gui.Destroying:Connect(function()
		loopConn:Disconnect()
		clearEsp()
	end)
end
