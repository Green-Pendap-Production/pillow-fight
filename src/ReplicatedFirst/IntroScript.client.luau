-- @ScriptType: LocalScript
--[[
Nama File   : IntroScript.client.luau
Layer       : Client / UI
Deskripsi   : Splash logo GreenPendap, lalu loading screen key art Pillow
              Fight dengan loading bar, sambil preload aset game + animasi.
              GUI dibangun lewat kode (tidak lagi pakai IntroGui di Studio).
Penulis     : GREEN PENDAP / Yusuf Ahayy
Tanggal     : 17 Agustus 2026
Versi       : 2.2 (Key art full layar, potong atas/samping, bawah aman)

Catatan HD:
  Roblox mengecilkan setiap gambar upload ke maks 1024px. Key art
  1920x1080 dipotong jadi 4 tile 960x540 supaya tetap tajam penuh, dan
  baru ditampilkan setelah keempat tile selesai dimuat (tidak pernah
  muncul versi buram/kosong). CanvasGroup sengaja tidak dipakai karena
  me-render ke tekstur beresolusi lebih rendah.
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

ReplicatedFirst:RemoveDefaultLoadingScreen()

-- ============================================================
-- KONFIGURASI
-- ============================================================
local LOGO_IMAGE = "rbxassetid://125251094052892" -- GreenPendap (logo + teks), 604x604

-- Key art 1920x1080, tile 960x540: { baris, kolom, id }
local ART_TILES = {
	{ 0, 0, "rbxassetid://105992130116033" },
	{ 0, 1, "rbxassetid://120617608845507" },
	{ 1, 0, "rbxassetid://85240095829119" },
	{ 1, 1, "rbxassetid://128485383902092" },
}
local ART_W, ART_H = 1920, 1080
-- Key art versi blur 480x270, pengisi layar yang lebih lebar/tinggi dari 16:9
local ART_BLUR = "rbxassetid://136988103367517"

-- Loading bar di strip gelap di bawah teks "GreenPendap Production..."
-- (teks itu berakhir di y=1049 pada key art), jadi tidak menutupinya.
local BAR_Y, BAR_H, BAR_W = 1060, 10, 640

local SPLASH_BG = Color3.fromRGB(239, 235, 226) -- sama dengan latar logo
local BAR_TRACK = Color3.fromRGB(28, 20, 12)
local BAR_FILL_A = Color3.fromRGB(255, 226, 150)
local BAR_FILL_B = Color3.fromRGB(232, 160, 72)
local TEXT_COLOR = Color3.fromRGB(255, 248, 235)
local TEXT_STROKE = Color3.fromRGB(40, 26, 14)
local FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json")

local LOGO_HOLD = 1.8
local ART_WAIT_TIMEOUT = 20 -- detik; kalau lewat, tetap lanjut daripada macet

-- ============================================================
-- BANGUN GUI
-- ============================================================
local player = Players.LocalPlayer

-- Sembunyikan hotbar/topbar Roblox & HUD lobby selama loading. Kembalinya
-- diatur MatchUIVisibilityClient (sumber kebenaran CoreGui) saat attribute
-- ini dimatikan di akhir.
player:SetAttribute("LoadingScreenActive", true)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
end)
pcall(function()
	StarterGui:SetCore("TopbarEnabled", false)
end)

local playerGui = player:WaitForChild("PlayerGui")

-- Dua layer:
--   backGui  : layar penuh (termasuk area notch) -> warna latar, latar blur,
--              dan key art yang menutupi seluruh layar ("cover").
--   gui      : di dalam safe area perangkat -> logo splash & teks status.
-- Key art boleh terpotong di atas (HP, lebih lebar dari 16:9) atau kiri-kanan
-- (iPad, lebih tinggi dari 16:9). Bagian bawahnya (logo Pillow Fight, teks
-- copyright, loading bar) dijangkar ke bawah safe area, jadi tidak pernah
-- terpotong atau tertutup home indicator. Di PC 16:9 tampil utuh.
local backGui = Instance.new("ScreenGui")
backGui.Name = "LoadingScreenBack"
backGui.ScreenInsets = Enum.ScreenInsets.None
backGui.ResetOnSpawn = false
backGui.DisplayOrder = 1000
backGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.ResetOnSpawn = false
gui.DisplayOrder = 1001
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = SPLASH_BG
root.BorderSizePixel = 0
root.Parent = backGui

local safe = Instance.new("Frame")
safe.Name = "Safe"
safe.Size = UDim2.fromScale(1, 1)
safe.BackgroundTransparency = 1
safe.Parent = gui

-- Splash logo GreenPendap
local logo = Instance.new("ImageLabel")
logo.Name = "StudioLogo"
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.Position = UDim2.fromScale(0.5, 0.5)
logo.Size = UDim2.fromScale(0.5, 0.5)
logo.BackgroundTransparency = 1
logo.Image = LOGO_IMAGE
logo.ImageTransparency = 1
logo.ZIndex = 2
logo.Parent = safe
local logoAspect = Instance.new("UIAspectRatioConstraint")
logoAspect.AspectRatio = 1
logoAspect.Parent = logo

-- Satu salinan key art (4 tile). Ukurannya diatur layoutArt().
local function makeArt(name: string, parent: Instance, tint: Color3): (Frame, { ImageLabel })
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(ART_W, ART_H)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 1
	frame.Parent = parent

	local list: { ImageLabel } = {}
	for _, t in ART_TILES do
		local tile = Instance.new("ImageLabel")
		tile.Name = string.format("Tile_%d_%d", t[1], t[2])
		tile.Position = UDim2.fromScale(t[2] * 0.5, t[1] * 0.5)
		tile.Size = UDim2.fromScale(0.5, 0.5)
		tile.BackgroundTransparency = 1
		tile.BorderSizePixel = 0
		tile.Image = t[3]
		tile.ImageColor3 = tint
		-- 0.99, bukan 1: gambar transparan penuh tidak di-render, jadi
		-- teksturnya tidak pernah dimuat ke GPU (IsLoaded tetap false).
		-- Di 0.99 tidak kelihatan, tapi sudah termuat penuh saat fade-in.
		tile.ImageTransparency = 0.99
		tile.ScaleType = Enum.ScaleType.Stretch
		tile.Parent = frame
		table.insert(list, tile)
	end
	return frame, list
end

-- Versi blur kecil (480x270) di belakang key art: mengisi strip tipis di
-- bawah safe area (area home indicator HP) supaya menyatu dengan bagian
-- bawah key art yang gelap.
local backdrop = Instance.new("ImageLabel")
backdrop.Name = "Backdrop"
backdrop.AnchorPoint = Vector2.new(0.5, 0.5)
backdrop.Position = UDim2.fromScale(0.5, 0.5)
backdrop.Size = UDim2.fromOffset(ART_W, ART_H)
backdrop.BackgroundTransparency = 1
backdrop.Image = ART_BLUR
backdrop.ImageColor3 = Color3.fromRGB(150, 130, 112)
backdrop.ImageTransparency = 0.99 -- lihat catatan 0.99 di makeArt
backdrop.ScaleType = Enum.ScaleType.Stretch
backdrop.Parent = root
local backdropTiles: { ImageLabel } = { backdrop }
-- Key art utama: menutupi layar, bagian bawah dijangkar ke bawah safe area
local art, tiles = makeArt("Art", root, Color3.new(1, 1, 1))
art.AnchorPoint = Vector2.new(0.5, 1)
art.ZIndex = 2 -- di atas latar blur

-- Loading bar (koordinat key art, jadi selalu pas di bawah teks)
local barTrack = Instance.new("Frame")
barTrack.Name = "LoadingBar"
barTrack.AnchorPoint = Vector2.new(0.5, 0)
barTrack.Position = UDim2.fromScale(0.5, BAR_Y / ART_H)
barTrack.Size = UDim2.fromScale(BAR_W / ART_W, BAR_H / ART_H)
barTrack.BackgroundColor3 = BAR_TRACK
barTrack.BackgroundTransparency = 1
barTrack.BorderSizePixel = 0
barTrack.ZIndex = 3
barTrack.Parent = art
Instance.new("UICorner", barTrack).CornerRadius = UDim.new(1, 0)
local barStroke = Instance.new("UIStroke")
barStroke.Color = BAR_FILL_A
barStroke.Thickness = 1
barStroke.Transparency = 1
barStroke.Parent = barTrack

local barFill = Instance.new("Frame")
barFill.Name = "Fill"
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.new(1, 1, 1)
barFill.BackgroundTransparency = 1
barFill.BorderSizePixel = 0
barFill.ZIndex = 4
barFill.Parent = barTrack
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)
local fillGradient = Instance.new("UIGradient")
fillGradient.Color = ColorSequence.new(BAR_FILL_A, BAR_FILL_B)
fillGradient.Parent = barFill

