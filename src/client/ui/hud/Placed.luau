--!strict
-- Where everything on the HUD is right now: HudLayout, given what is on the screen. Read inside a Vide effect or
-- property, so that it is worked out again when what it reads changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EdgeAim = require("../EdgeAim")
local HudLayout = require("../HudLayout")
local PickerLayout = require("./PickerLayout")
local Rail = require("./Rail")
local CardGoals = require("./CardGoals")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local Placed = {}

-- How far down the row of chips along the top reaches now: Hud, which places them, says.
Placed.chipsFoot = Vide.source(0)

-- Where those chips are now: Hud says that too.
Placed.chips = Vide.source({} :: { HudLayout.Rect })

-- How wide the guide's line under the quest card is with the words it has now: GuideView says.
Placed.guideWidth = Vide.source(nil :: number?)

-- Whether a banner is on the screen, still leaving or not: Banner says.
Placed.bannerUp = Vide.source(false)

-- Where the card of the part in hand or the building picked is while building, and where the guide's arrow at a button
-- would be, while there is one: the card moves clear of the arrow, and the arrow isn't drawn where it couldn't. In design
-- pixels. build/Inspect and GuideView say, each frame.
Placed.card = nil :: HudLayout.Rect?
Placed.arrow = nil :: HudLayout.Rect?

-- Where that arrow is while it is drawn, for what is worked out again only when it changes, such as where a Lift pad's
-- buttons go: see Placed.setArrow.
Placed.arrowUp = Vide.source(nil :: HudLayout.Rect?)

-- "layers" while the guide's ring is on the button that opens a phone's panel of layers: GuideView says.
Placed.ringed = Vide.source(nil :: string?)

-- Whether the guide's line is in the strip over an open screen, where the row of chips is: GuideView says.
Placed.guideOver = Vide.source(false)

-- What the guide's ring goes round when the guide points at something inside it: round the Claim button alone it would
-- cross the card's title, which sits right over the button.
Placed.RING_ROUND = { orderClaim = "order" } :: { [string]: string }

-- Whether the guide's line is showing. Not over an open screen, which has the player's attention.
function Placed.guideShown(): boolean
	return Store.guide() ~= nil and Store.screen() == nil and Store.cinematic() == nil and not Store.finding()
end

