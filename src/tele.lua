return function(ctx)
	local Players = game:GetService("Players")
	local TweenService = game:GetService("TweenService")
	local RS = game:GetService("ReplicatedStorage")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local ui = ctx.ui
	local farm = ctx.farm
	local V = ctx.V

	local page = ui.createTab("🧭", "Tele")
	local teleToken = 0
	local activeTween, goalPos, statusLabel

	local function setTeleStatus(text)
		if statusLabel then statusLabel.Text = "Tele: " .. text end
		print("[OTF][Tele] " .. text)
	end

	local function stopTele()
		teleToken += 1
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		goalPos = nil
	end
	V.stopTele = stopTele

	local function getSeaData()
		local sea = farm.getSea()
		if sea == 1 then
			return {
				{ "Starter Island", Vector3.new(1059, 16, 1546) },
				{ "Jungle", Vector3.new(-1612, 37, 146) },
				{ "Pirate Village", Vector3.new(-1181, 4, 3804) },
				{ "Desert", Vector3.new(945, 21, 4373) },
				{ "Frozen Village", Vector3.new(1348, 87, -1325) },
				{ "Marine Fortress", Vector3.new(-5036, 315, -2980) },
				{ "Skylands", Vector3.new(-4869, 718, -2622) },
				{ "Prison", Vector3.new(4854, 6, 736) },
				{ "Colosseum", Vector3.new(-1428, 7, -3014) },
				{ "Magma Village", Vector3.new(-5231, 9, 8515) },
				{ "Underwater City", Vector3.new(61164, 12, 1567) },
				{ "Fountain City", Vector3.new(5127, 60, 4105) },
			}
		elseif sea == 2 then
			return {
				{ "Kingdom of Rose", Vector3.new(-11, 21, 130) },
				{ "Cafe", Vector3.new(-381, 73, 298) },
				{ "Green Zone", Vector3.new(-2448, 73, -3210) },
				{ "Graveyard", Vector3.new(-5411, 49, -742) },
				{ "Snow Mountain", Vector3.new(752, 408, -5277) },
				{ "Hot and Cold", Vector3.new(-6027, 15, -5071) },
				{ "Cursed Ship", Vector3.new(923, 126, 32853) },
				{ "Ice Castle", Vector3.new(6148, 294, -6741) },
				{ "Forgotten Island", Vector3.new(-3032, 318, -10075) },
				{ "Dark Arena", Vector3.new(3780, 23, -3502) },
			}
		else
			return {
				{ "Port Town", Vector3.new(-291, 44, 5580) },
				{ "Hydra Island", Vector3.new(5228, 604, 345) },
				{ "Great Tree", Vector3.new(2681, 1682, -7190) },
				{ "Floating Turtle", Vector3.new(-13274, 332, -7762) },
				{ "Haunted Castle", Vector3.new(-9515, 142, 6078) },
				{ "Sea of Treats", Vector3.new(-2099, 70, -12142) },
				{ "Tiki Outpost", Vector3.new(-16541, 55, 1052) },
			}
		end
	end

	local function travelTo(pos, label)
		if farm.setMode then farm.setMode(nil) end
		stopTele()
		teleToken += 1
		local mine = teleToken
		goalPos = pos
		setTeleStatus("Đang tới " .. label)

		task.spawn(function()
			while mine == teleToken and gui.Parent do
				local _, hum, root = farm.getParts()
				if not root then
					task.wait(0.3)
					continue
				end
				if hum and hum.Sit then hum.Sit = false end

				local dist = (root.Position - pos).Magnitude
				if dist <= 16 then
					if activeTween then activeTween:Cancel() activeTween = nil end
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
					setTeleStatus("Đã tới " .. label)
					return
				end

				for _, p in ipairs(player.Character and player.Character:GetDescendants() or {}) do
					if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
				end

				if not activeTween or activeTween.PlaybackState ~= Enum.PlaybackState.Playing then
					activeTween = TweenService:Create(
						root,
						TweenInfo.new(math.max(dist / 320, 0.08), Enum.EasingStyle.Linear),
						{ CFrame = CFrame.new(pos + Vector3.new(0, 4, 0)) }
					)
					activeTween:Play()
				end
				task.wait(0.1)
			end
		end)
	end

	local islands = getSeaData()
	local names = {}
	for _, item in ipairs(islands) do table.insert(names, item[1]) end
	local selectedIdx = 1

	ui.createCycle(page, "Island", names, 1, function(picked)
		for i, item in ipairs(islands) do
			if item[1] == picked then selectedIdx = i break end
		end
	end)

	local goBtn = ui.tapButton(page, "Tween tới đảo đã chọn", {
		Size = UDim2.new(1, -8, 0, 38),
		LayoutOrder = 2,
		BackgroundColor3 = Theme.Glass,
		BackgroundTransparency = 0.4,
	})
	ui.corner(goBtn, 12)
	goBtn.Activated:Connect(function()
		local item = islands[selectedIdx]
		if item then travelTo(item[2], item[1]) end
	end)

	local stopBtn = ui.tapButton(page, "Dừng Tele", {
		Size = UDim2.new(1, -8, 0, 36),
		LayoutOrder = 3,
		BackgroundColor3 = Theme.Bg,
		BackgroundTransparency = 0.35,
	})
	ui.corner(stopBtn, 12)
	stopBtn.Activated:Connect(function()
		stopTele()
		setTeleStatus("Đã dừng")
	end)

	local function seaBtn(text, placeId, order)
		local b = ui.tapButton(page, text, {
			Size = UDim2.new(1, -8, 0, 36),
			LayoutOrder = order,
			BackgroundColor3 = Theme.Glass,
			BackgroundTransparency = 0.55,
		})
		ui.corner(b, 12)
		b.Activated:Connect(function()
			setTeleStatus("Đang đổi sea...")
			pcall(function() RS.Remotes.CommF_:InvokeServer("Travel" .. placeId) end)
		end)
	end

	ui.createSection(page, "Chuyển Sea", 4)
	seaBtn("Travel Sea 1", "Main", 6)
	seaBtn("Travel Sea 2", "Dressrosa", 7)
	seaBtn("Travel Sea 3", "Zou", 8)

	statusLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = "Tele: Sẵn sàng",
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 9,
		ZIndex = 55,
	}, page)

	gui.Destroying:Connect(stopTele)
end
