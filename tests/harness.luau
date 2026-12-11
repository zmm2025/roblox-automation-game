--!strict
-- Test functions for the specs in tests/unit. See tests/run.luau for the runner.

export type Expectation = {
	never: Expectation,
	-- Same value (rawequal).
	toBe: (expected: unknown) -> (),
	-- Same contents, comparing tables deeply.
	toEqual: (expected: unknown) -> (),
	-- A number within `tolerance` (default 1e-6) of `expected`.
	toBeCloseTo: (expected: number, tolerance: number?) -> (),
	-- A function that errors, with `pattern` in its message when given.
	toThrow: (pattern: string?) -> (),
}

export type Result = { name: string, seconds: number, failure: string? }

local harness = {}

local path: { string } = {}
local results: { Result } = {}
local nameFilter: string? = nil

local function show(value: any, depth: number?): string
	local level = depth or 0
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) ~= "table" then
		return tostring(value)
	elseif level >= 3 then
		return "{...}"
	end
	local parts = {}
	for key, item in value do
		table.insert(parts, `[{show(key, level + 1)}] = {show(item, level + 1)}`)
	end
	table.sort(parts)
	return `\{ {table.concat(parts, ", ")} }`
end

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	elseif type(a) == "buffer" and type(b) == "buffer" then
		return buffer.tostring(a) == buffer.tostring(b)
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function build(actual: any, negated: boolean): Expectation
	-- Level 3 points the error at the line in the spec that made the assertion.
	local function check(pass: boolean, description: string)
		if pass == negated then
			error(`expected {show(actual)}{if negated then " not" else ""} {description}`, 3)
		end
	end

	return {
		toBe = function(expected: unknown)
			check(rawequal(actual, expected), `to be {show(expected)}`)
		end,
		toEqual = function(expected: unknown)
			check(deepEqual(actual, expected), `to equal {show(expected)}`)
		end,
		toBeCloseTo = function(expected: number, tolerance: number?)
			local allowed = tolerance or 1e-6
			local close = type(actual) == "number" and math.abs(actual - expected) <= allowed
			check(close, `to be within {allowed} of {expected}`)
		end,
		toThrow = function(pattern: string?)
			local ok, message = pcall(actual)
			local matched = not ok and (pattern == nil or string.find(tostring(message), pattern) ~= nil)
			local got = if ok then "it returned" else `it threw {show(tostring(message))}`
			check(matched, `to throw {if pattern then show(pattern) else "an error"}, but {got}`)
		end,
	} :: any
end

function harness.expect(actual: unknown): Expectation
	local expectation = build(actual, false)
	expectation.never = build(actual, true)
	return expectation
end

function harness.describe(name: string, body: () -> ())
	table.insert(path, name)
	body()
	table.remove(path)
end

function harness.it(name: string, body: () -> ())
	local fullName = `{table.concat(path, " > ")} > {name}`
	if nameFilter and not string.find(string.lower(fullName), string.lower(nameFilter), 1, true) then
		return
	end
	local start = os.clock()
	local ok, message: string? = xpcall(body :: () -> any, function(err)
		return tostring(err)
	end)
	table.insert(results, {
		name = fullName,
		seconds = os.clock() - start,
		failure = if ok then nil else message,
	})
end

-- For the runner: loads one spec file and returns its results.
function harness.collect(name: string, filter: string?, load: () -> ()): { Result }
	path = { name }
	results = {}
	nameFilter = filter
	local start = os.clock()
	local ok, message = pcall(load :: () -> any)
	if not ok then
		table.insert(results, {
			name = `{name} failed to load`,
			seconds = os.clock() - start,
			failure = tostring(message),
		})
	end
	return results
end

return harness
