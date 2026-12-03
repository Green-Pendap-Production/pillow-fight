-- @ScriptType: LocalScript
--[[
    Nama File  : DailyQuestClient
    Layer      : Client (UI)
    Deskripsi  : Tombol DAILY (kanan, di bawah tombol EMOTE) + panel Daily:
                 - strip 7 hari login streak + tombol klaim hadiah hari ini
                 - daftar quest harian dengan progress bar + tombol klaim
                 - toast "QUEST COMPLETE!" begitu balik ke lobby
                 Panel kebuka otomatis sekali sehari kalau hadiah login belum
                 diklaim (nunggu intro & announcement ketutup dulu).
                 Semua angka dari server (DailyQuestService); client cuma
                 menampilkan dan minta klaim.
    Dependensi : - ReplicatedStorage > Configs > DailyQuestConfig
                 - ReplicatedStorage > Remotes > DailyQuestEvent
                 - attribute Player.LobbyHudVisible (MatchUIVisibilityClient)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("DailyQuestConfig"))
local HudLayout = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("HudLayout"))
if not Config.ENABLED then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local DailyQuestEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DailyQuestEvent", 30)
if not DailyQuestEvent then
	warn("[DailyQuestClient] DailyQuestEvent tidak ditemukan, fitur daily dimatikan.")
	return
end

local LOBBY_ATTRIBUTE = "LobbyHudVisible"

-- ================================================================
-- PALETTE (selaras dengan tombol lobby & LobbyEmoteClient)
-- ================================================================
local WHITE = Color3.new(1, 1, 1)
local FONT = Enum.Font.FredokaOne

local GREEN_TOP = Color3.fromRGB(125, 222, 78)
local GREEN_BOTTOM = Color3.fromRGB(62, 168, 40)
local GREEN_STROKE = Color3.fromRGB(28, 82, 22)
local GREEN_SHADOW = Color3.fromRGB(36, 104, 26)
local PANEL_TOP = Color3.fromRGB(78, 182, 52)
local PANEL_BOTTOM = Color3.fromRGB(48, 140, 34)
local CARD_BG = Color3.fromRGB(34, 100, 26)

local GOLD_TOP = Color3.fromRGB(255, 225, 90)
local GOLD_BOTTOM = Color3.fromRGB(240, 165, 25)
local GOLD_STROKE = Color3.fromRGB(95, 50, 10)

local GREY_TOP = Color3.fromRGB(150, 160, 150)
local GREY_BOTTOM = Color3.fromRGB(110, 120, 110)
local GREY_STROKE = Color3.fromRGB(55, 62, 55)

local RED = Color3.fromRGB(225, 55, 45)
local RED_STROKE = Color3.fromRGB(110, 20, 15)

local BUTTON_SIZE = HudLayout.SIDE_BUTTON_SIZE
local PANEL_SIZE = Vector2.new(600, 476)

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

-- Koin gambar-sendiri (emoji koin gak ke-render di Roblox, lihat CoinHudClient).
local function makeCoin(parent, size, zIndex)
	local coin = Instance.new("Frame")
	coin.Size = UDim2.fromOffset(size, size)
	coin.BackgroundColor3 = Color3.fromRGB(255, 205, 60)
	coin.BorderSizePixel = 0
	coin.ZIndex = zIndex
	coin.Parent = parent
	addCorner(coin, size)
	addStroke(coin, Color3.fromRGB(170, 110, 15), 2)
	local c = makeLabel(coin, "C", math.floor(size * 0.62), zIndex + 1)
	c.Size = UDim2.fromScale(1, 1)
	c.TextColor3 = Color3.fromRGB(150, 95, 10)
	return coin
end

-- Label "+20 (koin)" rata tengah dalam parent.
local function makeCoinAmount(parent, amount, textSize, zIndex)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.Size = UDim2.fromOffset(0, textSize + 4)
	holder.ZIndex = zIndex
	holder.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder

	local coin = makeCoin(holder, textSize, zIndex)
	coin.LayoutOrder = 1

	local text = makeLabel(holder, "+" .. tostring(amount), textSize, zIndex)
	text.LayoutOrder = 2
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromOffset(0, textSize + 4)
	addTextStroke(text, GREEN_STROKE, 2)
	return holder, text
