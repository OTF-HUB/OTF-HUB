return function(ctx)
	local gui, Theme, ui, farm, V, MODE_LABEL = ctx.gui, ctx.Theme, ctx.ui, ctx.farm, ctx.V, ctx.MODE_LABEL
	local page = ui.createTab("🌋", "Raid")
	local tokens, chip = {}, "Flame"

	ui.createCycle(page, "Chip", {
		"Flame", "Ice", "Quake", "Light", "Dark", "Spider", "String", "Rumble",
		"Magma", "Human: Buddha", "Sand", "Dough", "Bird: Phoenix",
	}, 1, function(name) chip = name end)

	local function note(text)
		if V.raidLabel then V.raidLabel.Text = text end
		print("[OTF][Raid] " .. text)
	end
	local function inRaid()
		local _, _, root = farm.getParts()
		return root and V.raidIsland(root.Position) ~= nil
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

	loopToggle("BuyChip", "Auto Buy Chip", 2, 8, function()
		if inRaid() or V.has("Special Microchip") then return end
		for _, args in ipairs({ { "RaidsNpc", "Select", chip }, { "RaidsNpc", "Buy", chip }, { "RaidsNpc", chip } }) do
			local ok, res = V.invoke(args)
			note("Buy " .. chip .. ": " .. tostring(res))
			task.wait(1)
			if ok and V.has("Special Microchip") then return end
		end
	end)

	loopToggle("StartRaid", "Auto Start Raid", 3, 15, function()
		if inRaid() or not V.has("Special Microchip") then return end
		local map = workspace:FindFirstChild("Map")
		local island = map and (map:FindFirstChild("CircleIsland") or map:FindFirstChild("Boat Castle"))
		local detector = island and island:FindFirstChild("RaidSummon2") and island.RaidSummon2:FindFirstChildWhichIsA("ClickDetector", true)
		if detector and fireclickdetector then
			pcall(fireclickdetector, detector)
			note("Đã bấm máy raid")
		else
			note("Start: tới gần máy raid")
		end
	end)

	ui.createToggle(page, "Raid", MODE_LABEL.Raid, 4, farm.modeCallback("Raid"))
	ui.createToggle(page, "NextIsland", "Auto Next Island", 5, function(on)
		V.nextIsland = on
		ui.setFeature("Auto Next Island", on)
	end)

	loopToggle("Awaken", "Auto Awaken", 6, 20, function()
		local ok, res = V.invoke({ "Awakener", "Check" })
		if not ok then note("Awaken: ERR " .. tostring(res)) return end
		ok, res = V.invoke({ "Awakener", "Awaken" })
		note("Awaken: " .. tostring(res))
	end)

	V.raidLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Text = "Raid: đánh thường giống đảo 1-2-3", TextWrapped = true, Font = Enum.Font.GothamMedium,
		TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 7, ZIndex = 55,
	}, page)

	gui.Destroying:Connect(function()
		for k in pairs(tokens) do tokens[k] += 1 end
	end)
end
