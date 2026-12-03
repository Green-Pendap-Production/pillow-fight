-- @ScriptType: ModuleScript
--[[
    Nama File  : DailyQuestService
    Layer      : Service
    Deskripsi  : Daily Quest + Login Streak.
                 - Tiap hari (reset 00:00 WIB) pemain dapet QUESTS_PER_DAY
                   quest acak dari DailyQuestConfig.POOL. Progress dihitung
                   dari hasil & statistik match (ArenaService.endMatch ->
                   onMatchEnded). Quest yang selesai diklaim manual dari UI.
                 - Login streak: login di hari berturut-turut nambah streak,
                   bolong sehari balik ke 1. Hadiah harian diklaim manual.
                 - Semua reward & validasi di server; client cuma minta klaim.

                 Data disimpan di DataStore TERPISAH ("DailyQuest_v1"), bukan
                 di PlayerData_v1, supaya:
                   * PlayerDataService (yang pakai delta-save) gak perlu diubah
                   * bisa langsung di-save tiap klaim (mempersempit celah klaim
                     dobel pas pindah server)
                   * kalau load-nya gagal, cuma fitur ini yang mati buat pemain
                     itu -- gak perlu kick, data utama aman.
                 Coin reward lewat CoinService (ikut delta-save data utama).

    Remote     : DailyQuestEvent
                   server -> client : ("sync", payload)
                   client -> server : ("request") | ("claimLogin") |
                                      ("claimQuest", questId)
]]

local DailyQuestService = {}

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Configs.DailyQuestConfig)
local CoinService = require(ServerScriptService.Core.Service.CoinService)
local RemoteSafety = require(ServerScriptService.Core.Service.RemoteSafety)

local STORE_NAME = "DailyQuest_v1"
local LOAD_ATTEMPTS = 2
local LOAD_RETRY_WAIT = 2
local REQUEST_COOLDOWN = 0.3 -- detik minimal antar request client
local ROLLOVER_CHECK_INTERVAL = 30 -- detik, cek ganti hari buat pemain online

local okStore, store = pcall(function()
	return DataStoreService:GetDataStore(STORE_NAME)
end)
if not okStore then
	store = nil
end

local DailyQuestEvent
-- [Player] = { data = {...}, persist = bool, lastRequest = number }
local sessions = {}

-- ================================================================
-- DATA
-- ================================================================
local function newData()
	return {
		day = -1, -- index hari quest yang sedang aktif
		quests = {}, -- { { id, progress, claimed } }
		loginStreak = 0,
		lastLoginDay = -1,
		lastStreakClaimDay = -1,
	}
end

local function sanitize(raw)
	local data = newData()
	if type(raw) ~= "table" then
		return data
	end
	for _, key in ipairs({ "day", "loginStreak", "lastLoginDay", "lastStreakClaimDay" }) do
		if type(raw[key]) == "number" then
			data[key] = raw[key]
		end
	end
	if type(raw.quests) == "table" then
		for _, q in ipairs(raw.quests) do
			-- Quest yang sudah dihapus dari POOL dibuang diam-diam.
			if type(q) == "table" and type(q.id) == "string" and Config.getQuest(q.id) then
				table.insert(data.quests, {
					id = q.id,
					progress = type(q.progress) == "number" and q.progress or 0,
					claimed = q.claimed == true,
				})
			end
		end
	end
	return data
end

local function copyData(data)
	local copy = table.clone(data)
	copy.quests = {}
	for _, q in ipairs(data.quests) do
		table.insert(copy.quests, table.clone(q))
	end
	return copy
end

local function storeKey(player)
	return "Player_" .. tostring(player.UserId)
end

-- Seed per pemain per hari: rejoin di hari yang sama gak bisa nge-reroll quest.
local function rollQuests(data, day, userId)
	local rng = Random.new(userId * 7919 + day)
	local candidates = table.clone(Config.POOL)
	for i = #candidates, 2, -1 do
		local j = rng:NextInteger(1, i)
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end

	local picked = {}
	local usedTypes = {}
	for _, quest in ipairs(candidates) do
		if #picked >= Config.QUESTS_PER_DAY then
			break
		end
		if not usedTypes[quest.type] then
			usedTypes[quest.type] = true
			table.insert(picked, { id = quest.id, progress = 0, claimed = false })
		end
	end

	data.quests = picked
	data.day = day
end

