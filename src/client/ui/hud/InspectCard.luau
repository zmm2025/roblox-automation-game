--!strict
--# selene: allow(mixed_table)
-- The one small card that says what something is: a building's name, Level and rates, a part's use and keys, an item's
-- name and rarity. Pictures and numbers more than words: what goes in, one under another, an arrow, and what comes out
-- the same way, each with its rate a minute (see FlowLayout), and keycaps beside pictures of what they do. A building of
-- the player's own that has Levels also gets an Upgrade button, with its price and what the next Level gives, that works
-- by click, tap or key. See build/Inspect for when it shows and where.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Facts = require("../../build/Facts")
local FlowLayout = require("./FlowLayout")
local Hints = require("../../input/Hints")
local Icon = require("../components/Icon")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local Measure = require("../Measure")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Shape = require("../components/Shape")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local UpgradeLine = require("./UpgradeLine")
local UpgradeOffer = require("../../build/UpgradeOffer")
local Viewport = require("../Viewport")

-- In design pixels: it goes in a ScalingRoot. Narrow enough to sit at the left edge under the cash while building.
local WIDTH = UpgradeLine.CARD
-- One in brief, over a picker on a phone: narrow enough to go between the tools and the longest quest cards.
local BRIEF_WIDTH = 260
local ICON = 40
local LINE = 22
local LINE_ICON = 20
-- The room inside the card's edges.
local ROOM = UpgradeLine.ROOM
-- The words and numbers in a line of what goes in and comes out.
local BEFORE_TEXT = 17
local RATE_TEXT = 18
local ARROW_TEXT = 22
-- The keycaps for a part in hand.
local KEY = 22
local MOST_KEYS = 3
-- The most lines it shows. Facts never makes more.
local MOST_LINES = 5
-- Smaller on a phone, where the card would otherwise cover much of the screen.
local COMPACT_SCALE = 0.7

-- The smallest words, drawn bigger on a phone so they still read at the scale above.
local function small(size: number): () -> number
	return function()
		return if Viewport.compact() then math.ceil(size * 1.2) else size
	end
end
-- The words under "Upgrade".
local givesText = small(UpgradeLine.TEXT)
-- The Pause button sits beside Upgrade. With no Upgrade button, as while building, it sits beside the name instead, this
-- big, so the card has no row with nothing in it.
local HEAD_PAUSE = 46