end

local function makeButton(parent, text, textSize, zIndex)
	local btn = Instance.new("TextButton")
	btn.BackgroundColor3 = WHITE
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = FONT
	btn.Text = text
	btn.TextColor3 = WHITE
	btn.TextSize = textSize
	btn.ZIndex = zIndex
	btn.Parent = parent
	addCorner(btn, 12)
	local gradient = addGradient(btn, GOLD_TOP, GOLD_BOTTOM)
	local stroke = addStroke(btn, GOLD_STROKE, 3)
	local textStroke = addTextStroke(btn, GOLD_STROKE, 2.5)
	return btn, gradient, stroke, textStroke
end

local function styleButton(gradient, stroke, textStroke, style)
	local top, bottom, edge
	if style == "gold" then
		top, bottom, edge = GOLD_TOP, GOLD_BOTTOM, GOLD_STROKE
	elseif style == "green" then
		top, bottom, edge = GREEN_TOP, GREEN_BOTTOM, GREEN_STROKE
	else
		top, bottom, edge = GREY_TOP, GREY_BOTTOM, GREY_STROKE
	end
	gradient.Color = ColorSequence.new(top, bottom)
	stroke.Color = edge
	textStroke.Color = edge
end

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

local function getViewport()
	local camera = Workspace.CurrentCamera
	return camera and camera.ViewportSize or Vector2.new(1280, 720)
end

-- ================================================================
-- TOMBOL "DAILY" (kanan, di bawah tombol EMOTE)
-- ================================================================
local buttonGui = Instance.new("ScreenGui")
buttonGui.Name = "DailyQuestButtonGui"
buttonGui.ResetOnSpawn = false
buttonGui.IgnoreGuiInset = true
buttonGui.DisplayOrder = 5
buttonGui.Enabled = false
buttonGui.Parent = playerGui

-- Posisi & skala dari HudLayout (slot DAILY): desktop -> di bawah tombol
-- EMOTE; HP -> sebaris di kanan EMOTE, tepat di bawah coin.
local anchor = Instance.new("Frame")
anchor.Name = "Anchor"
anchor.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
anchor.BackgroundTransparency = 1
anchor.Parent = buttonGui

local buttonScale = Instance.new("UIScale")
buttonScale.Parent = anchor

local buttonHolder = Instance.new("Frame")
buttonHolder.Name = "Holder"
buttonHolder.Size = UDim2.fromScale(1, 1)
buttonHolder.BackgroundTransparency = 1
buttonHolder.Parent = anchor

local dailyShadow = Instance.new("Frame")
dailyShadow.Position = UDim2.fromOffset(0, 5)
dailyShadow.Size = UDim2.fromScale(1, 1)
dailyShadow.BackgroundColor3 = GREEN_SHADOW
dailyShadow.BorderSizePixel = 0
dailyShadow.ZIndex = 4
dailyShadow.Parent = buttonHolder
addCorner(dailyShadow, 18)

local dailyBtn = Instance.new("TextButton")
dailyBtn.Name = "DailyButton"
dailyBtn.Size = UDim2.fromScale(1, 1)
dailyBtn.BackgroundColor3 = WHITE
dailyBtn.BorderSizePixel = 0
dailyBtn.Text = ""
dailyBtn.AutoButtonColor = false
dailyBtn.ZIndex = 5
dailyBtn.Parent = buttonHolder
addCorner(dailyBtn, 18)
addGradient(dailyBtn, GREEN_TOP, GREEN_BOTTOM)
addStroke(dailyBtn, GREEN_STROKE, 3.5)

local dailyBtnScale = Instance.new("UIScale")
dailyBtnScale.Parent = dailyBtn

local dailyIcon = makeLabel(dailyBtn, "📜", 36, 6)
dailyIcon.Size = UDim2.fromScale(1, 0.66)
dailyIcon.Position = UDim2.fromScale(0, 0.04)

