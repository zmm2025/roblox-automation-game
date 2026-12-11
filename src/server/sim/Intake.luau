--!strict
-- Decides whether a player's build request goes ahead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildPolicy = require(script.Parent.BuildPolicy)
local Draft = require(script.Parent.Draft)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Types = require(ReplicatedStorage.Shared.sim.Types)

local Intake = {}

-- Why a request is refused. The ones from Placement.Reason and Draft can be sent too.
Intake.Reason = table.freeze({
	Ok = "Ok",
	RateLimited = "RateLimited",
	NotYourPlot = "NotYourPlot",
	BadRequest = "BadRequest",
	NotUnlocked = "NotUnlocked",
	CannotAfford = "CannotAfford",
	FloorFull = Draft.FLOOR_FULL,
})

-- What the player must have unlocked for a command, and what it's charged as. Only for commands that pass the draft.
local function describe(draft: Draft.Draft, command: Types.Command): BuildPolicy.Change?
	if command.kind == "Place" then
		return {
			kind = "Place",
			typeId = command.typeId,
			floor = command.floor,
			tier = command.tier or 1,
			owned = draft:count(command.typeId, command.floor),
		}
	elseif command.kind == "Remove" or command.kind == "SetTier" then
		local building = draft:building(command.id)
		if building then
			return {
				kind = command.kind,
				typeId = building.typeId,
				floor = building.floor,
				tier = if command.kind == "SetTier" then command.tier else building.tier,
				fromTier = if command.kind == "SetTier" then building.tier else nil,
				owned = draft:count(building.typeId, building.floor),
			} :: BuildPolicy.Change
		end
	end
	return nil
end

-- Runs all of a request's commands on the draft and settles the price, or changes nothing. Returns a reason.
function Intake.accept(player: Player, draft: Draft.Draft, commands: { Types.Command }): string
	local policy = BuildPolicy.get()
	local mark = draft:mark()
	local changes: { BuildPolicy.Change } = {}

	local function refuse(reason: string): string
		draft:rollback(mark)
		return reason
	end

	for _, command in commands do
		local change = describe(draft, command)
		local known = change and draft.view.catalog.byId[change.typeId]
		if change and known and change.kind ~= "Remove" then
			if not policy.isUnlocked(player, change.typeId, change.tier) then
				return refuse(Intake.Reason.NotUnlocked)
			end
		end
		local ok, reason = draft:try(command)
		if not ok then
			return refuse(reason)
		end
		if change then
			table.insert(changes, change)
		end
	end

	if #changes > 0 then
		local price = policy.price(player, changes)
		if price > 0 then
			if not policy.charge(player, price) then
				return refuse(Intake.Reason.CannotAfford)
			end
		elseif price < 0 then
			policy.refund(player, -price)
		end
	end
	return Placement.Reason.Ok
end

return Intake
