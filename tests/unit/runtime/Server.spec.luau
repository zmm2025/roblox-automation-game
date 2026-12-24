--!strict
-- The parts of the server's side of the simulation that decide things.

local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local harness = require("../../harness")
local place = require("../../place")
local simkit = require("../../simkit")

local BuildPolicy = place.load("src/server/sim/BuildPolicy")
local Draft = place.load("src/server/sim/Draft")
local Intake = place.load("src/server/sim/Intake")
local TokenBucket = place.load("src/server/sim/TokenBucket")

local describe, it, expect = harness.describe, harness.it, harness.expect
local N, E, S = simkit.N, simkit.E, simkit.S
local put, run = simkit.put, simkit.run

local PLAYER: any = { UserId = 1 }
local NODES = { { x = 11, z = 17, item = "ore" }, { x = 4, z = 9, item = "ore" } }

describe("TokenBucket", function()
	it("allows a burst, then a steady rate", function()
		local bucket = TokenBucket.new({ burst = 20, perSecond = 10 }, 100)
		local function takeMany(now: number): number
			local count = 0
			while bucket:take(now) do
				count += 1
			end
			return count
		end
		expect(takeMany(100)).toBe(20)
		expect(takeMany(100.05)).toBe(0)
		expect(takeMany(100.15)).toBe(1)
		expect(takeMany(101.15)).toBe(10)
		expect(takeMany(1000)).toBe(20)
	end)

	it("doesn't mind a clock that goes back", function()
		local bucket = TokenBucket.new({ burst = 1, perSecond = 1 }, 100)
		expect(bucket:take(50)).toBe(true)
		expect(bucket:take(50)).toBe(false)
	end)
end)

local function asPlace(entry: Types.LayoutBuilding): any
	local command: any = table.clone(entry)
	command.kind = "Place"
	return command
end

-- A draft of a world with some buildings on it.
local function draftOf(layout: { Types.LayoutBuilding }, cap: number?): (any, any)
	local world = simkit.world(simkit.content(NODES, 3), layout)
	return Draft.new(world, 1, cap or 500), world
end

-- Runs commands on a draft and returns why each was refused, or "Ok".
local function try(draft: any, commands: { any }): { string }
	local reasons = {}
	for _, command in commands do
		local _, reason = draft:try(command)
		table.insert(reasons, reason)
	end
	return reasons
end

