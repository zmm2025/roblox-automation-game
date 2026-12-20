--!strict
-- The sounds that go on and on: running machines, the cave around the player, and music. Each names a sound in
-- SoundAssets. Volumes are before the player's own settings.

export type Loop = {
	-- A key of SoundAssets.
	asset: string,
	volume: number,
	speed: number,
	-- Seconds of quiet after each time through, for a loop that would be too busy played back to back.
	rest: number?,
	-- Left out under the title on joining, before Play.
	notOnTitle: boolean?,
}

local function loop(asset: string, volume: number, speed: number?): Loop
	return { asset = asset, volume = volume, speed = speed or 1 }
end

-- The dripping in the top cave: half as often as played back to back, and 6 dB quieter than it was (0.3), and not
-- under the title at all.
local DRIPS: Loop = { asset = "dripTunnel", volume = 0.15, speed = 1, rest = 9, notOnTitle = true }

local Soundscape = {
	machines = {
		-- The most machines heard at once: the nearest ones that are running.
		most = 8,
		-- How far off one can be heard, in studs.
		reach = 70,
		-- Seconds to fade in and out, so they don't click on and off.
		fadeSeconds = 0.6,
		-- By building type. Anything else is quiet.
		loops = {
			drill = loop("drillLoop", 0.22, 1.1),
			forge = loop("forgeLoop", 0.3, 0.9),
			cracker = loop("crackerLoop", 0.2),
			assembler = loop("crafterLoop", 0.18),
			generator = loop("generatorLoop", 0.18),
		} :: { [string]: Loop },
		-- One bed for every belt running near the camera, at full volume once there are this many.
		belts = loop("beltLoop", 0.14),
		fullBelts = 40,
	},

	-- One bed for each layer, from the top down: warm cave, crystal cave, fungal glow, magma, storm, starry deep. A
	-- layer's loops play together, and fade into the next layer's as the camera moves between them.
	ambience = {
		fadeSeconds = 2.5,
		layers = {
			{ DRIPS, loop("caveHum", 0.08) },
			{ loop("windChimes", 0.14), loop("shimmer", 0.06), loop("caveTrickle", 0.12) },
			{ loop("spaceCricket", 0.1, 0.8), loop("caveTrickle", 0.18, 0.85), loop("caveHum", 0.06, 1.1) },
			{ loop("thickBubbles", 0.22, 0.8), loop("deepRoomTone", 0.2, 0.8) },
			{ loop("eerieWind", 0.2), loop("cloudRumbleLow", 0.22) },
			{ loop("synthDrone", 0.12), loop("heavenly", 0.1) },
		} :: { { Loop } },
	},

	-- Played quietly, one at a time in a shuffled order, with silence between them.
	music = {
		tracks = { "joysOfMining", "crystalCaves", "playfulCurious" },
		volume = 0.32,
		-- Seconds before the first one, and of silence between the others.
		firstGap = 6,
		leastGap = 45,
		mostGap = 110,
		fadeSeconds = 3,
		-- How quiet music and ambience go under the loudest moments, and for how long, by cue.
		duckTo = 0.15,
		ducks = {
			Rumble = 9,
			Breakthrough = 7,
			Recore = 7,
			Finale = 9,
		} :: { [string]: number },
	},
}

return Soundscape
