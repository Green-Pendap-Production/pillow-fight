-- @ScriptType: ModuleScript
--[[
    Nama File  : EmoteConfig
    Layer      : ReplicatedStorage (Configs)
    Deskripsi  : Daftar emote (animasi karakter) yang bisa dipakai di LOBBY
                 lewat tombol EMOTE (LobbyEmoteClient). Animasi diputar di
                 Animator karakter sendiri di client -> otomatis ke-replicate
                 ke pemain lain oleh Roblox, jadi gak butuh RemoteEvent.

    Field per emote:
      id          : kunci unik
      label       : teks di tombol
      icon        : emoji / simbol di kiri tombol
      animationId : asset animasi
      looped      : true = diulang terus sampai dihentikan (gerak/lompat/
                    klik lagi); false = main sekali lalu selesai sendiri
      canWalk     : true = boleh jalan selama emote (gak auto-stop pas gerak)
      walkSpeed   : (opsional, cuma kalau canWalk) WalkSpeed selama emote
      tag         : (opsional) badge kecil di kanan tombol
]]

local EmoteConfig = {}

-- Tombol keyboard buat buka/tutup panel emote. Saat panel terbuka,
-- angka 1..N langsung memutar emote ke-N.
EmoteConfig.HOTKEY = Enum.KeyCode.G

EmoteConfig.FADE_IN = 0.2
EmoteConfig.FADE_OUT = 0.25

-- Emote tanpa canWalk berhenti kalau MoveDirection melebihi ini.
EmoteConfig.MOVE_CANCEL_THRESHOLD = 0.1

EmoteConfig.EMOTES = {
	{
		id = "hi",
		label = "HI",
		icon = "👋",
		animationId = "rbxassetid://80472994468003",
		looped = true,
	},
	{
		id = "kazotsky",
		label = "KAZOTSKY",
		icon = "🕺",
		animationId = "rbxassetid://105041852526377",
		looped = true,
		canWalk = true,
		walkSpeed = 6,
		tag = "WALK",
	},
	{
		id = "hmmph",
		label = "HMMPH!",
		icon = "😤",
		animationId = "rbxassetid://90251643070763",
		looped = false,
	},
	{
		id = "why",
		label = "WHY",
		icon = "🤷",
		animationId = "rbxassetid://115021580507306",
		looped = true,
	},
	{
		id = "laugh",
		label = "LAUGH",
		icon = "😂",
		animationId = "rbxassetid://131006826784709",
		looped = true,
	},
}

function EmoteConfig.getById(id)
	for _, emote in ipairs(EmoteConfig.EMOTES) do
		if emote.id == id then
			return emote
		end
	end
	return nil
end

return EmoteConfig
