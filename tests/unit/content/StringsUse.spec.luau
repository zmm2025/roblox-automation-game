--!strict
-- The strings table and the code that reads it agree: every string is shown somewhere, every read is of a string that is
-- there, and every {gap} in one is filled. See tests/stringscan.luau for how the reads are found.
--
-- It goes by the source, so it doesn't replace a check of what every item, building or variant must have. It passes these
-- without a word:
--   What is done with a table of strings once it is handed to a function or kept in a field.
--   A string shown with its gaps still in it, or missing, through a key only known as the game runs: Strings.items[id].
--   The files in BY_HAND. For the guide it checks that each name it sets is one a string may ask for, but not that a
--   step sets the ones its own line asks for.
-- And it fails on code that is right but that it can't read: values for Text.fill that are set one at a time
-- (values.count = 3) rather than in one table, or a string picked in an `if` statement rather than an `if` expression.

local fs = require("@lune/fs")

local Content = require("../../../src/shared/content/Content")
local Recore = require("../../../src/shared/rules/Recore")
local Strings = require("../../../src/shared/content/Strings")
local Text = require("../../../src/shared/util/Text")
local Wallet = require("../../../src/shared/rules/Wallet")
local harness = require("../../harness")
local stringscan = require("../../stringscan")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Strings that no read is found for, and why they are kept.
local KEPT: { [string]: string } = {
	["tips.belt_backed_up_gamepad"] = "BackedUpTip puts its name together",
	["tips.belt_backed_up_touch"] = "BackedUpTip puts its name together",
	["game.shortDescription"] = "for the game's page on Roblox: see docs/before-publishing.md",
}

-- Files with a Text.fill whose string or values are only known as the game runs, so they can't be checked from here.
local BY_HAND: { [string]: string } = {
	["src/client/guide/Guide.luau"] = "the guide's lines, checked below",
	["src/client/state/Tips.luau"] = "the tips, checked below",
	["src/client/ui/dev/DevButtons.luau"] = "its own words, only in Studio",
	["src/client/ui/dev/DevPanel.luau"] = "its own words, only in Studio",
	["src/shared/util/NumberFormat.luau"] = "days, hours and minutes, which its own tests cover",
	["src/shared/util/Text.luau"] = "Text.fill itself",
}

-- Strings read outside a Text.fill, and what fills them.
local PASSED_ON: { [string]: string } = {
	["orders.unlockCard.many"] = "MomentQueue.collapse",
	["numbers.days"] = "NumberFormat.duration",
	["numbers.hours"] = "NumberFormat.duration",
	["numbers.minutes"] = "NumberFormat.duration",
}

-- What the guide and the tips fill in: Guide's `values`, the part and step, the button to press, which the HUD draws as
-- a keycap, and FriendBoost's `percent`. No line asks for `sold` and `goal` now.
local GUIDE_GAPS =
	{ "percent", "part", "step", "key", "item", "inputs", "layer", "name", "times", "hits", "sold", "goal", "channel" }

local scan = stringscan.scan()

local function fileOf(where: string): string
	return string.match(where, "^(.-):%d+$") :: string
end

