-- @ScriptType: LocalScript

--[[
    Nama File  : FFYLClient
    Layer      : Client (UI)
    Deskripsi  : Menjalankan minigame Fight For Your Life.
                 Panel dibuka lewat FFYLStateEvent, pemain menekan
                 SPASI atau tap di mobile sampai meter penuh, lalu
                 client melaporkan FFYLCompleteEvent.

                 Server tetap menjadi authority untuk hasil FFYL.

                 Tampilan (v2.0) dibangun dari script dengan gaya UI Pillow
                 Fight (FredokaOne, panel glossy + outline tebal, keycap
                 emas seperti TutorialPromptClient):
                   - Pita merah "FIGHT FOR YOUR LIFE!" yang goyang kiri-kanan
                     kayak orang hilang keseimbangan di log (makin kencang
                     pas waktu mepet).
                   - Meter tebal: isi berubah merah -> emas -> hijau seiring
                     di-mash, kepulan putih kecil di ujung isi tiap tekan.
                   - Strip waktu tipis yang menyusut, merah + panel bergetar
                     di 2 detik terakhir.
                   - "MASH [SPACE]" (PC) / "TAP FAST! [TAP]" (mobile); keycap
                     benar-benar "ketekan" tiap input.
                   - Berhasil: meter berkedip hijau + stempel "SAVED!".
                 Panel FFYL lama buatan Studio (BattleUI > FFYL) disembunyikan.

    Tanggal    : 01 Agustus 2026
    Versi      : 2.0

    Dependensi :
        - ReplicatedStorage > Remotes > FFYLStateEvent
        - ReplicatedStorage > Remotes > FFYLCompleteEvent
        - ReplicatedStorage > Configs > BalanceConfig
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local isMobile = UserInputService.TouchEnabled

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local FFYLStateEvent = remotes:WaitForChild("FFYLStateEvent")
local FFYLCompleteEvent = remotes:WaitForChild("FFYLCompleteEvent")

local BalanceConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("BalanceConfig"))

-- ================================================================
-- PALET (sama dengan UI Pillow Fight lainnya)
-- ================================================================
local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)

local GREEN_TOP = Color3.fromRGB(125, 222, 78)
local GREEN_BOTTOM = Color3.fromRGB(62, 168, 40)
local GREEN_STROKE = Color3.fromRGB(28, 82, 22)

local GOLD_TOP = Color3.fromRGB(255, 225, 90)
local GOLD_BOTTOM = Color3.fromRGB(240, 165, 25)

local RED_TOP = Color3.fromRGB(245, 95, 80)
local RED_BOTTOM = Color3.fromRGB(205, 45, 38)
local RED_TAIL = Color3.fromRGB(140, 30, 32)
local RED_STROKE = Color3.fromRGB(90, 18, 20)

local TRACK_BG = Color3.fromRGB(48, 26, 26)
local KEY_SHADOW = Color3.fromRGB(150, 95, 20)

local LOW_TIME = 2 -- detik terakhir: strip merah + panel bergetar

-- Ukuran desain (piksel untuk layar tinggi 720, diskalakan UIScale).
local PANEL_SIZE = Vector2.new(470, 200)
local METER_SIZE = Vector2.new(440, 48)
local KEY_HEIGHT = 46
local KEY_PRESS_DEPTH = 5

-- ================================================================
-- HELPER
-- ================================================================
local function create(className, props, children)
	local inst = Instance.new(className)
	for key, value in pairs(props) do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function corner(radius)
	return create("UICorner", { CornerRadius = radius and UDim.new(0, radius) or UDim.new(1, 0) })
end

