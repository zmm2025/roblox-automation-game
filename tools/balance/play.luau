--!strict
-- Plays the game as one persona and writes the report as JSON. Run with: node scripts/balance.mjs
--   lune run tools/balance/play <persona> <seed> <out.json> [layouts] [last layer]
-- With `layouts`, it also draws each floor as it ended up, at <layouts>1.svg and so on. With a last layer, it stops on
-- breaking through from it. Give "-" for no layouts.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Bot = require("./bot")
local Content = require("../../src/shared/content/Content")
local draw = require("../sim/draw")

local persona, seed, out = process.args[1], process.args[2], process.args[3]
local layouts = if process.args[4] == "-" then nil else process.args[4]
local lastLayer = tonumber(process.args[5])

local bot = Bot.new(persona, tonumber(seed) or 1, lastLayer)
fs.writeFile(out, serde.encode("json", bot:play()))

if layouts then
	for floor = 1, #Content.floors do
		local body, width, height = draw(bot.world, 1, floor, 40, `{persona} · floor {floor}`, {})
		local size = `width="{width}" height="{height}" viewBox="0 0 {width} {height}"`
		local font = `font-family="Segoe UI, Arial, sans-serif"`
		fs.writeFile(`{layouts}{floor}.svg`, `<svg xmlns="http://www.w3.org/2000/svg" {size} {font}>\n{body}\n</svg>\n`)
	end
end
