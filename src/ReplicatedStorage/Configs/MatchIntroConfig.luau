--[[
    Nama File  : MatchIntroConfig
    Layer      : Config (dipakai server & client)
    Deskripsi  : Timeline cutscene pembuka match (ronde 1 saja). Server
                 (ArenaService.startRound) menunggu total durasinya sebelum
                 "ROUND 1" + countdown. Alurnya:
                   1. startMatch -> MatchIntroEvent("prepare"): layar client
                      digelapkan SEBELUM teleport ke kursi (log), jadi pemain
                      gak pernah kelihatan sudah duduk duluan.
                   2. startRound -> MatchIntroEvent("play", roster): cutscene
                      mulai dari hitam, animasi "start" (naik ke log) kedua
                      pemain diputar bareng di shot pertama.
                 Client
                 (MatchIntroClient) memainkan shot kamera + UI dengan timeline
                 yang SAMA -- karena itu angka-angkanya ada di sini, bukan
                 di salah satu sisi saja.
]]

local MatchIntroConfig = {
	ENABLED = true,

	-- Urutan shot. Durasi dalam detik.
	--   establish : fade-in dari hitam, kedua pemain naik ke log (animasi
	--               "start", ~0.83 dtk), kamera mengitari pelan,
	--               pil "FIRST TO N WINS"
	--   player1   : close-up pemain slot 1 (sudah duduk) + kartu nama
	--   player2   : close-up pemain slot 2 (sudah duduk) + kartu nama
	--   versus    : two-shot dari samping, badge "VS" + bulu bantal; berakhir
	--               dekat posisi kamera gameplay supaya transisinya mulus
	SHOTS = {
		{ id = "establish", duration = 2 },
		{ id = "player1", duration = 1.6 },
		{ id = "player2", duration = 1.6 },
		{ id = "versus", duration = 1.6 },
	},

	-- Jeda setelah shot terakhir selagi kamera nge-blend ke posisi gameplay,
	-- sebelum server mengirim "ROUND 1".
	BLEND_OUT = 0.5,

	-- Animasi "start" (naik ke log) kedua pemain ditembak sekian detik
	-- setelah cutscene mulai -- pas layar masih hampir hitam, jadi transisi
	-- dari pose duduk ke awal animasi gak kelihatan.
	START_ANIM_DELAY = 0.1,

	-- Fade-in dari hitam di awal cutscene (detik).
	FADE_IN = 0.55,

	-- Pengaman: layar hitam dari "prepare" dibuka sendiri kalau "play" gak
	-- datang dalam sekian detik (mis. match batal sebelum cutscene).
	PREPARE_TIMEOUT = 8,

	-- Tinggi bar letterbox (fraksi tinggi layar, per bar).
	LETTERBOX = 0.1,

	FOV = {
		establish = 55,
		closeup = 40,
		versus = 60,
	},
}

-- Detik (dari awal cutscene) saat shot dengan id tertentu dimulai.
function MatchIntroConfig.getShotStart(id)
	local t = 0
	for _, shot in ipairs(MatchIntroConfig.SHOTS) do
		if shot.id == id then
			return t
		end
		t += shot.duration
	end
	return nil
end

-- Total durasi shot (tanpa BLEND_OUT).
function MatchIntroConfig.getShotsDuration()
	local t = 0
	for _, shot in ipairs(MatchIntroConfig.SHOTS) do
		t += shot.duration
	end
	return t
end

-- Total waktu yang ditunggu server sebelum "ROUND 1".
function MatchIntroConfig.getTotalDuration()
	return MatchIntroConfig.getShotsDuration() + MatchIntroConfig.BLEND_OUT
end

return MatchIntroConfig
