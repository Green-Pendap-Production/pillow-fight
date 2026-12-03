-- @ScriptType: LocalScript
--[[
    Nama File  : LobbyEmoteClient
    Layer      : Client (UI + Animation)
    Deskripsi  : Tombol EMOTE di kanan layar, CUMA tampil di lobby. Klik
                 (atau tekan [G]) -> panel daftar emote terbuka; pilih emote
                 (klik, atau angka 1..N saat panel terbuka) untuk memutar
                 animasinya di karakter sendiri.

                 Animasi diputar di Animator karakter LOKAL -> Roblox otomatis
                 me-replicate ke semua pemain lain, jadi gak ada RemoteEvent.

                 Emote berhenti kalau:
                   - emote yang sama diklik lagi / emote lain dipilih
                   - pemain bergerak (kecuali emote dengan canWalk, mis.
                     Kazotsky yang boleh jalan pelan) atau lompat/jatuh
                   - pemain menyerang/dodge (PvP lobby) atau kena hit
                   - UI lobby disembunyikan (naik pad antrean, masuk match,
                     layar hasil) -- ikut attribute LobbyHudVisible yang diset
                     MatchUIVisibilityClient
                   - mati / respawn
                 Emote non-loop (Hmmph!) selesai sendiri setelah sekali main.
    Dependensi : - ReplicatedStorage > Configs > EmoteConfig
                 - ReplicatedStorage > Remotes > AttackResultEvent
                 - StarterPlayerScripts > Core > LocalAnimEvent
                 - attribute Player.LobbyHudVisible (MatchUIVisibilityClient)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local EmoteConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("EmoteConfig"))
local HudLayout = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("HudLayout"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local AttackResultEvent = remotes:WaitForChild("AttackResultEvent")
local LocalAnimEvent = script.Parent.Parent:WaitForChild("Core"):WaitForChild("LocalAnimEvent")

local LOBBY_ATTRIBUTE = "LobbyHudVisible"
-- WalkSpeed asli pemain selama emote jalan-pelan aktif (nil kalau tidak).
-- Dibaca TutorialPromptClient saat mengunci gerak.
local BASE_WALKSPEED_ATTRIBUTE = "EmoteBaseWalkSpeed"
local EMOTES = EmoteConfig.EMOTES

-- Aksi server (AttackResultEvent) yang bikin emote berhenti: kena hit/stun/
-- jatuh, atau masuk state match.
local STOP_ON_SERVER_ACTION = {
	lightHurt = true,
	heavyHurt = true,
	stun = true,
	fall = true,
	start = true,
	startFFYL = true,
	defeat = true,
}

local NUMBER_KEYS = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}

-- ================================================================
-- PALETTE (selaras dengan tombol hijau sidebar lobby)
-- ================================================================
local WHITE = Color3.new(1, 1, 1)
local FONT = Enum.Font.FredokaOne

local GREEN_TOP = Color3.fromRGB(125, 222, 78)
local GREEN_BOTTOM = Color3.fromRGB(62, 168, 40)
local GREEN_STROKE = Color3.fromRGB(28, 82, 22)
local GREEN_SHADOW = Color3.fromRGB(36, 104, 26)

local PANEL_TOP = Color3.fromRGB(78, 182, 52)
local PANEL_BOTTOM = Color3.fromRGB(48, 140, 34)

local ACTIVE_TOP = Color3.fromRGB(255, 225, 90)
local ACTIVE_BOTTOM = Color3.fromRGB(240, 165, 25)
local ACTIVE_STROKE = Color3.fromRGB(95, 50, 10)

local KEYCAP_BG = Color3.fromRGB(30, 34, 48)
local KEYCAP_STROKE = Color3.fromRGB(16, 18, 28)
local STOP_BG = Color3.fromRGB(215, 55, 45)

local BUTTON_SIZE = HudLayout.SIDE_BUTTON_SIZE
local PANEL_WIDTH = 236
local ROW_HEIGHT = 46

-- Tinggi panel daftar emote sebelum skala (padding + header + baris +
-- footer + jarak UIListLayout + stroke) -- dipakai buat ngepasin panel
-- supaya gak kepotong bawah layar di HP.
local PANEL_PAD_TOP = 8
local PANEL_PAD_BOTTOM = 10
local PANEL_HEADER_HEIGHT = 30
local PANEL_FOOTER_HEIGHT = 16
local PANEL_LIST_GAP = 6
local PANEL_HEIGHT = PANEL_PAD_TOP
	+ PANEL_HEADER_HEIGHT
	+ #EMOTES * ROW_HEIGHT
	+ PANEL_FOOTER_HEIGHT
	+ (#EMOTES + 1) * PANEL_LIST_GAP
	+ PANEL_PAD_BOTTOM
	+ 4
local PANEL_SCREEN_MARGIN = 8

-- ================================================================
-- UI HELPERS
-- ================================================================
local function addCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function addStroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function addTextStroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function addGradient(parent, topColor, bottomColor)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(topColor, bottomColor)
	g.Rotation = 90
	g.Parent = parent
	return g
end

local function makeLabel(parent, text, textSize, zIndex)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.Text = text
	label.TextColor3 = WHITE
	label.TextSize = textSize
	label.ZIndex = zIndex
	label.Parent = parent
	return label
end

local function makeKeycap(parent, text, zIndex)
	local cap = Instance.new("Frame")
	cap.Size = UDim2.fromOffset(22, 22)
	cap.BackgroundColor3 = KEYCAP_BG
	cap.BorderSizePixel = 0
	cap.ZIndex = zIndex
	cap.Parent = parent
	addCorner(cap, 6)
	addStroke(cap, KEYCAP_STROKE, 2)

	local label = makeLabel(cap, text, 13, zIndex + 1)
	label.Size = UDim2.fromScale(1, 1)
	label.TextColor3 = Color3.fromRGB(235, 240, 255)
	return cap
end

-- ================================================================
-- BUILD UI
-- ================================================================
local showKeycaps = UserInputService.KeyboardEnabled

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LobbyEmoteGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 5
screenGui.Enabled = false
screenGui.Parent = playerGui

-- Anchor di kanan, di bawah coin HUD. Posisi & skalanya dari HudLayout:
-- desktop -> kolom agak di atas tengah; HP -> sebaris dengan DAILY tepat di
-- bawah coin, biar gak nabrak tombol battle mobile (MobileBattleGui).
local anchor = Instance.new("Frame")
anchor.Name = "Anchor"
anchor.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
anchor.BackgroundTransparency = 1
anchor.Parent = screenGui

-- Skala responsif: layar pendek (HP landscape) -> tombol & panel mengecil.
local rootScale = Instance.new("UIScale")
rootScale.Parent = anchor

-- ---------- Tombol EMOTE ----------
local toggleShadow = Instance.new("Frame")
toggleShadow.Name = "Shadow"
toggleShadow.Position = UDim2.fromOffset(0, 5)
toggleShadow.Size = UDim2.fromScale(1, 1)
toggleShadow.BackgroundColor3 = GREEN_SHADOW
toggleShadow.BorderSizePixel = 0
toggleShadow.ZIndex = 4
toggleShadow.Parent = anchor
addCorner(toggleShadow, 18)

local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "EmoteButton"
toggleBtn.Size = UDim2.fromScale(1, 1)
toggleBtn.BackgroundColor3 = WHITE
toggleBtn.BorderSizePixel = 0
toggleBtn.Text = ""
toggleBtn.AutoButtonColor = false
toggleBtn.ZIndex = 5
toggleBtn.Parent = anchor
addCorner(toggleBtn, 18)
local toggleGradient = addGradient(toggleBtn, GREEN_TOP, GREEN_BOTTOM)
local toggleStroke = addStroke(toggleBtn, GREEN_STROKE, 3.5)

local toggleScale = Instance.new("UIScale")
toggleScale.Parent = toggleBtn

local toggleIcon = makeLabel(toggleBtn, "🕺", 36, 6)
toggleIcon.Size = UDim2.fromScale(1, 0.66)
toggleIcon.Position = UDim2.fromScale(0, 0.04)

local toggleText = makeLabel(toggleBtn, "EMOTE", 17, 6)
toggleText.AnchorPoint = Vector2.new(0.5, 1)
toggleText.Position = UDim2.new(0.5, 0, 1, -6)
toggleText.Size = UDim2.new(1, 0, 0, 20)
addTextStroke(toggleText, GREEN_STROKE, 2.5)

if showKeycaps then
	local hotkeyName = EmoteConfig.HOTKEY.Name
	local cap = makeKeycap(anchor, hotkeyName, 8)
	cap.AnchorPoint = Vector2.new(0.5, 0.5)
	cap.Position = UDim2.fromOffset(4, 4)
end

-- ---------- Panel daftar emote ----------
local panel = Instance.new("Frame")
panel.Name = "EmotePanel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.fromOffset(-14, 0)
panel.Size = UDim2.fromOffset(PANEL_WIDTH, 0)
panel.AutomaticSize = Enum.AutomaticSize.Y
panel.BackgroundColor3 = WHITE
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 10
panel.Parent = anchor
addCorner(panel, 16)
addGradient(panel, PANEL_TOP, PANEL_BOTTOM)
addStroke(panel, GREEN_STROKE, 4)

local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, PANEL_PAD_TOP)
padding.PaddingBottom = UDim.new(0, PANEL_PAD_BOTTOM)
padding.PaddingLeft = UDim.new(0, 10)
padding.PaddingRight = UDim.new(0, 10)
padding.Parent = panel

local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Vertical
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, PANEL_LIST_GAP)
list.Parent = panel

