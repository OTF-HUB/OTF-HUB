return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local RS = game:GetService("ReplicatedStorage")
	local StarterGui = game:GetService("StarterGui")

	local player = ctx.player
	local gui, Theme, ui, farm, V = ctx.gui, ctx.Theme, ctx.ui, ctx.farm, ctx.V
	local MODE_LABEL = ctx.MODE_LABEL or {}

	if not (player and gui and ui and farm and V) then
		warn("[OTF][Race] Thiếu ctx bắt buộc (player/gui/ui/farm/V)")
		return
	end

	-- Cấu hình mở rộng tuỳ chọn từ bên ngoài (nếu hub có sẵn)
	local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or nil

	-- =========================================================================
	-- UI: giữ nguyên tab và control cũ, KHÔNG tạo UI mới
	-- =========================================================================
	local page = ui.createTab("🧬", "Race")

	local current = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "Race: ?", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme and Theme.Muted or Color3.fromRGB(180, 180, 190),
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 55,
	}, page)

	V.raceLabel = ui.make("TextLabel", {
		Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, Text = "", TextWrapped = true,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme and Theme.Muted or Color3.fromRGB(180, 180, 190),
		TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 5, ZIndex = 55,
	}, page)

	-- =========================================================================
	-- CONFIG — mọi giá trị phụ thuộc build nằm ở đây
	-- =========================================================================

	-- Đủ 6 tộc cho Auto Upgrade V2 + V3 (Human KHÔNG bị xóa)
	local ALL_SIX_RACES = { "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg" }

	-- Alias có THỨ TỰ (bản cũ dùng pairs() nên thứ tự không ổn định).
	-- Khớp chuỗi con trên tên đã lowercase, cái cụ thể đứng trước.
	local RACE_ALIAS = {
		{ "ghoul",   "Ghoul"   },
		{ "cyborg",  "Cyborg"  },
		{ "mink",    "Rabbit"  },
		{ "rabbit",  "Rabbit"  },
		{ "fishman", "Shark"   },
		{ "shark",   "Shark"   },
		{ "skypiea", "Angel"   },
		{ "skypie",  "Angel"   },
		{ "angel",   "Angel"   },
		{ "human",   "Human"   },
	}

	-- Get Race chỉ hỗ trợ 2 tộc
	local GET_RACE_TARGETS = { Ghoul = true, Cyborg = true }

	local GHOUL_ECTO_NEED = 100 -- [code-cũ]

	local RACE_CONFIG = {
		-- Quest V2: NPC Alchemist [code-cũ]
		V2_NPC = { "Alchemist", "Nhà Giả Kim", "Alchemist NPC" },
		V2_QUEST_NPC = "Alchemist",
		V2_COST_BELI = 500000,   -- [code-cũ]
		V3_COST_BELI = 2000000,  -- [code-cũ]
		GHOUL_ECTO_NEED = GHOUL_ECTO_NEED,

		-- Hoa cần cho V2 [code-cũ]. "quest" = chỉ đi nhặt hoa sau khi quest đã nhận
		-- (đúng luồng bản cũ). Nếu trên build hoa được yêu cầu TRƯỚC khi nhận quest,
		-- đổi thành "always" — một dòng config, không phải sửa logic.
		V2_FLOWERS_WHEN = "quest",
		FLOWERS = { "Blue Flower", "Red Flower", "Yellow Flower" },
		FLOWER_ALIAS = { ["Blue Flower"] = "Flower1", ["Red Flower"] = "Flower2", ["Yellow Flower"] = "Flower3" },

		-- NPC nhiệm vụ V3 THEO TỘC. [code-cũ] chỉ xác nhận Arowe (được bản cũ dùng
		-- chung cho mọi tộc) và Wenlocktoad. 4 tộc còn lại là ỨNG VIÊN
		-- [cần xác minh] — nếu tìm sai, module sẽ báo "không thấy NPC" và dừng
		-- có kiểm soát; sửa trực tiếp bảng này theo tên NPC thật trên build.
		V3_QUEST_NPC = {
			Human  = { "Arowe", "arowe" },             -- [code-cũ: tách riêng cho Human]
			Ghoul  = { "Wenlocktoad", "wenlocktoad" }, -- [code-cũ]
			Rabbit = { "Hunter", "hunder" },           -- [cần xác minh]
			Shark  = { "Doyle" },                      -- [cần xác minh]
			Angel  = { "Minsk" },                      -- [cần xác minh]
			Cyborg = { "Set", "Cyborg" },              -- [cần xác minh]
		},

		-- Mã giao tiếp quest CommF_ [code-cũ]
		QUEST = { Query = "1", Accept = "2", Submit = "3", CanAccept = 0, Active = 1, Ready = 2, Done = -2 },

		-- Remote cho Get Race [code-cũ] — gọi nguyên chuỗi mỗi lần thử
		GET_REMOTES = {
			Ghoul = {
				{ "Ectoplasm", "BuyCheck", 4 },
				{ "Ectoplasm", "Change", 4 },
			},
			Cyborg = {
				{ "CyborgTrainer", "Buy" },
			},
		},

		-- Item điều kiện Get Race. Ghoul: 100 Ectoplasm [code-cũ].
		-- Cyborg: chưa có danh sách item đáng tin [cần xác minh] — để trống,
		-- luồng chỉ gọi remote CyborgTrainer Buy và xác minh qua Data.Race.
		GET_ITEMS = {
			Ghoul = { { name = "Ectoplasm", need = GHOUL_ECTO_NEED } },
			Cyborg = {},
		},
	}

	-- =========================================================================
	-- STATE MACHINE (theo spec VII)
	-- Mỗi state: điều kiện vào/thoát nằm trong stepMachine(), có timeout và
	-- retry riêng — không state nào kẹt vô hạn.
	-- =========================================================================
	local STATES = {
		INIT = "INIT",
		CHECK_RACE = "CHECK_RACE",
		SELECT_TARGET = "SELECT_TARGET",
		CHECK_OWNERSHIP = "CHECK_OWNERSHIP",
		CHECK_GET_REQUIREMENTS = "CHECK_GET_REQUIREMENTS",
		GET_CYBORG = "GET_CYBORG",
		GET_GHOUL = "GET_GHOUL",
		VERIFY_RACE = "VERIFY_RACE",
		DETECT_VERSION = "DETECT_VERSION",
		CHECK_V2_REQUIREMENTS = "CHECK_V2_REQUIREMENTS",
		UPGRADE_V2 = "UPGRADE_V2",
		VERIFY_V2 = "VERIFY_V2",
		CHECK_V3_REQUIREMENTS = "CHECK_V3_REQUIREMENTS",
		UPGRADE_V3 = "UPGRADE_V3",
		VERIFY_V3 = "VERIFY_V3",
		RECOVERY = "RECOVERY",
		COMPLETE = "COMPLETE",
		STOPPED = "STOPPED",
	}

	-- timeout (giây) / retry tối đa cho từng state
	local STATE_META = {
		[STATES.INIT]                   = { timeout = 3,   retries = 1 },
		[STATES.CHECK_RACE]             = { timeout = 15,  retries = 3 },
		[STATES.SELECT_TARGET]          = { timeout = 10,  retries = 1 },
		[STATES.CHECK_OWNERSHIP]        = { timeout = 10,  retries = 3 },
		[STATES.CHECK_GET_REQUIREMENTS] = { timeout = 300, retries = 1 }, -- chờ Ectoplasm/item
		[STATES.GET_CYBORG]             = { timeout = 90,  retries = 5 },
		[STATES.GET_GHOUL]              = { timeout = 90,  retries = 5 },
		[STATES.VERIFY_RACE]            = { timeout = 15,  retries = 5 },
		[STATES.DETECT_VERSION]         = { timeout = 10,  retries = 3 },
		[STATES.CHECK_V2_REQUIREMENTS]  = { timeout = 300, retries = 1 }, -- chờ Beli
		[STATES.UPGRADE_V2]             = { timeout = 150, retries = 5 },
		[STATES.VERIFY_V2]              = { timeout = 12,  retries = 5 },
		[STATES.CHECK_V3_REQUIREMENTS]  = { timeout = 300, retries = 1 }, -- chờ Beli
		[STATES.UPGRADE_V3]             = { timeout = 150, retries = 5 },
		[STATES.VERIFY_V3]              = { timeout = 12,  retries = 5 },
		[STATES.RECOVERY]               = { timeout = 60,  retries = 0 },
		[STATES.COMPLETE]               = { timeout = math.huge, retries = 0 },
	}
	local MAX_RETRY_PER_STAGE = 5 -- fallback khi state không có meta

	local RACE_LOCK_KEY = "RaceModule"

	-- =========================================================================
	-- Trạng thái module (tiến trình GIỮ qua respawn: quest/hoa/tries không mất)
	-- =========================================================================
	local state = {
		mode = nil,            -- nil | "GetRace" | "Race"
		token = 0,
		stage = STATES.STOPPED,
		stageEnteredAt = 0,
		target = nil,          -- tộc cần Get (chỉ dùng trong luồng Get)
		raceName = nil,
		version = 1,
		serverVersion = 1,     -- mức version đã được server xác nhận (quest Done/Submit)
		v2Verified = false,
		v3Verified = false,
		v2QuestAccepted = false,
		v3QuestAccepted = false,
		v2Progress = "0/3 hoa",
		v3Progress = "chờ nhiệm vụ",
		retries = {},
		returnStage = STATES.CHECK_RACE,
		retryAfter = 0,
		lastError = nil,
		lastInteractAt = 0,
		lastQuestCallAt = 0,
		verifyStartedAt = 0,
		getRaceTries = 0,
		getRaceNextAt = 0,
		getRaceVerified = false,
		ghoulNotified = false,
		lastChar = nil,
		respawnUntil = 0,
		touchAt = 0,
	}

	local echoGuard = false
	local noclipConn = nil
	local changedParts = {}
	local npcCache = {}        -- key = danh sách tên tìm kiếm, value = { npc, at }
	local flowerCache = {}     -- key = signature danh sách hoa cần, value = { obj, at }
	local lastDeepScan = 0

	-- =========================================================================
	-- HELPERS
	-- =========================================================================
	local function setStatus(text)
		local msg = tostring(text or "")
		if ui and ui.setFarmStatus then ui.setFarmStatus(msg) end
		if V.raceLabel and V.raceLabel.Parent then V.raceLabel.Text = msg end
		if ui and ui.refreshActive then ui.refreshActive() end
	end

	local function normalizeRace(raw)
		if type(raw) ~= "string" or raw == "" then return nil end
		local low = string.lower(raw)
		for _, alias in ipairs(RACE_ALIAS) do
			if string.find(low, alias[1], 1, true) then
				return alias[2]
			end
		end
		return nil
	end

	local function getBeli()
		local data = player:FindFirstChild("Data")
		local beli = data and data:FindFirstChild("Beli")
		return (beli and type(beli.Value) == "number") and beli.Value or 0
	end

	local function hasItem(name)
		if type(V.has) == "function" then
			local ok, res = pcall(V.has, name)
			if ok and res == true then return true end
		end
		for _, holder in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
			if holder and holder:FindFirstChild(name) then return true end
		end
		return false
	end

	-- Đếm số lượng item best-effort: mỗi tool khớp tên tính 1, hoặc đọc attribute
	-- Count/Stack nếu build lưu số lượng ở đó. [cần xác minh] cách build đếm
	-- Ectoplasm — nếu khác, sửa đúng hàm này, phần còn lại không đổi.
	local function countItem(name)
		local alias = RACE_CONFIG.FLOWER_ALIAS[name]
		local total = 0
		for _, holder in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
			if holder then
				for _, it in ipairs(holder:GetChildren()) do
					if it.Name == name or (alias and it.Name == alias) then
						local n = tonumber(it:GetAttribute("Count"))
						if not n then n = tonumber(it:GetAttribute("Stack")) end
						total += (n and math.max(0, math.floor(n)) or 1)
					end
				end
			end
		end
		return total
	end

	-- Gọi CommF_ qua V.invoke nếu có, fallback remote trực tiếp.
	-- Trả về (delivered, serverResponse):
	--   delivered      = lời gọi không lỗi (pcall ok)
	--   serverResponse = giá trị server trả về, CÓ THỂ nil
	-- Quy tắc sửa lỗi bản cũ: logic quest/chốt thành công CHỈ được dựa trên
	-- serverResponse hoặc dữ liệu (Data.Race), KHÔNG dựa trên delivered.
	-- Giả định hợp đồng V.invoke: pcall(V.invoke, args) -> (true, <kết quả remote>).
	-- Nếu V.invoke trả nhiều giá trị thì chỉ lấy giá trị đầu.
	local function callComm(args)
		if type(V.invoke) == "function" then
			local ok, res = pcall(V.invoke, args)
			if not ok then return false, nil end
			return true, res
		end
		local remotes = RS:FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild("CommF_")
		if not remote then return false, nil end
		local ok, res = pcall(function()
			return remote:InvokeServer(table.unpack(args))
		end)
		if not ok then return false, nil end
		return true, res
	end

	-- Nhận diện tộc + version. Ưu tiên nguồn đáng tin:
	--   1) ucfg.getRaceState() (do hub cung cấp)
	--   2) V.raceName()
	--   3) player.Data.Race (+ Evolved / RaceVersion / RaceTier / Evolution)
	-- Heuristic túi đồ chỉ tính khi item chứa CẢ tên tộc và "v2"/"v3" — bản cũ
	-- khớp "v2"/"v3" trên mọi tool nên nhận sai version.
	local function detectRaceAndVersion()
		local raceName, ver = nil, nil

		if ucfg and type(ucfg.getRaceState) == "function" then
			local ok, r, v = pcall(ucfg.getRaceState)
			if ok then
				raceName = normalizeRace(r)
				if type(v) == "number" then
					ver = math.clamp(math.floor(v), 1, 4)
				end
			end
		end

		if not raceName and type(V.raceName) == "function" then
			local ok, r = pcall(V.raceName)
			if ok then raceName = normalizeRace(r) end
		end

		local data = player:FindFirstChild("Data")
		if data then
			local rObj = data:FindFirstChild("Race")
			if rObj then
				local fromData = normalizeRace(tostring(rObj.Value))
				if fromData and not raceName then
					raceName = fromData
				end
				if rObj:FindFirstChild("Evolved") then
					ver = math.max(ver or 1, 2)
				end
			end
			for _, attrName in ipairs({ "RaceVersion", "RaceTier", "Evolution" }) do
				local vObj = data:FindFirstChild(attrName)
				if vObj and type(vObj.Value) == "number" then
					ver = math.max(ver or 1, math.clamp(math.floor(vObj.Value), 1, 4))
				end
			end
		end

		if raceName then
			local raceLow = string.lower(raceName)
			for _, bag in ipairs({ player:FindFirstChild("Backpack"), player.Character }) do
				if bag then
					for _, item in ipairs(bag:GetChildren()) do
						local low = string.lower(item.Name)
						if string.find(low, raceLow, 1, true) then
							if string.find(low, "v3", 1, true) then
								ver = math.max(ver or 1, 3)
							elseif string.find(low, "v2", 1, true) then
								ver = math.max(ver or 1, 2)
							end
						end
					end
				end
			end
		end

		if ver then ver = math.clamp(math.floor(ver), 1, 4) end
		return raceName, ver or 1
	end

	local function isSupportedSixRace(raceName)
		for _, r in ipairs(ALL_SIX_RACES) do
			if r == raceName then return true end
		end
		return false
	end

	local function inPlayerCharacter(obj)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and (obj == p.Character or obj:IsDescendantOf(p.Character)) then
				return true
			end
		end
		return false
	end

	-- Tìm NPC. Cache theo key = danh sách tên; kết quả "không thấy" cũng được
	-- cache trong TTL để không quét Workspace liên tục. Quét sâu chỉ chạy khi
	-- quét thư mục NPCs không có kết quả và cách lần sâu trước >= 5s.
	local function findNpcObject(names, fromPos)
		local lowerNames = {}
		for _, n in ipairs(names) do table.insert(lowerNames, string.lower(tostring(n))) end
		local cacheKey = table.concat(lowerNames, "|")

		local now = os.clock()
		local cached = npcCache[cacheKey]
		if cached and now - cached.at < 1.5 then
			local c = cached.npc
			if c and c.Parent then
				local ok, piv = pcall(function() return c:GetPivot().Position end)
				if ok and typeof(piv) == "Vector3" then return c end
			end
			return nil -- nhớ cả kết quả rỗng trong TTL
		end

		local function matchName(raw)
			local low = string.lower(tostring(raw))
			for _, kw in ipairs(lowerNames) do
				if string.find(low, kw, 1, true) then return true end
			end
			return false
		end

		local best, bestDist = nil, math.huge
		local function consider(obj)
			local ok, piv = pcall(function() return obj:GetPivot().Position end)
			if ok and typeof(piv) == "Vector3" then
				local d = (piv - fromPos).Magnitude
				if d < bestDist then best, bestDist = obj, d end
			end
		end

		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			if holder then
				for _, npc in ipairs(holder:GetChildren()) do
					if npc:IsA("PVInstance") and matchName(npc.Name) then consider(npc) end
				end
			end
		end

		if not best and now - lastDeepScan >= 5 then
			lastDeepScan = now
			for _, desc in ipairs(workspace:GetDescendants()) do
				if (desc:IsA("Model") or desc:IsA("BasePart")) and matchName(desc.Name) and not inPlayerCharacter(desc) then
					consider(desc)
				end
			end
		end

		npcCache[cacheKey] = { npc = best, at = now }
		return best
	end

	local function missingFlowers()
		local missing = {}
		for _, name in ipairs(RACE_CONFIG.FLOWERS) do
			local alias = RACE_CONFIG.FLOWER_ALIAS[name]
			if not hasItem(name) and (not alias or not hasItem(alias)) then
				table.insert(missing, name)
			end
		end
		return missing
	end

	local function updateV2Progress()
		local missing = missingFlowers()
		local done = math.clamp(3 - #missing, 0, 3)
		state.v2Progress = string.format("%d/3 hoa", done)
		return missing
	end

	-- Cache hoa theo ĐÚNG danh sách đang cần (bản cũ cache 1 slot nên trả nhầm
	-- hoa đã nhặt khi danh sách thiếu thay đổi). Kết quả rỗng cũng được cache.
	local function findFlower(root, wanted)
		local key = table.concat(wanted, "|")
		local now = os.clock()
		local cached = flowerCache[key]
		if cached and now - cached.at < 0.7 then
			local c = cached.obj
			if c and c.Parent and not inPlayerCharacter(c) then return c end
			return nil
		end

		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if ((obj:IsA("BasePart") and obj.Transparency < 1) or obj:IsA("Model")) and not inPlayerCharacter(obj) then
				local lowName = string.lower(obj.Name)
				for _, fname in ipairs(wanted) do
					local alias = RACE_CONFIG.FLOWER_ALIAS[fname]
					if string.find(lowName, string.lower(fname), 1, true) or (alias and obj.Name == alias) then
						local ok, piv = pcall(function() return obj:GetPivot().Position end)
						if ok and typeof(piv) == "Vector3" then
							local d = (piv - root.Position).Magnitude
							if d < bestDist then best, bestDist = obj, d end
						end
					end
				end
			end
		end
		flowerCache[key] = { obj = best, at = now }
		return best
	end

	local function touchFlower(root, flower)
		if os.clock() - state.touchAt < 0.5 then return end
		state.touchAt = os.clock()
		local part = flower:IsA("BasePart") and flower or flower:FindFirstChildWhichIsA("BasePart", true)
		if part and type(firetouchinterest) == "function" then
			pcall(function()
				firetouchinterest(root, part, 0)
				task.wait(0.03)
				firetouchinterest(root, part, 1)
			end)
		end
		local prompt = flower:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			pcall(function() fireproximityprompt(prompt) end)
		end
	end

	-- Quest V2/V3 qua CommF_. SỬA lỗi "thành công giả" của bản cũ: mọi nhánh
	-- chỉ chốt khi serverResponse khớp, không dùng boolean pcall.
	local function handleRaceQuest(tier)
		if os.clock() - state.lastQuestCallAt < 3.5 then return "cooldown" end
		state.lastQuestCallAt = os.clock()

		local npcName
		if tier == 2 then
			npcName = RACE_CONFIG.V2_QUEST_NPC
		else
			npcName = RACE_CONFIG.V3_QUEST_NPC[state.raceName]
			if type(npcName) == "table" then npcName = npcName[1] end
		end
		if not npcName then return "no-npc" end

		local flag = (tier == 2) and "v2QuestAccepted" or "v3QuestAccepted"
		local q = RACE_CONFIG.QUEST

		local ok, res = callComm({ npcName, q.Query })
		if not ok then return "fail" end

		if res == q.CanAccept then
			local ok2, res2 = callComm({ npcName, q.Accept })
			if ok2 and res2 == true then
				state[flag] = true
				if tier == 3 then state.v3Progress = "đã nhận nhiệm vụ V3" end
				return "accepted"
			end
			-- server trả nil/khác: CHỈ ghi "đã gửi", không đánh dấu đã nhận
			if tier == 3 then state.v3Progress = "đã gửi yêu cầu nhận V3" end
			return "sent"
		elseif res == q.Active then
			state[flag] = true
			if tier == 3 then state.v3Progress = "đang làm nhiệm vụ V3" end
			return "active"
		elseif res == q.Ready then
			local ok2, res2 = callComm({ npcName, q.Submit })
			if ok2 and res2 == true then
				state[flag] = false
				state.serverVersion = math.max(state.serverVersion, tier)
				if tier == 3 then state.v3Progress = "đã nộp nhiệm vụ V3" end
				return "submitted"
			end
			return "submit-sent"
		elseif res == q.Done then
			state.serverVersion = math.max(state.serverVersion, tier)
			state[flag] = false
			if tier == 3 then state.v3Progress = "hoàn tất V3" end
			return "done"
		end
		return "unknown"
	end

	local function getV3NpcNames()
		local list = nil
		if ucfg and type(ucfg.v3Npc) == "table" then
			list = ucfg.v3Npc[state.raceName]
		end
		if list == nil then
			list = RACE_CONFIG.V3_QUEST_NPC[state.raceName]
		end
		if type(list) == "string" then return { list } end
		return list
	end

	-- Tương tác NPC. SỬA lỗi bản cũ "đứng gần NPC = thành công": gần NPC không
	-- còn được tính là true; true chỉ khi ĐÃ GỬI tương tác (prompt/click).
	-- Kết quả cuối cùng do state VERIFY_* xác minh từ dữ liệu.
	local function interactNpc(names, root, tier)
		local npc = findNpcObject(names, root.Position)
		if not npc then
			return false, "không thấy NPC (" .. tostring(names[1]) .. ")"
		end

		if not farm.hover(root, npc:GetPivot() * CFrame.new(0, 3.5, 0)) then
			state.stageEnteredAt = os.clock() -- đang bay tới, không tính timeout
			setStatus(string.format("Race V%d: đang bay tới %s", tier, npc.Name))
			return nil
		end

		if os.clock() - state.lastInteractAt < 2.2 then return nil end
		state.lastInteractAt = os.clock()

		handleRaceQuest(tier)

		local fired = false
		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			pcall(function() fireproximityprompt(prompt) end)
			fired = true
		end
		if not fired then
			local click = npc:FindFirstChildWhichIsA("ClickDetector", true)
			if click and type(fireclickdetector) == "function" then
				pcall(function() fireclickdetector(click) end)
				fired = true
			end
		end

		if fired then
			return true -- đã gửi tương tác; VERIFY sẽ chốt bằng dữ liệu
		end

		-- Không có API fire prompt/click: đậu cạnh NPC, chờ tương tác tay.
		-- VERIFY vẫn tự bắt được version khi người chơi nhấn E thủ công.
		setStatus(string.format("Race V%d: tới gần %s và nhấn E thủ công", tier, npc.Name))
		return nil
	end

	-- =========================================================================
	-- Chuyển state / phục hồi lỗi
	-- =========================================================================
	local function setStage(nextStage)
		state.stage = nextStage
		state.stageEnteredAt = os.clock()
		if nextStage == STATES.VERIFY_RACE or nextStage == STATES.VERIFY_V2 or nextStage == STATES.VERIFY_V3 then
			state.verifyStartedAt = os.clock()
		end
	end

	local function recoverStage(reason, returnStage)
		local key = tostring(returnStage or state.stage)
		local meta = STATE_META[state.stage]
		local maxRetry = (meta and meta.retries) or MAX_RETRY_PER_STAGE
		local count = (state.retries[key] or 0) + 1
		state.retries[key] = count
		state.lastError = tostring(reason or "lỗi không xác định")
		state.returnStage = returnStage or STATES.CHECK_RACE

		if count > maxRetry then
			setStatus(string.format("Race: dừng sau %d lần thử (%s)", count, state.lastError))
			state.mode = nil
			state.stage = STATES.STOPPED
			state.token += 1
			if ui and ui.setToggleState then
				ui.setToggleState("Race", false, true)
				ui.setToggleState("GetRace", false, true)
			end
			return
		end

		state.retryAfter = os.clock() + math.min(20, 3 * count)
		setStage(STATES.RECOVERY)
	end

	-- Respawn: chỉ reset cache tạm (NPC/hoa), GIỮ quest đã nhận + tiến trình.
	-- Nếu đang ở state VERIFY thì đặt lại đồng hồ verify để không fail oan.
	local function resetOnRespawn(char)
		state.lastChar = char
		state.respawnUntil = os.clock() + 2
		table.clear(npcCache)
		table.clear(flowerCache)
		lastDeepScan = 0
		if state.stage == STATES.VERIFY_RACE or state.stage == STATES.VERIFY_V2 or state.stage == STATES.VERIFY_V3 then
			state.stageEnteredAt = os.clock()
			state.verifyStartedAt = os.clock()
		end
		if farm and farm.leaveCombat then farm.leaveCombat() end
	end

	-- =========================================================================
	-- STATE MACHINE — chạy cho cả hai mode; nhánh khác nhau theo state.mode
	-- =========================================================================
	local function stepMachine(root)
		local now = os.clock()

		if player.Character and player.Character ~= state.lastChar then
			resetOnRespawn(player.Character)
			setStatus("Race: chờ hồi sinh ổn định...")
			return
		end
		if now < state.respawnUntil then
			setStatus("Race: đang hồi sinh...")
			return
		end

		-- Đổi mục tiêu giữa chừng (spec III): chạy lại luồng Get từ đầu,
		-- không âm thầm tiếp tục với target cũ
		if state.target and V.getTarget ~= state.target
			and (state.stage == STATES.CHECK_OWNERSHIP
				or state.stage == STATES.CHECK_GET_REQUIREMENTS
				or state.stage == STATES.GET_CYBORG
				or state.stage == STATES.GET_GHOUL
				or state.stage == STATES.VERIFY_RACE) then
			setStatus("Race: đổi mục tiêu -> chạy lại luồng Get")
			setStage(STATES.SELECT_TARGET)
			return
		end

		-- Timeout state (quest đang active thì nhân 4 để có thời gian làm quest)
		local meta = STATE_META[state.stage]
		local limit = (meta and meta.timeout) or 60
		if state.v2QuestAccepted or state.v3QuestAccepted then limit = limit * 4 end
		if (now - state.stageEnteredAt) > limit
			and state.stage ~= STATES.COMPLETE
			and state.stage ~= STATES.RECOVERY
			and state.stage ~= STATES.STOPPED then
			recoverStage("timeout " .. tostring(state.stage), nil)
			return
		end

		if state.stage == STATES.INIT then
			if state.mode == "GetRace" then
				setStatus("GetRace: khởi tạo...")
				setStage(STATES.SELECT_TARGET)
			else
				setStatus("Race All: khởi tạo...")
				setStage(STATES.CHECK_RACE)
			end

		elseif state.stage == STATES.CHECK_RACE then
			local raceName = detectRaceAndVersion()
			if raceName then
				state.raceName = raceName
			end
			if state.mode == "GetRace" then
				-- luồng Get luôn đi tiếp qua SELECT_TARGET để so khớp target
				setStage(STATES.SELECT_TARGET)
			elseif raceName and isSupportedSixRace(raceName) then
				-- đã có tộc hợp lệ: BỎ QUA Get Race, vào kiểm tra version (spec VI)
				setStage(STATES.DETECT_VERSION)
			elseif raceName then
				recoverStage("race không thuộc 6 tộc: " .. tostring(raceName), STATES.CHECK_RACE)
			else
				-- không đọc được tộc -> chạy Get theo target
				setStage(STATES.SELECT_TARGET)
			end

		elseif state.stage == STATES.SELECT_TARGET then
			local tgt = V.getTarget
			if not GET_RACE_TARGETS[tgt] then
				tgt = "Ghoul" -- fallback giống callback cycle bản cũ
			end
			state.target = tgt
			setStatus(string.format("Race: mục tiêu Get = %s", tgt))
			setStage(STATES.CHECK_OWNERSHIP)

		elseif state.stage == STATES.CHECK_OWNERSHIP then
			local raceName = detectRaceAndVersion()
			if raceName then
				state.raceName = raceName
				if raceName == state.target then
					if state.mode == "GetRace" then
						state.getRaceVerified = true
						setStatus("GetRace COMPLETE: " .. raceName)
						setStage(STATES.COMPLETE)
					else
						setStatus("Race All: đã có " .. raceName .. ", bỏ qua Get Race")
						setStage(STATES.DETECT_VERSION)
					end
				elseif state.mode == "GetRace" then
					-- có tộc khác target -> chạy Get để đổi tộc theo target
					setStage(STATES.CHECK_GET_REQUIREMENTS)
				else
					-- mode Race: đọc lại được tộc -> nâng cấp tộc hiện có,
					-- KHÔNG tự ý đổi sang tộc khác (spec VI)
					setStatus("Race All: tộc hiện tại " .. raceName .. ", bỏ qua Get Race")
					setStage(STATES.DETECT_VERSION)
				end
			else
				setStage(STATES.CHECK_GET_REQUIREMENTS)
			end

		elseif state.stage == STATES.CHECK_GET_REQUIREMENTS then
			local reqs = RACE_CONFIG.GET_ITEMS[state.target]
			local missing = {}
			for _, req in ipairs(reqs or {}) do
				local have = countItem(req.name)
				if have < req.need then
					table.insert(missing, string.format("%s %d/%d", req.name, have, req.need))
				end
			end
			if #missing > 0 then
				-- spec II: hiển thị đúng tên + số lượng còn thiếu, theo dõi tiếp
				setStatus("Get " .. tostring(state.target) .. ": thiếu " .. table.concat(missing, ", "))
				return
			end
			state.getRaceTries = 0
			setStage(state.target == "Cyborg" and STATES.GET_CYBORG or STATES.GET_GHOUL)

		elseif state.stage == STATES.GET_GHOUL then
			if state.getRaceTries > 10 then
				recoverStage("vượt giới hạn lần thử Get Ghoul", STATES.CHECK_GET_REQUIREMENTS)
				return
			end
			if now < state.getRaceNextAt then return end
			state.getRaceNextAt = now + 4
			state.getRaceTries += 1
			-- [code-cũ] gọi nguyên chuỗi remote mỗi lần thử. BuyCheck chỉ là
			-- truy vấn; kết quả cuối do VERIFY_RACE chốt bằng Data.Race.
			for _, args in ipairs(RACE_CONFIG.GET_REMOTES.Ghoul or {}) do
				callComm(args)
			end
			setStatus(string.format("Get Ghoul: Ectoplasm ~%d/%d, lần thử %d",
				countItem("Ectoplasm"), RACE_CONFIG.GHOUL_ECTO_NEED, state.getRaceTries))
			setStage(STATES.VERIFY_RACE)

		elseif state.stage == STATES.GET_CYBORG then
			if state.getRaceTries > 10 then
				recoverStage("vượt giới hạn lần thử Get Cyborg", STATES.CHECK_GET_REQUIREMENTS)
				return
			end
			if now < state.getRaceNextAt then return end
			state.getRaceNextAt = now + 4
			state.getRaceTries += 1
			local ok, res = callComm({ "CyborgTrainer", "Buy" }) -- [code-cũ]
			if ok and res ~= nil then
				-- phản hồi remote chỉ là manh mối, KHÔNG phải xác nhận thành công
				setStatus(string.format("Get Cyborg: server trả lời: %s (lần %d)", tostring(res), state.getRaceTries))
			else
				setStatus(string.format("Get Cyborg: lần thử %d — nếu thiếu điều kiện mở khóa, kiểm tra config GET_ITEMS.Cyborg", state.getRaceTries))
			end
			setStage(STATES.VERIFY_RACE)

		elseif state.stage == STATES.VERIFY_RACE then
			local raceName = detectRaceAndVersion()
			if raceName == state.target then
				state.getRaceVerified = true
				state.raceName = raceName
				if state.target == "Ghoul" and not state.ghoulNotified then
					state.ghoulNotified = true
					pcall(function()
						StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 })
					end)
				end
				if state.mode == "Race" then
					setStatus("Get Race: xác nhận " .. raceName .. " -> chuyển sang nâng cấp")
					setStage(STATES.DETECT_VERSION)
				else
					setStatus("GetRace COMPLETE: " .. raceName)
					setStage(STATES.COMPLETE)
				end
			elseif now - state.verifyStartedAt >= 15 then
				recoverStage("xác minh Get Race thất bại (race vẫn là " .. tostring(raceName or "?") .. ")",
					STATES.CHECK_GET_REQUIREMENTS)
			else
				setStatus(string.format("Get %s: đang xác minh từ dữ liệu...", tostring(state.target)))
			end

		elseif state.stage == STATES.DETECT_VERSION then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			-- version đọc mới mỗi lần; chỉ giữ mức đã được server xác nhận
			state.version = math.max(ver, state.serverVersion)

			if state.version >= 3 then
				state.v2Verified = true
				state.v3Verified = true
				setStage(STATES.COMPLETE)
			elseif state.version == 2 then
				state.v2Verified = true
				setStage(STATES.CHECK_V3_REQUIREMENTS)
			else
				state.v2Verified = false
				setStage(STATES.CHECK_V2_REQUIREMENTS)
			end

		elseif state.stage == STATES.CHECK_V2_REQUIREMENTS then
			local _, ver = detectRaceAndVersion()
			if ver >= 2 or state.serverVersion >= 2 then
				state.version = math.max(ver, state.serverVersion)
				state.v2Verified = true
				setStage(STATES.CHECK_V3_REQUIREMENTS)
				return
			end
			local beli = getBeli()
			if beli < RACE_CONFIG.V2_COST_BELI then
				setStatus(string.format("Race V2 (%s): thiếu Beli (cần %d, có %d)",
					tostring(state.raceName), RACE_CONFIG.V2_COST_BELI, beli))
				return
			end
			state.retries[STATES.UPGRADE_V2] = 0
			setStage(STATES.UPGRADE_V2)

		elseif state.stage == STATES.UPGRADE_V2 then
			local needFlowers = (RACE_CONFIG.V2_FLOWERS_WHEN == "always") or state.v2QuestAccepted
			local missing = updateV2Progress()
			if needFlowers and #missing > 0 then
				local flower = findFlower(root, missing)
				if flower then
					farm.leaveCombat()
					if farm.hover(root, flower:GetPivot() * CFrame.new(0, 1.5, 0)) then
						touchFlower(root, flower)
					end
					setStatus(string.format("Race V2 (%s): nhặt hoa (%s)", tostring(state.raceName), state.v2Progress))
					return
				end
				farm.hover(root, CFrame.new(root.Position + Vector3.new(0, 60, 0)))
				setStatus(string.format("Race V2 (%s): chờ hoa (%s)", tostring(state.raceName), state.v2Progress))
				return
			end

			local ok, err = interactNpc(RACE_CONFIG.V2_NPC, root, 2)
			if ok then
				setStage(STATES.VERIFY_V2)
			elseif ok == false then
				recoverStage(err, STATES.UPGRADE_V2)
			end

		elseif state.stage == STATES.VERIFY_V2 then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			state.version = math.max(ver, state.serverVersion)
			if state.version >= 2 then
				state.v2Verified = true
				state.retries[STATES.UPGRADE_V2] = 0
				setStage(STATES.CHECK_V3_REQUIREMENTS)
			elseif now - state.verifyStartedAt >= 10 then
				recoverStage("xác minh V2 thất bại", STATES.UPGRADE_V2)
			else
				setStatus(string.format("Race V2 (%s): đang xác minh V2... (%s)",
					tostring(state.raceName), state.v2Progress))
			end

		elseif state.stage == STATES.CHECK_V3_REQUIREMENTS then
			local _, ver = detectRaceAndVersion()
			if ver < 2 and state.serverVersion < 2 then
				-- dữ liệu lệch: quay lại kiểm tra V2 thay vì chạy V3 trên nền V1
				state.v2Verified = false
				setStage(STATES.CHECK_V2_REQUIREMENTS)
				return
			end
			if ver >= 3 then
				state.v3Verified = true
				setStage(STATES.COMPLETE)
				return
			end
			if not getV3NpcNames() then
				-- [cần xác minh] thiếu NPC V3 cho tộc này: dừng có kiểm soát,
				-- không đoán NPC — sửa RACE_CONFIG.V3_QUEST_NPC hoặc ucfg.v3Npc
				recoverStage("thiếu cấu hình NPC V3 cho tộc " .. tostring(state.raceName), nil)
				return
			end
			local beli = getBeli()
			if beli < RACE_CONFIG.V3_COST_BELI then
				setStatus(string.format("Race V3 (%s): thiếu Beli (cần %d, có %d)",
					tostring(state.raceName), RACE_CONFIG.V3_COST_BELI, beli))
				return
			end
			state.retries[STATES.UPGRADE_V3] = 0
			setStage(STATES.UPGRADE_V3)

		elseif state.stage == STATES.UPGRADE_V3 then
			if not state.v2Verified and state.version < 2 then
				setStage(STATES.DETECT_VERSION)
				return
			end
			local names = getV3NpcNames() or { tostring(state.raceName) }
			local ok, err = interactNpc(names, root, 3)
			if ok then
				setStage(STATES.VERIFY_V3)
			elseif ok == false then
				recoverStage(err, STATES.UPGRADE_V3)
			end

		elseif state.stage == STATES.VERIFY_V3 then
			local raceName, ver = detectRaceAndVersion()
			if raceName then state.raceName = raceName end
			state.version = math.max(ver, state.serverVersion)
			if state.version >= 3 then
				state.v3Verified = true
				state.retries[STATES.UPGRADE_V3] = 0
				setStage(STATES.COMPLETE)
			elseif now - state.verifyStartedAt >= 10 then
				recoverStage("xác minh V3 thất bại (" .. tostring(state.v3Progress) .. ")", STATES.UPGRADE_V3)
			else
				setStatus(string.format("Race V3 (%s): đang xác minh V3... (%s)",
					tostring(state.raceName), state.v3Progress))
			end

		elseif state.stage == STATES.RECOVERY then
			local left = math.max(0, math.ceil(state.retryAfter - now))
			setStatus(string.format("Race: %s (thử lại sau %ds)", tostring(state.lastError), left))
			if now >= state.retryAfter then
				state.lastInteractAt = 0
				setStage(state.returnStage)
			end

		elseif state.stage == STATES.COMPLETE then
			local raceName, ver = detectRaceAndVersion()
			state.raceName = raceName or state.raceName
			state.version = math.max(state.version, ver)
			setStatus(string.format("Race COMPLETE: %s V%d", tostring(state.raceName), state.version))
		end
	end

	-- =========================================================================
	-- Mode GetRace (độc lập): chỉ Get tộc rồi dừng, KHÔNG nối sang V2/V3.
	-- Ưu tiên handler RACE.Get bên ngoài (V.stepGetRace) nếu hub có sẵn.
	-- =========================================================================
	local function stepGetRace(root, myToken)
		if myToken ~= state.token or state.mode ~= "GetRace" then return end

		if player.Character and player.Character ~= state.lastChar then
			resetOnRespawn(player.Character)
			setStatus("GetRace: chờ hồi sinh...")
			return
		end
		if os.clock() < state.respawnUntil then return end

		local target = V.getTarget
		if not GET_RACE_TARGETS[target] then
			setStatus("GetRace: chỉ hỗ trợ Ghoul hoặc Cyborg")
		end

		-- Tận dụng RACE.Get hiện tại của hub nếu có
		if type(V.stepGetRace) == "function" then
			V.stepGetRace(root, myToken)
			local raceName = detectRaceAndVersion()
			if raceName == target then
				state.getRaceVerified = true
				if target == "Ghoul" and not state.ghoulNotified then
					state.ghoulNotified = true
					pcall(function()
						StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 })
					end)
				end
				setStatus("GetRace COMPLETE: " .. tostring(target))
			else
				setStatus(string.format("GetRace (%s): đang xử lý qua RACE.Get...", tostring(target)))
			end
			return
		end

		-- Không có handler ngoài: chạy cùng state machine (mode GetRace
		-- quyết định nhánh và dừng ở COMPLETE sau VERIFY_RACE)
		stepMachine(root)
	end

	-- =========================================================================
	-- Quản lý task: CHỈ MỘT task chạy tại một thời điểm (token + mode)
	-- =========================================================================
	local function stopRace()
		state.token += 1
		state.mode = nil
		state.stage = STATES.STOPPED
		if farm and farm.leaveCombat then farm.leaveCombat() end
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		-- khôi phục va chạm trước khi vòng noclip cũ tự tắt (đã disconnect trước)
		for part in pairs(changedParts) do
			if part and part.Parent then part.CanCollide = true end
		end
		table.clear(changedParts)
		setStatus("")
	end

	local function startRace(mode)
		stopRace()
		state.mode = mode
		local myToken = state.token
		state.lastChar = player.Character
		state.respawnUntil = 0
		state.target = nil
		state.getRaceTries = 0
		state.getRaceNextAt = 0
		state.getRaceVerified = false
		state.ghoulNotified = false
		table.clear(state.retries)
		table.clear(npcCache)
		table.clear(flowerCache)
		lastDeepScan = 0
		state.touchAt = 0
		state.v2QuestAccepted, state.v3QuestAccepted = false, false
		state.v2Verified, state.v3Verified = false, false
		state.v2Progress, state.v3Progress = "0/3 hoa", "chờ nhiệm vụ"
		state.lastQuestCallAt, state.verifyStartedAt = 0, 0
		state.lastInteractAt = 0
		state.serverVersion = 1
		setStage(STATES.INIT)

		noclipConn = RunService.Stepped:Connect(function()
			if state.token ~= myToken or not state.mode then return end
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then
					changedParts[p] = true
					p.CanCollide = false
				end
			end
		end)

		task.spawn(function()
			while state.token == myToken and state.mode == mode and gui.Parent do
				local ok, err = pcall(function()
					local char, _, root = farm.getParts()
					if not char or not root then
						setStatus(mode .. ": chờ hồi sinh")
						return
					end
					if mode == "Race" then
						stepMachine(root)
					elseif mode == "GetRace" then
						stepGetRace(root, myToken)
					end
				end)
				if not ok then
					warn("[OTF][Race] " .. tostring(err))
				end
				task.wait(0.12)
			end
		end)
	end

	local function setModeEnabled(mode, on)
		if on then
			if state.mode == mode then return end
			echoGuard = true
			if farm and farm.setMode then farm.setMode(nil, true) end
			echoGuard = false
			startRace(mode)
			if ui and ui.setToggleState then
				ui.setToggleState("Race", mode == "Race", true)
				ui.setToggleState("GetRace", mode == "GetRace", true)
			end
		elseif not echoGuard then
			if state.mode == mode then stopRace() end
		end
	end

	-- =========================================================================
	-- Controls: giữ nguyên key, label, thứ tự LayoutOrder như bản cũ
	-- =========================================================================
	ui.createCycle(page, "Target Race", { "Ghoul", "Cyborg" }, 2, function(name)
		if not GET_RACE_TARGETS[name] then name = "Ghoul" end
		V.getTarget, V.buyAt, V.lastReply, V.tries, V.fails = name, nil, nil, 0, 0
		state.target = nil -- machine sẽ re-select target ở SELECT_TARGET
		state.getRaceTries = 0
		state.getRaceVerified = false
		state.ghoulNotified = false
	end)

	ui.createToggle(page, "GetRace", MODE_LABEL.GetRace or "Get Race", 3, function(on) setModeEnabled("GetRace", on) end)
	ui.createToggle(page, "Race", MODE_LABEL.Race or "Auto Race V2-V3", 4, function(on) setModeEnabled("Race", on) end)

	-- =========================================================================
	-- Public API: giữ nguyên tên như bản cũ
	-- =========================================================================
	ctx.farmRace = {
		setEnabled = function(on) if not on then stopRace() end end,
		isEnabled = function() return state.mode ~= nil end,
		getMode = function() return state.mode end,
		getState = function() return state.stage, state.raceName, state.version end,
		callback = function(mode) return function(on) setModeEnabled(mode, on) end end,
	}

	if type(ctx.registerExternalLock) == "function" then
		pcall(ctx.registerExternalLock, RACE_LOCK_KEY, function()
			if state.mode then stopRace() end
		end)
	end

	gui.Destroying:Connect(function()
		if state.mode then stopRace() end
	end)

	-- Nhãn hiển thị tộc hiện tại (nhẹ: chỉ đọc Data/Backpack, không quét Workspace)
	task.spawn(function()
		while gui.Parent do
			local display = normalizeRace(detectRaceAndVersion())
			if not display and type(V.raceName) == "function" then
				local ok, r = pcall(V.raceName)
				if ok then display = normalizeRace(r) end
			end
			current.Text = "Race: " .. (display or "?")
			task.wait(2)
		end
	end)
end
