--[[
    Nama File  : KnockoutConfig
    Layer      : Config (dipakai server & client)
    Deskripsi  : Timeline sinematik KO di akhir ronde.
                   ROUND -> "knock-off" (~4.3 dtk): pemenang mengayun heavy,
                            bantingan slow-mo, impact (hitstop + flash + bulu
                            bantal 3D), yang kalah jatuh dari log dengan
                            animasi + SFX default-nya, lalu layar fade hitam
                            menutupi reset ronde (dibuka lagi saat "ROUND N").
                   FINAL -> "execute" (~7.4 dtk): waktu membeku + "FINAL BLOW!",
                            ancang-ancang dengan kamera mengitari, bantingan
                            super lambat, impact frame hitam-putih, kamera
                            mengikuti yang kalah sampai tercebur, lalu hero
                            shot pemenang sampai layar hasil muncul.

                 Server (ArenaService.endRound) memakai angka yang sama untuk
                 menembak animasi kalah tepat di momen impact dan menunggu
                 total durasinya; client (KnockoutClient) memainkan kamera,
                 slow-mo, dan efeknya.

                 Animasi ayunan: AnimationConfig.FINISHER_ANIMATION kalau
                 diisi, kalau kosong pakai animasi heavy biasa.
]]

local KnockoutConfig = {
	ENABLED = true,

	-- Waktu (detik animasi, speed 1) saat ayunan finisher KENA. Diukur dari
	-- keyframe animasi heavy: 0-0.95 ancang-ancang (bantal diangkat ke kiri
	-- atas), lalu dibanting ke depan-bawah; kecepatan ujung bantal puncaknya
	-- di 1.10-1.13 dan sampai setinggi kepala lawan di ~1.12. (BUKAN jendela
	-- hitbox HitboxConfig 0.20-0.55 -- itu meleset ~0.8 dtk animasi.)
	-- Kalau pakai FINISHER_ANIMATION sendiri, ukur ulang angka ini.
	IMPACT_ANIM_TIME = 1.12,

	-- Detik animasi saat ancang-ancang selesai & bantingan mulai. Dari sini
	-- sampai IMPACT_ANIM_TIME dimainkan PRE_IMPACT_SCALE (lebih lambat) --
	-- momen paling lambat jatuh pas bantal datang, bukan pas ancang-ancang.
	STRIKE_ANIM_TIME = 0.95,

	-- Animasi kalah (fall/defeat) SENGAJA dimainkan apa adanya: dari awal,
	-- kecepatan normal, tanpa dorongan tambahan -- SFX jatuh dari log +
	-- cebur air (SoundConfig "fall") disinkronkan ke animasi default itu.
	-- Slow-mo cuma berlaku ke ayunan pemenang, kamera, dan efek.
	-- Jatuhnya ke air terjadi ~1.2 dtk (fall) / ~1.8 dtk (defeat) setelah
	-- impact, jadi shot mengikuti yang kalah dibuat cukup panjang.

	ROUND = {
		INTRO_TIME = 0, -- tanpa jeda sebelum ayunan
		WINDUP_TIME_SCALE = 0.9, -- ancang-ancang (0 -> STRIKE_ANIM_TIME)
		PRE_IMPACT_SCALE = 0.4, -- bantingan (STRIKE -> IMPACT), slow-mo
		HITSTOP = 0.12, -- "freeze" sesaat di impact (detik nyata)
		SLOWMO_SCALE = 0.35, -- kecepatan waktu tepat setelah impact
		SLOWMO_TIME = 1.0, -- lama kembali ke kecepatan normal (detik nyata)
		FEATHERS = 18,
		-- Detik nyata setelah hitstop sebelum fade hitam -- cukup untuk
		-- animasi fall (2.5 dtk) sampai tercebur.
		HOLD_AFTER_IMPACT = 2.4,
		FADE_OUT = 0.35,
	},

	FINAL = {
		INTRO_TIME = 0.9, -- waktu membeku + "FINAL BLOW!" sebelum ayunan
		INTRO_TIME_SCALE = 0.12, -- kecepatan waktu selama intro
		WINDUP_TIME_SCALE = 0.75,
		PRE_IMPACT_SCALE = 0.25,
		HITSTOP = 0.24,
		SLOWMO_SCALE = 0.16,
		SLOWMO_TIME = 1.9,
		FEATHERS = 42,
		-- Kamera mengikuti yang kalah sampai tercebur (animasi defeat
		-- 3.83 dtk, mendarat ~2.6), baru pindah ke hero shot pemenang.
		FOLLOW_TIME = 3.0,
		HOLD_AFTER_IMPACT = 4.3, -- FOLLOW_TIME + hero shot
		FADE_OUT = 0, -- gak fade hitam; ditahan sampai layar hasil muncul
	},
}

-- Detik nyata dari awal ayunan sampai bantingan mulai (STRIKE_ANIM_TIME).
function KnockoutConfig.getWindupDuration(variant)
	local v = KnockoutConfig[variant]
	local strike = math.min(KnockoutConfig.STRIKE_ANIM_TIME, KnockoutConfig.IMPACT_ANIM_TIME)
	return strike / v.WINDUP_TIME_SCALE
end

-- Detik nyata dari awal sinematik sampai impact.
function KnockoutConfig.getImpactTime(variant)
	local v = KnockoutConfig[variant]
	local strike = math.min(KnockoutConfig.STRIKE_ANIM_TIME, KnockoutConfig.IMPACT_ANIM_TIME)
	local preScale = v.PRE_IMPACT_SCALE or v.WINDUP_TIME_SCALE
	return (v.INTRO_TIME or 0)
		+ KnockoutConfig.getWindupDuration(variant)
		+ (KnockoutConfig.IMPACT_ANIM_TIME - strike) / preScale
end

-- Total detik yang ditunggu server sebelum lanjut ronde berikut / endMatch.
function KnockoutConfig.getTotalTime(variant)
	local v = KnockoutConfig[variant]
	return KnockoutConfig.getImpactTime(variant) + v.HITSTOP + v.HOLD_AFTER_IMPACT + (v.FADE_OUT or 0)
end

return KnockoutConfig
