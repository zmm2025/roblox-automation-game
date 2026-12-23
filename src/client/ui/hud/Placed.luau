--!strict
-- Where everything on the HUD is right now: HudLayout, given what is on the screen. Read inside a Vide effect or
-- property, so that it is worked out again when what it reads changes.

local HudLayout = require("../HudLayout")
local Rail = require("./Rail")
local SlimGoals = require("./SlimGoals")
local Store = require("../../state/Store")
local Viewport = require("../Viewport")

local Placed = {}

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
		slimWidth = if Store.buildActive() and Viewport.compact() then SlimGoals.needed() else nil,
		devTab = Viewport.devTab(),
	})
end

return Placed
