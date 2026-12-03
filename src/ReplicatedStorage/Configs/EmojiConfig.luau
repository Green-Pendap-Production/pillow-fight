-- @ScriptType: ModuleScript
--[[
    Nama File  : EmojiConfig
    Layer      : ReplicatedStorage (Configs)
    Deskripsi  : Daftar emoji/emote untuk radial fan in-game + pengaturan
                 cooldown & durasi tampil di atas kepala karakter.
]]

local EmojiConfig = {}

EmojiConfig.COOLDOWN = 2.5 -- detik antar kirim emoji
EmojiConfig.DISPLAY_DURATION = 2.2 -- detik emoji tampil di atas kepala

-- Pengaturan kipas (radial fan) di sisi kanan tengah layar
EmojiConfig.FAN_RADIUS = 172 -- pixel jarak slot dari tombol utama
EmojiConfig.FAN_SPREAD_DEG = 156 -- total sudut kipas menghadap ke kiri (derajat)
EmojiConfig.CANCEL_RADIUS = 30 -- jarak dari pusat untuk batal/cancel
EmojiConfig.TAB_DEADZONE = 18 -- jarak gerak mouse minimal saat hold Tab

-- Skala tombol + kipas ikut tinggi layar, biar kipas (radius 172) muat di HP
-- landscape. Skala 1 di layar setinggi UI_REFERENCE_HEIGHT ke atas.
EmojiConfig.UI_REFERENCE_HEIGHT = 620
-- 0.7: tombol 62px -> ~43px dan kipas (radius ~120) pas muat di layar HP
-- setinggi 338px. Lebih besar dari ini slot paling atas kepotong.
EmojiConfig.UI_MIN_SCALE = 0.7

-- Posisi tombol di HP/tablet (touch tanpa mouse): naik ke atas kluster
-- tombol battle mobile (Light/Heavy/Dodge) biar gak numpuk sama Heavy.
-- Nilai = posisi tengah tombol, fraksi tinggi area UI (di bawah topbar).
EmojiConfig.TOUCH_ANCHOR_Y = 0.33
EmojiConfig.TOUCH_EDGE_MARGIN = 12
EmojiConfig.DESKTOP_ANCHOR_Y = 0.5
EmojiConfig.DESKTOP_EDGE_MARGIN = 20

-- Suara emoji (field `sound` per emoji di bawah, opsional -- emoji tanpa
-- `sound` tetap tampil, cuma tanpa bunyi). Diputar 3D dari kepala pengirim,
-- jadi pemain lain di dekatnya ikut dengar. Jarak rolloff disamakan dengan
-- BillboardGui.MaxDistance (85) supaya bunyi hilang di jarak yang sama
-- dengan gelembung emojinya.
EmojiConfig.SOUND = {
	VOLUME = 1,
	ROLLOFF_MIN_DISTANCE = 12,
	ROLLOFF_MAX_DISTANCE = 85,
	-- Suara yang lebih panjang dari DISPLAY_DURATION (mis. laugh) di-fade
	-- out selama sekian detik begitu gelembungnya mulai mengecil.
	FADE_OUT = 0.3,
}

EmojiConfig.EMOJIS = {
	{
		id = "cry",
		label = "CRY",
		symbol = "T_T",
		topColor = Color3.fromRGB(115, 185, 255),
		bottomColor = Color3.fromRGB(60, 115, 215),
		rimColor = Color3.fromRGB(28, 48, 105),
		image = "rbxassetid://120991223819434",
		sound = "rbxassetid://117951745739942", -- cry_emoji.mp3 (level disamakan -5.4 dB)
	},
	{
		id = "doomed",
		label = "DOOMED",
		symbol = "O_O",
		topColor = Color3.fromRGB(185, 150, 255),
		bottomColor = Color3.fromRGB(115, 70, 195),
		rimColor = Color3.fromRGB(52, 26, 100),
		image = "rbxassetid://87678979966873",
	},
	{
		id = "goofy",
		label = "GOOFY",
		symbol = ":P",
		topColor = Color3.fromRGB(255, 225, 85),
		bottomColor = Color3.fromRGB(240, 165, 25),
		rimColor = Color3.fromRGB(115, 65, 10),
		image = "rbxassetid://132419403022486",
		sound = "rbxassetid://87852299158768", -- smug.mp3
	},
	{
		id = "olok",
		label = "OLOK",
		symbol = "HAHA",
		topColor = Color3.fromRGB(255, 175, 75),
		bottomColor = Color3.fromRGB(225, 105, 30),
		rimColor = Color3.fromRGB(110, 42, 12),
		image = "rbxassetid://80711252424875",
	},
	{
		id = "laugh",
		label = "LAUGH",
		symbol = "XD",
		topColor = Color3.fromRGB(110, 225, 100),
		bottomColor = Color3.fromRGB(40, 165, 55),
		rimColor = Color3.fromRGB(20, 75, 28),
		image = "rbxassetid://78989481012686",
		sound = "rbxassetid://122491176279956", -- laugh_loop.mp3 (~2.8 dtk, di-fade saat gelembung hilang)
	},
	{
		id = "pfft",
		label = "PFFT",
		symbol = "PFFT",
		topColor = Color3.fromRGB(245, 95, 95),
		bottomColor = Color3.fromRGB(185, 40, 50),
		rimColor = Color3.fromRGB(90, 20, 28),
		image = "rbxassetid://140380484045651",
		sound = "rbxassetid://102625172858180", -- hmph.mp3
	},
}

local BY_ID = {}
for _, entry in ipairs(EmojiConfig.EMOJIS) do
	BY_ID[entry.id] = entry
end

function EmojiConfig.getById(id)
	return BY_ID[id]
end

return EmojiConfig
