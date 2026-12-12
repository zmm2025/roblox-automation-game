--!strict
--# selene: allow(mixed_table)
-- Recipes: every item as a picture card, and the recipe of the one picked. It opens on what the current quest asks
-- for. A recipe shows what goes in, the machine, how many come out and what one sells for; tapping an ingredient, or
-- something it goes into, shows that one's recipe, and Back goes back. Items the player can't know about yet are dark
-- shapes with a hint at how to find them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../../play/Cues")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Motion = require("../Motion")
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local RecipeBook = require(ReplicatedStorage.Shared.rules.RecipeBook)
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Wording = require("../Wording")

local REGULAR = {
	pad = 14,
	card = 84,
	cardHeight = 100,
	cardIcon = 58,
	cardName = 13,
	gap = 8,
	pane = 520,
	big = 96,
	name = 34,
	text = 20,
	small = 16,
	way = 96,
	wayIcon = 58,
	back = 46,
	use = 50,
}
local COMPACT = {
	pad = 8,
	card = 54,
	cardHeight = 56,
	cardIcon = 42,
	cardName = 0,
	gap = 5,
	pane = 400,
	big = 50,
	name = 20,
	text = 13,
	small = 11,
	way = 58,
	wayIcon = 38,
	back = 34,
	use = 36,
}

-- A card or ingredient the player can't know about yet.
local DARK: Theme.Fill =
	{ top = Color3.fromHex("#2a2050"), bottom = Color3.fromHex("#1b1438"), lip = Color3.fromHex("#0f0a24") }
