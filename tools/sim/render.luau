--!strict
-- Draws a scenario as an SVG. Run with: node scripts/sim.mjs render

local fs = require("@lune/fs")
local process = require("@lune/process")

local Sim = require("../../src/shared/sim/Sim")
local draw = require("./draw")
local scenarios = require("./scenarios")

local scenarioName, outPath = process.args[1], process.args[2]
local floor = tonumber(process.args[3]) or 1
local tick = tonumber(process.args[4]) or 600
local cell = tonumber(process.args[5]) or 40
-- More than one frame draws them all side by side on a sheet, one tick apart.
local frames = tonumber(process.args[6]) or 1
local columns = tonumber(process.args[7]) or 1

local scenario = scenarios[scenarioName]
if scenario == nil then
	local names = {}
	for name in scenarios do
		table.insert(names, name)
	end
	table.sort(names)
	print(`There is no scenario called {scenarioName}. There are: {table.concat(names, ", ")}`)
	process.exit(1)
end

local world = Sim.new(scenario.content)
world:addPlot(1, 1)
if scenario.floors > 1 then
	world:apply(1, { kind = "UnlockFloor", floor = scenario.floors })
end
world:apply(1, { kind = "LoadLayout", buildings = scenario.layout })
world:step()
for _, event in world:drainStats(1).events do
	if event.kind == "Rejected" then
		local at = event.command :: any
		error(`{at.typeId} at {at.x}, {at.z} on floor {at.floor}: {event.reason}`)
	end
end

local cash = 0
local sold: { [string]: number } = {}
local function advance()
	world:step()
	local stats = world:drainStats(1)
	cash += stats.soldValue
	for id, variants in stats.soldCount do
		for _, count in variants do
			sold[id] = (sold[id] or 0) + count
		end
	end
end

local function soldLines(): { string }
	local lines = {}
	for id, count in sold do
		table.insert(lines, `{string.gsub(id, "_", " ")} sold: {count}`)
	end
	table.sort(lines)
	return lines
end

while world:tick(1) < tick do
	advance()
end

local parts: { string } = {}
local width, height = 0, 0
for frame = 0, frames - 1 do
	local now = world:tick(1)
	local title = `{scenarioName} · floor {floor} · tick {now} · ${cash} sold`
	local power = world:power(1)
	if power > 0 then
		title ..= ` · power +{power // 10}%`
	end
	if frames == 1 then
		title ..= ` · hash {string.format("%08x", world:hash(1))}`
	end
	local body, w, h = draw(world, 1, floor, cell, title, soldLines())
	width, height = w, h
	table.insert(parts, `<g transform="translate({frame % columns * w} {frame // columns * h})">{body}</g>`)
	advance()
end

width *= columns
height *= math.ceil(frames / columns)
fs.writeFile(
	outPath,
	`<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" font-family="Segoe UI, Arial, sans-serif">\n{table.concat(
		parts,
		"\n"
	)}\n</svg>\n`
)
print(`{width}x{height}`)
