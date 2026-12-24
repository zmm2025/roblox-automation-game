--!strict
-- Finds every place the game reads content/Strings, by reading its source: which strings each read can give, and what
-- each Text.fill puts into them. It follows locals, such as `local words = Strings.build.rebuild`, to where they go out
-- of scope. A read with a key that is only known as the game runs, such as Strings.items[id], can give any of them.
--
-- What it can't follow, and says nothing about:
--   A table handed to a function or kept in a field, such as show(Strings.build.rebuild) or { words = Strings.shop }:
--   everything in it counts as shown, and what is read from it after that isn't checked.
--   A read with a key only known as the game runs: it is missing only if no key has it. So one variant without its
--   `banner` isn't found here; content/ContentChecks.spec checks what every id has to have.

local fs = require("@lune/fs")

local Strings = require("../src/shared/content/Strings")

local ROOT = "src"
local TABLE = "src/shared/content/Strings.luau"

-- A string or a table of them, and its path, such as "build.rebuild.done". `guessed` has the keys on the way to it that
-- are only known as the game runs.
export type Node = { path: string, value: any, guessed: { string } }
-- `code` is the whole file it is in.
export type Read = { where: string, nodes: { Node }, code: string, isFilled: boolean }
export type Fill = { where: string, templates: { Node }, names: { [string]: boolean }? }
export type Missing = { where: string, key: string }
export type Scan = { reads: { Read }, fills: { Fill }, missing: { Missing }, code: string }

type Local = { name: string, nodes: { Node }?, indent: number }

local stringscan = {}

local function sources(dir: string, found: { string }): { string }
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			sources(path, found)
		elseif string.match(entry, "%.luau$") and path ~= TABLE then
			table.insert(found, path)
		end
	end
	return found
end

local function child(node: Node, key: any, isGuess: boolean): Node
	local guessed = node.guessed
	if isGuess and type(key) == "string" then
		guessed = table.clone(guessed)
		table.insert(guessed, key)
	end
	return {
		path = if node.path == "" then tostring(key) else `{node.path}.{key}`,
		value = node.value[key],
		guessed = guessed,
	}
end

-- Every string at or under a node.
function stringscan.leaves(node: Node, found: { Node }?): { Node }
	local all = found or {}
	if type(node.value) == "table" then
		for key in node.value do
			stringscan.leaves(child(node, key, true), all)
		end
	else
		table.insert(all, node)
	end
	return all
end

function stringscan.root(): Node
	return { path = "", value = Strings, guessed = {} }
end

local function step(nodes: { Node }, key: any): { Node }
	local after = {}
	for _, node in nodes do
		if type(node.value) == "table" and node.value[key] ~= nil then
			table.insert(after, child(node, key, false))
		end
	end
	return after
end

local function anyKey(nodes: { Node }): { Node }
	local after = {}
	for _, node in nodes do
		if type(node.value) == "table" then
			for key in node.value do
				table.insert(after, child(node, key, true))
			end
		end
	end
	return after
end

-- Follows ".a.b[c]" from `at`. Returns what it can give, where it ends, and the first key that isn't there.
local function follow(code: string, at: number, from: { Node }): ({ Node }, number, string?)
	local nodes = from
	while true do
		local castEnd = select(2, string.find(code, "^%s*::%s*any%)", at))
		if castEnd then
			at = castEnd + 1
		end
		local _, nameEnd, name = string.find(code, "^%.([%a_][%w_]*)", at)
		local _, indexEnd, index = string.find(code, "^(%b[])", at)
		if nameEnd then
			local after = step(nodes, name)
			if #after == 0 then
				return {}, nameEnd + 1, name
			end
			nodes, at = after, nameEnd + 1
		elseif indexEnd then
			local quoted, number =
				string.match(index :: string, '^%["([^"]*)"%]$'), string.match(index :: string, "^%[(%d+)%]$")
			local after = if quoted
				then step(nodes, quoted)
				elseif number then step(nodes, tonumber(number))
				else anyKey(nodes)
			if #after == 0 then
				return {}, indexEnd + 1, index :: string
			end
			nodes, at = after, indexEnd + 1
		else
			return nodes, at, nil
		end
	end
end