local header = makeLabel(panel, "EMOTES", 22, 11)
header.LayoutOrder = 0
header.Size = UDim2.new(1, 0, 0, PANEL_HEADER_HEIGHT)
addTextStroke(header, GREEN_STROKE, 3)

local rows = {}

for index, emote in ipairs(EMOTES) do
	local row = Instance.new("TextButton")
	row.Name = "Emote_" .. emote.id
	row.LayoutOrder = index
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	row.BackgroundColor3 = WHITE
	row.BorderSizePixel = 0
	row.Text = ""
	row.AutoButtonColor = false
	row.ZIndex = 11
	row.Parent = panel
	addCorner(row, 12)
	local rowGradient = addGradient(row, GREEN_TOP, GREEN_BOTTOM)
	local rowStroke = addStroke(row, GREEN_STROKE, 3)

	local rowScale = Instance.new("UIScale")
	rowScale.Parent = row

	local x = 8
	if showKeycaps and NUMBER_KEYS[index] then
		local cap = makeKeycap(row, tostring(index), 12)
		cap.AnchorPoint = Vector2.new(0, 0.5)
		cap.Position = UDim2.new(0, x, 0.5, 0)
		x += 28
	end

	local icon = makeLabel(row, emote.icon or "", 26, 12)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, x, 0.5, 0)
	icon.Size = UDim2.fromOffset(32, 32)
	x += 38

	local name = makeLabel(row, emote.label, 18, 12)
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.new(0, x, 0.5, 0)
	name.Size = UDim2.new(1, -x - 56, 1, 0)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextScaled = false
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local nameStroke = addTextStroke(name, GREEN_STROKE, 2.5)

	-- Badge kanan: tag config (mis. "WALK"), berubah jadi "STOP" saat aktif.
	local badge = Instance.new("TextLabel")
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.new(1, -8, 0.5, 0)
	badge.Size = UDim2.fromOffset(46, 20)
	badge.BackgroundColor3 = KEYCAP_BG
	badge.BorderSizePixel = 0
	badge.Font = FONT
	badge.Text = emote.tag or ""
	badge.TextColor3 = WHITE
	badge.TextSize = 12
	badge.Visible = emote.tag ~= nil
	badge.ZIndex = 12
	badge.Parent = row
	addCorner(badge, 7)

	rows[index] = {
		emote = emote,
		button = row,
		gradient = rowGradient,
		stroke = rowStroke,
		nameStroke = nameStroke,
		scale = rowScale,
		badge = badge,
	}