local function stroke(color, thickness)
	return create("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

local function textStroke(color, thickness)
	return create("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

local function gradient(top, bottom)
	return create("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 })
end

local function tween(inst, duration, props, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function label(props)
	local defaults = {
		BackgroundTransparency = 1,
		Font = FONT,
		TextColor3 = WHITE,
		TextScaled = true,
	}
	for key, value in pairs(props) do
		defaults[key] = value
	end
	local children = defaults.Children
	defaults.Children = nil
	return create("TextLabel", defaults, children)
end

-- Warna isi meter: merah (kosong) -> emas (setengah) -> hijau (penuh).
local function fillColors(ratio)
	if ratio < 0.5 then
		local a = ratio / 0.5
		return RED_TOP:Lerp(GOLD_TOP, a), RED_BOTTOM:Lerp(GOLD_BOTTOM, a)
	end
	local a = (ratio - 0.5) / 0.5
	return GOLD_TOP:Lerp(GREEN_TOP, a), GOLD_BOTTOM:Lerp(GREEN_BOTTOM, a)
end

-- ================================================================
-- PANEL STUDIO LAMA -> disembunyikan
-- ================================================================
-- BattleUI > FFYL (bar gambar + "PRESS SPACE") dan FFYLText diganti panel
-- di bawah. Dicek tiap kali panel dibuka karena BattleUI bisa dibuat ulang.
local function hideLegacyPanel()
	local battleUI = playerGui:FindFirstChild("BattleUI")
	if not battleUI then
		return
	end
	local legacy = battleUI:FindFirstChild("FFYL")
	if legacy and legacy:IsA("GuiObject") then
		legacy.Visible = false
	end
	local legacyText = battleUI:FindFirstChild("FFYLText", true)
	if legacyText and legacyText:IsA("GuiObject") then
		legacyText.Visible = false
	end
end

-- ================================================================
-- GUI
-- ================================================================
local existing = playerGui:FindFirstChild("FFYLGui")
if existing then
	existing:Destroy()
end

local screenGui = create("ScreenGui", {
	Name = "FFYLGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 12,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
	Parent = playerGui,
})

-- holder: posisi + skala layar. root: animasi pop/goyang (UIScale terpisah).
local holder = create("Frame", {
	Name = "Holder",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.72),
	Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y),
	BackgroundTransparency = 1,
	Parent = screenGui,
})
local screenScale = create("UIScale", { Parent = holder })

local function updateScreenScale()
	local camera = Workspace.CurrentCamera
	local height = camera and camera.ViewportSize.Y or 720
	screenScale.Scale = math.clamp(height / 720, 0.6, 1.5)
end
updateScreenScale()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScreenScale)
end

local root = create("Frame", {
	Name = "Root",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = holder,
})
local popScale = create("UIScale", { Scale = 1, Parent = root })

-- ── Pita "FIGHT FOR YOUR LIFE!" ──────────────────────────────────
local ribbon = create("Frame", {
	Name = "Ribbon",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(PANEL_SIZE.X / 2, 0),
	Size = UDim2.fromOffset(350, 58),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = root,
})
for _, side in ipairs({ 0, 1 }) do
	create("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(side, 0),
		Position = UDim2.new(side, side == 0 and -30 or 30, 0, 12),
		Size = UDim2.fromOffset(80, 50),
		BackgroundColor3 = RED_TAIL,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = ribbon,
	}, { corner(8), stroke(RED_STROKE, 3.5) })
end
local ribbonFace = create("Frame", {
	Name = "Face",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = ribbon,
}, { corner(12), stroke(RED_STROKE, 4), gradient(RED_TOP, RED_BOTTOM) })
create("Frame", {
	Name = "Gloss",
	Position = UDim2.fromOffset(8, 5),
	Size = UDim2.new(1, -16, 0.32, 0),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.72,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = ribbonFace,
}, { corner(8) })
local ribbonText = label({
	Name = "Title",
	Text = "FIGHT FOR YOUR LIFE!",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.new(1, -28, 0.7, 0),
	ZIndex = 6,
	Parent = ribbonFace,
	Children = { textStroke(RED_STROKE, 3) },
})

