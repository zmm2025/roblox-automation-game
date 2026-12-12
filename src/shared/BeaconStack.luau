--!strict
-- How a Star Beacon is stacked from its three models: the base, one segment for each tier, and the crown. Plain numbers,
-- so it also runs outside Roblox.
--
-- A tier of height H has n = round((H - base - crown) / segment) segments. The base stands on the ground, the segments
-- go up from the top of the base, and the crown goes on the last of them.
--
-- Its width is set apart from its height, so that a tall Beacon is a thick tower and not a pole: every piece is `across`
-- times as wide as modelled, so that the segments are the tier's width. The crown is also stretched upwards by
-- across ^ crownLift, so that the star isn't squashed flat, and then everything is scaled upwards by the same amount
-- about the bottom of the base, so that the tip of the star is H up.
--
-- While it's going up, segments grow out of the top of the base and push the rest up: `risen` counts them, and its
-- fraction is the one still growing, at the bottom.

local StarBeacon = require("./content/StarBeacon")
local Visuals = require("./content/Visuals")

export type Part = "base" | "segment" | "crown"

export type Piece = {
	part: Part,
	-- Of the bottom of the piece above the ground, in studs.
	y: number,
	-- How much of its height it has, from 0 to 1. Only the growing segment has less than all of it.
	grown: number,
}

export type Plan = {
	tier: number,
	segments: number,
	-- What the base and the segments are scaled by upwards, and the crown.
	scale: number,
	crownScale: number,
	-- What every piece is scaled by across, in X and Z.
	across: number,
	-- Of the tip of the star above the ground, and across the segments, in studs.
	height: number,
	width: number,
}

local BeaconStack = {}

local ART = Visuals.beacon

-- The plan for a tier, from 1.
function BeaconStack.plan(tier: number): Plan
	local level = math.clamp(tier, 1, #StarBeacon)
	local def = StarBeacon[level]
	local height, width = def.heightStuds, def.widthStuds
	local segments = math.max(math.round((height - ART.baseStuds - ART.crownStuds) / ART.segmentStuds), 0)
	local across = width / ART.segmentWidthStuds
	local lift = across ^ ART.crownLift
	local natural = ART.baseStuds + segments * ART.segmentStuds + ART.crownStuds * lift
	local scale = height / natural
	return {
		tier = level,
		segments = segments,
		scale = scale,
		crownScale = scale * lift,
		across = across,
		height = height,
		width = width,
	}
end

-- Where each piece is with `risen` segments up, from 0 to the plan's segments: the base first, then the segments from
-- the bottom, then the crown.
function BeaconStack.pieces(plan: Plan, risen: number): { Piece }
	local scale = plan.scale
	local up = math.clamp(risen, 0, plan.segments)
	local whole = math.floor(up)
	local growing = up - whole
	local list: { Piece } = { { part = "base", y = 0, grown = 1 } }
	local y = ART.baseStuds
	if growing > 0 then
		table.insert(list, { part = "segment", y = y * scale, grown = growing })
		y += ART.segmentStuds * growing
	end
	for _ = 1, whole do
		table.insert(list, { part = "segment", y = y * scale, grown = 1 })
		y += ART.segmentStuds
	end
	table.insert(list, { part = "crown", y = y * scale, grown = 1 })
	return list
end

-- How far up the crown's bottom is with `risen` segments up.
function BeaconStack.crownY(plan: Plan, risen: number): number
	local up = math.clamp(risen, 0, plan.segments)
	return (ART.baseStuds + ART.segmentStuds * up) * plan.scale
end

-- How many segments are up `t` of the way through rising from `from` of them to all of them, from 0 to 1. Each takes an
-- equal share of the time, and slows as it settles.
function BeaconStack.risen(plan: Plan, from: number, t: number): number
	local start = math.clamp(from, 0, plan.segments)
	local count = plan.segments - start
	if count <= 0 or t >= 1 then
		return plan.segments
	elseif t <= 0 then
		return start
	end
	local through = t * count
	local whole = math.floor(through)
	local part = through - whole
	-- Eased within each segment, so each lands with a stop.
	return start + whole + (1 - (1 - part) ^ 2)
end

-- How many segments have fully landed by `t`: one more each time this goes up.
function BeaconStack.landed(plan: Plan, from: number, t: number): number
	return math.floor(BeaconStack.risen(plan, from, t) + 1e-6)
end

return BeaconStack