describe("the strings table", function()
	it("has every string that the game reads", function()
		local missing = {}
		for _, read in scan.missing do
			table.insert(missing, `{read.where} reads {read.key}`)
		end
		expect(table.concat(missing, ", ")).toBe("")
	end)

	it("has no string that nothing shows", function()
		local unused = {}
		for _, path in stringscan.unused(scan) do
			if KEPT[path] == nil then
				table.insert(unused, path)
			end
		end
		expect(table.concat(unused, ", ")).toBe("")
	end)

	it("has every gap filled where a string is shown", function()
		local wrong = {}
		for _, fill in scan.fills do
			if fill.names == nil or #fill.templates == 0 then
				if BY_HAND[fileOf(fill.where)] == nil then
					table.insert(wrong, `{fill.where}: can't tell which string or values these are`)
				end
				continue
			end
			for _, template in fill.templates do
				for _, name in stringscan.gaps(template.value) do
					if not fill.names[name] and BY_HAND[fileOf(fill.where)] == nil then
						table.insert(wrong, `{fill.where}: nothing for \{{name}} in {template.path}`)
					end
				end
			end
		end
		expect(table.concat(wrong, ", ")).toBe("")
	end)

	it("never shows a string with its gaps still in it", function()
		local wrong = {}
		for _, read in scan.reads do
			for _, node in read.nodes do
				-- With a key that is only known as the game runs, what comes up is up to that code.
				local isCertain = type(node.value) == "string" and #node.guessed == 0
				if
					isCertain
					and not read.isFilled
					and #stringscan.gaps(node.value) > 0
					and not PASSED_ON[node.path]
				then
					table.insert(wrong, `{read.where}: {node.path}`)
				end
			end
		end
		expect(table.concat(wrong, ", ")).toBe("")
	end)

	it("asks the guide and the tips only for what they fill in", function()
		local wrong = {}
		for _, name in { "tutorial", "tips" } do
			local section = { path = name, value = (Strings :: any)[name], guessed = {} }
			for _, line in stringscan.leaves(section) do
				for _, gap in stringscan.gaps(line.value) do
					if not table.find(GUIDE_GAPS, gap) then
						table.insert(wrong, `{line.path}: \{{gap}}`)
					end
				end
			end
		end
		expect(table.concat(wrong, ", ")).toBe("")
	end)

	it("has the guide fill in only what its lines may ask for", function()
		local code = fs.readFile("src/client/guide/Guide.luau")
		local wrong, count = {}, 0
		local function check(name: string)
			count += 1
			if not table.find(GUIDE_GAPS, name) then
				table.insert(wrong, name)
			end
		end
		for name in string.gmatch(code, "values%.([%w_]+) = ") do
			check(name)
		end
		for _, pattern in { "values = (%b{})", "(%b{}) :: Values" } do
			for values in string.gmatch(code, pattern) do
				for name in string.gmatch(values, "[{,]%s*([%w_]+) = ") do
					check(name)
				end
			end
		end
		expect(count > 0).toBe(true)
		expect(table.concat(wrong, ", ")).toBe("")
	end)
end)