-- Teks status di pojok kanan bawah safe area (area gelap key art, jauh dari
-- teks copyright di tengah). Di safe area supaya tidak ikut terpotong saat
-- key art terpotong kiri-kanan atau tertutup notch.
local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(1, 1)
status.Position = UDim2.new(1, -16, 1, -8)
status.Size = UDim2.fromScale(0.28, 0.05)
status.BackgroundTransparency = 1
status.FontFace = FONT
status.Text = "Loading..."
status.TextScaled = true
status.TextXAlignment = Enum.TextXAlignment.Right
status.TextColor3 = TEXT_COLOR
status.TextTransparency = 1
status.ZIndex = 5
status.Parent = safe
local statusStroke = Instance.new("UIStroke")
statusStroke.Color = TEXT_STROKE
statusStroke.Thickness = 2
statusStroke.Transparency = 1
statusStroke.Parent = status

-- Ukuran dibulatkan genap supaya batas antar tile jatuh di piksel bulat
-- (tidak ada garis sambungan).
local function evenSize(scale: number): UDim2
	return UDim2.fromOffset(math.ceil(ART_W * scale / 2) * 2, math.ceil(ART_H * scale / 2) * 2)
end

local function layoutArt()
	local screen = root.AbsoluteSize
	if screen.X <= 0 or screen.Y <= 0 or safe.AbsoluteSize.Y <= 0 then
		return
	end

	-- Bawah safe area, dalam koordinat lokal root (layar penuh)
	local safeBottom = math.floor(safe.AbsolutePosition.Y + safe.AbsoluteSize.Y - root.AbsolutePosition.Y + 0.5)

	-- Cukup besar untuk selebar layar DAN setinggi dari atas layar sampai
	-- bawah safe area. Kelebihannya terpotong di atas / kiri-kanan.
	local size = evenSize(math.max(screen.X / ART_W, safeBottom / ART_H))
	art.Size = size
	art.Position = UDim2.new(0.5, 0, 0, safeBottom)

	-- Di HP kecil bar 10/1080 jadi < 4px; paksa minimal 4px (masih muat di
	-- celah antara teks copyright dan tepi bawah gambar).
	local barPx = math.max(4, math.floor(size.Y.Offset * BAR_H / ART_H + 0.5))
	barTrack.Size = UDim2.new(BAR_W / ART_W, 0, 0, barPx)

	-- Latar blur menutupi seluruh layar (+4px supaya tepinya tidak terlihat)
	local cover = evenSize(math.max(screen.X / ART_W, screen.Y / ART_H))
	backdrop.Size = UDim2.fromOffset(cover.X.Offset + 4, cover.Y.Offset + 4)
