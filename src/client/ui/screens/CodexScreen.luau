--!strict
--# selene: allow(mixed_table)
-- The Collection: every item in the game, a page for each layer, with the variants of each that have been found. Items
-- that haven't been found are dark shapes, and layers that haven't been reached are locked. What has been found and not
-- claimed glows; tapping it claims it, and Sparks fly to the count of them. Picking an item shows its page on the right:
-- first how to get it, read left to right (what goes in, the machine, what comes out), then what it goes into, then its
-- variants. Tapping something in a recipe goes to its page, and Back comes back. Recipes are never a secret: see
-- RecipeBook.seen. Everything it shows comes from what the server says was found and claimed.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Anchors = require("../Anchors")
local Badge = require("../components/Badge")
local Codex = require(ReplicatedStorage.Shared.rules.Codex)
local Content = require(ReplicatedStorage.Shared.content.Content)
local Cues = require("../../play/Cues")
local Icon = require("../components/Icon")
local ItemModel = require("../components/ItemModel")
local Label = require("../components/Label")
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Motion = require("../Motion")
local Net = require(ReplicatedStorage.Net)
local New = require("../New")
local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Pressable = require("../components/Pressable")
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local RecipeBook = require(ReplicatedStorage.Shared.rules.RecipeBook)
local ProgressBar = require("../components/ProgressBar")
local ScrollBox = require("../components/ScrollBox")
local Selection = require("../components/Selection")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)
local SparkShop = require("../SparkShop")
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local TouchArea = require("../components/TouchArea")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local Wording = require("../Wording")

local REGULAR = {
	pad = 14,
	header = 74,
	title = 30,
	small = 17,
	bar = 22,
	barWidth = 330,
	claimAll = 190,
	funds = 30,
	pane = 430,
	card = 96,
	cardHeight = 118,
	cardIcon = 62,
	cardName = 14,
	chip = 24,
	chipText = 14.88,
	pip = 17,
	gap = 10,
	strip = 54,
	layerTitle = 24,
	big = 96,
	name = 30,
	-- A variant's row: how tall it is, how tall its chip and reward are drawn as if it were, and its words.
	rowTall = 34,
	row = 34,
	rowText = 18,
	back = 40,
	wayIcon = 58,
	wayColumn = 70,
	wayGap = 4,
	wayNote = 18,
	wayCount = 18,
	sign = 40,
	partName = 13,
	useIcon = 48,
}
local COMPACT = {
	pad = 8,
	header = 44,
	title = 19,
	small = 13,
	bar = 14,
	barWidth = 190,
	claimAll = 118,
	funds = 20,
	pane = 300,
	card = 62,
	cardHeight = 70,
	cardIcon = 40,
	cardName = 0,
	chip = 20,
	chipText = 13,
	pip = 11,
	gap = 6,
	strip = 34,
	layerTitle = 15,
	big = 54,
	name = 19,
	-- Tall enough for a thumb.
	rowTall = 50,
	row = 34,
	rowText = 13,
	back = 28,
	wayIcon = 38,
	wayColumn = 54,
	wayGap = 2,
	wayNote = 13,
	wayCount = 13,
	sign = 26,
	partName = 13,
	useIcon = 34,
}

-- The tile behind something not found yet: one flat slate, which leaves colour and shine to what has been found, and just
-- light enough for a dark shape to be seen on it.
local SLATE = Color3.fromHex("#59608F")
local UNFOUND: Theme.Fill = { top = SLATE, bottom = SLATE, lip = Theme.fills.disabled.lip }
-- How see-through a family's strip is, and its edge: enough to group the cards, not enough to compete with them.
local FAMILY_FILL = 0.72
local FAMILY_EDGE = 0.15
-- Room round a family's cards, in pixels, with more on top for the reward tag that sits over a card's corner.
local FAMILY_INSET = 10
local FAMILY_TOP = 18
-- How far in from its box's inset an item's page is.
local PANE_PAD = 3

-- How thick a finished layer's gold frame is.
local FINISHED_EDGE = 5

-- A layer that hasn't been reached.
local LOCKED: Theme.Fill =
	{ top = Color3.fromHex("#3d3263"), bottom = Color3.fromHex("#271f45"), lip = Color3.fromHex("#150A2B") }
-- What a dark shape of something not found yet is tinted.
local SILHOUETTE = Color3.fromHex("#0c0820")
-- The mark of a variant not found yet, on the card of an item that has been.
local MISSING = Theme.fills.disabled.top:Lerp(Theme.colors.muted, 0.5)
-- The plain variant's mark.
local PLAIN: Theme.Rarity = { color = Color3.fromHex("#f2ecff"), symbol = "circle" }
-- How long one pulse of a variant's glow takes, how much it grows, and how see-through its glow is at its faintest and
-- its brightest.
local PULSE_SECONDS = 1.1
local PULSE_GROW = 0.18
local GLOW_FAINT = 0.78
local GLOW_BRIGHT = 0.42
-- How long a claim waits for the server before its card can be tapped again.
local CLAIM_SECONDS = 2
-- The most cards Sparks fly from when everything is claimed at once.
local MOST_BURSTS = 12

local function markOf(variant: string): Theme.Rarity
	return Theme.variants[variant] or PLAIN
end

local function variantName(variant: string): string
	if variant == Lookup.PLAIN then
		return Strings.codex.plain
	end
	return (Strings.variants :: any)[variant].name
end

-- Where Codex luck is unlocked: a layer, and a quest on it.
local function luckQuest(): (number, number)
	for layer, quests in Content.quests do
		for number, quest in quests do
			for _, unlock in quest.unlocks :: { any } do
				if unlock.kind == "codexLuck" then
					return layer, number
				end
			end
		end
	end
	return 1, 1
end

-- The middle of something on the screen, in pixels.
local function centre(object: GuiObject): Vector2
	return object.AbsolutePosition + object.AbsoluteSize / 2
end