-- ── Meter ───────────────────────────────────────────────────────
local meterY = 72
local meter = create("Frame", {
	Name = "Meter",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(PANEL_SIZE.X / 2, meterY),
	Size = UDim2.fromOffset(METER_SIZE.X, METER_SIZE.Y),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = root,
})
local meterScale = create("UIScale", { Parent = meter })
create("Frame", {
	Name = "Shadow",
	Position = UDim2.fromOffset(0, 6),
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = RED_STROKE,
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = meter,
}, { corner() })
local trackFrame = create("Frame", {
	Name = "Track",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = TRACK_BG,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = meter,
}, { corner(), stroke(RED_STROKE, 4) })
local fillClip = create("Frame", {
	Name = "FillArea",
	Position = UDim2.fromOffset(5, 5),
	Size = UDim2.new(1, -10, 1, -10),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	ZIndex = 5,
	Parent = trackFrame,
})
local fill = create("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = fillClip,
}, { corner() })
local fillGradient = gradient(RED_TOP, RED_BOTTOM)
fillGradient.Parent = fill
create("Frame", {
	Name = "Gloss",
	Position = UDim2.fromOffset(6, 3),
	Size = UDim2.new(1, -12, 0.34, 0),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.65,
	BorderSizePixel = 0,
	ZIndex = 6,
	Parent = fill,
}, { corner() })
-- Kilat putih saat berhasil.
local meterFlash = create("Frame", {
	Name = "Flash",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 7,
	Parent = trackFrame,
}, { corner() })

-- ── Strip waktu ─────────────────────────────────────────────────
local timerTrack = create("Frame", {
	Name = "Timer",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(PANEL_SIZE.X / 2, meterY + METER_SIZE.Y + 12),
	Size = UDim2.fromOffset(METER_SIZE.X - 50, 10),
	BackgroundColor3 = TRACK_BG,
	BackgroundTransparency = 0.2,
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = root,
}, { corner(), stroke(RED_STROKE, 2.5) })
local timerFill = create("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = GOLD_TOP,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = timerTrack,
}, { corner() })

-- ── "MASH [SPACE]" / "TAP FAST! [TAP]" ──────────────────────────
local promptRow = create("Frame", {
	Name = "Prompt",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(PANEL_SIZE.X / 2, meterY + METER_SIZE.Y + 32),
	Size = UDim2.fromOffset(0, KEY_HEIGHT + KEY_PRESS_DEPTH),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = root,
}, {
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
label({
	Name = "Verb",
	Text = isMobile and "TAP FAST!" or "MASH",
	TextScaled = false,
	TextSize = 34,
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, KEY_HEIGHT),
	LayoutOrder = 1,
	ZIndex = 4,
	Parent = promptRow,
	Children = { textStroke(GREEN_STROKE, 3) },
})

-- Keycap emas (gaya TutorialPromptClient) dengan bayangan tebal; face-nya
-- turun ke bayangan tiap kali ditekan.
local keyWidth = isMobile and 96 or 140
local keyHolder = create("Frame", {
	Name = "Keycap",
	Size = UDim2.fromOffset(keyWidth, KEY_HEIGHT + KEY_PRESS_DEPTH),
	BackgroundTransparency = 1,
	LayoutOrder = 2,
	ZIndex = 4,
	Parent = promptRow,
})
create("Frame", {
	Name = "Shadow",
	Position = UDim2.fromOffset(0, KEY_PRESS_DEPTH),
	Size = UDim2.fromOffset(keyWidth, KEY_HEIGHT),
	BackgroundColor3 = KEY_SHADOW,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = keyHolder,
}, { corner(10), stroke(GREEN_STROKE, 3) })
local keyFace = create("Frame", {
	Name = "Face",
	Size = UDim2.fromOffset(keyWidth, KEY_HEIGHT),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = keyHolder,
}, { corner(10), stroke(GREEN_STROKE, 3), gradient(GOLD_TOP, GOLD_BOTTOM) })
label({
	Name = "Key",
	Text = isMobile and "TAP" or "SPACE",
	TextColor3 = GREEN_STROKE,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, -20, 0.62, 0),
	ZIndex = 6,
	Parent = keyFace,
})