local dailyText = makeLabel(dailyBtn, "DAILY", 17, 6)
dailyText.AnchorPoint = Vector2.new(0.5, 1)
dailyText.Position = UDim2.new(0.5, 0, 1, -6)
dailyText.Size = UDim2.new(1, 0, 0, 20)
addTextStroke(dailyText, GREEN_STROKE, 2.5)

local badge = Instance.new("Frame")
badge.Name = "Badge"
badge.AnchorPoint = Vector2.new(0.5, 0.5)
badge.Position = UDim2.new(1, -4, 0, 4)
badge.Size = UDim2.fromOffset(26, 26)
badge.BackgroundColor3 = RED
badge.BorderSizePixel = 0
badge.Visible = false
badge.ZIndex = 8
badge.Parent = buttonHolder
addCorner(badge, 13)
addStroke(badge, RED_STROKE, 2)
local badgeText = makeLabel(badge, "!", 15, 9)
badgeText.Size = UDim2.fromScale(1, 1)

-- ================================================================
-- PANEL DAILY (modal tengah layar)
-- ================================================================
local panelGui = Instance.new("ScreenGui")
panelGui.Name = "DailyQuestGui"
panelGui.ResetOnSpawn = false
panelGui.IgnoreGuiInset = true
panelGui.DisplayOrder = 20
panelGui.Enabled = false
panelGui.Parent = playerGui

local dim = Instance.new("TextButton")
dim.Name = "Dim"
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = Color3.new(0, 0, 0)
dim.BackgroundTransparency = 0.45
dim.BorderSizePixel = 0
dim.Text = ""
dim.AutoButtonColor = false
dim.ZIndex = 1
dim.Parent = panelGui

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y)
panel.BackgroundColor3 = WHITE
panel.BorderSizePixel = 0
panel.ZIndex = 2
panel.Parent = panelGui
addCorner(panel, 20)
addGradient(panel, PANEL_TOP, PANEL_BOTTOM)
addStroke(panel, GREEN_STROKE, 4)

local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

local title = makeLabel(panel, "DAILY REWARDS", 30, 3)
title.Position = UDim2.fromOffset(24, 12)
title.Size = UDim2.new(1, -90, 0, 40)
title.TextXAlignment = Enum.TextXAlignment.Left
addTextStroke(title, GREEN_STROKE, 3)

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -14, 0, 14)
closeBtn.Size = UDim2.fromOffset(38, 38)
closeBtn.BackgroundColor3 = RED
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
closeBtn.Font = FONT
closeBtn.Text = "X"
closeBtn.TextColor3 = WHITE
closeBtn.TextSize = 22
closeBtn.ZIndex = 4
closeBtn.Parent = panel
addCorner(closeBtn, 10)
addStroke(closeBtn, RED_STROKE, 3)

-- ---------- Login streak ----------
local streakHeader = makeLabel(panel, "LOGIN STREAK", 18, 3)
streakHeader.Position = UDim2.fromOffset(24, 58)
streakHeader.Size = UDim2.fromOffset(200, 22)
streakHeader.TextXAlignment = Enum.TextXAlignment.Left
addTextStroke(streakHeader, GREEN_STROKE, 2)

local streakCount = makeLabel(panel, "", 18, 3)
streakCount.AnchorPoint = Vector2.new(1, 0)
streakCount.Position = UDim2.new(1, -24, 0, 58)
streakCount.Size = UDim2.fromOffset(240, 22)
streakCount.TextXAlignment = Enum.TextXAlignment.Right
addTextStroke(streakCount, GREEN_STROKE, 2)

local tileRow = Instance.new("Frame")
tileRow.Name = "Tiles"
tileRow.Position = UDim2.fromOffset(24, 86)
tileRow.Size = UDim2.new(1, -48, 0, 84)
tileRow.BackgroundTransparency = 1
tileRow.ZIndex = 3
tileRow.Parent = panel

local tileLayout = Instance.new("UIListLayout")
tileLayout.FillDirection = Enum.FillDirection.Horizontal
tileLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tileLayout.Padding = UDim.new(0, 6)
tileLayout.SortOrder = Enum.SortOrder.LayoutOrder
tileLayout.Parent = tileRow

