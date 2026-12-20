--!strict
-- Why something can't be built, in a few words.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.content.Strings)

local reasons = Strings.build.reasons

-- By the reasons of Placement, BeltPlan and the server's Intake.
local TEXT: { [string]: string } = {
	Occupied = reasons.occupied,
	Blocked = reasons.occupied,
	OutOfBounds = reasons.outOfBounds,
	OnNode = reasons.onNode,
	NotOnNode = reasons.needsNode,
	FloorLocked = reasons.wrongFloor,
	FloorFull = reasons.floorFull,
	NotYourPlot = reasons.outOfBounds,
	NotUnlocked = reasons.locked,
	CannotAfford = reasons.cantAfford,
	BridgeLocked = reasons.bridgeLocked,
	OutputSide = reasons.outputSide,
	UnknownBuilding = reasons.gone,
	BeltSpeed = reasons.beltSpeed,
	NotABelt = reasons.notABelt,
	BadTier = Strings.selection.maxTier,
	RateLimited = Strings.errors.tooFast,
}

local Reasons = {}

function Reasons.text(reason: string): string
	return TEXT[reason] or Strings.errors.generic
end

return Reasons