end

local footer = makeLabel(panel, "Move or jump to stop", 13, 11)
footer.LayoutOrder = #EMOTES + 1
footer.Size = UDim2.new(1, 0, 0, PANEL_FOOTER_HEIGHT)
footer.TextTransparency = 0.15
addTextStroke(footer, GREEN_STROKE, 2)

-- ================================================================
-- STATE
-- ================================================================
local humanoid = nil
local tracks = {} -- emote.id -> AnimationTrack (per karakter)
local characterConnections = {}

local activeId = nil
local activeTrack = nil
local originalWalkSpeed = nil
local emoteWalkSpeed = nil

local panelOpen = false

local function isLobbyVisible()
	return player:GetAttribute(LOBBY_ATTRIBUTE) == true
end

local function refreshVisuals()
	for _, row in ipairs(rows) do
		local isActive = row.emote.id == activeId
		row.gradient.Color = isActive and ColorSequence.new(ACTIVE_TOP, ACTIVE_BOTTOM)
			or ColorSequence.new(GREEN_TOP, GREEN_BOTTOM)
		row.stroke.Color = isActive and ACTIVE_STROKE or GREEN_STROKE
		row.nameStroke.Color = isActive and ACTIVE_STROKE or GREEN_STROKE
		if isActive then
			row.badge.Text = "STOP"
			row.badge.BackgroundColor3 = STOP_BG
			row.badge.Visible = true
		else
			row.badge.Text = row.emote.tag or ""
			row.badge.BackgroundColor3 = KEYCAP_BG
			row.badge.Visible = row.emote.tag ~= nil
		end
	end

	local anyActive = activeId ~= nil
	toggleGradient.Color = anyActive and ColorSequence.new(ACTIVE_TOP, ACTIVE_BOTTOM)
		or ColorSequence.new(GREEN_TOP, GREEN_BOTTOM)
	if not panelOpen then
		toggleStroke.Color = anyActive and ACTIVE_STROKE or GREEN_STROKE
	end
