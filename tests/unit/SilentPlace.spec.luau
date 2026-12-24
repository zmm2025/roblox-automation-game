--!strict
-- The script that silences the copies of the place that a multiplayer test plays (see tools/studio/silence.luau).

local fs = require("@lune/fs")
local harness = require("../harness")
local luau = require("@lune/luau")

local describe, it, expect = harness.describe, harness.it, harness.expect

local TOOL = fs.readFile("tools/studio/silence.luau")
local SOURCE = string.match(TOOL, "local SOURCE = %[%[\n(.-)\n%]%]") :: string

-- As much of a client as the script needs. Like the real place, it tells of what is added only after the step it was
-- added in, which `settle` ends. Everything in the world is at the origin, a few studs from the camera.
local function client()
	local heard: ((instance: any) -> ())? = nil
	local added: { any } = {}
	local distance = 10

	local function instance(class: string, more: { [string]: any }): any
		local made = more
		made.IsA = function(_, name: string): boolean
			return name == class
		end
		made.IsDescendantOf = function(self: any, other: any): boolean
			return self.Parent ~= nil and (self.Parent == other or self.Parent:IsDescendantOf(other))
		end
		table.insert(added, made)
		return made
	end

	local soundService = instance("SoundService", {})
	local silence = instance("SoundGroup", { Volume = 0, Parent = soundService })
	soundService.WaitForChild = function()
		return silence
	end
	soundService.SetListener = function(_, _, at: { y: number })
		distance = at.y
	end
	local game = {
		GetService = function()
			return soundService
		end,
		GetDescendants = function()
			return {}
		end,
		DescendantAdded = {
			Connect = function(_, callback)
				heard = callback
			end,
		},
	}
	local environment = {
		game = game,
		Enum = { ListenerType = { CFrame = "CFrame" } },
		CFrame = {
			new = function(_, y: number)
				return { y = y }
			end,
		},
		pcall = pcall,
	}
	luau.load(SOURCE, { debugName = "TestSilence", environment = environment :: any })()

	return {
		instance = instance,
		soundService = soundService,
		settle = function()
			for _, one in added do
				(heard :: (instance: any) -> ())(one)
			end
			table.clear(added)
		end,
		-- How loud a sound is at the listener. One with a reach is in the world, and fades with the distance.
		loudness = function(sound: any): number
			local volume = sound.Volume
			local group = sound.SoundGroup
			while group and group.Volume do
				volume *= group.Volume
				group = group.Parent
			end
			return if sound.RollOffMinDistance
				then volume * math.min(1, sound.RollOffMinDistance / distance)
				else volume
		end,
	}
end

describe("the silent place", function()
	it("doesn't let a character be heard in the step that makes its sounds and plays one", function()
		local place = client()
		local running = place.instance("Sound", { Volume = 0.65, RollOffMinDistance = 5 })
		-- The mixer's peak is read to four places.
		expect(place.loudness(running)).toBeCloseTo(0, 0.00005)
		place.settle()
		expect(place.loudness(running)).toBe(0)
	end)

	it("silences a sound group of the game's, whatever volume the game gives it later", function()
		local place = client()
		local music = place.instance("SoundGroup", { Volume = 1, Parent = place.soundService })
		place.settle()
		music.Volume = 0.8
		expect(place.loudness({ Volume = 1, SoundGroup = music })).toBe(0)
	end)
end)