local tiles = {}
for day, reward in ipairs(Config.LOGIN_REWARDS) do
	local tile = Instance.new("Frame")
	tile.Name = "Day" .. day
	tile.LayoutOrder = day
	tile.Size = UDim2.fromOffset(72, 84)
	tile.BackgroundColor3 = WHITE
	tile.BorderSizePixel = 0
	tile.ZIndex = 3
	tile.Parent = tileRow
	addCorner(tile, 12)
	local gradient = addGradient(tile, GREEN_TOP, GREEN_BOTTOM)
	local stroke = addStroke(tile, GREEN_STROKE, 3)

	local scale = Instance.new("UIScale")
	scale.Parent = tile

	local dayLabel = makeLabel(tile, "DAY " .. day, 14, 4)
	dayLabel.Position = UDim2.fromOffset(0, 6)
	dayLabel.Size = UDim2.new(1, 0, 0, 16)
	local dayStroke = addTextStroke(dayLabel, GREEN_STROKE, 2)

	local amountHolder, amountText = makeCoinAmount(tile, reward, 16, 4)
	amountHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	amountHolder.Position = UDim2.fromScale(0.5, 0.62)

	local check = makeLabel(tile, "✅", 28, 6)
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.fromScale(0.5, 0.6)
	check.Size = UDim2.fromOffset(40, 40)
	check.Visible = false

	tiles[day] = {
		frame = tile,
		gradient = gradient,
		stroke = stroke,
		dayStroke = dayStroke,
		amount = amountHolder,
		amountText = amountText,
		check = check,
		scale = scale,
	}
end

local loginBtn, loginGradient, loginStroke, loginTextStroke = makeButton(panel, "CLAIM", 20, 4)
loginBtn.Name = "ClaimLogin"
loginBtn.AnchorPoint = Vector2.new(0.5, 0)
loginBtn.Position = UDim2.new(0.5, 0, 0, 180)
loginBtn.Size = UDim2.fromOffset(240, 42)

-- ---------- Daily quests ----------
local questHeader = makeLabel(panel, "DAILY QUESTS", 18, 3)
questHeader.Position = UDim2.fromOffset(24, 236)
questHeader.Size = UDim2.fromOffset(200, 22)
questHeader.TextXAlignment = Enum.TextXAlignment.Left
addTextStroke(questHeader, GREEN_STROKE, 2)

local timerLabel = makeLabel(panel, "", 15, 3)
timerLabel.AnchorPoint = Vector2.new(1, 0)
timerLabel.Position = UDim2.new(1, -24, 0, 238)
timerLabel.Size = UDim2.fromOffset(260, 20)
timerLabel.TextXAlignment = Enum.TextXAlignment.Right
addTextStroke(timerLabel, GREEN_STROKE, 2)

local questList = Instance.new("Frame")
questList.Name = "Quests"
questList.Position = UDim2.fromOffset(24, 264)
questList.Size = UDim2.new(1, -48, 0, 196)
questList.BackgroundTransparency = 1
questList.ZIndex = 3
questList.Parent = panel

local questLayout = Instance.new("UIListLayout")
questLayout.Padding = UDim.new(0, 8)
questLayout.SortOrder = Enum.SortOrder.LayoutOrder
questLayout.Parent = questList

-- ================================================================
-- TOAST "QUEST COMPLETE!"
-- ================================================================
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "DailyQuestToastGui"
toastGui.ResetOnSpawn = false
toastGui.IgnoreGuiInset = true
toastGui.DisplayOrder = 15
toastGui.Parent = playerGui

local toast = Instance.new("Frame")
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, -90)
toast.Size = UDim2.fromOffset(360, 62)
toast.BackgroundColor3 = WHITE
toast.BorderSizePixel = 0
toast.Visible = false
toast.ZIndex = 2
toast.Parent = toastGui
addCorner(toast, 14)
addGradient(toast, GOLD_TOP, GOLD_BOTTOM)
addStroke(toast, GOLD_STROKE, 3)

local toastTitle = makeLabel(toast, "QUEST COMPLETE!", 20, 3)
toastTitle.Position = UDim2.fromOffset(0, 6)
toastTitle.Size = UDim2.new(1, 0, 0, 24)
addTextStroke(toastTitle, GOLD_STROKE, 2.5)

