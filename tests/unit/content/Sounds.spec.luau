--!strict
-- Every cue, machine, cave and track plays a sound that is in SoundAssets, from a creator whose audio every game may use.

local fs = require("@lune/fs")

local SoundAssets = require("../../../src/shared/content/SoundAssets")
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

local function total(name: string): number
	local sum = 0
	for _, layer in Sounds[name].layers do
		sum += layer.volume
	end
	return sum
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

	it("keeps the money ticks quiet and the breakthrough loudest", function()
		expect(loudest("Coin") <= 0.2).toBe(true)
		expect(loudest("Sale") <= 0.25).toBe(true)
		for name in Sounds do
			if name ~= "Finale" then
				expect(loudest(name) <= loudest("Breakthrough")).toBe(true)
				expect(total(name) <= total("Breakthrough") or name == "Recore").toBe(true)
			end
		end
		expect(total("Finale") >= total("Breakthrough")).toBe(true)
		expect(total("Variant") > total("Discovery")).toBe(true)
		-- Rarer finds are louder.
		expect(total("Golden") > total("Variant")).toBe(true)
		expect(total("RareMoment") > total("Golden")).toBe(true)
		expect(loudest("CodexClaim") <= loudest("CodexClaimAll")).toBe(true)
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

	it("makes each fanfare bigger than the last", function()
		expect(total("Bought") < total("QuestComplete")).toBe(true)
		expect(total("QuestComplete") < total("Unlock")).toBe(true)
		expect(loudest("Bought") <= loudest("QuestComplete")).toBe(true)
		expect(loudest("QuestComplete") <= loudest("Unlock")).toBe(true)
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
