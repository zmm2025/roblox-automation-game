--!strict
--# selene: allow(mixed_table)
-- The one small card that says what something is: a building's name, Level and rates, a part's use and keys, an item's
-- name and rarity. A building of the player's own that has Levels also gets an Upgrade button, with its price and what
-- the next Level gives, that works by click, tap or key. See build/Inspect for when it shows and where.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Facts = require("../../build/Facts")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Shape = require("../components/Shape")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local UpgradeOffer = require("../../build/UpgradeOffer")
local Viewport = require("../Viewport")

-- In design pixels: it goes in a ScalingRoot. Narrow enough to sit at the left edge under the cash while building.
local WIDTH = 300
local ICON = 40
local LINE = 22
local LINE_ICON = 20
-- The most lines it shows. Facts never makes more.
local MOST_LINES = 7
-- Smaller on a phone, where the card would otherwise cover much of the screen.
local COMPACT_SCALE = 0.7
-- The Upgrade button: as tall as a finger needs on a phone, after the scale above.
local BUTTON = 62
local PAUSE = 52
-- Between the buttons.
local GAP = 6

-- `offer` is what the Upgrade button offers, or nil for no button; `onUpgrade` is what pressing it does. `paused` is
-- whether the machine is paused, or nil for no Pause button, which `onPause` toggles.
return function(
	card: () -> Facts.Card?,
	offer: (() -> UpgradeOffer.Offer?)?,
	onUpgrade: (() -> ())?,
	paused: (() -> boolean?)?,
	onPause: (() -> ())?
): Frame
	local function pauseState(): boolean?
		return if paused and card() then paused() else nil
	end
	local function shownOffer(): UpgradeOffer.Offer?
		return if offer and card() then offer() else nil
	end
	local function offerState(): UpgradeOffer.State?
		local current = shownOffer()
		return if current then current.state else nil
	end
	local function line(index: number): Facts.Line?
		local current = card()
		return if current then current.lines[index] else nil
	end

	local rows = {}
	for index = 1, MOST_LINES do
		table.insert(
			rows,
			New("Frame")({
				Name = `Line{index}`,
				BackgroundTransparency = 1,
				LayoutOrder = 10 + index,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, LINE),
				Visible = function()
					return line(index) ~= nil
				end,
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
				}),
				Icon({
					name = function()
						local current = line(index)
						return if current and current.item then current.item else "coin"
					end,
					size = LINE_ICON,
					LayoutOrder = 1,
					Visible = function()
						local current = line(index)
						return current ~= nil and current.item ~= nil
					end,
				}),
				Label({
					Name = "Words",
					size = 17,
					font = "body",
					LayoutOrder = 2,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextWrapped = true,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = function()
						local current = line(index)
						local beside = if current and current.item then LINE_ICON + 6 else 0
						return UDim2.new(1, -beside, 0, LINE)
					end,
					Text = function()
						local current = line(index)
						return if current then current.text else ""
					end,
					TextColor3 = function()
						local current = line(index)
						return if current and current.color then Color3.fromHex(current.color) else Theme.colors.white
					end,
				}),
			})
		)
	end

	local function tagColor(): Color3
		local current = card()
		if current and current.rarity and Theme.rarities[current.rarity] then
			return Theme.rarities[current.rarity].color
		end
		return if current and current.tagColor then Color3.fromHex(current.tagColor) else Theme.colors.muted
	end

	-- Sized to what it says, so not a Panel, whose contents fill it.
	return New("Frame")({
		Name = "InspectCard",
		BackgroundColor3 = Theme.colors.white,
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		-- Never in the way of a click or a tap on the world.
		Active = false,
		Visible = function()
			return card() ~= nil
		end,
		Shape.corner(Theme.radius.medium),
		Shape.fill(Theme.fills.panelDeep),
		Shape.outline(Theme.stroke.medium),
		New("UIScale")({
			Scale = function()
				return if Viewport.compact() then COMPACT_SCALE else 1
			end,
		}),
		New("UIPadding")({
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 10),
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}),

		New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }),
		New("Frame")({
			Name = "Head",
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, ICON),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
			}),
			Icon({
				name = function()
					local current = card()
					return if current and current.icon then current.icon else "coin"
				end,
				size = ICON,
				LayoutOrder = 1,
			}),
			New("Frame")({
				Name = "Names",
				BackgroundTransparency = 1,
				LayoutOrder = 2,
				Size = UDim2.new(1, -ICON - 8, 1, 0),
				Label({
					Name = "Title",
					size = 22,
					TextXAlignment = Enum.TextXAlignment.Left,
					-- The whole height, in the middle, when there's no tag under it.
					Size = function()
						local current = card()
						return UDim2.fromScale(1, if current and current.tag then 0.55 else 1)
					end,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Text = function()
						local current = card()
						return if current then current.title else ""
					end,
				}),
				New("Frame")({
					Name = "Tag",
					BackgroundTransparency = 1,
					Position = UDim2.fromScale(0, 0.58),
					Size = UDim2.fromScale(1, 0.42),
					Visible = function()
						local current = card()
						return current ~= nil and current.tag ~= nil
					end,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
					}),
					-- A rarity always shows its symbol with its colour.
					Icon({
						name = function()
							local current = card()
							local rarity = current and current.rarity and Theme.rarities[current.rarity]
							return if rarity then rarity.symbol else "circle"
						end,
						size = 15,
						LayoutOrder = 1,
						Visible = function()
							local current = card()
							return current ~= nil and current.rarity ~= nil
						end,
					}),
					Label({
						Name = "Words",
						size = 15,
						font = "bodyHeavy",
						LayoutOrder = 2,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = tagColor,
						Text = function()
							local current = card()
							return if current and current.tag then current.tag else ""
						end,
					}),
				}),
			}),
		}),
		rows,
		-- The buttons, side by side.
		New("Frame")({
			Name = "Buttons",
			LayoutOrder = 100,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, BUTTON),
			Visible = function()
				return shownOffer() ~= nil or pauseState() ~= nil
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, GAP),
			}),
			-- Upgrade, with its price and what it gives: pink like the Upgrade tool when it can be bought, plain when it
			-- needs more cash or an unlock (a press then says why), and grey at the top Level.
			Pressable({
				Name = "Upgrade",
				LayoutOrder = 1,
				Size = function()
					return if pauseState() ~= nil
						then UDim2.new(1, -PAUSE - GAP, 0, BUTTON)
						else UDim2.new(1, 0, 0, BUTTON)
				end,
				radius = Theme.radius.medium,
				lip = 5,
				fill = function()
					return if offerState() == "buy" then Theme.fills.pink else Theme.fills.panel
				end,
				disabled = function()
					return offerState() == "top"
				end,
				breathe = function()
					return offerState() == "buy"
				end,
				Visible = function()
					return shownOffer() ~= nil
				end,
				onActivated = function()
					if onUpgrade then
						onUpgrade()
					end
				end,
				New("UIPadding")({
					PaddingLeft = UDim.new(0, 10),
					PaddingRight = UDim.new(0, 10),
					PaddingTop = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 4),
				}),
				Icon({
					name = "upgrade",
					size = 34,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
				}),
				Label({
					Name = "Title",
					size = 22,
					Text = function()
						local current = shownOffer()
						return if current and current.state == "top"
							then Strings.build.offer.top
							else Strings.build.offer.button
					end,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(42, 0),
					Size = UDim2.new(1, -42, 0.55, 0),
				}),
				Label({
					Name = "Price",
					size = 24,
					TextXAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.fromScale(1, 0.55),
					Visible = function()
						local current = shownOffer()
						return current ~= nil and current.state ~= "top"
					end,
					Text = function()
						local current = shownOffer()
						return if current then NumberFormat.cash(current.price) else ""
					end,
					color = function()
						local state = offerState()
						if state == "short" then
							return Theme.colors.danger
						end
						return if state == "locked" then Theme.colors.muted else Theme.colors.gold
					end,
				}),
				Label({
					Name = "Gives",
					size = 15,
					font = "bodyHeavy",
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Position = UDim2.new(0, 42, 0.55, 0),
					Size = UDim2.new(1, -42, 0.45, 0),
					Text = function()
						local current = shownOffer()
						if current == nil then
							return ""
						end
						-- Short of cash, the red price says so and the line still says what it would give.
						return if current.state == "locked" and current.why then current.why else current.gives
					end,
					color = function()
						return if offerState() == "locked" then Theme.colors.danger else Theme.colors.white
					end,
				}),
				KeyHint({
					action = "UpgradeHere",
					size = 20,
					Position = UDim2.fromOffset(-16, -12),
					ZIndex = 6,
					Visible = function()
						local state = offerState()
						return state ~= nil and state ~= "top"
					end,
				}),
			}),
			-- Pause and Resume: an icon only, beside Upgrade. Gold while it is paused, to say a press starts it again.
			Pressable({
				Name = "Pause",
				LayoutOrder = 2,
				Size = UDim2.fromOffset(PAUSE, BUTTON),
				radius = Theme.radius.medium,
				lip = 4,
				fill = function()
					return if pauseState() then Theme.fills.gold else Theme.fills.blue
				end,
				Visible = function()
					return pauseState() ~= nil
				end,
				onActivated = function()
					if onPause then
						onPause()
					end
				end,
				Icon({
					name = function()
						return if pauseState() then "play" else "pause"
					end,
					size = 30,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
			}),
		}),
		Label({
			Name = "Foot",
			size = 14,
			font = "body",
			LayoutOrder = 99,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.colors.muted,
			Visible = function()
				local current = card()
				return current ~= nil and current.foot ~= nil
			end,
			Text = function()
				local current = card()
				return if current and current.foot then current.foot else ""
			end,
		}),
	}) :: Frame
end
