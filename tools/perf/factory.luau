--!strict
-- Writes the factory the simulated player ends the game with, every floor of it, as a JSON list of buildings that
-- PlayDebug's "place" command takes. It is the heaviest factory a player reaches, for measuring what drawing it costs.
--   lune run tools/perf/factory <out.json> [persona] [seed]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Bot = require("../balance/bot")

local out = process.args[1]
local bot = Bot.new(process.args[2] or "active", tonumber(process.args[3]) or 1)
bot:play()
local layout = bot.world:layout(1)
fs.writeFile(out, serde.encode("json", layout))
local floors: { [number]: number } = {}
for _, building in layout do
	floors[building.floor] = (floors[building.floor] or 0) + 1
end
print(`{#layout} buildings`, serde.encode("json", floors))
