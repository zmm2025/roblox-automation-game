--!strict
-- What a changed client could send that the game's own never does: numbers for things that aren't there, and the same
-- claim many times at once. Nothing comes of it, and nothing on the server fails.

local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf = savekit.start, savekit.join, savekit.dataOf

-- Everywhere a number is sent, these don't name anything.
local NOWHERE = { 0, 7, 200, 255 }

describe("a client that sends numbers for things that aren't there", function()
	it("gets nothing from them", function()
		local session = start()
		local player = join(session)
		local other = join(session)
		player.Character = { PrimaryPart = { Position = { X = 0, Y = 3, Z = 0 } } }
		local before = table.clone(dataOf(session, player).wallet)
		local net = player.client("build/net/Client")
		for _, number in NOWHERE do
			net.MineHit.fire({ floor = number, node = number })
			session:run(0.5)
			net.MineHit.fire({ floor = 1, node = 1, plot = number })
			session:run(0.5)
			net.StrikeHit.fire({ id = number })
			net.RebuildFloor.fire({ floor = number })
			net.Subscribe.fire({ plot = number })
			net.Unsubscribe.fire({ plot = number })
			net.RequestResync.fire({ plot = number })
			net.BuyUpgrade.fire({ id = `none{number}`, max = true })
			net.ClaimReward.fire({ item = `none{number}`, variant = "none" })
			net.BuildRequest.fire({
				requestId = number,
				plot = number,
				actions = { { kind = "Remove", id = number } },
			})
			session:run(1)
		end
		expect(dataOf(session, player).wallet).toEqual(before)
		expect(session.server("src/server/play/MiningService").bag(player)).toEqual({})
		expect(dataOf(session, other).wallet.cash).toBe(0)
	end)

	it("can't build on someone else's plot", function()
		local session = start()
		local player = join(session)
		local other = join(session)
		savekit.build(session, other, { { typeId = "belt", floor = 1, x = 5, z = 5, rot = 0 } })
		local net = player.client("build/net/Client")
		net.BuildRequest.fire({
			requestId = 1,
			plot = session.plots.getPlot(other),
			actions = { { kind = "Remove", id = 1 } },
		})
		session:run(0.5)
		expect(#savekit.layoutOf(session, other)).toBe(1)
		expect(savekit.simOf(session).refusals(player)).toEqual({ NotYourPlot = 1 })
	end)
end)

describe("a client that claims the same thing over and over in one frame", function()
	it("is paid once", function()
		local session = start()
		local player = join(session)
		local net = player.client("build/net/Client")
		local data = dataOf(session, player)
		session.server("src/server/play/ProgressService").meetQuest(player)
		data.vault.cash = 500
		local cash, sparks = data.wallet.cash, data.wallet.sparks
		for _ = 1, 5 do
			net.ClaimQuest.fire()
			net.ClaimVault.fire()
			net.ClaimReward.fire({ item = "sunstone_ore", variant = "none" })
			net.BreakThrough.fire()
			net.Recore.fire()
		end
		session:run(1)
		local tuning = Content.tuning.sparks
		expect(data.wallet.cash).toBe(cash + 500)
		expect(data.wallet.sparks).toBe(sparks + tuning.quest + tuning.firstOfItem)
		expect(data.progress.layers[1].quest).toBe(2)
		expect(data.progress.deepest).toBe(1)
		expect(data.progress.recores).toBe(0)
	end)
end)
