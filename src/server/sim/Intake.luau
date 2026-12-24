--!strict
-- Decides whether a player's build request goes ahead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildPolicy = require(script.Parent.BuildPolicy)
local Draft = require(script.Parent.Draft)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local Types = require(ReplicatedStorage.Shared.sim.Types)

-- The most ClearBelts one request may hold. The game sends them one at a time. Each one works out the plot's links again if
-- they have changed, which takes milliseconds on a big plot, so hundreds would stop the server for everyone.
local MOST_CLEARS = 1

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
local function describe(draft: Draft.Draft, command: Types.Command): { BuildPolicy.Change }
	if command.kind == "Place" then
		return {
			{
				kind = "Place",
				typeId = command.typeId,
				floor = command.floor,
				tier = command.tier or 1,
				owned = draft:count(command.typeId, command.floor),
			},
		}
	elseif command.kind == "Move" then
		local building = draft:building(command.id)
		-- Prices differ from floor to floor.
		if building and building.floor ~= command.floor then
			local function change(kind: "Place" | "Remove", floor: number): BuildPolicy.Change
				local typeId, tier = building.typeId, building.tier
				return { kind = kind, typeId = typeId, floor = floor, tier = tier, owned = draft:count(typeId, floor) }
			end
			return { change("Remove", building.floor), change("Place", command.floor) }
		end
	elseif command.kind == "Remove" or command.kind == "SetTier" then
		local building = draft:building(command.id)
		if building then
			return {
				{
					kind = command.kind,
					typeId = building.typeId,
					floor = building.floor,
					tier = if command.kind == "SetTier" then command.tier else building.tier,
					fromTier = if command.kind == "SetTier" then building.tier else nil,
					owned = draft:count(building.typeId, building.floor),
				} :: BuildPolicy.Change,
			}
		end
	end
	return {}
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

	local clears = 0
	for _, command in commands do
		if command.kind == "ClearBelt" then
			clears += 1
			if clears > MOST_CLEARS then
				return refuse(Intake.Reason.BadRequest)
			end
		end
		local described = describe(draft, command)
		for _, change in described do
			local known = draft.view.catalog.byId[change.typeId]
			if known and change.kind ~= "Remove" and not policy.isUnlocked(player, change.typeId, change.tier) then
				return refuse(Intake.Reason.NotUnlocked)
			elseif change.kind == "SetTier" and policy.fixedTier(player, change.typeId) then
				return refuse(Intake.Reason.NotUnlocked)
			end
		end
		local ok, reason = draft:try(command)
		if not ok then
			return refuse(reason)
		end
		table.move(described, 1, #described, #changes + 1, changes)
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
