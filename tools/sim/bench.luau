--!strict
-- Times the simulation. Run with: node scripts/sim.mjs bench [scenario...]

local process = require("@lune/process")

local Sim = require("../../src/shared/sim/Sim")
local scenarios = require("./scenarios")

local WARM_UP = 1500
local TICKS = 2000

local function milliseconds(seconds: number): string
	return string.format("%.3f ms", seconds * 1000)
end

-- The mean time of a function, over a few calls.
local function time(calls: number, body: () -> ()): number
	local start = os.clock()
	for _ = 1, calls do
		body()
	end
	return (os.clock() - start) / calls
end

local function bench(name: string)
	local scenario = scenarios[name]
	local world = Sim.new(scenario.content)
	world:addPlot(1, 1)
	world:apply(1, { kind = "UnlockFloor", floor = scenario.floors })
	world:apply(1, { kind = "LoadLayout", buildings = scenario.layout })
	world:step()
	for _, event in world:drainStats(1).events do
		if event.kind == "Rejected" then
			error(`{event.reason}: {(event.command :: any).typeId}`)
		end
	end
	for _ = 1, WARM_UP do
		world:step()
	end

	local ticks: { number } = table.create(TICKS)
	for i = 1, TICKS do
		local start = os.clock()
		world:step()
		ticks[i] = os.clock() - start
		world:drainStats(1)
	end
	table.sort(ticks)
	local total = 0
	for _, seconds in ticks do
		total += seconds
	end

	local items = 0
	world:forEachItem(1, nil, function()
		items += 1
	end)
	for _, building in world.plots[1].byId do
		local station = building.station
		if station then
			items += station.inN + station.outN
		end
	end

	local snapshot = world:snapshot(1)
	local spare = Sim.new(scenario.content)
	local layout = world:layout(1)

	print(`{name}: {scenario.about}`)
	print(`  buildings      {#layout}`)
	print(`  items          {items}`)
	print(`  tick, mean     {milliseconds(total / TICKS)}`)
	print(`  tick, median   {milliseconds(ticks[TICKS // 2])}`)
	print(`  tick, 99%      {milliseconds(ticks[TICKS * 99 // 100])}`)
	print(string.format("  snapshot       %.1f KB", buffer.len(snapshot) / 1024))
	print(`  save           {milliseconds(time(20, function()
		world:snapshot(1)
	end))}`)
	print(`  restore        {milliseconds(time(20, function()
		spare:restore(1, snapshot)
	end))}`)
	print(`  hash           {milliseconds(time(20, function()
		world:hash(1)
	end))}`)
	print(`  layout change  {milliseconds(time(20, function()
		world.plots[1].dirty = true
		world:step()
	end) - total / TICKS)}`)
end

local names = if #process.args > 0 then process.args else { "full", "belts", "blocked" }
for _, name in names do
	if scenarios[name] == nil then
		print(`There is no scenario called {name}.`)
		process.exit(1)
	end
	bench(name)
end