local toastText = makeLabel(toast, "", 15, 3)
toastText.Position = UDim2.fromOffset(0, 32)
toastText.Size = UDim2.new(1, 0, 0, 20)
addTextStroke(toastText, GOLD_STROKE, 2)

-- ================================================================
-- STATE
-- ================================================================
local payload = nil
local resetDeadline = nil -- os.clock() saat reset berikutnya
local panelOpen = false
local claimPending = false
local pendingToasts = {}
local toastBusy = false
local autoOpenDone = false
local pulseTween = nil

local function isLobbyVisible()
	return player:GetAttribute(LOBBY_ATTRIBUTE) == true
end

local function countClaimable()
	if not payload or not payload.enabled then
		return 0
	end
	local count = payload.loginClaimable and 1 or 0
	for _, q in ipairs(payload.quests or {}) do
		if not q.claimed and q.progress >= q.target then
			count += 1
		end
	end
	return count
end

local function sendClaim(action, arg)
	if claimPending then
		return
	end
	claimPending = true
	DailyQuestEvent:FireServer(action, arg)
	-- Server balas sync -> claimPending direset di sana. Jaga-jaga kalau
	-- request ditolak diam-diam, jangan sampai tombol nyangkut.
	task.delay(3, function()
		claimPending = false
	end)
end

-- ================================================================
-- RENDER
-- ================================================================
local function renderTiles()
	if pulseTween then
		pulseTween:Cancel()
		pulseTween = nil
	end

	local cycleDay = payload.loginCycleDay or 1
	local claimable = payload.loginClaimable == true

	for day, tile in ipairs(tiles) do
		tile.scale.Scale = 1
		local isToday = day == cycleDay
		local isPast = day < cycleDay or (isToday and not claimable)

		if isToday and claimable then
			tile.gradient.Color = ColorSequence.new(GOLD_TOP, GOLD_BOTTOM)
			tile.stroke.Color = WHITE
			tile.stroke.Thickness = 3.5
			tile.dayStroke.Color = GOLD_STROKE
		elseif isPast then
			tile.gradient.Color = ColorSequence.new(CARD_BG, CARD_BG)
			tile.stroke.Color = GREEN_STROKE
			tile.stroke.Thickness = 3
			tile.dayStroke.Color = GREEN_STROKE
		else
			tile.gradient.Color = ColorSequence.new(GREEN_TOP, GREEN_BOTTOM)
			tile.stroke.Color = GREEN_STROKE
			tile.stroke.Thickness = 3
			tile.dayStroke.Color = GREEN_STROKE
		end
		tile.check.Visible = isPast
		tile.amount.Visible = not isPast

		if isToday and claimable then
			pulseTween = TweenService:Create(
				tile.scale,
				TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Scale = 1.07 }
			)
			pulseTween:Play()
		end
	end

	local streak = payload.loginStreak or 0
	streakCount.Text = string.format("🔥 %d day%s streak", streak, streak == 1 and "" or "s")

	if claimable then
		local reward = Config.LOGIN_REWARDS[cycleDay] or 0
		loginBtn.Text = "CLAIM DAY " .. cycleDay .. "  +" .. reward
		loginBtn.Active = true
		styleButton(loginGradient, loginStroke, loginTextStroke, "gold")
	else
		loginBtn.Text = "COME BACK TOMORROW!"
		loginBtn.Active = false
		styleButton(loginGradient, loginStroke, loginTextStroke, "grey")
	end
end

