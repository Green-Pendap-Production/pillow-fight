-- @ScriptType: LocalScript
--[[
    Nama File  : MatchIntroClient
    Layer      : Client (UI)
    Deskripsi  : Animasi pembuka ronde bergaya UI Pillow Fight (FredokaOne,
                 panel hijau glossy + outline hijau tua, tombol emas + outline
                 cokelat, badge bulat tebal) -- menggantikan teks putih polos
                 "ROUND N / 3 / 2 / 1 / FIGHT!" di ArenaUIController.
                 Server TIDAK berubah: tetap nembak ArenaAnnouncementEvent
                 dengan teks yang sama; script ini mengenali teks-teks itu,
                 ArenaUIController melewatinya supaya gak dobel.

                 Sekuens:
                   ROUND N   -> pita hijau (sama seperti pita ResultScreen)
                                nge-pop + goyang, "vs Lawan" di pil bawahnya.
                   3 / 2 / 1 -> badge bulat (hijau -> emas -> merah) mantul
                                masuk dengan kepulan asap kecil.
                   FIGHT!    -> teks emas besar nge-pop, bulu bantal
                                berhamburan lalu jatuh pelan.

                 Ronde 1 diawali CUTSCENE perkenalan (MatchIntroEvent):
                 shot arena -> close-up tiap pemain + kartu nama -> "VS" ->
                 kamera mundur ke framing gameplay. Lihat seksi CUTSCENE.

                 Pesan lain apa pun (match batal, AFK, pemenang) dianggap
                 interupsi: semua elemen intro langsung dibersihkan.

    Dependensi : - ReplicatedStorage > Remotes > ArenaAnnouncementEvent
                 - ReplicatedStorage > Remotes > SyncOpponentEvent (opsional)
                 - ReplicatedStorage > Configs > SoundConfig (MATCH_INTRO_SOUNDS)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Configs = ReplicatedStorage:WaitForChild("Configs")
local SoundConfig = require(Configs:WaitForChild("SoundConfig"))
local CameraConfig = require(Configs:WaitForChild("CameraConfig"))
local MatchIntroConfig = require(Configs:WaitForChild("MatchIntroConfig"))
local AvatarUtil = require(script.Parent:WaitForChild("AvatarUtil"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local ArenaAnnouncementEvent = remotes:WaitForChild("ArenaAnnouncementEvent")

-- ================================================================
-- PALET (sama dengan DailyQuestClient / ResultScreenClient)
-- ================================================================
local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)

local GREEN_TOP = Color3.fromRGB(125, 222, 78)
local GREEN_BOTTOM = Color3.fromRGB(62, 168, 40)
local GREEN_STROKE = Color3.fromRGB(28, 82, 22)
local GREEN_TAIL = Color3.fromRGB(36, 104, 26)
local CARD_BG = Color3.fromRGB(34, 100, 26)

local GOLD_TOP = Color3.fromRGB(255, 225, 90)
local GOLD_BOTTOM = Color3.fromRGB(240, 165, 25)
local GOLD_STROKE = Color3.fromRGB(95, 50, 10)

local RED_TOP = Color3.fromRGB(245, 95, 80)
local RED_BOTTOM = Color3.fromRGB(205, 45, 38)
local RED_STROKE = Color3.fromRGB(110, 20, 15)

-- Badge countdown: 3 hijau -> 2 emas -> 1 merah.
local DIGIT_STYLE = {
	[3] = { top = GREEN_TOP, bottom = GREEN_BOTTOM, edge = GREEN_STROKE },
	[2] = { top = GOLD_TOP, bottom = GOLD_BOTTOM, edge = GOLD_STROKE },
	[1] = { top = RED_TOP, bottom = RED_BOTTOM, edge = RED_STROKE },
}

-- Pitch tick countdown naik sedikit tiap angka (3 -> 1).
local TICK_PITCH = { [3] = 1, [2] = 1.08, [1] = 1.16 }

-- Desain dibuat dalam piksel untuk layar tinggi 720, lalu diskalakan.
local DESIGN_HEIGHT = 720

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

local function tween(inst, duration, props, style, direction, delay)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(
			duration,
			style or Enum.EasingStyle.Quad,
			direction or Enum.EasingDirection.Out,
			0,
			false,
			delay or 0
		),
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

-- ================================================================
-- SUARA (opsional -- slot kosong di SoundConfig dilewati diam-diam)
-- ================================================================
local introSoundIds = SoundConfig.MATCH_INTRO_SOUNDS or {}
local soundFolder = create("Folder", { Name = "MatchIntroSounds", Parent = playerGui })
local soundCache = {}

local function resolveSoundId(id)
	if typeof(id) == "number" then
		return "rbxassetid://" .. id
	end
	if type(id) ~= "string" or id == "" then
		return nil
	end
	if id:match("^%d+$") then
		return "rbxassetid://" .. id
	end
	return id
end

local function playSfx(key, pitch)
	local sound = soundCache[key]
	if sound == nil then
		local soundId = resolveSoundId(introSoundIds[key])
		if not soundId then
			soundCache[key] = false
			return
		end
		sound = create("Sound", { Name = key, SoundId = soundId, Volume = 0.9, Parent = soundFolder })
		soundCache[key] = sound
	end
	if sound then
		sound.PlaybackSpeed = pitch or 1
		sound.TimePosition = 0
		sound:Play()
	end
end

-- ================================================================
-- GUI DASAR
-- ================================================================
local existing = playerGui:FindFirstChild("MatchIntroGui")
if existing then
	existing:Destroy()
end

local screenGui = create("ScreenGui", {
	Name = "MatchIntroGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 14, -- di bawah KOTextGui (15) & ResultScreen
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

-- Titik tengah intro. Size 0 -- anak-anaknya diposisikan relatif ke titik
-- ini dalam piksel desain, lalu UIScale menyesuaikan ke tinggi layar.
local stage = create("Frame", {
	Name = "Stage",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.fromOffset(0, 0),
	BackgroundTransparency = 1,
	Parent = screenGui,
})
local stageScale = create("UIScale", { Parent = stage })

local function updateStageScale()
	local camera = Workspace.CurrentCamera
	local height = camera and camera.ViewportSize.Y or DESIGN_HEIGHT
	stageScale.Scale = math.clamp(height / DESIGN_HEIGHT, 0.55, 1.6)
end
updateStageScale()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateStageScale)
end

local BASE_POSITION = stage.Position

-- Goyangan kecil (cuma frame UI intro, kamera gak disentuh).
local shakeConnection
local function shake(magnitude, duration)
	if shakeConnection then
		shakeConnection:Disconnect()
	end
	local elapsed = 0
	shakeConnection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed >= duration then
			stage.Position = BASE_POSITION
			shakeConnection:Disconnect()
			shakeConnection = nil
			return
		end
		local m = magnitude * (1 - elapsed / duration)
		stage.Position = BASE_POSITION + UDim2.fromOffset((math.random() * 2 - 1) * m, (math.random() * 2 - 1) * m)
	end)
end

-- ================================================================
-- PARTIKEL: kepulan asap (countdown) & bulu bantal (FIGHT!)
-- ================================================================
local particles = {}
local particleConnection

local function stepParticles(dt)
	dt = math.min(dt, 1 / 20)
	for i = #particles, 1, -1 do
		local p = particles[i]
		p.age += dt
		if p.age >= p.life or not p.frame.Parent then
			p.frame:Destroy()
			table.remove(particles, i)
		else
			-- Bulu: melambat cepat (drag), lalu melayang turun sambil
			-- bergoyang kiri-kanan seperti bulu sungguhan.
			p.vx *= math.exp(-p.drag * dt)
			p.vy = p.vy * math.exp(-p.drag * dt) + p.gravity * dt
			p.x += (p.vx + math.sin(p.age * p.swayFreq + p.swayPhase) * p.sway) * dt
			p.y += p.vy * dt
			p.rot += p.spin * dt
			p.spin *= math.exp(-1.5 * dt)

			p.frame.Position = UDim2.fromOffset(p.x, p.y)
			p.frame.Rotation = p.rot + math.sin(p.age * p.swayFreq + p.swayPhase) * 25

			local fadeStart = p.life * 0.6
			if p.age > fadeStart then
				local alpha = (p.age - fadeStart) / (p.life - fadeStart)
				p.frame.BackgroundTransparency = alpha
				if p.edge then
					p.edge.Transparency = alpha
				end
				if p.spine then
					p.spine.BackgroundTransparency = 0.35 + alpha * 0.65
				end
			end
		end
	end
	if #particles == 0 and particleConnection then
		particleConnection:Disconnect()
		particleConnection = nil
	end
end

local function addParticle(p)
	table.insert(particles, p)
	if not particleConnection then
		particleConnection = RunService.RenderStepped:Connect(stepParticles)
	end
end

local function clearParticles()
	for _, p in ipairs(particles) do
		p.frame:Destroy()
	end
	table.clear(particles)
end

local function spawnFeathers(count)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.5
		local speed = 380 + math.random() * 320
		local width = 12 + math.random() * 5
		local height = width * (2.3 + math.random() * 0.5)

		local edge = stroke(Color3.fromRGB(205, 210, 220), 2)
		local spine = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.55),
			Size = UDim2.new(0, 2, 0.95, 0),
			BackgroundColor3 = Color3.fromRGB(190, 195, 210),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 9,
		})
		local frame = create("Frame", {
			Name = "Feather",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(width, height),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 8,
			Parent = stage,
		}, { corner(), edge, spine })

		addParticle({
			frame = frame,
			edge = edge,
			spine = spine,
			x = math.cos(angle) * 40,
			y = math.sin(angle) * 25,
			vx = math.cos(angle) * speed,
			vy = math.sin(angle) * speed * 0.75 - 140,
			drag = 3.2,
			gravity = 110,
			sway = 40 + math.random() * 30,
			swayFreq = 3 + math.random() * 2,
			swayPhase = math.random() * math.pi * 2,
			rot = math.random() * 360,
			spin = (math.random() * 2 - 1) * 540,
			age = 0,
			life = 1.4 + math.random() * 0.6,
		})
	end
