--!strict
-- What a player finds when they come back: their factory as they left it, and their quest where it was.

local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")
local savekit = require("../../savekit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local NODES = Content.floors[1].nodes

-- Drills on the first rocks of floor 1.
local function drills(count: number): { any }
	local list = {}
	for index = 1, count do
		local node = NODES[index]
		table.insert(list, { typeId = "drill", floor = 1, x = node.x, z = node.z, rot = 2 })
	end
	return list
end

local function idOf(session: any, player: any, typeId: string): number?
	local found = nil
	savekit.simOf(session).world():forEachBuilding(session.plots.getPlot(player), function(building)
		if building.typeId == typeId then
			found = building.id
		end
	end)
	return found
end

describe("coming back", function()
	it("finds a paused Drill still paused", function()
		local session = savekit.start()
		local player = savekit.join(session)
		savekit.build(session, player, drills(1))
		local sim = savekit.simOf(session)
		local plotIndex = session.plots.getPlot(player)
		sim.issue(plotIndex, { kind = "Pause", id = idOf(session, player, "drill"), paused = true })
		session:run(0.5)
		expect((sim.world():view(plotIndex, idOf(session, player, "drill") :: number))).toBe("Paused")

		session:leave(player)
		session:run(1)
		local again = savekit.join(session, 1)
		session:run(1)
		local back = session.plots.getPlot(again)
		local id = idOf(session, again, "drill")
		expect(id).never.toBe(nil)
		expect((sim.world():view(back, id :: number))).toBe("Paused")
	end)

	-- A guard, not a bug found: this passed before the paused fix too. It keeps a met `have` quest from going back to
	-- unmet, and from being said again, while the factory is put back.
	it("finds a met quest for so many buildings still met, and isn't told it again", function()
		local session = savekit.start()
		local player = savekit.join(session)
		-- Layer 1's quest for four Drills.
		local number = 0
		for index, quest in Content.quests[1] do
			if quest.goal.kind == "have" and quest.goal.id == "drill" then
				number = index
			end
		end
		local progress = savekit.dataOf(session, player).progress
		progress.layers[1] = { quest = number, sold = 0 }
		savekit.build(session, player, drills(Content.quests[1][number].goal.count))
		session:run(1)
		expect(savekit.dataOf(session, player).progress.layers[1].met).toBe(true)

		session:leave(player)
		session:run(1)
		local again = session:join(1)
		local told = 0
		local everUnmet = false
		again.client("build/net/Client").Reward.on(function(message: any)
			if message.kind == "QuestMet" then
				told += 1
			end
		end)
		for _ = 1, 30 do
			session:run(0.1)
			local data = savekit.dataOf(session, again)
			if data and data.progress.layers[1].met ~= true then
				everUnmet = true
			end
		end
		expect(everUnmet).toBe(false)
		expect(told).toBe(0)
	end)
end)
