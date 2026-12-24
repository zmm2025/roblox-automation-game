--!strict
-- Hyper Veins, Rush Quests and the server's events, running on the server with real players' clients.

local Content = require("../../../src/shared/content/Content")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

type Table = { [string]: any }

local function start(): any
	return place.start({ play = true, quiet = true })
end

-- Puts a player at a point on a floor of a plot, in cells.
local function stand(session: any, player: any, x: number, z: number, floor: number?, plotIndex: number?)
	local plot = plotIndex or session.plots.getPlot(player)
	local wx, wy, wz = WorldConfig.cellToWorldXYZ(plot, floor or 1, x, z)
	player.Character = { PrimaryPart = { Position = { X = wx, Y = wy + 3, Z = wz } } }
end

local function standAt(player: any, x: number, y: number, z: number)
	player.Character = { PrimaryPart = { Position = { X = x, Y = y, Z = z } } }
end

local function server(session: any, name: string): any
	return session.server(`src/server/play/{name}`)
end

-- Joins, and keeps what the server tells the player. Unless `isNew`, the player has their first line running already,
-- past the quest that keeps a new player's surprises back (see rules/Calm).
local function join(session: any, isNew: boolean?): (any, Table)
	local player = session:join()
	if not isNew then
		local progress = server(session, "ProgressService")
		for _ = 1, Content.events.calm.quest do
			progress.completeQuest(player)
		end
	end
	local heard: Table = { world = {}, rush = {}, hits = {}, strikes = {}, Wallet = nil }
	local net = player.client("build/net/Client")
	net.Wallet.on(function(message: any)
		heard.Wallet = message
	end)
	net.Backpack.on(function(message: any)
		heard.Backpack = message
	end)
	local lists: { [string]: { any } } =
		{ WorldEvent = heard.world, Rush = heard.rush, MineResult = heard.hits, StrikeResult = heard.strikes }
	for name, list in lists do
		net[name].on(function(message: any)
			table.insert(list, message)
		end)
	end
	stand(session, player, 2, 2)
	session:run(0.5)
	return player, heard
end

local function dataOf(session: any, player: any): any
	return server(session, "PlayerData").get(player)
end

local function find(list: { any }, kind: string): { any }
	local found = {}
	for _, message in list do
		if message.kind == kind then
			table.insert(found, message)
		end
	end
	return found
end

