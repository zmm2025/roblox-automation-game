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

-- Whether the guide's line is in the strip over an open screen, where the row of chips is: GuideView says.
Placed.guideOver = Vide.source(false)

-- Where the card about a part in hand or a building picked is, low on the left, while it is up: build/Inspect says.
local card = Vide.source(nil :: HudLayout.Rect?)

function Placed.setCard(now: HudLayout.Rect?)
	local before = Vide.untrack(card)
	if
		before ~= now
		and not (
			before
			and now
			and before.left == now.left
			and before.top == now.top
			and before.right == now.right
			and before.bottom == now.bottom
		)
	then
		card(now)
	end
end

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
		up = { layers :: any, card() },
	}, gap, half)
end

return Placed