describe("Draft", function()
	it("knows about commands that are still waiting", function()
		local draft = draftOf({ put("belt", 5, 5, N) })
		local belt = asPlace(put("belt", 6, 6, N))
		expect(try(draft, { belt, belt })).toEqual({ "Ok", "Occupied" })
		expect(try(draft, { { kind = "Remove", id = 1 }, { kind = "Remove", id = 1 } })).toEqual({
			"Ok",
			"UnknownBuilding",
		})
		expect(try(draft, { asPlace(put("belt", 5, 5, N)) })).toEqual({ "Ok" })
	end)

	it("moves buildings", function()
		local draft = draftOf({ put("forge", 5, 5, N), put("belt", 8, 8, N) })
		local world = draft.world
		local forge, belt = simkit.id(world, 5, 5), simkit.id(world, 8, 8)
		expect(try(draft, {
			{ kind = "Move", id = forge, floor = 1, x = 6, z = 6, rot = E },
			{ kind = "Move", id = belt, floor = 1, x = 7, z = 7, rot = E },
			{ kind = "Move", id = belt, floor = 1, x = 5, z = 5, rot = E },
			{ kind = "Move", id = belt, floor = 2, x = 5, z = 5, rot = E },
			{ kind = "Move", id = 99, floor = 2, x = 5, z = 5, rot = E },
			{ kind = "Move", id = -1, floor = 2, x = 5, z = 5, rot = E },
		})).toEqual({ "Ok", "Occupied", "Ok", "Ok", "UnknownBuilding", "UnknownBuilding" })
		expect(draft:count("belt", 1)).toBe(0)
		expect(draft:count("belt", 2)).toBe(1)
	end)

	it("only upgrades upwards", function()
		local draft = draftOf({ put("belt", 5, 5, N) })
		expect(try(draft, {
			{ kind = "SetTier", id = 1, tier = 1 },
			{ kind = "SetTier", id = 1, tier = 2 },
			{ kind = "SetTier", id = 1, tier = 2 },
			{ kind = "SetTier", id = 1, tier = 4 },
			{ kind = "SetTier", id = 1, tier = 3 },
		})).toEqual({ "BadTier", "Ok", "BadTier", "BadTier", "Ok" })
	end)

	it("turns lifts around", function()
		local draft = draftOf({
			put("lift", 5, 5, N, { floor = 2, config = 0 }),
			put("belt", 5, 5, N, { floor = 1 }),
		})
		local lift = simkit.id(draft.world, 5, 5, 2)
		local belt = simkit.id(draft.world, 5, 5, 1)
		expect(try(draft, {
			{ kind = "Configure", id = lift, config = 1 },
			{ kind = "Remove", id = belt },
			{ kind = "Configure", id = lift, config = 1 },
			asPlace(put("belt", 5, 5, N, { floor = 3 })),
			asPlace(put("belt", 5, 5, N, { floor = 1 })),
		})).toEqual({ "Occupied", "Ok", "Ok", "Ok", "Occupied" })
	end)

	it("opens floors that are about to be unlocked", function()
		local world = Sim.new(simkit.content(NODES, 3))
		world:addPlot(1, 1)
		world:step()
		local draft = Draft.new(world, 1, 500)
		expect(try(draft, {
			asPlace(put("belt", 5, 5, N, { floor = 2 })),
			{ kind = "UnlockFloor", floor = 2 },
			asPlace(put("belt", 5, 5, N, { floor = 2 })),
			asPlace(put("belt", 10, 22, N, { floor = 2 })),
			asPlace(put("belt", 5, 5, N, { floor = 3 })),
			{ kind = "UnlockFloor", floor = 9 },
		})).toEqual({ "FloorLocked", "Ok", "Ok", "Occupied", "FloorLocked", "UnknownFloor" })
	end)

	it("stops at the most buildings a floor may have", function()
		local draft = draftOf({ put("belt", 5, 5, N), put("belt", 5, 5, N, { floor = 2 }) }, 2)
		expect(try(draft, {
			asPlace(put("belt", 6, 5, N)),
			asPlace(put("belt", 7, 5, N)),
			{ kind = "Move", id = simkit.id(draft.world, 5, 5, 2), floor = 1, x = 8, z = 5, rot = N },
			{ kind = "Move", id = simkit.id(draft.world, 5, 5, 1), floor = 1, x = 8, z = 5, rot = N },
			{ kind = "Remove", id = simkit.id(draft.world, 5, 5, 1) },
			asPlace(put("belt", 7, 5, N)),
		})).toEqual({ "Ok", "FloorFull", "FloorFull", "Ok", "Ok", "Ok" })
	end)

	it("can be rolled back", function()
		local draft = draftOf({ put("belt", 5, 5, N) })
		local mark = draft:mark()
		try(draft, {
			asPlace(put("forge", 6, 6, N)),
			{ kind = "Remove", id = 1 },
			asPlace(put("belt", 5, 5, N)),
		})
		draft:rollback(mark)
		expect(draft:count("belt", 1)).toBe(1)
		expect(draft:count("forge", 1)).toBe(0)
		expect(try(draft, {
			asPlace(put("belt", 5, 5, N)),
			asPlace(put("forge", 6, 6, N)),
			{ kind = "SetTier", id = 1, tier = 2 },
		})).toEqual({ "Occupied", "Ok", "Ok" })
	end)

	-- Anything the draft allows and the simulation doesn't would be lost after it had been paid for.
	it("agrees with the simulation about random commands", function()
		local rng = simkit.rng(11)
		local world = simkit.world(simkit.content(NODES, 3), {})
		local tried, allowed = 0, 0
		for _ = 1, 400 do
			local ids = {}
			world:forEachBuilding(1, function(building)
				table.insert(ids, building.id)
			end)
			table.sort(ids)
			local draft = Draft.new(world, 1, 10_000)
			local refused: { string } = {}
			for _ = 1, rng(1, 8) do
				local choice = rng(1, 10)
				local id = if #ids > 0 and rng(1, 12) > 1 then ids[rng(1, #ids)] else rng(1, 400)
				local x, z = rng(0, 24), rng(0, 24)
				local command: any
				if choice <= 4 then
					command = simkit.randomPlace(world, rng)
				elseif choice == 5 then
					local tier = rng(1, 4)
					command = { kind = "Place", typeId = "belt", floor = rng(1, 4), x = x, z = z, rot = 1, tier = tier }
				elseif choice == 6 then
					command = { kind = "Remove", id = id }
				elseif choice <= 8 then
					command = { kind = "Move", id = id, floor = rng(1, 3), x = x, z = z, rot = rng(0, 3) }
				elseif choice == 9 then
					command = { kind = "SetTier", id = id, tier = rng(1, 4) }
				else
					command = { kind = "Configure", id = id, config = rng(0, 3) }
				end
				if command then
					tried += 1
					local ok, reason = draft:try(command)
					if ok then
						allowed += 1
						world:apply(1, command)
					elseif reason == "BadConfig" then
						-- The draft is stricter about settings than the simulation, which takes any number for a
						-- building that has none. Those never reach it.
						continue
					else
						table.insert(refused, `{command.kind} {reason}`)
						world:apply(1, command)
					end
				end
			end
			world:step()
			local rejected = {}
			for _, event in world:drainStats(1).events do
				if event.kind == "Rejected" then
					table.insert(rejected, `{event.command.kind} {event.reason}`)
				end
			end
			expect(refused).toEqual(rejected)
		end
		expect(tried > 1000 and allowed > 300 and allowed < tried).toBe(true)
	end)
end)