-- Update login streak + ganti quest kalau hari sudah berganti.
-- Return true kalau ada yang berubah.
local function refreshDay(player, session)
	local today = Config.getDayIndex()
	local data = session.data
	local changed = false

	if data.lastLoginDay ~= today then
		if data.lastLoginDay == today - 1 then
			data.loginStreak += 1
		else
			data.loginStreak = 1
		end
		data.lastLoginDay = today
		changed = true
	end

	if data.day ~= today then
		rollQuests(data, today, player.UserId)
		changed = true
	end

	if changed then
		session.dirty = true
	end
	return changed
end

-- ================================================================
-- SAVE
-- ================================================================
local function save(player, session)
	if not store or not session.persist then
		return
	end
	session.dirty = false
	local snapshot = copyData(session.data)

	local ok, err = pcall(function()
		store:UpdateAsync(storeKey(player), function(old)
			-- Gabung dengan versi di DataStore: status klaim gak pernah mundur
			-- (jaga-jaga 2 server nyimpen data pemain yang sama).
			old = sanitize(old)
			snapshot.lastStreakClaimDay = math.max(old.lastStreakClaimDay, snapshot.lastStreakClaimDay)
			if old.day == snapshot.day then
				for _, q in ipairs(snapshot.quests) do
					for _, oldQ in ipairs(old.quests) do
						if oldQ.id == q.id then
							q.claimed = q.claimed or oldQ.claimed
							q.progress = math.max(q.progress, oldQ.progress)
						end
					end
				end
			end
			return snapshot
		end)
	end)

	if not ok then
		session.dirty = true
		warn("[DailyQuestService] Gagal menyimpan data " .. player.Name .. ": " .. tostring(err))
	end
end

-- ================================================================
-- SYNC KE CLIENT
-- ================================================================
local function buildPayload(session, completedTexts)
	local data = session.data
	local quests = {}
	for _, q in ipairs(data.quests) do
		local def = Config.getQuest(q.id)
		if def then
			table.insert(quests, {
				id = q.id,
				text = def.text,
				progress = math.min(q.progress, def.target),
				target = def.target,
				reward = def.reward,
				claimed = q.claimed,
			})
		end
	end

	return {
		enabled = true,
		resetIn = Config.secondsUntilReset(),
		loginStreak = data.loginStreak,
		loginCycleDay = Config.getCycleDay(data.loginStreak),
		loginClaimable = data.lastStreakClaimDay ~= Config.getDayIndex(),
		quests = quests,
		completed = completedTexts, -- teks quest yang BARU selesai (buat toast)
	}
end

local function sync(player, completedTexts)
	local session = sessions[player]
	if session then
		RemoteSafety.fire(DailyQuestEvent, player, "sync", buildPayload(session, completedTexts))
	end
end

-- ================================================================
-- KLAIM
-- ================================================================
local function claimLogin(player, session)
	refreshDay(player, session)
	local data = session.data
	local today = Config.getDayIndex()
	if data.lastStreakClaimDay == today then
		return false
	end

	local cycleDay = Config.getCycleDay(data.loginStreak)
	local reward = Config.LOGIN_REWARDS[cycleDay] or 0
	-- Tandai dulu baru kasih coin (request dobel gak bisa dapet 2x).
	data.lastStreakClaimDay = today
	if reward > 0 then
		CoinService.grantReward(player, reward, "Login Day " .. cycleDay)
	end
	return true
end

local function claimQuest(player, session, questId)
	refreshDay(player, session)
	for _, q in ipairs(session.data.quests) do
		if q.id == questId then
			local def = Config.getQuest(q.id)
			if not def or q.claimed or q.progress < def.target then
				return false
			end
			q.claimed = true
			CoinService.grantReward(player, def.reward, "Daily Quest")
			return true
		end
	end
	return false
end

local function onServerEvent(player, action, arg)
	local session = sessions[player]
	if not session then
		return
	end
	local now = os.clock()
	if now - session.lastRequest < REQUEST_COOLDOWN then
		return
	end
	session.lastRequest = now

	if action == "request" then
		refreshDay(player, session)
		sync(player)
	elseif action == "claimLogin" then
		if claimLogin(player, session) then
			sync(player)
			task.spawn(save, player, session)
		end
	elseif action == "claimQuest" and type(arg) == "string" then
		if claimQuest(player, session, arg) then
			sync(player)
			task.spawn(save, player, session)
		end
	end
end

