--!strict
--# selene: allow(mixed_table)
-- The notices, in the column they share at the bottom of the screen, in the middle (see Lane): a tip, the card for a
-- find or a reward, the chip for a stuck line, and one toast at a time. The chip that asks to look at a rare find is
-- RevealView's, and the cards for something new are MomentCard's and DiscoveryCard's; they go in the same column. The
-- top right is the quest cards' alone. They are apart from the rest of the HUD so that a toast can show while a screen
-- is open, along the top, though never over the screen's panel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lane = require("./Lane")
local Measure = require("../Measure")
local Motion = require("../Motion")
local New = require("../New")
local Shape = require("../components/Shape")
local SparkShop = require("../SparkShop")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local StuckChip = require("./StuckChip")
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local TouchArea = require("../components/TouchArea")
local TipChip = require("./TipChip")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local FILLS: { [string]: Theme.Fill } = {
	info = Theme.fills.blue,
	success = Theme.fills.green,
	rare = Theme.fills.gold,
	warning = Theme.fills.red,
}

-- A rare find's toast, by its variant: each in its own colour.
local VARIANT_FILLS: { [string]: Theme.Fill } = {
	shiny = { top = Color3.fromHex("#b5fbff"), bottom = Color3.fromHex("#22c3d6"), lip = Color3.fromHex("#0d6f85") },
	golden = Theme.fills.gold,
	prismatic = Theme.fills.pink,
	voidheart = Theme.fills.purple,
}

local LEAVE_SECONDS = Theme.motion.panelOut.Time + 0.02

-- The card for a find or a reward is drawn at this size, and smaller on a phone.
local CARD = { width = 420, height = 96, icon = 74, compactScale = 0.7 }
-- The size of the words along its bottom.
local PART_TEXT = 19

local function Toast(toast: () -> Store.Toast, look: Lane.Look, present: () -> boolean): any
	local first = toast()
	local icon = first.icon
	local grown = Lane.VARIANT_SCALE[first.variant or ""] or 1
	local room = Lane.toastTextWidth(look, first)
	local wide = Measure.text(first.text, look.toastText)
	local wraps = wide > room
	local height = if wraps then look.toastTall else look.toast
	-- Where it last was, which it keeps while it leaves.
	local top = 0
	local centre = 0
	local function shown(): boolean
		local now = Lane.current()
		return present() and now.toast ~= nil and not now.hidden
	end
	return New("Frame")({
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = function()
			local now = Lane.current()
			top = now.toast or top
			centre = if now.toast then now.centre else centre
			return UDim2.fromOffset(centre, top)
		end,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = Theme.colors.white,
		ZIndex = 5,
		Shape.corner(if wraps then height * 0.28 else height * 0.5),
		Shape.fill(VARIANT_FILLS[first.variant or ""] or FILLS[first.tone]),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if shown() then grown * Lane.current().scale else 0
				end,
			}, function()
				return if shown() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, look.toast * 0.22),
			PaddingRight = UDim.new(0, look.toast * 0.36),
		}),
		New("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, look.toast * 0.16),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),

		if icon then Icon({ name = icon, size = look.toast * 0.76, LayoutOrder = 1 }) else nil,
		Label({
			Text = function()
				return toast().text
			end,
			size = look.toastText,
			TextWrapped = wraps,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(0, math.ceil(math.min(wide, room)) + 2, 1, 0),
			LayoutOrder = 2,
		}),
		Label({
			Text = function()
				return Text.fill(Strings.hud.repeated, { count = toast().count })
			end,
			size = look.toastText,
			color = Theme.colors.mint,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Visible = function()
				return toast().count > 1
			end,
			New("UIScale")({
				Motion.popWhen(function()
					return toast().count
				end, 1.4),
			}),
		}),
	})
end

