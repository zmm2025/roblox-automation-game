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

describe("WordFit.fit", function()
	it("makes a long word small enough for one line, so that its last letter stays on it", function()
		-- 10 letters in 60, less a little to spare: 11 is the biggest. Broken in two, the word would have fitted at 20.
		local size, text = WordFit.fit("Emberstone", 60, 48, measure)
		expect(size).toBe(11)
		expect(text).toBe("Emberstone")
	end)

	it("breaks between words, and lets the longest one decide", function()
		-- "Crystal" is 7 letters: 16 is the biggest, and two lines of it are 39 tall.
		local size, text = WordFit.fit("Prism Crystal", 60, 48, measure)
		expect(size).toBe(16)
		expect(text).toBe("Prism\nCrystal")
	end)

	it("is held to the height as well, and keeps to one line where that is bigger", function()
		expect((WordFit.fit("Jade", 200, 24, measure))).toBe(20)
		local size, text = WordFit.fit("Sun Bar", 60, 24, measure)
		expect(size).toBe(16)
		expect(text).toBe("Sun Bar")
	end)

	it("never goes under the least size, and still breaks only between words", function()
		local size, text = WordFit.fit("Prism Crystal", 5, 48, measure)
		expect(size).toBe(6)
		expect(text).toBe("Prism\nCrystal")
	end)

	it("keeps every item's name whole, in the Sorter's picker on a computer and on a phone", function()
		for _, button in { 58, 38 } do
			local width, height = button * 2 - button * 0.86, button * 0.76
			for _, item in Content.items do
				local name = (Strings.items :: any)[item.id].name
				local size, text = WordFit.fit(name, width, height, measure)
				expect((string.gsub(text, "\n", " "))).toBe(name)
				for line in string.gmatch(text, "[^\n]+") do
					expect(measure(line, size) <= width).toBe(true)
				end
			end
		end
	end)
end)
