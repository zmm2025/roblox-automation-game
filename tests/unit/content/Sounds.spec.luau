--!strict
-- Every cue, machine, cave and track plays a sound that is in SoundAssets, from a creator whose audio every game may use.

local fs = require("@lune/fs")

local SoundAssets = require("../../../src/shared/content/SoundAssets")
local SoundLoudness = require("../../studio/SoundLoudness")
local Sounds = require("../../../src/shared/content/Sounds")
local Soundscape = require("../../../src/shared/content/Soundscape")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Roblox itself and its licensed partners.
local CREATORS = { Roblox = true, ProSoundEffects = true, APMOfficial = true }

-- The cues the game plays today, and the ones ready for layers 4 to 6.
local CUES = {
	"Swing",
	"Hit",
	"Crack",
	"Gem",
	"BagFull",
	"SellBag",
	"Sale",
	"Coin",
	"Place",
	"Remove",
	"Clear",
	"Upgrade",
	"Refused",
	"Step",
	"QuestComplete",
	"Unlock",
	"Bought",
	"Discovery",
	"Variant",
	"Golden",
	"RareMoment",
	"RareSale",
	"CodexSelect",
	"CodexClaim",
	"CodexClaimAll",
	"Rumble",
	"Breakthrough",
	"Ride",
	"Arrive",
	"TubeLaunch",
	"TubeCatch",
	"PowerUp",
	"PowerSurge",
	"SorterClick",
	"RecoreCharge",
	"Recore",
	"Finale",
	"BlueprintBuild",
}

-- Every Luau file under a folder.
local function sources(dir: string, found: { string }): { string }
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			sources(path, found)
		elseif string.match(entry, "%.luau$") then
			table.insert(found, path)
		end
	end
	return found
end

local function loudest(name: string): number
	local most = 0
	for _, layer in Sounds[name].layers do
		most = math.max(most, layer.volume)
	end
	return most
end

-- Every asset something plays, by where it's played.
local function used(): { [string]: string }
	local found: { [string]: string } = {}
	for name, sound in Sounds do
		for _, layer in sound.layers do
			found[layer.asset] = `cue {name}`
		end
	end
	for typeId, loop in Soundscape.machines.loops do
		found[loop.asset] = `machine {typeId}`
	end
	found[Soundscape.machines.belts.asset] = "belts"
	for layer, loops in Soundscape.ambience.layers do
		for _, loop in loops do
			found[loop.asset] = `ambience {layer}`
		end
	end
	for _, track in Soundscape.music.tracks do
		found[track] = "music"
	end
	return found
end