-- The card for a find or what was just earned, in the style of the card for something new: a picture, a title in the
-- find's colour, and what it pays in pills along the bottom. One at a time; it stays until its time is up or it's
-- tapped.
local function Card(look: Lane.Look): any
	local shownOne = Vide.source(nil :: Store.Summary?)
	Vide.effect(function()
		local summary = Store.summary()
		if summary then
			shownOne(summary)
		end
	end)
	local top = 0
	local centre = 0
	local function present(): boolean
		local now = Lane.current()
		return Lane.cardKind() == "summary" and now.card ~= nil and not now.hidden
	end
	local function variant(): string?
		local summary = shownOne()
		return if summary then summary.variant else nil
	end
	local function accent(): Color3
		local mark = Theme.variants[variant() or ""]
		return if mark then mark.text or mark.color else Theme.colors.gold
	end
	local scale = if look == Lane.COMPACT then CARD.compactScale else 1
	local text = CARD.icon + 26

	return New("TextButton")({
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = function()
			local now = Lane.current()
			top = now.card or top
			centre = if now.card then now.centre else centre
			return UDim2.fromOffset(centre, top)
		end,
		Size = UDim2.fromOffset(CARD.width, CARD.height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(present, Theme.motion.panelOut.Time),
		Activated = Store.dismissSummary,
		TouchArea.mark(),
		-- Over a rare find's rays, which it names while they turn.
		ZIndex = 6,
		-- Grows from its top edge, where it is placed.
		New("UIScale")({
			Motion.animate({
				Scale = function()
					return if present() then scale * Lane.current().scale else 0
				end,
			}, function()
				return if present() then Theme.motion.panelIn else Theme.motion.panelOut
			end),
		}),
		Shape.corner(22),
		Shape.fill(Theme.fills.panel),
		Shape.bevel(22, 0.5),
		Shape.outline(5),
		New("Frame")({
			Name = "Well",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(CARD.icon, CARD.icon),
			BackgroundColor3 = Theme.colors.track,
			Shape.corner(16),
			Shape.outline(Theme.stroke.medium),
			Icon({
				name = function()
					local summary = shownOne()
					return if summary then summary.icon else "trophy"
				end,
				size = CARD.icon - 8,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		}),
		Label({
			Name = "Title",
			Text = function()
				local summary = shownOne()
				return if summary then summary.title else ""
			end,
			size = 26,
			fit = true,
			color = accent,
			Position = UDim2.fromOffset(text, 10),
			Size = UDim2.new(1, -text - 14, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Left,
			New("UITextSizeConstraint")({ MaxTextSize = 26 }),
		}),
		-- What it paid, or what the find is worth: a pill each.
		New("Frame")({
			Name = "Parts",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(text, 50),
			Size = UDim2.new(1, -text - 12, 0, 34),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			function()
				local summary = shownOne()
				local parts: { Store.SummaryPart } = if summary then summary.parts else {}
				local pills = {}
				for index, part in parts do
					-- A line that says what something was, rather than what it paid, isn't a pill.
					local isPaid = part.icon == "coin" or part.icon == "sparks" or part.icon == "shard"
					local icon = part.icon
					local size = PART_TEXT
					if #parts == 1 then
						-- A line by itself is kept on the card.
						local room = CARD.width - text - 14 - (if icon then 40 else 0)
						local wide = Measure.text(part.text, size, if isPaid then "display" else "body")
						size = math.min(size, size * room / wide)
					end
					table.insert(
						pills,
						New("Frame")({
							Name = "Pill",
							LayoutOrder = index,
							AutomaticSize = Enum.AutomaticSize.X,
							Size = UDim2.fromOffset(0, 32),
							BackgroundColor3 = Theme.colors.white,
							BackgroundTransparency = if isPaid then 0 else 1,
							Shape.corner(Theme.radius.round),
							if isPaid then Shape.fill(Theme.fills.green) else nil,
							if isPaid then Shape.outline(Theme.stroke.medium) else nil,
							New("UIPadding")({
								PaddingLeft = UDim.new(0, if isPaid then 6 else 0),
								PaddingRight = UDim.new(0, if isPaid then 10 else 2),
							}),
							New("UIListLayout")({
								FillDirection = Enum.FillDirection.Horizontal,
								VerticalAlignment = Enum.VerticalAlignment.Center,
								Padding = UDim.new(0, 4),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
							if icon then Icon({ name = icon, size = 24, LayoutOrder = 1 }) else nil,
							Label({
								Text = part.text,
								size = size,
								color = if isPaid then Theme.colors.white else Theme.colors.muted,
								font = if isPaid then "display" else "bodyHeavy",
								AutomaticSize = Enum.AutomaticSize.X,
								Size = UDim2.fromScale(0, 1),
								LayoutOrder = 2,
							}),
						})
					)
				end
				return pills
			end,
		}),
	})
end

local function Layer(look: Lane.Look): any
	local stuckTop, stuckCentre = 0, 0
	local tipTop, tipCentre = 0, 0
	return New("Frame")({
		Name = "Notices",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Card(look),
		TipChip({
			height = look.tip,
			text = look.tipText,
			scale = function()
				local now = Lane.current()
				return if now.tip and not now.hidden then now.scale else 0
			end,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				local now = Lane.current()
				tipTop = now.tip or tipTop
				tipCentre = if now.tip then now.centre else tipCentre
				return UDim2.fromOffset(tipCentre, tipTop)
			end,
		}),
		StuckChip.View({
			height = look.stuck,
			shown = function()
				local now = Lane.current()
				return now.stuck ~= nil and not now.hidden
			end,
			scale = function()
				return Lane.current().scale
			end,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				local now = Lane.current()
				stuckTop = now.stuck or stuckTop
				stuckCentre = if now.stuck then now.centre else stuckCentre
				return UDim2.fromOffset(stuckCentre, stuckTop)
			end,
		}),
		Vide.indexes(Store.toasts, function(toast: any, _: any, present: any): any
			return Toast(toast, look, present), LEAVE_SECONDS
		end),
	})
end

return function(): any
	-- The first time something priced in Sparks can be paid for, a tip says where.
	SparkShop.watch()
	-- One thing at a time in the notices' place.
	Lane.drive()
	Vide.effect(Store.dropStaleToast)
	Vide.effect(function()
		local now = Lane.current()
		Store.holdToasts(now.hidden or (Lane.toast() ~= nil and now.toast == nil))
	end)
	return Vide.switch(Viewport.compact)({
		[true] = function()
			return Layer(Lane.COMPACT)
		end,
		[false] = function()
			return Layer(Lane.REGULAR)
		end,
	})
end
