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
	local ATTACK_DELAY = 0.2 -- nhịp sàn (0.035 cũ là ~28 lần gửi/giây)
	local ATTACK_DELAY_MAX = 0.6
	local ATTACK_MAX_EXTRA = 6
	local MAX_HIT_DIST = 70 -- giới hạn phía client, giới hạn thật của server chưa đo
	local NO_DAMAGE_TIMEOUT = 3 -- gửi hit liên tục bấy lâu mà máu không tụt => xử lý
	local GATHER_RADIUS = 300
	local GATHER_MAX = 12
	local CLUSTER_RADIUS = 6
	local GATHER_VERIFY_TIMEOUT = 5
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

	local SUMMON = { Args = { "CakePrinceSpawner" }, Cooldown = 10, Timeout = 15, Bosses = { "Cake Prince", "Dough King", "Katakuri" } }
	local BLACKBEARD = { Names = { "Darkbeard", "Blackbeard" }, Spot = CFrame.new(3779.6, 22.7, -3501.6) }
	local HAKI = { Args = { "Buso" }, Marker = "HasBuso", Key = Enum.KeyCode.J, Cooldown = 5 }
	local WEAPON = {
		Order = { "Melee", "Sword", "Fruit", "Gun" },
		Tips = { Melee = { "Melee" }, Sword = { "Sword" }, Fruit = { "Blox Fruit", "Demon Fruit" }, Gun = { "Gun" } },
	}
	local RACE = {
		Poll = 4, V2 = "Alchemist", V3 = "Wenlocktoad",
		V2Npc = { "Alchemist", "Nhà Giả Kim", "Alchemist NPC" },
		V3Npc = { "arowe", "Arowe", "Wenlocktoad" },
		Quest = { Query = "1", Accept = "2", Submit = "3", CanAccept = 0, Active = 1, Ready = 2, Done = -2 },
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
		dmg = { hp = setmetatable({}, { __mode = "k" }), since = nil, lastSend = 0, fails = 0, rechecks = 0 },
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
		SELECT_GATHER_POINT = "SELECT_GATHER_POINT",
		GATHER_ALL_MONSTERS = "GATHER_ALL_MONSTERS",
		VERIFY_GATHER = "VERIFY_GATHER",
		ATTACK_MONSTERS = "ATTACK_MONSTERS",
		VERIFY_DAMAGE = "VERIFY_DAMAGE",
		CHECK_KILL_PROGRESS = "CHECK_KILL_PROGRESS",
		VERIFY_QUEST_COMPLETE = "VERIFY_QUEST_COMPLETE",
		RETURN_TO_QUEST_NPC = "RETURN_TO_QUEST_NPC",
		ACCEPT_NEXT_QUEST = "ACCEPT_NEXT_QUEST",
	}
	-- các trạng thái chưa được phép đánh
	local NO_ATTACK = {
		CHECK_QUEST = true, ACCEPT_QUEST = true, RETURN_TO_QUEST_NPC = true, ACCEPT_NEXT_QUEST = true,
		VERIFY_QUEST_COMPLETE = true, SELECT_GATHER_POINT = true, GATHER_ALL_MONSTERS = true, VERIFY_GATHER = true,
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

	local hitQueue, hitQueuedSet = {}, {}
	local adaptiveDelay = ATTACK_DELAY
	local lastHitSentAt = 0

	local function clearHitQueue()
		table.clear(hitQueue)
		table.clear(hitQueuedSet)
		adaptiveDelay = ATTACK_DELAY
		V.dmg.since, V.dmg.fails, V.dmg.rechecks = nil, 0, 0
		table.clear(V.dmg.hp)
	end

	local gatherModule = {
		records = {},
		activeList = {},
		lastTick = 0,
		point = nil, total = 0, clustered = 0,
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
		token = 0, state = RACE_STATES.CHECK_RACE, stateEnteredAt = 0, raceName = nil, version = 1, targetVersion = 3,
		attempts = 0, retryAfter = 0, returnState = RACE_STATES.CHECK_RACE, lastError = nil, lastInteractAt = 0,
		v2QuestAccepted = false, v3QuestAccepted = false, lastQuestCallAt = 0, verifyStartedAt = 0, serverVersion = 1,
		npc = nil, npcCache = {}, flower = nil, flowerAt = 0, touchAt = 0,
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
			for part in pairs(rec.parts) do if part.Parent then part.CanCollide = true end end
		end)
	end
	function gatherModule.cleanup()
		for mob in pairs(gatherModule.records) do gatherModule.releaseMob(mob) end
		table.clear(gatherModule.records)
		table.clear(gatherModule.activeList)
		gatherModule.claimTarget = nil
		gatherModule.point, gatherModule.total, gatherModule.clustered = nil, 0, 0
		V.gom = "-"
	end
	function gatherModule.claim()
		if os.clock() - (gatherModule.claimAt or 0) < 1 then return end
		gatherModule.claimAt = os.clock()
		if type(sethiddenproperty) == "function" then pcall(sethiddenproperty, player, "SimulationRadius", math.huge) end
		if type(setsimulationradius) == "function" then pcall(setsimulationradius, math.huge, math.huge) end
	end
	-- true: client đang mô phỏng quái này (server nhận vị trí mới). Không có API thì không kiểm được.
	function gatherModule.owns(hrp)
		if type(isnetworkowner) ~= "function" then return true, false end
		local ok, result = pcall(isnetworkowner, hrp)
		return ok and result == true, true
	end
	function gatherModule.isBanned(mob)
		gatherModule.banned = gatherModule.banned or setmetatable({}, { __mode = "k" })
		return (gatherModule.banned[mob] or 0) > os.clock()
	end
	function gatherModule.ban(mob, seconds)
		gatherModule.isBanned(mob)
		gatherModule.banned[mob] = os.clock() + seconds
	end
	function gatherModule.isLocked(mob)
		local rec = gatherModule.records[mob]
		return rec ~= nil and rec.owned == true
	end
	function gatherModule.hold()
		for mob, rec in pairs(gatherModule.records) do
			if not alive(mob) or not gatherModule.owns(mob.HumanoidRootPart) then
				gatherModule.releaseMob(mob)
			else
				pcall(function()
					local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
					for _, c in ipairs(hrp:GetChildren()) do
						if c.Name:sub(1, 4) ~= "OTF_" and (c:IsA("BodyMover") or c:IsA("LinearVelocity") or c:IsA("VectorForce") or c:IsA("AngularVelocity")) then
							c:Destroy()
						end
					end
					hum.WalkSpeed, hum.JumpPower = 0, 0
					for part in pairs(rec.parts) do part.CanCollide = false end
					hrp.AssemblyLinearVelocity, hrp.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
					if rec.lastSlot and (hrp.Position - rec.lastSlot).Magnitude > LOCK_TOLERANCE then
						hrp.CFrame = CFrame.new(rec.lastSlot) * hrp.CFrame.Rotation
					end
				end)
			end
		end
	end
	function gatherModule.pullMob(mob, slotPos)
		if not alive(mob) or V.isBoss(mob.Name) or gatherModule.isBanned(mob) then gatherModule.releaseMob(mob); return false end
		local state = false
		pcall(function()
			local hrp, hum = mob.HumanoidRootPart, mob:FindFirstChildOfClass("Humanoid")
			-- không sở hữu thì KHÔNG dời: dời phía client tạo "bóng ma", đánh không mất máu
			if not gatherModule.owns(hrp) then gatherModule.releaseMob(mob) return end
			local rec = gatherModule.records[mob]
			if not rec then
				rec = { walkSpeed = hum.WalkSpeed, jumpPower = hum.JumpPower, origin = hrp.Position, parts = {}, owned = true }
				for _, p in ipairs(mob:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide then rec.parts[p] = true end
				end
				gatherModule.records[mob] = rec
			end
			if (rec.origin - slotPos).Magnitude > GATHER_RADIUS + 80 then gatherModule.releaseMob(mob); gatherModule.ban(mob, 5); return end
			hum.WalkSpeed, hum.JumpPower = 0, 0
			for part in pairs(rec.parts) do part.CanCollide = false end
			hrp.AssemblyLinearVelocity = Vector3.zero
			rec.lastSlot = slotPos
			local att = hrp:FindFirstChild("OTF_GatherAtt") or Instance.new("Attachment")
			att.Name, att.Parent = "OTF_GatherAtt", hrp
			local align = hrp:FindFirstChild("OTF_GatherAlign") or Instance.new("AlignPosition")
			align.Name, align.Mode, align.Attachment0, align.MaxForce, align.Responsiveness, align.RigidityEnabled, align.Parent =
				"OTF_GatherAlign", Enum.PositionAlignmentMode.OneAttachment, att, 1e5, 200, true, hrp
			align.Position = slotPos
			if (hrp.Position - slotPos).Magnitude > 3 then hrp.CFrame = CFrame.new(slotPos) * hrp.CFrame.Rotation end
			state = true
		end)
		return state
	end
	function gatherModule.pickClaim(candidates, count)
		gatherModule.skip = gatherModule.skip or setmetatable({}, { __mode = "k" })
		local function unowned(m)
			if not alive(m) or gatherModule.isBanned(m) then return false end
			return not gatherModule.owns(m.HumanoidRootPart)
		end
		local current, now = gatherModule.claimTarget, os.clock()
		if current and unowned(current) then
			if now - gatherModule.claimSince < CLAIM_TIMEOUT then return end
			gatherModule.skip[current] = now + 6
		end
		gatherModule.claimTarget = nil
		for i = 1, count do
			local m = candidates[i].mob
			if unowned(m) and (gatherModule.skip[m] or 0) <= now then gatherModule.claimTarget, gatherModule.claimSince = m, now; return end
		end
	end
	-- Spec VI.A: tâm gom = vị trí TARGET. Bỏ selectPoint cũ (chọn điểm dày đặc rồi giữ cố định):
	-- mỗi đợt cập nhật lấy lại vị trí sống của TARGET, TARGET chết thì engage đặt anchor mới và tâm tự dời theo.
	function gatherModule.update(centerPos, anchor, accept, questMobName)
		if V.dry() or not centerPos or not alive(anchor) then gatherModule.cleanup(); return end
		local match = accept
		if activeMode == "Level" then
			local questMob = questMobName or (lockedQuest and lockedQuest.MobName)
			match = function(m) return gatherModule.isQuestMob(m, questMob) end
		end
		if not match or not match(anchor) then gatherModule.cleanup(); return end
		local now = os.clock()
		if now - gatherModule.lastTick < 0.12 then return end
		gatherModule.lastTick = now
		gatherModule.claim()
		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		local keep = {}
		table.clear(gatherModule.activeList)
		if not V.gatherEnabled then
			gatherModule.point, gatherModule.total, gatherModule.clustered = nil, 0, 0
			if gatherModule.pullMob(anchor, centerPos) then keep[anchor] = true; table.insert(gatherModule.activeList, anchor) end
			for mob in pairs(gatherModule.records) do if not keep[mob] then gatherModule.releaseMob(mob) end end
			V.gom = "-"
			return
		end
		-- tâm gom bám vị trí thật của TARGET: chưa giữ được thì engage cập nhật centerPos mỗi nhịp
		local point = centerPos
		gatherModule.point = point
		local candidates = {}
		for _, m in ipairs(folder:GetChildren()) do
			if alive(m) and not V.isBoss(m.Name) and not gatherModule.isBanned(m) and match(m) then
				local dist = (m.HumanoidRootPart.Position - point).Magnitude
				if dist <= GATHER_RADIUS then table.insert(candidates, { mob = m, dist = dist }) end
			end
		end
		table.sort(candidates, function(a, b) return a.dist < b.dist end)
		local count = math.min(#candidates, GATHER_MAX)
		local clustered = 0
		for i = 1, count do
			local m = candidates[i].mob
			if gatherModule.pullMob(m, point) then -- mọi quái về đúng một điểm: vị trí TARGET
				keep[m] = true
				table.insert(gatherModule.activeList, m)
				-- Spec VI.E: chỉ khoảng cách thật + sở hữu thật mới tính là "đã vào cụm", quái bóng ma không đếm
				local owned, checkable = gatherModule.owns(m.HumanoidRootPart)
				local inZone = (m.HumanoidRootPart.Position - point).Magnitude <= CLUSTER_RADIUS
				if inZone and (owned or not checkable) then clustered += 1 end
			end
		end
		-- quái biến mất / bị bỏ khỏi danh sách: thả ngay, không giữ mục tiêu không tồn tại
		for mob in pairs(gatherModule.records) do if not keep[mob] or not alive(mob) then gatherModule.releaseMob(mob) end end
		gatherModule.total, gatherModule.clustered = count, clustered
		V.gom = clustered .. "/" .. count
		gatherModule.pickClaim(candidates, count)
	end

	local function isKind(t, kind) return t:IsA("Tool") and table.find(WEAPON.Tips[kind], t.ToolTip) ~= nil end
	local function findToolByKind(kind)
		local char, pack = player.Character, player:FindFirstChild("Backpack")
		for _, holder in ipairs({ char, pack }) do
			for _, t in ipairs(holder and holder:GetChildren() or {}) do if isKind(t, kind) then return t end end
		end
	end
	local function equipSpecificTool(tool)
		local char, hum = getParts()
		if not char or not tool or not tool.Parent then return nil end
		if tool.Parent ~= char and os.clock() - lastEquipAt >= 0.3 then lastEquipAt = os.clock(); pcall(function() hum:EquipTool(tool) end) end
		return tool
	end
	local function equipWeapon(force)
		local char, hum = getParts()
		if not char then return nil end
		local pack = player:FindFirstChild("Backpack")
		local function search(kind)
			for _, holder in ipairs({ char, pack }) do
				for _, t in ipairs(holder and holder:GetChildren() or {}) do if isKind(t, kind) then return t end end
			end
		end
		local kind = V.override or V.weapon
		local tool = search(kind)
		if not tool then tool, kind = search("Melee"), "Melee" end -- trả đúng loại vũ khí đang cầm
		if tool and tool.Parent ~= char and (force or os.clock() - lastEquipAt >= 0.3) then lastEquipAt = os.clock(); pcall(function() hum:EquipTool(tool) end) end
		return tool, kind
	end
	local function clearForces(root) for _, c in ipairs(root:GetChildren()) do if c.Name:sub(1, 4) == "OTF_" then c:Destroy() end end end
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
		if now - (V.lastActivateAt or 0) >= 0.12 then V.lastActivateAt = now; pcall(function() tool:Activate() end) end
		if now - (V.lastVuAt or 0) >= 0.18 then V.lastVuAt = now; pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton1(Vector2.new()) end) end
	end
	local function inHitRange(part)
		local _, _, root = getParts()
		return root ~= nil and part ~= nil and part.Parent ~= nil and (part.Position - root.Position).Magnitude <= MAX_HIT_DIST
	end
	local function enqueueHits(primaryPart, others)
		if inHitRange(primaryPart) and not hitQueuedSet[primaryPart] then hitQueuedSet[primaryPart] = true; table.insert(hitQueue, primaryPart) end
		for _, entry in ipairs(others or {}) do
			local model = entry[1]
			local part = entry[2] or (model and model:FindFirstChild("HumanoidRootPart"))
			if inHitRange(part) and not hitQueuedSet[part] and #hitQueue < (ATTACK_MAX_EXTRA + 1) then hitQueuedSet[part] = true; table.insert(hitQueue, part) end
		end
	end
	function V.sendHits(part, others)
		local now = os.clock()
		if now - lastHitSentAt < math.max(0.03, adaptiveDelay * 0.8) then return false end
		if V.hitBusyAt and now - V.hitBusyAt < 0.15 then return false end
		enqueueHits(part, others)
		if #hitQueue == 0 then return false end
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		local mainPart = table.remove(hitQueue, 1)
		local batch = {}
		for _, p in ipairs(hitQueue) do
			if #batch >= ATTACK_MAX_EXTRA then break end
			if p.Parent and p ~= mainPart and p.Parent:IsA("Model") then table.insert(batch, { p.Parent, p }) end
		end
		table.clear(hitQueue); table.clear(hitQueuedSet)
		if not net then V.report("SendHits", false, "không thấy Modules.Net") return false end
		lastHitSentAt = now
		local ok = pcall(function()
			local atkRemote = net:FindFirstChild("RE/RegisterAttack")
			if atkRemote then atkRemote:FireServer(adaptiveDelay) end
			if not V.hitSender or V.hitChar ~= player.Character then
				local okEnv, send = pcall(function() return getrenv()._G.SendHitsToServer end)
				V.hitSender = (okEnv and type(send) == "function") and send or nil
				V.hitChar = player.Character
			end
			local hitRemote = net:FindFirstChild("RE/RegisterHit")
			local send = (not V.useRemoteHit) and V.hitSender or nil
			if not send then if hitRemote then hitRemote:FireServer(mainPart, batch) end; return end
			V.hitBusyAt = now
			task.spawn(function()
				local sent, err = pcall(send, mainPart, batch)
				V.hitBusyAt = nil
				if not sent then V.hitSender = nil; if hitRemote then hitRemote:FireServer(mainPart, batch) end; V.report("SendHits", false, err) end
			end)
		end)
		return ok
	end
	-- Không tin animation: chỉ máu server tụt mới tính là trúng (Spec VI.B7)
	function V.checkDamage(models)
		local d, now = V.dmg, os.clock()
		local dropped = false
		for _, m in ipairs(models) do
			local hum = m:FindFirstChildOfClass("Humanoid")
			if hum then
				if d.hp[m] and hum.Health < d.hp[m] then dropped = true end
				d.hp[m] = hum.Health
			end
		end
		if now - d.lastSend > 1 then d.since = nil end
		d.lastSend = now
		if dropped then
			d.since, d.fails, d.rechecks, d.okAt = nil, 0, 0, now
			adaptiveDelay = math.max(ATTACK_DELAY, adaptiveDelay - 0.02)
			return true
		end
		d.since = d.since or now
		if now - d.since >= NO_DAMAGE_TIMEOUT then
			d.since = now -- đóng cửa sổ cũ: mỗi timeout chỉ xử lý đúng một lần, không spam phục hồi
			if (d.rechecks or 0) >= 1 then
				V.recoverDamage() -- hết nước cục: đổi đường gửi, bỏ cụm cũ, gom lại
			else
				V.recheckAttack() -- bước 1: kiểm tra lại vũ khí + nới nhịp, giữ nguyên cụm đã gom
			end
			d.rechecks = (d.rechecks or 0) + 1
		end
		return false
	end
	-- Spec VI.B9 bước 1: máu không tụt => kiểm tra lại vũ khí, nới nhịp gửi; khoảng cách và trạng thái
	-- TARGET đã được fastAttack xác minh lại mỗi frame nên không xử lý ở đây
	function V.recheckAttack()
		local d = V.dmg
		adaptiveDelay = math.min(ATTACK_DELAY_MAX, adaptiveDelay + 0.15)
		local _, hum = getParts()
		if hum then pcall(function() hum:UnequipTools() end) end
		lastEquipAt = 0 -- nhịp sau buộc equip lại từ đầu: loại vũ khí kẹt trạng thái
		V.report("Damage", false, string.format("máu không tụt, recheck lần %d", (d.rechecks or 0) + 1))
		setStatus("NoDamage", "kiểm tra lại vũ khí")
	end
	function V.recoverDamage()
		local d = V.dmg
		d.since, d.fails, d.rechecks = nil, d.fails + 1, 0
		for mob in pairs(gatherModule.records) do gatherModule.ban(mob, 8) end -- có thể là quái "bóng ma"
		gatherModule.cleanup()
		V.useRemoteHit = not V.useRemoteHit -- đổi giữa hai đường gửi hit sẵn có
		local _, hum = getParts()
		if hum then pcall(function() hum:UnequipTools() end) end
		lastEquipAt = 0
		adaptiveDelay = math.min(ATTACK_DELAY_MAX, adaptiveDelay + 0.1)
		V.report("Damage", false, string.format("máu không tụt, lần %d, đường gửi: %s", d.fails, V.useRemoteHit and "RegisterHit" or "SendHitsToServer"))
		setStatus("NoDamage", "thử lại lần " .. d.fails)
	end
	-- Spec VI.B: nhân vật → vũ khí → TARGET → khoảng cách → cooldown → đòn hợp lệ → kiểm máu
	local function fastAttack()
		if not activeMode or V.dry() then return end
		if activeMode == "Level" and (not lockedQuest or NO_ATTACK[levelState]) then return end
		local now = os.clock()
		if now < (V.nextAttackAt or 0) then return end
		local char, _, root = getParts()
		if not root then return end
		local function valid(m)
			if activeMode == "Level" then return gatherModule.isQuestMob(m, lockedQuest.MobName) end
			return true
		end
		-- Spec VI.D: một vòng lặp chọn TARGET (vòng di chuyển ở step). Vòng đánh chỉ đánh đúng
		-- anchorMob đó, không tự ý chuyển mục tiêu; TARGET chết thì step đặt anchor mới ở nhịp kế tiếp
		local target = anchorMob
		if not (alive(target) and valid(target)) then return end
		local tRoot = target:FindFirstChild("HumanoidRootPart")
		if not tRoot or not inHitRange(tRoot) then return end
		-- KHÔNG dùng "a and b or c" ở đây: nó cắt mất giá trị trả về thứ hai (kind)
		local kindOverride = activeMode:find("^Mastery") and activeMode:gsub("^Mastery", "") or nil
		local tool, kind
		if kindOverride then
			tool, kind = equipSpecificTool(findToolByKind(kindOverride)), kindOverride
		else
			tool, kind = equipWeapon(false)
		end
		if not tool or tool.Parent ~= char then return end -- chờ cầm xong mới đánh
		lastAttackAt = now
		V.nextAttackAt = now + adaptiveDelay
		V.click(tool)
		if kind ~= "Melee" and kind ~= "Sword" then return end
		local others, models, added = {}, { target }, { [target] = true }
		local function add(m)
			if #others < ATTACK_MAX_EXTRA and not added[m] and m ~= target and alive(m) and valid(m) and inHitRange(m.HumanoidRootPart) then
				added[m] = true
				table.insert(others, { m, m.HumanoidRootPart })
				table.insert(models, m)
			end
		end
		for _, m in ipairs(gatherModule.activeList) do add(m) end
		local folder = workspace:FindFirstChild("Enemies")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do add(m) end
		if V.sendHits(target:FindFirstChild("Head") or tRoot, others) then V.checkDamage(models) end
	end
	local function cancelTween() anchorCFrame, V.cruiseY, V.lastWritten = nil, nil, nil end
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
		V.cruiseY, V.lastWritten = nil, nil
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
				if (low:find("safe zone", 1, true) or low:find("vùng an toàn", 1, true)) and not low:find("exit", 1, true) then V.safe = true break end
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
		leaveCombat(); hover(root, CFrame.new(goal)); setStatus("SafeZone", "đang bay ra ngoài"); return true
	end
	local function engage(root, accept, spots, label, allowFarMob, questMobName)
		if extraMob and not alive(extraMob) then kills += 1 extraMob = nil end
		if anchorMob and not alive(anchorMob) then kills += 1; gatherModule.releaseMob(anchorMob); anchorMob, anchorPos = nil, nil end
		local seen = anchorMob or findMob(accept, root.Position, math.huge)
		V.mobMemory = V.mobMemory or {}
		if seen and seen:FindFirstChild("HumanoidRootPart") then V.mobMemory[label] = seen.HumanoidRootPart.Position
		elseif #spots == 0 and V.mobMemory[label] then spots = { V.mobMemory[label] } end
		local dest = seen and seen.HumanoidRootPart.Position or (#spots > 0 and spots[(spotIndex - 1) % #spots + 1]) or nil
		if V.escapeSafe(root, dest) then return end
		if not anchorMob then
			if extraMob then anchorMob, extraMob = extraMob, nil else anchorMob = findMob(accept, root.Position, math.huge) end
			anchorPos = anchorMob and anchorMob.HumanoidRootPart.Position
		end
		if not anchorMob then
			gatherModule.cleanup()
			if #spots == 0 then if not safeWaitPos then V.report("NoSpot", false, label); setStatus("NoSpot", label); return end; hover(root, highWaitGoal(root, safeWaitPos)); setStatus("HighWait", label); return end
			spotPos = spots[(spotIndex - 1) % #spots + 1]
			hover(root, highWaitGoal(root, spotPos))
			spotSince = spotSince or os.clock()
			if os.clock() - spotSince > SPOT_DWELL * 2.5 then spotIndex += 1 spotSince = nil end
			setStatus("HighWait", label); return
		end
		spotPos, spotSince, safeWaitPos = nil, nil, anchorMob.HumanoidRootPart.Position
		local p = anchorMob.HumanoidRootPart.Position
		if not allowFarMob and dest and #spots > 0 and not V.isBoss(anchorMob.Name) then
			local near = false
			for _, s in ipairs(spots) do if (p - s).Magnitude < 900 then near = true break end end
			if not near then gatherModule.releaseMob(anchorMob); anchorMob, anchorPos = nil, nil; return end
		end
		-- quái chưa bị giữ thì phải bám theo vị trí thật của nó => tâm gom đi theo TARGET (Spec VI.A4)
		if V.isBoss(anchorMob.Name) or (not gatherModule.isLocked(anchorMob) and (p - anchorPos).Magnitude > 8) then anchorPos = p end
		gatherModule.update(anchorPos, anchorMob, accept, questMobName)
		local aim = anchorPos
		if V.gatherEnabled and gatherModule.point then
			local claim = gatherModule.claimTarget
			local gathering = levelState == LEVEL_STATES.GATHER_ALL_MONSTERS or levelState == LEVEL_STATES.VERIFY_GATHER
			if claim and alive(claim) and (gathering or gatherModule.clustered == 0) then
				aim = claim.HumanoidRootPart.Position
			elseif gatherModule.clustered > 0 then
				aim = gatherModule.point
			else
				aim = p
			end
		end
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
	function V.has(name) local char, pack = player.Character, player:FindFirstChild("Backpack"); return (char and char:FindFirstChild(name)) ~= nil or (pack and pack:FindFirstChild(name)) ~= nil end
	function V.raceName() local ok, race = pcall(function() return player.Data.Race.Value end); return (ok and race ~= "") and tostring(race) or nil end
	function V.findNpc(from, word)
		local best, bestDist, lower = nil, math.huge, string.lower(word)
		for _, place in ipairs({ workspace, RS }) do
			local holder = place:FindFirstChild("NPCs")
			for _, npc in ipairs(holder and holder:GetChildren() or {}) do
				if npc:IsA("PVInstance") and string.find(string.lower(npc.Name), lower, 1, true) then
					local d = (npc:GetPivot().Position - from).Magnitude
					if d < bestDist then best, bestDist = npc:GetPivot().Position, d end
				end
			end
		end
		return best
	end
	function V.pressKey(name) pcall(function() local vim = game:GetService("VirtualInputManager"); vim:SendKeyEvent(true, Enum.KeyCode[name], false, game); task.wait(0.05); vim:SendKeyEvent(false, Enum.KeyCode[name], false, game) end) end
	function V.ensureHaki()
		local char = getParts()
		if not char then return end
		if char:FindFirstChild(HAKI.Marker) then V.hakiSeen, V.hakiChar = true, char; return end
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
		for _, name in ipairs({ "Human", "Rabbit", "Shark", "Angel", "Ghoul", "Cyborg", "Draco" }) do if string.find(low, string.lower(name), 1, true) then return name end end
		for name in pairs(RACE.Manual) do if string.find(low, string.lower(name), 1, true) then return name end end
		return nil
	end
	local function detectRaceVersion()
		local ucfg = type(ctx.upgradeRaceConfig) == "table" and ctx.upgradeRaceConfig or {}
		local race, ver = nil, raceUpgrade.serverVersion
		if type(ucfg.getRaceState) == "function" then
			local ok, r, v = pcall(ucfg.getRaceState)
			if ok then race = normalizeRace(r); if type(v) == "number" then ver = math.max(ver, math.clamp(math.floor(v), 1, 4)) end end
		end
		if not race then race = normalizeRace(V.raceName()) end
		local data = player:FindFirstChild("Data")
		if data then
			local rObj = data:FindFirstChild("Race")
			if rObj then if not race then race = normalizeRace(rObj.Value) end; if rObj:FindFirstChild("Evolved") then ver = math.max(ver, 2) end end
			local vObj = data:FindFirstChild("RaceVersion") or data:FindFirstChild("RaceTier")
			if vObj and type(vObj.Value) == "number" then ver = math.max(ver, math.clamp(math.floor(vObj.Value), 1, 4)) end
		end
		for _, bag in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if bag then for _, item in ipairs(bag:GetChildren()) do local low = string.lower(item.Name); if string.find(low, "v3", 1, true) then ver = math.max(ver, 3) elseif string.find(low, "v2", 1, true) then ver = math.max(ver, 2) end end end
		end
		return race, ver
	end
	local function getBeli() local b = player:FindFirstChild("Data") and player.Data:FindFirstChild("Beli"); return (b and type(b.Value) == "number") and b.Value or 0 end
	local function inPlayerCharacter(obj) for _, p in ipairs(Players:GetPlayers()) do if p.Character and (obj == p.Character or obj:IsDescendantOf(p.Character)) then return true end end; return false end
	local function findRaceNpcObject(names, from)
		local cached = raceUpgrade.npcCache[names[1]]
		if cached and os.clock() - cached.at < 2 and (not cached.npc or cached.npc.Parent) then return cached.npc end
		local best, bestDist, lowerNames = nil, math.huge, {}
		for _, n in ipairs(names) do table.insert(lowerNames, string.lower(n)) end
		local function matchName(raw) local low = string.lower(tostring(raw)); for _, kw in ipairs(lowerNames) do if string.find(low, kw, 1, true) then return true end end; return false end
		local function consider(obj) local ok, piv = pcall(function() return obj:GetPivot().Position end); if ok and piv then local d = (piv - from).Magnitude; if d < bestDist then best, bestDist = obj, d end end end
		for _, place in ipairs({ workspace, RS }) do local holder = place:FindFirstChild("NPCs"); for _, npc in ipairs(holder and holder:GetChildren() or {}) do if npc:IsA("PVInstance") and matchName(npc.Name) then consider(npc) end end end
		if not best then for _, desc in ipairs(workspace:GetDescendants()) do if (desc:IsA("Model") or desc:IsA("BasePart")) and matchName(desc.Name) and not inPlayerCharacter(desc) then consider(desc) end end end
		raceUpgrade.npcCache[names[1]] = { npc = best, at = os.clock() }
		return best
	end
	local function missingFlowers() local missing = {}; for _, name in ipairs(RACE.Flowers) do local alias = RACE.FlowerAlias[name]; if not V.has(name) and (not alias or not V.has(alias)) then table.insert(missing, name) end end; return missing end
	local function touchFlower(root, flower)
		if os.clock() - raceUpgrade.touchAt < 0.4 then return end
		raceUpgrade.touchAt = os.clock()
		local targetPart = flower:IsA("BasePart") and flower or flower:FindFirstChildWhichIsA("BasePart", true)
		if targetPart and type(firetouchinterest) == "function" then pcall(function() firetouchinterest(root, targetPart, 0); task.wait(0.03); firetouchinterest(root, targetPart, 1) end) end
		local prompt = flower:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and type(fireproximityprompt) == "function" then pcall(function() fireproximityprompt(prompt) end) end
	end
	local function findSpawnedFlower(root, wanted)
		local cached = raceUpgrade.flower
		if os.clock() - raceUpgrade.flowerAt < 0.7 then if cached and cached.Parent and not inPlayerCharacter(cached) then return cached end; return nil end
		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if ((obj:IsA("BasePart") and obj.Transparency < 1) or obj:IsA("Model")) and not inPlayerCharacter(obj) then
				local lowName = string.lower(obj.Name)
				for _, fname in ipairs(wanted) do
					local alias = RACE.FlowerAlias[fname]
					if string.find(lowName, string.lower(fname), 1, true) or (alias and obj.Name == alias) then
						local ok, piv = pcall(function() return obj:GetPivot().Position end)
						if ok and piv then local d = (piv - root.Position).Magnitude; if d < bestDist then best, bestDist = obj, d end end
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
		local q = RACE.Quest
		local ok, status = V.invoke({ name, q.Query })
		if not ok then return false end
		if status == q.CanAccept then local accepted = V.invoke({ name, q.Accept }); raceUpgrade[flag] = accepted; return accepted
		elseif status == q.Active then raceUpgrade[flag] = true; return true
		elseif status == q.Ready then local sent = V.invoke({ name, q.Submit }); if sent then raceUpgrade[flag] = false end; return sent
		elseif status == q.Done then raceUpgrade.serverVersion = math.max(raceUpgrade.serverVersion, tier); return true end
		return false
	end
	local function nearRaceNpc(root) local npc = raceUpgrade.npc; return npc ~= nil and npc.Parent ~= nil and (root.Position - npc:GetPivot().Position).Magnitude <= 14 end
	local function interactRaceNpc(names, root, tier)
		local npc = findRaceNpcObject(names, root.Position)
		if not npc then return false, "không thấy NPC" end
		raceUpgrade.npc = npc
		if not hover(root, npc:GetPivot() * CFrame.new(0, 3.5, 0)) then raceUpgrade.stateEnteredAt = os.clock(); setStatus("Race", "đang bay tới " .. npc.Name); return nil end
		if os.clock() - raceUpgrade.lastInteractAt < 2.2 then return nil end
		raceUpgrade.lastInteractAt = os.clock()
		acceptRaceQuest(tier)
		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and prompt.Enabled and pcall(function() if type(fireproximityprompt) == "function" then fireproximityprompt(prompt) else prompt:InputHoldBegin(); task.wait(0.15); prompt:InputHoldEnd() end end) then return true end
		local click = npc:FindFirstChildWhichIsA("ClickDetector", true)
		if click and type(fireclickdetector) == "function" and pcall(function() fireclickdetector(click) end) then return true end
		if nearRaceNpc(root) then return true end
		return false, "không tương tác được NPC"
	end
	local function transitionRace(nextState) raceUpgrade.state, raceUpgrade.stateEnteredAt = nextState, os.clock(); if nextState == RACE_STATES.VERIFY_V2 or nextState == RACE_STATES.VERIFY_V3 then raceUpgrade.verifyStartedAt = os.clock() end end
	local function recoverRace(reason, returnState) raceUpgrade.attempts += 1; raceUpgrade.lastError = tostring(reason or "lỗi"); raceUpgrade.returnState = returnState or RACE_STATES.CHECK_RACE; raceUpgrade.retryAfter = os.clock() + math.min(20, 3 * raceUpgrade.attempts); transitionRace(RACE_STATES.RECOVERY) end
	local function stepRaceUpgrade(root)
		local now = os.clock()
		if now - raceUpgrade.stateEnteredAt > 90 and raceUpgrade.state ~= RACE_STATES.COMPLETE then
			if raceUpgrade.v2QuestAccepted or raceUpgrade.v3QuestAccepted or nearRaceNpc(root) then raceUpgrade.stateEnteredAt = now else recoverRace("timeout " .. raceUpgrade.state, RACE_STATES.CHECK_RACE) end
		end
		if raceUpgrade.state == RACE_STATES.CHECK_RACE then
			local r, v = detectRaceVersion()
			if not r then recoverRace("không đọc được tộc", RACE_STATES.CHECK_RACE); return end
			raceUpgrade.raceName, raceUpgrade.version = r, v; transitionRace(RACE_STATES.CHECK_REQUIREMENTS)
		elseif raceUpgrade.state == RACE_STATES.CHECK_REQUIREMENTS then
			if raceUpgrade.version < 2 and getBeli() < 500000 then setStatus("Race", "Thiếu Beli V2 (<500k)"); return end
			if raceUpgrade.targetVersion >= 3 and raceUpgrade.version < 3 and getBeli() < 2000000 then setStatus("Race", "Thiếu Beli V3 (<2M)"); return end
			raceUpgrade.attempts = 0; transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
		elseif raceUpgrade.state == RACE_STATES.SELECT_TARGET_VERSION then
			local r, v = detectRaceVersion(); if r then raceUpgrade.raceName = r end; raceUpgrade.version = v
			transitionRace(v >= raceUpgrade.targetVersion and RACE_STATES.COMPLETE or (v < 2 and RACE_STATES.UPGRADE_V2 or RACE_STATES.UPGRADE_V3))
		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V2 then
			if raceUpgrade.v2QuestAccepted and #missingFlowers() > 0 then
				local flower = findSpawnedFlower(root, missingFlowers())
				if flower then leaveCombat(); if hover(root, flower:GetPivot() * CFrame.new(0, 1.5, 0)) then touchFlower(root, flower) end; return end
				hover(root, highWaitGoal(root, root.Position)); setStatus("Race", "V2: chờ hoa"); return
			end
			local ok, err = interactRaceNpc(RACE.V2Npc, root, 2)
			if ok then transitionRace(RACE_STATES.VERIFY_V2) elseif ok == false then recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS) end
		elseif raceUpgrade.state == RACE_STATES.VERIFY_V2 then
			local _, v = detectRaceVersion(); raceUpgrade.version = v
			if v >= 2 then raceUpgrade.attempts = 0; transitionRace(RACE_STATES.SELECT_TARGET_VERSION)
			elseif now - raceUpgrade.verifyStartedAt >= 8 then transitionRace(RACE_STATES.UPGRADE_V2) end
		elseif raceUpgrade.state == RACE_STATES.UPGRADE_V3 then
			local ok, err = interactRaceNpc(RACE.V3Npc, root, 3)
			if ok then transitionRace(RACE_STATES.VERIFY_V3) elseif ok == false then recoverRace(err, RACE_STATES.CHECK_REQUIREMENTS) end
		elseif raceUpgrade.state == RACE_STATES.VERIFY_V3 then
			local _, v = detectRaceVersion(); raceUpgrade.version = v
			if v >= 3 then raceUpgrade.attempts = 0; transitionRace(RACE_STATES.COMPLETE)
			elseif now - raceUpgrade.verifyStartedAt >= 8 then transitionRace(RACE_STATES.UPGRADE_V3) end
		elseif raceUpgrade.state == RACE_STATES.RECOVERY then
			local left = math.max(0, math.ceil(raceUpgrade.retryAfter - now))
			setStatus("Race", tostring(raceUpgrade.lastError) .. (left > 0 and (" (" .. left .. "s)") or ""))
			if now >= raceUpgrade.retryAfter then raceUpgrade.lastInteractAt = 0; transitionRace(raceUpgrade.returnState) end
		elseif raceUpgrade.state == RACE_STATES.COMPLETE then
			setStatus("Race", "COMPLETE (" .. tostring(raceUpgrade.raceName) .. " V" .. tostring(raceUpgrade.version) .. ")")
		end
	end

	local function readQuestGui()
		local pg = player:FindFirstChild("PlayerGui")
		local main = pg and pg:FindFirstChild("Main")
		local qFrame = main and main:FindFirstChild("Quest")
		if not (qFrame and qFrame:IsA("GuiObject") and shown(qFrame, pg)) then return false, false, nil, nil, nil end
		local done, qDone, qNeed, qMob = false, nil, nil, nil
		for _, obj in ipairs(qFrame:GetDescendants()) do
			if obj:IsA("TextLabel") and obj.Text and obj.Text ~= "" and shown(obj, pg) then
				local cur, need = parseCounter(obj.Text)
				if cur and need then qDone, qNeed = cur, need end
				if not qMob then qMob = parseQuestMobName(obj.Text) end
				local low = viLower(obj.Text)
				if counterDone(obj.Text) or low:find("completed", 1, true) or (low:find("hoàn thành", 1, true) and not low:find("chưa hoàn thành", 1, true) and not low:find("để hoàn thành", 1, true)) then
					done = true
				end
			end
		end
		return true, done, qDone, qNeed, qMob
	end
	local function doneNotices()
		local found, pg = {}, player:FindFirstChild("PlayerGui")
		for _, o in ipairs(pg and pg:GetDescendants() or {}) do
			if o:IsA("TextLabel") and o.TextTransparency < 0.9 and shown(o, pg) and not o:IsDescendantOf(gui) and hasDonePhrase(o.Text) then found[o] = true end
		end
		return found
	end
	local function newDoneNotice()
		if os.clock() - (V.noticeAt or 0) < 0.8 then return false end
		V.noticeAt = os.clock()
		local now, old, fresh = doneNotices(), V.oldNotices or {}, false
		for label in pairs(now) do if not old[label] then fresh = true end end
		V.oldNotices = now
		return fresh
	end
	local function getQuest()
		local ok, level = pcall(function() return player.Data.Level.Value end)
		if not ok then return nil end
		local manual
		for _, q in ipairs(QuestData[getSea()] or {}) do if q.Level <= level then manual = q end end
		if manual then return table.clone(manual) end
		if type(Quests) == "table" then
			local bestLevel, bestEntry = -1, nil
			for qName, qList in pairs(Quests) do
				if type(qList) == "table" and not SkipQuest[qName] then
					for idx, info in pairs(qList) do
						if type(info) == "table" then
							local req, taskMap = info.LevelReq or info.level, info.Task or info.task
							if type(req) == "number" and req <= level and req > bestLevel and type(taskMap) == "table" then
								local mobName, need = next(taskMap)
								if mobName and need ~= 1 then
									bestLevel = req
									local npcPos = V.findNpc(Vector3.zero, tostring(qName))
									bestEntry = { Level = req, QuestName = tostring(qName), LevelQuest = tonumber(idx) or 1, MobName = cleanName(tostring(mobName)), CFrameQuest = npcPos and CFrame.new(npcPos) or nil, NeedCount = tonumber(need) or 5 }
								end
							end
						end
					end
				end
			end
			if bestEntry then return bestEntry end
		end
		return nil
	end
	local function questKey(q) return tostring(q.QuestName) .. ":" .. tostring(q.LevelQuest) end
	local function syncTrackedKills(accept)
		local folder = workspace:FindFirstChild("Enemies")
		if not folder then return end
		for _, m in ipairs(folder:GetChildren()) do if alive(m) and accept(m) then trackedAliveSet[m] = true end end
		for m in pairs(trackedAliveSet) do
			if not alive(m) then
				trackedAliveSet[m] = nil
				local hum = m:FindFirstChildOfClass("Humanoid")
				if lockedQuest and hum and hum.Health <= 0 then
					lockedQuest.Deaths = (lockedQuest.Deaths or 0) + 1
					if not lockedQuest.HasGuiCounter then lockedQuest.KillCount = math.min(lockedQuest.NeedCount or 5, (lockedQuest.KillCount or 0) + 1) end
				end
			end
		end
	end
	local function setLevelState(nextState)
		levelState = nextState
		if nextState == LEVEL_STATES.VERIFY_QUEST_COMPLETE then verifyStartedAt = os.clock()
		elseif nextState == LEVEL_STATES.GATHER_ALL_MONSTERS then V.gatherStartedAt = V.gatherStartedAt or os.clock()
		elseif nextState == LEVEL_STATES.CHECK_QUEST or nextState == LEVEL_STATES.ACCEPT_QUEST or nextState == LEVEL_STATES.RETURN_TO_QUEST_NPC or nextState == LEVEL_STATES.ACCEPT_NEXT_QUEST then leaveCombat() end
	end
	local function stepLevel(root, token)
		local now = os.clock()
		local visible, guiDone, guiCur, guiNeed, guiMob = readQuestGui()
		local fetched = getQuest()
		if visible then V.questGuiSeen, V.noQuestSince = true, nil end
		if player.Character ~= V.questChar then V.questChar, V.respawnAt = player.Character, now end
		if levelState == LEVEL_STATES.CHECK_QUEST then
			leaveCombat(); currentQuest = fetched or currentQuest
			if visible and guiDone then setStatus(levelState, "chờ GUI quest đóng"); return end
			if not currentQuest then setStatus("Idle", "chờ quest"); return end
			if visible then
				lockedQuest = { QuestName = currentQuest.QuestName, LevelQuest = currentQuest.LevelQuest, MobName = guiMob and #namesFor(guiMob) > 1 and guiMob or currentQuest.MobName, CFrameQuest = currentQuest.CFrameQuest, CFrameMob = currentQuest.CFrameMob, NeedCount = guiNeed or currentQuest.NeedCount or 5, KillCount = guiCur or 0, HasGuiCounter = guiCur ~= nil, Completed = false }
				questLockedKey, questEverSeen, questConfirmedAt, hiddenSince = questKey(lockedQuest), true, now, nil
				V.oldNotices = doneNotices()
				setLevelState(LEVEL_STATES.FIND_MONSTERS)
			else
				V.noQuestSince = V.noQuestSince or now
				if now - V.noQuestSince < NO_QUEST_GRACE then setStatus(levelState, "đang đọc khung quest"); return end
				V.noQuestSince, lockedQuest, questLockedKey, hiddenSince = nil, nil, nil, nil
				setLevelState(LEVEL_STATES.ACCEPT_QUEST)
			end
			return
		end
		if levelState == LEVEL_STATES.ACCEPT_QUEST or levelState == LEVEL_STATES.RETURN_TO_QUEST_NPC or levelState == LEVEL_STATES.ACCEPT_NEXT_QUEST then
			if visible then setLevelState(LEVEL_STATES.CHECK_QUEST); return end
			local targetQ = fetched or currentQuest or lockedQuest
			if not targetQ then leaveCombat(); setStatus("Idle", "chờ quest"); return end
			currentQuest = targetQ
			if anchorMob or extraMob or next(gatherModule.records) then resetCombat() end
			if targetQ.CFrameQuest and targetQ.CFrameQuest.Position.Magnitude > 5 and not hover(root, targetQ.CFrameQuest * CFrame.new(0, 3.5, 0)) then
				setStatus(levelState, targetQ.QuestName); return
			end
			if not questAcceptPending and (now - lastStart > START_COOLDOWN) then
				lastStart, questAcceptPending, questAcceptSentAt, questSentAt, questSentKey = now, true, now, now, questKey(targetQ)
				local oldNotices = doneNotices()
				task.spawn(function()
					local ok, res = V.invoke({ "StartQuest", targetQ.QuestName, targetQ.LevelQuest })
					V.report("StartQuest", ok, res)
					if token ~= modeToken then return end
					questAcceptPending = false
					if ok and res ~= false then
						lockedQuest = { QuestName = targetQ.QuestName, LevelQuest = targetQ.LevelQuest, MobName = targetQ.MobName, CFrameQuest = targetQ.CFrameQuest, CFrameMob = targetQ.CFrameMob, NeedCount = targetQ.NeedCount or 5, KillCount = 0, HasGuiCounter = false, Completed = false }
						questLockedKey = questKey(lockedQuest); table.clear(trackedAliveSet); V.oldNotices = oldNotices
						questEverSeen, questConfirmedAt, hiddenSince, acceptedAt = false, 0, nil, os.clock()
						anchorCFrame = nil; clearForces(root); setLevelState(LEVEL_STATES.FIND_MONSTERS)
					else
						lockedQuest, questLockedKey, questSentAt, questSentKey = nil, nil, 0, nil
					end
				end)
			end
			setStatus(levelState, targetQ.QuestName); return
		end
		if not lockedQuest or not lockedQuest.MobName or lockedQuest.MobName == "" then leaveCombat(); setLevelState(visible and LEVEL_STATES.CHECK_QUEST or LEVEL_STATES.ACCEPT_QUEST); return end
		local mobFilter = function(m) return gatherModule.isQuestMob(m, lockedQuest.MobName) end
		syncTrackedKills(mobFilter)
		if newDoneNotice() then lockedQuest.Completed, V.noticeSeenAt = true, now end
		if visible then
			questEverSeen, questConfirmedAt, hiddenSince = true, now, nil
			if guiMob and guiMob ~= "" and (#namesFor(guiMob) > 1 or findMob(function(m) return isTarget(m.Name, namesFor(guiMob)) end, root.Position, math.huge)) then lockedQuest.MobName = guiMob end
			if guiNeed then lockedQuest.NeedCount = guiNeed end
			if guiCur ~= nil then if guiCur ~= lockedQuest.KillCount then lockedQuest.Deaths = 0 end; lockedQuest.HasGuiCounter, lockedQuest.KillCount = true, guiCur end
			if guiCur and guiNeed and guiCur < guiNeed then lockedQuest.Completed = false
			elseif guiDone or ((lockedQuest.KillCount or 0) >= (lockedQuest.NeedCount or 1) and lockedQuest.HasGuiCounter) then lockedQuest.Completed = true end
		else
			hiddenSince = hiddenSince or now
			if now - (V.respawnAt or 0) < 5 then hiddenSince = now end
			local hidden = now - hiddenSince
			if V.noticeSeenAt and now - V.noticeSeenAt < 5 then lockedQuest.Completed = true end
			if not lockedQuest.Completed and questEverSeen and hidden >= KILL_CONFIRM_HIDDEN then
				local total = lockedQuest.HasGuiCounter and (lockedQuest.KillCount or 0) + (lockedQuest.Deaths or 0) or (lockedQuest.KillCount or 0)
				if total >= (lockedQuest.NeedCount or 5) then lockedQuest.Completed = true end
			end
			if lockedQuest.Completed then
				if levelState ~= LEVEL_STATES.VERIFY_QUEST_COMPLETE then setLevelState(LEVEL_STATES.VERIFY_QUEST_COMPLETE); return end
			elseif (not questEverSeen and (lockedQuest.Deaths or 0) == 0 and (V.acceptRetries or 0) < 1 and now - acceptedAt > QUEST_CONFIRM_TIMEOUT and hidden > QUEST_CONFIRM_TIMEOUT) or (questEverSeen and hidden > QUEST_LOST_TIMEOUT) then
				V.acceptRetries = (V.acceptRetries or 0) + 1; lockedQuest, questLockedKey, hiddenSince = nil, nil, nil; setLevelState(LEVEL_STATES.ACCEPT_QUEST); return
			end
		end
		if levelState == LEVEL_STATES.VERIFY_QUEST_COMPLETE then
			leaveCombat()
			if visible and not guiDone then lockedQuest.Completed, hiddenSince = false, nil; setLevelState(LEVEL_STATES.ATTACK_MONSTERS); return end
			if not visible and (now - (hiddenSince or now)) >= DONE_DEBOUNCE then
				questCompletedAt, questCompletedKey, questHoldUntil = now, questKey(lockedQuest), now + DONE_DEBOUNCE
				lockedQuest, questLockedKey, questEverSeen, hiddenSince = nil, nil, false, nil
				setLevelState(LEVEL_STATES.RETURN_TO_QUEST_NPC)
			end
			setStatus(LEVEL_STATES.VERIFY_QUEST_COMPLETE, currentQuest and currentQuest.QuestName or "Quest"); return
		end
		local spots = findSpots(namesFor(lockedQuest.MobName))
		if #spots == 0 and lockedQuest.CFrameMob then spots = { lockedQuest.CFrameMob.Position } end
		local function fight() return engage(root, mobFilter, spots, lockedQuest.MobName, true, lockedQuest.MobName) end
		if levelState == LEVEL_STATES.FIND_MONSTERS then
			if findMob(mobFilter, root.Position, math.huge) then setLevelState(V.gatherEnabled and LEVEL_STATES.SELECT_GATHER_POINT or LEVEL_STATES.ATTACK_MONSTERS)
			else fight() end
		elseif levelState == LEVEL_STATES.SELECT_GATHER_POINT then
			local mob = fight()
			if not V.gatherEnabled then setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
			elseif gatherModule.point then V.gatherStartedAt = nil; setLevelState(LEVEL_STATES.GATHER_ALL_MONSTERS)
			elseif not mob then setLevelState(LEVEL_STATES.FIND_MONSTERS) end
		elseif levelState == LEVEL_STATES.GATHER_ALL_MONSTERS then
			local mob = fight()
			if not V.gatherEnabled then setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
			elseif not mob then setLevelState(LEVEL_STATES.FIND_MONSTERS)
			else setLevelState(LEVEL_STATES.VERIFY_GATHER) end
		elseif levelState == LEVEL_STATES.VERIFY_GATHER then
			fight()
			local done = gatherModule.total > 0 and gatherModule.clustered >= gatherModule.total
			if not V.gatherEnabled or done or now - (V.gatherStartedAt or now) > GATHER_VERIFY_TIMEOUT then
				V.gatherCheckedAt = now
				setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
			else
				setStatus(levelState, V.gom)
				setLevelState(LEVEL_STATES.GATHER_ALL_MONSTERS)
			end
		elseif levelState == LEVEL_STATES.ATTACK_MONSTERS then
			fight(); setLevelState(LEVEL_STATES.VERIFY_DAMAGE)
		elseif levelState == LEVEL_STATES.VERIFY_DAMAGE then
			fight(); setLevelState(LEVEL_STATES.CHECK_KILL_PROGRESS)
		elseif levelState == LEVEL_STATES.CHECK_KILL_PROGRESS then
			fight()
			local progress = string.format("%s (%d/%d)", cleanName(lockedQuest.MobName), lockedQuest.KillCount or 0, lockedQuest.NeedCount or 5)
			if V.gatherEnabled then progress = progress .. " gom " .. tostring(V.gom or "-") end
			if V.dmg.fails > 0 then setStatus("NoDamage", progress) else setStatus("FarmLevel", progress) end
			-- quái tách khỏi cụm / quái mới: gom lại (cách nhau ít nhất 8 giây để không kẹt)
			if V.gatherEnabled and gatherModule.clustered < gatherModule.total and now - (V.gatherCheckedAt or 0) > 8 then
				V.gatherStartedAt = nil
				setLevelState(LEVEL_STATES.GATHER_ALL_MONSTERS)
			else
				setLevelState(LEVEL_STATES.ATTACK_MONSTERS)
			end
		end
	end

	function V.isSummonBoss(m) return nameIn(m.Name, SUMMON.Bosses) end
	function V.raidIsland(from)
		local locations = workspace:FindFirstChild("_WorldOrigin") and workspace._WorldOrigin:FindFirstChild("Locations")
		local best, bestNum = nil, 0
		for _, o in ipairs(locations and locations:GetChildren() or {}) do
			local num = tonumber(o.Name:match("^Island (%d)$"))
			if num and o:IsA("PVInstance") then local pos = o:GetPivot().Position; if num > bestNum and (pos - from).Magnitude < 4500 then best, bestNum = pos, num end end
		end
		return best, bestNum
	end
	function V.stepRaid(root)
		local island, num = V.raidIsland(root.Position)
		if not island then leaveCombat(); setStatus("Raid", "chờ vào raid"); return end
		local near = function(m) return (m.HumanoidRootPart.Position - root.Position).Magnitude < 1000 end
		if (anchorMob and alive(anchorMob)) or findMob(near, root.Position, math.huge) then
			if anchorMob and alive(anchorMob) and not gatherModule.isLocked(anchorMob) then anchorPos = anchorMob.HumanoidRootPart.Position end
			engage(root, near, {}, "Raid"); setStatus("Raid", "Island " .. num)
		elseif V.nextIsland then hover(root, CFrame.new(island + Vector3.new(0, 60, 0))); setStatus("Raid", "Next Island " .. num) end
	end
	function V.isInsideCursedShip(root) return (root.Position - V.SHIP_DOOR).Magnitude < 2000 end
	function V.enterCursedShip(root, onStatus)
		if V.isInsideCursedShip(root) then return true end
		leaveCombat()
		local there = hover(root, CFrame.new(CURSED_SHIP_DOOR + Vector3.new(0, 2, 0)))
		if onStatus then onStatus((root.Position - CURSED_SHIP_DOOR).Magnitude) end
		if there and os.clock() - (V.doorAt or -math.huge) > 3 then V.doorAt = os.clock(); task.spawn(function() V.invoke({ "requestEntrance", V.SHIP_DOOR }) end) end
		return false
	end

	local function cleanup()
		resetMove(); resetCombat(); clearHitQueue()
		local _, _, root = getParts(); V.stopAura(root)
		spotList, spotAt, spotIndex = {}, 0, 1
		if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
		if beatConn then beatConn:Disconnect(); beatConn = nil end
		for part in pairs(changed) do if part.Parent then part.CanCollide = true end end
		table.clear(changed)
	end
	local function fireFarmStart(mode, token)
		local label = MODE_LABEL[mode] or mode
		if type(V.onFarmStart) == "function" then pcall(V.onFarmStart, mode, token, label) end
		if type(Hooks) == "table" and type(Hooks.onFarmStart) == "function" then pcall(Hooks.onFarmStart, mode, token, label) end
	end
	local function step(token)
		if token ~= modeToken then return end
		local char, hum, root = getParts()
		if not char then gatherModule.cleanup(); setStatus("Idle", "chờ hồi sinh"); return end
		if hum.Sit and activeMode ~= "Race" then hum.Sit = false end
		if activeMode == "Level" then stepLevel(root, token)
		elseif activeMode == "Blackbeard" then
			local b = findMob(function(m) return nameIn(m.Name, BLACKBEARD.Names) end, Vector3.zero, math.huge)
			if b then engage(root, function(m) return m == b end, {}, "Blackbeard") else hover(root, highWaitGoal(root, BLACKBEARD.Spot.Position)); setStatus("Blackbeard", "waiting") end
		elseif activeMode == "Raid" then V.stepRaid(root)
		elseif activeMode == "Race" then stepRaceUpgrade(root)
		elseif activeMode == "GetRace" and V.stepGetRace then
			V.stepGetRace(root, token)
			if string.lower(tostring(V.getTarget)) == "ghoul" and string.lower(tostring(V.raceName())) == "ghoul" and not V.ghoulNotified then
				V.ghoulNotified = true; pcall(function() StarterGui:SetCore("SendNotification", { Title = "OTF HUB", Text = "Bạn đã lấy tộc Ghoul!", Duration = 5 }) end)
			end
		elseif activeMode == "Materials" then
			local cfg = MATERIAL_MAP[V.selectedMaterial or "none"]
			if not cfg or #cfg.Mobs == 0 then setStatus("Materials", "chọn nguyên liệu"); return end
			if V.selectedMaterial == "Ectoplasm" and getSea() == 2 and not V.enterCursedShip(root) then return end
			engage(root, function(m) return isTarget(m.Name, cfg.Mobs) end, cfg.Spot and { cfg.Spot } or findSpots(cfg.Mobs), V.selectedMaterial)
		elseif activeMode == "ObsFarm" then
			local filter = function(x) return not isBossName(x.Name) end
			local m = findMob(filter, root.Position, math.huge)
			if m then anchorPos = (anchorMob == m and gatherModule.isLocked(m) and anchorPos) or m.HumanoidRootPart.Position; anchorMob = m; gatherModule.update(anchorPos, m, filter); hover(root, CFrame.new((gatherModule.point or anchorPos) + Vector3.new(0, HEIGHT + 8, 0))); setStatus("ObsFarm", cleanName(m.Name))
			else hover(root, highWaitGoal(root, safeWaitPos)); setStatus("HighWait", "ObsFarm") end
		elseif activeMode and activeMode:find("^Mastery") then
			local kind = activeMode:gsub("^Mastery", "")
			local filter = function(x) return not isBossName(x.Name) end
			local tool = findToolByKind(kind)
			local m = findMob(filter, root.Position, math.huge)
			if tool and m then
				anchorPos = (anchorMob == m and gatherModule.isLocked(m) and anchorPos) or m.HumanoidRootPart.Position; anchorMob = m; gatherModule.update(anchorPos, m, filter)
				local spot = gatherModule.point or anchorPos
				local aimPos = spot + Vector3.new(0, HEIGHT, 0)
				if hover(root, CFrame.lookAt(aimPos, spot)) then equipSpecificTool(tool); V.click(tool) end
				setStatus("Mastery", cleanName(m.Name))
			elseif tool then hover(root, highWaitGoal(root, safeWaitPos)); setStatus("HighWait", activeMode) end
		end
	end
	local function setMode(mode, fromExternal)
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
		V.gatherStartedAt, V.gatherCheckedAt, V.useRemoteHit = nil, nil, false
		table.clear(trackedAliveSet)
		levelState = LEVEL_STATES.CHECK_QUEST
		if mode and V.stopTele then V.stopTele() end
		cleanup()
		activeMode = mode
		if mode == "Race" then
			raceUpgrade.token += 1; raceUpgrade.attempts = 0; raceUpgrade.lastError = nil; raceUpgrade.lastInteractAt = 0
			raceUpgrade.v2QuestAccepted, raceUpgrade.v3QuestAccepted = false, false; raceUpgrade.lastQuestCallAt = 0; raceUpgrade.verifyStartedAt = 0; raceUpgrade.serverVersion = 1
			raceUpgrade.npc, raceUpgrade.flower, raceUpgrade.flowerAt, raceUpgrade.touchAt = nil, nil, 0, 0; table.clear(raceUpgrade.npcCache)
			transitionRace(RACE_STATES.CHECK_RACE)
		elseif mode == "GetRace" then V.ghoulNotified = false end
		for k in pairs(MODE_LABEL) do ui.setToggleState(k, k == mode, true) end
		if not fromExternal then
			if mode ~= "Bone" and ctx.farmBone and ctx.farmBone.isEnabled() then ctx.farmBone.setEnabled(false) end
			if mode ~= "Cake" and ctx.farmKatakuri and ctx.farmKatakuri.isEnabled() then ctx.farmKatakuri.setEnabled(false) end
		end
		ui.setFarmStatus("")
		if not mode then return end
		ui.setFeature(MODE_LABEL[mode], true); fireFarmStart(mode, token)
		noclipConn = RunService.Stepped:Connect(function()
			local char = player.Character
			for _, p in ipairs(char and char:GetDescendants() or {}) do if p:IsA("BasePart") and p.CanCollide then changed[p] = true; p.CanCollide = false end end
		end)
		beatConn = RunService.Heartbeat:Connect(onHeartbeat)
		task.spawn(function() while token == modeToken and gui.Parent do local ok, err = pcall(step, token); if not ok then V.report("Step", false, err) end; task.wait(0.08) end end)
		task.spawn(function() while token == modeToken and gui.Parent do local ok, err = pcall(fastAttack); if not ok then V.report("Attack", false, err) end; task.wait() end end)
	end
	local function modeCallback(mode) return function(on) if on then setMode(mode) elseif activeMode == mode then setMode(nil) end end end

	ctx.farm = {
		getSea = getSea, getParts = getParts, cleanName = cleanName, isBossName = isBossName, nameIn = nameIn, isTarget = isTarget,
		findMob = findMob, findSpots = findSpots, hover = hover, engage = engage, leaveCombat = leaveCombat, setStatus = setStatus,
		equipWeapon = equipWeapon, equipSpecificTool = equipSpecificTool, findToolByKind = findToolByKind, setMode = setMode,
		modeCallback = modeCallback, shown = shown,
		onExternalMode = function(extMode, on)
			if on then
				setMode(nil, true)
				if extMode == "Bone" and ctx.farmKatakuri and ctx.farmKatakuri.isEnabled() then ctx.farmKatakuri.setEnabled(false) end
				if extMode == "Cake" and ctx.farmBone and ctx.farmBone.isEnabled() then ctx.farmBone.setEnabled(false) end
			end
		end,
		setWaitHeight = function(h) if type(h) == "number" and h >= 0 then WAIT_HEIGHT = h end end,
		getWaitSpot = function() return safeWaitPos end,
	}

	ui.createCycle(farmPage, "Farm Weapon", WEAPON.Order, 0, function(kind) V.weapon = kind end)
	ui.createToggle(farmPage, "Level", MODE_LABEL.Level, 1, modeCallback("Level"))
	ui.createToggle(farmPage, "GatherMobs", "GOM QUÁI", 1.5, function(on) V.gatherEnabled = on; ui.setFeature("GOM QUÁI", on); if not on then gatherModule.cleanup() end end)
	ui.createSection(farmPage, "Blackbeard", 7)
	ui.createToggle(farmPage, "Blackbeard", MODE_LABEL.Blackbeard, 9, modeCallback("Blackbeard"))
	ui.createSection(farmPage, "Instinct / Observation", 14)
	V.obsLabel = ui.make("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "Observation\nĐiểm né hiện tại: ?", Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 16, ZIndex = 55 }, farmPage)
	ui.createToggle(farmPage, "ObsFarm", MODE_LABEL.ObsFarm, 17, modeCallback("ObsFarm"))
	ui.createToggle(farmPage, "ObsHop", "Auto Farm Observation Hop", 18, function(on) V.obsHop = on; if on then pcall(function() TeleportService:Teleport(game.PlaceId, player) end) end end)
	ui.createSection(farmPage, "Mastery & Health", 19)
	ui.createToggle(farmPage, "MasteryFruit", MODE_LABEL.MasteryFruit, 22, modeCallback("MasteryFruit"))
	ui.createToggle(farmPage, "MasteryGun", MODE_LABEL.MasteryGun, 23, modeCallback("MasteryGun"))
	ui.createToggle(farmPage, "MasterySword", MODE_LABEL.MasterySword, 25, modeCallback("MasterySword"))
	ui.createSection(farmPage, "Materials", 26)
	ui.createCycle(farmPage, "Choose Material", { "none", "Ectoplasm", "Scrap Metal", "Leather", "Angel Wings", "Magma Ore", "Mystic Droplet", "Conjured Cocoa", "Dragon Scale", "Gunpowder", "Fish Tail", "Mini Tusk" }, 28, function(mat) V.selectedMaterial = mat end, 1)
	ui.createToggle(farmPage, "Materials", MODE_LABEL.Materials, 29, modeCallback("Materials"))

	gui.Destroying:Connect(function() setMode(nil) end)
end
