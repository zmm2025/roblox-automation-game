--!strict

local Leaderboards = require("../../../src/shared/rules/Leaderboards")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Standing = Leaderboards.Standing

local function player(user: number, fields: { [string]: any }?): Standing
	local standing: any = {
		user = user,
		name = `P{user}`,
		deepest = 1,
		recores = 0,
		reachedAt = user,
		lifetime = 0,
		find = nil,
	}
	local given: { [string]: any } = fields or {}
	for key, value in given do
		standing[key] = value
	end
	return standing
end

local function users(rows: { Leaderboards.Row }): { number }
	local list = {}
	for _, row in rows do
		table.insert(list, row.user)
	end
	return list
end

local function places(rows: { Leaderboards.Row }): { number }
	local list = {}
	for _, row in rows do
		table.insert(list, row.place)
	end
	return list
end

describe("Leaderboards", function()
	it("ranks the deepest mine by layer, then Recores, then who got there first", function()
		local boards = Leaderboards.build({
			player(1, { deepest = 3, reachedAt = 50 }),
			player(2, { deepest = 4 }),
			player(3, { deepest = 3, reachedAt = 10 }),
			player(4, { deepest = 3, recores = 2, reachedAt = 90 }),
		})
		expect(users(boards.deepest)).toEqual({ 2, 4, 3, 1 })
		expect(places(boards.deepest)).toEqual({ 1, 2, 3, 4 })
		expect(boards.deepest[2].value).toBe(3)
		expect(boards.deepest[2].extra).toBe(2)
	end)

	it("gives players who tie the same place", function()
		local boards = Leaderboards.build({
			player(5, { lifetime = 100 }),
			player(2, { lifetime = 900 }),
			player(3, { lifetime = 100 }),
			player(4, { lifetime = 50 }),
		})
		expect(users(boards.richest)).toEqual({ 2, 3, 5, 4 })
		expect(places(boards.richest)).toEqual({ 1, 2, 2, 4 })
		local deep = Leaderboards.build({ player(1, { reachedAt = 7 }), player(2, { reachedAt = 7 }) })
		expect(places(deep.deepest)).toEqual({ 1, 1 })
	end)

	it("ranks finds by variant first, then by what they sell for", function()
		local boards = Leaderboards.build({
			player(1, { find = { item = "gem_secret", variant = "none" } }),
			player(2, { find = { item = "sunstone_ore", variant = "shiny" } }),
			player(3, { find = { item = "glowglass", variant = "shiny" } }),
			player(4, { find = { item = "sunstone_ore", variant = "golden" } }),
		})
		expect(users(boards.rarest)).toEqual({ 4, 3, 2, 1 })
		expect(boards.rarest[1].item).toBe("sunstone_ore")
		expect(boards.rarest[1].variant).toBe("golden")
		expect(boards.rarest[1].value).toBe(2 * 50)
	end)

	it("puts a player with no find yet last, with nothing to show", function()
		local boards = Leaderboards.build({
			player(1),
			player(2, { find = { item = "gem_common", variant = "none" } }),
			player(3),
		})
		expect(users(boards.rarest)).toEqual({ 2, 1, 3 })
		expect(places(boards.rarest)).toEqual({ 1, 2, 2 })
		expect(boards.rarest[2].item).toBe(nil)
		expect(boards.rarest[2].variant).toBe(nil)
	end)

	it("drops a player who leaves, and closes the gap", function()
		local everyone = { player(1, { lifetime = 30 }), player(2, { lifetime = 20 }), player(3, { lifetime = 10 }) }
		local before = Leaderboards.build(everyone)
		table.remove(everyone, 1)
		local after = Leaderboards.build(everyone)
		expect(users(after.richest)).toEqual({ 2, 3 })
		expect(places(after.richest)).toEqual({ 1, 2 })
		expect(Leaderboards.same(before, after)).toBe(false)
	end)

	it("shows six at most", function()
		local many = {}
		for user = 1, 9 do
			table.insert(many, player(user, { lifetime = user }))
		end
		local boards = Leaderboards.build(many)
		expect(#boards.richest).toBe(Leaderboards.MOST_ROWS)
		expect(boards.richest[1].user).toBe(9)
	end)

	it("says when nothing has changed", function()
		local a = Leaderboards.build({ player(1, { lifetime = 5 }), player(2) })
		local b = Leaderboards.build({ player(2), player(1, { lifetime = 5 }) })
		expect(Leaderboards.same(a, b)).toBe(true)
		expect(Leaderboards.same(nil, b)).toBe(false)
		expect(Leaderboards.same(nil, nil)).toBe(true)
		local c = Leaderboards.build({ player(1, { lifetime = 6 }), player(2) })
		expect(Leaderboards.same(a, c)).toBe(false)
	end)

	it("finds the rarest thing in a Collection", function()
		expect(Leaderboards.bestFind({})).toBe(nil)
		expect(Leaderboards.bestFind({ sunstone_ore = { none = false }, sunstone_bar = { none = true } })).toBe(nil)
		expect(Leaderboards.bestFind({
			sunstone_ore = { none = false, shiny = true },
			gem_rare = { none = false },
			glowglass = { shiny = false },
		})).toEqual({ item = "glowglass", variant = "shiny" })
		expect(Leaderboards.bestFind({ gem_rare = { none = false }, gem_common = { none = true } })).toEqual({
			item = "gem_rare",
			variant = "none",
		})
		expect(Leaderboards.bestFind({ nonsense = { golden = false }, sunstone_ore = { nonsense = false } })).toBe(nil)
	end)

	it("reads a player's saved data, counting layers done before a Recore", function()
		local data = {
			progress = { deepest = 1, cleared = 5, recores = 2 },
			wallet = { lifetime = 65_100 },
			codex = { sunstone_ore = { golden = false } },
		}
		local standing = Leaderboards.standing(42, "Ana", data, 3)
		expect(standing.deepest).toBe(5)
		expect(standing.recores).toBe(2)
		expect(standing.lifetime).toBe(65_100)
		expect(standing.find).toEqual({ item = "sunstone_ore", variant = "golden" })
		expect(Leaderboards.reached({ deepest = 4, cleared = 0 })).toBe(4)
	end)
end)
