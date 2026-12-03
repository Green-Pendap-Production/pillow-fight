-- @ScriptType: ModuleScript
--[[
    Nama File  : BotSkinService
    Layer      : Service (ServerScriptService/Core/Service)
    Deskripsi  : Siapin rig R6 bot yang pakai avatar asli member grup
                 (BotConfig.MEMBER_SKINS). Semua request web (UserId,
                 DisplayName, HumanoidDescription, build rig) dilakukan SEKALI
                 di preload() waktu server start; BotService tinggal clone
                 rig yang udah jadi (sinkron, gak nge-yield di tengah match).

                 Rig dibuat lewat Players:CreateHumanoidModelFromDescription
                 dengan RigType R6 -- hasilnya rig R6 standar Roblox (Torso,
                 Head, Left/Right Arm, Left/Right Leg, HumanoidRootPart +
                 Motor6D nama standar), sama persis strukturnya dengan
                 template AIBotHebat, jadi EquipTool/Hitbox/animasi tetap jalan.
    Tanggal    : 04 Desember 2026
    Dependensi : BotConfig
]]

local BotSkinService = {}

local Players = game:GetService("Players")
local UserService = game:GetService("UserService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BotConfig = require(ReplicatedStorage.Configs.BotConfig)

local REQUIRED_PARTS = { "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local MAX_ATTEMPTS = 3

-- Array skin yang sudah siap dipakai: { userId, name, model }.
-- model disimpan di luar DataModel (Parent = nil), cuma buat di-clone.
local readySkins = {}
local started = false

local function retry(fn, ...)
	local lastErr
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn, ...)
		if ok and result ~= nil then
			return result
		end
		lastErr = result
		task.wait(attempt)
	end
	return nil, lastErr
end

local function resolveUserId(entry)
	if type(entry.userId) == "number" then
		return entry.userId
	end
	if type(entry.username) ~= "string" or entry.username == "" then
		return nil
	end
	return retry(Players.GetUserIdFromNameAsync, Players, entry.username)
end

local function resolveName(entry, userId)
	if type(entry.name) == "string" and entry.name ~= "" then
		return entry.name
	end
	local infos = retry(UserService.GetUserInfosByUserIdsAsync, UserService, { userId })
	local info = infos and infos[1]
	if info and type(info.DisplayName) == "string" and info.DisplayName ~= "" then
		return info.DisplayName
	end
	return entry.username or ("Player" .. tostring(userId))
end

local function buildRig(userId)
	local description, err = retry(Players.GetHumanoidDescriptionFromUserId, Players, userId)
	if not description then
		return nil, "GetHumanoidDescriptionFromUserId: " .. tostring(err)
	end

	local model
	model, err = retry(Players.CreateHumanoidModelFromDescription, Players, description, Enum.HumanoidRigType.R6)
	if not model then
		return nil, "CreateHumanoidModelFromDescription: " .. tostring(err)
	end

	for _, partName in ipairs(REQUIRED_PARTS) do
		if not model:FindFirstChild(partName) then
			model:Destroy()
			return nil, "rig tidak punya part " .. partName
		end
	end

	-- Animate bawaan (LocalScript) gak pernah jalan di model non-player,
	-- animasi bot dipegang BotAnimationService -- buang biar bersih.
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end

	model.PrimaryPart = model:FindFirstChild("HumanoidRootPart")
	return model
end

local function loadEntry(entry)
	local userId = resolveUserId(entry)
	if not userId then
		warn("[BotSkinService] Username tidak ketemu: " .. tostring(entry.username))
		return
	end

	local model, err = buildRig(userId)
	if not model then
		warn("[BotSkinService] Gagal build skin " .. tostring(entry.username or userId) .. " -- " .. tostring(err))
		return
	end

	local name = resolveName(entry, userId)
	model.Name = name
	table.insert(readySkins, { userId = userId, name = name, model = model })
end

-- Dipanggil sekali dari initialization.server. Jalan di background; bot
-- yang dibuat sebelum preload selesai cukup pakai skin yang sudah siap
-- (atau fallback template kalau belum ada sama sekali).
function BotSkinService.preload()
	if started or not BotConfig.MEMBER_SKINS_ENABLED then
		return
	end
	started = true

	task.spawn(function()
		local seen = {}
		for _, entry in ipairs(BotConfig.MEMBER_SKINS or {}) do
			local key = entry.userId or (type(entry.username) == "string" and string.lower(entry.username))
			if key and not seen[key] then
				seen[key] = true
				loadEntry(entry)
				task.wait(0.2) -- jangan nembak semua request web barengan
			end
		end
		print("[BotSkinService] " .. #readySkins .. " skin member siap dipakai bot.")
	end)
end

-- Pilih skin acak. busyUserIds = set {[userId] = true} skin yang sedang
-- dipakai bot lain (dihindari kalau masih ada pilihan lain). Member yang
-- sedang online di server ini SELALU dilewati.
-- Balikin { userId, name, character } (character = clone baru) atau nil.
function BotSkinService.take(busyUserIds)
	if not BotConfig.MEMBER_SKINS_ENABLED or #readySkins == 0 then
		return nil
	end

	local free, busy = {}, {}
	for _, skin in ipairs(readySkins) do
		if not Players:GetPlayerByUserId(skin.userId) then
			if busyUserIds and busyUserIds[skin.userId] then
				table.insert(busy, skin)
			else
				table.insert(free, skin)
			end
		end
	end

	local pool = #free > 0 and free or busy
	if #pool == 0 then
		return nil
	end

	local skin = pool[math.random(1, #pool)]
	return { userId = skin.userId, name = skin.name, character = skin.model:Clone() }
end

return BotSkinService
