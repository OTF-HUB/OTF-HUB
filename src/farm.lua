return function(ctx)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local RS = game:GetService("ReplicatedStorage")
	local TeleportService = game:GetService("TeleportService")
	local StarterGui = game:GetService("StarterGui")
	local VirtualUser = game:GetService("VirtualUser")

	local player = ctx.player
	local gui = ctx.gui
	local Theme = ctx.Theme
	local Hooks = ctx.Hooks
	local MODE_LABEL = ctx.MODE_LABEL
	local ui = ctx.ui
	local farmPage = ctx.pages["Farm"]
	local VERIFY_MODE = ctx.VERIFY_MODE == true

	local SPEED, HEIGHT = 250, 30
	local WAIT_HEIGHT = 60
	local ARRIVE_DIST = 12
	local ATTACK_DELAY = 0.035 -- nhịp sàn; tự giãn khi máu quái không tụt
	local ATTACK_MAX_EXTRA = 6
	local MAX_HIT_DIST = 70 -- giới hạn phía client, giới hạn thật của server chưa đo
	local GATHER_RADIUS = 300
	local GATHER_MAX = 12
	local GATHER_SPACING = 4.5
	local FALLBACK_DRIFT = 12
	local LOCK_TOLERANCE = 2
	local CLAIM_TIMEOUT = 1.5
	local DONE_DEBOUNCE = 1.2
	local START_COOLDOWN = 3
	local START_TIMEOUT = 8
	local QUEST_CONFIRM_TIMEOUT = 45.0
	local NO_QUEST_GRACE = 2.5 -- khung quest phải vắng liên tục bấy lâu mới đi nhận
	local KILL_CONFIRM_HIDDEN = 3
	local QUEST_LOST_TIMEOUT = math.huge -- GUI mất mà không xác nhận xong: mặc định không quay về NPC
	local DONE_PHRASES = { "hoàn thành nhiệm vụ", "nhiệm vụ hoàn thành", "quest completed", "quest complete" }
	local BLIND_TIMEOUT = 150
	local SPOT_DWELL = 4
	local BV_NAME = "OTF_LockBV"
	local COUNTER = "%((%d+)%s*/%s*(%d+)%)"
	local CURSED_SHIP_DOOR = Vector3.new(-6500.5, 83.2, -125.1)

	local ZONE = {
		Bone = { Spot = nil, Default = CFrame.new(-9515, 142, 6078), Radius = 250, Names = { "Reborn Skeleton", "Living Zombie", "Demonic Soul", "Posessed Mummy" }, MapHints = { "Haunted" } },
		Cake = { Spot = nil, Default = CFrame.new(-2099, 70, -12142), Radius = 250, Names = { "Cookie Crafter", "Cake Guard", "Baking Staff", "Head Baker" }, MapHints = { "Cake" } },
	}
	local BLACKBEARD = { Names = { "Darkbeard", "Blackbeard" }, Spot = CFrame.new(3779.6, 22.7, -3501.6) }
	local SUMMON = { Args = { "CakePrinceSpawner" }, Cooldown = 10, Timeout = 15, Bosses = { "Cake Prince", "Dough King", "Katakuri" } }
	local HAKI = { Args = { "Buso" }, Marker = "HasBuso", Key = Enum.KeyCode.J, Cooldown = 5 }
	local WEAPON = {
		Order = { "Melee", "Sword", "Fruit", "Gun" },
		Tips = { Melee = { "Melee" }, Sword = { "Sword" }, Fruit = { "Blox Fruit", "Demon Fruit" }, Gun = { "Gun" } },
	}
	local RACE = {
		Poll = 4, V2 = "Alchemist", V3 = "Wenlocktoad",
		V2Npc = { "Alchemist", "Nhà Giả Kim", "Alchemist NPC" },
		V3Npc = { "arowe", "Arowe", "Wenlocktoad" },
		-- CHƯA XÁC MINH trên build hiện tại: tham số và mã trả về của CommF_ cho quest tộc.
		-- Đối chiếu với log [OTF][RaceQuestV2/V3] trong console.
		Quest = { Query = "1", Accept = "2", Submit = "3", CanAccept = 0, Active = 1, Ready = 2, Done = -2 },
		-- CHƯA XÁC MINH: tên object hoa trong workspace
		FlowerAlias = { ["Blue Flower"] = "Flower1", ["Red Flower"] = "Flower2", ["Yellow Flower"] = "Flower3" },
		Get = {
			Ghoul = { { "Ectoplasm", "BuyCheck", 4 }, { "Ectoplasm", "Change", 4 } },
			Cyborg = { { "CyborgTrainer", "Buy" } },
		},
		Bosses = { "Jeremy", "Diamond", "Fajita" },
		FlowerMob = { "Swan Pirate" },
		Flowers = { "Blue Flower", "Red Flower", "Yellow Flower" },
		Manual = {
			Mink = "gom 30 rương (làm tay)", Fishman = "giết Sea Beast (làm tay)",
			Skypiea = "hạ người chơi tộc Sky (làm tay)", Ghoul = "hạ 5 người chơi (làm tay)",
			Cyborg = "đưa 1 Blox Fruit cho NPC (làm tay)",
		},
	}
	local MATERIAL_MAP = {
		none = { Mobs = {}, Spot = nil },
		Ectoplasm = { Mobs = { "Ship Deckhand", "Ship Engineer", "Ship Steward", "Ship Officer" }, Spot = Vector3.new(923.21, 126.98, 32852.83) },
		["Scrap Metal"] = { Mobs = { "Brute", "Pirate", "Factory Staff" }, Spot = nil },
		Leather = { Mobs = { "Pirate", "Galley Pirate", "Forest Pirate" }, Spot = nil },
		["Angel Wings"] = { Mobs = { "God's Guard", "Royal Squad" }, Spot = nil },
		["Magma Ore"] = { Mobs = { "Military Soldier", "Magma Ninja" }, Spot = nil },
		["Mystic Droplet"] = { Mobs = { "Water Fighter", "Sea Soldier" }, Spot = Vector3.new(-3261.5, 291.3, -10596.4) },
		["Conjured Cocoa"] = { Mobs = { "Chocolate Bar Battler", "Sweet Thief" }, Spot = CFrame.new(-2099, 70, -12142).Position },
		["Dragon Scale"] = { Mobs = { "Dragon Crew Warrior", "Dragon Crew Archer" }, Spot = nil },
		Gunpowder = { Mobs = { "Pistol Billionaire" }, Spot = nil },
		["Fish Tail"] = { Mobs = { "Fishman Raider", "Fishman Captain" }, Spot = nil },
		["Mini Tusk"] = { Mobs = { "Mythological Pirate" }, Spot = nil },
	}

	local activeMode, modeToken = nil, 0
	ctx.getActiveMode = function() return activeMode end
	ctx.getModeToken = function() return modeToken end

	local V = {
		weapon = "Melee", gatherEnabled = false, raceCache = {}, raceAt = {}, summonAt = -math.huge, busy = nil, spotSource = "-",
		healthPercent = 30, swordMasteryTarget = 600, selectedMaterial = "none", obsHop = false,
		SHIP_DOOR = Vector3.new(923.21, 126.98, 32852.83),
		SHIP_ENTER_CF = CFrame.new(-6500.5, 87.2, -125.1),
		GHOUL_ECTO_NEED = 100, raidAura = false, AURA_RANGE = 300, AURA_HEIGHT = 48,
		SAFE_TEXTS = { "safe zone", "safezone", "vùng an toàn", "VÙNG AN TOÀN", "khu vực an toàn" },
		SAFE_LEFT = { "left", "leaving", "exit", "rời", "thoát" },
		safe = false, safeAt = 0, safeIgnoreUntil = 0, escape = nil,
		BOAT = "PirateBrigade",
		BOATS = { "PirateGrandBrigade", "PirateBrigade", "PirateSloop", "Dinghy" },
		DOCK = { [2] = CFrame.new(-390, 73, 298), [3] = CFrame.new(-290, 44, 5580) },
		KEYS = { Melee = { "Z", "X", "C" }, Fruit = { "Z", "X", "C", "V" }, Gun = { "Z", "X" } },
		boatParts = {}, auxToken = { RandomBone = 0, Summon = 0 }, reply = {}, same = 0,
	}
	ctx.V = V

	function V.dry() return VERIFY_MODE and (activeMode == "Bone" or activeMode == "Cake") end

	local FORGOTTEN_NPC = Vector3.new(-3054.4, 236.9, -10142.8)
	local FORGOTTEN_SPOT = Vector3.new(-3261.5, 291.3, -10596.4)
	local SeaIds = {
		[2753915549] = 1, [85211729168715] = 1,
		[4442272183] = 2, [79091703265657] = 2,
		[7449423635] = 3, [100117331123089] = 3,
	}
	local MobAlias = { ["Water Fighter"] = { "Võ Sĩ Thủy Quyền", "Võ Sĩ Thuỷ Quyền", "Thủy Quyền", "Thuỷ Quyền" }, ["Skull Slayer"] = { "Kẻ Giết Sọ", "Đầu Lâu Kẻ Tiêu Diệt" } }
	local function entry(level, questName, index, mob, npcPos, mobPos, needCount)
		return {
			Level = level, QuestName = questName, LevelQuest = index,
			MobName = mob, CFrameQuest = CFrame.new(npcPos),
			CFrameMob = mobPos and CFrame.new(mobPos), NeedCount = needCount or 5,
		}
	end
	local QuestData = {
		[1] = {
			entry(625, "FountainQuest", 1, "Galley Pirate", Vector3.new(5259.8, 37.4, 4050), Vector3.new(5551, 78.9, 3930.4), 6),
			entry(650, "FountainQuest", 2, "Galley Captain", Vector3.new(5259.8, 37.4, 4050), Vector3.new(5556.1, 113.5, 4819.1), 6),
		},
		[2] = {
			entry(1425, "ForgottenQuest", 1, "Sea Soldier", FORGOTTEN_NPC, Vector3.new(-3032.2, 70, -9779.6), 5),
			entry(1450, "ForgottenQuest", 2, "Water Fighter", FORGOTTEN_NPC, FORGOTTEN_SPOT, 8),
		},
		[3] = {
			entry(2525, "TikiQuest2", 2, "Isle Champion", Vector3.new(-16541, 54.8, 1051.5), nil, 5),
			entry(2575, "TikiQuest3", 2, "Skull Slayer", Vector3.new(-16665.2, 104.6, 1579.7), nil, 5),
		},
	}
	local SkipQuest = { BartiloQuest = true, CitizenQuest = true }

	local LEVEL_STATES = {
		CHECK_QUEST = "CHECK_QUEST",
		ACCEPT_QUEST = "ACCEPT_QUEST",
		FIND_MONSTERS = "FIND_MONSTERS",
		GATHER_MONSTERS = "GATHER_MONSTERS",
		ATTACK_MONSTERS = "ATTACK_MONSTERS",
		CHECK_KILL_PROGRESS = "CHECK_KILL_PROGRESS",
		VERIFY_QUEST_COMPLETE = "VERIFY_QUEST_COMPLETE",
		RETURN_TO_QUEST_NPC = "RETURN_TO_QUEST_NPC",
		ACCEPT_NEXT_QUEST = "ACCEPT_NEXT_QUEST",
	}

	local activeTween, tweenGoal, noclipConn, beatConn
	local anchorCFrame, anchorMob, anchorPos, extraMob, spotPos, safeWaitPos
	local changed = {}
	local lastDist, lastCheck, fallbackUntil, lastStep, progressGoal = nil, 0, 0, 0, nil
	local currentQuest, lockedQuest, activeKey, hiddenSince, pendingSince
	local levelState = LEVEL_STATES.CHECK_QUEST
	local questLockedKey, questEverSeen, questCompletedAt = nil, false, 0
	local questCompletedKey, questHoldUntil = nil, 0
	local lastStart, questSentAt, questSentKey, acceptedAt, kills = 0, 0, nil, 0, 0
	local verifyStartedAt, questAcceptPending, questAcceptSentAt = 0, false, 0
	local questConfirmedAt = 0
	local trackedAliveSet = {}
	local startOk, questActive, guiWorks = false, false, false
	local questSrc, lastErr, stateName = "-", "-", "Idle"
	local scanAt, scanText = 0, nil
	local spotList, spotAt, spotIndex, spotSince = {}, 0, 1, nil
	local lastAttackAt, lastEquipAt = 0, 0

	-- Queue & adaptive burst state cho fast attack
	local hitQueue, hitQueuedSet = {}, {}
	local adaptiveDelay = ATTACK_DELAY
	local lastHitSentAt = 0

	local function clearHitQueue()
		table.clear(hitQueue)
		table.clear(hitQueuedSet)
		adaptiveDelay = ATTACK_DELAY
	end

	-- Module tách riêng cho chức năng GOM QUÁI
	local gatherModule = {
		records = {},
		activeList = {},
		lastTick = 0,
	}

	local RACE_STATES = {
		CHECK_RACE = "CHECK_RACE",
		CHECK_REQUIREMENTS = "CHECK_REQUIREMENTS",
		SELECT_TARGET_VERSION = "SELECT_TARGET_VERSION",
		UPGRADE_V2 = "UPGRADE_V2",
		VERIFY_V2 = "VERIFY_V2",
		UPGRADE_V3 = "UPGRADE_V3",
		VERIFY_V3 = "VERIFY_V3",
		RECOVERY = "RECOVERY",
		COMPLETE = "COMPLETE",
	}
	local raceUpgrade = {
		token = 0,
		state = RACE_STATES.CHECK_RACE,
		stateEnteredAt = 0,
		raceName = nil,
		version = 1,
		targetVersion = 3,
		attempts = 0,
		retryAfter = 0,
		returnState = RACE_STATES.CHECK_RACE,
		lastError = nil,
		lastInteractAt = 0,
		v2QuestAccepted = false,
		v3QuestAccepted = false,
		lastQuestCallAt = 0,
		verifyStartedAt = 0,
		serverVersion = 1,
		npc = nil,
		npcCache = {},
		flower = nil,
		flowerAt = 0,
		touchAt = 0,
	}

	local function setStatus(state, info)
		stateName = state
		local text = state .. (info and (": " .. info) or "")
		if V.dry() then text = "[VERIFY] " .. text end
		if text == ui.getFarmStatus() then return end
		ui.setFarmStatus(text)
		if (activeMode == "Race" or activeMode == "GetRace") and V.raceLabel then V.raceLabel.Text = text end
		if activeMode == "Raid" and V.raidLabel then V.raidLabel.Text = text end
		ui.refreshActive()
	end

	local function cleanName(n) return (n:gsub("%s*%[.-%]", ""):gsub("%s+$", "")) end
	local function isBossName(rawName) return rawName:find("Boss%]") ~= nil end
	function V.isBoss(rawName)
		local low = string.lower(rawName)
		for _, boss in ipairs(SUMMON.Bosses) do if string.find(low, string.lower(boss), 1, true) then return true end end
		for _, boss in ipairs(BLACKBEARD.Names) do if string.find(low, string.lower(boss), 1, true) then return true end end
		return isBossName(rawName)
	end
	local function namesFor(mob)
		local names = { mob }
		for _, alias in ipairs(MobAlias[mob] or {}) do table.insert(names, alias) end
		for canonical, aliases in pairs(MobAlias) do
			for _, alias in ipairs(aliases) do
				if string.lower(alias) == string.lower(mob) then
					table.insert(names, canonical)
					for _, other in ipairs(aliases) do table.insert(names, other) end
					break
				end
			end
		end
		return names
	end
	local function nameIn(rawName, targetNames)
		local name = string.lower(cleanName(rawName))
		for _, target in ipairs(targetNames) do if string.find(name, string.lower(target), 1, true) then return true end end
		return false
	end
	local function isTarget(rawName, targetNames) return not isBossName(rawName) and nameIn(rawName, targetNames) end

	local Guide, Quests
	task.spawn(function()
		pcall(function() Guide = require(RS:FindFirstChild("GuideModule")) end)
		pcall(function() Quests = require(RS:FindFirstChild("Quests")) end)
	end)

	local function getSea()
		return SeaIds[game.PlaceId] or tonumber(tostring(workspace:GetAttribute("MAP")):match("Sea(%d)"))
	end
	local function getParts()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then return char, hum, root end
	end
	local function shown(obj, pg)
		local node = obj
		while node and node ~= pg do
			if node:IsA("GuiObject") and not node.Visible then return false end
			if node:IsA("ScreenGui") and not node.Enabled then return false end
			node = node.Parent
		end
		return true
	end
	local function counterDone(text)
		local done, need = text:match(COUNTER)
		return done ~= nil and tonumber(done) >= tonumber(need)
	end
	local function parseCounter(text)
		local done, need = text:match(COUNTER)
		if done and need then return tonumber(done), tonumber(need) end
		return nil, nil
	end
	local function parseQuestMobName(text)
		local raw = text:match("Đánh%s+bại%s+%d+%s+([^\n%(]+)") or text:match("Defeat%s+%d+%s+([^\n%(]+)")
		if raw then return (cleanName(raw):gsub("%s+$", ""):gsub("s$", "")) end
		return nil
	end
	-- string.lower chỉ hạ chữ ASCII, nên "HOÀN THÀNH" phải hạ thêm các chữ tiếng Việt
	local VI_UPPER = { "À", "Á", "Ã", "Â", "Ầ", "Đ", "Ệ", "Ị", "Ụ", "Ủ" }
	local VI_LOWER = { "à", "á", "ã", "â", "ầ", "đ", "ệ", "ị", "ụ", "ủ" }
	local function viLower(text)
		local low = string.lower(text)
		if not low:find("[\128-\255]") then return low end
		for i, upper in ipairs(VI_UPPER) do low = low:gsub(upper, VI_LOWER[i]) end
		return low
	end
	local function hasDonePhrase(text)
		local low = viLower(text)
		for _, phrase in ipairs(DONE_PHRASES) do
			if low:find(phrase, 1, true) then return true end
		end
		return false
	end
	local function alive(m)
		if not (m and m.Parent) then return false end
		local hum = m:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0 and m:FindFirstChild("HumanoidRootPart") ~= nil
	end
	local function findMob(accept, from, radius, exclude)
		local folder = workspace:FindFirstChild("Enemies")
		local best, bestDist = nil, radius
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if m ~= exclude and alive(m) and accept(m) then
				local d = (m.HumanoidRootPart.Position - from).Magnitude
				if d < bestDist then best, bestDist = m, d end
			end
		end
		return best
	end
	function V.countMobs(accept)
		local folder = workspace:FindFirstChild("Enemies")
		local count = 0
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			if alive(m) and accept(m) then count += 1 end
		end
		return count
	end
	local function findSpots(names)
		local spots = {}
		local origin = workspace:FindFirstChild("_WorldOrigin")
		local spawns = origin and origin:FindFirstChild("EnemySpawns")
		for _, s in ipairs(spawns and spawns:GetChildren() or {}) do
			if s:IsA("PVInstance") and isTarget(s.Name, names) then table.insert(spots, s:GetPivot().Position) end
		end
		if #spots == 0 then
			local folder = workspace:FindFirstChild("Enemies")
			for _, m in ipairs(folder and folder:GetChildren() or {}) do
				if m:IsA("Model") and isTarget(m.Name, names) and m:FindFirstChild("HumanoidRootPart") then
					table.insert(spots, m.HumanoidRootPart.Position)
				end
			end
		end
		if #spots == 0 then
			for _, m in ipairs(RS:GetChildren()) do
				if m:IsA("Model") and isTarget(m.Name, names) and m:FindFirstChild("HumanoidRootPart") then
					table.insert(spots, m.HumanoidRootPart.Position)
				end
			end
		end
		return spots
	end

	-- ================== MODULE GOM QUÁI (TÁCH BIỆT, CHỈ DÒ ĐÚNG TÊN QUÁI NHIỆM VỤ) ==================
	function gatherModule.isQuestMob(mob, questMobName)
		if not mob or type(questMobName) ~= "string" or questMobName == "" then return false end
		local names = namesFor(questMobName)
		if isTarget(mob.Name, names) then return true end
		local hum = mob:FindFirstChildOfClass("Humanoid")
		return not isBossName(mob.Name) and hum ~= nil and isTarget(hum.DisplayName, names)
	end

	function gatherModule.releaseMob(mob)
		local rec = gatherModule.records[mob]
		if not rec then return end
		gatherModule.records[mob] = nil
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

	function gatherModule.cleanup()
		for mob in pairs(gatherModule.records) do
			gatherModule.releaseMob(mob)
		end
		table.clear(gatherModule.records)
		table.clear(gatherModule.activeList)
		gatherModule.claimTarget = nil
		V.gom = "-"
	end

	function gatherModule.claim()
		if os.clock() - (gatherModule.claimAt or 0) < 1 then return end
		gatherModule.claimAt = os.clock()
		if type(sethiddenproperty) == "function" then pcall(sethiddenproperty, player, "SimulationRadius", math.huge) end
		if type(setsimulationradius) == "function" then pcall(setsimulationradius, math.huge, math.huge) end
	end

	function gatherModule.isLocked(mob)
		local rec = gatherModule.records[mob]
		return rec ~= nil and rec.owned == true
	end

	-- chạy mỗi Heartbeat: gỡ lực đánh bay và ghim quái về đúng slot
	function gatherModule.hold()
		for mob, rec in pairs(gatherModule.records) do
			if not alive(mob) then
				gatherModule.releaseMob(mob)
			elseif rec.owned then
				pcall(function()
					local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
					for _, c in ipairs(hrp:GetChildren()) do
						if c.Name:sub(1, 4) ~= "OTF_" and (c:IsA("BodyMover") or c:IsA("LinearVelocity") or c:IsA("VectorForce") or c:IsA("AngularVelocity")) then
							c:Destroy()
						end
					end
					hum.WalkSpeed, hum.JumpPower, hrp.CanCollide = 0, 0, false
					hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
					if rec.lastSlot and (hrp.Position - rec.lastSlot).Magnitude > LOCK_TOLERANCE then
						hrp.CFrame = CFrame.new(rec.lastSlot) * hrp.CFrame.Rotation
					end
				end)
			end
		end
	end

	function gatherModule.pullMob(mob, slotPos)
		if not alive(mob) or V.isBoss(mob.Name) then
			gatherModule.releaseMob(mob)
			return false
		end
		gatherModule.banned = gatherModule.banned or setmetatable({}, { __mode = "k" })
		if (gatherModule.banned[mob] or 0) > os.clock() then return false end
		local state = false
		pcall(function()
			local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
			local owned = true
			if type(isnetworkowner) == "function" then
				local ok, result = pcall(isnetworkowner, hrp)
				if ok then
					owned = result == true
					if owned then gatherModule.ownerWorks = true end
				end
			end
			-- isnetworkowner chưa từng trả true trên executor này thì không tin kết quả false
			if not gatherModule.ownerWorks then owned = true end
			local rec = gatherModule.records[mob]
			if not owned and (hrp.Position - slotPos).Magnitude > FALLBACK_DRIFT then
				gatherModule.releaseMob(mob)
				if mob == anchorMob then gatherModule.banned[mob] = os.clock() + 3 end
				return
			end
			if not rec then
				rec = { walkSpeed = hum.WalkSpeed, jumpPower = hum.JumpPower, canCollide = hrp.CanCollide,
					origin = hrp.Position, bad = 0, since = os.clock() }
				gatherModule.records[mob] = rec
			end
			rec.owned = owned
			if (rec.origin - slotPos).Magnitude > GATHER_RADIUS + 80 then
				gatherModule.releaseMob(mob)
				gatherModule.banned[mob] = os.clock() + 5
				return
			end
			hum.WalkSpeed, hum.JumpPower, hrp.CanCollide = 0, 0, false
			hrp.AssemblyLinearVelocity = Vector3.zero
			rec.lastSlot = slotPos

			if not owned then
				-- fallback có kiểm soát: chỉ chỉnh lệch nhỏ, tối đa 4 lần/giây
				local align = hrp:FindFirstChild("OTF_GatherAlign")
				if align then align:Destroy() end
				if os.clock() - (rec.cfAt or 0) >= 0.25 then
					rec.cfAt = os.clock()
					hrp.CFrame = CFrame.new(slotPos) * hrp.CFrame.Rotation
				end
				state = true
				return
			end

			local att = hrp:FindFirstChild("OTF_GatherAtt")
			if not att then
				att = Instance.new("Attachment")
				att.Name = "OTF_GatherAtt"
				att.Parent = hrp
			end
			local align = hrp:FindFirstChild("OTF_GatherAlign")
			if not align then
				align = Instance.new("AlignPosition")
				align.Name = "OTF_GatherAlign"
				align.Mode = Enum.PositionAlignmentMode.OneAttachment
				align.Attachment0 = att
				align.MaxForce = 1e5
				align.Responsiveness = 200
				align.RigidityEnabled = true
				align.Parent = hrp
			end
			align.Position = slotPos
			if (hrp.Position - slotPos).Magnitude > 3 then hrp.CFrame = CFrame.new(slotPos) * hrp.CFrame.Rotation end
			state = true
		end)
		return state
	end

	-- quái chưa thuộc quyền mô phỏng của mình thì phải bay lại gần nó trước mới kéo được
	function gatherModule.pickClaim(candidates, count)
		gatherModule.skip = gatherModule.skip or setmetatable({}, { __mode = "k" })
		local function unowned(m)
			if not (alive(m) and gatherModule.ownerWorks and type(isnetworkowner) == "function") then return false end
			local ok, owned = pcall(isnetworkowner, m.HumanoidRootPart)
			return ok and owned ~= true and not gatherModule.records[m]
		end
		local current, now = gatherModule.claimTarget, os.clock()
		if current and unowned(current) then
			if now - gatherModule.claimSince < CLAIM_TIMEOUT then return end
			gatherModule.skip[current] = now + 6
		end
		gatherModule.claimTarget = nil
		for i = 1, count do
			local m = candidates[i].mob
			if unowned(m) and (gatherModule.skip[m] or 0) <= now then
				gatherModule.claimTarget, gatherModule.claimSince = m, now
				return
			end
		end
	end

	function gatherModule.update(centerPos, anchor, accept, questMobName)
		if V.dry() or not centerPos or not alive(anchor) then
			gatherModule.cleanup()
			return
		end
		local match = accept
		if activeMode == "Level" then
			local questMob = questMobName or (lockedQuest and lockedQuest.MobName)
			match = function(m) return gatherModule.isQuestMob(m, questMob) end
		end
		if not match or not match(anchor) then
			gatherModule.cleanup()
			return
		end
		local now = os.clock()
		if now - gatherModule.lastTick < 0.12 then return end
		gatherModule.lastTick = now
		gatherModule.claim()

		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		local candidates = {}
		for _, m in ipairs(folder:GetChildren()) do
			if m ~= anchor and alive(m) and not V.isBoss(m.Name) and match(m) then
				local dist = (m.HumanoidRootPart.Position - centerPos).Magnitude
				if dist <= GATHER_RADIUS then table.insert(candidates, { mob = m, dist = dist }) end
			end
		end
		table.sort(candidates, function(a, b) return a.dist < b.dist end)

		local keep = {}
		table.clear(gatherModule.activeList)
		-- quái mục tiêu đứng đúng tâm, ngay dưới chân
		if gatherModule.pullMob(anchor, centerPos) then
			keep[anchor] = true
			table.insert(gatherModule.activeList, anchor)
		end
		local count = V.gatherEnabled and math.min(#candidates, GATHER_MAX - 1) or 0
		local radius = math.max(GATHER_SPACING, count * GATHER_SPACING / (2 * math.pi))
		for i = 1, count do
			local m = candidates[i].mob
			local angle = (i / count) * math.pi * 2
			local slot = centerPos + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			if gatherModule.pullMob(m, slot) then
				keep[m] = true
				table.insert(gatherModule.activeList, m)
			end
		end
		for mob in pairs(gatherModule.records) do
			if not keep[mob] or not alive(mob) then gatherModule.releaseMob(mob) end
		end
		V.gom = #gatherModule.activeList .. "/" .. (count + 1)
		gatherModule.pickClaim(candidates, count)
	end

	local function isKind(t, kind) return t:IsA("Tool") and table.find(WEAPON.Tips[kind], t.ToolTip) ~= nil end
	local function findToolByKind(kind)
		local char, pack = player.Character, player:FindFirstChild("Backpack")
		for _, holder in ipairs({ char, pack }) do
			for _, t in ipairs(holder and holder:GetChildren() or {}) do
				if isKind(t, kind) then return t end
			end
		end
	end
	local function equipSpecificTool(tool)
		local char, hum = getParts()
		if not char or not tool or not tool.Parent then return nil end
		if tool.Parent ~= char and os.clock() - lastEquipAt >= 0.3 then
			lastEquipAt = os.clock()
			pcall(function() hum:EquipTool(tool) end)
		end
		return tool
	end
	local function equipWeapon(force)
		local char, hum = getParts()
		if not char then return nil end
		local pack = player:FindFirstChild("Backpack")
		local function search(kind)
			for _, holder in ipairs({ char, pack }) do
				for _, t in ipairs(holder and holder:GetChildren() or {}) do
					if isKind(t, kind) then return t end
				end
			end
		end
		local kind = V.override or V.weapon
		local tool = search(kind) or search("Melee")
		if tool and tool.Parent ~= char and (force or os.clock() - lastEquipAt >= 0.3) then
			lastEquipAt = os.clock()
			pcall(function() hum:EquipTool(tool) end)
		end
		return tool, kind
	end

	local function clearForces(root)
		for _, c in ipairs(root:GetChildren()) do if c.Name:sub(1, 4) == "OTF_" then c:Destroy() end end
	end
	local function lockVelocity(root)
		local bv = root:FindFirstChild(BV_NAME) or ui.make("BodyVelocity", { Name = BV_NAME }, root)
		bv.Velocity, bv.MaxForce = Vector3.zero, Vector3.new(1e5, 1e5, 1e5)
		root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	end
	function V.stopAura(root)
		V.raidAura, V.holdPos, V.holdNum, V.holdIsland, V.holdCenter = false, nil, nil, nil, nil
		V.auraHp, V.auraHpAt, V.auraSeenAt, V.raidAnchor, anchorCFrame = nil, nil, nil, nil, nil
		V.cruiseY, V.lastWritten = nil, nil
		if root then clearForces(root) end
	end
	local function onHeartbeat(dt)
		if not activeMode then return end
		pcall(function()
			local _, hum, root = getParts()
			if not root then return end
			if hum.Sit and activeMode ~= "Race" then hum.Sit = false end
			lockVelocity(root)
			gatherModule.hold()
			if anchorCFrame then
				local pos, goal = root.Position, anchorCFrame.Position
				local now = os.clock()
				-- bị server kéo ngược: giảm tốc, bị liên tiếp thì giảm sâu hơn
				if V.lastWritten and (pos - V.lastWritten).Magnitude > 25 then
					V.rubberCount = (now < (V.slowUntil or 0)) and (V.rubberCount or 0) + 1 or 1
					V.slowUntil = now + 4
				end
				local speed = SPEED
				if now < (V.slowUntil or 0) then speed = SPEED * ((V.rubberCount or 1) >= 3 and 0.35 or 0.6) end
				local delta = goal - pos
				local step = math.min(delta.Magnitude, speed * math.min(dt, 0.1))
				local new = delta.Magnitude > 0.05 and pos + delta.Unit * step or goal
				root.CFrame = CFrame.new(new) * anchorCFrame.Rotation
				V.lastWritten = new
			else
				V.lastWritten = nil
			end
		end)
	end

	function V.click(tool)
		local now = os.clock()
		if now - (V.lastActivateAt or 0) >= 0.12 then
			V.lastActivateAt = now
			pcall(function() tool:Activate() end)
		end
		if now - (V.lastVuAt or 0) >= 0.18 then
			V.lastVuAt = now
			pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new()) end)
		end
	end

	local function inHitRange(part)
		local _, _, root = getParts()
		return root ~= nil and part ~= nil and part.Parent ~= nil and (part.Position - root.Position).Magnitude <= MAX_HIT_DIST
	end

	local function enqueueHits(primaryPart, others)
		if inHitRange(primaryPart) and not hitQueuedSet[primaryPart] then
			hitQueuedSet[primaryPart] = true
			table.insert(hitQueue, primaryPart)
		end
		for _, entry in ipairs(others or {}) do
			local model = entry[1]
			local part = entry[2] or (model and model:FindFirstChild("HumanoidRootPart"))
			if inHitRange(part) and not hitQueuedSet[part] and #hitQueue < (ATTACK_MAX_EXTRA + 1) then
				hitQueuedSet[part] = true
				table.insert(hitQueue, part)
			end
		end
	end

	function V.sendHits(part, others)
		local now = os.clock()
		if now - lastHitSentAt < math.max(0.03, adaptiveDelay * 0.8) then return end
		if V.hitBusyAt and now - V.hitBusyAt < 0.15 then return end
		enqueueHits(part, others)
		if #hitQueue == 0 then return end

		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		local mainPart = table.remove(hitQueue, 1)
		local batch = {}
		for _, p in ipairs(hitQueue) do
			if #batch >= ATTACK_MAX_EXTRA then break end
			if p.Parent and p ~= mainPart and p.Parent:IsA("Model") then table.insert(batch, { p.Parent, p }) end
		end
		table.clear(hitQueue)
		table.clear(hitQueuedSet)
		if not net then return end

		lastHitSentAt = now
		pcall(function()
			local atkRemote = net:FindFirstChild("RE/RegisterAttack")
			if atkRemote then atkRemote:FireServer(adaptiveDelay) end

			if not V.hitSender or V.hitChar ~= player.Character then
				local okEnv, send = pcall(function() return getrenv()._G.SendHitsToServer end)
				V.hitSender = (okEnv and type(send) == "function") and send or nil
				V.hitChar = player.Character
			end

			local hitRemote = net:FindFirstChild("RE/RegisterHit")
			local send = V.hitSender
			V.report("HitPath", true, send and "SendHitsToServer" or (hitRemote and "RegisterHit" or "không có remote"))
			if not send then
				if hitRemote then hitRemote:FireServer(mainPart, batch) end
				return
			end
			V.hitBusyAt = now
			task.spawn(function()
				local ok, err = pcall(send, mainPart, batch)
				V.hitBusyAt = nil
				if not ok then
					V.hitSender = nil
					if hitRemote then hitRemote:FireServer(mainPart, batch) end
					adaptiveDelay = math.min(0.09, adaptiveDelay + 0.01)
					V.report("SendHits", false, err)
				end
			end)
		end)
	end

	local function fastAttack()
		if not activeMode or V.dry() then return end
		if activeMode == "Level" and (not lockedQuest or levelState == LEVEL_STATES.CHECK_QUEST or levelState == LEVEL_STATES.ACCEPT_QUEST or levelState == LEVEL_STATES.RETURN_TO_QUEST_NPC or levelState == LEVEL_STATES.ACCEPT_NEXT_QUEST or levelState == LEVEL_STATES.VERIFY_QUEST_COMPLETE) then
			return
		end
		local now = os.clock()
		if now < (V.nextAttackAt or 0) then return end
		local _, _, root = getParts()
		if not root then return end

		local kindOverride = activeMode:find("^Mastery") and activeMode:gsub("^Mastery", "") or nil
		local target = alive(anchorMob) and inHitRange(anchorMob.HumanoidRootPart) and anchorMob or findMob(function() return true end, root.Position, MAX_HIT_DIST)
		if not target then return end
		local tRoot = target:FindFirstChild("HumanoidRootPart")
		if not tRoot or not inHitRange(tRoot) then return end

		local tool, kind
		if kindOverride then
			tool = equipSpecificTool(findToolByKind(kindOverride))
			kind = kindOverride
		else
			tool, kind = equipWeapon(false)
		end
		if not tool then return end

		if now - lastAttackAt > 0.5 then V.hpTarget = nil end
		lastAttackAt = now
		V.nextAttackAt = math.max((V.nextAttackAt or now) + adaptiveDelay, now)
		V.click(tool)
		if kind ~= "Melee" and kind ~= "Sword" then return end

		local others = {}
		local added = { [target] = true }
		local function add(m)
			if #others < ATTACK_MAX_EXTRA and not added[m] and alive(m) and inHitRange(m.HumanoidRootPart) then
				added[m] = true
				table.insert(others, { m, m.HumanoidRootPart })
			end
		end
		for _, m in ipairs(gatherModule.activeList) do add(m) end
		local folder = workspace:FindFirstChild("Enemies")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do add(m) end
		V.sendHits(target:FindFirstChild("Head") or tRoot, others)

		-- backoff: máu không tụt 1 giây thì giãn nhịp, tụt lại thì tăng nhịp dần
		local hum = target:FindFirstChildOfClass("Humanoid")
		if hum then
			local hp = hum.Health
			if V.hpTarget ~= target then
				V.hpTarget, V.hp, V.hpAt = target, hp, now
			elseif hp < (V.hp or hp) then
				V.hp, V.hpAt = hp, now
				adaptiveDelay = math.max(ATTACK_DELAY, adaptiveDelay - 0.01)
			elseif now - (V.hpAt or now) > 1.2 then
				V.hpAt = now
				adaptiveDelay = math.min(0.09, adaptiveDelay + 0.01)
			end
		end
	end

	local function cancelTween()
		anchorCFrame, V.cruiseY, V.lastWritten = nil, nil, nil
	end
	local function resetMove() cancelTween() end
	local function hover(root, goal)
		local p = goal.Position
		local pos = Vector3.new(p.X, math.max(p.Y, 12), p.Z)
		local look = goal.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
		anchorCFrame = CFrame.lookAt(pos, pos + look.Unit)
		return (root.Position - pos).Magnitude <= ARRIVE_DIST
	end
	local function resetCombat()
		anchorCFrame, spotPos, spotSince, anchorMob, anchorPos, extraMob, safeWaitPos = nil, nil, nil, nil, nil, nil, nil
		V.cruiseY, V.lastWritten, V.lockCenter = nil, nil, nil
		gatherModule.cleanup()
	end
	local function leaveCombat() if anchorMob or extraMob or anchorCFrame or next(gatherModule.records) then resetCombat() end end

	local function highWaitGoal(root, basePos)
		local center = safeWaitPos or basePos or root.Position
		safeWaitPos = center
		return CFrame.new(center + Vector3.new(0, WAIT_HEIGHT, 0))
	end

	function V.inSafeZone()
		local now = os.clock()
		if now < V.safeIgnoreUntil then return false end
		if now - V.safeAt < 2 then return V.safe end
		V.safeAt, V.safe = now, false
		local pg = player:FindFirstChild("PlayerGui")
		for _, o in ipairs(pg and pg:GetDescendants() or {}) do
			if o:IsA("TextLabel") and not o:IsDescendantOf(gui) and o.TextTransparency < 0.9 and shown(o, pg) then
				local low = string.lower(o.Text)
				if (low:find("safe zone", 1, true) or low:find("vùng an toàn", 1, true)) and not low:find("exit", 1, true) then
					V.safe = true break
				end
			end
		end
		return V.safe
	end
	function V.escapeSafe(root, dest)
		if not V.inSafeZone() then V.escape = nil return false end
		local now = os.clock()
		V.escape = V.escape or { since = now, turnAt = now, turn = 0, origin = root.Position }
		local e = V.escape
		if now - e.since > 24 then V.escape, V.safeIgnoreUntil = nil, now + 60 return false end
		if now - e.turnAt > 6 then e.turn += 1 e.turnAt = now end
		local goal = (e.turn == 0 and dest) and (dest + Vector3.new(0, 45, 0)) or (e.origin + Vector3.new(math.cos(e.turn * math.pi / 2) * 300, 55, math.sin(e.turn * math.pi / 2) * 300))
		leaveCombat()
		hover(root, CFrame.new(goal))
		setStatus("SafeZone", "đang bay ra ngoài")
		return true
	end

	local function engage(root, accept, spots, label, allowFarMob, questMobName)
		if extraMob and not alive(extraMob) then kills += 1 extraMob = nil end
		if anchorMob and not alive(anchorMob) then
			kills += 1
			gatherModule.releaseMob(anchorMob)
			anchorMob, anchorPos = nil, nil
		end
		local seen = anchorMob or findMob(accept, root.Position, math.huge)
		V.mobMemory = V.mobMemory or {}
		if seen and seen:FindFirstChild("HumanoidRootPart") then
			V.mobMemory[label] = seen.HumanoidRootPart.Position
		elseif #spots == 0 and V.mobMemory[label] then
			spots = { V.mobMemory[label] }
		end
		local dest = seen and seen.HumanoidRootPart.Position or (#spots > 0 and spots[(spotIndex - 1) % #spots + 1]) or nil
		if V.escapeSafe(root, dest) then return end
		if not anchorMob then
			if extraMob then anchorMob, extraMob = extraMob, nil else anchorMob = findMob(accept, root.Position, math.huge) end
			anchorPos = anchorMob and anchorMob.HumanoidRootPart.Position
			-- giữ nguyên tâm gom khi đổi mục tiêu trong cùng cụm
			if anchorPos and V.gatherEnabled then
				if V.lockCenter and (anchorPos - V.lockCenter).Magnitude <= GATHER_RADIUS then
					anchorPos = V.lockCenter
				else
					V.lockCenter = anchorPos
				end
			end
		end
		if not anchorMob then
			gatherModule.cleanup()
			if #spots == 0 then
				if not safeWaitPos then V.report("NoSpot", false, label) setStatus("NoSpot", label) return end
				hover(root, highWaitGoal(root, safeWaitPos))
				setStatus("HighWait", label)
				return
			end
			spotPos = spots[(spotIndex - 1) % #spots + 1]
			hover(root, highWaitGoal(root, spotPos))
			spotSince = spotSince or os.clock()
			if os.clock() - spotSince > SPOT_DWELL * 2.5 then spotIndex += 1 spotSince = nil end
			setStatus("HighWait", label)
			return
		end
		spotPos, spotSince, safeWaitPos = nil, nil, anchorMob.HumanoidRootPart.Position
		local p = anchorMob.HumanoidRootPart.Position
		if not allowFarMob and dest and #spots > 0 and not V.isBoss(anchorMob.Name) then
			local near = false
			for _, s in ipairs(spots) do
				if (p - s).Magnitude < 900 then near = true break end
			end
			if not near then
				gatherModule.releaseMob(anchorMob)
				anchorMob, anchorPos = nil, nil
				return
			end
		end
		-- chỉ bám theo vị trí quái khi không kéo được nó về tâm gom
		local banned = gatherModule.banned and (gatherModule.banned[anchorMob] or 0) > os.clock()
		local locked = V.gatherEnabled and not V.dry() and not banned
		if V.isBoss(anchorMob.Name) or (not locked and (p - anchorPos).Magnitude > 30) then
			anchorPos = p
			V.lockCenter = V.gatherEnabled and p or nil
		end
		gatherModule.update(anchorPos, anchorMob, accept, questMobName)
		local aim, claim = anchorPos, gatherModule.claimTarget
		if V.gatherEnabled and claim and alive(claim) then aim = claim.HumanoidRootPart.Position end
		local there = hover(root, CFrame.new(aim + Vector3.new(0, HEIGHT, 0)))
		setStatus(there and "HoverFarm" or "MoveMob", cleanName(anchorMob.Name))
		return anchorMob
	end

	function V.invoke(args)
		local remote = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("CommF_")
		if not remote then return false, "không thấy CommF_" end
		return pcall(function() return remote:InvokeServer(table.unpack(args)) end)
	end
	function V.report(key, ok, result)
		local text = (ok and "" or "ERR ") .. tostring(result)
		if V.reply[key] == text then return end
		V.reply[key] = text
		print("[OTF][" .. key .. "] " .. text)
	end
	function V.has(name)
		local char, pack = player.Character, player:FindFirstChild("Backpack")
		return (char and char:FindFirstChild(name)) ~= nil or (pack and pack:FindFirstChild(name)) ~= nil
	end
	function V.raceName()
		local ok, race = pcall(function() return player.Data.Race.Value end)
		return (ok and race ~= "") and tostring(race) or nil
	end
	function V.findNpc(from, word)
		local best, bestDist = nil, math.huge
		local lower = string.lower(word)
		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			for _, npc in ipairs(holder and holder:GetChildren() or {}) do
				if npc:IsA("PVInstance") and string.find(string.lower(npc.Name), lower, 1, true) then
					local pos = npc:GetPivot().Position
					local d = (pos - from).Magnitude
					if d < bestDist then best, bestDist = pos, d end
				end
			end
		end
		return best
	end
	function V.pressKey(name)
		pcall(function()
			local vim = game:GetService("VirtualInputManager")
			vim:SendKeyEvent(true, Enum.KeyCode[name], false, game)
			task.wait(0.05)
			vim:SendKeyEvent(false, Enum.KeyCode[name], false, game)
		end)
	end
	function V.ensureHaki()
		local char = getParts()
		if not char then return end
		if char:FindFirstChild(HAKI.Marker) then V.hakiSeen, V.hakiChar = true, char return end
		if V.hakiChar == char and not V.hakiSeen then return end
		if os.clock() - (V.hakiAt or -math.huge) < HAKI.Cooldown then return end
		V.hakiAt, V.hakiChar = os.clock(), char
		local ok, res = V.invoke(HAKI.Args)
		if not ok then V.hakiChar = nil end
		V.report("Haki", ok, res)
	end

	local function normalizeRace(raw)
		if type(raw) ~= "string" or raw == "" then return nil end
		local low = string.lower(raw)
		for _, name in ipairs({ "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg", "Draco" }) do
			if string.find(low, string.lower(name), 1, true) then return name end
		end
		-- RACE.Manual dùng tên Mink/Fishman/Skypiea: giữ nguyên giá trị gốc nếu không khớp danh sách trên
		for name in pairs(RACE.Manual) do
			if string.find(low, string.lower(name), 1, true) then return name end
		end
		return nil
	end
	local function detectRaceVersion()
		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local race, ver = nil, raceUpgrade.serverVersion
		if type(ucfg.getRaceState) == "function" then
			local ok, r, v = pcall(ucfg.getRaceState)
			if ok then
				race = normalizeRace(r)
				if type(v) == "number" then ver = math.max(ver, math.clamp(math.floor(v), 1, 4)) end
			end
		end
		if not race then race = normalizeRace(V.raceName()) end
		local data = player:FindFirstChild("Data")
		if data then
			local rObj = data:FindFirstChild("Race")
			if rObj then
				if not race then race = normalizeRace(rObj.Value) end
				if rObj:FindFirstChild("Evolved") then ver = math.max(ver, 2) end -- CHƯA XÁC MINH
			end
			local vObj = data:FindFirstChild("RaceVersion") or data:FindFirstChild("RaceTier")
			if vObj and type(vObj.Value) == "number" then ver = math.max(ver, math.clamp(math.floor(vObj.Value), 1, 4)) end
		end
		for _, bag in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if bag then
				for _, item in ipairs(bag:GetChildren()) do
					local low = string.lower(item.Name)
					if string.find(low, "v3", 1, true) then ver = math.max(ver, 3)
					elseif string.find(low, "v2", 1, true) then ver = math.max(ver, 2) end
				end
			end
		end
		return race, ver
	end
	local function getBeli()
		local data = player:FindFirstChild("Data")
		local b = data and data:FindFirstChild("Beli")
		return (b and type(b.Value) == "number") and b.Value or 0
	end
	local function inPlayerCharacter(obj)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and (obj == p.Character or obj:IsDescendantOf(p.Character)) then return true end
		end
		return false
	end
	local function findRaceNpcObject(names, from)
		local cached = raceUpgrade.npcCache[names[1]]
		if cached and os.clock() - cached.at < 2 and (not cached.npc or cached.npc.Parent) then return cached.npc end

		local best, bestDist = nil, math.huge
		local lowerNames = {}
		for _, n in ipairs(names) do table.insert(lowerNames, string.lower(n)) end

		local function matchName(raw)
			local low = string.lower(tostring(raw))
			for _, kw in ipairs(lowerNames) do
				if string.find(low, kw, 1, true) then return true end
			end
			return false
		end
		local function consider(obj)
			local ok, piv = pcall(function() return obj:GetPivot().Position end)
			if ok and piv then
				local d = (piv - from).Magnitude
				if d < bestDist then best, bestDist = obj, d end
			end
		end

		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			for _, npc in ipairs(holder and holder:GetChildren() or {}) do
				if npc:IsA("PVInstance") and matchName(npc.Name) then consider(npc) end
			end
		end
		if not best then
			-- Dò mở rộng trong workspace nếu NPC không nằm trong thư mục NPCs
			for _, desc in ipairs(workspace:GetDescendants()) do
				if (desc:IsA("Model") or desc:IsA("BasePart")) and matchName(desc.Name) and not inPlayerCharacter(desc) then
					consider(desc)
				end
			end
		end
		raceUpgrade.npcCache[names[1]] = { npc = best, at = os.clock() }
		return best
	end
	local function missingFlowers()
		local missing = {}
		for _, name in ipairs(RACE.Flowers) do
			local alias = RACE.FlowerAlias[name]
			if not V.has(name) and (not alias or not V.has(alias)) then
				table.insert(missing, name)
			end
		end
		return missing
	end
	local function touchFlower(root, flower)
		if os.clock() - raceUpgrade.touchAt < 0.4 then return end
		raceUpgrade.touchAt = os.clock()
		local targetPart = flower:IsA("BasePart") and flower or flower:FindFirstChildWhichIsA("BasePart", true)
		if targetPart and type(firetouchinterest) == "function" then
			pcall(function()
				firetouchinterest(root, targetPart, 0)
				task.wait(0.03)
				firetouchinterest(root, targetPart, 1)
			end)
		end
		local prompt = flower:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then
			pcall(function() fireproximityprompt(prompt) end)
		end
	end
	local function findSpawnedFlower(root, wanted)
		local cached = raceUpgrade.flower
		if os.clock() - raceUpgrade.flowerAt < 0.7 then
			if cached and cached.Parent and not inPlayerCharacter(cached) then return cached end
			return nil
		end
		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if (obj:IsA("BasePart") and obj.Transparency < 1) or obj:IsA("Model") then
				if not inPlayerCharacter(obj) then
					local lowName = string.lower(obj.Name)
					for _, fname in ipairs(wanted) do
						local alias = RACE.FlowerAlias[fname]
						if string.find(lowName, string.lower(fname), 1, true) or (alias and obj.Name == alias) then
							local ok, piv = pcall(function() return obj:GetPivot().Position end)
							if ok and piv then
								local d = (piv - root.Position).Magnitude
								if d < bestDist then best, bestDist = obj, d end
							end
						end
					end
				end
			end
		end
		raceUpgrade.flower, raceUpgrade.flowerAt = best, os.clock()
		return best
	end
	local function acceptRaceQuest(tier)
		if os.clock() - raceUpgrade.lastQuestCallAt < 3.5 then return false end
		raceUpgrade.lastQuestCallAt = os.clock()
		local name = (tier == 2) and RACE.V2 or RACE.V3
		local flag = (tier == 2) and "v2QuestAccepted" or "v3QuestAccepted"
		local key = "RaceQuestV" .. tier
		local q = RACE.Quest

		local ok, status = V.invoke({ name, q.Query })
		V.report(key, ok, status)
		if not ok then return false end
		if status == q.CanAccept then
			local accepted, res = V.invoke({ name, q.Accept })
			V.report(key .. "Accept", accepted, res)
			raceUpgrade[flag] = accepted
			return accepted
		elseif status == q.Active then
			raceUpgrade[flag] = true
			return true
		elseif status == q.Ready then
			local sent, res = V.invoke({ name, q.Submit })
			V.report(key .. "Submit", sent, res)
			if sent then raceUpgrade[flag] = false end
			return sent
		elseif status == q.Done then
			raceUpgrade.serverVersion = math.max(raceUpgrade.serverVersion, tier)
			return true
		end
		return false
	end
	local function nearRaceNpc(root)
		local npc = raceUpgrade.npc
		return npc ~= nil and npc.Parent ~= nil and (root.Position - npc:GetPivot().Position).Magnitude <= 14
	end
	-- trả về: true = đã tương tác, nil = đang bay / đang chờ, false = lỗi thật
	local function interactRaceNpc(names, root, tier)
		local npc = findRaceNpcObject(names, root.Position)
		if not npc then return false, "không thấy NPC" end
		raceUpgrade.npc = npc
		-- Bay đúng phía trên NPC để ổn định và tránh lệch góc
		local target = npc:GetPivot() * CFrame.new(0, 3.5, 0)
		if not hover(root, target) then
			raceUpgrade.stateEnteredAt = os.clock()
			setStatus("Race", "đang bay tới " .. npc.Name)
			return nil
		end
		if os.clock() - raceUpgrade.lastInteractAt < 2.2 then return nil end
		raceUpgrade.lastInteractAt = os.clock()

		acceptRaceQuest(tier)

		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled then
			local ok = pcall(function()
				if type(fireproximityprompt) == "function" then
					fireproximityprompt(prompt)
				else
					prompt:InputHoldBegin()
					task.wait(math.clamp(prompt.HoldDuration or 0.15, 0.05, 1.0))
					prompt:InputHoldEnd()
				end
			end)
			if ok then return true end
		end

		local click = npc:FindFirstChildWhichIsA("ClickDetector", true)
		if click and type(fireclickdetector) == "function" then
			local ok = pcall(function() fireclickdetector(click) end)
			if ok then return true end
		end

		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or nil
		if ucfg and type(ucfg.onInteractNpc) == "function" then
			local ok, res = pcall(ucfg.onInteractNpc, npc, raceUpgrade.state)
			if ok and res then return true end
		end

		-- Đã ở sát NPC thì không ép nhảy RECOVERY
		if nearRaceNpc(root) then return true end

		return false, "không tương tác được NPC"
	end
	local function transitionRace(nextState)
		raceUpgrade.state = nextState
		raceUpgrade.stateEnteredAt = os.clock()
		if nextState == RACE_STATES.VERIFY_V2 or nextState == RACE_STATES.VERIFY_V3 then
			raceUpgrade.verifyStartedAt = os.clock()
		end
	end
	local function recoverRace(reason, returnState)
		raceUpgrade.attempts += 1
		raceUpgrade.lastError = tostring(reason or "lỗi")
		raceUpgrade.returnState = returnState or RACE_STATES.CHECK_RACE
		raceUpgrade.retryAfter = os.clock() + math.min(20, 3 * raceUpgrade.attempts)
		V.report("Race", false, raceUpgrade.lastError)
		transitionRace(RACE_STATES.RECOVERY)
	end
	local function stepRaceUpgrade(root)
		local now = os.clock()
		if now - raceUpgrade.stateEnteredAt > 90 and raceUpgrade.state ~= RACE_STATES.COMPLETE then
			if raceUpgrade.v2QuestAccepted or raceUpgrade.v3QuestAccepted or nearRaceNpc(root) then
				raceUpgrade.stateEnteredAt = now
			else
				recoverRace("timeout " .. raceUpgrade.state, RACE_STATES.CHECK_RACE)
			end
		end

		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local custom = type(ucfg.races) == "table" and raceUpgrade.raceName and ucfg.races[raceUpgrade.raceName] or nil

		if raceUpgrade.state == RACE_STATES.CHECK_RACE then
			local r, v = detectRaceVersion()
			if not r then
				recoverRace("không đọc được tộc", RACE_STATES.CHECK_RACE)
				setStatus("Race", "RECOVERY: không đọc được tộc")
				return
			end
			raceUpgrade.raceName, raceUpgrade.version = r, v
			transitionRace(RACE_STATES.CHECK_REQUIREMENTS)
			setStatus("Race", "CHECK_RACE: " .. r .. " V" .. v)

		elseif raceUpgrade.state == RACE_STATES.CHECK_REQUIREMENTS then
			if raceUpgrade.version < 2 then
				if custom and type(custom.checkV2) == "function" then
					local ok, ready, miss = pcall(custom.checkV2)
					if not (ok and ready) then setStatus("Race", "Thiếu V2: " .. tostring(miss)) return end
				elseif getBeli() < 500000 then
					setStatus("Race", "Thiếu Beli V2 (<500k)")
					return
				end
			elseif raceUpgrade.targetVersion >= 3 and raceUpgrade.version < 3 then
				if custom and type(custom.checkV3) == "function" then
					local ok, ready, miss = pcall(custom.checkV3)
					if not (ok and ready) then setStatus("Race", "Thiếu V3: " .. tostring(miss)) return end
				elseif getBeli() < 2000000 then
					setStatus("Race", "Thiếu Beli V3 (<2M)")
					return
				end
			end
			raceUpgrade.attempts = 0
			transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
			setStatus("Race", "CHECK_REQUIREMENTS OK")

		elseif raceUpgrade.state == RACE_STATES.SELECT_TARGET_VERSION then
			local r, v = detectRaceVersion()
			if r then raceUpgrade.raceName = r end
			raceUpgrade.version = v
			if v >= raceUpgrade.targetVersion then
				transitionRace(RACE_STATES.COMPLETE)
			elseif v < 2 then
				transitionRace(RACE_STATES.UPGRADE_V2)
			else
				transitionRace(RACE_STATES.UPGRADE_V3)
			end

		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V2 then
			if raceUpgrade.v2QuestAccepted then
				local missing = missingFlowers()
				if #missing > 0 then
					raceUpgrade.stateEnteredAt = now
					local flower = findSpawnedFlower(root, missing)
					if flower then
						leaveCombat()
						local piv = flower:GetPivot()
						setStatus("Race", "V2: nhặt " .. flower.Name)
						if hover(root, piv * CFrame.new(0, 1.5, 0)) then
							touchFlower(root, flower)
						end
						return
					elseif table.find(missing, "Yellow Flower") then
						engage(root, function(m) return isTarget(m.Name, RACE.FlowerMob) end, findSpots(RACE.FlowerMob), "Yellow Flower")
						return
					else
						hover(root, highWaitGoal(root, root.Position))
						setStatus("Race", "V2: chờ hoa xuất hiện: " .. table.concat(missing, ", "))
						return
					end
				end
				leaveCombat()
			end
			local ok, err
			if custom and type(custom.upgradeV2) == "function" then
				setStatus("Race", "UPGRADE_V2: " .. tostring(raceUpgrade.raceName))
				ok, err = pcall(custom.upgradeV2, root)
			else
				ok, err = interactRaceNpc(RACE.V2Npc, root, 2)
			end
			if ok then
				transitionRace(RACE_STATES.VERIFY_V2)
			elseif ok == false then
				recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS)
			end

		elseif raceUpgrade.state == RACE_STATES.VERIFY_V2 then
			local _, v = detectRaceVersion()
			raceUpgrade.version = v
			if v >= 2 then
				raceUpgrade.attempts = 0
				transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
			elseif raceUpgrade.v2QuestAccepted and #missingFlowers() > 0 then
				transitionRace(RACE_STATES.UPGRADE_V2)
			elseif now - raceUpgrade.verifyStartedAt < 8 then
				setStatus("Race", "V2: đang đợi xác nhận...")
			elseif raceUpgrade.v2QuestAccepted or nearRaceNpc(root) then
				transitionRace(RACE_STATES.UPGRADE_V2)
			else
				recoverRace("chưa xác nhận V2", RACE_STATES.UPGRADE_V2)
			end

		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V3 then
			local manualNote = RACE.Manual[raceUpgrade.raceName or ""]
			if manualNote and raceUpgrade.v3QuestAccepted then
				setStatus("Race", "V3 (" .. tostring(raceUpgrade.raceName) .. "): " .. manualNote)
			end
			local ok, err
			if custom and type(custom.upgradeV3) == "function" then
				ok, err = pcall(custom.upgradeV3, root)
			else
				ok, err = interactRaceNpc(RACE.V3Npc, root, 3)
			end
			if ok then
				transitionRace(RACE_STATES.VERIFY_V3)
			elseif ok == false then
				recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS)
			end

		elseif raceUpgrade.state == RACE_STATES.VERIFY_V3 then
			local _, v = detectRaceVersion()
			raceUpgrade.version = v
			if v >= 3 then
				raceUpgrade.attempts = 0
				transitionRace(RACE_STATES.COMPLETE)
			elseif now - raceUpgrade.verifyStartedAt < 8 then
				setStatus("Race", "V3: đang đợi xác nhận...")
			elseif raceUpgrade.v3QuestAccepted or nearRaceNpc(root) then
				transitionRace(RACE_STATES.UPGRADE_V3)
			else
				recoverRace("chưa xác nhận V3", RACE_STATES.UPGRADE_V3)
			end

		elseif raceUpgrade.state == RACE_STATES.RECOVERY then
			local left = math.max(0, math.ceil(raceUpgrade.retryAfter - now))
			setStatus("Race", tostring(raceUpgrade.lastError) .. (left > 0 and (" (" .. left .. "s)") or ""))
			if now >= raceUpgrade.retryAfter then
				raceUpgrade.lastInteractAt = 0
				transitionRace(raceUpgrade.returnState)
			end

		elseif raceUpgrade.state == RACE_STATES.COMPLETE then
			setStatus("Race", "COMPLETE (" .. tostring(raceUpgrade.raceName) .. " V" .. tostring(raceUpgrade.version) .. ")")
		end
	end

	local function readQuestGui()
		local pg = player:FindFirstChild("PlayerGui")
		local main = pg and pg:FindFirstChild("Main")
		local qFrame = main and main:FindFirstChild("Quest")
		if not (qFrame and qFrame:IsA("GuiObject") and shown(qFrame, pg)) then
			V.report("QuestGui", true, not qFrame and "không thấy PlayerGui.Main.Quest" or "khung quest đang ẩn")
			return false, false, nil, nil, nil
		end
		V.report("QuestGui", true, "khung quest đang hiện")
		local done, qDone, qNeed, qMob = false, nil, nil, nil
		for _, obj in ipairs(qFrame:GetDescendants()) do
			if obj:IsA("TextLabel") and obj.Text and obj.Text ~= "" and shown(obj, pg) then
				local cur, need = parseCounter(obj.Text)
				if cur and need then
					qDone, qNeed = cur, need
				end
				if not qMob then
					qMob = parseQuestMobName(obj.Text)
				end
				local low = viLower(obj.Text)
				if counterDone(obj.Text)
					or low:find("completed", 1, true)
					or low:find("hoàn thành", 1, true) and not low:find("chưa hoàn thành", 1, true) and not low:find("để hoàn thành", 1, true)
				then
					done = true
				end
			end
		end
		return true, done, qDone, qNeed, qMob
	end

	-- thông báo "ĐÃ HOÀN THÀNH NHIỆM VỤ" có thể nằm ngoài khung Quest
	local function doneNotices()
		local found = {}
		local pg = player:FindFirstChild("PlayerGui")
		for _, o in ipairs(pg and pg:GetDescendants() or {}) do
			if o:IsA("TextLabel") and o.TextTransparency < 0.9 and shown(o, pg) and not o:IsDescendantOf(gui) and hasDonePhrase(o.Text) then
				found[o] = true
			end
		end
		return found
	end
	-- chỉ tính thông báo xuất hiện sau khi nhận quest hiện tại
	local function newDoneNotice()
		if os.clock() - (V.noticeAt or 0) < 0.8 then return false end
		V.noticeAt = os.clock()
		local now = doneNotices()
		local old = V.oldNotices or {}
		local fresh = false
		for label in pairs(now) do
			if not old[label] then fresh = true end
		end
		V.oldNotices = now
		return fresh
	end

	local function getQuest()
		local ok, level = pcall(function() return player.Data.Level.Value end)
		if not ok then V.report("GetQuest", false, level) return nil end
		local sea = getSea()
		local manual
		for _, q in ipairs(QuestData[sea] or {}) do if q.Level <= level then manual = q end end
		if manual then return table.clone(manual) end

		if type(Quests) == "table" then
			local bestLevel, bestEntry = -1, nil
			for qName, qList in pairs(Quests) do
				if type(qList) == "table" and not SkipQuest[qName] then
					for idx, info in pairs(qList) do
						if type(info) == "table" then
							local req = info.LevelReq or info.level
							local taskMap = info.Task or info.task
							if type(req) == "number" and req <= level and req > bestLevel and type(taskMap) == "table" then
								local mobName, need = next(taskMap)
								-- quest chỉ cần 1 mục tiêu là quest boss, engage() không đánh được
								if mobName and need ~= 1 then
									bestLevel = req
									local npcPos = V.findNpc(Vector3.zero, tostring(qName))
									bestEntry = {
										Level = req,
										QuestName = tostring(qName),
										LevelQuest = tonumber(idx) or 1,
										MobName = cleanName(tostring(mobName)),
										CFrameQuest = npcPos and CFrame.new(npcPos) or nil,
										CFrameMob = nil,
										NeedCount = tonumber(need) or 5,
									}
								end
							end
						end
					end
				end
			end
			if bestEntry then return bestEntry end
		end
		V.report("GetQuest", false, "không có quest cho level " .. tostring(level) .. " (Quests: " .. type(Quests) .. ")")
		return nil
	end

	local function questKey(q)
		return tostring(q.QuestName) .. ":" .. tostring(q.LevelQuest)
	end

	local function syncTrackedKills(accept)
		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		for _, m in ipairs(folder:GetChildren()) do
			if alive(m) and accept(m) then
				trackedAliveSet[m] = true
			end
		end
		for m in pairs(trackedAliveSet) do
			-- chỉ tính chết thật, không tính quái bị lọc tên khác đi
			if not alive(m) then
				trackedAliveSet[m] = nil
				local hum = m:FindFirstChildOfClass("Humanoid")
				if lockedQuest and hum and hum.Health <= 0 then
					lockedQuest.Deaths = (lockedQuest.Deaths or 0) + 1
					if not lockedQuest.HasGuiCounter then
						lockedQuest.KillCount = math.min(lockedQuest.NeedCount or 5, (lockedQuest.KillCount or 0) + 1)
					end
				end
			end
		end
	end

	local function setLevelState(nextState)
		levelState = nextState
		if nextState == LEVEL_STATES.VERIFY_QUEST_COMPLETE then
			verifyStartedAt = os.clock()
		elseif nextState == LEVEL_STATES.CHECK_QUEST or nextState == LEVEL_STATES.ACCEPT_QUEST or nextState == LEVEL_STATES.RETURN_TO_QUEST_NPC or nextState == LEVEL_STATES.ACCEPT_NEXT_QUEST then
			leaveCombat()
		end
	end

	local function stepLevel(root, token)
		local now = os.clock()
		local visible, guiDone, guiCur, guiNeed, guiMob = readQuestGui()
		local fetched = getQuest()
		if visible then V.questGuiSeen, V.noQuestSince = true, nil end
		if player.Character ~= V.questChar then V.questChar, V.respawnAt = player.Character, now end

		if levelState == LEVEL_STATES.CHECK_QUEST then
			leaveCombat()
			currentQuest = fetched or currentQuest
			if visible and guiDone then setStatus(levelState, "chờ GUI quest đóng") return end
			if not currentQuest then setStatus("Idle", "chờ quest") return end
			if visible then
				lockedQuest = {
					QuestName = currentQuest.QuestName,
					LevelQuest = currentQuest.LevelQuest,
					MobName = guiMob and #namesFor(guiMob) > 1 and guiMob or currentQuest.MobName,
					CFrameQuest = currentQuest.CFrameQuest,
					CFrameMob = currentQuest.CFrameMob,
					NeedCount = guiNeed or currentQuest.NeedCount or 5,
					KillCount = guiCur or 0,
					HasGuiCounter = guiCur ~= nil,
					Completed = false,
				}
				questLockedKey = questKey(lockedQuest)
				questEverSeen = true
				questConfirmedAt = now
				hiddenSince = nil
				V.oldNotices = doneNotices()
				setLevelState(LEVEL_STATES.FIND_MONSTERS)
			else
				V.noQuestSince = V.noQuestSince or now
				if now - V.noQuestSince < NO_QUEST_GRACE then setStatus(levelState, "đang đọc khung quest") return end
				V.noQuestSince = nil
				lockedQuest = nil
				questLockedKey = nil
				hiddenSince = nil
				setLevelState(LEVEL_STATES.ACCEPT_QUEST)
			end
			return
		end

		if levelState == LEVEL_STATES.ACCEPT_QUEST or levelState == LEVEL_STATES.RETURN_TO_QUEST_NPC or levelState == LEVEL_STATES.ACCEPT_NEXT_QUEST then
			-- GUI quest còn hiện thì không được bay về NPC
			if visible then setLevelState(LEVEL_STATES.CHECK_QUEST) return end
			local targetQ = fetched or currentQuest or lockedQuest
			if not targetQ then
				leaveCombat()
				setStatus("Idle", "chờ quest")
				return
			end
			currentQuest = targetQ
			-- không gọi leaveCombat mỗi nhịp: nó xóa V.lastWritten, làm mất phát hiện bị kéo ngược
			if anchorMob or extraMob or next(gatherModule.records) then resetCombat() end

			if targetQ.CFrameQuest and targetQ.CFrameQuest.Position.Magnitude > 5 then
				if not hover(root, targetQ.CFrameQuest * CFrame.new(0, 3.5, 0)) then
					setStatus(levelState, targetQ.QuestName)
					return
				end
			end

			if not questAcceptPending and (now - lastStart > START_COOLDOWN) then
				lastStart = now
				questAcceptPending = true
				questAcceptSentAt = now
				questSentAt = now
				questSentKey = questKey(targetQ)
				local oldNotices = doneNotices()
				task.spawn(function()
					local ok, res = V.invoke({ "StartQuest", targetQ.QuestName, targetQ.LevelQuest })
					V.report("StartQuest", ok, res)
					if token ~= modeToken then return end
					questAcceptPending = false
					if ok and res ~= false then
						lockedQuest = {
							QuestName = targetQ.QuestName,
							LevelQuest = targetQ.LevelQuest,
							MobName = targetQ.MobName,
							CFrameQuest = targetQ.CFrameQuest,
							CFrameMob = targetQ.CFrameMob,
							NeedCount = targetQ.NeedCount or 5,
							KillCount = 0,
							HasGuiCounter = false,
							Completed = false,
						}
						questLockedKey = questKey(lockedQuest)
						table.clear(trackedAliveSet)
						V.oldNotices = oldNotices
						questEverSeen = false
						questConfirmedAt = 0
						hiddenSince = nil
						acceptedAt = os.clock()
						anchorCFrame = nil
						clearForces(root)
						setLevelState(LEVEL_STATES.FIND_MONSTERS)
					else
						lockedQuest = nil
						questLockedKey = nil
						questSentAt = 0
						questSentKey = nil
					end
				end)
			end
			setStatus(levelState, targetQ.QuestName)
			return
		end

		if not lockedQuest or not lockedQuest.MobName or lockedQuest.MobName == "" then
			leaveCombat()
			setLevelState(visible and LEVEL_STATES.CHECK_QUEST or LEVEL_STATES.ACCEPT_QUEST)
			return
		end

		local mobFilter = function(m) return gatherModule.isQuestMob(m, lockedQuest.MobName) end
		syncTrackedKills(mobFilter)
		if newDoneNotice() then lockedQuest.Completed, V.noticeSeenAt = true, now end

		if visible then
			questEverSeen = true
			questConfirmedAt = now
			hiddenSince = nil
			if guiMob and guiMob ~= "" then
				if #namesFor(guiMob) > 1 or findMob(function(m) return isTarget(m.Name, namesFor(guiMob)) end, root.Position, math.huge) then
					lockedQuest.MobName = guiMob
				end
			end
			if guiNeed then lockedQuest.NeedCount = guiNeed end
			if guiCur ~= nil then
				if guiCur ~= lockedQuest.KillCount then lockedQuest.Deaths = 0 end
				lockedQuest.HasGuiCounter = true
				lockedQuest.KillCount = guiCur
			end
			if guiCur and guiNeed and guiCur < guiNeed then
				lockedQuest.Completed = false
			elseif guiDone or ((lockedQuest.KillCount or 0) >= (lockedQuest.NeedCount or 1) and lockedQuest.HasGuiCounter) then
				lockedQuest.Completed = true
			end
		else
			hiddenSince = hiddenSince or now
			-- GUI chưa nạp lại sau khi hồi sinh thì chưa tính là mất
			if now - (V.respawnAt or 0) < 5 then hiddenSince = now end
			local hidden = now - hiddenSince
			-- GUI tắt ngay ở lượt giết cuối: số đọc cuối + số quái chết sau đó đã đủ
			if V.noticeSeenAt and now - V.noticeSeenAt < 5 then lockedQuest.Completed = true end
			if not lockedQuest.Completed and questEverSeen and hidden >= KILL_CONFIRM_HIDDEN then
				local total = lockedQuest.HasGuiCounter and (lockedQuest.KillCount or 0) + (lockedQuest.Deaths or 0) or (lockedQuest.KillCount or 0)
				if total >= (lockedQuest.NeedCount or 5) then lockedQuest.Completed = true end
			end
			if lockedQuest.Completed then
				if levelState ~= LEVEL_STATES.VERIFY_QUEST_COMPLETE then
					setLevelState(LEVEL_STATES.VERIFY_QUEST_COMPLETE)
					return
				end
			elseif (not questEverSeen and (lockedQuest.Deaths or 0) == 0 and (V.acceptRetries or 0) < 1 and now - acceptedAt > QUEST_CONFIRM_TIMEOUT and hidden > QUEST_CONFIRM_TIMEOUT)
				or (questEverSeen and hidden > QUEST_LOST_TIMEOUT) then
				V.acceptRetries = (V.acceptRetries or 0) + 1
				V.report("Return", false, string.format("%.0f: GUI không hiện/mất, nhận lại quest", now))
				lockedQuest = nil
				questLockedKey = nil
				hiddenSince = nil
				setLevelState(LEVEL_STATES.ACCEPT_QUEST)
				return
			end
		end

		if levelState == LEVEL_STATES.VERIFY_QUEST_COMPLETE then
			leaveCombat()
			if visible and not guiDone then
				lockedQuest.Completed = false
				hiddenSince = nil
				setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
				return
			end
			if not visible and (now - (hiddenSince or now)) >= DONE_DEBOUNCE then
				questCompletedAt = now
				questCompletedKey = questKey(lockedQuest)
				questHoldUntil = now + DONE_DEBOUNCE
				lockedQuest = nil
				questLockedKey = nil
				questEverSeen = false
				hiddenSince = nil
				V.report("Return", true, string.format("%.0f: quest xong, về NPC", now))
				setLevelState(LEVEL_STATES.RETURN_TO_QUEST_NPC)
			end
			setStatus(LEVEL_STATES.VERIFY_QUEST_COMPLETE, currentQuest and currentQuest.QuestName or "Quest")
			return
		end

		local spots = findSpots(namesFor(lockedQuest.MobName))
		if #spots == 0 and lockedQuest.CFrameMob then
			spots = { lockedQuest.CFrameMob.Position }
		end

		if levelState == LEVEL_STATES.FIND_MONSTERS then
			if findMob(mobFilter, root.Position, math.huge) then
				setLevelState(V.gatherEnabled and LEVEL_STATES.GATHER_MONSTERS or LEVEL_STATES.ATTACK_MONSTERS)
			else
				engage(root, mobFilter, spots, lockedQuest.MobName, true, lockedQuest.MobName)
			end
		elseif levelState == LEVEL_STATES.GATHER_MONSTERS then
			local mob = engage(root, mobFilter, spots, lockedQuest.MobName, true, lockedQuest.MobName)
			if mob and anchorPos then
				gatherModule.update(anchorPos, mob, mobFilter, lockedQuest.MobName)
				setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
			end
		elseif levelState == LEVEL_STATES.ATTACK_MONSTERS then
			engage(root, mobFilter, spots, lockedQuest.MobName, true, lockedQuest.MobName)
			setLevelState(LEVEL_STATES.CHECK_KILL_PROGRESS)
		elseif levelState == LEVEL_STATES.CHECK_KILL_PROGRESS then
			engage(root, mobFilter, spots, lockedQuest.MobName, true, lockedQuest.MobName)
			setStatus(
				"FarmLevel",
				string.format("%s (%d/%d)", cleanName(lockedQuest.MobName), lockedQuest.KillCount or 0, lockedQuest.NeedCount or 5)
			)
			setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
		end
	end

	local function zoneSpots(zone)
		if os.clock() - spotAt <= 5 and #spotList > 0 then return spotList end
		spotAt = os.clock()
		local list = findSpots(zone.Names)
		if #list == 0 and zone.Default then table.insert(list, zone.Default.Position) end
		spotList = list
		return list
	end
	local function stepZone(root, zone, label)
		local spots = zoneSpots(zone)
		engage(root, function(m) return not isBossName(m.Name) and nameIn(m.Name, zone.Names) end, spots, label)
	end
	function V.isSummonBoss(m) return nameIn(m.Name, SUMMON.Bosses) end
	function V.raidIsland(from)
		local locations = workspace:FindFirstChild("_WorldOrigin") and workspace._WorldOrigin:FindFirstChild("Locations")
		local best, bestNum = nil, 0
		for _, o in ipairs(locations and locations:GetChildren() or {}) do
			local num = tonumber(o.Name:match("^Island (%d)$"))
			if num and o:IsA("PVInstance") then
				local pos = o:GetPivot().Position
				if num > bestNum and (pos - from).Magnitude < 4500 then best, bestNum = pos, num end
			end
		end
		return best, bestNum
	end
	function V.stepRaid(root)
		local island, num = V.raidIsland(root.Position)
		if not island then leaveCombat() setStatus("Raid", "chờ vào raid") return end
		local near = function(m) return (m.HumanoidRootPart.Position - root.Position).Magnitude < 1000 end
		if (anchorMob and alive(anchorMob)) or findMob(near, root.Position, math.huge) then
			if anchorMob and alive(anchorMob) and not gatherModule.isLocked(anchorMob) then
				anchorPos = anchorMob.HumanoidRootPart.Position
			end
			engage(root, near, {}, "Raid")
			setStatus("Raid", "Island " .. num)
		elseif V.nextIsland then
			hover(root, CFrame.new(island + Vector3.new(0, 60, 0)))
			setStatus("Raid", "Next Island " .. num)
		end
	end
	function V.isInsideCursedShip(root) return (root.Position - V.SHIP_DOOR).Magnitude < 2000 end
	function V.enterCursedShip(root, onStatus)
		if V.isInsideCursedShip(root) then return true end
		leaveCombat()
		local there = hover(root, CFrame.new(CURSED_SHIP_DOOR + Vector3.new(0, 2, 0)))
		if onStatus then onStatus((root.Position - CURSED_SHIP_DOOR).Magnitude) end
		if there and os.clock() - (V.doorAt or -math.huge) > 3 then
			V.doorAt = os.clock()
			task.spawn(function() V.invoke({ "requestEntrance", V.SHIP_DOOR }) end)
		end
		return false
	end

	local function cleanup()
		resetMove() resetCombat() clearHitQueue()
		local _, _, root = getParts()
		V.stopAura(root)
		spotList, spotAt, spotIndex = {}, 0, 1
		if noclipConn then noclipConn:Disconnect() noclipConn = nil end
		if beatConn then beatConn:Disconnect() beatConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
	end

	local function fireFarmStart(mode, token)
		local label = MODE_LABEL[mode] or mode
		if type(V.onFarmStart) == "function" then pcall(V.onFarmStart, mode, token, label) end
		if type(Hooks) == "table" and type(Hooks.onFarmStart) == "function" then
			pcall(Hooks.onFarmStart, mode, token, label)
		end
	end

	local function step(token)
		if token ~= modeToken then return end
		local char, hum, root = getParts()
		if not char then gatherModule.cleanup() setStatus("Idle", "chờ hồi sinh") return end
		if hum.Sit and activeMode ~= "Race" then hum.Sit = false end
		if activeMode == "Level" then stepLevel(root, token)
		elseif activeMode == "Bone" then stepZone(root, ZONE.Bone, "Haunted Castle")
		elseif activeMode == "Cake" then stepZone(root, ZONE.Cake, "Cake Island")
		elseif activeMode == "Blackbeard" then
			local b = findMob(function(m) return nameIn(m.Name, BLACKBEARD.Names) end, Vector3.zero, math.huge)
			if b then engage(root, function(m) return m == b end, {}, "Blackbeard") else hover(root, highWaitGoal(root, BLACKBEARD.Spot.Position)) setStatus("Blackbeard", "waiting") end
		elseif activeMode == "Raid" then V.stepRaid(root)
		elseif activeMode == "Race" then stepRaceUpgrade(root)
		elseif activeMode == "GetRace" and V.stepGetRace then
			V.stepGetRace(root, token)
			if string.lower(tostring(V.getTarget)) == "ghoul" and string.lower(tostring(V.raceName())) == "ghoul" and not V.ghoulNotified then
				V.ghoulNotified = true
				pcall(function() StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 }) end)
			end
		elseif activeMode == "Materials" then
			local cfg = MATERIAL_MAP[V.selectedMaterial or "none"]
			if not cfg or #cfg.Mobs == 0 then setStatus("Materials", "chọn nguyên liệu") return end
			if V.selectedMaterial == "Ectoplasm" and getSea() == 2 and not V.enterCursedShip(root) then return end
			engage(root, function(m) return isTarget(m.Name, cfg.Mobs) end, cfg.Spot and { cfg.Spot } or findSpots(cfg.Mobs), V.selectedMaterial)
		elseif activeMode == "ObsFarm" then
			local filter = function(x) return not isBossName(x.Name) end
			local m = findMob(filter, root.Position, math.huge)
			if m then
				anchorPos = (anchorMob == m and gatherModule.isLocked(m) and anchorPos) or m.HumanoidRootPart.Position
				anchorMob = m
				gatherModule.update(anchorPos, m, filter)
				hover(root, CFrame.new(anchorPos + Vector3.new(0, HEIGHT + 8, 0)))
				setStatus("ObsFarm", cleanName(m.Name))
			else
				hover(root, highWaitGoal(root, safeWaitPos))
				setStatus("HighWait", "ObsFarm")
			end
		elseif activeMode and activeMode:find("^Mastery") then
			local kind = activeMode:gsub("^Mastery", "")
			local filter = function(x) return not isBossName(x.Name) end
			local tool = findToolByKind(kind)
			local m = findMob(filter, root.Position, math.huge)
			if tool and m then
				anchorPos = (anchorMob == m and gatherModule.isLocked(m) and anchorPos) or m.HumanoidRootPart.Position
				anchorMob = m
				gatherModule.update(anchorPos, m, filter)
				local aimPos = anchorPos + Vector3.new(0, HEIGHT, 0)
				if hover(root, CFrame.lookAt(aimPos, anchorPos)) then
					equipSpecificTool(tool)
					V.click(tool)
				end
				setStatus("Mastery", cleanName(m.Name))
			elseif tool then
				hover(root, highWaitGoal(root, safeWaitPos))
				setStatus("HighWait", activeMode)
			end
		end
	end

	local function setMode(mode)
		if activeMode then ui.setFeature(MODE_LABEL[activeMode], false) end
		modeToken += 1
		local token = modeToken
		activeMode = nil
		questSentAt, questSentKey, hiddenSince = 0, nil, nil
		questLockedKey, questEverSeen, questCompletedAt = nil, false, 0
		questCompletedKey, questHoldUntil = nil, 0
		currentQuest, lockedQuest = nil, nil
		questAcceptPending, questAcceptSentAt, questConfirmedAt = false, 0, 0
		V.oldNotices, V.nextAttackAt, V.hitBusyAt = nil, nil, nil
		V.acceptRetries, V.questChar, V.respawnAt = 0, nil, nil
		V.noQuestSince, V.noticeSeenAt = nil, nil
		table.clear(trackedAliveSet)
		levelState = LEVEL_STATES.CHECK_QUEST
		if mode and V.stopTele then V.stopTele() end
		cleanup()
		activeMode = mode
		if mode == "Race" then
			raceUpgrade.token += 1
			raceUpgrade.attempts = 0
			raceUpgrade.lastError = nil
			raceUpgrade.lastInteractAt = 0
			raceUpgrade.v2QuestAccepted = false
			raceUpgrade.v3QuestAccepted = false
			raceUpgrade.lastQuestCallAt = 0
			raceUpgrade.verifyStartedAt = 0
			raceUpgrade.serverVersion = 1
			raceUpgrade.npc, raceUpgrade.flower, raceUpgrade.flowerAt, raceUpgrade.touchAt = nil, nil, 0, 0
			table.clear(raceUpgrade.npcCache)
			transitionRace(RACE_STATES.CHECK_RACE)
		elseif mode == "GetRace" then
			V.ghoulNotified = false
		end
		for k in pairs(MODE_LABEL) do ui.setToggleState(k, k == mode, true) end
		ui.setFarmStatus("")
		if not mode then return end
		ui.setFeature(MODE_LABEL[mode], true)
		fireFarmStart(mode, token)
		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do
				if p:IsA("BasePart") and p.CanCollide then changed[p] = true p.CanCollide = false end
			end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function()
			while token == modeToken and gui.Parent do
				local ok, err = pcall(step, token)
				if not ok then V.report("Step", false, err) end
				task.wait(0.08)
			end
		end)
		task.spawn(function() while token == modeToken and gui.Parent do pcall(fastAttack) task.wait() end end)
	end

	local function modeCallback(mode)
		return function(on) if on then setMode(mode) elseif activeMode == mode then setMode(nil) end end
	end

	ctx.farm = {
		getSea = getSea, getParts = getParts, cleanName = cleanName, isBossName = isBossName,
		nameIn = nameIn, isTarget = isTarget, findMob = findMob, findSpots = findSpots,
		hover = hover, engage = engage, leaveCombat = leaveCombat, setStatus = setStatus,
		equipWeapon = equipWeapon, equipSpecificTool = equipSpecificTool, findToolByKind = findToolByKind,
		setMode = setMode, modeCallback = modeCallback, shown = shown,
		setWaitHeight = function(h) if type(h) == "number" and h >= 0 then WAIT_HEIGHT = h end end,
		getWaitSpot = function() return safeWaitPos end,
	}

	ui.createCycle(farmPage, "Farm Weapon", WEAPON.Order, 0, function(kind) V.weapon = kind end)
	ui.createToggle(farmPage, "Level", MODE_LABEL.Level, 1, modeCallback("Level"))
	ui.createToggle(farmPage, "GatherMobs", "GOM QUÁI", 1.5, function(on)
		V.gatherEnabled = on
		ui.setFeature("GOM QUÁI", on)
		if not on then gatherModule.cleanup() V.lockCenter = nil end
	end)
	ui.createSection(farmPage, "Bone", 2)
	ui.createToggle(farmPage, "Bone", MODE_LABEL.Bone, 4, modeCallback("Bone"))
	ui.createToggle(farmPage, "RandomBone", "Auto Random Bone", 5, function(on)
		ui.setFeature("Auto Random Bone", on)
		V.auxToken.RandomBone += 1
		local t = V.auxToken.RandomBone
		if on then task.spawn(function()
			while t == V.auxToken.RandomBone and gui.Parent do
				local ok, res = V.invoke({ "Bones", "Buy", 1, 1 })
				if V.boneLabel then V.boneLabel.Text = "Random Bone: " .. tostring(res) end
				task.wait(ok and 1.5 or 4)
			end
		end) end
	end)
	V.boneLabel = ui.make("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "Random Bone: -", Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 6, ZIndex = 55 }, farmPage)
	ui.createSection(farmPage, "Blackbeard", 7)
	ui.createToggle(farmPage, "Blackbeard", MODE_LABEL.Blackbeard, 9, modeCallback("Blackbeard"))
	ui.createSection(farmPage, "Katakuri", 10)
	ui.createToggle(farmPage, "Cake", MODE_LABEL.Cake, 12, modeCallback("Cake"))
	ui.createToggle(farmPage, "Summon", "Summon Katakuri", 13, function(on)
		ui.setFeature("Summon Katakuri", on)
		V.auxToken.Summon += 1
		local t = V.auxToken.Summon
		if on then task.spawn(function() while t == V.auxToken.Summon and gui.Parent do V.invoke(SUMMON.Args) task.wait(SUMMON.Cooldown) end end) end
	end)
	ui.createSection(farmPage, "Instinct / Observation", 14)
	V.obsLabel = ui.make("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "Observation\nĐiểm né hiện tại: ?", Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 16, ZIndex = 55 }, farmPage)
	ui.createToggle(farmPage, "ObsFarm", MODE_LABEL.ObsFarm, 17, modeCallback("ObsFarm"))
	ui.createToggle(farmPage, "ObsHop", "Auto Farm Observation Hop", 18, function(on)
		V.obsHop = on
		if on then pcall(function() TeleportService:Teleport(game.PlaceId, player) end) end
	end)
	ui.createSection(farmPage, "Mastery & Health", 19)
	ui.createToggle(farmPage, "MasteryFruit", MODE_LABEL.MasteryFruit, 22, modeCallback("MasteryFruit"))
	ui.createToggle(farmPage, "MasteryGun", MODE_LABEL.MasteryGun, 23, modeCallback("MasteryGun"))
	ui.createToggle(farmPage, "MasterySword", MODE_LABEL.MasterySword, 25, modeCallback("MasterySword"))
	ui.createSection(farmPage, "Materials", 26)
	ui.createCycle(farmPage, "Choose Material", { "none", "Ectoplasm", "Scrap Metal", "Leather", "Angel Wings", "Magma Ore", "Mystic Droplet", "Conjured Cocoa", "Dragon Scale", "Gunpowder", "Fish Tail", "Mini Tusk" }, 28, function(mat) V.selectedMaterial = mat end, 1)
	ui.createToggle(farmPage, "Materials", MODE_LABEL.Materials, 29, modeCallback("Materials"))

	gui.Destroying:Connect(function() setMode(nil) end)
end