local function makeQuestCard(quest, order)
	local done = quest.progress >= quest.target

	local card = Instance.new("Frame")
	card.Name = "Quest_" .. quest.id
	card.LayoutOrder = order
	card.Size = UDim2.new(1, 0, 0, 58)
	card.BackgroundColor3 = CARD_BG
	card.BackgroundTransparency = quest.claimed and 0.45 or 0
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = questList
	addCorner(card, 12)
	addStroke(card, GREEN_STROKE, 2.5)

	local text = makeLabel(card, quest.text, 17, 4)
	text.Position = UDim2.fromOffset(14, 6)
	text.Size = UDim2.new(1, -170, 0, 22)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextTransparency = quest.claimed and 0.35 or 0
	text.TextTruncate = Enum.TextTruncate.AtEnd
	addTextStroke(text, GREEN_STROKE, 2)

	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromOffset(14, 34)
	barBg.Size = UDim2.new(1, -230, 0, 14)
	barBg.BackgroundColor3 = Color3.fromRGB(18, 55, 14)
	barBg.BorderSizePixel = 0
	barBg.ZIndex = 4
	barBg.Parent = card
	addCorner(barBg, 7)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(quest.progress / math.max(1, quest.target), 0, 1), 1)
	fill.BackgroundColor3 = WHITE
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = barBg
	addCorner(fill, 7)
	if done then
		addGradient(fill, GOLD_TOP, GOLD_BOTTOM)
	else
		addGradient(fill, GREEN_TOP, GREEN_BOTTOM)
	end

	local count = makeLabel(card, string.format("%d/%d", quest.progress, quest.target), 15, 4)
	count.AnchorPoint = Vector2.new(0, 0.5)
	count.Position = UDim2.new(1, -208, 0, 41)
	count.Size = UDim2.fromOffset(60, 18)
	count.TextXAlignment = Enum.TextXAlignment.Left
	addTextStroke(count, GREEN_STROKE, 2)

	local btn, gradient, stroke, textStroke = makeButton(card, "", 16, 5)
	btn.Name = "ClaimButton"
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(130, 40)

	if quest.claimed then
		btn.Text = "DONE ✅"
		btn.Active = false
		styleButton(gradient, stroke, textStroke, "grey")
	elseif done then
		btn.Text = "CLAIM +" .. quest.reward
		btn.Active = true
		styleButton(gradient, stroke, textStroke, "gold")
		btn.Activated:Connect(function()
			sendClaim("claimQuest", quest.id)
		end)
	else
		btn.Text = ""
		btn.Active = false
		styleButton(gradient, stroke, textStroke, "green")
		local amount = makeCoinAmount(btn, quest.reward, 17, 6)
		amount.AnchorPoint = Vector2.new(0.5, 0.5)
		amount.Position = UDim2.fromScale(0.5, 0.5)
	end
end

local function renderQuests()
	for _, child in ipairs(questList:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for index, quest in ipairs(payload.quests or {}) do
		makeQuestCard(quest, index)
	end
end

local function renderBadge()
	local count = countClaimable()
	badge.Visible = count > 0
	badgeText.Text = count > 1 and tostring(count) or "!"
end

local function render()
	if not payload or not payload.enabled then
		return
	end
	renderTiles()
	renderQuests()
	renderBadge()
end

-- ================================================================
-- OPEN / CLOSE
-- ================================================================
local function updateScales()
	local viewport = getViewport()
	local frame = HudLayout.getSideButtonFrame(HudLayout.SLOT_DAILY, viewport)
	anchor.AnchorPoint = frame.anchorPoint
	anchor.Position = frame.position
	buttonScale.Scale = frame.scale
	panelScale.Scale = math.clamp(math.min(viewport.X / (PANEL_SIZE.X + 80), viewport.Y / (PANEL_SIZE.Y + 60)), 0.5, 1.15)
end

local function openPanel()
	if panelOpen or not payload or not payload.enabled or not isLobbyVisible() then
		return
	end
	panelOpen = true
	render()
	if resetDeadline then
		timerLabel.Text = "New quests in " .. formatTime(resetDeadline - os.clock())
	end
	panelGui.Enabled = true
	local target = panelScale.Scale
	panelScale.Scale = target * 0.85
	TweenService:Create(panelScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = target,
	}):Play()
end

local function closePanel()
	if not panelOpen then
		return
	end
	panelOpen = false
	panelGui.Enabled = false
	updateScales()
end