end

-- Kepulan asap bulat putih di pinggir badge waktu mendarat.
local function spawnPuffs(count, radius)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
		local size = 16 + math.random() * 12
		local puffScale = create("UIScale", { Scale = 0.4 })
		local puff = create("Frame", {
			Name = "Puff",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(math.cos(angle) * radius, math.sin(angle) * radius),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = stage,
		}, { corner(), puffScale })

		local outward = radius + 26 + math.random() * 14
		tween(puff, 0.4, {
			Position = UDim2.fromOffset(math.cos(angle) * outward, math.sin(angle) * outward),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(puffScale, 0.4, { Scale = 1.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Debris:AddItem(puff, 0.45)
	end
end

-- ================================================================
-- INFO LAWAN (pil "vs Lawan" di bawah pita)
-- ================================================================
local opponentName = nil

local function nameOf(target)
	if typeof(target) == "Instance" then
		if target:IsA("Player") then
			return target.DisplayName
		end
		return target.Name
	elseif type(target) == "table" then
		-- Bot dikirim sebagai proxy table (lihat RemoteSafety.isBot).
		return target.DisplayName or target.Name
	end
	return nil
end

task.spawn(function()
	local syncOpponent = remotes:WaitForChild("SyncOpponentEvent", 30)
	if syncOpponent then
		syncOpponent.OnClientEvent:Connect(function(opponent)
			opponentName = nameOf(opponent)
		end)
	end
end)

-- ================================================================
-- ELEMEN AKTIF
-- ================================================================
-- Tiap elemen: { root = Frame, scale = UIScale, gone = bool }
local active = { banner = nil, digit = nil, fight = nil }

local function popOut(element, instant, slot)
	if not element or element.gone then
		return
	end
	element.gone = true
	if active[slot] == element then
		active[slot] = nil
	end
	if instant then
		element.root:Destroy()
		return
	end
	tween(element.scale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	Debris:AddItem(element.root, 0.25)
end

-- Dideklarasikan di sini, diisi di seksi CUTSCENE (dipakai banner ronde).
local finishCutscene
local lastCutsceneAt = -math.huge

-- ================================================================
-- ROUND N -- pita hijau gaya ResultScreen
-- ================================================================
local RIBBON_SIZE = Vector2.new(330, 74)

local function showRoundBanner(roundNumber, duration)
	-- Kalau "ROUND" datang selagi cutscene masih jalan (desync jaringan),
	-- serahkan kamera balik sekarang juga.
	finishCutscene(false)
	popOut(active.banner, true, "banner")
	popOut(active.digit, true, "digit")
	popOut(active.fight, true, "fight")

	local root = create("Frame", {
		Name = "RoundBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(RIBBON_SIZE.X, RIBBON_SIZE.Y),
		Rotation = -10,
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = stage,
	})
	local scale = create("UIScale", { Scale = 0.01, Parent = root })

	-- Ekor lipatan kiri-kanan (lebih gelap, sedikit lebih rendah).
	for _, side in ipairs({ 0, 1 }) do
		create("Frame", {
			Name = "Tail",
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.new(side, side == 0 and -34 or 34, 0, 14),
			Size = UDim2.fromOffset(90, RIBBON_SIZE.Y - 8),
			BackgroundColor3 = GREEN_TAIL,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = root,
		}, { corner(8), stroke(GREEN_STROKE, 3.5) })
	end

	local face = create("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = root,
	}, { corner(12), stroke(GREEN_STROKE, 4), gradient(GREEN_TOP, GREEN_BOTTOM) })

	-- Kilap tipis di setengah atas pita (glossy seperti tombol lobby).
	create("Frame", {
		Name = "Gloss",
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 0.32, 0),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = face,
	}, { corner(8) })

	label({
		Name = "Title",
		Text = "ROUND " .. tostring(roundNumber),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -40, 0.82, 0),
		ZIndex = 6,
		Parent = face,
		Children = { textStroke(GREEN_STROKE, 4) },
	})

	-- Pil "vs Lawan" cuma kalau cutscene perkenalan barusan gak main (mis.
	-- cutscene dimatikan di config) -- kalau main, lawan sudah dikenalkan.
	if opponentName and os.clock() - lastCutsceneAt > 20 then
		local pill = create("Frame", {
			Name = "Versus",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 14),
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = CARD_BG,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = root,
		}, {
			corner(),
			stroke(GREEN_STROKE, 3),
			create("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }),
		})
		label({
			Name = "Text",
			Text = "vs " .. opponentName,
			TextScaled = false,
			TextSize = 22,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = 5,
			Parent = pill,
			Children = { textStroke(GREEN_STROKE, 2) },
		})
	end

	local banner = { root = root, scale = scale, gone = false }
	active.banner = banner

	playSfx("round")
	tween(scale, 0.42, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(root, 0.6, { Rotation = -2 }, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)

	-- Normalnya pita hilang begitu angka "3" datang. Ini cadangan kalau
	-- countdown gak nyusul (mis. ronde dibatalkan tepat di jeda).
	task.delay((duration or 2) + 0.6, function()
		popOut(banner, false, "banner")
	end)
end

-- ================================================================
-- 3 / 2 / 1 -- badge bulat tebal
-- ================================================================
local BADGE_SIZE = 150

local function showDigit(number)
	popOut(active.banner, false, "banner")
	popOut(active.digit, false, "digit")

	local style = DIGIT_STYLE[number] or DIGIT_STYLE[3]

	local root = create("Frame", {
		Name = "Digit" .. number,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(BADGE_SIZE, BADGE_SIZE),
		Rotation = (math.random() < 0.5 and -1 or 1) * 18,
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = stage,
	})
	local scale = create("UIScale", { Scale = 0.01, Parent = root })

	-- Bayangan tebal di bawah (gaya tombol lobby yang "timbul").
	create("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 8),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = style.edge,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = root,
	}, { corner() })

	local face = create("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = root,
	}, { corner(), stroke(style.edge, 5), gradient(style.top, style.bottom) })

	create("Frame", {
		Name = "Gloss",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.62, 0.26),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = face,
	}, { corner() })

	label({
		Name = "Number",
		Text = tostring(number),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.78, 0.78),
		ZIndex = 7,
		Parent = face,
		Children = { textStroke(style.edge, 6) },
	})

	local digit = { root = root, scale = scale, gone = false }
	active.digit = digit

	playSfx("tick", TICK_PITCH[number])

	local pop = tween(scale, 0.34, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(root, 0.5, { Rotation = 0 }, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
	pop.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and not digit.gone then
			spawnPuffs(8, BADGE_SIZE * 0.5)
			shake(3, 0.12)
		end
	end)

	-- Angka berikutnya datang tiap 1 detik dan langsung menggantikan;
	-- ini cuma cadangan kalau gak ada yang menyusul.
	task.delay(1.15, function()
		popOut(digit, false, "digit")
	end)
end

-- ================================================================
-- FIGHT! -- teks emas besar + bulu bantal berhamburan
-- ================================================================
local FIGHT_SIZE = Vector2.new(520, 150)

local function showFight(duration)
	popOut(active.banner, true, "banner")
	popOut(active.digit, true, "digit")
	popOut(active.fight, true, "fight")

	local root = create("Frame", {
		Name = "Fight",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(FIGHT_SIZE.X, FIGHT_SIZE.Y),
		Rotation = -12,
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = stage,
	})
	local scale = create("UIScale", { Scale = 0.01, Parent = root })

	-- Bayangan teks: salinan cokelat tua digeser ke bawah.
	label({
		Name = "Shadow",
		Text = "FIGHT!",
		TextColor3 = GOLD_STROKE,
		Position = UDim2.fromOffset(0, 9),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = root,
		Children = { textStroke(GOLD_STROKE, 8) },
	})

	label({
		Name = "Text",
		Text = "FIGHT!",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = root,
		Children = { gradient(GOLD_TOP, GOLD_BOTTOM), textStroke(GOLD_STROKE, 8) },
	})

	local fight = { root = root, scale = scale, gone = false }
	active.fight = fight

	playSfx("fight")

	local pop = tween(scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(root, 0.6, { Rotation = -4 }, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)

	-- Bulu keluar sedikit sebelum pop selesai, pas teksnya "meledak".
	task.delay(0.08, function()
		if not fight.gone then
			spawnFeathers(18)
			shake(7, 0.25)
		end
	end)

	pop.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and not fight.gone then
			-- Detak kecil sekali biar terasa "hidup".
			local grow = tween(scale, 0.12, { Scale = 1.08 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			grow.Completed:Connect(function(growState)
				if growState == Enum.PlaybackState.Completed and not fight.gone then
					tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				end
			end)
		end
	end)

	task.delay(math.max(1, (duration or 1)), function()
		popOut(fight, false, "fight")
	end)
end

-- ================================================================
-- CUTSCENE PEMBUKA MATCH (ronde 1)
-- ================================================================
-- Server (ArenaService.playMatchIntro) nembak MatchIntroEvent berisi roster
-- 2 pemain lalu MENUNGGU MatchIntroConfig.getTotalDuration() sebelum
-- "ROUND 1". Selama itu kamera dipegang script ini (CameraController lepas
-- tangan lewat atribut CinematicCamera), lalu shot terakhir berakhir tepat
-- di framing kamera gameplay supaya hand-off-nya mulus.
--
-- Shot (MatchIntroConfig.SHOTS):
--   establish -> kamera tinggi mengitari arena + pil "FIRST TO N WINS"
--   player1   -> close-up pemain slot 1, kartu nama masuk
--   player2   -> close-up pemain slot 2, kartu nama masuk
--   versus    -> kamera mundur dari dekat ke framing gameplay, badge "VS"
--
-- Kartu: pemain lokal SELALU di kiri, lawan di kanan -- sama dengan posisi
-- mereka di layar pada kamera gameplay mode Side.

local CINEMATIC_ATTRIBUTE = "CinematicCamera"
local LOCK = CameraConfig.LOCK or {}
local UP = Vector3.new(0, 1, 0)

local overlay = create("Frame", {
	Name = "CutsceneOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = screenGui,
})

-- Bar letterbox & layar hitam di ScreenGui TERPISAH yang menutupi SELURUH
-- layar fisik (ScreenInsets = None). ScreenGui biasa di mobile cuma
-- menutupi "safe area" (di luar notch & strip home indicator) -- bar
-- setinggi 10% gak ikut di-stretch Roblox ke tepi layar, jadi kelihatan
-- gak penuh. Kartu nama tetap di screenGui (safe area) supaya gak
-- ketutup notch. DisplayOrder 13: di bawah konten intro (14).
local existingFullscreen = playerGui:FindFirstChild("MatchIntroFullscreenGui")
if existingFullscreen then
	existingFullscreen:Destroy()
end
local fullscreenGui = create("ScreenGui", {
	Name = "MatchIntroFullscreenGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 13,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})
pcall(function()
	fullscreenGui.ScreenInsets = Enum.ScreenInsets.None
end)

local function makeBar(isTop)
	return create("Frame", {
		Name = isTop and "LetterboxTop" or "LetterboxBottom",
		AnchorPoint = Vector2.new(0, isTop and 1 or 0),
		Position = UDim2.fromScale(0, isTop and 0 or 1),
		Size = UDim2.fromScale(1, MatchIntroConfig.LETTERBOX),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = fullscreenGui,
	})
end

local barTop = makeBar(true)
local barBottom = makeBar(false)

-- Layar hitam penuh: dinyalakan oleh "prepare" (sebelum teleport ke log)
-- dan dibuka dengan fade-in begitu cutscene mulai.
local cover = create("Frame", {
	Name = "Cover",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 100,
	Parent = fullscreenGui,
})
local coverToken = 0

local function hideCover(fadeTime)
	coverToken += 1
	-- (Tetap di-tween walau sudah transparan: tween baru ini sekaligus
	-- membatalkan tween showCover yang mungkin baru mulai di frame yang sama.)
	-- Quad In: masih hampir hitam di awal (menutupi transisi duduk -> awal
	-- animasi naik ke log), lalu terbuka cepat.
	tween(cover, fadeTime, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

local function showCover(fadeTime, timeout)
	coverToken += 1
	local token = coverToken
	tween(cover, fadeTime, { BackgroundTransparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if timeout then
		task.delay(timeout, function()
			if token == coverToken then
				hideCover(0.4)
			end
		end)
	end
end

local function setLetterbox(show)
	local time = show and 0.45 or 0.5
	local style = show and Enum.EasingStyle.Quart or Enum.EasingStyle.Quad
	tween(barTop, time, { AnchorPoint = Vector2.new(0, show and 0 or 1) }, style, Enum.EasingDirection.Out)
	tween(barBottom, time, { AnchorPoint = Vector2.new(0, show and 1 or 0) }, style, Enum.EasingDirection.Out)
end

-- ── Elemen UI cutscene ──────────────────────────────────────────

local function uiScale()
	return create("UIScale", { Scale = stageScale.Scale })
end

local CARD_SIZE = Vector2.new(330, 96)
local CARD_MARGIN = 28

-- Kartu nama: panel hijau glossy, avatar bulat, nama, tag YOU / RIVAL.
local function makeNameCard(entry, onLeft, isLocal)
	local hiddenX = onLeft and -CARD_SIZE.X * 1.6 or CARD_SIZE.X * 1.6
	local root = create("Frame", {
		Name = "NameCard",
		AnchorPoint = Vector2.new(onLeft and 0 or 1, 1),
		Position = UDim2.new(onLeft and 0 or 1, hiddenX, 1 - MatchIntroConfig.LETTERBOX, 22),
		Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		Rotation = onLeft and -3 or 3,
		BackgroundTransparency = 1,
		ZIndex = 10,
		Parent = overlay,
	})
	uiScale().Parent = root

	create("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(0, 7),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GREEN_STROKE,
		BorderSizePixel = 0,
		ZIndex = 10,
		Parent = root,
	}, { corner(18) })

	local face = create("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 11,
		Parent = root,
	}, { corner(18), stroke(GREEN_STROKE, 4), gradient(GREEN_TOP, GREEN_BOTTOM) })

	create("Frame", {
		Name = "Gloss",
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0.3, 0),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		ZIndex = 12,
		Parent = face,
	}, { corner(10) })

	-- Avatar bulat (di sisi luar layar).
	local avatarSize = CARD_SIZE.Y + 18
	local avatar = create("Frame", {
		Name = "Avatar",
		AnchorPoint = Vector2.new(onLeft and 0 or 1, 0.5),
		Position = UDim2.new(onLeft and 0 or 1, onLeft and -16 or 16, 0.5, -4),
		Size = UDim2.fromOffset(avatarSize, avatarSize),
		BackgroundColor3 = Color3.fromRGB(235, 245, 230),
		BorderSizePixel = 0,
		ZIndex = 13,
		Parent = root,
	}, { corner(), stroke(GREEN_STROKE, 5) })

	local initial = label({
		Name = "Initial",
		Text = string.upper(string.sub(entry.name or "?", 1, 1)),
		TextColor3 = GREEN_STROKE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.6),
		ZIndex = 14,
		Parent = avatar,
	})

	local image = create("ImageLabel", {
		Name = "Headshot",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "",
		ZIndex = 15,
		Parent = avatar,
	}, { corner() })
	image:GetPropertyChangedSignal("Image"):Connect(function()
		initial.Visible = image.Image == ""
	end)
	if type(entry.userId) == "number" and entry.userId > 0 then
		AvatarUtil.setThumbnail(image, entry.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	end

	-- Nama + tag, di sisi dalam kartu.
	local textInset = avatarSize - 4
	label({
		Name = "PlayerName",
		Text = entry.name or "???",
		TextXAlignment = onLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(onLeft and textInset or 18, 12),
		Size = UDim2.new(1, -(textInset + 18), 0, 44),
		ZIndex = 13,
		Parent = face,
		Children = { textStroke(GREEN_STROKE, 3) },
	})

	local tagTop, tagBottom, tagEdge = GOLD_TOP, GOLD_BOTTOM, GOLD_STROKE
	if not isLocal then
		tagTop, tagBottom, tagEdge = RED_TOP, RED_BOTTOM, RED_STROKE
	end
	local tag = create("Frame", {
		Name = "Tag",
		AnchorPoint = Vector2.new(onLeft and 0 or 1, 0),
		Position = UDim2.new(onLeft and 0 or 1, onLeft and textInset or -textInset, 0, 58),
		Size = UDim2.fromOffset(86, 26),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 13,
		Parent = face,
	}, { corner(), stroke(tagEdge, 2.5), gradient(tagTop, tagBottom) })
	label({
		Text = isLocal and "YOU" or "RIVAL",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.78),
		ZIndex = 14,
		Parent = tag,
		Children = { textStroke(tagEdge, 2) },
	})

	local card = { root = root, onLeft = onLeft, hiddenX = hiddenX }

	-- Masuk: geser dari luar layar, mantul, lalu avatar nge-pop.
	tween(root, 0.5, {
		Position = UDim2.new(onLeft and 0 or 1, onLeft and CARD_MARGIN + 16 or -(CARD_MARGIN + 16), 1 - MatchIntroConfig.LETTERBOX, 22),
	}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local avatarScale = create("UIScale", { Scale = 0.2, Parent = avatar })
	tween(avatarScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0.15)
	return card
end

local function removeNameCard(card)
	if not card or not card.root.Parent then
		return
	end
	tween(card.root, 0.3, {
		Position = UDim2.new(card.onLeft and 0 or 1, card.hiddenX, 1 - MatchIntroConfig.LETTERBOX, 22),
	}, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	Debris:AddItem(card.root, 0.35)
end

-- Pil emas "FIRST TO N WINS" di bawah bar atas.
local function makeRulesPill(winsNeeded)
	local root = create("Frame", {
		Name = "RulesPill",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, MatchIntroConfig.LETTERBOX, -14),
		Size = UDim2.fromOffset(250, 44),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 10,
		Parent = overlay,
	}, { corner(), stroke(GOLD_STROKE, 3.5), gradient(GOLD_TOP, GOLD_BOTTOM) })
	local scale = uiScale()
	scale.Parent = root
	local baseScale = scale.Scale
	scale.Scale = 0.01

	label({
		Text = string.format("FIRST TO %d WINS", winsNeeded or 2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.66),
		ZIndex = 11,
		Parent = root,
		Children = { textStroke(GOLD_STROKE, 2.5) },
	})

	tween(scale, 0.4, { Scale = baseScale }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0.2)
	return { root = root, scale = scale }
end

local function removeRulesPill(pill)
	if not pill or not pill.root.Parent then
		return
	end
	tween(pill.scale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	Debris:AddItem(pill.root, 0.25)
end

-- Badge bulat merah "VS" (di titik tengah stage).
local function makeVersusBadge()
	local size = 132
	local root = create("Frame", {
		Name = "Versus",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		Rotation = -20,
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = stage,
	})
	local scale = create("UIScale", { Scale = 0.01, Parent = root })

	create("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = RED_STROKE,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = root,
	}, { corner() })
	local face = create("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 7,
		Parent = root,
	}, { corner(), stroke(RED_STROKE, 5), gradient(RED_TOP, RED_BOTTOM) })
	create("Frame", {
		Name = "Gloss",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.6, 0.25),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		ZIndex = 8,
		Parent = face,
	}, { corner() })
	label({
		Text = "VS",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.74, 0.6),
		ZIndex = 9,
		Parent = face,
		Children = { textStroke(RED_STROKE, 5) },
	})

	tween(scale, 0.38, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(root, 0.6, { Rotation = -6 }, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
	return { root = root, scale = scale }
end

-- ── Kamera ──────────────────────────────────────────────────────

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function easeInOut(t)
	return 0.5 - math.cos(math.pi * t) * 0.5
end

local function easeOut(t)
	return 1 - (1 - t) ^ 3
end

local function getParts(entry)
	local character = entry and entry.character
	if typeof(character) ~= "Instance" or not character.Parent then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return root, character:FindFirstChild("Head") or root
end

-- Kamera jangan tembus dinding/properti arena: tarik maju kalau terhalang.
-- Part transparan (dinding pembatas tak terlihat) diabaikan.
local function unoccluded(focus, camPos, characters)
	local exclude = table.clone(characters)
	local offset = camPos - focus
	if offset.Magnitude < 0.05 then
		return camPos
	end
	for _ = 1, 4 do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
		params.IgnoreWater = true
		local result = Workspace:Raycast(focus, offset, params)
		if not result then
			return camPos
		end
		local part = result.Instance
		if part:IsA("BasePart") and part.Transparency >= 0.8 then
			table.insert(exclude, part)
		else
			return result.Position - offset.Unit * 0.6
		end
	end
	return camPos
end

-- Konteks per frame (posisi bisa berubah sedikit karena animasi "start").
local function buildContext(data)
	local rootA, headA = getParts(data.players[1])
	local rootB, headB = getParts(data.players[2])
	if not rootA or not rootB then
		return nil
	end

	local axis = flat(rootB.Position - rootA.Position)
	local dist = axis.Magnitude
	if dist < 0.1 then
		return nil
	end
	axis = axis.Unit

	-- Sisi kamera gameplay LOKAL (CameraController mode Side): kanan dari
	-- arah diri -> lawan.
	local selfToOther = (data.localIndex == 2) and -axis or axis
	local side = Vector3.new(-selfToOther.Z, 0, selfToOther.X)

	local focusHeight = Vector3.new(0, LOCK.FOCUS_HEIGHT or 0, 0)
	return {
		roots = { rootA, rootB },
		heads = { headA, headB },
		characters = { rootA.Parent, rootB.Parent },
		mid = (rootA.Position + rootB.Position) / 2,
		lockMid = (rootA.Position + focusHeight):Lerp(rootB.Position + focusHeight, 0.5),
		dist = dist,
		side = side,
	}
end

local SHOT_CAMERA = {}

-- Wide-medium yang cukup dekat supaya kedua pemain naik ke log terbaca
-- jelas, mengitari pelan sambil sedikit mendekat & turun.
function SHOT_CAMERA.establish(t, ctx)
	local e = easeInOut(t)
	local radius = math.max(ctx.dist * 1.15, 12) * (1.15 - 0.15 * e)
	local angle = math.rad(-45 + 30 * e)
	local dir = CFrame.Angles(0, angle, 0):VectorToWorldSpace(ctx.side)
	local focus = ctx.mid + UP * 1.2
	local camPos = focus + dir * radius + UP * radius * (0.45 - 0.15 * e)
	return camPos, focus, MatchIntroConfig.FOV.establish
end

-- Close-up wajah dari depan-samping (sisi kamera gameplay), push-in pelan.
local function closeUp(index, t, ctx)
	local root, head = ctx.roots[index], ctx.heads[index]
	local otherRoot = ctx.roots[index == 1 and 2 or 1]

	local fwd = flat(otherRoot.Position - root.Position)
	fwd = fwd.Magnitude > 0.01 and fwd.Unit or flat(root.CFrame.LookVector).Unit
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local sideSign = right:Dot(ctx.side) >= 0 and 1 or -1

	local d = math.clamp(ctx.dist * 0.42, 3.2, 6)
	local e = easeOut(t)
	local focus = head.Position - UP * 0.35
	local camPos = focus
		+ fwd * d * (1.2 - 0.3 * e)
		+ right * sideSign * d * (0.9 - 0.25 * e)
		+ UP * (0.9 - 0.5 * e)
	return camPos, focus, MatchIntroConfig.FOV.closeup
end

function SHOT_CAMERA.player1(t, ctx)
	return closeUp(1, t, ctx)
end

function SHOT_CAMERA.player2(t, ctx)
	return closeUp(2, t, ctx)
end

-- Mulai dekat & rendah di sisi gameplay, mundur sampai PERSIS framing
-- kamera lock (posisi & FOV) -- jadi hand-off ke CameraController mulus.
function SHOT_CAMERA.versus(t, ctx)
	local e = easeInOut(t)
	local lockDistance = LOCK.SIDE_DISTANCE or 15
	local lockHeight = LOCK.SIDE_HEIGHT or 3
	local focus = ctx.lockMid
	local distance = lockDistance * (0.5 + 0.5 * e)
	local height = lockHeight * (0.35 + 0.65 * e)
	local camPos = focus + ctx.side * distance + UP * height
	local fov = MatchIntroConfig.FOV.versus + ((LOCK.FOV or MatchIntroConfig.FOV.versus) - MatchIntroConfig.FOV.versus) * e
	return camPos, focus, fov
end

-- ── Alur cutscene ──────────────────────────────────────────────

local cutscene = nil
local RENDER_NAME = "MatchIntroCutscene"

local function onShotStart(cs, shotId)
	if shotId == "establish" then
		setLetterbox(true)
		cs.rules = makeRulesPill(cs.data.winsNeeded)
		playSfx("round")
	elseif shotId == "player1" or shotId == "player2" then
		removeRulesPill(cs.rules)
		cs.rules = nil
		local index = shotId == "player1" and 1 or 2
		local isLocal = index == cs.data.localIndex
		-- Pemain lokal di kiri, lawan di kanan (sesuai kamera gameplay).
		-- Kalau pemain lokal gak ada di roster: slot 1 kiri, slot 2 kanan.
		local onLeft = isLocal or (cs.data.localIndex == nil and index == 1)
		cs.cards[index] = makeNameCard(cs.data.players[index], onLeft, isLocal)
		playSfx("tick", 0.9)
	elseif shotId == "versus" then
		cs.versus = makeVersusBadge()
		task.delay(0.08, function()
			if cutscene == cs then
				spawnFeathers(14)
				shake(6, 0.22)
			end
		end)
		playSfx("fight", 0.9)
	end
end

finishCutscene = function(instant)
	local cs = cutscene
	if not cs then
		return
	end
	cutscene = nil
	RunService:UnbindFromRenderStep(RENDER_NAME)
	player:SetAttribute(CINEMATIC_ATTRIBUTE, nil)

	removeRulesPill(cs.rules)
	for _, card in pairs(cs.cards) do
		if instant then
			card.root:Destroy()
		else
			removeNameCard(card)
		end
	end
	if cs.versus then
		if instant then
			cs.versus.root:Destroy()
		else
			tween(cs.versus.scale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			Debris:AddItem(cs.versus.root, 0.3)
		end
	end
	setLetterbox(false)
end

local function playCutscene(data)
	if type(data) ~= "table" or type(data.players) ~= "table" or #data.players < 2 then
		return
	end
	finishCutscene(true)

	data.localIndex = nil
	for index, entry in ipairs(data.players) do
		if entry.userId == player.UserId then
			data.localIndex = index
		end
	end

	local cs = {
		data = data,
		startTime = os.clock(),
		currentShot = nil,
		cards = {},
		noiseSeed = math.random() * 100,
	}
	cutscene = cs
	lastCutsceneAt = os.clock()

	player:SetAttribute(CINEMATIC_ATTRIBUTE, true)
	-- Buka layar hitam dari "prepare" -- animasi naik ke log kedua pemain
	-- dimulai server tepat di awal fade ini.
	hideCover(MatchIntroConfig.FADE_IN or 0.5)

	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		if cutscene ~= cs then
			return
		end
		local elapsed = os.clock() - cs.startTime

		local shot, shotT
		local acc = 0
		for _, s in ipairs(MatchIntroConfig.SHOTS) do
			if elapsed < acc + s.duration then
				shot, shotT = s, (elapsed - acc) / s.duration
				break
			end
			acc += s.duration
		end
		if not shot then
			finishCutscene(false)
			return
		end

		if shot.id ~= cs.currentShot then
			cs.currentShot = shot.id
			onShotStart(cs, shot.id)
		end

		local ctx = buildContext(data)
		local shotFn = SHOT_CAMERA[shot.id]
		local camera = Workspace.CurrentCamera
		if not ctx or not shotFn or not camera then
			return
		end

		local camPos, focus, fov = shotFn(shotT, ctx)
		camPos = unoccluded(focus, camPos, ctx.characters)

		-- Goyangan "kamera tangan" yang sangat halus biar gak kaku.
		local n = elapsed * 0.6
		local handheld = CFrame.Angles(
			math.noise(n, cs.noiseSeed, 0) * 0.012,
			math.noise(n, cs.noiseSeed, 1) * 0.012,
			0
		)
		-- Shot versus berakhir tepat di framing gameplay -- matikan goyangannya
		-- pelan-pelan supaya hand-off-nya gak "nyentak".
		if shot.id == "versus" then
			handheld = CFrame.new():Lerp(handheld, 1 - shotT)
		end

		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(camPos, focus) * handheld
		camera.FieldOfView = fov
	end)
end

task.spawn(function()
	local matchIntroEvent = remotes:WaitForChild("MatchIntroEvent", 60)
	if matchIntroEvent then
		matchIntroEvent.OnClientEvent:Connect(function(phase, data)
			if phase == "prepare" then
				-- Match baru mulai: gelapkan layar sebelum teleport ke log.
				showCover(0.25, MatchIntroConfig.PREPARE_TIMEOUT or 8)
			elseif phase == "play" then
				playCutscene(data)
			end
		end)
	end
end)

-- Match batal/selesai di tengah cutscene -> kembalikan kamera.
task.spawn(function()
	local matchLockEvent = remotes:WaitForChild("MatchLockEvent", 60)
	if matchLockEvent then
		matchLockEvent.OnClientEvent:Connect(function(locked)
			if locked ~= true then
				finishCutscene(true)
				hideCover(0.3)
			end
		end)
	end
end)

-- ================================================================
-- INTERUPSI / RESET
-- ================================================================
local function clearAll()
	finishCutscene(true)
	hideCover(0.3)
	popOut(active.banner, true, "banner")
	popOut(active.digit, true, "digit")
	popOut(active.fight, true, "fight")
	clearParticles()
end

-- ================================================================
-- EVENT
-- ================================================================
ArenaAnnouncementEvent.OnClientEvent:Connect(function(message, duration)
	if type(message) ~= "string" then
		return
	end

	local roundNumber = message:match("^ROUND (%d+)$")
	if roundNumber then
		showRoundBanner(tonumber(roundNumber), duration)
		return
	end

	local digit = message:match("^(%d)$")
	if digit then
		showDigit(tonumber(digit))
		return
	end

	if message == "FIGHT!" then
		showFight(duration)
		return
	end

	-- Pesan lain (match batal, AFK, pemenang ronde) -> bersihkan intro yang
	-- mungkin masih nyangkut; ArenaUIController yang menampilkan pesannya.
	clearAll()
end)

print("[MatchIntroClient] Berhasil diinisialisasi")
