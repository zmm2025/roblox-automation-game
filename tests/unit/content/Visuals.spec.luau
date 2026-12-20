--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Content = require("../../../src/shared/content/Content")
local Grid = require("../../../src/shared/sim/Grid")
local LanePath = require("../../../src/client/factory/LanePath")
local Placement = require("../../../src/shared/sim/Placement")
local Sim = require("../../../src/shared/sim/Sim")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local lock = serde.decode("json", fs.readFile("assets/assets.lock.json"))

local function isColor(value: string?): boolean
	return value ~= nil and string.match(value, "^#%x%x%x%x%x%x$") ~= nil
end

-- The names that aren't models that have been uploaded.
local missing: { string } = {}
local function checkModel(name: string?)
	if name and lock[name] == nil then
		table.insert(missing, name)
	end
end

describe("the visuals", function()
	it("keep the pointer tip at its pivot and the new ore inside two cells", function()
		local models = serde.decode("json", fs.readFile("assets/source/world/manifest.json"))
		local bounds: { [string]: any } = {}
		for _, model in models.assets do
			bounds[model.id] = model.bounds_studs
		end
		local pointer = bounds[Visuals.guidePointer]
		expect(pointer.min[3]).toBe(0)
		expect(pointer.size[1]).toBeCloseTo(4.8)
		expect(pointer.size[3]).toBeCloseTo(4.7)
		expect(pointer.size[2] > 1).toBe(true)
		for _, item in { "sporeglass_ore", "geode" } do
			local ore = bounds[Visuals.nodes[item]]
			local scale = if item == "geode" then 1 else Visuals.nodeScale[2]
			expect(ore.min[3]).toBe(0)
			for axis = 1, 2 do
				expect(math.max(-ore.min[axis], ore.max[axis]) * scale <= 4).toBe(true)
			end
		end
	end)

	it("cover every building", function()
		for _, def in Content.buildings do
			local art = Visuals.buildings[def.id]
			expect(art and art.model ~= nil).toBe(true)
			if def.kind == "belt" then
				expect(art.left ~= nil and art.right ~= nil).toBe(true)
			elseif def.kind == "lift" then
				expect(art.segment ~= nil and art.top ~= nil).toBe(true)
			end
		end
	end)

	it("cover every item", function()
		for _, item in Content.items do
			local art = Visuals.items[item.id]
			expect(art ~= nil and isColor(art.color)).toBe(true)
			expect(art.tint == nil or isColor(art.tint)).toBe(true)
			expect(art.tint2 == nil or isColor(art.tint2)).toBe(true)
		end
	end)

	it("cover every variant but the plain one", function()
		for _, variant in Content.variants do
			local art = Visuals.variants[variant.id]
			expect(art ~= nil).toBe(variant.id ~= "none")
			if art then
				expect(isColor(art.color)).toBe(true)
				expect((art.body == nil) == (art.glow == nil)).toBe(true)
			end
		end
	end)

	it("cover every ore node", function()
		for _, floor in Content.floors do
			for _, node in floor.nodes do
				expect(Visuals.nodes[node.item] ~= nil).toBe(true)
			end
		end
	end)

	it("have a colour for every Mk", function()
		for _, def in Content.buildings do
			expect(#def.tiers <= #Visuals.tierColors).toBe(true)
		end
	end)

	it("have distinct fitted hardware at every machine upgrade", function()
		for _, def in Content.buildings do
			local art = Visuals.buildings[def.id]
			if def.width > 1 and #def.tiers > 1 then
				local hardware = assert(art.hardware, `Missing upgrade hardware for {def.id}`)
				for level = 2, #def.tiers do
					local name = assert(hardware[level], `Missing {def.id} Level {level}`)
					expect(name ~= hardware[level - 1] and name ~= art.model).toBe(true)
					expect(lock[name] ~= nil).toBe(true)
				end
			else
				expect(art.hardware == nil).toBe(true)
			end
		end
	end)

	it("only name things that exist", function()
		checkModel(Visuals.openings.hopper)
		checkModel(Visuals.openings.shutter)
		checkModel(Visuals.openings.outfeed)
		for _, art in Visuals.buildings do
			checkModel(art.model)
			checkModel(art.left)
			checkModel(art.right)
			checkModel(art.segment)
			checkModel(art.top)
		end
		for _, art in Visuals.items do
			checkModel(art.model)
		end
		for _, name in Visuals.nodes do
			checkModel(name)
		end
		for _, dress in Visuals.nodeDress do
			checkModel(dress.model)
		end
		checkModel(Visuals.core)
		checkModel(Visuals.liftPad)
		checkModel(Visuals.guidePointer)
		checkModel(Visuals.titleConveyor)
		checkModel(Visuals.titleCleat)
		expect(missing).toEqual({})
	end)

	it("dress each layer's nodes in a model of their own", function()
		local seen = {}
		for _, dress in Visuals.nodeDress do
			expect(seen[dress.model]).toBe(nil)
			seen[dress.model] = true
		end
		expect(#Visuals.nodeDress).toBe(#Content.floors)
	end)

	it("dim what glows as much as the models do", function()
		local source = fs.readFile("scripts/assets/generate.mjs")
		expect(tonumber(string.match(source, "GLOW_BRIGHTNESS = ([%d.]+)"))).toBe(Visuals.glowBrightness)
	end)
end)

describe("a building's model", function()
	local function model(name: string): any
		return serde.decode("json", fs.readFile(`assets/models/{name}.model.json`))
	end

	local function bodyTop(name: string): number
		for _, part in model(name).children do
			if part.name == "Body" then
				return part.properties.CFrame[2] + part.properties.Size[2] / 2
			end
		end
		error(`Missing body in {name}`)
	end

	it("keeps the Generator caps above the brass posts at both upgrade levels", function()
		local art = Visuals.buildings.generator
		local hardware = assert(art.hardware, "Missing Generator upgrades")
		for tier = 2, 3 do
			local cap = assert(hardware[tier], `Missing Generator Level {tier}`)
			expect(bodyTop(cap) > bodyTop(art.model) + 0.1).toBe(true)
		end
	end)

	it("seats the roller decks at Belt height and keeps the Core stack joint", function()
		for _, def in Content.buildings do
			if def.width > 1 then
				local data = model(Visuals.buildings[def.id].model)
				expect(data.attributes.TrayDeckY).toBe(LanePath.DECK)
				expect(data.attributes.FootprintX).toBe(def.width)
				expect(data.attributes.FootprintZ).toBe(def.depth)
				expect(data.attributes.OutputCellsX ~= nil).toBe(def.kind == "machine" or def.kind == "drill")
			end
		end
		local core = model(Visuals.core)
		expect(core.attributes.TrayDeckY).toBe(LanePath.DECK)
		expect(bodyTop(Visuals.core) + model("core_column").attributes.StackHeight).toBe(LanePath.FLOOR_HEIGHT)
	end)

	-- Checks the trays of everything that has one, turned each way.
	it("has its trays where things come out", function()
		local catalog = Sim.new(Content).catalog
		local checked = 0
		for _, info in catalog.byId do
			local art = Visuals.buildings[info.id]
			local path = `assets/models/{art.model}.model.json`
			local model = if art.model then serde.decode("json", fs.readFile(path)) else nil
			local offsets: string? = model and model.attributes.OutputCellsX
			if offsets and Placement.hasFront(info) then
				checked += 1
				for rot = 0, 3 do
					-- The model's middle is the footprint's, its front is north, and it turns clockwise.
					local width, depth = Grid.size(info.width, info.depth, rot)
					local angle = rot * math.pi / 2
					local cells = {}
					for offset in string.gmatch(offsets, "[^,]+") do
						local x = tonumber(offset) :: number / Grid.CELL_STUDS
						local z = -(info.depth - 1) / 2
						local turnedX = x * math.cos(angle) - z * math.sin(angle)
						local turnedZ = x * math.sin(angle) + z * math.cos(angle)
						table.insert(cells, {
							x = math.round(turnedX + (width - 1) / 2),
							z = math.round(turnedZ + (depth - 1) / 2),
						})
					end
					expect(cells).toEqual(Placement.outputs(info, 0, 0, rot))
				end
			end
		end
		expect(checked >= 4).toBe(true)
	end)
end)