-- ================================================================
-- TOAST
-- ================================================================
local function showNextToast()
	if toastBusy or #pendingToasts == 0 or not isLobbyVisible() then
		return
	end
	toastBusy = true
	local text = table.remove(pendingToasts, 1)
	toastText.Text = text
	toast.Visible = true
	toast.Position = UDim2.new(0.5, 0, 0, -90)
	TweenService:Create(toast, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 70),
	}):Play()

	task.delay(2.6, function()
		local out = TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0, -90),
		})
		out.Completed:Once(function()
			toast.Visible = false
			toastBusy = false
			showNextToast()
		end)
		out:Play()
	end)
end

-- ================================================================
-- AUTO-OPEN (sekali per sesi kalau hadiah login belum diklaim)
-- ================================================================
local function isOtherPopupOpen()
	if playerGui:FindFirstChild("IntroGui") then
		return true
	end
	local announcement = playerGui:FindFirstChild("Announcement")
	local mainPanel = announcement and announcement:FindFirstChild("MainPanel")
	return mainPanel ~= nil and mainPanel:IsA("GuiObject") and mainPanel.Visible and announcement.Enabled
end

local function tryAutoOpen()
	if autoOpenDone or not payload or not payload.loginClaimable then
		return
	end
	autoOpenDone = true
	task.spawn(function()
		-- Kasih waktu announcement buat muncul dulu, lalu tunggu semua popup
		-- lain ketutup (maks ~2 menit, setelah itu nyerah).
		task.wait(3)
		local deadline = os.clock() + 120
		while os.clock() < deadline do
			if isLobbyVisible() and not isOtherPopupOpen() then
				task.wait(0.6)
				if isLobbyVisible() and not isOtherPopupOpen() and payload and payload.loginClaimable then
					openPanel()
				end
				return
			end
			task.wait(0.5)
		end
	end)
end

-- ================================================================
-- VISIBILITY
-- ================================================================
local function refreshVisibility()
	local visible = isLobbyVisible() and payload ~= nil and payload.enabled == true
	buttonGui.Enabled = visible
	if not isLobbyVisible() then
		closePanel()
	else
		showNextToast()
	end
end

-- ================================================================
-- EVENTS
-- ================================================================
DailyQuestEvent.OnClientEvent:Connect(function(message, data)
	if message ~= "sync" or type(data) ~= "table" then
		return
	end
	payload = data
	claimPending = false
	if type(data.resetIn) == "number" then
		resetDeadline = os.clock() + data.resetIn
	end

	for _, text in ipairs(data.completed or {}) do
		table.insert(pendingToasts, text)
	end

	refreshVisibility()
	renderBadge()
	if panelOpen then
		render()
	end
	showNextToast()
	tryAutoOpen()
end)

dailyBtn.Activated:Connect(function()
	if panelOpen then
		closePanel()
	else
		openPanel()
	end
end)
dailyBtn.MouseEnter:Connect(function()
	TweenService:Create(dailyBtnScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1.06 }):Play()
end)
dailyBtn.MouseLeave:Connect(function()
	TweenService:Create(dailyBtnScale, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
end)

closeBtn.Activated:Connect(closePanel)
dim.Activated:Connect(closePanel)

loginBtn.Activated:Connect(function()
	if payload and payload.loginClaimable then
		sendClaim("claimLogin")
	end
end)

player:GetAttributeChangedSignal(LOBBY_ATTRIBUTE):Connect(refreshVisibility)

local camera = Workspace.CurrentCamera
if camera then
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if not panelOpen then
			updateScales()
		end
	end)
end
updateScales()

-- Timer reset (cuma di-update saat panel kebuka). Begitu lewat jam reset,
-- minta sync ulang (server juga cek tiap 30 detik).
task.spawn(function()
	local requestedRollover = false
	while true do
		task.wait(1)
		if resetDeadline then
			local remaining = resetDeadline - os.clock()
			if panelOpen then
				timerLabel.Text = "New quests in " .. formatTime(remaining)
			end
			if remaining <= -2 and not requestedRollover then
				requestedRollover = true
				DailyQuestEvent:FireServer("request")
			elseif remaining > 0 then
				requestedRollover = false
			end
		end
	end
end)

-- Minta state awal (kalau server sudah selesai load; kalau belum, server
-- akan sync sendiri begitu load selesai).
DailyQuestEvent:FireServer("request")

print("[DailyQuestClient] Ready")