end
safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutArt)
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutArt)

backGui.Parent = playerGui
gui.Parent = playerGui
layoutArt()

-- ============================================================
-- HELPER
-- ============================================================
local function tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function safePreload(list: { any }, callback: ((string, Enum.AssetFetchStatus) -> ())?)
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(list, callback)
	end)
	if not ok then
		warn("[IntroScript] PreloadAsync gagal:", err)
	end
end

local function allLoaded(labels: { ImageLabel }): boolean
	for _, label in labels do
		if not label.IsLoaded then
			return false
		end
	end
	return true
end

-- ============================================================
-- 1. PRELOAD KEY ART DI BELAKANG LAYAR (selama splash logo jalan)
-- ============================================================
local allTiles: { ImageLabel } = table.clone(tiles)
table.move(backdropTiles, 1, #backdropTiles, #allTiles + 1, allTiles)

local artReady = false
task.spawn(function()
	local failed = false
	safePreload(allTiles, function(contentId, fetchStatus)
		if fetchStatus == Enum.AssetFetchStatus.Failure then
			failed = true
			warn("[IntroScript] Gagal memuat tile key art:", contentId)
		end
	end)
	local t0 = os.clock()
	while not failed and not allLoaded(allTiles) and os.clock() - t0 < ART_WAIT_TIMEOUT do
		task.wait()
	end
	artReady = true
end)

-- ============================================================
-- 2. SPLASH LOGO GREENPENDAP
-- ============================================================
safePreload({ logo, status })
tween(logo, 0.8, { ImageTransparency = 0 }).Completed:Wait()
task.wait(LOGO_HOLD)
tween(logo, 0.6, { ImageTransparency = 1 }).Completed:Wait()
logo.Visible = false

-- Tunggu key art benar-benar termuat (HD) sebelum ditampilkan
if not artReady then
	status.TextColor3 = Color3.fromRGB(86, 89, 64)
	statusStroke.Transparency = 1
	tween(status, 0.3, { TextTransparency = 0 })
	local t0 = os.clock()
	while not artReady and os.clock() - t0 < ART_WAIT_TIMEOUT do
		task.wait()
	end
	status.TextTransparency = 1
	status.TextColor3 = TEXT_COLOR
end

-- ============================================================
-- 3. TAMPILKAN LOADING SCREEN
-- ============================================================
for _, tile in allTiles do
	tween(tile, 0.8, { ImageTransparency = 0 }, Enum.EasingStyle.Sine)
end
tween(barTrack, 0.8, { BackgroundTransparency = 0.25 })
tween(barStroke, 0.8, { Transparency = 0.55 })
tween(barFill, 0.8, { BackgroundTransparency = 0 })
tween(status, 0.8, { TextTransparency = 0 })
tween(statusStroke, 0.8, { Transparency = 0 }).Completed:Wait()

local function setProgress(alpha: number, text: string)
	tween(barFill, 0.2, { Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1) })
	status.Text = text
