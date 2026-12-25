--!strict
--# selene: allow(mixed_table)
-- Store.discovery: a small card that slides up at the bottom of the screen when something is found for the first time.
-- It comes in face down, flips over, and the item's dark shape fills with colour as a NEW stamp lands. Tapping it opens
-- the Codex there. In build mode it sits above the hotbar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Comfort = require("../../state/Comfort")
local CodexState = require(script.Parent.Parent.Parent.play.CodexState)
local Hints = require("../../input/Hints")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Lane = require("./Lane")
local Motion = require("../Motion")
local New = require("../New")
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TouchArea = require("../components/TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Wording = require("../Wording")

local WIDTH, HEIGHT = 380, 96
local ICON = 74
local FLIP_SECONDS = 0.16
local FILL = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local STAMP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SILHOUETTE = Color3.fromHex("#0c0820")

return function(): any
	-- The last one, which stays while the card leaves.
	local shown = Vide.source(nil :: Store.Discovery?)
	Vide.effect(function()
		local discovery = Store.discovery()
		if discovery then
			shown(discovery)
		end
	end)
	local function present(): boolean
		-- Only while it has the notices' place, which is never over something waiting for an answer: the Vault's
		-- Claim, the finale's reward, or Recore's confirmation (see NoticeTurn).
		return Store.discovery() ~= nil and Lane.cardKind() == "discovery"
	end
	local function variant(): string
		local discovery = shown()
		return if discovery then discovery.variant else Lookup.PLAIN
	end
	local function rare(): Theme.Rarity?
		return Theme.variants[variant()]
	end

	-- The card's two faces, and the flip between them: the back shrinks to nothing across, and the front grows back.
	local back: Frame
	local front: Frame
	local stamp: UIScale = New("UIScale")({ Scale = 0 }) :: any
	local face = New("Frame")({
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	back = New("Frame")({
		Name = "Back",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.colors.white,
		Parent = face,
		Shape.corner(22),
		Shape.fill(Theme.fills.purple),
		Shape.outline(Theme.stroke.thick),
		Icon({
			name = "codex",
			size = 64,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		}),
	})
	front = New("Frame")({
		Name = "Front",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.colors.white,
		Visible = false,
		Parent = face,
		Shape.corner(22),
		Shape.fill(Theme.fills.panel),
		Shape.bevel(22, 0.5),
		Shape.outline(5),
		-- A variant glows softly in its colour outside the dark outline, as a find's card does: never a coloured ring.
		New("Frame")({
			Name = "Glow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 14, 1, 14),
			BackgroundTransparency = 1,
			Visible = function()
				return rare() ~= nil
			end,
			Shape.corner(29),
			New("UIStroke")({
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = 10,
				Transparency = 0.6,
				Color = function()
					local mark = rare()
					return if mark then mark.color else Theme.colors.ink
				end,
			}),
		}),
		New("Frame")({
			Name = "Well",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(ICON, ICON),
			BackgroundColor3 = Theme.colors.track,
			Shape.corner(16),
			Shape.outline(Theme.stroke.medium),
			function()
				local discovery = shown()
				if discovery == nil then
					return nil
				end
				return Icon({
					name = discovery.item,
					size = ICON - 8,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				})
			end,
		}),
		Label({
			Name = "Title",
			Text = function()
				local discovery = shown()
				if discovery == nil then
					return ""
				end
				local item = Wording.item(discovery.item)
				if discovery.variant == Lookup.PLAIN then
					return Text.fill(Strings.codex.newItem, { item = item })
				end
				local name = (Strings.variants :: any)[discovery.variant].name
				return Text.fill(Strings.codex.newVariant, { variant = name, item = item })
			end,
			size = 26,
			fit = true,
			color = function()
				local mark = rare()
				return if mark then mark.text or mark.color else Theme.colors.white
			end,
			Position = UDim2.fromOffset(ICON + 26, 12),
			Size = UDim2.new(1, -ICON - 40, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		Label({
			Name = "Hint",
			Text = function()
				local discovery = shown()
				if discovery and discovery.more > 0 then
					return Text.fill(Strings.codex.more, { count = discovery.more })
				end
				return Hints.words(Strings.codex.see)
			end,
			-- On a phone the card is drawn at 0.7 of its size, and these words still have to be read there.
			size = 18,
			font = "bodyHeavy",
			color = Theme.colors.muted,
			Position = UDim2.fromOffset(ICON + 26, 50),
			Size = UDim2.new(1, -ICON - 130, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		-- What claiming it in the Codex pays.
		New("Frame")({
			Name = "Reward",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -12),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 32),
			BackgroundColor3 = Theme.colors.white,
			Shape.corner(Theme.radius.round),
			Shape.fill(Theme.fills.green),
			Shape.outline(Theme.stroke.medium),
			New("UIPadding")({ PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 10) }),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			Icon({ name = "sparks", size = 24, LayoutOrder = 1 }),
			Label({
				Text = function()
					return Text.fill(Strings.codex.claimSparks, { count = Progress.claimSparks(variant()) })
				end,
				size = 19,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
		-- The NEW stamp.
		New("Frame")({
			Name = "Stamp",
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- Over the corner of the picture, clear of the words.
			Position = UDim2.fromOffset(36, 12),
			Size = UDim2.fromOffset(74, 30),
			Rotation = -14,
			BackgroundColor3 = Theme.colors.white,
			ZIndex = 6,
			stamp,
			Shape.corner(8),
			Shape.fill(Theme.fills.red),
			Shape.outline(Theme.stroke.thick),
			Label({ Text = Strings.codex.stamp, size = 20, Size = UDim2.fromScale(1, 1), ZIndex = 7 }),
		}),
	})

	local at = UDim2.new(0.5, 0, 1, -24)

	-- Plays the flip each time a new card comes.
	Vide.effect(function()
		local discovery = Store.discovery()
		if discovery == nil then
			return
		end
		Vide.untrack(function()
			back.Visible = true
			front.Visible = false
			stamp.Scale = 0
			if Comfort.still() then
				back.Visible = false
				front.Visible = true
				stamp.Scale = 1
				return nil
			end
			face.Size = UDim2.fromScale(1, 1)
			local shrink = TweenService:Create(face, TweenInfo.new(FLIP_SECONDS, Enum.EasingStyle.Quad), {
				Size = UDim2.fromScale(0, 1),
			})
			shrink.Completed:Once(function()
				back.Visible = false
				front.Visible = true
				-- The art, which starts as a dark shape.
				local art = front:FindFirstChild("Picture", true)
				if art and art:IsA("ImageLabel") then
					art.ImageColor3 = SILHOUETTE
					TweenService:Create(art, FILL, { ImageColor3 = Color3.new(1, 1, 1) }):Play()
				end
				TweenService:Create(face, TweenInfo.new(FLIP_SECONDS, Enum.EasingStyle.Back), {
					Size = UDim2.fromScale(1, 1),
				}):Play()
				task.delay(0.2, function()
					stamp.Scale = 2.4
					TweenService:Create(stamp, STAMP, { Scale = 1 }):Play()
				end)
			end)
			task.delay(0.12, function()
				shrink:Play()
			end)
			return nil
		end)
	end)

	return New("TextButton")({
		Name = "Discovery",
		Text = "",
		AutoButtonColor = false,
		-- A gamepad would stop on it. It goes by itself soon enough.
		Selectable = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		-- At the foot of the card's place in the notices' column; where it last was while it leaves.
		Position = function()
			local now = Lane.current()
			if now.card and Lane.cardKind() == "discovery" then
				local scale = Lane.cardScale("discovery") * now.scale
				at = UDim2.fromOffset(now.centre, now.card + HEIGHT * scale)
			end
			return at
		end,
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Visible = Motion.linger(present, Theme.motion.slideOut.Time),
		Activated = CodexState.open,
		TouchArea.mark(),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if not present() then 0.3 else Lane.cardScale("discovery") * Lane.current().scale
				end,
			}, function()
				return if present() then Theme.motion.slideIn else Theme.motion.slideOut
			end),
		}),
		face,
	})
end
