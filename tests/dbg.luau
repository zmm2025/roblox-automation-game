local simkit = require("./simkit")
local put, run, join = simkit.put, simkit.run, simkit.join
local S, E, W = simkit.S, simkit.E, simkit.W
local function column(drills, tier, below, unlock)
	local nodes, layout = {}, run(12, 2, S, 8, 1, tier)
	for index, item in drills do
		local left = index % 2 == 1
		local x = if left then 10 else 13
		local z = 2 + (index - 1) // 2 * 2
		table.insert(nodes, { x = x, z = z, item = item })
		table.insert(layout, put("drill", x, z, if left then E else W))
	end
	local world = simkit.world(simkit.content(nodes), join(layout, below))
	if unlock then world:apply(1, { kind = "UnlockRecipe", recipeId = unlock }) world:step() end
	return world
end
local world = column({ "bar", "coal", "bar", "bar", "coal", "bar" }, 2, join({ put("assembler", 11, 10, S) }, run(12, 13, S, 9, 1, 2)))
for t = 1, 1000 do world:step() end
print(world:view(1, simkit.id(world, 11, 10)))
local st = world.plots[1].byId[simkit.id(world, 11, 10)].station
for i = 1, st.inN do print("in", world:itemId(st.inputs[i] % 1024)) end
world:forEachItem(1, 1, function(lane, pos, item) if lane.x == 12 then print(lane.z, pos, world:itemId(item)) end end)
