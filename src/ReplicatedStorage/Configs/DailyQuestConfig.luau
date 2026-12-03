-- @ScriptType: ModuleScript
--[[
    Nama File  : DailyQuestConfig
    Layer      : Config (Shared)
    Deskripsi  : Pengaturan Daily Quest + Login Streak. Dibaca server
                 (DailyQuestService: progress, klaim, reward) dan client
                 (DailyQuestClient: cuma buat tampilan). Reward yang beneran
                 dikasih SELALU dihitung di server.

                 Matikan seluruh fitur (tombol + server) cukup dengan
                 ENABLED = false -- gak ada sistem lain yang bergantung.
]]

local DailyQuestConfig = {}

DailyQuestConfig.ENABLED = true

-- Reset harian jam 00:00 WIB (UTC+7).
DailyQuestConfig.RESET_UTC_OFFSET_HOURS = 7

-- Jumlah quest per hari (diambil acak dari POOL, tipe-nya gak boleh kembar).
DailyQuestConfig.QUESTS_PER_DAY = 3

-- Match vs bot ikut dihitung ke progress quest. Pas server sepi (awal
-- launch) banyak pemain cuma ketemu bot, jadi quest tetap bisa selesai.
-- Farming tetap dibatasi karena reward quest cuma sekali per hari.
DailyQuestConfig.COUNT_BOT_MATCHES = true

-- Hadiah login streak, siklus 7 hari. Hari ke-8 balik ke DAY 1 (streak tetap
-- jalan). Bolong sehari -> streak balik ke 1.
DailyQuestConfig.LOGIN_REWARDS = { 20, 30, 40, 50, 60, 80, 150 }

--[[
    POOL quest. Field:
      id     : kunci unik (disimpan di DataStore -- JANGAN diganti setelah rilis)
      type   : statistik yang dihitung, salah satu:
               play          -> +1 tiap match selesai (bukan forfeit)
               win           -> +1 tiap menang match
               hits          -> jumlah pukulan yang kena
               perfectDodges -> jumlah perfect dodge
               ffylSurvived  -> menang minigame Fight For Your Life
               combo         -> combo tertinggi dalam satu match (bukan dijumlah)
      target : angka yang harus dicapai
      reward : coin
      text   : teks yang tampil
]]
DailyQuestConfig.POOL = {
	{ id = "play_3", type = "play", target = 3, reward = 40, text = "Play 3 matches" },
	{ id = "play_5", type = "play", target = 5, reward = 60, text = "Play 5 matches" },
	{ id = "win_1", type = "win", target = 1, reward = 40, text = "Win a match" },
	{ id = "win_3", type = "win", target = 3, reward = 80, text = "Win 3 matches" },
	{ id = "hits_25", type = "hits", target = 25, reward = 40, text = "Land 25 pillow hits" },
	{ id = "hits_60", type = "hits", target = 60, reward = 70, text = "Land 60 pillow hits" },
	{ id = "dodge_3", type = "perfectDodges", target = 3, reward = 50, text = "Get 3 perfect dodges" },
	{ id = "combo_4", type = "combo", target = 4, reward = 50, text = "Reach a 4-hit combo" },
	{ id = "ffyl_1", type = "ffylSurvived", target = 1, reward = 60, text = "Survive Fight For Your Life" },
}

function DailyQuestConfig.getQuest(id)
	for _, quest in ipairs(DailyQuestConfig.POOL) do
		if quest.id == id then
			return quest
		end
	end
	return nil
end

-- Index hari (berganti tiap 00:00 di zona RESET_UTC_OFFSET_HOURS).
function DailyQuestConfig.getDayIndex(unixTime)
	local offset = DailyQuestConfig.RESET_UTC_OFFSET_HOURS * 3600
	return math.floor(((unixTime or os.time()) + offset) / 86400)
end

-- Detik tersisa sampai reset berikutnya.
function DailyQuestConfig.secondsUntilReset(unixTime)
	local now = unixTime or os.time()
	local offset = DailyQuestConfig.RESET_UTC_OFFSET_HOURS * 3600
	local nextReset = (DailyQuestConfig.getDayIndex(now) + 1) * 86400 - offset
	return math.max(0, nextReset - now)
end

-- Hari ke berapa di siklus LOGIN_REWARDS (1..7) untuk streak tertentu.
function DailyQuestConfig.getCycleDay(streak)
	local count = #DailyQuestConfig.LOGIN_REWARDS
	return ((math.max(1, streak) - 1) % count) + 1
end

return DailyQuestConfig
