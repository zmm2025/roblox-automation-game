-- bytes a second to each of six players, with a view of all six plots
local root = require("@lune/process").args[1]
local place = require("./tests/place")
local simkit = require("./tests/simkit")
local kind = require("@lune/process").args[1]
local S = simkit.S
local put = simkit.put
local Content = require("./src/shared/content/Content")
local Showcase = require("./src/client/factory/Showcase")
local session = place.start({ latency = 0.08, jitter = 0.04, quiet = true })
local sim = session.server("src/server/sim/SimService")
local function fast(plot)
	local layout = {}
	if kind == "crackers" then
		for floor, def in Content.floors do
			for _, node in def.nodes do
				if node.item == "geode" then
					for rot = 0, 3 do
						local dx, dz = ({ [0] = 0, 2, 0, -2 })[rot], ({ [0] = -2, 0, 2, 0 })[rot]
						local set = {
							put("drill", node.x, node.z, rot, { floor = floor, tier = 3 }),
							put("cracker", node.x + dx, node.z + dz, rot, { floor = floor, tier = 3 }),
							put("cash_portal", node.x + 2 * dx, node.z + 2 * dz, rot, { floor = floor }),
						}
						local before = #sim.place(plot, {})
						if before == 0 then
							local left = sim.place(plot, set)
							if #left == 0 then break end
							-- take back what did fit
							session:run(0.2)
							for _, b in set do
								local at = sim.world():buildingAt(plot, floor, b.x, b.z)
								if at and at.id > 0 and at.x == b.x and at.z == b.z and at.typeId == b.typeId then sim.issue(plot, { kind = "Remove", id = at.id }) end
							end
							session:run(0.2)
						end
					end
				end
			end
		end
	else
		local left = sim.place(plot, Showcase.layout())
		if #left > 0 then print("left out", #left) end
	end
end
local players = {}
for i = 1, 6 do
	local p = session:join()
	p.camera = { X = 0, Y = 0, Z = 0 }
	players[i] = p
	session:run(0.3)
	sim.unlockFloor(i, #Content.floors)
	sim.issue(i, { kind = "UnlockRecipe", recipeId = "crack_geode_rare" })
	fast(i)
end
session:run(60)
local rolls0 = {}
local world = sim.world()
for i = 1, 6 do rolls0[i] = world.plots[i].rolls end
local r0 = players[1].client("src/client/sim/SimClient").stats().resyncs
session.sent = { messages = 0, bytes = 0, largest = 0 }
session:run(300)
local rolls = 0
for i = 1, 6 do rolls += world.plots[i].rolls - rolls0[i] end
local crackers, buildings = 0, 0
world:forEachBuilding(1, function(b) buildings += 1 crackers += if b.typeId == "cracker" then 1 else 0 end)
print(string.format("%s: %d buildings and %d crackers a plot, %.1f rolls/s on six plots; %.1f messages/s, %.0f bytes/s a player, largest %d; snapshot %.1f KB; fetches %d; in view %d",
	kind, buildings, crackers, rolls / 300, session.sent.messages / 300 / 6, session.sent.bytes / 300 / 6, session.sent.largest, buffer.len(world:snapshot(1)) / 1024,
	players[1].client("src/client/sim/SimClient").stats().resyncs - r0, (function() local n = 0 for _ in players[1].client("src/client/sim/SimClient").stats().plots do n += 1 end return n end)()))
