-- @ScriptType: ModuleScript
--[[
    Nama File  : HudLayout
    Layer      : ReplicatedStorage (Configs)
    Deskripsi  : Tata letak bersama HUD kanan atas lobby -- panel coin
                 (CoinHudClient), tombol EMOTE (LobbyEmoteClient) dan tombol
                 DAILY (DailyQuestClient) -- supaya ketiganya gak saling
                 tumpuk dan gak nabrak tombol battle mobile (Light/Heavy/
                 Dodge di MobileBattleGui) saat PvP lobby.

                 Dua mode:
                   - normal  : EMOTE & DAILY bertumpuk vertikal di kanan,
                               agak di atas tengah layar (desktop).
                   - compact : HP / tablet (touch tanpa mouse) atau layar
                               pendek -> EMOTE & DAILY berjejer horizontal
                               tepat di bawah panel coin, jadi kolom kanan
                               bawah bebas buat tombol battle & jump.

                 Semua posisi tombol samping dihitung di ruang ScreenGui
                 IgnoreGuiInset = true (y = 0 itu ujung atas layar).
]]

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HudLayout = {}

HudLayout.EDGE_MARGIN = 16 -- jarak dari tepi kanan layar (pixel)

-- Layar lebih pendek dari ini dianggap HP landscape -> mode compact.
HudLayout.COMPACT_MAX_HEIGHT = 500

-- ---------- Panel coin (ScreenGui IgnoreGuiInset = false) ----------
HudLayout.COIN_TOP = 12 -- jarak dari bawah topbar Roblox
HudLayout.COIN_SIZE = Vector2.new(150, 40)
HudLayout.COIN_REFERENCE_WIDTH = 1280
HudLayout.COIN_MIN_SCALE = 0.85
HudLayout.COIN_MAX_SCALE = 1.35

-- ---------- Tombol samping (EMOTE, DAILY) ----------
HudLayout.SIDE_BUTTON_SIZE = 84
HudLayout.SIDE_BUTTON_GAP = 22 -- jarak antar tombol mode normal (vertikal)
HudLayout.SIDE_BUTTON_GAP_COMPACT = 10 -- jarak antar tombol mode compact (horizontal)
HudLayout.SIDE_BELOW_COIN_GAP = 10 -- jarak baris tombol ke bawah panel coin (compact)
HudLayout.SIDE_COLUMN_Y = 0.38 -- posisi tengah tombol EMOTE di mode normal
HudLayout.SIDE_REFERENCE_HEIGHT = 720
HudLayout.SIDE_MIN_SCALE = 0.72
HudLayout.SIDE_MAX_SCALE = 1.1

-- Urutan slot tombol samping
HudLayout.SLOT_EMOTE = 1
HudLayout.SLOT_DAILY = 2
HudLayout.SIDE_BUTTON_COUNT = 2

function HudLayout.getViewport()
	local camera = Workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize
	if not viewport or viewport.X <= 0 or viewport.Y <= 0 then
		return Vector2.new(1280, 720)
	end
	return viewport
end

function HudLayout.isTouchOnly()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function HudLayout.isCompact(viewport)
	viewport = viewport or HudLayout.getViewport()
	return HudLayout.isTouchOnly() or viewport.Y < HudLayout.COMPACT_MAX_HEIGHT
end

local function getTopInset()
	local topLeft = GuiService:GetGuiInset()
	return topLeft.Y
end

function HudLayout.getCoinScale(viewport)
	viewport = viewport or HudLayout.getViewport()
	local scale =
		math.clamp(viewport.X / HudLayout.COIN_REFERENCE_WIDTH, HudLayout.COIN_MIN_SCALE, HudLayout.COIN_MAX_SCALE)
	if HudLayout.isTouchOnly() then
		scale = math.clamp(scale * 1.08, HudLayout.COIN_MIN_SCALE, HudLayout.COIN_MAX_SCALE + 0.1)
	end
	return scale
end

-- Ujung bawah panel coin, di ruang layar penuh (IgnoreGuiInset = true).
function HudLayout.getCoinBottom(viewport)
	viewport = viewport or HudLayout.getViewport()
	return getTopInset() + HudLayout.COIN_TOP + HudLayout.COIN_SIZE.Y * HudLayout.getCoinScale(viewport)
end

function HudLayout.getSideButtonScale(viewport)
	viewport = viewport or HudLayout.getViewport()
	return math.clamp(
		viewport.Y / HudLayout.SIDE_REFERENCE_HEIGHT,
		HudLayout.SIDE_MIN_SCALE,
		HudLayout.SIDE_MAX_SCALE
	)
end

--[[
    Frame untuk tombol samping ke-`slot` (SLOT_EMOTE / SLOT_DAILY).
    Pasang hasilnya ke Frame anchor berukuran SIDE_BUTTON_SIZE persegi yang
    punya UIScale sendiri, di ScreenGui IgnoreGuiInset = true:
        anchor.AnchorPoint = frame.anchorPoint
        anchor.Position    = frame.position
        uiScale.Scale      = frame.scale
    frame.top = ujung atas tombol (pixel layar), buat ngepasin popup.
]]
function HudLayout.getSideButtonFrame(slot, viewport)
	viewport = viewport or HudLayout.getViewport()
	local scale = HudLayout.getSideButtonScale(viewport)
	local size = HudLayout.SIDE_BUTTON_SIZE * scale
	local index = slot - 1

	if HudLayout.isCompact(viewport) then
		-- Baris horizontal di bawah coin: DAILY paling kanan, EMOTE di kirinya.
		local top = math.floor(HudLayout.getCoinBottom(viewport) + HudLayout.SIDE_BELOW_COIN_GAP + 0.5)
		local fromRight = (HudLayout.SIDE_BUTTON_COUNT - slot) * (size + HudLayout.SIDE_BUTTON_GAP_COMPACT * scale)
		return {
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.new(1, -(HudLayout.EDGE_MARGIN + fromRight), 0, top),
			scale = scale,
			top = top,
		}
	end

	-- Kolom vertikal: EMOTE di SIDE_COLUMN_Y, DAILY di bawahnya.
	local shiftY = index * (size + HudLayout.SIDE_BUTTON_GAP * scale)
	return {
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -HudLayout.EDGE_MARGIN, HudLayout.SIDE_COLUMN_Y, shiftY),
		scale = scale,
		top = HudLayout.SIDE_COLUMN_Y * viewport.Y + shiftY - size * 0.5,
	}
end

return HudLayout