-- Blanks out comments, so that positions stay the same.
local function withoutComments(code: string): string
	local function blank(text: string): string
		return (string.gsub(text, "[^\n]", " "))
	end
	code = string.gsub(code, "%-%-%[%[.-%]%]", blank)
	code = string.gsub(`\n{code}`, "\n%s*%-%-[^\n]*", blank)
	return (string.gsub(string.sub(code, 2), "[ \t]%-%- [^\n]*", blank))
end

-- The names that a table of values sets, given its source. Not those in anything inside it.
local function namesSet(values: string): { [string]: boolean }
	local names = {}
	local flat = string.gsub(string.gsub(string.sub(values, 2, -2), "%b()", ""), "%b{}", "")
	for name in string.gmatch(`,{flat}`, "[,;]%s*([%a_][%w_]*)%s*=[^=]") do
		names[name] = true
	end
	return names
end

-- The Text.fill whose arguments start at `first`, and where its template ends.
local function fillAt(code: string, first: number, where: string): (Fill, number)
	local last = select(2, string.find(code, "^%b()", first - 1)) :: number
	-- The template ends at the first comma that isn't in any brackets.
	local depth, comma = 0, last
	for at = first, last do
		local char = string.sub(code, at, at)
		if string.find(char, "[%(%[{]") then
			depth += 1
		elseif string.find(char, "[%)%]}]") then
			depth -= 1
		elseif char == "," and depth == 0 then
			comma = at
			break
		end
	end
	local given = string.sub(code, comma + 1, last - 1)
	local values = string.match(given, "^%s*(%b{})%s*,?%s*$")
	local variable = string.match(given, "^%s*([%a_][%w_]*)%s*$")
	if variable then
		-- The last table that a local of that name was made with.
		for made in string.gmatch(string.sub(code, 1, first), `local {variable}[^=\n]*= (%b\{})`) do
			values = made
		end
	end
	return { where = where, templates = {}, names = if values then namesSet(values) else nil }, comma
end

-- Where a local's value ends: a choice goes on over the next lines.
local function valueEnd(code: string, lineEnd: number): number
	while true do
		local _, stop, word = string.find(code, "^\n\t+(%l+)[^\n]*", lineEnd + 1)
		if stop == nil or not table.find({ "then", "else", "elseif", "or", "and" }, word :: string) then
			return lineEnd
		end
		lineEnd = stop
	end
end