end

-- ================================================================
-- PANEL OPEN / CLOSE
-- ================================================================
local function openPanel()
	if panelOpen then
		return
	end
	panelOpen = true
	panel.Visible = true
	panelScale.Scale = 0.6
	toggleStroke.Color = WHITE
	TweenService:Create(toggleScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Scale = 0.93 }):Play()
	TweenService:Create(panelScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
end

local function closePanel(instant)
	if not panelOpen then
		return
	end
	panelOpen = false
	TweenService:Create(toggleScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
	refreshVisuals()

	if instant then
		panel.Visible = false
		return
	end
	local tween = TweenService:Create(
		panelScale,
		TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = 0.6 }
	)
	tween.Completed:Once(function()
		if not panelOpen then
			panel.Visible = false
		end
	end)
	tween:Play()
end

local function togglePanel()
	if panelOpen then
		closePanel()
	else
		openPanel()
	end
end

-- ================================================================
-- EMOTE PLAYBACK
-- ================================================================
local function restoreWalkSpeed()
	-- Cuma balikin kalau WalkSpeed masih nilai dari emote. Kalau script lain
	-- sudah mengubahnya (pad antrean, dialog tutorial), jangan ditimpa.
	if humanoid and emoteWalkSpeed and originalWalkSpeed and humanoid.WalkSpeed == emoteWalkSpeed then
		humanoid.WalkSpeed = originalWalkSpeed
	end
	originalWalkSpeed = nil
	emoteWalkSpeed = nil
	player:SetAttribute(BASE_WALKSPEED_ATTRIBUTE, nil)
end

local function stopEmote(fadeTime)
	if not activeId then
		return
	end
	local track = activeTrack
	-- Kosongkan state dulu supaya handler Stopped (emote non-loop) gak
	-- memproses ulang stop ini.
	activeId = nil
	activeTrack = nil
	if track and track.IsPlaying then
		track:Stop(fadeTime or EmoteConfig.FADE_OUT)
	end
	restoreWalkSpeed()
	refreshVisuals()
end

local function playEmote(id)
	if not isLobbyVisible() or not humanoid or humanoid.Health <= 0 then
		return
	end

	-- Klik emote yang sedang jalan = stop.
	if activeId == id then
		stopEmote()
		return
	end

	local emote = EmoteConfig.getById(id)
	local track = tracks[id]
	if not emote or not track then
		warn("[LobbyEmoteClient] Animasi emote belum siap:", id)
		return
	end

	stopEmote(0.1)

	activeId = id
	activeTrack = track

	if emote.canWalk and emote.walkSpeed and humanoid.WalkSpeed > emote.walkSpeed then
		originalWalkSpeed = humanoid.WalkSpeed
		emoteWalkSpeed = emote.walkSpeed
		-- Script lain yang menyimpan WalkSpeed buat dibalikin nanti (mis.
		-- TutorialPromptClient) harus menyimpan nilai ASLI, bukan nilai emote.
		player:SetAttribute(BASE_WALKSPEED_ATTRIBUTE, originalWalkSpeed)
		humanoid.WalkSpeed = emote.walkSpeed
	end

	track:Play(EmoteConfig.FADE_IN)

	if not emote.looped then
		track.Stopped:Once(function()
			if activeTrack == track then
				activeId = nil
				activeTrack = nil
				restoreWalkSpeed()
				refreshVisuals()
			end
		end)
	end

	refreshVisuals()
end

-- ================================================================
-- CHARACTER BINDING
-- ================================================================
local function clearCharacterConnections()
	for _, conn in ipairs(characterConnections) do
		conn:Disconnect()
	end
	table.clear(characterConnections)
end

local function bindCharacter(character)
	clearCharacterConnections()
	activeId = nil
	activeTrack = nil
	originalWalkSpeed = nil
	emoteWalkSpeed = nil
	tracks = {}
	humanoid = nil
	refreshVisuals()

	local hum = character:WaitForChild("Humanoid", 10)
	local animator = hum and hum:WaitForChild("Animator", 10)
	if not animator or character ~= player.Character then
		return
	end
	humanoid = hum

	for _, emote in ipairs(EMOTES) do
		local anim = Instance.new("Animation")
		anim.AnimationId = emote.animationId
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok and track then
			track.Priority = Enum.AnimationPriority.Action
			-- Paksa sesuai config, jangan ikut setting Looped di asset-nya
			-- (asset Hmmph! tersimpan Looped = true).
			track.Looped = emote.looped == true
			tracks[emote.id] = track
		else
			warn("[LobbyEmoteClient] Gagal load animasi", emote.id, track)
		end
	end

	table.insert(
		characterConnections,
		hum.StateChanged:Connect(function(_, newState)
			if
				newState == Enum.HumanoidStateType.Jumping
				or newState == Enum.HumanoidStateType.Freefall
				or newState == Enum.HumanoidStateType.Seated
				or newState == Enum.HumanoidStateType.Swimming
			then
				stopEmote()
			end
		end)
	)

	-- Script lain ngubah WalkSpeed selama emote jalan-pelan aktif (pad
	-- antrean, dialog tutorial ngunci gerak) -> mereka yang pegang kendali,
	-- emote berhenti tanpa menimpa nilainya.
	table.insert(
		characterConnections,
		hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
			if emoteWalkSpeed and hum.WalkSpeed ~= emoteWalkSpeed then
				stopEmote()
			end
		end)
	)

	table.insert(
		characterConnections,
		hum.Died:Connect(function()
			stopEmote(0)
			closePanel(true)
		end)
	)
