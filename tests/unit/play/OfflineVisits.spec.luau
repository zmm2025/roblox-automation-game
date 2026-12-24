--!strict
-- What the offline rate comes to over many visits, for people who hold items back and people who don't.

local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf = savekit.start, savekit.join, savekit.dataOf

-- One Sunstone sells for this much.
local PRICE = 2

-- A visit of some seconds, in which the plot sells `rateAt(second)` of cash each second. Returns the rate it saves.
local function visit(session: any, seconds: number, rateAt: (second: number) -> number): number
	local player = join(session, 1)
	if #savekit.layoutOf(session, player) == 0 then
		-- Without a Drill, the next visit wouldn't be paid.
		savekit.build(session, player, { { typeId = "drill", floor = 1, x = 1, z = 3, rot = 0, tier = 1 } })
	end
	local sold = savekit.simOf(session).statsDrained
	local plot = session.plots.getPlot(player)
	for second = 1, seconds do
		for tick = 1, 10 do
			-- Straight from the plot's sales, tick by tick, as running the whole game this long takes a while.
			session.now += 0.1
			local count = if tick == 1 then rateAt(second) / PRICE else 0
			sold:Fire(
				plot,
				{ soldCount = { sunstone_ore = { none = count } }, soldValue = 0, produced = {}, events = {} }
			)
		end
	end
	local data = dataOf(session, player)
	session:leave(player)
	savekit.playerData(session).skipTime(3600)
	return data.offlineRate
end

local function always(rate: number): (number) -> number
	return function()
		return rate
	end
end

describe("the offline rate over many visits", function()
	it("doesn't build up for someone who holds items back each time", function()
		for _, seconds in { 180, 300, 420, 540 } do
			local session = start()
			visit(session, 600, always(100))
			-- What they sell in the last two minutes, or three times what the factory makes.
			local most = math.min(100 * seconds / 120, 300)
			for _ = 1, 8 do
				local rate = visit(session, seconds, function(second)
					return if second > seconds - 120 then 100 * seconds / 120 else 0
				end)
				expect(rate).toBeCloseTo(most, 8)
			end
		end
	end)

	it("stays for someone who only plays for five minutes at a time", function()
		local session = start()
		visit(session, 600, always(100))
		for _ = 1, 4 do
			expect(visit(session, 300, always(100))).toBeCloseTo(100, 3)
		end
	end)

	it("counts in full for someone who upgraded a lot just before leaving", function()
		local session = start()
		visit(session, 600, always(100))
		local rate = visit(session, 300, function(second)
			return if second > 240 then 300 else 100
		end)
		-- The mean of the last two minutes, one at each rate.
		expect(rate).toBeCloseTo(200, 8)
		expect(visit(session, 300, always(300))).toBeCloseTo(300, 3)
	end)

	it("starts from the rate in a save from a server that didn't keep the ten minute mean", function()
		-- None at all, one from long before, and one from when the factory earned more.
		for _, mean in { false, 10, 500 } :: { any } do
			local disk: { [string]: any } = {}
			local session = start({ disk = disk })
			visit(session, 1, always(0))
			local data = disk[savekit.KEY].data
			data.offlineRate = 100
			data.offlineMean = mean or nil
			-- Paid at that rate, and a short look in doesn't lose it.
			local player, heard = join(session, 1)
			expect(heard.vaults[1].cash).toBeCloseTo(100 * heard.vaults[1].seconds / 2, 1)
			session:leave(player)
			savekit.playerData(session).skipTime(3600)
			expect(visit(session, 20, always(0))).toBeCloseTo(97, 3)
		end
	end)
end)
