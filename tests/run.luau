--!strict
-- Runs every *.spec.luau under tests/unit.
--   lune run tests/run            all specs
--   lune run tests/run Hash       only specs whose name contains "hash"

local fs = require("@lune/fs")
local process = require("@lune/process")

local harness = require("./harness")

local ROOT = "tests/unit"
local SLOW_SECONDS = 0.5

local function findSpecs(dir: string, found: { string }): { string }
	for _, entry in fs.readDir(dir) do
		local entryPath = `{dir}/{entry}`
		if fs.isDir(entryPath) then
			findSpecs(entryPath, found)
		elseif string.match(entry, "%.spec%.luau$") then
			table.insert(found, entryPath)
		end
	end
	return found
end

local seedText = process.env.TEST_SEED
if seedText then
	math.randomseed(tonumber(seedText) :: number)
end
local filter: string? = process.args[1]
local specs = findSpecs(ROOT, {})
table.sort(specs)

local passed = 0
local failures: { harness.Result } = {}
local start = os.clock()

for _, spec in specs do
	local name = string.gsub(string.sub(spec, #ROOT + 2), "%.spec%.luau$", "")
	local results = harness.collect(name, filter, function()
		-- The path is only known at run time, so the type checker can't follow it.
		local load = require :: any
		load(`./unit/{string.gsub(string.sub(spec, #ROOT + 2), "%.luau$", "")}`)
	end)
	for _, result in results do
		local slow = if result.seconds >= SLOW_SECONDS then string.format(" (%.2fs)", result.seconds) else ""
		if result.failure then
			table.insert(failures, result)
			print(`FAIL  {result.name}{slow}`)
		else
			passed += 1
			print(`ok    {result.name}{slow}`)
		end
	end
end

if #failures > 0 then
	print("\nFailures:")
	for _, result in failures do
		print(`\n  {result.name}\n    {string.gsub(result.failure or "", "\n", "\n    ")}`)
	end
end

local total = passed + #failures
print(string.format("\n%d passed, %d failed in %d spec files (%.2fs)", passed, #failures, #specs, os.clock() - start))

if total == 0 then
	print(if filter then `No tests match "{filter}".` else `No tests found under {ROOT}.`)
end
process.exit(if #failures > 0 or total == 0 then 1 else 0)