-- ================================================================
-- PROGRESS DARI MATCH
-- ================================================================
-- Dipanggil ArenaService.endMatch (match selesai dengan pemenang).
-- Tutorial gak dihitung; yang kalah karena forfeit (AFK/reset) gak dapet
-- progress apa pun supaya quest gak bisa di-farm dengan AFK.
function DailyQuestService.onMatchEnded(matchInfo, winnerIndex)
	if not Config.ENABLED or not matchInfo or matchInfo.tutorial then
		return
	end
	if matchInfo.isBotMatch and not Config.COUNT_BOT_MATCHES then
		return
	end

	local loserIndex = (winnerIndex == 1) and 2 or 1
	for index, player in ipairs(matchInfo.players) do
		local session = RemoteSafety.isRealPlayer(player) and sessions[player]
		local forfeited = index == loserIndex and matchInfo.loserForfeited
		if session and not forfeited then
			refreshDay(player, session)

			local stats = (matchInfo.stats and matchInfo.stats[player]) or {}
			local gains = {
				play = 1,
				win = (index == winnerIndex) and 1 or 0,
				hits = stats.hits or 0,
				perfectDodges = stats.perfectDodges or 0,
				ffylSurvived = stats.ffylSurvived or 0,
			}

			local completedTexts = {}
			local progressed = false
			for _, q in ipairs(session.data.quests) do
				local def = Config.getQuest(q.id)
				if def and not q.claimed and q.progress < def.target then
					local before = q.progress
					if def.type == "combo" then
						q.progress = math.max(q.progress, stats.bestCombo or 0)
					else
						q.progress += gains[def.type] or 0
					end
					q.progress = math.min(q.progress, def.target)
					if q.progress ~= before then
						progressed = true
					end
					if q.progress >= def.target then
						table.insert(completedTexts, def.text)
					end
				end
			end

			sync(player, completedTexts)
			-- Simpan tiap match (bukan cuma pas keluar): save saat leave/shutdown
			-- bisa kepotong, progress jangan sampai hilang.
			if progressed or session.dirty then
				task.spawn(save, player, session)
			end
		end
	end
end

-- ================================================================
-- LIFECYCLE
-- ================================================================
function DailyQuestService.init()
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	DailyQuestEvent = remotesFolder:FindFirstChild("DailyQuestEvent")
	if not DailyQuestEvent then
		DailyQuestEvent = Instance.new("RemoteEvent")
		DailyQuestEvent.Name = "DailyQuestEvent"
		DailyQuestEvent.Parent = remotesFolder
	end

	if not Config.ENABLED then
		print("[DailyQuestService] Nonaktif (DailyQuestConfig.ENABLED = false).")
		return
	end

	DailyQuestEvent.OnServerEvent:Connect(onServerEvent)

	-- Pemain yang online melewati jam reset dapet quest baru + streak tanpa
	-- perlu rejoin.
	task.spawn(function()
		while true do
			task.wait(ROLLOVER_CHECK_INTERVAL)
			for player, session in pairs(sessions) do
				if player.Parent and refreshDay(player, session) then
					sync(player)
					task.spawn(save, player, session)
				end
			end
		end
	end)

	print("[DailyQuestService] Berhasil diinisialisasi.")
end

-- Dipanggil setelah PlayerDataService.loadData sukses.
function DailyQuestService.onPlayerJoined(player)
	if not Config.ENABLED then
		return
	end

	local session = { data = newData(), persist = false, lastRequest = 0, dirty = false }

	if store then
		local ok, raw
		for attempt = 1, LOAD_ATTEMPTS do
			ok, raw = pcall(function()
				return store:GetAsync(storeKey(player))
			end)
			if ok then
				break
			end
			warn(string.format("[DailyQuestService] GetAsync gagal %s (%d/%d): %s", player.Name, attempt, LOAD_ATTEMPTS, tostring(raw)))
			if attempt < LOAD_ATTEMPTS then
				task.wait(LOAD_RETRY_WAIT)
			end
		end

		if not ok then
			-- Matikan fitur buat pemain ini sesi ini. JANGAN pakai data kosong:
			-- nanti ke-save dan nimpa streak/quest aslinya.
			RemoteSafety.fire(DailyQuestEvent, player, "sync", { enabled = false })
			return
		end
		session.data = sanitize(raw)
		session.persist = true
	end

	if not player.Parent then
		return -- keluar selagi load
	end

	sessions[player] = session
	refreshDay(player, session)
	sync(player)
	-- Streak / quest baru hari ini langsung disimpan (save saat keluar bisa
	-- kepotong kalau server shutdown).
	if session.dirty then
		task.spawn(save, player, session)
	end
end

function DailyQuestService.onPlayerLeaving(player)
	local session = sessions[player]
	sessions[player] = nil -- duluan, supaya BindToClose + PlayerRemoving gak save 2x
	-- Klaim & progress match sudah disimpan langsung; di sini cuma sisa
	-- perubahan yang belum ke-save (mis. ganti hari / streak baru).
	if session and session.dirty then
		save(player, session)
	end
end

return DailyQuestService
