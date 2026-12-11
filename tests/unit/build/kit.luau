--!strict
-- A plot to try build mode's planning on.

local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Preview = place.load("src/client/build/Preview")
local Sim = place.load("src/shared/sim/Sim")

-- The real content, but for the first floor's ore, which the tests' layouts go around.
local content = table.clone(Content)
content.floors = table.clone(Content.floors)
content.floors[1] = table.clone(Content.floors[1])
content.floors[1].nodes = {}
for _, at in { { 11, 17 }, { 6, 16 }, { 16, 16 }, { 4, 9 }, { 18, 9 }, { 11, 5 } } do
	local node = table.clone(Content.floors[1].nodes[1])
	node.x, node.z = at[1], at[2]
	table.insert(content.floors[1].nodes, node)
end

local kit = { N = 0, E = 1, S = 2, W = 3 }

-- Lists of { typeId, x, z, rot, tier?, floor?, config? }.
export type Entries = { { any } }

-- A world with a few buildings on its plot 1, which has three floors.
function kit.world(entries: Entries): any
	local world = Sim.new(content)
	world:addPlot(1, 0)
	world:apply(1, { kind = "UnlockFloor", floor = 3 })
	for _, entry in entries do
		world:apply(1, {
			kind = "Place",
			typeId = entry[1],
			x = entry[2],
			z = entry[3],
			rot = entry[4],
			tier = entry[5],
			floor = entry[6] or 1,
			config = entry[7],
		})
	end
	kit.step(world)
	return world
end

-- Runs a tick, and fails if a command was refused.
function kit.step(world: any)
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			error(`{event.command.kind} was refused: {event.reason}`)
		end
	end
end

function kit.preview(entries: Entries): any
	return Preview.new(kit.world(entries), 1)
end

-- Runs commands on a world for real.
function kit.apply(world: any, commands: { any })
	for _, command in commands do
		world:apply(1, command)
	end
	kit.step(world)
end

-- What is built, as sorted text.
function kit.built(world: any): { string }
	local list = {}
	for _, b in world:layout(1) do
		table.insert(list, `{b.typeId} {b.floor} {b.x} {b.z} {b.rot} {b.tier}`)
	end
	table.sort(list)
	return list
end

return kit
