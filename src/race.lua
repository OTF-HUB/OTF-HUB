return function(ctx)
	local gui, Theme, ui, farm, V, MODE_LABEL = ctx.gui, ctx.Theme, ctx.ui, ctx.farm, ctx.V, ctx.MODE_LABEL
	local page = ui.createTab("🧬", "Race")

	local current = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "Race: ?", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 55,
	}, page)

	ui.createCycle(page, "Target Race", { "Ghoul", "Cyborg" }, 2, function(name)
		V.getTarget, V.buyAt, V.lastReply, V.tries, V.fails = name, nil, nil, 0, 0
	end)
	ui.createToggle(page, "GetRace", MODE_LABEL.GetRace, 3, farm.modeCallback("GetRace"))
	ui.createToggle(page, "Race", MODE_LABEL.Race, 4, farm.modeCallback("Race"))

	V.raceLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted,
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 5, ZIndex = 55,
	}, page)

	task.spawn(function()
		while gui.Parent do
			current.Text = "Race: " .. (V.raceName and V.raceName() or "?")
			task.wait(2)
		end
	end)
end
