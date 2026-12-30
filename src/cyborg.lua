return function(ctx)
	local HttpService = game:GetService("HttpService")
	local player, gui, Hooks, ui, farm, V = ctx.player, ctx.gui, ctx.Hooks, ctx.ui, ctx.farm, ctx.V

	local CFG = {
		ButtonDetector = nil,
		ChipArgs = nil,
		BossNames = { "Order" },
		ChipNames = { "Microchip", "Special Microchip" },
		FragmentsForRace = 2500,
		SaveFile = "otf_cyborg_" .. player.UserId .. ".json",
	}

	local save = { fist = false, brainUsed = false }
	pcall(function()
		if readfile and isfile and isfile(CFG.SaveFile) then
			local data = HttpService:JSONDecode(readfile(CFG.SaveFile))
			save.fist, save.brainUsed = data.fist == true, data.brainUsed == true
		end
	end)
	local function persist()
		pcall(function()
			if writefile then writefile(CFG.SaveFile, HttpService:JSONEncode(save)) end
		end)
	end

	local S
	local function newSession(token)
		S = {
			token = token, state = "CHECK_RACE", sawOrder = false, buyTries = 0,
			chipTries = 0, info = "", order = "chưa thấy", endedAt = nil,
			pressedAt = nil, pressedWith = nil,
		}
	end
	local function hasChip()
		for _, n in ipairs(CFG.ChipNames) do
			if V.has(n) then return true end
		end
		return false
	end
	local function fragments()
		local v = player:FindFirstChild("Data") and player.Data:FindFirstChild("Fragments")
		return v and tonumber(v.Value) or nil
	end
	local function yes(v) return v and "có" or "thiếu" end

	local function report(info)
		if info then S.info = info end
		local f = fragments()
		local full = table.concat({
			"Trạng thái: " .. S.state, S.info,
			"Race: " .. tostring(V.raceName() or "?") .. " | Sea: " .. tostring(farm.getSea() or "?"),
			"Fist of Darkness: " .. (save.fist and "đã nạp" or yes(V.has("Fist of Darkness"))),
			"Microchip: " .. yes(hasChip()) .. " | Order: " .. S.order,
			"Core Brain: " .. (save.brainUsed and "đã nạp" or yes(V.has("Core Brain"))),
			"Fragments: " .. (f and tostring(f) or "không đọc được"),
		}, "\n")
		farm.setStatus(S.state, S.info)
		if V.raceLabel then V.raceLabel.Text = full end
	end

	local function go(state, info)
		if S.state ~= state then print("[OTF][Cyborg] " .. S.state .. " -> " .. state) end
		S.state = state
		report(info or "")
	end

	local function pressButton(root, item)
		if not (CFG.ButtonDetector and fireclickdetector) then return false end
		local ok, detector = pcall(CFG.ButtonDetector)
		local part = ok and detector and detector.Parent
		if not (part and part:IsA("BasePart")) then return false end
		if farm.hover(root, part.CFrame + Vector3.new(0, 4, 0)) and os.clock() - (S.pressedAt or -math.huge) > 8 then
			S.pressedAt, S.pressedWith = os.clock(), item
			pcall(fireclickdetector, detector)
		end
		return true
	end

	function V.stepCyborg(root, token)
		if not S or S.token ~= token then newSession(token) end
		local race = V.raceName()
		if race == "Cyborg" then
			farm.leaveCombat()
			go("COMPLETED", "Data.Race = Cyborg")
			task.defer(function()
				if token == ctx.getModeToken() then Hooks.toggle("GetRace", false) end
			end)
			return
		end
		if not race then go("ERROR_RECOVERY", "chưa đọc được Data.Race") return end
		if farm.getSea() ~= 2 then
			farm.leaveCombat()
			go("CHECK_REQUIREMENTS", "cần ở Sea 2")
			return
		end
		if S.pressedWith and os.clock() - S.pressedAt > 2 then
			if not V.has(S.pressedWith) then
				if S.pressedWith == "Fist of Darkness" then save.fist = true else save.brainUsed = true end
				persist()
			end
			S.pressedWith = nil
		end
		if save.brainUsed then
			farm.leaveCombat()
			local f = fragments()
			if f and f < CFG.FragmentsForRace then go("CYBORG_UNLOCK", "thiếu Fragments (" .. f .. "/" .. CFG.FragmentsForRace .. ")") return end
			if S.buyTries >= 3 then go("VERIFY_CYBORG", "đã thử 3 lần, nói chuyện NPC bằng tay") return end
			if os.clock() - (S.buyAt or -math.huge) > 10 then
				S.buyAt, S.buyTries = os.clock(), S.buyTries + 1
				task.spawn(function() V.invoke({ "CyborgTrainer", "Buy" }) end)
			end
			go("CYBORG_UNLOCK", "gửi yêu cầu mua, lần " .. S.buyTries)
			return
		end
		if V.has("Core Brain") then
			farm.leaveCombat()
			if not save.fist then save.fist = true persist() end
			if not pressButton(root, "Core Brain") then go("CHECK_SECRET_LAB", "mang Core Brain tới Secret Lab") end
			return
		end
		if not save.fist then
			if not V.has("Fist of Darkness") then go("CHECK_REQUIREMENTS", "thiếu Fist of Darkness") return end
			if hasChip() then go("CHECK_REQUIREMENTS", "đang có Microchip") return end
			if not pressButton(root, "Fist of Darkness") then
				go("CHECK_SECRET_LAB", "tới Secret Lab bấm nút nạp Fist")
				S.hadFist = true
			end
			return
		end
		local isOrder = function(m) return farm.cleanName(m.Name):lower() == "order" end
		if farm.findMob(isOrder, root.Position, 4000) then
			S.sawOrder, S.endedAt, S.order = true, nil, "đang đánh"
			farm.engage(root, isOrder, {}, "Order")
			go("VERIFY_ORDER", "đang đánh Order")
			return
		end
		if S.sawOrder then
			farm.leaveCombat()
			S.endedAt = S.endedAt or os.clock()
			if os.clock() - S.endedAt < 10 then go("CHECK_CORE_BRAIN", "chờ Core Brain") return end
			S.sawOrder, S.order = false, "không có Core Brain"
		end
		go("CHECK_MICROCHIP", hasChip() and "có Microchip, mở raid" or "mua Microchip ở Arlthmetic")
	end

	function V.stepGetRace(root, token)
		local target = V.getTarget or "Ghoul"
		if V.raceName() == target then
			task.defer(function()
				if token == ctx.getModeToken() then Hooks.toggle("GetRace", false) end
			end)
			return
		end
		if target == "Cyborg" then V.stepCyborg(root, token) return end
		if farm.getSea() ~= 2 then farm.setStatus("GetRace", "cần Sea 2") return end
		if not V.enterCursedShip(root, function(dist)
			farm.setStatus("GetRace Ghoul", "To Cursed Ship Gate " .. math.floor(dist) .. " studs")
		end) then return end
		local ship = { "Ship Deckhand", "Ship Engineer", "Ship Steward", "Ship Officer" }
		farm.engage(root, function(m)
			return farm.isTarget(m.Name, ship) and (m.HumanoidRootPart.Position - V.SHIP_DOOR).Magnitude < 2000
		end, { V.SHIP_DOOR }, "Ectoplasm")
	end

	local deathConn = player.CharacterAdded:Connect(function()
		if S then S.sawOrder, S.pressedWith, S.hadFist, S.order = false, nil, false, "nhân vật đã chết" end
	end)
	gui.Destroying:Connect(function() deathConn:Disconnect() end)
end