local function scanFile(path: string, code: string, scan: Scan)
	local locals: { Local } = {}
	local fills: { { first: number, last: number, fill: Fill } } = {}
	local lineStart, line = 1, 0

	local function find(name: string): { Node }?
		if name == "Strings" then
			return { stringscan.root() }
		end
		for index = #locals, 1, -1 do
			if locals[index].name == name then
				return locals[index].nodes
			end
		end
		return nil
	end

	-- Finds the reads between two places. Returns what they can give. A local that is only made from them isn't a use of
	-- a whole table: what is done with the local is.
	local function read(first: number, last: number, isLocal: boolean): { Node }
		local given = {}
		local at = first
		while true do
			local start, stop, name = string.find(code, "([%a_][%w_]*)", at)
			if start == nil or stop == nil or start > last then
				return given
			end
			at = stop + 1
			-- Not a field, nor a word in a string.
			local isName = string.find(string.sub(code, start - 1, start - 1), '[%w_.:/"`]') == nil
			local isKey = string.find(code, "^%s*=[^=]", at) ~= nil or string.find(code, "^%s*:%s*[%a{(]", at) ~= nil
			local from = if isName and not isKey then find(name :: string) else nil
			if from == nil then
				continue
			end
			local nodes, ending, absent = follow(code, at, from)
			local where = `{path}:{line}`
			if absent then
				table.insert(scan.missing, { where = where, key = absent })
			end
			local isTable = false
			for _, node in nodes do
				isTable = isTable or type(node.value) == "table"
			end
			-- Asking whether there is one doesn't show it.
			local isAsked = string.find(code, "^%s+and%s", ending) ~= nil
				or string.find(code, "^%s*[~=]=%s*nil", ending) ~= nil
			if not isAsked then
				table.move(nodes, 1, #nodes, #given + 1, given)
			end
			local isFilled = false
			for _, known in fills do
				if start >= known.first and start <= known.last then
					isFilled = true
					for _, node in nodes do
						if type(node.value) == "string" then
							table.insert(known.fill.templates, node)
						end
					end
				end
			end
			-- Making a local isn't a use yet.
			if not isLocal and not (isTable and isAsked) then
				table.insert(scan.reads, { where = where, nodes = nodes, code = code, isFilled = isFilled })
			end
		end
	end

	while lineStart <= #code do
		local lineEnd = (string.find(code, "\n", lineStart, true) or #code + 1) - 1
		local text = string.sub(code, lineStart, lineEnd)
		local indent = #(string.match(text, "^\t*") :: string)
		line += 1
		if string.find(text, "%S") then
			while #locals > 0 and locals[#locals].indent > indent do
				table.remove(locals)
			end
			for open in string.gmatch(text, "Text%.fill%(()") do
				local first = lineStart + (open :: any) - 1
				local fill, last = fillAt(code, first, `{path}:{line}`)
				table.insert(fills, { first = first, last = last, fill = fill })
				table.insert(scan.fills, fill)
			end

			local _, equals, name = string.find(text, "^%s*local%s+([%a_][%w_]*)[^=]*=%s")
			if name and equals and not string.find(text, "require%(") then
				local valueStart = lineStart + equals
				local stop = valueEnd(code, lineEnd)
				local value = string.gsub(string.sub(code, valueStart, stop), "%(Strings[%w_.]* :: any%)", "Strings")
				local isChoice = string.find(value, "[%({]") == nil
					or string.find(value, "^%S+ or {}$") ~= nil
					or (string.find(value, "^if [^{]*$") ~= nil and string.find(value, "Text.fill", 1, true) == nil)
				if not isChoice then
					stop = lineEnd
				end
				local given = read(valueStart, stop, isChoice)
				table.insert(
					locals,
					{ name = name, nodes = if isChoice and #given > 0 then given else nil, indent = indent }
				)
				line += select(2, string.gsub(string.sub(code, lineEnd + 1, stop), "\n", ""))
				lineEnd = stop
			else
				read(lineStart, lineEnd, false)
				-- What a function is given, or a loop goes over, hides a local of the same name.
				local hidden = string.match(text, "^%s*for%s+(.-)%s+in%s") or ""
				for given in string.gmatch(text, "function[%s%w_.:]*(%b())") do
					hidden ..= given
				end
				for other in string.gmatch(hidden, "[%a_][%w_]*") do
					table.insert(locals, { name = other, nodes = nil, indent = indent + 1 })
				end
			end
		end
		lineStart = lineEnd + 2
	end
end

-- Adds every name that a pattern finds in some code.
local function namesIn(code: string, pattern: string, found: { [string]: boolean }): { [string]: boolean }
	for name in string.gmatch(code, pattern) do
		found[name] = true
	end
	return found
end

-- The names in a string that are to be filled in: "Sell {count}x {item}" has count and item.
function stringscan.gaps(text: string): { string }
	local names = {}
	for name in string.gmatch(text, "{(%w+)[:}]") do
		table.insert(names, name)
	end
	return names
end

-- The path of every string that no read can give, in order.
function stringscan.unused(scan: Scan): { string }
	local used: { [string]: boolean } = {}
	-- A key that is only known as the game runs can come up if it is an id that the game names somewhere, or a field that
	-- the same file reads.
	local ids = namesIn(scan.code, "([%a_][%w_]*) = {", namesIn(scan.code, '"([%w_]+)"', {}))
	local fields: { [string]: { [string]: boolean } } = {}
	for _, read in scan.reads do
		local own = fields[read.code] or namesIn(read.code, "%.([%a_][%w_]*)", {})
		fields[read.code] = own
		for _, node in read.nodes do
			for _, leaf in stringscan.leaves(node) do
				local isUsed = true
				for _, key in leaf.guessed do
					isUsed = isUsed and (ids[key] or own[key]) == true
				end
				used[leaf.path] = used[leaf.path] or isUsed
			end
		end
	end
	local unused = {}
	for _, leaf in stringscan.leaves(stringscan.root()) do
		if not used[leaf.path] then
			table.insert(unused, leaf.path)
		end
	end
	table.sort(unused)
	return unused
end

function stringscan.scan(): Scan
	local scan: Scan = { reads = {}, fills = {}, missing = {}, code = "" }
	local all = {}
	for _, path in sources(ROOT, {}) do
		local code = withoutComments((string.gsub(fs.readFile(path), "\r\n", "\n")))
		table.insert(all, code)
		scanFile(path, code, scan)
	end
	scan.code = table.concat(all, "\n")
	return scan
end

return stringscan
