-- @ScriptType: LocalScript
--[[
    Nama File  : KnockoutClient
    Layer      : Client (UI / Kamera)
    Deskripsi  : Sinematik KO di akhir ronde (KnockoutEvent dari
                 ArenaService.playKnockout). Timeline di KnockoutConfig.

                 ROUND ("knock-off", ~3.5 dtk):
                   ancang-ancang slow-mo dari balik bahu pemenang -> IMPACT
                   (hitstop, flash, goyang, kepulan + bulu bantal 3D) ->
                   yang kalah terdorong & jatuh dari log dalam slow-mo,
                   kamera mengikuti -> fade hitam menutupi reset ronde,
                   dibuka lagi begitu "ROUND N" datang.

                 FINAL ("execute", ~6 dtk):
                   waktu membeku + dunia memudar + stempel "FINAL BLOW!" di
                   close-up pemenang -> kamera mengitari selama ancang-ancang
                   super lambat -> IMPACT FRAME hitam-putih -> terbang
                   slow-mo panjang dengan banyak bulu -> hero shot pemenang
                   dari bawah, ditahan sampai layar hasil match muncul.

                 Slow-mo: tiap client hanya mengatur kecepatan animasi
                 KARAKTERNYA SENDIRI (pemilik animator -> otomatis
                 ke-replicate ke semua orang); animasi bot diatur server.
                 Dorongan & lompatan yang kalah dihitung lokal di tiap client
                 (root yang kalah di-anchor, jadi gak ada fisika yang rebutan;
                 posisinya dikembalikan server saat teleport ronde/lobby).

    Dependensi : - ReplicatedStorage > Remotes > KnockoutEvent
                 - ReplicatedStorage > Remotes > ArenaAnnouncementEvent
                 - ReplicatedStorage > Remotes > MatchLockEvent
                 - ReplicatedStorage > Configs > KnockoutConfig, CameraConfig,
                   SoundConfig
                 - CameraController (atribut "CinematicCamera")
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Configs = ReplicatedStorage:WaitForChild("Configs")
local KnockoutConfig = require(Configs:WaitForChild("KnockoutConfig"))
local SoundConfig = require(Configs:WaitForChild("SoundConfig"))
local AnimationConfig = require(Configs:WaitForChild("AnimationConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local CINEMATIC_ATTRIBUTE = "CinematicCamera"
local RENDER_NAME = "KnockoutCinematic"
local UP = Vector3.new(0, 1, 0)
local LETTERBOX = 0.1
local COVER_FAILSAFE = 10

-- ================================================================
-- PALET (sama dengan UI Pillow Fight lainnya)
-- ================================================================
local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)
local RED_TOP = Color3.fromRGB(245, 95, 80)
local RED_BOTTOM = Color3.fromRGB(205, 45, 38)
local RED_STROKE = Color3.fromRGB(110, 20, 15)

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

local function tween(inst, duration, props, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function easeInOut(t)
	t = math.clamp(t, 0, 1)
	return 0.5 - math.cos(math.pi * t) * 0.5
end

local function easeOut(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function getRoot(character)
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function getHead(character)
	return character and (character:FindFirstChild("Head") or getRoot(character))
end

local function getTorso(character)
	return character
		and (character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso") or getRoot(character))
end

local function getAnimator(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid and humanoid:FindFirstChildOfClass("Animator")
end

-- ================================================================
-- SUARA
-- ================================================================
local soundFolder = create("Folder", { Name = "KnockoutSounds", Parent = playerGui })
local knockoutSounds = SoundConfig.KNOCKOUT_SOUNDS or {}
local combatSounds = SoundConfig.COMBAT_SOUNDS or {}

local function firstId(value)
	if type(value) == "table" then
		return value[1]
	end
	return value
end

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

local function playSound(id, volume, pitch)
	local soundId = resolveSoundId(id)
	if not soundId then
		return
	end
	local sound = create("Sound", {
		SoundId = soundId,
		Volume = volume or 1,
		PlaybackSpeed = pitch or 1,
		Parent = soundFolder,
	})
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(8, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local function swingSoundId()
	local custom = firstId(knockoutSounds.swing)
	if custom and custom ~= "" then
		return custom
	end
	return firstId(combatSounds.heavy_swing)
end

local function impactSoundId()
	local custom = firstId(knockoutSounds.impact)
	if custom and custom ~= "" then
		return custom
	end
	return firstId(combatSounds.heavy_impact)
end

-- ================================================================
-- GUI
-- ================================================================
local existing = playerGui:FindFirstChild("KnockoutGui")
if existing then
	existing:Destroy()
end

local screenGui = create("ScreenGui", {
	Name = "KnockoutGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	-- Di atas KOTextGui (15) supaya fade hitam ikut menutupi teks KO.
	DisplayOrder = 16,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})
-- Tutupi SELURUH layar fisik, termasuk area notch & strip home indicator di
-- mobile. Default-nya ScreenGui cuma menutupi "safe area", jadi bar
-- letterbox setinggi 10% berhenti sebelum tepi layar. Semua isi GUI ini
-- full-layar atau di tengah, jadi aman gak kena notch.
pcall(function()
	screenGui.ScreenInsets = Enum.ScreenInsets.None
end)

local function makeBar(isTop)
	return create("Frame", {
		Name = isTop and "LetterboxTop" or "LetterboxBottom",
		AnchorPoint = Vector2.new(0, isTop and 1 or 0),
		Position = UDim2.fromScale(0, isTop and 0 or 1),
		Size = UDim2.fromScale(1, LETTERBOX),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = screenGui,
	})
end

local barTop = makeBar(true)
local barBottom = makeBar(false)

local function setLetterbox(show, time)
	time = time or (show and 0.35 or 0.45)
	tween(barTop, time, { AnchorPoint = Vector2.new(0, show and 0 or 1) }, Enum.EasingStyle.Quart)
	tween(barBottom, time, { AnchorPoint = Vector2.new(0, show and 1 or 0) }, Enum.EasingStyle.Quart)
end

local flash = create("Frame", {
	Name = "Flash",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 50,
	Parent = screenGui,
})

local cover = create("Frame", {
	Name = "Cover",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 100,
	Parent = screenGui,
})
local coverToken = 0

local function hideCover(time)
	coverToken += 1
	tween(cover, time or 0.4, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

local function showCover(time)
	coverToken += 1
	local token = coverToken
	tween(cover, time or 0.35, { BackgroundTransparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(COVER_FAILSAFE, function()
		if token == coverToken then
			hideCover(0.4)
		end
	end)
end

local function doFlash(peak, fadeTime)
	flash.BackgroundTransparency = peak
	tween(flash, fadeTime, { BackgroundTransparency = 1 })
end

local function uiScale()
	local camera = Workspace.CurrentCamera
	local height = camera and camera.ViewportSize.Y or 720
	return create("UIScale", { Scale = math.clamp(height / 720, 0.55, 1.6) })
end

-- Stempel "FINAL BLOW!" (gaya teks FIGHT!: isi gradient, outline tebal,
-- bayangan offset).
local function showStamp(text)
	-- Dua lapis frame karena satu objek cuma boleh punya satu UIScale:
	-- holder = skala layar, root = skala animasi pop.
	local holder = create("Frame", {
		Name = "StampHolder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(560, 130),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = screenGui,
	})
	uiScale().Parent = holder

	local root = create("Frame", {
		Name = "Stamp",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Rotation = -14,
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = holder,
	})
	local popScale = create("UIScale", { Scale = 0.01, Parent = root })

	create("TextLabel", {
		Name = "Shadow",
		Text = text,
		Font = FONT,
		TextScaled = true,
		TextColor3 = RED_STROKE,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 9),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = root,
	}, {
		create("UIStroke", {
			Color = RED_STROKE,
			Thickness = 8,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			LineJoinMode = Enum.LineJoinMode.Round,
		}),
	})
	create("TextLabel", {
		Name = "Text",
		Text = text,
		Font = FONT,
		TextScaled = true,
		TextColor3 = WHITE,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 21,
		Parent = root,
	}, {
		create("UIGradient", { Color = ColorSequence.new(RED_TOP, RED_BOTTOM), Rotation = 90 }),
		create("UIStroke", {
			Color = RED_STROKE,
			Thickness = 8,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			LineJoinMode = Enum.LineJoinMode.Round,
		}),
	})

	tween(popScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(root, 0.6, { Rotation = -5 }, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)

	return {
		remove = function()
			tween(popScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.delay(0.25, function()
				holder:Destroy()
			end)
		end,
		destroy = function()
			holder:Destroy()
		end,
	}
end

-- ================================================================
-- COLOR GRADE (lokal, di Lighting client)
-- ================================================================
local grade = Lighting:FindFirstChild("KnockoutGrade")
if not grade then
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "KnockoutGrade"
	grade.Parent = Lighting
end
grade.Brightness = 0
grade.Contrast = 0
grade.Saturation = 0
grade.TintColor = WHITE
grade.Enabled = true

local function setGrade(props, time)
	if time and time > 0 then
		tween(grade, time, props)
	else
		for key, value in pairs(props) do
			grade[key] = value
		end
	end
end

local GRADE_NEUTRAL = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = WHITE }

-- ================================================================
-- PARTIKEL 3D: bulu bantal & kepulan (disimulasikan dengan waktu sinematik,
-- jadi ikut melambat saat slow-mo)
-- ================================================================
local particles = {}
local fxTimeScale = 1 -- dipakai partikel; 1 saat gak ada sinematik

local function particleParent()
	return Workspace.CurrentCamera or Workspace
end

local function spawnFeathers(origin, awayDir, count)
	for _ = 1, count do
		local part = create("Part", {
			Name = "Feather",
			Size = Vector3.new(0.24, 0.05, 0.8),
			Color = WHITE,
			Material = Enum.Material.SmoothPlastic,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			CFrame = CFrame.new(origin),
			Parent = particleParent(),
		})

		local random = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1)
		if random.Magnitude < 0.01 then
			random = UP
		end
		local velocity = awayDir * (4 + math.random() * 9) + random.Unit * (3 + math.random() * 7) + UP * (4 + math.random() * 8)

		table.insert(particles, {
			kind = "feather",
			part = part,
			position = origin,
			velocity = velocity,
			rotation = CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28),
			spinAxis = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1).Unit,
			spin = 4 + math.random() * 8,
			swayPhase = math.random() * 6.28,
			age = 0,
			life = 2.6 + math.random() * 1.6,
		})
	end
end

local function spawnPuff(origin, count, radius, sizeMax)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + math.random() * 0.6
		local dir = Vector3.new(math.cos(angle), (math.random() - 0.3) * 0.8, math.sin(angle))
		local part = create("Part", {
			Name = "Puff",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.6,
			Color = WHITE,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.15,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			CFrame = CFrame.new(origin),
			Parent = particleParent(),
		})
		table.insert(particles, {
			kind = "puff",
			part = part,
			origin = origin,
			dir = dir.Unit,
			radius = radius * (0.7 + math.random() * 0.6),
			size = sizeMax * (0.6 + math.random() * 0.5),
			age = 0,
			life = 0.55 + math.random() * 0.25,
		})
	end
end

RunService.RenderStepped:Connect(function(dt)
	if #particles == 0 then
		return
	end
	local sdt = math.min(dt, 1 / 20) * fxTimeScale
	for i = #particles, 1, -1 do
		local p = particles[i]
		p.age += sdt
		if p.age >= p.life or not p.part.Parent then
			p.part:Destroy()
			table.remove(particles, i)
		elseif p.kind == "feather" then
			-- Cepat melambat (drag), lalu melayang turun bergoyang.
			p.velocity = p.velocity * math.exp(-2.6 * sdt) + Vector3.new(0, -7, 0) * sdt
			local sway = Vector3.new(math.sin(p.age * 3 + p.swayPhase), 0, math.cos(p.age * 2.4 + p.swayPhase)) * 1.4
			p.position += (p.velocity + sway) * sdt
			p.rotation = p.rotation * CFrame.fromAxisAngle(p.spinAxis, p.spin * sdt)
			p.spin *= math.exp(-0.8 * sdt)
			p.part.CFrame = CFrame.new(p.position) * p.rotation
			local fadeStart = p.life * 0.65
			if p.age > fadeStart then
				p.part.Transparency = (p.age - fadeStart) / (p.life - fadeStart)
			end
		else
			local a = p.age / p.life
			local grow = easeOut(a)
			p.part.Size = Vector3.one * (0.6 + p.size * grow)
			p.part.CFrame = CFrame.new(p.origin + p.dir * p.radius * grow)
			p.part.Transparency = 0.15 + 0.85 * (a * a)
		end
	end
end)

-- ================================================================
-- SLOW-MO KARAKTER SENDIRI
-- ================================================================
-- Hanya animator milik karakter lokal (pemiliknya yang berhak; perubahan
-- kecepatannya ke-replicate ke semua client). Speed asli tiap track
-- dicatat saat ia mulai main supaya skala gak bertumpuk.
local ownBase = setmetatable({}, { __mode = "k" })
local ownScale = 1
local ownConnection = nil

-- Animasi kalah gak pernah ikut slow-mo: SFX jatuh dari log + cebur air
-- (SoundController) diputar kecepatan normal dan disinkronkan ke animasi
-- default-nya.
local LOSE_IDS = {}
if type(AnimationConfig.COMBAT_ANIMATIONS.fall) == "string" then
	LOSE_IDS[AnimationConfig.COMBAT_ANIMATIONS.fall] = true
end
if type(AnimationConfig.DEFEAT_ANIMATION) == "string" then
	LOSE_IDS[AnimationConfig.DEFEAT_ANIMATION] = true
end

local function applyOwnTrack(track)
	if track.Animation and LOSE_IDS[track.Animation.AnimationId] then
		return
	end
	local base = ownBase[track] or 1
	pcall(function()
		track:AdjustSpeed(base * ownScale)
	end)
end

local function setOwnTimeScale(scale)
	ownScale = scale
	local animator = getAnimator(player.Character)
	if not animator then
		return
	end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if ownBase[track] == nil then
			ownBase[track] = track.Speed
		end
		applyOwnTrack(track)
	end
end

local function beginOwnScaling()
	if ownConnection then
		ownConnection:Disconnect()
	end
	local animator = getAnimator(player.Character)
	if not animator then
		return
	end
	ownConnection = animator.AnimationPlayed:Connect(function(track)
		-- Play() baru -> speed-nya speed asli dari AnimationController.
		ownBase[track] = track.Speed
		applyOwnTrack(track)
	end)
end

local function endOwnScaling()
	if ownConnection then
		ownConnection:Disconnect()
		ownConnection = nil
	end
	setOwnTimeScale(1)
	table.clear(ownBase)
end

-- Track ayunan finisher di karakter sendiri (finisher khusus atau heavy).
local SWING_IDS = {}
do
	if AnimationConfig.FINISHER_ANIMATION and AnimationConfig.FINISHER_ANIMATION ~= "" then
		SWING_IDS[AnimationConfig.FINISHER_ANIMATION] = true
	end
	local heavy = AnimationConfig.COMBAT_ANIMATIONS and AnimationConfig.COMBAT_ANIMATIONS.heavy
	if type(heavy) == "string" then
		SWING_IDS[heavy] = true
	end
end

local function findOwnSwingTrack()
	local animator = getAnimator(player.Character)
	if not animator then
		return nil
	end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if track.Animation and SWING_IDS[track.Animation.AnimationId] then
			return track
		end
	end
	return nil
end

-- Posisi animasi ayunan yang SEHARUSNYA pada detik nyata t (sebelum impact).
local function expectedSwingTime(session, t)
	local v = session.v
	local s = t - (v.INTRO_TIME or 0)
	if s <= 0 then
		return 0
	end
	local windup = KnockoutConfig.getWindupDuration(session.variant)
	if s < windup then
		return s * v.WINDUP_TIME_SCALE
	end
	local strike = math.min(KnockoutConfig.STRIKE_ANIM_TIME, KnockoutConfig.IMPACT_ANIM_TIME)
	return math.min(
		strike + (s - windup) * (v.PRE_IMPACT_SCALE or v.WINDUP_TIME_SCALE),
		KnockoutConfig.IMPACT_ANIM_TIME
	)
end

-- ================================================================
-- KAMERA
-- ================================================================
local function unoccluded(focus, camPos, exclude)
	local offset = camPos - focus
	if offset.Magnitude < 0.05 then
		return camPos
	end
	-- (Partikel CanQuery = false, jadi gak perlu dikecualikan.)
	local ignore = table.clone(exclude)
	for _ = 1, 4 do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = ignore
		params.IgnoreWater = true
		local result = Workspace:Raycast(focus, offset, params)
		if not result then
			return camPos
		end
		if result.Instance:IsA("BasePart") and result.Instance.Transparency >= 0.8 then
			table.insert(ignore, result.Instance)
		else
			return result.Position - offset.Unit * 0.6
		end
	end
	return camPos
end

-- ================================================================
-- SINEMATIK
-- ================================================================
local ko = nil -- sesi aktif

local function timeScaleAt(session, t)
	local v = session.v
	if t < (v.INTRO_TIME or 0) then
		return v.INTRO_TIME_SCALE or v.WINDUP_TIME_SCALE
	end
	if t < session.strikeAt then
		return v.WINDUP_TIME_SCALE
	end
	if t < session.impactAt then
		-- Bantingan: paling lambat pas bantal datang.
		return v.PRE_IMPACT_SCALE or v.WINDUP_TIME_SCALE
	end
	local s = t - session.impactAt
	if s < v.HITSTOP then
		return 0.03
	end
	s -= v.HITSTOP
	if s < v.SLOWMO_TIME then
		local a = s / v.SLOWMO_TIME
		return v.SLOWMO_SCALE + (1 - v.SLOWMO_SCALE) * a * a
	end
	return 1
end

local function releaseCamera(session)
	if session.cameraReleased then
		return
	end
	session.cameraReleased = true
	RunService:UnbindFromRenderStep(RENDER_NAME)
	player:SetAttribute(CINEMATIC_ATTRIBUTE, nil)
end

local function finish(session, instant)
	if ko ~= session then
		return
	end
	ko = nil
	releaseCamera(session)
	endOwnScaling()
	fxTimeScale = 1
	setGrade(GRADE_NEUTRAL, instant and 0 or 0.5)
	setLetterbox(false)
	if session.stamp then
		session.stamp.destroy()
		session.stamp = nil
	end
	if session.battleUI and session.restoreBattleUI then
		session.battleUI.Enabled = session.battleUIWasEnabled
	end
end

-- Momen impact (dipanggil sekali per sesi dari loop render).
local function onImpact(session, ctx)
	local v = session.v
	local isFinal = session.variant == "FINAL"

	if session.stamp then
		session.stamp.remove()
		session.stamp = nil
	end

	-- Pastikan pose ayunan PAS di titik kena (hanya di karakter sendiri --
	-- pemiliknya; ke-replicate ke yang lain).
	if session.isWinner then
		local swing = findOwnSwingTrack()
		if swing then
			pcall(function()
				swing.TimePosition = KnockoutConfig.IMPACT_ANIM_TIME
			end)
		end
	end

	-- Efek. (Yang kalah gak digeser sama sekali -- animasi jatuh default-nya
	-- yang membawa dia dari log ke air, sinkron dengan SFX-nya.)
	local hitPoint = ctx.loserHead and ctx.loserHead.Position
		or (ctx.loserRoot and ctx.loserRoot.Position)
		or ctx.mid
	spawnPuff(hitPoint - ctx.axis * 0.6, isFinal and 9 or 6, isFinal and 2.6 or 1.8, isFinal and 3.2 or 2.2)
	spawnFeathers(hitPoint, ctx.axis, v.FEATHERS)
	doFlash(isFinal and 0 or 0.35, isFinal and 0.45 or 0.25)
	playSound(impactSoundId(), isFinal and 2 or 1.5, isFinal and 0.7 or 0.85)

	if isFinal then
		-- Impact frame: hitam-putih kontras tinggi selama hitstop.
		setGrade({ Saturation = -1, Contrast = 0.9, Brightness = 0.05 })
		task.delay(v.HITSTOP, function()
			if ko == session then
				setGrade({ Saturation = -0.35, Contrast = 0.15, Brightness = 0 }, 0.3)
			end
		end)
		session.shake = 1
	else
		setGrade({ Saturation = -0.5, Contrast = 0.35 })
		task.delay(v.HITSTOP, function()
			if ko == session then
				setGrade(GRADE_NEUTRAL, 0.35)
			end
		end)
		session.shake = 0.6
	end
end

-- Kamera per shot. t = detik nyata sejak sinematik mulai.
local function computeShot(session, ctx, t)
	local v = session.v
	local isFinal = session.variant == "FINAL"
	local axis, side = ctx.axis, ctx.side
	local wHead, lHead = session.wHead0, session.lHead0
	local impact = session.impactAt

	if isFinal and t < (v.INTRO_TIME or 0) then
		-- Close-up depan pemenang, waktu membeku.
		local e = easeOut(t / v.INTRO_TIME)
		local camPos = wHead + axis * (3.2 - 0.6 * e) + side * 1.3 + UP * 0.1
		return camPos, wHead + UP * 0.05, 40
	end

	if t < impact then
		if isFinal then
			-- Mengitari pemenang dari depan-samping ke belakang-samping, rendah.
			local a = easeInOut((t - v.INTRO_TIME) / (impact - v.INTRO_TIME))
			local theta = math.rad(70 + 85 * a)
			local dir = axis * math.cos(theta) + side * math.sin(theta)
			local camPos = wHead + dir * 5.5 + UP * (-0.7 + 0.9 * a)
			local focus = wHead:Lerp(lHead, 0.3 + 0.35 * a)
			return camPos, focus, 55 - 8 * a
		end
		-- Dari balik bahu pemenang, push-in pelan ke arah yang kalah.
		local e = easeInOut(t / impact)
		local camPos = wHead - axis * (3.2 - 0.6 * e) + side * (2.4 - 0.4 * e) + UP * (1.0 - 0.2 * e)
		return camPos, lHead:Lerp(wHead, 0.15), 50 - 6 * e
	end

	local s = t - impact
	local followTime = isFinal and (v.HITSTOP + (v.FOLLOW_TIME or 3)) or (v.HITSTOP + v.HOLD_AFTER_IMPACT)
	if s < followTime then
		-- Mengikuti yang kalah sampai tercebur (animasi default membawanya
		-- turun ~6 stud dari log). Kamera ikut turun setengah jalan supaya
		-- gak menukik tajam; FOV "punch" sesaat setelah impact.
		local a = easeOut(s / followTime)
		local target = ctx.loserTorso and ctx.loserTorso.Position or lHead
		session.followFocus = session.followFocus and session.followFocus:Lerp(target, 0.15) or target
		local anchor = lHead:Lerp(session.followFocus + UP * 1.5, 0.55 * a)
		local distance = isFinal and (5.5 + 4 * a) or (6.5 + 3.5 * a)
		local camPos = anchor + side * distance + axis * (-1.5 + 3 * a) + UP * ((isFinal and -0.3 or 0.6) + 1.4 * a)
		local fov = 50 + 14 * math.exp(-s * 7)
		return camPos, session.followFocus, fov
	end
	local heroAt = followTime

	-- FINAL: hero shot pemenang dari bawah, push-in pelan.
	local h = easeOut((s - heroAt) / 2.5)
	local camPos = wHead + axis * (4.4 - 0.8 * h) + side * 2.2 - UP * 1.6
	return camPos, wHead + UP * 0.25, 46
end

local function buildContext(session)
	local data = session.data
	local winnerChar = data.winner and data.winner.character
	local loserChar = data.loser and data.loser.character
	local winnerRoot = getRoot(winnerChar)
	local loserRoot = getRoot(loserChar)
	if not winnerRoot or not loserRoot then
		return nil
	end
	return {
		winnerRoot = winnerRoot,
		loserRoot = loserRoot,
		winnerHead = getHead(winnerChar),
		loserHead = getHead(loserChar),
		loserTorso = getTorso(loserChar),
		characters = { winnerChar, loserChar },
		axis = session.axis,
		side = session.side,
		mid = (winnerRoot.Position + loserRoot.Position) / 2,
	}
end

local function play(data)
	if type(data) ~= "table" or type(data.winner) ~= "table" or type(data.loser) ~= "table" then
		return
	end
	local v = KnockoutConfig[data.variant]
	if not v then
		return
	end
	if ko then
		finish(ko, true)
	end

	local winnerChar = data.winner.character
	local loserChar = data.loser.character
	local winnerRoot, loserRoot = getRoot(winnerChar), getRoot(loserChar)
	if not winnerRoot or not loserRoot then
		return
	end

	local axis = flat(loserRoot.Position - winnerRoot.Position)
	axis = axis.Magnitude > 0.01 and axis.Unit or flat(winnerRoot.CFrame.LookVector).Unit
	local side = Vector3.new(-axis.Z, 0, axis.X)
	-- Tetap di sisi kamera gameplay sekarang (gak "lompat" melewati garis).
	local camera = Workspace.CurrentCamera
	local mid = (winnerRoot.Position + loserRoot.Position) / 2
	if camera and (camera.CFrame.Position - mid):Dot(side) < 0 then
		side = -side
	end

	local session = {
		data = data,
		variant = data.variant,
		v = v,
		startClock = os.clock(),
		impactAt = KnockoutConfig.getImpactTime(data.variant),
		strikeAt = (v.INTRO_TIME or 0) + KnockoutConfig.getWindupDuration(data.variant),
		totalTime = KnockoutConfig.getTotalTime(data.variant),
		simTime = 0,
		axis = axis,
		side = side,
		wHead0 = getHead(winnerChar).Position,
		lHead0 = getHead(loserChar).Position,
		isWinner = data.winner.userId == player.UserId,
		isLoser = data.loser.userId == player.UserId,
		shake = 0,
		noiseSeed = math.random() * 100,
	}
	ko = session

	-- HUD pertarungan disembunyikan selama sinematik.
	local battleUI = playerGui:FindFirstChild("BattleUI")
	if battleUI and battleUI:IsA("ScreenGui") then
		session.battleUI = battleUI
		session.battleUIWasEnabled = battleUI.Enabled
		session.restoreBattleUI = data.variant == "ROUND"
		battleUI.Enabled = false
	end

	beginOwnScaling()
	setOwnTimeScale(timeScaleAt(session, 0))
	setLetterbox(true)

	if data.variant == "FINAL" then
		setGrade({ Saturation = -0.55, Contrast = 0.2 }, 0.25)
		task.delay(0.08, function()
			if ko == session then
				session.stamp = showStamp("FINAL BLOW!")
				playSound(firstId(knockoutSounds.final_sting), 1.2, 1)
			end
		end)
	end

	-- Suara whoosh pas bantingan mulai (bukan pas ancang-ancang),
	-- dipelankan supaya kerasa slow-mo.
	task.delay(session.strikeAt, function()
		if ko == session then
			playSound(swingSoundId(), 1.3, data.variant == "FINAL" and 0.6 or 0.75)
		end
	end)

	player:SetAttribute(CINEMATIC_ATTRIBUTE, true)
	local lastClock = os.clock()

	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		if ko ~= session or session.cameraReleased then
			return
		end
		local now = os.clock()
		local dt = math.min(now - lastClock, 1 / 15)
		lastClock = now
		local t = now - session.startClock

		-- Waktu sinematik (slow-mo) untuk animasi sendiri, partikel, dorongan.
		local scale = timeScaleAt(session, t)
		if math.abs(scale - ownScale) > 0.005 then
			setOwnTimeScale(scale)
		end
		fxTimeScale = scale
		session.simTime += dt * scale

		local ctx = buildContext(session)
		if not ctx then
			return
		end

		-- Pemenang (di client-nya sendiri): kunci ayunan ke timeline. Kalau
		-- event ayunan telat sampai / frame tersendat, posisi animasinya
		-- dikoreksi supaya bantal pas kena di detik impact.
		if session.isWinner and not session.impacted and t >= (session.v.INTRO_TIME or 0) then
			local swing = findOwnSwingTrack()
			if swing then
				local expected = expectedSwingTime(session, t)
				if math.abs(swing.TimePosition - expected) > 0.05 then
					pcall(function()
						swing.TimePosition = expected
					end)
				end
			end
		end

		if not session.impacted and t >= session.impactAt then
			session.impacted = true
			onImpact(session, ctx)
		end

		-- Kamera.
		local camPos, focus, fov = computeShot(session, ctx, t)
		camPos = unoccluded(focus, camPos, ctx.characters)

		local n = t * 0.7
		local cf = CFrame.lookAt(camPos, focus)
			* CFrame.Angles(math.noise(n, session.noiseSeed, 0) * 0.01, math.noise(n, session.noiseSeed, 1) * 0.01, 0)
		if session.shake > 0.001 then
			local amp = session.shake
			local k = now * 40
			cf = cf
				* CFrame.new(math.noise(k, 1, session.noiseSeed) * amp * 0.5, math.noise(k, 2, session.noiseSeed) * amp * 0.5, 0)
				* CFrame.Angles(0, 0, math.noise(k, 3, session.noiseSeed) * amp * 0.06)
			session.shake *= math.exp(-6 * dt)
		end

		local cam = Workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = cf
			cam.FieldOfView = fov
		end

		-- Akhir sinematik.
		if t >= session.totalTime and not session.ending then
			session.ending = true
			if session.variant == "ROUND" then
				-- Fade hitam sudah dimulai (lihat bawah); lepas kamera di
				-- balik layar hitam, buka lagi saat "ROUND N".
				task.delay(0.05, function()
					finish(session, false)
				end)
			else
				-- FINAL: tahan hero shot sampai layar hasil muncul.
				local waited = 0
				task.spawn(function()
					while ko == session and waited < 6 and player:GetAttribute("ResultScreenOpen") ~= true do
						waited += task.wait(0.1)
					end
					finish(session, false)
				end)
			end
		end

		if session.variant == "ROUND" and not session.fading and t >= session.totalTime - (session.v.FADE_OUT or 0) then
			session.fading = true
			showCover(session.v.FADE_OUT)
		end
	end)
end

-- ================================================================
-- EVENT
-- ================================================================
task.spawn(function()
	local knockoutEvent = remotes:WaitForChild("KnockoutEvent", 60)
	if knockoutEvent then
		knockoutEvent.OnClientEvent:Connect(play)
	end
end)

-- Ronde baru dimulai -> buka layar hitam.
task.spawn(function()
	local announcement = remotes:WaitForChild("ArenaAnnouncementEvent", 60)
	if announcement then
		announcement.OnClientEvent:Connect(function(message)
			if type(message) == "string" and message:match("^ROUND %d+$") then
				hideCover(0.45)
			end
		end)
	end
end)

-- Match selesai/batal -> bersihkan semuanya.
task.spawn(function()
	local matchLock = remotes:WaitForChild("MatchLockEvent", 60)
	if matchLock then
		matchLock.OnClientEvent:Connect(function(locked)
			if locked ~= true then
				if ko then
					finish(ko, true)
				end
				hideCover(0.3)
			end
		end)
	end
end)

player.CharacterAdded:Connect(function()
	if ko then
		finish(ko, true)
	end
	hideCover(0.2)
end)

print("[KnockoutClient] Berhasil diinisialisasi")