end

-- ================================================================
-- VISIBILITY (lobby only)
-- ================================================================
local function refreshVisibility()
	local visible = isLobbyVisible()
	screenGui.Enabled = visible
	if not visible then
		closePanel(true)
		stopEmote(0.1)
	end
end

-- ================================================================
-- INPUT
-- ================================================================
toggleBtn.Activated:Connect(togglePanel)

for _, row in ipairs(rows) do
	row.button.Activated:Connect(function()
		playEmote(row.emote.id)
		closePanel()
	end)
	row.button.MouseEnter:Connect(function()
		TweenService:Create(row.scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1.04 }):Play()
	end)
	row.button.MouseLeave:Connect(function()
		TweenService:Create(row.scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
	end)
end

toggleBtn.MouseEnter:Connect(function()
	if not panelOpen then
		TweenService:Create(toggleScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1.06 }):Play()
	end
end)
toggleBtn.MouseLeave:Connect(function()
	if not panelOpen then
		TweenService:Create(toggleScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or not screenGui.Enabled then
		return
	end
	if input.KeyCode == EmoteConfig.HOTKEY then
		togglePanel()
		return
	end
	if panelOpen then
		for index, keyCode in ipairs(NUMBER_KEYS) do
			if input.KeyCode == keyCode and rows[index] then
				playEmote(rows[index].emote.id)
				closePanel()
				return
			end
		end
	end
end)

-- Gerak membatalkan emote (kecuali emote canWalk).
RunService.Heartbeat:Connect(function()
	if not activeId or not humanoid then
		return
	end
	local emote = EmoteConfig.getById(activeId)
	if emote and not emote.canWalk and humanoid.MoveDirection.Magnitude > EmoteConfig.MOVE_CANCEL_THRESHOLD then
		stopEmote()
	end
end)

-- Serangan/dodge di PvP lobby (prediksi lokal InputController).
LocalAnimEvent.Event:Connect(function(actionType)
	if actionType ~= "impact" then
		stopEmote(0.05)
	end
end)

-- Kena hit / stun / masuk state match dari server.
AttackResultEvent.OnClientEvent:Connect(function(actionType, success)
	if success and STOP_ON_SERVER_ACTION[actionType] then
		stopEmote(0.05)
	end
end)

player:GetAttributeChangedSignal(LOBBY_ATTRIBUTE):Connect(refreshVisibility)
player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

-- Posisi tombol + panel ngikut HudLayout. Panel daftar emote digeser ke atas
-- kalau bakal kepotong bawah layar (HP landscape: tombolnya di bawah coin,
-- panel ~240px gak muat kalau mulai dari situ).
local function applyLayout()
	local viewport = HudLayout.getViewport()
	local frame = HudLayout.getSideButtonFrame(HudLayout.SLOT_EMOTE, viewport)
	anchor.AnchorPoint = frame.anchorPoint
	anchor.Position = frame.position
	rootScale.Scale = frame.scale

	local panelHeight = PANEL_HEIGHT * frame.scale
	local maxTop = viewport.Y - PANEL_SCREEN_MARGIN - panelHeight
	local shift = math.min(0, maxTop - frame.top)
	shift = math.max(shift, PANEL_SCREEN_MARGIN - frame.top)
	panel.Position = UDim2.fromOffset(-14, shift / frame.scale)
end

local function bindViewport(camera)
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyLayout)
	end
	applyLayout()
end

bindViewport(Workspace.CurrentCamera)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	bindViewport(Workspace.CurrentCamera)
end)
refreshVisibility()
refreshVisuals()

print("[LobbyEmoteClient] Ready")