local SILHOUETTE = Color3.fromHex("#0c0820")

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	local compact = layout == COMPACT

	-- What the player knows: found in the Codex, or on a layer they have reached. Gems stay dark until found, as in the
	-- Codex.
	local known = Vide.derive(function()
		local reached = math.max(Store.deepestFloor(), 1)
		local byItem: { [string]: boolean } = {}
		for _, page in Codex.pages(Store.codexBook(), reached) do
			for _, card in page.cards do
				local item = Lookup.items[card.item]
				byItem[card.item] = card.known or (item.layer <= reached and item.kind ~= "gem")
			end
		end
		return byItem
	end)
	local function knows(item: string): boolean
		return known()[item] == true
	end

	local quest = Vide.untrack(Store.order)
	local selected = Vide.source(RecipeBook.opening(Vide.untrack(Store.recipeFocus), quest))
	Store.recipeFocus(nil)
	-- Where the player has been, for Back.
	local history = Vide.source({} :: { string })

	local function show(item: string)
		local now = Vide.untrack(selected)
		if now == item then
			return
		end
		local list = table.clone(Vide.untrack(history))
		table.insert(list, now)
		history(list)
		selected(item)
		Cues.play("CodexSelect")
	end
	local function back()
		local list = table.clone(Vide.untrack(history))
		local last = table.remove(list)
		if last then
			history(list)
			selected(last)
			Cues.play("CodexSelect")
		end
	end

	-- The grid ----------------------------------------------------------------------------------------------------

	local function Card(item: string, index: number): any
		return Pressable({
			Name = item,
			LayoutOrder = index,
			radius = layout.card * 0.18,
			lip = if compact then 3 else 5,
			fill = function()
				return if knows(item) then Theme.fills.panelDeep else DARK
			end,
			strokeColor = function()
				return if selected() == item then Theme.colors.gold else Theme.colors.ink
			end,
			stroke = Theme.stroke.thick,
			Size = UDim2.fromOffset(layout.card, layout.cardHeight),
			onActivated = function()
				show(item)
			end,
			Icon({
				name = item,
				size = layout.cardIcon,
				imageColor = function()
					return if knows(item) then Color3.new(1, 1, 1) else SILHOUETTE
				end,
				AnchorPoint = Vector2.new(0.5, if layout.cardName > 0 then 0 else 0.5),
				Position = if layout.cardName > 0
					then UDim2.new(0.5, 0, 0, layout.cardHeight * 0.07)
					else UDim2.fromScale(0.5, 0.5),
			}),
			if layout.cardName > 0
				then Label({
					Name = "Name",
					Text = function()
						return if knows(item) then Wording.item(item) else Strings.recipes.unknown
					end,
					size = layout.cardName,
					fit = true,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -8),
					Size = UDim2.new(1, -8, 0, layout.cardName + 2),
				})
				else nil,
		})
	end

	local cards = {}
	for index, item in Content.items do
		table.insert(cards, Card(item.id, index))
	end

	local gridWidth = UDim2.new(1, -layout.pane - layout.pad, 1, -layout.pad)
	local grid = New("ScrollingFrame")({
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, layout.pad * 0.5),
		Size = gridWidth,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = if compact then 6 else 8,
		ScrollBarImageColor3 = Theme.colors.muted,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		New("UIPadding")({
			PaddingLeft = UDim.new(0, layout.pad),
			PaddingRight = UDim.new(0, layout.pad),
			PaddingTop = UDim.new(0, layout.gap),
			PaddingBottom = UDim.new(0, layout.gap),
		}),
		New("UIGridLayout")({
			CellSize = UDim2.fromOffset(layout.card, layout.cardHeight),
			CellPadding = UDim2.fromOffset(layout.gap, layout.gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		cards,
	})

	-- The recipe --------------------------------------------------------------------------------------------------

	local page = Vide.derive(function()
		return RecipeBook.page(selected(), Store.recipes())
	end)

	-- An item in a recipe: its picture, how many, and a tap to see its own recipe.
	local function Ingredient(item: string, count: number, order: number, tappable: boolean): any
		local isKnown = knows(item)
		local size = layout.wayIcon
		local face = {
			Name = item,
			LayoutOrder = order,
			Size = UDim2.fromOffset(size, size),
			Icon({
				name = item,
				size = size * 0.82,
				imageColor = if isKnown then Color3.new(1, 1, 1) else SILHOUETTE,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
			if count > 1
				then Label({
					Name = "Count",
					Text = `x{count}`,
					size = layout.text,
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.new(1, 4, 1, 4),
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.text + 2),
					ZIndex = 4,
				})
				else nil,
		}
		if not tappable then
			-- What comes out: the item itself, framed in gold.
			face.BackgroundColor3 = Theme.colors.white
			table.insert(face, Shape.corner(size * 0.22))
			table.insert(face, Shape.fill(Theme.fills.panel))
			table.insert(face, Shape.outline(Theme.stroke.thick, Theme.colors.gold))
			return New("Frame")(face)
		end
		face.radius = size * 0.22
		face.lip = if compact then 2 else 4
		face.fill = if isKnown then Theme.fills.panel else DARK
		face.stroke = Theme.stroke.medium
		face.tooltip = if isKnown then Wording.item(item) else Strings.recipes.unknown
		face.onActivated = function()
			show(item)
		end
		return Pressable(face)
	end

	local function Sign(text: string, order: number): any
		return Label({
			Name = "Sign",
			Text = text,
			size = layout.text * 1.2,
			color = Theme.colors.muted,
			LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.wayIcon),
		})
	end

	-- The machine or tools that do it, with the first one's name under it.
	local function Makers(by: { string }, order: number): any
		local icons = {}
		for index, id in by do
			table.insert(icons, Icon({ name = id, size = layout.wayIcon * 0.8, LayoutOrder = index }))
		end
		return New("Frame")({
			Name = "Makers",
			LayoutOrder = order,
			BackgroundColor3 = Theme.colors.white,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.wayIcon),
			Shape.corner(layout.wayIcon * 0.22),
			Shape.fill(Theme.fills.orange),
			Shape.outline(Theme.stroke.medium),
			New("UIPadding")({ PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			icons,
		})
	end

	-- One way to get it, as a row: what goes in, the machine, and what comes out.
	local function Way(way: RecipeBook.Way, item: string, order: number): any
		local parts: { any } = {}
		local at = 0
		local function add(part: any)
			at += 1
			part.LayoutOrder = at
			table.insert(parts, part)
		end
		for index, input in way.inputs do
			if index > 1 then
				add(Sign("+", 0))
			end
			add(Ingredient(input.item, input.count, 0, true))
		end
		if #way.inputs > 0 then
			add(Sign("→", 0))
		end
		add(Makers(way.by, 0))
		add(Sign("→", 0))
		add(Ingredient(item, way.count, 0, false))

		local note: string
		if way.kind == "dig" then
			note = Strings.recipes.dig
		elseif way.kind == "crack" then
			note = Text.fill(Strings.recipes.chance, { percent = string.format("%.1f", (way.chance or 0) / 10) })
		else
			note = Text.fill(Strings.recipes.madeIn, { machine = Wording.building(way.by[1]) })
		end
		if way.boosted then
			note = `{Strings.recipes.boosted} · {note}`
		end

		return New("Frame")({
			Name = `Way{order}`,
			LayoutOrder = 10 + order,
			BackgroundColor3 = Theme.colors.white,
			BackgroundTransparency = 0.9,
			Size = UDim2.new(1, 0, 0, layout.way + layout.small + 4),
			Shape.corner(layout.way * 0.18),
			Label({
				Name = "Note",
				Text = note,
				size = layout.small,
				font = "bodyHeavy",
				color = if way.boosted then Theme.colors.gold else Theme.colors.muted,
				Position = UDim2.fromOffset(8, 3),
				Size = UDim2.new(1, -16, 0, layout.small + 2),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			New("Frame")({
				Name = "Row",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, layout.small + 4),
				Size = UDim2.new(1, 0, 0, layout.way),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, if compact then 4 else 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				parts,
			}),
		})
	end

	-- What goes in the pane below the item's name, made again whenever the item changes.
	-- What the page says, drawn again for each item. It reads the page, then builds untracked, as a reactive scope
	-- can't make new ones.
	local function drawDetails(now: RecipeBook.Page, isKnown: boolean): { any }
		local item = now.item
		if not isKnown then
			return {
				Label({
					Name = "Hint",
					LayoutOrder = 10,
					Text = Wording.findHint(item),
					size = layout.text,
					font = "bodyHeavy",
					color = Theme.colors.muted,
					TextWrapped = true,
					Size = UDim2.new(1, 0, 0, layout.text * 2 + 8),
				}),
			}
		end
		local list: { any } = {}
		for index, way in now.ways do
			table.insert(list, Way(way, item, index))
		end
		if #now.uses > 0 then
			local uses = {}
			for index, use in now.uses do
				table.insert(uses, Ingredient(use, 1, index, true))
			end
			table.insert(
				list,
				Label({
					Name = "UsedIn",
					LayoutOrder = 50,
					Text = Strings.recipes.usedIn,
					size = layout.small,
					font = "bodyHeavy",
					color = Theme.colors.muted,
					Size = UDim2.new(1, 0, 0, layout.small + 2),
					TextXAlignment = Enum.TextXAlignment.Left,
				})
			)
			table.insert(
				list,
				New("Frame")({
					Name = "Uses",
					LayoutOrder = 51,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, layout.wayIcon),
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					uses,
				})
			)
		end
		return list
	end

	local headerHeight = math.max(layout.big, layout.back)
	local pane = New("ScrollingFrame")({
		Name = "Pane",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -layout.pad, 0, layout.pad * 0.5),
		Size = UDim2.new(0, layout.pane, 1, -layout.pad * 1.5),
		BackgroundColor3 = Theme.colors.white,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.colors.muted,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Selectable = false,
		Shape.corner(layout.card * 0.22),
		Shape.fill(Theme.fills.panelDeep),
		Shape.outline(Theme.stroke.medium),
		New("UIPadding")({
			PaddingLeft = UDim.new(0, layout.gap),
			PaddingRight = UDim.new(0, layout.gap),
			PaddingTop = UDim.new(0, layout.gap),
			PaddingBottom = UDim.new(0, layout.gap),
		}),
		New("UIListLayout")({
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, layout.gap * 0.8),
		}),

		-- Back, the item's picture, its name and what it sells for.
		New("Frame")({
			Name = "Header",
			LayoutOrder = 1,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, headerHeight),
			Pressable({
				Name = "Back",
				radius = layout.back * 0.25,
				lip = if compact then 3 else 4,
				fill = Theme.fills.blue,
				Visible = function()
					return #history() > 0
				end,
				tooltip = Strings.recipes.back,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 0.5),
				Size = UDim2.fromOffset(layout.back * 1.9, layout.back),
				onActivated = back,
				Label({
					Text = Strings.recipes.back,
					size = layout.text,
					fit = true,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.8, 0.6),
				}),
			}),
			New("Frame")({
				Name = "Picture",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, layout.back * 1.9 + layout.gap, 0.5, 0),
				Size = UDim2.fromOffset(layout.big, layout.big),
				New("UIScale")({ Motion.popWhen(selected, 1.12) }),
				function()
					local item = selected()
					local tint = if knows(item) then Color3.new(1, 1, 1) else SILHOUETTE
					return Vide.untrack(function()
						return Icon({ name = item, size = layout.big, imageColor = tint })
					end)
				end,
			}),
			Label({
				Name = "ItemName",
				Text = function()
					return if knows(selected()) then Wording.item(selected()) else Strings.recipes.unknown
				end,
				size = layout.name,
				fit = true,
				Position = UDim2.fromOffset(layout.back * 1.9 + layout.big + layout.gap * 2, 0),
				Size = UDim2.new(1, -(layout.back * 1.9 + layout.big + layout.gap * 2), 0.55, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			Label({
				Name = "Value",
				Text = function()
					if not knows(selected()) then
						return ""
					end
					return Text.fill(Strings.recipes.value, { cash = NumberFormat.cash(page().value) })
				end,
				size = layout.text,
				font = "bodyHeavy",
				color = Theme.colors.gold,
				Position = UDim2.new(0, layout.back * 1.9 + layout.big + layout.gap * 2, 0.55, 0),
				Size = UDim2.new(1, -(layout.back * 1.9 + layout.big + layout.gap * 2), 0.4, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		}),
		function()
			local now = page()
			local isKnown = knows(now.item)
			return Vide.untrack(function()
				return drawDetails(now, isKnown)
			end)
		end,
	})

	return New("Frame")({
		Name = "Recipes",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		grid,
		pane,
	})
end
