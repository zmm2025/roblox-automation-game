--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local harness = require("../harness")

local it, expect = harness.it, harness.expect

local SOURCE = "assets/source"

-- Every model of every kit, with its manifest entry.
local function eachModel(visit: (manifest: any, model: any) -> ())
	for _, kit in fs.readDir(SOURCE) do
		local file = `{SOURCE}/{kit}/manifest.json`
		if fs.isFile(file) then
			for _, manifest in (serde.decode("json", fs.readFile(file)) :: any).assets do
				visit(manifest, serde.decode("json", fs.readFile(`assets/models/{manifest.id}.model.json`)))
			end
		end
	end
end

it("makes see-through only the parts whose manifest gives a transparency", function()
	local seeThrough = 0
	eachModel(function(manifest, model)
		for _, part in model.children do
			local wanted = manifest.objects[part.name].transparency
			if wanted ~= nil and wanted > 0 then
				seeThrough += 1
				expect(`{manifest.id}.{part.name} {part.properties.Transparency}`).toBe(
					`{manifest.id}.{part.name} {wanted}`
				)
			else
				expect(`{manifest.id}.{part.name} {part.properties.Transparency}`).toBe(`{manifest.id}.{part.name} nil`)
			end
		end
	end)
	-- The tube ends' glass.
	expect(seeThrough >= 2).toBe(true)
end)