describe("accept", function()
	-- Runs `body` with a policy of its own.
	local function withPolicy(changes: any, body: () -> ())
		local before = BuildPolicy.get()
		local policy = table.clone(before)
		for name, value in changes do
			policy[name] = value
		end
		BuildPolicy.set(policy)
		local ok, message = pcall(body :: () -> any)
		BuildPolicy.set(before)
		if not ok then
			error(message, 0)
		end
	end

	local function places(layout: { Types.LayoutBuilding }): { Types.Command }
		local commands = {}
		for _, entry in layout do
			table.insert(commands, asPlace(entry))
		end
		return commands
	end

	it("does all of a request or none of it", function()
		local draft = draftOf({ put("belt", 5, 5, N) })
		expect(Intake.accept(PLAYER, draft, places(run(1, 5, E, 8)))).toBe("Occupied")
		expect(draft:count("belt", 1)).toBe(1)
		expect(Intake.accept(PLAYER, draft, places(run(1, 5, E, 4)))).toBe("Ok")
		expect(draft:count("belt", 1)).toBe(5)
	end)

	it("lets a request replace a belt with a bridge", function()
		local draft = draftOf({ put("belt", 5, 5, N) })
		expect(Intake.accept(PLAYER, draft, {
			asPlace(put("belt", 4, 5, E)),
			{ kind = "Remove", id = 1 },
			asPlace(put("bridge", 5, 5, N)),
			asPlace(put("belt", 6, 5, E)),
		})).toBe("Ok")
	end)

	it("asks whether things are unlocked", function()
		local asked = {}
		withPolicy({
			isUnlocked = function(player, typeId, tier)
				expect(player).toBe(PLAYER)
				table.insert(asked, `{typeId} {tier}`)
				return tier < 3
			end,
		}, function()
			local draft = draftOf({ put("forge", 5, 5, N) })
			expect(Intake.accept(PLAYER, draft, places({ put("belt", 1, 1, N, { tier = 3 }) }))).toBe("NotUnlocked")
			expect(Intake.accept(PLAYER, draft, { { kind = "SetTier", id = 1, tier = 2 } })).toBe("Ok")
			expect(Intake.accept(PLAYER, draft, { { kind = "SetTier", id = 1, tier = 3 } })).toBe("NotUnlocked")
			expect(Intake.accept(PLAYER, draft, { { kind = "Remove", id = 1 } })).toBe("Ok")
		end)
		expect(asked).toEqual({ "belt 3", "forge 2", "forge 3" })
	end)

	it("charges for the whole request at once", function()
		local quoted, charged, refunded
		local rich = true
		withPolicy({
			price = function(_, changes)
				quoted = changes
				local total = 0
				for _, change in changes do
					total += if change.kind == "Remove" then -5 else 10
				end
				return total
			end,
			charge = function(_, amount)
				charged = amount
				return rich
			end,
			refund = function(_, amount)
				refunded = amount
			end,
		}, function()
			local draft = draftOf({ put("drill", 11, 17, S), put("belt", 5, 5, N) })
			local drill, belt = simkit.id(draft.world, 11, 17), simkit.id(draft.world, 5, 5)
			local request: any = {
				asPlace(put("drill", 4, 9, S)),
				{ kind = "SetTier", id = drill, tier = 2 },
				{ kind = "Move", id = belt, floor = 1, x = 6, z = 5, rot = N },
			}
			rich = false
			expect(Intake.accept(PLAYER, draft, request)).toBe("CannotAfford")
			expect(draft:count("drill", 1)).toBe(1)
			rich = true
			expect(Intake.accept(PLAYER, draft, request)).toBe("Ok")
			expect(charged).toBe(20)
			expect(quoted).toEqual({
				{ kind = "Place", typeId = "drill", floor = 1, tier = 1, owned = 1 },
				{ kind = "SetTier", typeId = "drill", floor = 1, tier = 2, fromTier = 1, owned = 2 },
			})

			expect(Intake.accept(PLAYER, draft, { { kind = "Remove", id = drill } })).toBe("Ok")
			expect(refunded).toBe(5)
			expect(quoted).toEqual({ { kind = "Remove", typeId = "drill", floor = 1, tier = 2, owned = 2 } })
		end)
	end)

	-- Each clear after a move makes the simulation work out the whole plot's links again.
	it("clears belts a few times a tick, not hundreds", function()
		local draft, world = draftOf(run(1, 5, E, 8))
		local clear = { kind = "ClearBelt", id = 1, whole = true }
		local function turn(rot: number): any
			return { kind = "Move", id = 1, floor = 1, x = 1, z = 5, rot = rot }
		end
		local turns: { any } = {}
		for i = 1, 250 do
			table.insert(turns, turn(i % 2))
			table.insert(turns, clear)
		end
		expect(Intake.accept(PLAYER, draft, turns)).toBe("RateLimited")
		expect(draft:building(1).rot).toBe(E)
		-- One that was refused doesn't count, and requests in the same tick add up.
		local reasons = {}
		for i = 1, 5 do
			table.insert(reasons, Intake.accept(PLAYER, draft, { turn(i % 2), clear }))
		end
		expect(reasons).toEqual({ "Ok", "Ok", "Ok", "RateLimited", "RateLimited" })
		-- The next tick has a draft of its own.
		expect(Intake.accept(PLAYER, Draft.new(world, 1, 500), { clear })).toBe("Ok")
	end)

	it("doesn't charge for a request that is refused", function()
		local charged = false
		withPolicy({
			price = function()
				return 1
			end,
			charge = function()
				charged = true
				return true
			end,
		}, function()
			local draft = draftOf({ put("belt", 5, 5, N) })
			Intake.accept(PLAYER, draft, places({ put("belt", 4, 5, N), put("belt", 5, 5, N) }))
		end)
		expect(charged).toBe(false)
	end)
end)