-- Roblox's jump button, if there is one.
function Placed.jump(): HudLayout.Rect?
	local jump = Viewport.jumpButton()
	return if jump
		then { left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
		else nil
end

function Placed.now(): HudLayout.Placed
	local size = Viewport.size()
	return HudLayout.place({
		compact = Viewport.compact(),
		width = size.X,
		height = size.Y,
		strip = Viewport.strip(),
		order = Store.order() ~= nil,
		guide = Placed.guideShown(),
		ringed = Placed.RING_ROUND[Store.guideAnchor() or ""] == "order",
		rush = Store.rush() ~= nil,
		building = Store.buildActive(),
		touch = Store.inputMode() == "touch",
		jump = Placed.jump(),
		railButtons = Rail.count(),
		cardWidth = if Viewport.compact() then CardGoals.needed(Store.buildActive()) else nil,
		devTab = Viewport.devTab(),
	})
end

-- Whether the guide's line is away for the banner now: see HudLayout.guideAside.
function Placed.guideAside(): boolean
	return Placed.bannerUp() and HudLayout.guideAside(Placed.now(), Placed.guideWidth())
end

-- Where the drawn Done button starts, in design pixels.
local function doneLeft(): number
	local size, compact = Viewport.size(), Viewport.compact()
	local done = HudLayout.hammer(compact, size.X, size.Y, Placed.jump())
	return done.right - HudLayout.of(compact).hammer
end

-- How far right of the build bar's middle the choices over it go now, in design pixels: see HudLayout.pickerShift.
function Placed.pickerShift(wide: number, tall: number): number
	return HudLayout.pickerShift(Placed.now(), doneLeft(), wide, tall)
end

-- Whose choices are over the build bar: those of the Sorter ("sorter") or the Cargo Tube ("tube") picked. Nil while
-- there are none.
function Placed.pickerKind(): string?
	local target = Store.buildTarget()
	if target == nil or not Store.buildActive() or not Settings.isConfigurable(target.typeId) then
		return nil
	end
	return if target.typeId == "sorter" then "sorter" else "tube"
end

-- Where those choices are, while there are any: for what must keep clear of them.
function Placed.picker(): HudLayout.Rect?
	local kind = Placed.pickerKind()
	if kind == nil then
		return nil
	end
	local colours = if kind == "tube" then #Visuals.channels else nil
	return HudLayout.picker(Placed.now(), doneLeft(), PickerLayout.size(Viewport.compact(), colours))
end

-- Says where the guide's arrow at a button is drawn, each frame: GuideView does. `arrowUp` changes only when the arrow
-- comes, goes or moves by a pixel or more.
function Placed.setArrow(box: HudLayout.Rect?)
	local last = Vide.untrack(Placed.arrowUp)
	if box == nil or last == nil then
		if box ~= last then
			Placed.arrowUp(box)
		end
		return
	end
	local moved = math.max(
		math.abs(box.left - last.left),
		math.abs(box.top - last.top),
		math.abs(box.right - last.right),
		math.abs(box.bottom - last.bottom)
	)
	if moved >= 1 then
		Placed.arrowUp(box)
	end
end

-- What is beside the layer buttons that an arrow at one of them must not cover, whether it can be pressed or not: the
-- quest cards, the guide's line, as wide as it is with its words, the mark of the layer the player is on, and on a phone
-- the panel that the buttons are in.
function Placed.byLayers(): { HudLayout.Rect }
	local now = Placed.now()
	-- Not while the line has made way for a banner, which counts by itself.
	local line = if Placed.guideAside() then nil else now.guide
	local width = Placed.guideWidth()
	if line and width then
		line = table.clone(line)
		line.left = math.max(line.left, line.right - width)
	end
	local found: { [string]: HudLayout.Rect? } = {
		line = line,
		order = now.order,
		rush = now.rush,
		here = if Viewport.compact() then nil else HudLayout.here(now.gauge, Store.currentFloor()),
		panel = if Store.layersOpen() then now.layers else nil,
	}
	local rects: { HudLayout.Rect } = {}
	for _, one in found do
		table.insert(rects, one :: HudLayout.Rect)
	end
	return rects
end

-- Which of its places (see HudLayout.arrowPlaces) the guide's arrow at a button has now, if any. `buttons` is everything
-- else that can be pressed (see TouchArea.others). The whole of a picker counts, not only its choices, and so do a
-- banner's words. A part's card doesn't, with the buttons on it: it is the card that moves, where it can. With `isLayer`
-- it is for a layer's button, whose arrow comes from the left, where the quest cards are: see Placed.byLayers.
function Placed.arrowFor(places: { HudLayout.Arrow }, buttons: { HudLayout.Rect }, isLayer: boolean?): HudLayout.Arrow?
	local card = Placed.card
	local others: { HudLayout.Rect } = {}
	for _, one in buttons do
		if card == nil or not HudLayout.overlaps(one, card) then
			table.insert(others, one)
		end
	end
	for _, one in { Placed.picker(), if Placed.bannerUp() then Placed.now().banner else nil } :: { HudLayout.Rect? } do
		if one then
			table.insert(others, one)
		end
	end
	if isLayer then
		for _, one in Placed.byLayers() do
			table.insert(others, one)
		end
	end
	return HudLayout.arrowFor(places, others)
end

-- Whether the button that builds a floor again shows, over the build bar.
function Placed.rebuildShown(): boolean
	return Store.buildActive() and Store.rebuild() ~= nil and Placed.pickerKind() == nil
end

-- Where that button is, while it shows: for what must keep clear of it.
function Placed.rebuild(): HudLayout.Rect?
	if not Placed.rebuildShown() then
		return nil
	end
	local size, compact = Viewport.size(), Viewport.compact()
	local button = HudLayout.of(compact).rebuild
	return HudLayout.overBar(compact, { width = size.X, height = size.Y }, button.width, button.height)
end

-- What is open over the build bar now, if anything: a picker's choices, or the button that builds a floor again. The
-- notices stand over it, so that none covers it or takes its presses.
function Placed.overBar(): HudLayout.Rect?
	return Placed.picker() or Placed.rebuild()
end

-- Where a pointer at the edge of the screen may go now, in design pixels: see EdgeAim.clearOf. Every pointer there asks
-- this, so that they all keep clear of the same things: anything new that opens over the HUD goes in `up` here. `taken`
-- has the pointers that go first.
function Placed.free(gap: number, half: number, taken: { EdgeAim.Taken }?): EdgeAim.Free
	local now = Placed.now()
	-- A phone's panel of layers opens over the guide's line, which is away meanwhile.
	local layers = if Store.layersOpen() then now.layers else nil
	if layers then
		now.guide = nil
	end
	local size = Viewport.size()
	local building = Store.buildActive()
	local jump = Placed.jump()
	local buttons: { left: number, top: number }? = nil
	if building and jump and Store.inputMode() == "touch" then
		local hammer = HudLayout.hammer(Viewport.compact(), size.X, size.Y, jump)
		buttons = { left = hammer.left, top = now.lane.bottom }
	end
	return EdgeAim.clearOf(now, {
		width = size.X,
		height = size.Y,
		building = building,
		chips = Placed.chipsFoot(),
		banner = if Store.banner() then now.banner else nil,
		taken = taken,
		guideWidth = Placed.guideWidth(),
		buttons = buttons,
		up = { layers, Placed.overBar(), Placed.card } :: { HudLayout.Rect? },
	}, gap, half)
end

return Placed
