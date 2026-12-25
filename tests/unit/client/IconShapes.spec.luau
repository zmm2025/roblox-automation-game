--!strict
-- Every icon drawn from shapes is centred on its canvas, so that a row which centres an icon's box centres what it
-- draws too.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local harness = require("../../harness")

local it, expect = harness.it, harness.expect

-- Icons.luau makes Color3s, which only Roblox has: load it with Lune's copy.
local PATH = "src/client/ui/Icons.luau"
local Icons =
	luau.load(fs.readFile(PATH), { debugName = PATH, environment = { Color3 = (roblox :: any).Color3 } })() :: any

local ATLAS = "src/shared/content/IconAtlas.luau"
local IconAtlas = luau.load(fs.readFile(ATLAS), { debugName = ATLAS })() :: any

-- How far, in the canvas's units, the middle of what an icon draws may be from the canvas's middle.
local CENTRE_SLACK = 2
-- Icons that are only a glyph of the display font, whose drawn box only Studio can measure. Each has art that is
-- used instead wherever the art is loaded (see Icon's TINTED).
local TEXT_ONLY = { triangle = true, star = true, heart = true }

it("draws every icon centred on its canvas, outline and all", function()
	local faults = {}
	local measured = 0
	for _, name in Icons.names() do
		local bounds = Icons.bounds(name, Icons.OUTLINE)
		if bounds == nil then
			expect(TEXT_ONLY[name]).toBe(true)
			continue
		end
		measured += 1
		local x, y = (bounds.left + bounds.right) / 2, (bounds.top + bounds.bottom) / 2
		if math.abs(x - 50) > CENTRE_SLACK or math.abs(y - 50) > CENTRE_SLACK then
			table.insert(faults, string.format("%s is centred on %.1f, %.1f", name, x, y))
		end
	end
	expect(table.concat(faults, "; ")).toBe("")
	expect(measured > 50).toBe(true)
end)

it("keeps every icon's shapes on its canvas", function()
	local faults = {}
	for _, name in Icons.names() do
		local bounds = Icons.bounds(name, 0)
		if bounds and (bounds.left < 0 or bounds.top < 0 or bounds.right > 100 or bounds.bottom > 100) then
			table.insert(
				faults,
				string.format(
					"%s spans %.1f..%.1f, %.1f..%.1f",
					name,
					bounds.left,
					bounds.right,
					bounds.top,
					bounds.bottom
				)
			)
		end
	end
	expect(table.concat(faults, "; ")).toBe("")
end)

-- How far apart two colours are in brightness, as WCAG counts contrast: 1 is the same, 21 is black on white.
local function contrast(a: any, b: any): number
	local function brightness(color: any): number
		local function linear(part: number): number
			return if part <= 0.03928 then part / 12.92 else ((part + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * linear(color.R) + 0.7152 * linear(color.G) + 0.0722 * linear(color.B)
	end
	local one, two = brightness(a), brightness(b)
	return (math.max(one, two) + 0.05) / (math.min(one, two) + 0.05)
end

it("draws the list icon in colours that stand out on the HUD's purple", function()
	-- The top of the panels' purple: see Theme.fills.panel.
	local purple = (roblox :: any).Color3.fromHex("5A35C8")
	for _, shape in Icons.get("list") do
		expect(contrast(shape.color, purple) > 3).toBe(true)
	end
end)

it("measures a turned box by its corners", function()
	local square = { kind = "box", x = 50, y = 50, width = 40, height = 40, rotation = 45, corner = 0, color = nil }
	local bounds = Icons.shapeBounds(square :: any, 0)
	local reach = 20 * math.sqrt(2)
	expect(math.abs(bounds.left - (50 - reach)) < 0.001).toBe(true)
	expect(math.abs(bounds.bottom - (50 + reach)) < 0.001).toBe(true)
	local disc = { kind = "box", x = 30, y = 40, width = 20, height = 20, rotation = 33, corner = 0.5, color = nil }
	local round = Icons.shapeBounds(disc :: any, 3)
	expect(math.abs(round.left - 17) < 0.001 and math.abs(round.top - 27) < 0.001).toBe(true)
end)

-- The interface icons drawn from shapes in the game: ones that plain boxes and circles draw well, each looked at big
-- and at its real size. An arrow or a slant comes out as lumps, so a new icon is drawn as art (assets/icon-art/draw.mjs).
local SHAPES_WILL_DO = {
	bar = true, -- only ever a fallback for an item
	check = true,
	copy = true,
	cross = true,
	friends = true,
	gear = true,
	list = true,
	lock = true,
	more = true,
	trash = true,
}

it("has art for every icon that shapes draw badly", function()
	local missing = {}
	for _, name in Icons.names() do
		local art = Icons.ART[name] or name
		if IconAtlas[art] == nil and not SHAPES_WILL_DO[name] then
			table.insert(missing, name)
		end
	end
	expect(table.concat(missing, ", ")).toBe("")
end)
