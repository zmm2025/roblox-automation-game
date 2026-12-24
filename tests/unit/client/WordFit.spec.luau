--!strict

local Content = require("../../../src/shared/content/Content")
local Strings = require("../../../src/shared/content/Strings")
local WordFit = require("../../../src/client/ui/WordFit")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Every letter half as wide as the text is tall.
local function measure(text: string, size: number): number
	return #text * size / 2
end

describe("WordFit.size", function()
	it("makes a long word small enough for one line, so that its last letter stays on it", function()
		-- 10 letters in 60: 12 is the biggest. Broken in two, the word would have fitted at 20.
		expect(WordFit.size("Emberstone", 60, 48, measure)).toBe(12)
	end)

	it("breaks between words, and lets the longest one decide", function()
		-- "Crystal" is 7 letters: 17 is the biggest, and two lines of it are 41 tall.
		expect(WordFit.size("Prism Crystal", 60, 48, measure)).toBe(17)
	end)

	it("is held to the height as well, line by line", function()
		expect(WordFit.size("Jade", 200, 24, measure)).toBe(20)
		expect(WordFit.size("Sun Bar", 30, 24, measure)).toBe(10)
	end)

	it("fits every item's name whole, in the Sorter's picker on a computer", function()
		for _, item in Content.items do
			local name = (Strings.items :: any)[item.id].name
			local size = WordFit.size(name, 66, 45, measure)
			expect(size >= 10).toBe(true)
			for word in string.gmatch(name, "%S+") do
				expect(measure(word, size) <= 66).toBe(true)
			end
		end
	end)
end)