describe("Sounds", function()
	it("has every cue, each with at least one layer", function()
		for _, name in CUES do
			expect(Sounds[name] ~= nil).toBe(true)
			expect(#Sounds[name].layers > 0).toBe(true)
		end
		for _, sound in Sounds do
			expect(#sound.layers > 0).toBe(true)
		end
	end)

	it("has a sound for every cue the game plays", function()
		for _, path in sources("src/client", {}) do
			local source = fs.readFile(path)
			for name in string.gmatch(source, 'Cues%.play%("(%w+)"') do
				if Sounds[name] == nil then
					error(`{path} plays "{name}", which has no sound`)
				end
			end
			for name in string.gmatch(source, 'hooks%.cue%("(%w+)"') do
				if Sounds[name] == nil then
					error(`{path} plays "{name}", which has no sound`)
				end
			end
		end
	end)

	it("has layers that play", function()
		for name, sound in Sounds do
			expect(sound.group == "Effects" or sound.group == "Machines").toBe(true)
			for _, layer in sound.layers do
				if SoundAssets[layer.asset] == nil then
					error(`{name} plays "{layer.asset}", which isn't in SoundAssets`)
				end
				expect(layer.volume > 0 and layer.volume <= 1).toBe(true)
				expect(layer.speed > 0).toBe(true)
				expect((layer.delay or 0) >= 0).toBe(true)
				expect((layer.length or 1) > 0).toBe(true)
			end
		end
	end)

	it("keeps brass out of the fanfares and the music library's stings quiet", function()
		-- A sting from the music library is a whole mix, far louder than an effect at the same volume.
		for name, sound in Sounds do
			for _, layer in sound.layers do
				local asset = SoundAssets[layer.asset]
				if asset.creator == "APMOfficial" then
					if layer.volume > 0.3 then
						error(`{name} plays the sting "{layer.asset}" at {layer.volume}, over 0.3`)
					end
					local title = string.lower(asset.name)
					for _, word in { "fanfare", "winner", "prize", "victory", "brass", "trumpet" } do
						if string.find(title, word, 1, true) then
							error(`{name} plays "{asset.name}", which sounds like a brass fanfare`)
						end
					end
				end
			end
		end
		expect(loudest("Breakthrough") <= 0.7).toBe(true)
	end)
end)

-- How loud a cue is, from how loud each of its sounds measured alone at full volume (tests/studio/loudness.luau): its
-- level adds up each layer's mean times its volume, and its peak is the loudest layer's peak times its volume.
local function measured(name: string): (number, number)
	local level, peak = 0, 0
	for _, layer in Sounds[name].layers do
		local loudness = SoundLoudness[layer.asset]
		if loudness == nil then
			error(`{layer.asset} hasn't been measured: run tests/studio/loudness.luau`)
		end
		level += loudness.mean * layer.volume
		peak = math.max(peak, loudness.peak * layer.volume)
	end
	return level, peak
end

local function levelOf(name: string): number
	return (measured(name))
end

local function peakOf(name: string): number
	local _, peak = measured(name)
	return peak
end

-- Cues a player hears more than once a minute.
local OFTEN = {
	"Swing",
	"Hit",
	"Crack",
	"Gem",
	"BagFull",
	"SellBag",
	"Sale",
	"Coin",
	"Place",
	"Remove",
	"Clear",
	"Upgrade",
	"Refused",
	"BlueprintBuild",
	"Step",
	"Bought",
	"CodexSelect",
	"CodexClaim",
	"TubeLaunch",
	"TubeCatch",
	"SorterClick",
	"VeinHit",
	"Ticker",
	"MachineDone",
}

describe("Sounds, as measured", function()
	it("has a measurement for every sound a cue plays", function()
		for name in Sounds do
			measured(name)
		end
	end)

	it("keeps the money ticks quieter than mining and building", function()
		local ticks = math.max(levelOf("Coin"), levelOf("Sale"))
		for _, name in { "Swing", "Hit", "Crack", "Gem", "SellBag", "Place", "Remove", "Clear", "Upgrade" } do
			if levelOf(name) <= ticks then
				error(`{name} ({levelOf(name)}) isn't louder than the money ticks ({ticks})`)
			end
		end
	end)

	it("keeps a machine's tick and a refusal under the money ticks", function()
		-- Heard over and over, at every machine or every try. A refusal still has to be heard: it says no.
		-- The machine's tick is under the quieter of them, and still there.
		local coin, sale = levelOf("Coin"), levelOf("Sale")
		for name, most in { MachineDone = coin, Refused = sale } :: { [string]: number } do
			if levelOf(name) > most then
				error(`{name} ({levelOf(name)}) is over {most}: the money ticks are at {coin} and {sale}`)
			end
		end
		expect(levelOf("MachineDone") > 1).toBe(true)
		-- The slider for the machines plays it by itself, as loud as a refusal at least.
		expect(levelOf("MachinesPreview") >= levelOf("Refused")).toBe(true)
	end)

	it("keeps what is heard often no louder than a middling effect", function()
		-- The middle of the effects that come now and then, not every minute.
		local often = {}
		for _, name in OFTEN do
			often[name] = true
		end
		local levels = {}
		for name, sound in Sounds do
			if sound.group == "Effects" and not often[name] then
				table.insert(levels, levelOf(name))
			end
		end
		table.sort(levels)
		local middle = levels[(#levels + 1) // 2]
		for _, name in OFTEN do
			if levelOf(name) > middle then
				error(`{name} is heard often but is louder ({levelOf(name)}) than a middling effect ({middle})`)
			end
		end
	end)

	it("makes the fanfares grow up to the breakthrough and the finale", function()
		local order = { "Bought", "QuestComplete", "Unlock", "Breakthrough", "Finale" }
		for index = 2, #order do
			local quieter, louder = order[index - 1], order[index]
			if levelOf(quieter) >= levelOf(louder) then
				error(`{quieter} ({levelOf(quieter)}) isn't quieter than {louder} ({levelOf(louder)})`)
			end
		end
	end)

	it("peaks no higher than the breakthrough, but for the finale", function()
		local most = peakOf("Breakthrough")
		-- Every one that is over, so that one doesn't hide another.
		local over = {}
		for name in Sounds do
			if name ~= "Finale" and peakOf(name) > most then
				table.insert(over, `{name} peaks at {peakOf(name)}`)
			end
		end
		if #over > 0 then
			table.sort(over)
			error(`{table.concat(over, ", ")}: over the breakthrough's {most}`)
		end
	end)
end)

describe("SoundAssets", function()
	it("has well formed ids, names, creators and lengths", function()
		local ids: { [number]: string } = {}
		for key, asset in SoundAssets do
			expect(type(asset.id)).toBe("number")
			expect(asset.id >= 1 and asset.id < 2 ^ 53 and asset.id % 1 == 0).toBe(true)
			if ids[asset.id] then
				error(`{key} and {ids[asset.id]} are the same asset`)
			end
			ids[asset.id] = key
			expect(#asset.name > 0).toBe(true)
			if not CREATORS[asset.creator] then
				error(`{key} is by {asset.creator}, whose audio isn't free to use`)
			end
			expect(asset.seconds > 0).toBe(true)
		end
	end)

	it("has nothing that isn't played", function()
		local found = used()
		for key in SoundAssets do
			if found[key] == nil then
				error(`{key} isn't played by anything`)
			end
		end
	end)
end)

describe("Soundscape", function()
	it("plays sounds that are in SoundAssets", function()
		for key, place in used() do
			if SoundAssets[key] == nil then
				error(`{place} plays "{key}", which isn't in SoundAssets`)
			end
		end
	end)

	it("has a cave for every layer", function()
		expect(#Soundscape.ambience.layers).toBe(WorldConfig.LAYER_COUNT)
		for _, loops in Soundscape.ambience.layers do
			expect(#loops > 0).toBe(true)
		end
	end)

	it("has music that is long enough to shuffle", function()
		expect(#Soundscape.music.tracks >= 2).toBe(true)
		for _, track in Soundscape.music.tracks do
			expect(SoundAssets[track].creator).toBe("APMOfficial")
			expect(SoundAssets[track].seconds >= 60).toBe(true)
		end
		expect(Soundscape.music.leastGap <= Soundscape.music.mostGap).toBe(true)
	end)

	it("hears only a few machines at once", function()
		expect(Soundscape.machines.most >= 1 and Soundscape.machines.most <= 8).toBe(true)
	end)
end)