local function last(list: { any }, kind: string): any
	local found = find(list, kind)
	return found[#found]
end

local function hitNode(session: any, player: any, floor: number, node: number, plot: number?)
	player.client("build/net/Client").MineHit.fire({ floor = floor, node = node, plot = plot })
	session:run(0.45)
end

local function hitStrike(session: any, player: any, id: number)
	player.client("build/net/Client").StrikeHit.fire({ id = id })
	session:run(0.45)
end

-- Opens a player's plot down to a layer, as if they had got there.
local function reach(session: any, player: any, layer: number)
	local progress = server(session, "ProgressService")
	while dataOf(session, player).progress.deepest < layer do
		progress.completeQuest(player)
	end
	session:run(0.5)
end

describe("a new player", function()
	it("gets no Hyper Vein, meteor of their own or event banner while they lay their first line", function()
		local session = start()
		local player, heard = join(session, true)
		local events = server(session, "EventService")
		session:run(Content.handTools.hyperVein.maxIntervalSeconds + Content.events.miniMeteor.atSeconds)
		expect(#find(heard.world, "Vein")).toBe(0)
		expect(dataOf(session, player).progress.miniMeteor).toBe(false)
		-- The server's events still run, but they aren't told.
		local told = false
		for _, message in find(heard.world, "Schedule") do
			told = told or message.event ~= nil
		end
		expect(told).toBe(false)
		expect(events.state() ~= nil).toBe(true)
	end)

	it("hears about the next event once past the first quests", function()
		local session = start()
		local player, heard = join(session, true)
		for _ = 1, Content.events.calm.quest do
			server(session, "ProgressService").completeQuest(player)
		end
		session:run(Content.events.server.firstSeconds + 2)
		local told = false
		for _, message in find(heard.world, "Schedule") do
			told = told or message.event ~= nil
		end
		-- Unless a Hyper Vein of theirs started just before, which keeps the banner back.
		expect(told or #find(heard.world, "Vein") > 0).toBe(true)
	end)
end)

describe("Hyper Veins", function()
	it("come on their own after a few minutes, on the owner's floor", function()
		local session = start()
		local player, heard = join(session)
		-- One that falls due while the first server event is on waits until after it, and a while longer.
		local tools = Content.handTools.hyperVein
		local calm = Content.events.calm
		session:run(tools.maxIntervalSeconds + 90 + tools.waitSeconds + calm.veinAfterEventSeconds + calm.gapSeconds)
		local vein = last(heard.world, "Vein")
		expect(vein ~= nil).toBe(true)
		expect(vein.plot).toBe(session.plots.getPlot(player))
		expect(vein.floor).toBe(1)
		local node = Content.floors[1].nodes[vein.node]
		expect(node.item).toBe("sunstone_ore")
	end)

	it("give three times the ore, and overcharge the floor on the fifth hit", function()
		local session = start()
		local player, heard = join(session)
		local plotIndex = session.plots.getPlot(player)
		local veins = server(session, "VeinService")
		expect(veins.begin(player)).toBe(true)
		local state = veins.state(player)
		local node = Content.floors[1].nodes[state.vein.node]
		stand(session, player, node.x - 1, node.z + 1)
		for _ = 1, 5 do
			hitNode(session, player, 1, state.vein.node)
		end
		expect(heard.hits[1].hit).toEqual({ kind = "Ore", item = node.item, count = 3 })
		local overcharge = last(heard.world, "Overcharge")
		expect(overcharge.plot).toBe(plotIndex)
		expect(overcharge.floor).toBe(1)
		expect(overcharge.endsAt > 0).toBe(true)
		expect(veins.state(player).overcharge.floor).toBe(1)
		-- It runs out.
		session:run(Content.handTools.hyperVein.overchargeSeconds + 1)
		expect(veins.state(player).overcharge).toBe(nil)
	end)

	it("can be hit by a neighbour, who gets the ore and helps the owner", function()
		local session = start()
		local owner, ownerHeard = join(session)
		local helper, helperHeard = join(session)
		local plotIndex = session.plots.getPlot(owner)
		local veins = server(session, "VeinService")
		veins.begin(owner)
		local vein = veins.state(owner).vein
		local node = Content.floors[1].nodes[vein.node]
		-- Any other node of theirs is out of bounds.
		local other = if vein.node == 1 then 2 else 1
		local otherNode = Content.floors[1].nodes[other]
		stand(session, helper, otherNode.x - 1, otherNode.z + 1, 1, plotIndex)
		hitNode(session, helper, 1, other, plotIndex)
		expect(#helperHeard.hits).toBe(0)

		stand(session, helper, node.x - 1, node.z + 1, 1, plotIndex)
		for _ = 1, 5 do
			hitNode(session, helper, 1, vein.node, plotIndex)
		end
		expect(#helperHeard.hits).toBe(5)
		expect(helperHeard.hits[1].plot).toBe(plotIndex)
		expect(helperHeard.hits[1].hit.count).toBe(3)
		expect(#find(ownerHeard.world, "Helped")).toBe(5)
		expect(last(ownerHeard.world, "Overcharge").helper).toBe(helper.Name)
		expect(veins.state(owner).overcharge.floor).toBe(1)
	end)

	it("come twice as often once the layer 6 quest says so", function()
		local session = start()
		local player, heard = join(session)
		dataOf(session, player).progress.veinRate = 2
		local veins = server(session, "VeinService")
		-- Long enough for one, even if it waits out a server event and a while after.
		local vein = Content.handTools.hyperVein
		local calm = Content.events.calm
		session:run(vein.maxIntervalSeconds + 90 + vein.waitSeconds + calm.veinAfterEventSeconds + calm.gapSeconds)
		session:run(Content.handTools.hyperVein.durationSeconds)
		-- The next one is due in at most half the longest wait.
		expect(veins.state(player).nextIn <= Content.handTools.hyperVein.maxIntervalSeconds / 2).toBe(true)
		expect(#find(heard.world, "Vein") >= 1).toBe(true)
	end)

	it("end on a floor that a Recore shuts", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 2)
		stand(session, player, 6, 14, 2)
		local veins = server(session, "VeinService")
		veins.begin(player)
		expect(veins.state(player).vein.floor).toBe(2)
		session.plots.relock(session.plots.getPlot(player))
		session:run(1)
		expect(veins.state(player).vein).toBe(nil)
		expect(#find(heard.world, "VeinEnded")).toBe(1)
	end)
end)

describe("Rush Quests", function()
	it("aren't offered while the guide is teaching layer 1", function()
		local session = start()
		local _, heard = join(session)
		session:run(Content.events.rush.maxIntervalSeconds + 60)
		expect(#find(heard.rush, "Offered")).toBe(0)
	end)

	it("are offered later, won by selling enough, and pay cash and Sparks", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 2)
		session:run(Content.events.rush.maxIntervalSeconds + 5)
		-- With nothing sold, there's nothing to ask for.
		expect(#find(heard.rush, "Offered")).toBe(0)
		expect(server(session, "RushService").offer(player)).toBe(true)
		session:run(0.2)
		local offer = find(heard.rush, "Offered")[1]
		expect(offer.kind).toBe("Offered")
		expect(offer.item).toBe("sporeglass_ore")
		expect(offer.sparks).toBe(Content.tuning.sparks.rushQuest)
		local sparks = dataOf(session, player).wallet.sparks
		local cash = dataOf(session, player).wallet.cash
		server(session, "MiningService").fill(player, offer.item, offer.count)
		stand(session, player, 12, 21)
		session:run(1)
		local won = last(heard.rush, "Won")
		expect(won ~= nil).toBe(true)
		expect(dataOf(session, player).wallet.sparks).toBe(sparks + offer.sparks)
		-- The sale itself paid too.
		expect(dataOf(session, player).wallet.cash >= cash + offer.cash).toBe(true)
	end)

	it("quietly go when time runs out, taking nothing", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 2)
		local rush = server(session, "RushService")
		rush.offer(player)
		local wallet = table.clone(dataOf(session, player).wallet)
		session:run(Content.events.rush.durationSeconds + 1)
		expect(last(heard.rush, "Missed") ~= nil).toBe(true)
		expect(dataOf(session, player).wallet.cash).toBe(wallet.cash)
		expect(dataOf(session, player).wallet.sparks).toBe(wallet.sparks)
		expect(rush.state(player).active).toBe(nil)
	end)
end)

describe("Rush Quests that can't be done", function()
	it("end once the factory has sold none of the item for a minute", function()
		local session = start()
		local player, heard = join(session)
		reach(session, player, 2)
		local rush = server(session, "RushService")
		-- Offered on demand, with nothing being made.
		rush.offer(player)
		session:run(Content.events.rush.measureSeconds - 5)
		expect(rush.state(player).active ~= nil).toBe(true)
		session:run(6)
		expect(rush.state(player).active).toBe(nil)
		expect(last(heard.rush, "Missed") ~= nil).toBe(true)
	end)

	it("are put away on a client that rejoins, since the server starts afresh", function()
		local session = start()
		local _, heard = join(session)
		expect(heard.rush[1].kind).toBe("Missed")
	end)
end)

describe("server events", function()
	it("count down to the first one for everyone who joins", function()
		local session = start()
		local _, heard = join(session)
		local schedule = last(heard.world, "Schedule")
		expect(schedule.event).toBe(nil)
		expect(schedule.nextAt > 0).toBe(true)
	end)

	it("run Gold Rush with five times the luck, and pay everyone there", function()
		local session = start()
		local player, heard = join(session)
		local events = server(session, "EventService")
		events.force("goldRush")
		session:run(0.2)
		expect(last(heard.world, "Schedule").event).toBe("goldRush")
		expect(events.luckPermille()).toBe(Content.events.goldRush.luckPermille)
		local sparks = dataOf(session, player).wallet.sparks
		session:run(Content.events.server.kinds[1].maxSeconds + 1)
		session:run(0.2)
		expect(events.luckPermille()).toBe(1000)
		expect(last(heard.world, "Schedule").event).toBe(nil)
		expect(dataOf(session, player).wallet.sparks).toBe(sparks + Content.tuning.sparks.serverEvent)
		-- Taking part is a small notice of its own, never a prize.
		expect(last(heard.world, "Thanks").event).toBe("goldRush")
		expect(#find(heard.world, "Prize")).toBe(0)
	end)

	it("run Overdrive at double speed after charging up, then back to normal, through a Recore", function()
		local session = start()
		local player = join(session)
		local plotIndex = session.plots.getPlot(player)
		local world = session.server("src/server/sim/SimService").world()
		local events = server(session, "EventService")
		events.force("overdrive")
		session:run(1)
		expect(world:speed(plotIndex)).toBe(1000)
		session:run(Content.events.overdrive.chargeSeconds + 1)
		expect(world:speed(plotIndex)).toBe(Content.events.overdrive.speedPermille)
		-- A plot emptied by a Recore catches up.
		session.server("src/server/sim/SimService").resetPlot(plotIndex)
		session:run(1)
		expect(world:speed(plotIndex)).toBe(Content.events.overdrive.speedPermille)
		events.finish()
		session:run(0.5)
		expect(world:speed(plotIndex)).toBe(1000)
	end)

	it("drop meteors on free cells of each plot and the ledges, for their owners to mine", function()
		local session = start()
		local player, heard = join(session)
		local other, otherHeard = join(session)
		local plotIndex = session.plots.getPlot(player)
		local events = server(session, "EventService")
		events.force("meteorShower")
		session:run(0.2)
		local state = events.state()
		local mine, theirs, ledge = nil, nil, 0
		for _, strike in state.strikes do
			if strike.plot == plotIndex then
				mine = strike
			elseif strike.plot == 0 then
				ledge += 1
			else
				theirs = strike
			end
		end
		expect(mine ~= nil and theirs ~= nil).toBe(true)
		expect(ledge).toBe(Content.events.meteor.perLedge)
		expect(#last(heard.world, "Strikes").strikes).toBe(#state.strikes)
		-- Each says when it goes: with the event, on the clock the event's own times are on.
		local ends = last(heard.world, "Schedule").endsAt
		for _, strike in last(heard.world, "Strikes").strikes do
			expect(math.abs(strike.endsAt - ends) < 0.01).toBe(true)
		end

		-- Someone else's is out of bounds.
		standAt(other, mine.x, mine.y, mine.z)
		hitStrike(session, other, mine.id)
		expect(#otherHeard.strikes).toBe(0)

		-- Room for all of it.
		dataOf(session, player).upgrades.bigger_bag = 5
		standAt(player, mine.x + 3, mine.y, mine.z)
		for _ = 1, Content.events.meteor.hits do
			hitStrike(session, player, mine.id)
		end
		expect(#heard.strikes).toBe(Content.events.meteor.hits)
		expect(heard.strikes[1].hit.kind).toBe("Ore")
		expect(heard.strikes[1].hit.item).toBe("sunstone_ore")
		expect(heard.strikes[Content.events.meteor.gemEvery].hit.kind).toBe("Gem")
		local gone = last(heard.world, "StrikeGone")
		expect(gone.id).toBe(mine.id)
		expect(gone.mined).toBe(true)

		-- When it ends, the rest go, and only those who mined get Sparks.
		local sparks = dataOf(session, other).wallet.sparks
		events.finish()
		session:run(0.2)
		expect(#events.state().strikes).toBe(0)
		expect(last(heard.world, "Thanks").sparks).toBe(Content.tuning.sparks.serverEvent)
		expect(last(heard.world, "Thanks").escaped).toBe(false)
		expect(dataOf(session, other).wallet.sparks).toBe(sparks)
		expect(#find(otherHeard.world, "Thanks")).toBe(0)
	end)

	it("never drop a meteor on a building", function()
		local session = start()
		local player = join(session)
		local plotIndex = session.plots.getPlot(player)
		-- Fill most of floor 1 with belts.
		local belts = {}
		for z = 0, 21 do
			for x = 2, 23 do
				table.insert(belts, { typeId = "belt", floor = 1, x = x, z = z, rot = 0, tier = 1, config = 0 })
			end
		end
		session.server("src/server/sim/SimService").place(plotIndex, belts)
		session:run(0.5)
		local events = server(session, "EventService")
		events.force("meteorShower")
		local world = session.server("src/server/sim/SimService").world()
		for _, strike in events.state().strikes do
			if strike.plot == plotIndex then
				local _, _, cellX, cellZ = WorldConfig.locate({ X = strike.x, Y = strike.y - 1, Z = strike.z })
				for dx = -1, 0 do
					for dz = -1, 0 do
						local x, z = math.floor(cellX :: number) + dx, math.floor(cellZ :: number) + dz
						expect(world:buildingAt(plotIndex, 1, x, z)).toBe(nil)
					end
				end
			end
		end
	end)

	it("put the Giant Geode on the Top Level for everyone to crack together", function()
		local session = start()
		local a, aHeard = join(session)
		local b, bHeard = join(session)
		local c, cHeard = join(session)
		local events = server(session, "EventService")
		events.force("giantGeode")
		local geode = events.state().strikes[1]
		expect(geode.item).toBe("geode")
		expect(geode.left).toBe(Content.events.giantGeode.hitsPerPlayer * 3)
		standAt(a, geode.x + 9, geode.y, geode.z)
		standAt(b, geode.x - 9, geode.y, geode.z)
		local sparks = dataOf(session, c).wallet.sparks
		for _ = 1, geode.left do
			if #events.state().strikes == 0 then
				break
			end
			a.client("build/net/Client").StrikeHit.fire({ id = geode.id })
			b.client("build/net/Client").StrikeHit.fire({ id = geode.id })
			session:run(0.45)
		end
		expect(#events.state().strikes).toBe(0)
		for _, heard in { aHeard, bHeard } do
			local prize = last(heard.world, "Prize")
			expect(prize.event).toBe("giantGeode")
			expect(#prize.gems).toBe(Content.events.giantGeode.gems)
			expect(prize.cash > 0).toBe(true)
		end
		-- Someone who never hit it gets nothing.
		expect(#find(cHeard.world, "Prize")).toBe(0)
		expect(dataOf(session, c).wallet.sparks).toBe(sparks)
		-- Cracking it ends the event for everyone at once: no chip or Go to an empty stage, and no second card.
		session:run(0.2)
		expect(events.state().running).toBe(nil)
		expect(last(cHeard.world, "Schedule").event).toBe(nil)
		expect(events.finish()).toBe(false)
		local sparksA = dataOf(session, a).wallet.sparks
		session:run(Content.events.server.kinds[1].maxSeconds + 1)
		for _, heard in { aHeard, bHeard } do
			expect(#find(heard.world, "Prize")).toBe(1)
			expect(#find(heard.world, "Thanks")).toBe(0)
		end
		expect(dataOf(session, a).wallet.sparks).toBe(sparksA)
	end)

	it("say the Giant Geode got away when it runs out uncracked, with Sparks for those who helped", function()
		local session = start()
		local a, aHeard = join(session)
		local b, bHeard = join(session)
		local events = server(session, "EventService")
		events.force("giantGeode")
		local geode = events.state().strikes[1]
		standAt(a, geode.x + 9, geode.y, geode.z)
		a.client("build/net/Client").StrikeHit.fire({ id = geode.id })
		session:run(0.45)
		local sparks = dataOf(session, a).wallet.sparks
		events.finish()
		session:run(0.2)
		expect(#find(aHeard.world, "Prize")).toBe(0)
		local thanks = last(aHeard.world, "Thanks")
		expect(thanks.escaped).toBe(true)
		expect(thanks.sparks).toBe(Content.tuning.sparks.serverEvent)
		expect(dataOf(session, a).wallet.sparks).toBe(sparks + Content.tuning.sparks.serverEvent)
		-- Who never hit it hears nothing.
		expect(#find(bHeard.world, "Thanks")).toBe(0)
		expect(b ~= nil).toBe(true)
	end)

	it("give a new player their own meteor at about five minutes, once, clear of the server's events", function()
		local session = start()
		local player, heard = join(session)
		local events = server(session, "EventService")
		session:run(Content.events.miniMeteor.atSeconds - 1)
		expect(dataOf(session, player).progress.miniMeteor).toBe(false)
		local waited = 0
		while not dataOf(session, player).progress.miniMeteor and waited < 300 do
			session:run(1)
			waited += 1
		end
		expect(dataOf(session, player).progress.miniMeteor).toBe(true)
		-- Not while a server event is running, or about to.
		expect(events.state().running).toBe(nil)
		session:run(0.2)
		local strikes = last(heard.world, "Strikes")
		expect(strikes ~= nil).toBe(true)
		expect(#strikes.strikes).toBe(1)
		expect(strikes.strikes[1].plot).toBe(session.plots.getPlot(player))
		-- It goes by itself, with no event running: its own two minutes from when it fell.
		local left = strikes.strikes[1].endsAt - session.now
		expect(left > 0 and left <= Content.events.miniMeteor.lifeSeconds).toBe(true)
		expect(dataOf(session, player).progress.miniMeteor).toBe(true)
		local mini = strikes.strikes[1].id
		session:run(Content.events.miniMeteor.lifeSeconds + 1)
		local gone = find(heard.world, "StrikeGone")
		local went = false
		for _, message in gone do
			went = went or message.id == mini and not message.mined
		end
		expect(went).toBe(true)
		local count = #find(heard.world, "Strikes")
		session:run(Content.events.miniMeteor.atSeconds)
		expect(dataOf(session, player).progress.miniMeteor).toBe(true)
		-- Only a server event's meteors come after it.
		for i = count + 1, #find(heard.world, "Strikes") do
			for _, strike in find(heard.world, "Strikes")[i].strikes do
				expect(strike.id ~= mini).toBe(true)
			end
		end
	end)

	it("tell everyone else about a Golden find, and not the finder", function()
		local session = start()
		local finder, finderHeard = join(session)
		local _, otherHeard = join(session)
		local plotIndex = session.plots.getPlot(finder)
		local node = Content.floors[1].nodes[1]
		local sim = session.server("src/server/sim/SimService")
		sim.place(plotIndex, {
			{ typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2, tier = 1, config = 0 },
		})
		session:run(0.5)
		local drill = sim.world():buildingAt(plotIndex, 1, node.x, node.z)
		sim.issue(plotIndex, { kind = "SetNextVariant", drillId = drill.id, variant = "golden" })
		session:run(4)
		local told = last(otherHeard.world, "RareFind")
		expect(told ~= nil).toBe(true)
		expect(told.variant).toBe("golden")
		expect(told.item).toBe("sunstone_ore")
		expect(told.player).toBe(finder.Name)
		expect(last(finderHeard.world, "RareFind")).toBe(nil)
	end)
end)
