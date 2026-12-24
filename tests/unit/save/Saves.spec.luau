--!strict
-- Where saves are kept, and which server has one: in memory, and with the real ProfileStore in pretend data stores.

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local cloud = require("../../cloud")
local harness = require("../../harness")
local place = require("../../place")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect
local start, join, dataOf = savekit.start, savekit.join, savekit.dataOf

type Table = { [string]: any }

local KEY = savekit.KEY
local NODE = Content.floors[1].nodes[1]

local function saveNow(session: any, player: any)
	savekit.playerData(session).save(player)
end

describe("a save in memory", function()
	it("is written every few minutes, and when a layer opens", function()
		local disk: Table = {}
		local session = start({ disk = disk })
		local player = join(session)
		dataOf(session, player).wallet.cash = 77
		expect(disk[KEY].data.wallet).toBe(nil)
		session:run(301)
		expect(disk[KEY].data.wallet.cash).toBe(77)

		local progress = session.server("src/server/play/ProgressService")
		while dataOf(session, player).progress.deepest < 2 do
			progress.completeQuest(player)
		end
		expect(disk[KEY].data.progress.deepest).toBe(2)
	end)

	it("lets go of the plot of a player who leaves before it has come", function()
		local session = start({ loadSeconds = 3 })
		local player = session:join()
		local plotIndex = session.plots.getPlot(player)
		-- The pretend game frees the plot by itself, so look at who asks for it.
		local released = {}
		local release = session.plots.release
		session.plots.release = function(who: any)
			table.insert(released, who)
			release(who)
		end
		session:run(1)
		expect(dataOf(session, player)).toBe(nil)
		savekit.playerData(session).release(player)
		expect(#released).toBe(1)
		expect(released[1] == player).toBe(true)
		expect(session.plots.getOwner(plotIndex)).toBe(nil)
	end)

	it("doesn't stop anyone else's factory while it's on its way", function()
		local session = start({ loadSeconds = 3 })
		local player = session:join()
		session:run(4)
		savekit.build(session, player, {
			{ typeId = "drill", floor = 1, x = NODE.x, z = NODE.z, rot = 2, tier = 1, config = 0 },
			{ typeId = "belt", floor = 1, x = NODE.x + 1, z = NODE.z + 2, rot = 2, tier = 1, config = 0 },
		})
		local world = savekit.simOf(session).world()
		local plotIndex = session.plots.getPlot(player)
		local before = world:tick(plotIndex)
		local other = session:join()
		session:run(2)
		expect(dataOf(session, other)).toBe(nil)
		expect(world:tick(plotIndex)).toBeCloseTo(before + 20, 1)
	end)

	it("is written at the finale, too", function()
		local disk: Table = {}
		local session = start({ disk = disk })
		local player = join(session)
		local progress = session.server("src/server/play/ProgressService")
		local recore = session.server("src/server/play/RecoreService").recore
		while dataOf(session, player).progress.beacon == 0 do
			-- Past layer 4 the way down is a Recore.
			assert(progress.completeQuest(player) or recore(player), "stuck")
		end
		expect(disk[KEY].data.progress.beacon).toBe(1)
	end)

	it("moves between servers", function()
		local disk: Table = {}
		local a = start({ disk = disk })
		local b = start({ disk = disk })
		local player = join(a)
		dataOf(a, player).wallet.cash = 500
		a:leave(player)
		expect(dataOf(b, (join(b, 1))).wallet.cash).toBe(500)
	end)

	it("is only open in one server", function()
		local disk: Table = {}
		local a = start({ disk = disk })
		local b = start({ disk = disk })
		local here = join(a)
		local old = dataOf(a, here)
		old.wallet.cash = 500
		local there = b:join(1)
		savekit.runAll({ a, b }, 10)
		-- The first server let go of it, and made them leave.
		expect(here.kicked).toBe(Strings.save.ended)
		expect(#a.players).toBe(0)
		expect(dataOf(a, here)).toBe(nil)
		expect(dataOf(b, there).wallet.cash).toBe(500)
		dataOf(b, there).wallet.cash = 400
		-- Too late to count.
		old.wallet.cash = 1_000_000
		saveNow(a, here)
		a:run(400)
		b:leave(there)
		expect(disk[KEY].data.wallet.cash).toBe(400)
	end)

	it("is taken from a server that has crashed", function()
		local disk: Table = {}
		local a = start({ disk = disk })
		local b = start({ disk = disk })
		local here = join(a)
		dataOf(a, here).wallet.cash = 500
		saveNow(a, here)
		disk[KEY].owner.release = nil
		local there = b:join(1)
		b:run(40)
		expect(dataOf(b, there)).toBe(nil)
		expect(there.kicked).toBe(nil)
		b:run(20)
		expect(dataOf(b, there).wallet.cash).toBe(500)
		-- It had only frozen. It finds out when it next saves.
		dataOf(a, here).wallet.cash = 9999
		a:run(301)
		expect(here.kicked).toBe(Strings.save.ended)
		b:leave(there)
		expect(disk[KEY].data.wallet.cash).toBe(500)
	end)

	it("is left as it was when they leave before it opens", function()
		local disk: Table = {}
		local a = start({ disk = disk })
		local b = start({ disk = disk })
		local here = join(a)
		dataOf(a, here).wallet.cash = 500
		saveNow(a, here)
		disk[KEY].owner.release = nil
		local there = b:join(1)
		b:run(10)
		expect(b.plots.getPlot(there)).toBe(1)
		b:leave(there)
		expect(b.plots.getPlot(there)).toBe(nil)
		b:run(60)
		expect(there.kicked).toBe(nil)
		expect(disk[KEY].data.wallet.cash).toBe(500)
		a:leave(here)
		expect(disk[KEY].owner).toBe(nil)
	end)

	it("from a newer version of the game is left alone", function()
		local disk: Table = {}
		local session = start({ disk = disk, quiet = true })
		session:leave((join(session)))
		disk[KEY].data.version = 99
		disk[KEY].data.wallet.cash = 500
		local player = join(session, 1)
		expect(player.kicked).toBe(Strings.save.tooNew)
		expect(dataOf(session, player)).toBe(nil)
		expect(#session.players).toBe(0)
		expect(disk[KEY].data.version).toBe(99)
		expect(disk[KEY].data.wallet.cash).toBe(500)
		expect(disk[KEY].owner).toBe(nil)
	end)

	it("that makes no sense is left alone", function()
		local disk: Table = {}
		local session = start({ disk = disk, quiet = true })
		session:leave((join(session)))
		disk[KEY].data.wallet = "lots"
		local player = join(session, 1)
		expect(player.kicked).toBe(Strings.save.loadFailed)
		expect(disk[KEY].data.wallet).toBe("lots")
	end)

	it("turns away what a data store would", function()
		local saves = place.load("src/server/save/MemorySaves").new()
		local mixed: any = { 1 }
		mixed.x = 2
		local bad: { any } = { { x = 0 / 0 }, { x = print }, { [1] = 1, [3] = 3 }, mixed }
		for index, data in bad do
			local session = saves.open(index, { saving = function() end, ended = function() end }, function()
				return true
			end)
			session.data = data
			expect(function()
				session.save()
			end).toThrow()
			session.data = {}
			session.finish()
		end
	end)
end)

describe("a save in a data store", function()
	local function walletOf(clouds: any): any
		return clouds:read(1).Data.wallet
	end

	-- Joins, and waits for their data.
	local function enter(session: any, userId: number?): any
		local player = join(session, userId)
		session:run(2)
		return player
	end

	it("comes back, on the same server and on another", function()
		local clouds: any = cloud.new()
		local a = start({ cloud = clouds })
		local player = enter(a)
		savekit.buildShowcase(a, player)
		dataOf(a, player).wallet.cash = 500
		local before = savekit.sorted(savekit.layoutOf(a, player))
		a:leave(player)
		a:run(2)
		expect(walletOf(clouds).cash).toBe(500)
		expect(clouds:read(1).MetaData.ActiveSession).toBe(nil)
		expect(clouds:read(1).UserIds).toEqual({ 1 })

		local again = enter(a, 1)
		expect(savekit.sorted(savekit.layoutOf(a, again))).toEqual(before)
		dataOf(a, again).wallet.cash = 600
		a:leave(again)
		a:run(2)

		local b = start({ cloud = clouds })
		local there = enter(b, 1)
		expect(dataOf(b, there).wallet.cash >= 600).toBe(true)
		expect(savekit.sorted(savekit.layoutOf(b, there))).toEqual(before)
	end)

	it("survives leaving and coming back at once", function()
		local session = start({ cloud = cloud.new() })
		local player = enter(session)
		for visit = 1, 5 do
			dataOf(session, player).wallet.cash = visit * 100
			session:leave(player)
			player = session:join(1)
			session:run(2)
			expect(player.kicked).toBe(nil)
			expect(dataOf(session, player).wallet.cash).toBe(visit * 100)
		end
	end)

	it("is saved every few minutes, all as it was at one moment", function()
		local clouds: any = cloud.new()
		local session = start({ cloud = clouds })
		local player = enter(session)
		savekit.playerData(session).saving:Connect(function(_, data: any)
			data.wallet.cash = 42
			-- Before the data store has answered.
			session.task.delay(0.05, function()
				data.wallet.cash = 43
			end)
		end)
		session:run(620)
		expect(walletOf(clouds).cash).toBe(42)
		expect(dataOf(session, player).wallet.cash).toBe(43)
	end)

	it("is saved when the server shuts down", function()
		local clouds: any = cloud.new()
		local session = start({ cloud = clouds })
		local a = enter(session)
		local b = enter(session)
		dataOf(session, a).wallet.cash = 11
		dataOf(session, b).wallet.cash = 22
		session:close(10)
		expect(walletOf(clouds).cash).toBe(11)
		expect(clouds:read(2).Data.wallet.cash).toBe(22)
		expect(clouds:read(1).MetaData.ActiveSession).toBe(nil)
		expect(clouds:read(2).MetaData.ActiveSession).toBe(nil)
	end)

	it("is only open in one server", function()
		local clouds: any = cloud.new()
		local a = start({ cloud = clouds })
		local b = start({ cloud = clouds })
		local here = enter(a)
		local old = dataOf(a, here)
		old.wallet.cash = 500
		local there = b:join(1)
		savekit.runAll({ a, b }, 20)
		expect(here.kicked).toBe(Strings.save.ended)
		expect(dataOf(a, here)).toBe(nil)
		expect(dataOf(b, there).wallet.cash).toBe(500)
		dataOf(b, there).wallet.cash = 400
		old.wallet.cash = 1_000_000
		a:run(700)
		b:leave(there)
		b:run(2)
		expect(walletOf(clouds).cash).toBe(400)
	end)

	it("is taken from a server that has frozen, which then can't save over it", function()
		local clouds: any = cloud.new()
		local a = start({ cloud = clouds })
		local b = start({ cloud = clouds })
		local here = enter(a)
		dataOf(a, here).wallet.cash = 500
		saveNow(a, here)
		a:run(1)
		dataOf(a, here).wallet.cash = 9999
		local there = b:join(1)
		b:run(80)
		expect(dataOf(b, there).wallet.cash).toBe(500)
		a:run(700)
		expect(here.kicked).toBe(Strings.save.ended)
		b:leave(there)
		b:run(2)
		expect(walletOf(clouds).cash).toBe(500)
	end)

	it("that can't be read is left alone, and they're told", function()
		local clouds: any = cloud.new()
		local session = start({ cloud = clouds, quiet = true })
		local player = enter(session)
		dataOf(session, player).wallet.cash = 500
		session:leave(player)
		session:run(2)
		local writes = clouds.writes

		clouds.isDown = true
		local again = session:join(1)
		session:run(60)
		expect(dataOf(session, again)).toBe(nil)
		expect(again.kicked).toBe(nil)
		session:run(100)
		expect(again.kicked).toBe(Strings.save.loadFailed)
		expect(#session.players).toBe(0)
		clouds.isDown = false
		session:run(60)
		expect(clouds.writes).toBe(writes)
		expect(walletOf(clouds).cash).toBe(500)
	end)

	it("opens once the data stores are back", function()
		local clouds: any = cloud.new()
		clouds.isDown = true
		local session = start({ cloud = clouds, quiet = true })
		local player = session:join()
		session:run(30)
		expect(dataOf(session, player)).toBe(nil)
		clouds.isDown = false
		session:run(30)
		expect(dataOf(session, player) ~= nil).toBe(true)
		expect(player.kicked).toBe(nil)
	end)

	it("is written once the data stores are back", function()
		local clouds: any = cloud.new()
		local session = start({ cloud = clouds, quiet = true })
		local player = enter(session)
		dataOf(session, player).wallet.cash = 500
		clouds.isDown = true
		session:leave(player)
		session:run(30)
		expect(walletOf(clouds)).toBe(nil)
		clouds.isDown = false
		session:run(30)
		expect(walletOf(clouds).cash).toBe(500)
	end)

	it("from a newer version of the game is left alone", function()
		local clouds: any = cloud.new()
		local session = start({ cloud = clouds, quiet = true })
		local player = enter(session)
		dataOf(session, player).version = 99
		dataOf(session, player).wallet.cash = 500
		session:leave(player)
		session:run(2)
		local again = enter(session, 1)
		expect(again.kicked).toBe(Strings.save.tooNew)
		session:run(2)
		expect(clouds:read(1).Data.version).toBe(99)
		expect(walletOf(clouds).cash).toBe(500)
		expect(clouds:read(1).MetaData.ActiveSession).toBe(nil)
	end)
end)
