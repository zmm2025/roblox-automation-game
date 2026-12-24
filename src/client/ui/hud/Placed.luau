--!strict
-- Where everything on the HUD is right now: HudLayout, given what is on the screen. Read inside a Vide effect or
-- property, so that it is worked out again when what it reads changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EdgeAim = require("../EdgeAim")
local HudLayout = require("../HudLayout")
local PickerLayout = require("../PickerLayout")
local Rail = require("./Rail")
local Settings = require(ReplicatedStorage.Shared.rules.Settings)
local Store = require("../../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local Placed = {}

-- How far down the row of chips along the top reaches now: Hud, which places them, says.
Placed.chipsFoot = Vide.source(0)

-- How wide the guide's line under the quest card is with the words it has now: GuideView says.
Placed.guideWidth = Vide.source(nil :: number?)

-- Whether the guide's line is in the strip over an open screen, where the row of chips is: GuideView says.
Placed.guideOver = Vide.source(false)

-- What the guide's ring goes round when the guide points at something inside it: round the Claim button alone it would
-- cross the card's title, which sits right over the button.
Placed.RING_ROUND = { orderClaim = "order" } :: { [string]: string }

-- Whether the guide's line is showing. Not over an open screen, which has the player's attention.
function Placed.guideShown(): boolean
	return Store.guide() ~= nil and Store.screen() == nil and Store.cinematic() == nil and Store.reveal() == nil
end

function Placed.now(): HudLayout.Placed
	local size = Viewport.size()
	local jump = Viewport.jumpButton()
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
		jump = if jump
			then { left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
			else nil,
		railButtons = Rail.count(),
		devTab = Viewport.devTab(),
	})
end

-- Whose choices the picker over the build bar shows: those of the Sorter or Cargo Tube picked. Nil while it is away.
function Placed.pickerKind(): PickerLayout.Kind?
	local target = Store.buildTarget()
	if target == nil or not Store.buildActive() or not Settings.isConfigurable(target.typeId) then
		return nil
	end
	return if target.typeId == "sorter" then "sorter" else "tube"
end

-- Where that picker is, while it is up.
function Placed.picker(): HudLayout.Rect?
	local kind = Placed.pickerKind()
	local bar = Placed.now().bar
	return if kind and bar then PickerLayout.rect(Viewport.compact(), kind, bar) else nil
end

-- Where a pointer at the edge of the screen may go now, in design pixels: see EdgeAim.clearOf. Every pointer there asks
-- this, so that they all keep clear of the same things: anything new that opens over the HUD goes in `up` here. `taken`
-- has the pointers that go first.
function Placed.free(gap: number, half: number, taken: { EdgeAim.Taken }?): EdgeAim.Free
	local now = Placed.now()
	local size = Viewport.size()
	local building = Store.buildActive()
	local jump = Viewport.jumpButton()
	local buttons: { left: number, top: number }? = nil
	if building and jump and Store.inputMode() == "touch" then
		local box =
			{ left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
		local hammer = HudLayout.hammer(Viewport.compact(), size.X, size.Y, box)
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
	}, gap, half)
end

return Placed
