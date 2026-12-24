--!strict
-- The rules every piece of player-visible text keeps: plain words, one name for one thing, short tips, and no full
-- stop on a line that is one sentence.

local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- The most words a tip may have: Tips.MOST_WORDS in the client.
local TIP_WORDS = 5

-- Words a ten-year-old wouldn't know, or that are the code's names for things, each with what the game says instead.
local PLAIN: { [string]: string } = {
	please = "say what to do",
	throughput = "a number a minute",
	variant = 'the find\'s own name, or "rare find"',
	tier = "Level",
	tiers = "Levels",
	node = "ore rock",
	nodes = "ore rocks",
	plot = "mine",
	rim = "Top Level",
	logistics = "Move items",
	input = "items",
	inputs = "items",
	output = "items",
	backpack = "bag",
}

-- What may follow "Core": on its own it would be a second name for the Core Drill.
local AFTER_CORE = { "Drill", "Quest", "Quests", "Shard", "Shards", "Boost", "Lit!", "LIT!" }

type Entry = { path: string, text: string }

-- Every string in the table, with where it is: "build.reasons.locked".
local function collect(node: any, path: string, into: { Entry })
	if type(node) == "string" then
		table.insert(into, { path = path, text = node })
	elseif type(node) == "table" then
		for key, value in node do
			collect(value, if path == "" then tostring(key) else `{path}.{key}`, into)
		end
	end
end

local entries: { Entry } = {}
collect(Strings, "", entries)
table.sort(entries, function(a, b)
	return a.path < b.path
end)

-- The text with its placeholders taken out, so that a placeholder's name is never read as a word. The words that one
-- picks from stay.
local function plain(text: string): string
	return (string.gsub(string.gsub(text, "{%w+:([^|}]*)|([^}]*)}", "%1 %2"), "{%w+}", ""))
end

local function wordCount(text: string): number
	local count = 0
	for _ in string.gmatch(text, "%S+") do
		count += 1
	end
	return count
end

describe("Strings", function()
	it("uses plain words", function()
		local found: { string } = {}
		for _, entry in entries do
			-- The answers to the Studio-only debug commands aren't for players.
			if string.sub(entry.path, 1, 6) ~= "debug." then
				for word in string.gmatch(string.lower(plain(entry.text)), "%a+") do
					if PLAIN[word] then
						table.insert(found, `{entry.path}: "{word}" (say {PLAIN[word]})`)
					end
				end
			end
		end
		expect(found).toEqual({})
	end)

	it("calls the Core Drill by its whole name", function()
		local found: { string } = {}
		for _, entry in entries do
			local text = plain(entry.text)
			local from = 1
			while true do
				local first, last = string.find(text, "Core", from, true)
				if first == nil or last == nil then
					break
				end
				local before = string.sub(text, math.max(first - 5, 1), first - 1)
				local after = string.match(string.sub(text, last + 1), "^ (%S+)") or ""
				after = string.gsub(after, "[%.,:]$", "")
				if before ~= "Star " and before ~= "STAR " and table.find(AFTER_CORE, after) == nil then
					table.insert(found, `{entry.path}: "{entry.text}"`)
				end
				from = last + 1
			end
		end
		expect(found).toEqual({})
	end)

	it("writes Belts, Drills, Geodes and Gems as names", function()
		local found: { string } = {}
		for _, entry in entries do
			local text = ` {plain(entry.text)} `
			for _, name in { "belts", "drills", "geodes", "gems", "a belt", "a drill", "a geode", "a gem" } do
				if string.find(text, `[^%a]{name}[^%a]`) then
					table.insert(found, `{entry.path}: "{name}"`)
				end
			end
		end
		expect(found).toEqual({})
	end)

	it("keeps a tip to five words", function()
		for id, words in Strings.tips :: { [string]: any } do
			-- Some have words for each input. A key counts as one of them.
			for _, text in if type(words) == "table" then words else { words } do
				if wordCount(text) > TIP_WORDS then
					error(`tips.{id} has {wordCount(text)} words: "{text}"`)
				end
			end
		end
	end)

	it("ends a line of one sentence without a full stop", function()
		local found: { string } = {}
		for _, entry in entries do
			local text = entry.text
			local isOne = string.find(text, "[%.!%?:] ") == nil
			if isOne and string.sub(text, -1) == "." and string.sub(text, -3) ~= "..." then
				table.insert(found, `{entry.path}: "{text}"`)
			end
		end
		expect(found).toEqual({})
	end)

	it('never says "you can", and never doubles an exclamation mark', function()
		local found: { string } = {}
		for _, entry in entries do
			local lower = string.lower(entry.text)
			if string.find(lower, "you can ", 1, true) or string.find(entry.text, "!!", 1, true) then
				table.insert(found, `{entry.path}: "{entry.text}"`)
			end
		end
		expect(found).toEqual({})
	end)
end)
