--!strict
-- Runs random factories for many seeds, and cuts each failure down to a small case. Run with:
--   node scripts/sim.mjs random [--seeds 5000] [--from 1] [--ticks 3000] [--fresh]
--
-- It can be stopped at any time: it keeps where it got to in build/random/state.json, and carries on from there next
-- time unless --fresh is given. Each failure's small case is written to build/random/seed-<seed>.luau.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local factorykit = require("../../tests/factorykit")

local DIR = "build/random"
local STATE = `{DIR}/state.json`

type Failure = { seed: number, rule: string, problem: string, tick: number, actions: number, file: string }
type State = { from: number, to: number, ticks: number, nextSeed: number, seconds: number, failures: { Failure } }

local function option(name: string, default: number): number
	for i, arg in process.args do
		if arg == `--{name}` then
			return assert(tonumber(process.args[i + 1]), `--{name} needs a number`)
		end
	end
	return default
end

local function flag(name: string): boolean
	return table.find(process.args, `--{name}`) ~= nil
end

local from = option("from", 1)
local ticks = option("ticks", 3000)
local to = from + option("seeds", 5000) - 1

fs.writeDir(DIR)
local state: State
if not flag("fresh") and fs.isFile(STATE) then
	state = serde.decode("json", fs.readFile(STATE))
	if state.from ~= from or state.to ~= to or state.ticks ~= ticks then
		error(`{STATE} is for seeds {state.from} to {state.to} at {state.ticks} ticks: give the same, or --fresh`)
	end
	print(`Carrying on from seed {state.nextSeed} ({#state.failures} failures so far)`)
else
	state = { from = from, to = to, ticks = ticks, nextSeed = from, seconds = 0, failures = {} }
end

local function save()
	fs.writeFile(STATE, serde.encode("json", state, true))
end

-- A failure's small case, as Luau that a unit test can play.
local function writeCase(seed: number, result: factorykit.Result, actions: { factorykit.Action }): string
	local file = `{DIR}/seed-{seed}.luau`
	local lines = {
		`-- {result.problem}`,
		`-- seed {seed}, failed at tick {result.tick}, {#actions} actions`,
		"return {",
	}
	for _, action in actions do
		table.insert(lines, `\t{factorykit.format(action)},`)
	end
	table.insert(lines, "}")
	fs.writeFile(file, table.concat(lines, "\n") .. "\n")
	return file
end

local started = os.clock()
local counted = state.seconds
local totals = { sold = 0, crafts = 0, buildings = 0 }
for seed = state.nextSeed, to do
	local options: factorykit.Options = { ticks = ticks, order = seed % 5 == 0 }
	local result = if seed % 10 == 0 then factorykit.twice(seed, options) else factorykit.run(seed, options)
	totals.sold += result.sold
	totals.crafts += result.crafts
	totals.buildings += result.buildings
	if not result.ok then
		local actions, small = factorykit.shrink(seed, result, options)
		local file = writeCase(seed, small, actions)
		table.insert(state.failures, {
			seed = seed,
			rule = result.rule or "error",
			problem = result.problem or "",
			tick = small.tick,
			actions = #actions,
			file = file,
		})
		print(`FAIL  seed {seed} at tick {result.tick}: {result.problem}`)
		print(`      cut down to {#actions} actions, failing at tick {small.tick}: {file}`)
	end
	state.nextSeed = seed + 1
	state.seconds = counted + os.clock() - started
	save()
	if seed % 100 == 0 then
		print(string.format("seed %d of %d, %d failures, %.0f s", seed, to, #state.failures, state.seconds))
	end
end

local run = to - from + 1
print(string.format("\n%d seeds of %d ticks in %.0f s (%.2f s a seed)", run, ticks, state.seconds, state.seconds / run))
print(`This time: {totals.buildings} buildings standing at the end, {totals.crafts} crafts, {totals.sold} items sold`)
local byRule: { [string]: number } = {}
for _, failure in state.failures do
	byRule[failure.rule] = (byRule[failure.rule] or 0) + 1
end
for rule, count in byRule do
	print(`  {count} failed: {rule}: {(factorykit.RULES :: any)[rule]}`)
end
if #state.failures > 0 then
	process.exit(1)
end
print("No failures.")