return function(): any
	local layout = if Vide.untrack(Viewport.compact) then COMPACT else REGULAR
	local compact = layout == COMPACT

	-- The layers that are open, as far as the player has got.
	local function reached(): number
		return math.max(Store.deepestFloor(), 1)
	end
	local pages = Vide.derive(function()
		return Codex.pages(Store.codexBook(), reached())
	end)
	local cards = Vide.derive(function()
		local byItem: { [string]: Codex.Card } = {}
		for _, page in pages() do
			for _, card in page.cards do
				byItem[card.item] = card
			end
		end
		return byItem
	end)
	local function counts(): (number, number)
		return Codex.count(Store.codexBook())
	end

	-- Whether anything of an item has been found.
	local function isKnown(item: string): boolean
		local card = cards()[item]
		return card ~= nil and card.known
	end

	-- What the current quests ask for by name, as a key that only changes when they ask for something else.
	local askedKey = Vide.derive(function()
		local order, rush = Store.order(), Store.rush()
		return `{if order then order.itemId else ""}|{if rush then rush.item else ""}`
	end)
	local knowledge = Vide.derive(function(): RecipeBook.Knowledge
		local found: { [string]: boolean } = {}
		for item, card in cards() do
			found[item] = card.known
		end
		local order, rush = string.match(askedKey(), "^(.*)|(.*)$")
		return { found = found, reached = reached(), asked = RecipeBook.asked({ order, rush }) }
	end)
	-- What the player may see of an item: its name and recipe, and whether it is in colour.
	local function seen(item: string): RecipeBook.Seen
		return RecipeBook.seen(item, knowledge())
	end

	-- Variants just claimed, by `item|variant`, until the server says so.
	local claiming = Vide.source({} :: { [string]: number })
	Vide.effect(function()
		Store.codexBook()
		claiming({})
	end)
	-- Whether one variant of an item, by its place in Content.variants, has been found and not claimed yet.
	local function claimableAt(item: string, index: number): boolean
		local card = cards()[item]
		local mark = if card then card.marks[index] else nil
		if mark == nil or not mark.found or mark.claimed then
			return false
		end
		local since = claiming()[`{item}|{mark.variant}`]
		return since == nil or os.clock() - since >= CLAIM_SECONDS
	end
	local function unclaimedOf(item: string): number
		local count = 0
		for index in Content.variants do
			if claimableAt(item, index) then
				count += 1
			end
		end
		return count
	end

	-- One beat for every glowing variant, from 0 to 1 and back, so that they all pulse together. Still with reduced
	-- motion.
	local pulse = Vide.source(0.5)
	Vide.effect(function()
		if Comfort.still() then
			return
		end
		local start = os.clock()
		local connection = RunService.PreRender:Connect(function()
			pulse((1 - math.cos((os.clock() - start) * math.pi * 2 / PULSE_SECONDS)) / 2)
		end)
		Vide.cleanup(function()
			connection:Disconnect()
		end)
	end)

	-- The item in the pane: the one asked for, or else the first with something to claim, or the first found.
	local function firstChoice(): string
		local focus = Vide.untrack(Store.codexFocus)
		if focus and Lookup.items[focus] then
			return focus
		end
		local unclaimed = Codex.unclaimed(Vide.untrack(Store.codexBook))
		if unclaimed[1] then
			return unclaimed[1].item
		end
		for _, item in Content.items do
			local card = Vide.untrack(cards)[item.id]
			if card and card.known then
				return item.id
			end
		end
		return Content.items[1].id
	end
	local selected = Vide.source(firstChoice())
	Store.codexFocus(nil)
	-- The pages gone through by tapping what is in a recipe, for Back.
	local history = Vide.source({} :: { string })

	local buttons: { [string]: GuiObject } = {}
	local grid: ScrollingFrame? = nil
	local paneFrame: ScrollingFrame?

	-- Scrolls the grid so that an item's card is in sight.
	local function scrollTo(item: string)
		local button: GuiObject? = buttons[item]
		local frame = grid
		if button == nil or not button.Parent or frame == nil then
			return
		end
		local top = button.AbsolutePosition.Y - frame.AbsolutePosition.Y + frame.CanvasPosition.Y
		local view = frame.CanvasPosition.Y
		if top < view or top + button.AbsoluteSize.Y > view + frame.AbsoluteSize.Y then
			frame.CanvasPosition = Vector2.new(0, math.max(top - frame.AbsoluteSize.Y * 0.3, 0))
		end
	end

	-- Goes to an item's page from something on another page, so that Back comes back.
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
		if paneFrame then
			paneFrame.CanvasPosition = Vector2.zero
		end
		scrollTo(item)
	end
	local function back()
		local list = table.clone(Vide.untrack(history))
		local last = table.remove(list)
		if last then
			history(list)
			selected(last)
			Cues.play("CodexSelect")
			if paneFrame then
				paneFrame.CanvasPosition = Vector2.zero
			end
			scrollTo(last)
		end
	end
	-- Asked to show an item while open, such as by the quest card or a discovery's card.
	Vide.effect(function()
		local focus = Store.codexFocus()
		if focus and Lookup.items[focus] then
			Vide.untrack(function()
				show(focus)
			end)
			task.defer(function()
				Store.codexFocus(nil)
			end)
		end
	end)

	-- Claims one variant of an item, by its place in Content.variants, and sends its Sparks flying from where it was
	-- tapped to the count. Says whether there was anything to claim.
	local function claim(item: string, index: number, from: GuiObject?): boolean
		if not Vide.untrack(function()
			return claimableAt(item, index)
		end) then
			return false
		end
		local variant = Content.variants[index].id
		Net.ClaimReward.fire({ item = item, variant = variant })
		local sparks = Progress.claimSparks(variant)
		local updated = table.clone(Vide.untrack(claiming))
		updated[`{item}|{variant}`] = os.clock()
		claiming(updated)
		-- If the server didn't take it, it glows again.
		task.delay(CLAIM_SECONDS + 0.05, function()
			claiming(table.clone(Vide.untrack(claiming)))
		end)
		local origin = from or buttons[item]
		if origin then
			Store.throwCoins(centre(origin), math.clamp(sparks // 3, 3, 10), "sparks", "codexSparks")
		end
		Cues.play("CodexClaim")
		return true
	end

	local function claimAll()
		local unclaimed = Codex.unclaimed(Vide.untrack(Store.codexBook))
		if #unclaimed == 0 then
			Cues.play("Refused")
			return
		end
		Net.ClaimAllRewards.fire()
		local updated = table.clone(Vide.untrack(claiming))
		local bursts = 0
		local burst: { [string]: boolean } = {}
		for _, entry in unclaimed do
			updated[`{entry.item}|{entry.variant}`] = os.clock()
			if not burst[entry.item] then
				burst[entry.item] = true
				local button = buttons[entry.item]
				if button and bursts < MOST_BURSTS then
					bursts += 1
					task.delay(bursts * 0.05, function()
						Store.throwCoins(centre(button), 3, "sparks", "codexSparks")
					end)
				end
			end
		end
		claiming(updated)
		task.delay(CLAIM_SECONDS + 0.05, function()
			claiming(table.clone(Vide.untrack(claiming)))
		end)
		Cues.play("CodexClaimAll")
	end

	-- Header --------------------------------------------------------------------------------------------------------

	local luckLayer, luckNumber = luckQuest()
	-- Every find counts, claimed or not: the same number as the count beside it.
	local function luck(): Codex.Luck
		return Codex.luck(Codex.luckEntries(Store.codexBook()))
	end
	local function luckOpen(): boolean
		return Store.unlocks().codexLuck == true
	end
	local stepPercent = Content.tuning.codexLuck.permille / 10

	local header = New("Frame")({
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(layout.pad, layout.pad * 0.6),
		Size = UDim2.new(1, -layout.pad * 2, 0, layout.header),

		-- How much has been found.
		New("Frame")({
			Name = "Collection",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, layout.barWidth, 1, 0),
			Icon({ name = "codex", size = layout.title * 1.3, Position = UDim2.fromOffset(0, 0) }),
			Label({
				Name = "Found",
				Text = function()
					local found = counts()
					return Text.fill(Strings.codex.collection, { count = found, target = Codex.TOTAL })
				end,
				size = layout.title,
				Position = UDim2.fromOffset(layout.title * 1.3 + 8, 0),
				Size = UDim2.new(1, -layout.title * 1.3 - 8, 0, layout.title * 1.3),
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			New("Frame")({
				Name = "LuckBar",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, 0, 0, layout.bar + 6),
				ProgressBar({
					Name = "Luck",
					progress = function()
						return if luckOpen() then luck().into / luck().step else 0
					end,
					fill = Theme.fills.green,
					text = function()
						if not luckOpen() then
							return ""
						end
						local now = luck()
						local template = if now.left == 1 then Strings.codex.luckNextOne else Strings.codex.luckNext
						return Text.fill(template, { count = now.left, percent = stepPercent })
					end,
					textSize = layout.small,
					Size = UDim2.fromScale(1, 1),
				}),
				Icon({
					name = "lock",
					size = layout.bar + 2,
					Visible = function()
						return not luckOpen()
					end,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 2, 0.5, 0),
					ZIndex = 4,
				}),
				Label({
					Name = "Locked",
					Text = Text.fill(Strings.codex.luckLocked, { layer = luckLayer, quest = luckNumber }),
					size = layout.small,
					fit = not compact,
					Visible = function()
						return not luckOpen()
					end,
					Position = UDim2.fromOffset(layout.bar + 8, 3),
					Size = UDim2.new(1, -layout.bar - 14, 1, -6),
					ZIndex = 4,
				}),
			}),
		}),

		-- The luck so far.
		New("Frame")({
			Name = "LuckNow",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, layout.barWidth + 12, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.bar + 6),
			BackgroundColor3 = Theme.colors.white,
			Visible = luckOpen,
			Shape.corner(Theme.radius.round),
			Shape.fill(function()
				return if luck().percent > 0 then Theme.fills.green else Theme.fills.disabled
			end),
			Shape.outline(Theme.stroke.medium),
			New("UIPadding")({ PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 10) }),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			Icon({ name = "star", size = layout.bar, LayoutOrder = 1 }),
			Label({
				Text = function()
					local entries = Codex.luckEntries(Store.codexBook())
					local template = if entries == 1 then Strings.codex.luckNowOne else Strings.codex.luckNow
					return Text.fill(template, { percent = luck().percent, count = entries })
				end,
				size = layout.small,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				New("UIScale")({ Motion.popWhen(function()
					return luck().percent
				end, 1.4) }),
			}),
		}),

		-- Before luck opens: everything found until then counts the moment it does (see LuckService's luckOf).
		Label({
			Name = "EveryFind",
			Text = Strings.codex.luckEveryFind,
			size = layout.small,
			font = "bodyHeavy",
			color = Theme.colors.mint,
			Visible = function()
				return not luckOpen()
			end,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, layout.barWidth + 12, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.bar + 6),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),

		-- Sparks, and claiming everything. Tapping the Sparks opens the Shop at what they buy.
		-- The button is in a frame that is as wide as the count, rather than that wide itself: Roblox cuts what is on such
		-- a button off at its edge, and with it the area round it that takes touches.
		New("Frame")({
			Name = "Sparks",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -layout.claimAll - 14, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.funds),
			BackgroundTransparency = 1,
			Anchors.set("codexSparks"),
			New("UIScale")({ Motion.popWhen(Store.sparksLanded, 1.25) }),
			New("Frame")({
				Name = "Inside",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
				}),
				Icon({ name = "sparks", size = layout.funds, LayoutOrder = 1 }),
				Label({
					Text = function()
						return NumberFormat.commas(Store.sparks())
					end,
					size = layout.funds * 0.8,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
				}),
			}),
			New("TextButton")({
				Name = "ToShop",
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Activated = SparkShop.open,
				Tooltip.attach(SparkShop.tooltip),
				TouchArea.attach({ onActivated = SparkShop.open }),
			}),
		}),
		Pressable({
			Name = "ClaimAll",
			radius = layout.header * 0.2,
			lip = if layout == COMPACT then 4 else 6,
			fill = function()
				return if Store.unclaimed() > 0 then Theme.fills.green else Theme.fills.disabled
			end,
			breathe = function()
				return Store.unclaimed() > 0
			end,
			tooltip = function()
				return if Store.unclaimed() > 0 then nil else Strings.codex.nothingToClaim
			end,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(layout.claimAll, layout.header * 0.78),
			onActivated = claimAll,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			Icon({ name = "sparks", size = layout.funds * 0.9, LayoutOrder = 1 }),
			Label({
				Text = Strings.codex.claimAll,
				size = layout.funds * 0.72,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				color = function()
					return if Store.unclaimed() > 0 then Theme.colors.white else Theme.colors.muted
				end,
			}),
			-- The shared badge: a circle for one digit.
			Badge({
				Name = "Count",
				LayoutOrder = 3,
				shown = function()
					return Store.unclaimed() > 0
				end,
				count = Store.unclaimed,
			}),
		}),
	})

	-- Cards ---------------------------------------------------------------------------------------------------------

	-- One variant of an item as a chip: its symbol in its colour once found, and a faint dark one until then. While its
	-- reward is waiting it glows in its colour and pulses, glow and symbol as one piece, and tapping it claims that
	-- variant alone, with the Sparks flying from it. Tapped any other time it does `otherwise`, if anything. On a phone,
	-- where it is far too small for a finger, it only shows: tapping the card opens the item's page, and its rows claim.
	local function VariantChip(item: string, index: number, size: number, more: { [any]: any }): any
		local variant = Content.variants[index]
		local mark = markOf(variant.id)
		local otherwise: (() -> ())? = more.otherwise
		more.otherwise = nil
		local function found(): boolean
			local card = cards()[item]
			return card ~= nil and card.marks[index].found
		end
		local function glowing(): boolean
			return claimableAt(item, index)
		end
		local chip: GuiObject? = nil
		local function glowDisc(scale: number, faint: number, bright: number): any
			return New("Frame")({
				Name = "Glow",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(scale, scale),
				BackgroundColor3 = mark.color,
				BackgroundTransparency = function()
					return faint + (bright - faint) * pulse()
				end,
				Visible = glowing,
				Shape.corner(Theme.radius.round),
			})
		end
		local props: { [any]: any } = {
			Name = variant.id,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			Vide.action(function(instance)
				chip = instance :: GuiObject
			end),
			-- The pulse: the glow and the symbol grow and fade together, as one piece.
			New("UIScale")({
				Scale = function()
					return if glowing() then 1 + PULSE_GROW * pulse() else 1
				end,
			}),
			glowDisc(1.85, 0.88, 0.7),
			glowDisc(1.5, GLOW_FAINT, GLOW_BRIGHT),
			New("Frame")({
				Name = "Mark",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
				New("UIScale")({ Motion.popWhen(found, 1.8) }),
				Icon({
					name = mark.symbol,
					size = size,
					color = mark.color,
					Visible = found,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
				Icon({
					name = mark.symbol,
					size = size * 0.8,
					-- As dark as the shape on a card with nothing found, and pale on a violet one with something.
					color = function()
						return if isKnown(item) then MISSING else SILHOUETTE
					end,
					Visible = function()
						return not found()
					end,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
			}),
		}
		for key, value in more do
			if type(key) == "number" then
				table.insert(props, value)
			else
				props[key] = value
			end
		end
		if compact then
			return New("Frame")(props)
		end
		local function press()
			if not claim(item, index, chip) and otherwise then
				otherwise()
			end
		end
		props.Text = ""
		props.AutoButtonColor = false
		props.Selectable = false
		props.Activated = press
		table.insert(props, TouchArea.attach({ onActivated = press }))
		return New("TextButton")(props)
	end

	-- A row of an item's variants, as chips. Tapping one with nothing to claim does `otherwise`.
	local function Pips(item: string, size: number, more: { [any]: any }, otherwise: () -> ()): any
		local pips = {}
		for index in Content.variants do
			table.insert(pips, VariantChip(item, index, size, { LayoutOrder = index, otherwise = otherwise }))
		end
		more.Name = "Pips"
		more.BackgroundTransparency = 1
		more.AutomaticSize = Enum.AutomaticSize.X
		table.insert(
			more,
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, math.max(1, size // 6)),
				SortOrder = Enum.SortOrder.LayoutOrder,
			})
		)
		table.insert(more, pips)
		return New("Frame")(more)
	end

	local function Card(item: string, order: number): any
		local function known(): boolean
			return isKnown(item)
		end
		local function named(): boolean
			return seen(item).named
		end
		local function glowing(): boolean
			return unclaimedOf(item) > 0
		end
		local function isSelected(): boolean
			return selected() == item
		end
		-- Opens its page. It claims nothing: each variant waiting to be claimed glows on its own chip, here and on the
		-- page, and is claimed by tapping that chip (or by Claim All).
		local function open()
			if Vide.untrack(selected) ~= item then
				history({})
				selected(item)
				Cues.play("CodexSelect")
				if paneFrame then
					paneFrame.CanvasPosition = Vector2.zero
				end
			end
		end

		local button = Pressable({
			Name = item,
			LayoutOrder = order,
			radius = layout.card * 0.18,
			lip = if layout == COMPACT then 3 else 5,
			fill = function()
				return if known() then Theme.fills.panel else UNFOUND
			end,
			plain = function()
				return not known()
			end,
			strokeColor = function()
				return if isSelected() then Theme.colors.gold else Theme.colors.ink
			end,
			stroke = Theme.stroke.thick,
			Size = UDim2.fromOffset(layout.card, layout.cardHeight),
			SelectionGained = function()
				selected(item)
			end,
			onActivated = open,
			modifier = {
				Vide.action(function(instance)
					buttons[item] = instance :: GuiObject
				end),
			} :: { any },

			-- The bright rim of a card with something found.
			New("Frame")({
				Name = "Rim",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Visible = known,
				Shape.corner(layout.card * 0.18),
				New("UIStroke")({
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					BorderStrokePosition = Enum.BorderStrokePosition.Inner,
					Color = Theme.fills.purple.top,
					Thickness = 2,
				}),
			}),
			Icon({
				name = item,
				size = layout.cardIcon,
				imageColor = function()
					return if known() then Color3.new(1, 1, 1) else SILHOUETTE
				end,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, layout.cardHeight * 0.06),
			}),
			if layout.cardName > 0
				then Label({
					Name = "Name",
					Text = function()
						return if named() then Wording.item(item) else Strings.codex.unknown
					end,
					size = layout.cardName,
					fit = true,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -layout.pip - 12),
					Size = UDim2.new(1, -8, 0, layout.cardName + 2),
				})
				else nil,
			Pips(item, layout.pip, {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -7),
				Size = UDim2.fromOffset(0, layout.pip + 2),
			}, open),
			-- What claiming it pays.
			New("Frame")({
				Name = "Reward",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 6, 0, -8),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, layout.chip),
				BackgroundColor3 = Theme.colors.white,
				ZIndex = 8,
				Visible = glowing,
				Shape.corner(Theme.radius.round),
				Shape.fill(Theme.fills.green),
				Shape.outline(Theme.stroke.medium),
				New("UIPadding")({ PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 6) }),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 2),
				}),
				Icon({ name = "sparks", size = layout.chip - 4, LayoutOrder = 1 }),
				Label({
					Text = function()
						local sparks = 0
						for index, variant in Content.variants do
							if claimableAt(item, index) then
								sparks += Progress.claimSparks(variant.id)
							end
						end
						return Text.fill(Strings.codex.claimSparks, { count = sparks })
					end,
					size = layout.chipText,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
				}),
			}),
		})
		return button
	end

	local function Page(page: Codex.Page): any
		local layer = page.layer
		local function current(): Codex.Page
			return pages()[layer]
		end
		local function isOpen(): boolean
			return current().open
		end
		-- Its cards, family by family: an ore with what is made from it, the Geode with its gems, and what is made from
		-- several things. Each family sits on a strip of its first item's colour, without words, so the families show
		-- at a glance. A layer with one family has no strip.
		local items = {}
		for _, card in page.cards do
			table.insert(items, card.item)
		end
		local families = Codex.families(items)
		local grouped = #families > 1
		local list = {}
		local index = 0
		for number, family in families do
			local familyCards = {}
			for _, item in family do
				index += 1
				table.insert(familyCards, Card(item, index))
			end
			local art = Visuals.items[family[1]]
			local tint = if art then Color3.fromHex(art.color) else Theme.colors.muted
			local inset = if grouped then FAMILY_INSET else 0
			local children: { any } = {
				New("UIPadding")({
					PaddingLeft = UDim.new(0, inset),
					PaddingRight = UDim.new(0, inset),
					PaddingTop = UDim.new(0, if grouped then FAMILY_TOP else 0),
					PaddingBottom = UDim.new(0, inset),
				}),
				New("UIGridLayout")({
					CellSize = UDim2.fromOffset(layout.card, layout.cardHeight),
					CellPadding = UDim2.fromOffset(layout.gap + 2, layout.gap + 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				familyCards,
			}
			if grouped then
				table.insert(children, Shape.corner(layout.card * 0.22))
				table.insert(
					children,
					New("UIStroke")({
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
						Color = tint,
						Transparency = FAMILY_EDGE,
						Thickness = 3,
					})
				)
			end
			table.insert(
				list,
				New("Frame")({
					Name = `Family{number}`,
					LayoutOrder = number,
					BackgroundColor3 = tint,
					BackgroundTransparency = if grouped then FAMILY_FILL else 1,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					children,
				})
			)
		end
		local name = Strings.layers[layer] and Strings.layers[layer].name or ""
		local palette = Theme.layers[layer] or Theme.layers[1]

		return New("Frame")({
			Name = `Layer{layer}`,
			LayoutOrder = layer,
			BackgroundColor3 = Theme.colors.white,
			BackgroundTransparency = 0,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			Shape.corner(layout.card * 0.2),
			Shape.fill(function()
				return if isOpen() then Theme.fills.panelDeep else LOCKED
			end),
			-- A finished layer gets a gold frame.
			New("UIStroke")({
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = function()
					return if current().complete then Theme.colors.gold else Theme.colors.ink
				end,
				Thickness = function()
					return if current().complete then FINISHED_EDGE else Theme.stroke.medium
				end,
			}),
			New("UIPadding")({
				PaddingLeft = UDim.new(0, layout.gap),
				PaddingRight = UDim.new(0, layout.gap),
				PaddingTop = UDim.new(0, layout.gap * 0.6),
				PaddingBottom = UDim.new(0, layout.gap + 2),
			}),
			New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, layout.gap) }),

			-- Its name and how much of it has been found.
			New("Frame")({
				Name = "Title",
				LayoutOrder = 1,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, layout.layerTitle + 4),
				New("Frame")({
					Name = "Swatch",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromOffset(layout.layerTitle * 0.6, layout.layerTitle * 0.6),
					Rotation = 45,
					BackgroundColor3 = palette.glow,
					Shape.outline(2),
				}),
				Label({
					Text = function()
						local title = Wording.layer(layer)
						return if isOpen()
							then Text.fill(Strings.hud.depthGauge.named, { layer = title, name = name })
							else title
					end,
					size = layout.layerTitle,
					Position = UDim2.fromOffset(layout.layerTitle, 0),
					Size = UDim2.new(1, -layout.layerTitle * 5, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				New("Frame")({
					Name = "Done",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.layerTitle),
					BackgroundTransparency = 1,
					Visible = isOpen,
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Label({
						Text = function()
							return Text.fill(
								Strings.codex.collection,
								{ count = current().found, target = current().total }
							)
						end,
						size = math.max(layout.layerTitle * 0.8, 13),
						color = function()
							return if current().complete then Theme.colors.gold else Theme.colors.muted
						end,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 1,
					}),
					-- A tick only when the count beside it is full, and a trophy when every variant is found.
					Icon({
						name = "check",
						size = layout.layerTitle,
						LayoutOrder = 2,
						Visible = function()
							return current().found >= current().total
						end,
						New("UIScale")({
							Motion.popWhen(function()
								return current().found >= current().total
							end, 1.6),
						}),
					}),
					Icon({
						name = "trophy",
						size = layout.layerTitle,
						LayoutOrder = 3,
						Visible = function()
							return current().complete
						end,
						New("UIScale")({ Motion.popWhen(function()
							return current().complete
						end, 1.6) }),
					}),
				}),
			}),

			-- Locked: how much there is, but not what.
			New("Frame")({
				Name = "Locked",
				LayoutOrder = 2,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, layout.strip),
				Visible = function()
					return not isOpen()
				end,
				Icon({
					name = "lock",
					size = layout.strip * 0.8,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 4, 0.5, 0),
				}),
				Label({
					Text = Text.fill(Strings.codex.lockedHint, { count = page.total }),
					size = layout.layerTitle * 0.9,
					color = Theme.colors.muted,
					font = "bodyHeavy",
					Position = UDim2.fromOffset(layout.strip, 0),
					Size = UDim2.new(1, -layout.strip, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
			}),

			New("Frame")({
				Name = "Cards",
				LayoutOrder = 3,
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				Visible = isOpen,
				-- Room above the cards for what claiming one pays, clear of the layer's name.
				New("UIPadding")({ PaddingTop = UDim.new(0, 10), PaddingRight = UDim.new(0, 8) }),
				New("UIListLayout")({
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, layout.gap),
				}),
				list,
			}),
		})
	end

	local pageFrames = {}
	for _, page in Vide.untrack(pages) do
		table.insert(pageFrames, Page(page))
	end

	-- Set in from the window's edges like the page beside it, so that nothing it clips reaches into the window's
	-- rounded corner, and its scroll bar stays clear of the layers.
	local gridBox = ScrollBox.View({
		Name = "GridBox",
		radius = layout.card * 0.22,
		thickness = if layout == COMPACT then 5 else 6,
		-- The window's own colour where the box's edges are.
		fade = {
			top = Theme.fills.panel.top:Lerp(Theme.fills.panel.bottom, 0.3),
			bottom = Theme.fills.panel.bottom:Lerp(Theme.fills.panel.top, 0.05),
		},
		Position = UDim2.fromOffset(layout.pad, layout.header + layout.pad),
		Size = UDim2.new(1, -layout.pane - layout.pad * 3, 1, -layout.header - layout.pad * 2),
		pad = { top = 10, right = 4, bottom = 4 },
		-- The layers reach the right side, and they never swell: the thickest outline is a finished layer's.
		bleed = { right = FINISHED_EDGE + 1 },
		frame = {
			Name = "Grid",
			Selectable = true,
			Vide.action(function(instance)
				grid = instance :: ScrollingFrame
			end),
		},
		New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, layout.gap + 4) }),
		pageFrames,
	})

	-- The page --------------------------------------------------------------------------------------------------------

	local function card(): Codex.Card?
		return cards()[selected()]
	end
	local function paneSeen(): RecipeBook.Seen
		return seen(selected())
	end

	-- The variants, a row each. A row whose reward is waiting glows at its chip and shows what it pays in place of Found;
	-- tapping the row or its chip claims that variant, the same as tapping its chip on the item's card.
	local rows = {}
	for index, variant in Content.variants do
		local mark = markOf(variant.id)
		local function state(): Codex.Mark?
			local now = card()
			return now and now.marks[index]
		end
		local function claimable(): boolean
			return claimableAt(selected(), index)
		end
		local chip: GuiObject? = nil
		table.insert(
			rows,
			New("TextButton")({
				Name = variant.id,
				LayoutOrder = 100 + index,
				Text = "",
				AutoButtonColor = false,
				Selectable = claimable,
				-- As wide as the page, so outside it the outline would lie over the page's edge and the rows beside.
				Selection(layout.row * 0.3, true),
				BackgroundColor3 = function()
					return if claimable() then mark.color else Theme.colors.white
				end,
				BackgroundTransparency = function()
					if claimable() then
						return 0.8 - 0.1 * pulse()
					end
					local now = state()
					return if now and now.found then 0.88 else 0.95
				end,
				Size = UDim2.new(1, 0, 0, layout.rowTall),
				TouchArea.mark(),
				Activated = function()
					claim(Vide.untrack(selected), index, chip)
				end,
				Shape.corner(layout.row * 0.3),
				New("Frame")({
					Name = "Mark",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 4, 0.5, 0),
					Size = UDim2.fromOffset(layout.row * 0.8, layout.row * 0.8),
					BackgroundTransparency = 1,
					Vide.action(function(instance)
						chip = instance :: GuiObject
					end),
					-- The pulse: the glow and the chip grow and fade together, as one piece.
					New("UIScale")({
						Scale = function()
							return if claimable() then 1 + PULSE_GROW * pulse() else 1
						end,
					}),
					New("Frame")({
						Name = "Glow",
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Size = UDim2.fromScale(1.6, 1.6),
						BackgroundColor3 = mark.color,
						BackgroundTransparency = function()
							return GLOW_FAINT + (GLOW_BRIGHT - GLOW_FAINT) * pulse()
						end,
						Visible = claimable,
						Shape.corner(Theme.radius.round),
					}),
					New("Frame")({
						Name = "Chip",
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = mark.color,
						ZIndex = 2,
						Shape.corner(Theme.radius.round),
						Shape.outline(2),
						Icon({
							name = mark.symbol,
							size = layout.row * 0.55,
							color = Theme.colors.white,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 0.5),
						}),
					}),
				}),
				Label({
					Text = variantName(variant.id),
					size = layout.rowText,
					color = mark.text or mark.color,
					Position = UDim2.fromOffset(layout.row + 6, 0),
					Size = UDim2.new(0.5, -layout.row, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				Label({
					Text = Text.fill(Strings.codex.multiplier, { count = NumberFormat.commas(variant.multiplier) }),
					size = layout.rowText,
					font = "bodyHeavy",
					color = Theme.colors.white,
					AnchorPoint = Vector2.new(0.5, 0),
					-- offset: the row's middle column, between the name and the status.
					Position = UDim2.fromScale(0.54, 0),
					Size = UDim2.fromScale(0.22, 1),
				}),
				Label({
					Name = "Status",
					Text = function()
						local now = state()
						return if now and now.found then Strings.codex.found else Strings.codex.notFound
					end,
					size = math.max(layout.rowText * 0.9, 13),
					font = "bodyHeavy",
					color = function()
						local now = state()
						return if now and now.found then Theme.colors.mint else Theme.colors.muted
					end,
					Visible = function()
						return not claimable()
					end,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 0),
					Size = UDim2.fromScale(0.3, 1),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
				-- What claiming it pays, in place of Found until it is claimed.
				New("Frame")({
					Name = "Reward",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -4, 0.5, 0),
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.row - 8),
					BackgroundColor3 = Theme.colors.white,
					Visible = claimable,
					Shape.corner(Theme.radius.round),
					Shape.fill(Theme.fills.green),
					Shape.outline(Theme.stroke.medium),
					New("UIPadding")({ PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 8) }),
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 2),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Icon({ name = "sparks", size = layout.row - 12, LayoutOrder = 1 }),
					Label({
						Text = Text.fill(Strings.codex.claimSparks, { count = Progress.claimSparks(variant.id) }),
						size = layout.rowText,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				}),
			})
		)
	end

	-- One thing in a recipe: its picture in a tile, its name under it, and the layer it comes from when that's another
	-- one. `kind` says what it is: something to go to (an ingredient or a use), the machine, or what comes out.
	local function Part(spec: {
		kind: "go" | "machine" | "out",
		item: string?,
		by: { string }?,
		node: string?,
		count: number,
		from: number?,
		order: number,
		size: number,
	}): any
		local size = spec.size
		local item = spec.item
		local itemSeen = if item then seen(item) else nil
		local name: string
		if spec.kind == "machine" then
			name = Wording.building((spec.by :: { string })[1])
		elseif itemSeen and itemSeen.named then
			name = Wording.item(item :: string)
		else
			name = Strings.codex.unknown
		end

		local face: { [any]: any } = {}
		local width = size
		if spec.kind == "machine" then
			if spec.node then
				width = size * (1 + #(spec.by :: { string }) * 0.7)
				table.insert(face, Icon({ name = spec.node, size = size, LayoutOrder = 0 }))
			end
			for index, by in spec.by :: { string } do
				table.insert(face, Icon({ name = by, size = size * 0.7, LayoutOrder = index }))
			end
			table.insert(
				face,
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, if spec.node then 0 else -size * 0.12),
					SortOrder = Enum.SortOrder.LayoutOrder,
				})
			)
		else
			table.insert(
				face,
				Icon({
					name = item :: string,
					size = size * 0.82,
					imageColor = if itemSeen and itemSeen.found then Color3.new(1, 1, 1) else SILHOUETTE,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				})
			)
		end
		-- Keep the badge below the digging tools and on the corner of cross-layer ingredients.
		local badge: any
		if spec.from then
			badge = New("Frame")({
				LayoutOrder = 2,
				Name = "Layer",
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(-6, -6),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, layout.partName + 8),
				BackgroundColor3 = (Theme.layers[spec.from] or Theme.layers[1]).glow,
				ZIndex = 8,
				Shape.corner(Theme.radius.round),
				Shape.outline(2),
				New("UIPadding")({ PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }),
				Label({
					Text = Text.fill(Strings.recipes.fromLayer, { layer = spec.from }),
					size = layout.partName + 2,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					ZIndex = 8,
				}),
			})
			if not spec.node then
				table.insert(face, badge)
			end
		end
		if spec.count > 1 then
			table.insert(
				face,
				Label({
					Name = "Count",
					Text = Text.fill(Strings.codex.multiplier, { count = spec.count }),
					size = layout.wayCount,
					color = Theme.colors.gold,
					AnchorPoint = Vector2.new(1, 1),
					-- Inside the tile's corner, clear of its border.
					Position = UDim2.new(1, -6, 1, -4),
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, layout.wayCount + 2),
					ZIndex = 8,
				})
			)
		end

		local tile: any
		local tileSize = UDim2.fromOffset(width, size)
		if spec.kind == "go" then
			face.Name = "Tile"
			face.LayoutOrder = 1
			face.Size = tileSize
			face.radius = size * 0.22
			face.lip = if compact then 2 else 4
			face.fill = if itemSeen and itemSeen.found then Theme.fills.panel else UNFOUND
			face.plain = function()
				return itemSeen == nil or not itemSeen.found
			end
			face.stroke = Theme.stroke.medium
			face.tooltip = name
			face.onActivated = function()
				show(item :: string)
			end
			tile = Pressable(face)
		else
			face.Name = "Tile"
			face.LayoutOrder = 1
			face.Size = tileSize
			face.BackgroundColor3 = Theme.colors.white
			table.insert(face, Shape.corner(size * 0.22))
			if spec.kind == "machine" then
				table.insert(face, Shape.fill(Theme.fills.orange))
				table.insert(face, Shape.outline(Theme.stroke.medium))
			else
				table.insert(face, Shape.fill(if itemSeen and itemSeen.found then Theme.fills.panel else UNFOUND))
				table.insert(face, Shape.outline(Theme.stroke.thick, Theme.colors.gold))
			end
			tile = New("Frame")(face)
		end

		return New("Frame")({
			Name = item or "Machine",
			LayoutOrder = spec.order,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromOffset(math.max(width, layout.wayColumn), 0),
			New("UIListLayout")({
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 2),
			}),
			tile,
			if spec.node
				then badge
				else Label({
					Name = "Name",
					LayoutOrder = 2,
					Text = name,
					size = layout.partName,
					fit = true,
					TextWrapped = true,
					-- Room for the longest word at that size, a little past a phone's narrow column.
					Size = UDim2.new(1, if compact then 9 else 4, 0, layout.partName * 2 + 2),
					TextYAlignment = Enum.TextYAlignment.Top,
					New("UITextSizeConstraint")({ MaxTextSize = layout.partName }),
				}),
		})
	end

	-- A + or an arrow between the parts of a recipe, level with their pictures.
	local function Sign(text: string, order: number): any
		return Label({
			Name = "Sign",
			Text = text,
			size = layout.sign,
			color = Theme.colors.gold,
			LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, layout.wayIcon),
		})
	end

	-- One way to get the item, read left to right: what goes in, the machine, then what comes out.
	local function Way(way: RecipeBook.Way, item: string, order: number): any
		local parts: { any } = {}
		local function add(make: (number) -> any)
			table.insert(parts, make(#parts + 1))
		end
		for index, input in way.inputs do
			if index > 1 then
				add(function(at)
					return Sign(Strings.inspect.plus, at)
				end)
			end
			add(function(at)
				return Part({
					kind = "go",
					item = input.item,
					count = input.count,
					from = RecipeBook.fromLayer(input.item, item),
					order = at,
					size = layout.wayIcon,
				})
			end)
		end
		if #way.inputs > 0 then
			add(function(at)
				return Sign(Strings.inspect.arrow, at)
			end)
		end
		-- What is dug says where with a layer badge under the Drill, in place of words.
		local digLayer = if way.kind == "dig" then Lookup.items[item].layer else nil
		add(function(at)
			return Part({
				kind = "machine",
				by = way.by,
				node = if way.nodeItem then Visuals.nodes[way.nodeItem] else nil,
				count = 1,
				from = digLayer,
				order = at,
				size = layout.wayIcon,
			})
		end)
		add(function(at)
			return Sign(Strings.inspect.arrow, at)
		end)
		add(function(at)
			return Part({ kind = "out", item = item, count = way.count, order = at, size = layout.wayIcon })
		end)

		-- The pictures say how it is dug or made, with the machine's name under it. Only a gem's chance needs words.
		local note = ""
		if way.kind == "crack" then
			note = Text.fill(Strings.recipes.chance, { percent = NumberFormat.chance(way.chance or 0) })
		end
		if way.boosted then
			note = if note == ""
				then Strings.recipes.boosted
				else Text.fill(Strings.recipes.boostedNote, { boosted = Strings.recipes.boosted, note = note })
		end
		-- One a quest has yet to unlock has a lock, and says which quest. It isn't faded, as that would hide its dark shapes.
		local locked = way.locked == true
		if locked then
			local when = if way.unlockLayer
				then Text.fill(Strings.recipes.lockedAt, { layer = way.unlockLayer, quest = way.unlockQuest or 1 })
				else Strings.recipes.locked
			note = if note == "" then when else Text.fill(Strings.recipes.boostedNote, { boosted = note, note = when })
		end

		local lockRoom = if locked then layout.wayNote + 8 else 0

		return New("Frame")({
			Name = `Way{order}`,
			LayoutOrder = 10 + order,
			BackgroundColor3 = Theme.colors.white,
			BackgroundTransparency = 0.9,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			Shape.corner(layout.wayIcon * 0.25),
			New("UIPadding")({
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 4),
				PaddingLeft = UDim.new(0, 4),
				PaddingRight = UDim.new(0, 4),
			}),
			New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
			if note == ""
				then nil
				else New("Frame")({
					Name = "Note",
					LayoutOrder = 1,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, layout.wayNote + 4),
					if locked
						then Icon({
							name = "lock",
							size = layout.wayNote + 4,
							AnchorPoint = Vector2.new(0, 0.5),
							Position = UDim2.fromScale(0, 0.5),
						})
						else nil,
					Label({
						Text = note,
						size = layout.wayNote,
						color = if way.boosted then Theme.colors.gold else Theme.colors.mint,
						fit = true,
						Position = UDim2.fromOffset(lockRoom, 0),
						Size = UDim2.new(1, -lockRoom, 1, 0),
						TextXAlignment = Enum.TextXAlignment.Left,
						New("UITextSizeConstraint")({ MaxTextSize = layout.wayNote }),
					}),
				}),
			New("Frame")({
				Name = "Row",
				LayoutOrder = 2,
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				New("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Top,
					Padding = UDim.new(0, layout.wayGap),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				parts,
			}),
		})
	end

	-- How to get the item, and what it goes into, drawn again for each item. It reads what it needs, then builds
	-- untracked, as a reactive scope can't make new ones.
	local function drawRecipe(page: RecipeBook.Page, itemSeen: RecipeBook.Seen): { any }
		local item = page.item
		if not itemSeen.recipe then
			return {
				Label({
					Name = "Later",
					LayoutOrder = 10,
					Text = Text.fill(Strings.recipes.later, { layer = Lookup.items[item].layer }),
					size = layout.wayNote,
					font = "bodyHeavy",
					color = Theme.colors.muted,
					TextWrapped = true,
					Size = UDim2.new(1, 0, 0, layout.wayNote * 2 + 8),
				}),
			}
		end
		local list: { any } = {}
		for index, way in page.ways do
			table.insert(list, Way(way, item, index))
		end
		if #page.uses > 0 then
			local uses: { any } = {}
			for index, use in page.uses do
				table.insert(uses, Part({ kind = "go", item = use, count = 1, order = index, size = layout.useIcon }))
			end
			table.insert(
				list,
				Label({
					Name = "UsedIn",
					LayoutOrder = 50,
					Text = Strings.recipes.usedIn,
					size = layout.wayNote,
					color = Theme.colors.mint,
					Size = UDim2.new(1, 0, 0, layout.wayNote + 4),
					TextXAlignment = Enum.TextXAlignment.Left,
				})
			)
			table.insert(
				list,
				New("Frame")({
					Name = "Uses",
					LayoutOrder = 51,
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						Wraps = true,
						Padding = UDim.new(0, layout.wayGap),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					uses,
				})
			)
		end
		return list
	end

	local spin = Vide.source(0)
	-- The picture for each item: its model turning, shaded like its tile, once found, or its dark shape.
	local pictures = setmetatable({}, {
		__index = function(made: { [string]: () -> any }, key: string)
			local item, state = string.match(key, "^(.*)|(%a+)$")
			local function picture(): any
				if state == "known" then
					return ItemModel({ item = item :: string, size = layout.big, turn = spin })
				end
				return New("Frame")({
					Name = "Unfound",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					-- Its outline clear of the pane's edge and the recipe under it.
					Size = UDim2.fromScale(0.92, 0.92),
					BackgroundColor3 = Theme.colors.white,
					Shape.corner(layout.big * 0.18),
					Shape.fill(UNFOUND),
					Shape.outline(Theme.stroke.thick),
					Icon({
						name = item :: string,
						size = layout.big * 0.76,
						imageColor = SILHOUETTE,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				})
			end
			made[key] = picture
			return picture
		end,
	}) :: any
	Vide.effect(function()
		local connection = RunService.PreRender:Connect(function(dt)
			spin(Vide.untrack(spin) + dt)
		end)
		Vide.cleanup(function()
			connection:Disconnect()
		end)
	end)

	-- How far in from the left the picture is: past Back, when there's somewhere to go back to.
	local function backWidth(): number
		return if #history() > 0 then layout.back * 1.7 + layout.gap else 0
	end
	local function textLeft(): number
		return backWidth() + layout.big + layout.gap
	end

	-- Its scroll bar runs inside the rounded box, top to bottom, and what scrolls is clipped inside its corners.
	local pane = ScrollBox.View({
		Name = "PaneBox",
		radius = layout.card * 0.22,
		fill = Theme.fills.panelDeep,
		thickness = 4,
		fade = { top = Theme.fills.panelDeep.top, bottom = Theme.fills.panelDeep.bottom },
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -layout.pad, 0, layout.header + layout.pad),
		Size = UDim2.new(0, layout.pane, 1, -layout.header - layout.pad * 2),
		pad = { left = PANE_PAD, top = PANE_PAD, right = PANE_PAD, bottom = PANE_PAD },
		-- Back is at the left, with the glow of a variant to claim: neither reaches further out than this. Nothing with an
		-- outline reaches the top or the right side, where its tiles and pills are set further in.
		bleed = { left = 8, top = PANE_PAD, right = PANE_PAD },
		frame = {
			Name = "Pane",
			Vide.action(function(instance)
				paneFrame = instance :: ScrollingFrame
			end),
		},
		New("UIListLayout")({
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, layout.gap * 0.7),
		}),

		-- Back, the item's picture, its name and what it sells for.
		New("Frame")({
			Name = "Top",
			LayoutOrder = 1,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, layout.big),
			Pressable({
				Name = "Back",
				radius = layout.back * 0.25,
				lip = if compact then 3 else 4,
				fill = Theme.fills.blue,
				Visible = function()
					return #history() > 0
				end,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 0.5),
				Size = UDim2.fromOffset(layout.back * 1.7, layout.back),
				onActivated = back,
				Label({
					Text = Strings.recipes.back,
					size = layout.wayNote,
					fit = true,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.8, 0.6),
				}),
			}),
			New("Frame")({
				Name = "Picture",
				BackgroundTransparency = 1,
				Position = function()
					return UDim2.fromOffset(backWidth(), 0)
				end,
				Size = UDim2.fromOffset(layout.big, layout.big),
				New("UIScale")({ Motion.popWhen(selected, 1.12) }),
				-- A turning model makes effects of its own, so each picture gets its own scope.
				Vide.switch(function()
					return selected() .. (if paneSeen().found then "|known" else "|hidden")
				end)(pictures),
			}),
			Label({
				Name = "ItemName",
				Text = function()
					return if paneSeen().named then Wording.item(selected()) else Strings.codex.unknown
				end,
				size = layout.name,
				fit = true,
				Position = function()
					return UDim2.fromOffset(textLeft(), layout.big * 0.12)
				end,
				Size = function()
					return UDim2.new(1, -textLeft(), 0, layout.name + 4)
				end,
				TextXAlignment = Enum.TextXAlignment.Left,
				New("UITextSizeConstraint")({ MaxTextSize = layout.name }),
			}),
			Label({
				Name = "Value",
				Text = function()
					if not paneSeen().named then
						return ""
					end
					local cash = NumberFormat.cash(Lookup.items[selected()].value)
					return Text.fill(Strings.codex.value, { cash = cash })
				end,
				size = layout.rowText,
				font = "bodyHeavy",
				color = Theme.colors.gold,
				Position = function()
					return UDim2.fromOffset(textLeft(), layout.big * 0.12 + layout.name + 6)
				end,
				Size = function()
					return UDim2.new(1, -textLeft(), 0, layout.rowText + 4)
				end,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		}),
		function()
			local page = RecipeBook.page(selected(), Store.recipes())
			local itemSeen = paneSeen()
			return Vide.untrack(function()
				return drawRecipe(page, itemSeen)
			end)
		end,
		rows,
	})

	local root = New("Frame")({
		Name = "Codex",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		header,
		gridBox,
		pane,
	})

	-- A gamepad starts on the item shown, and the grid scrolls to it, once the window has finished coming in.
	task.delay(Theme.motion.panelIn.Time + 0.05, function()
		local item = Vide.untrack(selected)
		local button: GuiObject? = buttons[item]
		if button == nil or not button.Parent then
			return
		end
		if Vide.untrack(Store.inputMode) == "gamepad" then
			GuiService.SelectedObject = button
		end
		scrollTo(item)
	end)

	return root
end
