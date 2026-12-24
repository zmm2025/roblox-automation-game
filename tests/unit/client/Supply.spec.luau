--!strict
local harness = require("../../harness")
local factories = require("./factories")
local place = require("../../place")
local Preview = place.load("src/client/build/Preview")
local Supply = place.load("src/client/guide/Supply")
local Content = place.load("src/shared/content/Content")
local describe, it, expect = harness.describe, harness.it, harness.expect
local function n(t)
	local c = 0
	for _ in t do
		c += 1
	end
	return c
end
describe("probe", function()
	it("times", function()
		for layer = 2, 6 do
			for quest = 1, #Content.quests[layer] do
				local goal = Content.quests[layer][quest].goal
				local f = factories.by(layer, quest)
				local count = 0
				f.world:forEachBuilding(1, function()
					count += 1
				end)
				local p = Preview.new(f.world, 1)
				Supply.of(p, { knows = f.knows })
				local t = os.clock()
				local s = Supply.of(p, { knows = f.knows })
				local ms = (os.clock() - t) * 1000
				local list = {}
				for item in s.sold do
					table.insert(list, item)
				end
				table.sort(list)
				for _ = 1, 3000 do
					f.world:stepPlot(1)
				end
				f.world:drainStats(1)
				for _ = 1, 1500 do
					f.world:stepPlot(1)
				end
				local real = {}
				for item in f.world:drainStats(1).soldCount do
					table.insert(real, item)
				end
				table.sort(real)
				local a, b = table.concat(list, " "), table.concat(real, " ")
				print(
					layer,
					quest,
					goal.item or goal.id or goal.tag,
					count,
					string.format("%.1f ms", ms),
					n(s.held),
					#s.joined.nodes,
					if a == b then "same" else `\n   {a}\n   {b}`
				)
			end
		end
	end)
end)