-- `offer` is what the Upgrade button offers, or nil for no button; `onUpgrade` is what pressing it does.
-- `paused` is whether the machine is paused, or nil for no Pause button, which `onPause` toggles.
return function(
	card: () -> Facts.Card?,
	offer: (() -> UpgradeOffer.Offer?)?,
	onUpgrade: (() -> ())?,
	paused: (() -> boolean?)?,
	onPause: (() -> ())?,
	aside: (() -> boolean)?,
	solid: (() -> boolean)?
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
	-- The words under "Upgrade": what the next Level changes, or why it can't be bought. Short of cash, the red price says
	-- so and the line still says what it would give.
	local function gives(): string
		local current = shownOffer()
		if current == nil then
			return ""
		end
		return if current.state == "locked" and current.why then current.why else current.gives
	end
	-- Where the arrow and the words on the button go: by the room that the price leaves, and whether there is a key.
	local function placed(): UpgradeLine.Place
		local current = shownOffer()
		local price = if current and current.state ~= "top" then NumberFormat.cash(current.price) else ""
		return UpgradeLine.place({
			title = Measure.text(Strings.build.offer.button, UpgradeLine.TITLE_TEXT),
			price = Measure.text(price, UpgradeLine.TITLE_TEXT),
			hasPause = pauseState() ~= nil,
			hasKey = Hints.binding("Upgrade") ~= nil,
		})
	end
	-- How tall Upgrade and Pause are: taller when those words take more than one line.
	local function buttonHeight(): number
		local size = givesText()
		local words: { number } = {}
		for _, word in string.split(gives(), " ") do
			table.insert(words, Measure.text(word, size, "bodyHeavy"))
		end
		local space = Measure.text(" ", size, "bodyHeavy")
		local lines = UpgradeLine.lines(words, space, placed().room)
		return UpgradeLine.height(lines, size)
	end
	-- Pause beside the name: there is no Upgrade button for it to sit beside.
	local function pauseInHead(): boolean
		return pauseState() ~= nil and shownOffer() == nil
	end
	local function line(index: number): Facts.Line?
		local current = card()
		return if current then current.lines[index] else nil
	end

	-- A picture and its number, the `index`th going in or coming out on a line.
	local function rateSlot(index: number, side: "inputs" | "outputs", slot: number): any
		local function one(): Facts.Rate?
			local current = line(index)
			local flow = if current then current.flow else nil
			return if flow then flow[side][slot] else nil
		end
		return New("Frame")({
			Name = `{side}{slot}`,
			BackgroundTransparency = 1,
			LayoutOrder = slot,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, FlowLayout.ICON),
			Visible = function()
				return one() ~= nil
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, FlowLayout.NUMBER_GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Icon({
				name = function()
					local current = one()
					return if current then current.icon else "coin"
				end,
				size = FlowLayout.ICON,
				LayoutOrder = 1,
			}),
			Label({
				Name = "Number",
				size = RATE_TEXT,
				LayoutOrder = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				Visible = function()
					local current = one()
					return current ~= nil and current.text ~= ""
				end,
				Text = function()
					local current = one()
					return if current then current.text else ""
				end,
				TextColor3 = function()
					local current = line(index)
					return if current and current.color then Color3.fromHex(current.color) else Theme.colors.white
				end,
			}),
		})
	end

	-- How wide each number going in or coming out on a line is: 0 for a picture without one.
	local function rateWidths(index: number, side: "inputs" | "outputs"): { number }
		local current = line(index)
		local flow = if current then current.flow else nil
		local list = {}
		for _, rate in if flow then flow[side] else {} do
			table.insert(list, Measure.text(rate.text, RATE_TEXT))
		end
		return list
	end

	-- What goes in or comes out on a line, one under another. The two sides are centred on each other. Pictures without
	-- numbers stay side by side: see FlowLayout.
	local function rateSide(index: number, side: "inputs" | "outputs"): any
		local slots = {}
		for slot = 1, FlowLayout.MOST do
			table.insert(slots, rateSlot(index, side, slot))
		end
		local function stacked(): boolean
			return FlowLayout.stacks(rateWidths(index, side))
		end
		return New("Frame")({
			Name = if side == "inputs" then "Inputs" else "Outputs",
			BackgroundTransparency = 1,
			LayoutOrder = if side == "inputs" then 10 else 30,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = function()
				return UDim2.fromOffset(0, FlowLayout.sideHeight(rateWidths(index, side)))
			end,
			Visible = function()
				return #rateWidths(index, side) > 0
			end,
			New("UIListLayout")({
				FillDirection = function()
					return if stacked() then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
				end,
				HorizontalAlignment = Enum.HorizontalAlignment.Left,
				Padding = function()
					return UDim.new(0, if stacked() then FlowLayout.ROW_GAP else FlowLayout.GAP)
				end,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			slots,
		})
	end

	-- How tall a line of what goes in and comes out is, and how much smaller it is drawn so that it stays inside the
	-- card. Its words are measured at the size they are drawn, which is bigger on a phone.
	local function flowFit(index: number): FlowLayout.Fit
		local current = line(index)
		return FlowLayout.fit({
			before = if current then Measure.text(current.text, small(BEFORE_TEXT)()) else 0,
			inputs = rateWidths(index, "inputs"),
			outputs = rateWidths(index, "outputs"),
			arrow = Measure.text(Strings.inspect.arrow, ARROW_TEXT),
		}, ROOM)
	end

	local rows = {}
	for index = 1, MOST_LINES do
		local function flowOf(): Facts.Flow?
			local current = line(index)
			return if current then current.flow else nil
		end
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
				-- Words.
				New("Frame")({
					Name = "Words",
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.new(1, 0, 0, LINE),
					Visible = function()
						return flowOf() == nil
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
						TextSize = small(17),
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
							return if current and current.color
								then Color3.fromHex(current.color)
								else Theme.colors.white
						end,
					}),
				}),
				-- What goes in, an arrow, and what comes out, each picture with its number: as tall as the taller side.
				New("Frame")({
					Name = "Flow",
					BackgroundTransparency = 1,
					Size = function()
						return UDim2.new(1, 0, 0, flowFit(index).height)
					end,
					Visible = function()
						return flowOf() ~= nil
					end,
					New("UIScale")({
						Scale = function()
							return flowFit(index).scale
						end,
					}),
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, FlowLayout.GAP),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Label({
						Name = "Before",
						size = BEFORE_TEXT,
						TextSize = small(BEFORE_TEXT),
						font = "bodyHeavy",
						LayoutOrder = 1,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						Visible = function()
							local current = line(index)
							return current ~= nil and current.text ~= ""
						end,
						Text = function()
							local current = line(index)
							return if current then current.text else ""
						end,
					}),
					Label({
						Name = "Arrow",
						Text = Strings.inspect.arrow,
						size = ARROW_TEXT,
						LayoutOrder = 20,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						color = Theme.colors.muted,
						Visible = function()
							local flow = flowOf()
							return flow ~= nil and #flow.inputs > 0 and #flow.outputs > 0
						end,
					}),
					rateSide(index, "inputs"),
					rateSide(index, "outputs"),
				}),
			})
		)
	end

	-- The keys for a part in hand: a keycap, then a picture of what it does.
	local function key(index: number): Facts.Key?
		local current = card()
		return if current and current.keys then current.keys[index] else nil
	end
	local keys = {}
	for index = 1, MOST_KEYS do
		table.insert(
			keys,
			New("Frame")({
				Name = `Key{index}`,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, KEY + 4),
				-- Not while nothing does it, such as with the gamepad's selection on the HUD.
				Visible = function()
					local current = key(index)
					return current ~= nil and (current.action == nil or Hints.binding(current.action) ~= nil)
				end,
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				KeyHint({
					action = function()
						local current = key(index)
						return if current then current.action else nil
					end,
					size = KEY,
					LayoutOrder = 1,
				}),
				New("Frame")({
					Name = "Cap",
					LayoutOrder = 1,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(KEY, KEY),
					BackgroundColor3 = Theme.colors.white,
					Visible = function()
						local current = key(index)
						return current ~= nil and current.key ~= nil
					end,
					Shape.corner(KEY * 0.3),
					Shape.outline(2),
					New("UIPadding")({ PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
					Label({
						size = KEY * 0.72,
						TextSize = small(KEY * 0.72),
						font = "bodyHeavy",
						color = Theme.colors.ink,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						Text = function()
							local current = key(index)
							return if current and current.key then current.key else ""
						end,
					}),
				}),
				Icon({
					name = function()
						local current = key(index)
						return if current then current.icon else "circle"
					end,
					size = KEY + 2,
					LayoutOrder = 2,
				}),
			})
		)
	end

	-- Pause and Resume: an icon only. Gold while it is paused, to say a press starts it again.
	local function PauseButton(props: {
		Name: string,
		LayoutOrder: number,
		Size: UDim2 | () -> UDim2,
		icon: number,
		Visible: () -> boolean,
	}): any
		return Pressable({
			Name = props.Name,
			LayoutOrder = props.LayoutOrder,
			Size = props.Size,
			radius = Theme.radius.medium,
			lip = 5,
			fill = function()
				return if pauseState() then Theme.fills.gold else Theme.fills.blue
			end,
			Visible = props.Visible,
			-- D-pad Left presses it on a gamepad.
			Selectable = false,
			onActivated = function()
				if onPause then
					onPause()
				end
			end,
			Icon({
				name = function()
					return if pauseState() then "play" else "pause"
				end,
				size = props.icon,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
			-- A gamepad's button for it, in its bottom corner, clear of the icon and of Upgrade. There is no key: a mouse
			-- presses the button itself.
			KeyHint({
				action = "PauseHere",
				size = 18,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, 2, 1, 2),
				ZIndex = 6,
			}),
		})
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
		Size = function()
			local current = card()
			return UDim2.fromOffset(if current and current.brief then BRIEF_WIDTH else WIDTH, 0)
		end,
		AutomaticSize = Enum.AutomaticSize.Y,
		-- Not in the way of a click or a tap on the world, save while `solid`.
		Active = function()
			return solid ~= nil and solid()
		end,
		-- `aside` while it steps out of the way of something that matters more for now.
		Visible = function()
			return card() ~= nil and not (aside and aside())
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
			Size = function()
				return UDim2.new(1, 0, 0, if pauseInHead() then HEAD_PAUSE else ICON)
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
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
				Size = function()
					return UDim2.new(1, -ICON - 8 - (if pauseInHead() then HEAD_PAUSE + 8 else 0), 1, 0)
				end,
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
						TextSize = small(15),
						font = "bodyHeavy",
						stroke = 2,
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
			PauseButton({
				Name = "Pause",
				LayoutOrder = 3,
				Size = UDim2.fromOffset(HEAD_PAUSE, HEAD_PAUSE),
				icon = HEAD_PAUSE // 2,
				Visible = pauseInHead,
			}),
		}),
		rows,
		-- The buttons, side by side. Only with Upgrade: Pause alone sits beside the name.
		New("Frame")({
			Name = "Buttons",
			LayoutOrder = 100,
			BackgroundTransparency = 1,
			Size = function()
				return UDim2.new(1, 0, 0, buttonHeight())
			end,
			Visible = function()
				return shownOffer() ~= nil
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, UpgradeLine.GAP),
			}),
			-- Upgrade, with its price and what it gives: pink like the Upgrade tool when it can be bought, plain when it
			-- needs more cash or an unlock (a press then says why), and grey at the top Level.
			Pressable({
				Name = "Upgrade",
				LayoutOrder = 1,
				-- D-pad Right presses it on a gamepad, so the HUD's selection never stops on it.
				Selectable = false,
				Size = function()
					return UDim2.new(1, if pauseState() ~= nil then -UpgradeLine.PAUSE - UpgradeLine.GAP else 0, 1, 0)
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
					PaddingLeft = UDim.new(0, UpgradeLine.EDGE),
					PaddingRight = UDim.new(0, UpgradeLine.EDGE),
					PaddingTop = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 4),
				}),
				-- The key, inside the button at its left, so that it covers nothing on the line above.
				KeyHint({
					action = "Upgrade",
					size = 20,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
					ZIndex = 6,
					Visible = function()
						local state = offerState()
						return state ~= nil and state ~= "top"
					end,
				}),
				Icon({
					name = "upgrade",
					size = 34,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = function()
						return UDim2.new(0, placed().arrowAt or 0, 0.5, 0)
					end,
					Visible = function()
						return placed().arrowAt ~= nil
					end,
				}),
				Label({
					Name = "Title",
					size = UpgradeLine.TITLE_TEXT,
					Text = function()
						local current = shownOffer()
						return if current and current.state == "top"
							then Strings.build.offer.top
							else Strings.build.offer.button
					end,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = function()
						return UDim2.fromOffset(placed().wordsAt, 0)
					end,
					-- Max Level has no line under it, so it takes the button's whole height and sits in the middle.
					Size = function()
						return if offerState() == "top"
							then UDim2.new(1, -placed().wordsAt, 1, 0)
							else UDim2.new(1, -placed().wordsAt, 0, UpgradeLine.TITLE)
					end,
				}),
				Label({
					Name = "Price",
					size = UpgradeLine.TITLE_TEXT,
					TextXAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.new(1, 0, 0, UpgradeLine.TITLE),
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
							return Theme.colors.short
						end
						return if state == "locked" then Theme.colors.muted else Theme.colors.gold
					end,
				}),
				Label({
					Name = "Gives",
					size = UpgradeLine.TEXT,
					TextSize = givesText,
					font = "bodyHeavy",
					stroke = 2,
					TextXAlignment = Enum.TextXAlignment.Left,
					-- Never cut or drawn smaller: on to another line, which buttonHeight leaves room for.
					TextWrapped = true,
					Position = function()
						return UDim2.fromOffset(placed().wordsAt, UpgradeLine.TITLE)
					end,
					Size = function()
						return UDim2.new(1, -placed().wordsAt, 1, -UpgradeLine.TITLE)
					end,
					Text = gives,
					color = function()
						return if offerState() == "locked" then Theme.colors.short else Theme.colors.white
					end,
				}),
			}),
			-- Pause and Resume, beside Upgrade.
			PauseButton({
				Name = "Pause",
				LayoutOrder = 2,
				Size = UDim2.new(0, UpgradeLine.PAUSE, 1, 0),
				icon = UpgradeLine.BUTTON // 2,
				Visible = function()
					return pauseState() ~= nil
				end,
			}),
		}),
		New("Frame")({
			Name = "Keys",
			BackgroundTransparency = 1,
			LayoutOrder = 99,
			Size = UDim2.new(1, 0, 0, KEY + 6),
			Visible = function()
				local current = card()
				return current ~= nil and current.keys ~= nil and #current.keys > 0
			end,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			keys,
		}),
	}) :: Frame
end