-- ── Stempel "SAVED!" ────────────────────────────────────────────
local savedStamp = label({
	Name = "Saved",
	Text = "SAVED!",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(PANEL_SIZE.X / 2, meterY + METER_SIZE.Y / 2),
	Size = UDim2.fromOffset(300, 80),
	Rotation = -6,
	Visible = false,
	ZIndex = 10,
	Parent = root,
	Children = { gradient(GREEN_TOP, GREEN_BOTTOM), textStroke(GREEN_STROKE, 6) },
})
local savedScale = create("UIScale", { Parent = savedStamp })

-- ================================================================
-- EFEK
-- ================================================================

-- Keycap ketekan lalu memantul balik.
local function pressKey()
	keyFace.Position = UDim2.fromOffset(0, KEY_PRESS_DEPTH)
	tween(keyFace, 0.12, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Meter "nendang" sedikit tiap tekan.
local function pulseMeter()
	meterScale.Scale = 1.05
	tween(meterScale, 0.15, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Kepulan putih kecil dari ujung isi meter.
local function spawnPuffs(ratio)
	local x = 5 + (METER_SIZE.X - 10) * ratio
	for _ = 1, 3 do
		local size = 10 + math.random() * 8
		local puffScale = create("UIScale", { Scale = 0.5 })
		local puff = create("Frame", {
			Name = "Puff",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, METER_SIZE.Y / 2),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			ZIndex = 8,
			Parent = meter,
		}, { corner(), puffScale })
		local angle = math.rad(-90 + (math.random() * 2 - 1) * 70)
		local distance = 18 + math.random() * 16
		tween(puff, 0.35, {
			Position = UDim2.fromOffset(x + math.cos(angle) * distance, METER_SIZE.Y / 2 + math.sin(angle) * distance),
			BackgroundTransparency = 1,
		})
		tween(puffScale, 0.35, { Scale = 1.3 })
		task.delay(0.4, function()
			puff:Destroy()
		end)
	end
end

local function setFill(ratio, instant)
	ratio = math.clamp(ratio, 0, 1)
	local top, bottom = fillColors(ratio)
	fillGradient.Color = ColorSequence.new(top, bottom)
	local width = UDim2.fromScale(ratio, 1)
	if instant then
		fill.Size = width
	else
		tween(fill, 0.08, { Size = width })
	end
end

-- ================================================================
-- TOMBOL COMBAT MOBILE
-- ================================================================
-- Cuma dicari kalau di mobile; gagal ambil salah satu gak boleh nge-crash
-- script ini -- FFYL tetap harus jalan walau GUI-nya beda struktur.
local mobileButtons = {}

if isMobile then
	task.spawn(function()
		local ok, mobileGui = pcall(function()
			return playerGui:WaitForChild("MobileBattleGui", 5)
		end)

		if not ok or not mobileGui then
			return
		end

		local container = mobileGui:FindFirstChild("ButtonContainer")
		if not container then
			return
		end

		mobileButtons = {
			container:FindFirstChild("LightBtn"),
			container:FindFirstChild("HeavyBtn"),
			container:FindFirstChild("DodgeBtn"),
		}
	end)
end

local function setMobileButtonsVisible(visible)
	if not isMobile then
		return
	end

	for _, btn in ipairs(mobileButtons) do
		if btn then
			btn.Visible = visible
		end
	end
end

-- ================================================================
-- STATE
-- ================================================================

local isActive = false
local hasReported = false
local pressCount = 0
local deadline = 0
local duration = 1
local openToken = 0

-- ================================================================
-- PANEL
-- ================================================================

local function closePanel(success)
	isActive = false
	openToken += 1
	local token = openToken

	-- Tombol combat mobile balik begitu FFYL selesai.
	setMobileButtonsVisible(true)

	if success then
		-- Meter penuh berkedip hijau, stempel "SAVED!", lalu panel memantul pergi.
		setFill(1, true)
		meterFlash.BackgroundTransparency = 0.1
		tween(meterFlash, 0.35, { BackgroundTransparency = 1 })
		savedStamp.Visible = true
		savedScale.Scale = 0.2
		tween(savedScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		task.delay(0.55, function()
			if token ~= openToken then
				return
			end
			tween(popScale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.delay(0.25, function()
				if token == openToken then
					screenGui.Enabled = false
				end
			end)
		end)
	elseif screenGui.Enabled then
		tween(popScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.delay(0.22, function()
			if token == openToken then
				screenGui.Enabled = false
			end
		end)
	end
end

local function openPanel(newDuration)
	isActive = true
	hasReported = false
	pressCount = 0
	duration = math.max(newDuration, 0.1)
	deadline = os.clock() + duration
	openToken += 1

	hideLegacyPanel()

	setFill(0, true)
	savedStamp.Visible = false
	meterFlash.BackgroundTransparency = 1
	timerFill.Size = UDim2.fromScale(1, 1)
	timerFill.BackgroundColor3 = GOLD_TOP
	ribbonText.Text = "FIGHT FOR YOUR LIFE!"
	keyFace.Position = UDim2.fromOffset(0, 0)

	screenGui.Enabled = true
	popScale.Scale = 0.2
	tween(popScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	-- Sembunyikan tombol Light/Heavy/Dodge selama FFYL supaya gak
	-- kepencet gak sengaja pas lagi tap-tap ngisi meter.
	setMobileButtonsVisible(false)
end

-- Panel default tertutup. Server yang mengatur kapan FFYL dibuka.
hideLegacyPanel()

-- ================================================================
-- INPUT
-- ================================================================

local function registerPress()
	if not isActive or hasReported then
		return
	end

	pressCount += 1
	local ratio = pressCount / BalanceConfig.FFYL_MASH_COUNT

	setFill(ratio)
	pressKey()
	pulseMeter()
	spawnPuffs(math.min(ratio, 1))

	if pressCount >= BalanceConfig.FFYL_MASH_COUNT then
		-- Lapor satu kali. Server tetap menentukan hasil akhirnya.
		hasReported = true
		FFYLCompleteEvent:FireServer()

		-- Tutup langsung (dengan animasi sukses) agar respons terasa instan.
		closePanel(true)
	end
end

-- ================================================================
-- SERVER STATE
-- ================================================================

FFYLStateEvent.OnClientEvent:Connect(function(active, newDuration)
	if active then
		openPanel(newDuration or BalanceConfig.FFYL_DURATION)
	elseif isActive then
		closePanel(false)
	end
end)

-- ================================================================
-- KEYBOARD & TOUCH INPUT
-- ================================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	-- Touch-down langsung, BUKAN TouchTap. TouchTap nunggu gesture
	-- penuh (jari nempel -> lepas -> baru dicek valid/enggaknya),
	-- jadi pas di-mash cepat sebagian sentuhan ke-drop. InputBegan nembak
	-- persis pas jari nyentuh layar -> gak ada tap yang hilang.
	if input.KeyCode == Enum.KeyCode.Space or input.UserInputType == Enum.UserInputType.Touch then
		registerPress()
	end
end)

-- ================================================================
-- ANIMASI PER FRAME: goyang pita, strip waktu, getar waktu mepet
-- ================================================================

RunService.RenderStepped:Connect(function()
	if not isActive then
		return
	end

	local now = os.clock()
	local remaining = math.max(0, deadline - now)
	local low = remaining <= LOW_TIME

	-- Pita goyang kiri-kanan kayak hilang keseimbangan; makin kencang
	-- dan makin lebar pas waktu mepet.
	local speed = low and 9 or 5
	local amplitude = low and 6 or 3.5
	ribbon.Rotation = math.sin(now * speed) * amplitude

	-- Strip waktu: menyusut, emas -> merah di detik terakhir.
	timerFill.Size = UDim2.fromScale(remaining / duration, 1)
	timerFill.BackgroundColor3 = low and RED_TOP or GOLD_TOP

	-- Panel bergetar kecil pas waktu mepet.
	if low then
		local shake = 2.5
		root.Position = UDim2.new(0.5, (math.random() * 2 - 1) * shake, 0.5, (math.random() * 2 - 1) * shake)
	else
		root.Position = UDim2.fromScale(0.5, 0.5)
	end
end)

print("[FFYLClient] Berhasil diinisialisasi")
