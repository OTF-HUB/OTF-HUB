return function(ctx)
	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V

	local page = ui.createTab("🎉", "Event")
	local tokens = {}

	local statusLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "Event: Sẵn sàng", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 55,
	}, page)

	local function note(text)
		statusLabel.Text = "Event: " .. text
		print("[OTF][Event] " .. text)
	end

	local function loopToggle(key, label, order, delay, fn)
		ui.createToggle(page, key, label, order, function(on)
			tokens[key] = (tokens[key] or 0) + 1
			local token = tokens[key]
			ui.setFeature(label, on)
			if not on then return end
			task.spawn(function()
				while token == tokens[key] and gui.Parent do
					local ok, err = pcall(fn)
					if not ok then note(label .. " lỗi: " .. tostring(err)) end
					task.wait(delay)
				end
			end)
		end)
	end

	loopToggle("AutoChest", "Auto Collect Chests", 2, 0.8, function()
		local _, _, root = farm.getParts()
		if not root then return end
		local nearest, bestDist = nil, 220
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("BasePart") and string.find(string.lower(obj.Name), "chest") then
				local d = (obj.Position - root.Position).Magnitude
				if d < bestDist then nearest, bestDist = obj, d end
			end
		end
		if nearest then
			farm.hover(root, nearest.CFrame + Vector3.new(0, 2, 0))
			note("Đang gom rương (" .. math.floor(bestDist) .. "m)")
		end
	end)

	loopToggle("AutoFruit", "Auto Store / Grab Fruit", 3, 4, function()
		local char = player.Character
		local pack = player:FindFirstChild("Backpack")
		for _, holder in ipairs({ char, pack }) do
			for _, tool in ipairs(holder and holder:GetChildren() or {}) do
				if tool:IsA("Tool") and string.find(string.lower(tool.Name), "fruit") then
					pcall(function()
						RS.Remotes.CommF_:InvokeServer("StoreFruit", tool:GetAttribute("OriginalName") or tool.Name, tool)
					end)
				end
			end
		end
	end)

	loopToggle("AutoFactory", "Auto Factory Raid", 4, 3, function()
		if farm.getSea() ~= 2 then note("Cần ở Sea 2") return end
		local ok = farm.engage and pcall(function()
			local _, _, root = farm.getParts()
			if not root then return end
			local core = workspace:FindFirstChild("Enemies") and workspace.Enemies:FindFirstChild("Core")
			if core and core:FindFirstChild("HumanoidRootPart") then
				farm.hover(root, core.HumanoidRootPart.CFrame + Vector3.new(0, 18, 0))
				local tool = farm.equipWeapon(false)
				if tool then V.click(tool) end
				note("Đang đánh Core")
			else
				note("Chờ Factory Core")
			end
		end)
		if not ok then note("Không tìm thấy Core") end
	end)

	local hopBtn = ui.tapButton(page, "Hop Server (Tìm Event / Boss)", {
		Size = UDim2.new(1, -8, 0, 38),
		LayoutOrder = 5,
		BackgroundColor3 = Theme.Glass,
		BackgroundTransparency = 0.45,
	})
	ui.corner(hopBtn, 12)
	hopBtn.Activated:Connect(function()
		note("Đang tìm server mới...")
		pcall(function()
			game:GetService("TeleportService"):Teleport(game.PlaceId, player)
		end)
	end)

	gui.Destroying:Connect(function()
		for k in pairs(tokens) do tokens[k] += 1 end
	end)
end
