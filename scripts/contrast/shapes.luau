--!strict
-- Prints the shapes that icons drawn from shapes are made of, as JSON, for scripts/ui-contrast.mjs. Takes a JSON list of
-- { name, color? } on its standard input, and gives { icons, outline, leastOutline }: a list of lists of shapes in the
-- same order, and how thick their outline is, as a share of the icon's size and in design pixels at the least. With
-- --names it gives the name of every icon instead. Run from the repo's root.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Color3 = (roblox :: any).Color3
local PATH = "src/client/ui/Icons.luau"
local Icons = luau.load(fs.readFile(PATH), { debugName = PATH, environment = { Color3 = Color3 } })() :: any

if process.args[1] == "--names" then
	stdio.write(serde.encode("json", Icons.names()))
	return
end

local drawn = {}
for index, icon in serde.decode("json", stdio.readToEnd()) do
	local shapes = {}
	for at, shape in Icons.get(icon.name, if icon.color then Color3.fromHex(icon.color) else nil) do
		local color = shape.color
		shapes[at] = {
			kind = shape.kind,
			x = shape.x,
			y = shape.y,
			width = shape.width,
			height = shape.height,
			rotation = shape.rotation,
			corner = shape.corner,
			thickness = shape.thickness,
			color = { color.R, color.G, color.B },
		}
	end
	drawn[index] = shapes
end
stdio.write(serde.encode("json", { outline = Icons.OUTLINE / 100, leastOutline = Icons.LEAST_OUTLINE, icons = drawn }))