end

if not game:IsLoaded() then
	setProgress(0, "Connecting...")
	game.Loaded:Wait()
end

-- ============================================================
-- 4. KUMPULKAN & PRELOAD ASET GAME
-- ============================================================
local gameAssets = workspace:GetDescendants()
for _, item in ipairs(playerGui:GetDescendants()) do
	if not item:IsDescendantOf(gui) and not item:IsDescendantOf(backGui) then
		table.insert(gameAssets, item)
	end
end

local AnimationConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("AnimationConfig"))

local function collectAnimationIds(configTable, into)
	if type(configTable) ~= "table" then
		return
	end
	for _, animData in pairs(configTable) do
		if type(animData) == "table" then
			for _, animId in ipairs(animData) do
				if animId ~= "" then
					table.insert(into, animId)
				end
			end
		elseif type(animData) == "string" and animData ~= "" then
			table.insert(into, animData)
		end
	end
end

local animationIds = {}
collectAnimationIds(AnimationConfig.COMBAT_ANIMATIONS, animationIds)
collectAnimationIds(AnimationConfig.HURT_ANIMATIONS, animationIds)
collectAnimationIds(AnimationConfig.FFYL_ANIMATIONS, animationIds)
collectAnimationIds(AnimationConfig.LOBBY_PVP_ANIMATIONS, animationIds)

if AnimationConfig.DEFEAT_ANIMATION and AnimationConfig.DEFEAT_ANIMATION ~= "" then
	table.insert(animationIds, AnimationConfig.DEFEAT_ANIMATION)
end
if AnimationConfig.MATCH_IDLE and AnimationConfig.MATCH_IDLE ~= "" then
	table.insert(animationIds, AnimationConfig.MATCH_IDLE)
end

for _, animId in ipairs(animationIds) do
	local animInstance = Instance.new("Animation")
	animInstance.AnimationId = animId
	table.insert(gameAssets, animInstance)
end

local hitEffectAssetsFolder = ReplicatedStorage:FindFirstChild("Assets")
local hitEffectModel = hitEffectAssetsFolder and hitEffectAssetsFolder:FindFirstChild("HitEffect")
if hitEffectModel then
	for _, descendant in ipairs(hitEffectModel:GetDescendants()) do
		if
			descendant:IsA("ParticleEmitter")
			or descendant:IsA("Decal")
			or descendant:IsA("Texture")
			or descendant:IsA("MeshPart")
			or descendant:IsA("SpecialMesh")
			or descendant:IsA("Sound")
		then
			table.insert(gameAssets, descendant)
		end
	end
end

local totalAssets = #gameAssets
local loadedAssets = 0
setProgress(0, "Loading 0%")

if totalAssets > 0 then
	safePreload(gameAssets, function()
		loadedAssets += 1
		local alpha = loadedAssets / totalAssets
		setProgress(alpha, "Loading " .. math.clamp(math.floor(alpha * 100), 0, 100) .. "%")
	end)
end

setProgress(1, "Ready!")
task.wait(0.8)

-- ============================================================
-- 5. FADE OUT
-- ============================================================
local FADE = 1.0
player:SetAttribute("LoadingScreenActive", false)
for _, tile in allTiles do
	tween(tile, FADE, { ImageTransparency = 1 }, Enum.EasingStyle.Sine)
end
tween(barTrack, FADE, { BackgroundTransparency = 1 })
tween(barStroke, FADE, { Transparency = 1 })
tween(barFill, FADE, { BackgroundTransparency = 1 })
tween(status, FADE, { TextTransparency = 1 })
tween(statusStroke, FADE, { Transparency = 1 })
tween(root, FADE, { BackgroundTransparency = 1 }, Enum.EasingStyle.Sine).Completed:Wait()

gui:Destroy()
backGui:Destroy()