describe("a machine or a line that has stopped", function()
	-- The names in a type such as `export type Reason = "noInput" | "paused"`.
	local function namesOf(path: string, typeName: string): { string }
		local names = {}
		local line = string.match(fs.readFile(path), `export type {typeName} = ([^\n]+)`) or ""
		for name in string.gmatch(line, '"(%w+)"') do
			table.insert(names, name)
		end
		return names
	end

	it("has words for every reason", function()
		local reasons = namesOf("src/client/factory/Stall.luau", "Reason")
		local breaks = namesOf("src/client/guide/Trace.luau", "BreakKind")
		expect(#reasons > 0 and #breaks > 0).toBe(true)
		for _, reason in reasons do
			expect(type((Strings.status :: any)[reason])).toBe("string")
		end
		for _, kind in breaks do
			expect(type((Strings.status.breaks :: any)[kind])).toBe("string")
		end
	end)
end)

describe("a string with a count in it", function()
	-- Strings that say more than one of a thing, and why their count is never one. One with a string of its own for one
	-- has it as a second path.
	local MORE_THAN_ONE: { [string]: string } = {
		["codex.lockedHint"] = "a layer's page has many finds",
		["codex.luckNow"] = "codex.luckNowOne",
		["events.crew"] = "events.crewOne",
		["finale.rewardSparks"] = "Tuning pays hundreds",
		["geode.hitsLeft"] = "geode.oneHitLeft",
		["hud.depthGauge.questsHint"] = "every layer has several quests",
		["hud.earned.gemCash"] = "the Giant Geode gives three",
		["hud.earned.sparks"] = "hud.earned.spark",
		["orders.rush.reward"] = "orders.rush.rewardOne",
		["orders.sparkReward"] = "orders.sparkRewardOne",
		["orders.unlockCard.many"] = "MomentQueue only puts two or more on one card",
		["recore.have"] = "what the first Recore pays is far more",
		["reveals.findMany"] = "Store only folds two or more",
		["save.refunded.many"] = "save.refunded.one",
		["shop.boughtMany"] = "said only for two or more",
		["shop.maxSparks"] = "no upgrade costs one Spark",
		["shop.next.backpack"] = "the smallest bag holds ten",
		["tutorial.first_vein.prompt"] = "HandTools has five",
	}

	it("has a word for one of them", function()
		local wrong = {}
		for _, line in stringscan.leaves(stringscan.root()) do
			for name, words in string.gmatch(line.value, "{(%w+)}( [%a ]+)") do
				local isCount = table.find({ "count", "hits", "sparks", "total", "next" }, name) ~= nil
				if isCount and string.find(words or "", "%l%ls%f[%A]") and MORE_THAN_ONE[line.path] == nil then
					table.insert(wrong, `{line.path}: "{line.value}"`)
				end
			end
		end
		table.sort(wrong)
		expect(table.concat(wrong, ", ")).toBe("")
	end)

	it("says one hit, one building and one Core Shard as one", function()
		local vein, events = Strings.pickaxe.richVein, Strings.events
		local values: { [string]: string | number } = { count = 1, hits = 1, times = 3, time = "0:30", cash = "$40" }
		expect(Text.fill(vein.markerLine, values)).toBe("1 hit = 3x speed\non this layer  0:30")
		expect(Text.fill(vein.markerDrill, values)).toBe("Hit the Drill!\n1 hit = 3x speed\non this layer  0:30")
		expect(Text.fill(events.hitsLeft, values)).toBe("1 hit")
		expect(Text.fill(events.hitsLeftTimed, values)).toBe("1 hit  0:30")
		expect(Text.fill(Strings.build.rebuild.done, values)).toBe("Rebuilt 1 building for $40")
		expect(Text.fill(Strings.recore.gain, values)).toBe("+1 Core Shard")
	end)

	it("still says more than one as before", function()
		local vein, events = Strings.pickaxe.richVein, Strings.events
		local values: { [string]: string | number } = { count = 4, hits = 4, times = 3, time = "0:30", cash = "$40" }
		expect(Text.fill(vein.markerLine, values)).toBe("4 hits = 3x speed\non this layer  0:30")
		expect(Text.fill(vein.markerDrill, values)).toBe("Hit the Drill!\n4 hits = 3x speed\non this layer  0:30")
		expect(Text.fill(events.hitsLeft, values)).toBe("4 hits")
		expect(Text.fill(events.hitsLeftTimed, values)).toBe("4 hits  0:30")
		expect(Text.fill(Strings.build.rebuild.done, values)).toBe("Rebuilt 4 buildings for $40")
		expect(Text.fill(Strings.recore.gain, values)).toBe("+4 Core Shards")
	end)

	it("can come to one: a Recore soon after another pays one Core Shard", function()
		local cash = Content.tuning.recore.cash
		local wallet = Wallet.new()
		wallet.lifetime = cash * 1.4
		wallet.shards = Recore.shardsFor(cash)
		expect(Recore.gain(wallet)).toBe(1)
	end)
end)

describe("a number written into a string", function()
	local function permille(value: number): string
		return `{value // 1000}x`
	end

	local function says(text: string, words: string)
		if not string.find(text, words, 1, true) then
			error(`"{text}" should say "{words}"`)
		end
	end

	it("is the one in the content", function()
		local vein = Content.handTools.hyperVein
		says(Strings.pickaxe.richVein.overcharge, `{permille(vein.overchargePermille)} faster`)
		says(Strings.pickaxe.richVein.overchargeChip, permille(vein.overchargePermille))
		says(Strings.tutorial.gem_by_hand.prompt, `{Content.handTools.geode.hitsToCrack} times`)
		says(Strings.recore.locked, `Layer {Content.tuning.recore.layer} `)
	end)
end)
