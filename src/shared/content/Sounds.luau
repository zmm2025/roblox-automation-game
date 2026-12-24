--!strict
-- What to play for each cue. Every layer names a sound in SoundAssets, which says where it comes from, so changing a
-- sound is one line. A cue that isn't here is silent.
--
-- Loudness, from quietest to loudest: the money ticks, the machines, mining and building, the little fanfares (Bought,
-- then QuestComplete, then Unlock), and the breakthrough. Nothing is louder than Breakthrough except Finale. The unit
-- tests check this against how loud each sound measured (tests/studio/SoundLoudness.luau): a cue's level is each
-- layer's measured mean times its volume, added up.
--
-- Fanfares are made of chimes, sparkles and coins, never of a music sting with brass in it: those are whole mixes, far
-- louder than an effect at the same volume, and a player hears a fanfare every minute. The gentler stings from the
-- music library (the harp, the chimes) stay at or under 0.3.

local SoundAssets = require("./SoundAssets")

export type Layer = {
	-- A key of SoundAssets.
	asset: string,
	volume: number,
	-- How fast it plays, which is how high it sounds.
	speed: number,
	-- Seconds after the cue.
	delay: number?,
	-- Fades it out and stops it this long after it starts.
	length: number?,
}

export type Sound = {
	group: "Effects" | "Machines",
	layers: { Layer },
	-- Goes up a note each time, if it's again within a moment.
	climbs: boolean?,
	-- The least time between two of them.
	gap: number?,
	-- Keeps it at the same pitch. Otherwise it varies a little.
	steady: boolean?,
}

local function layer(asset: string, volume: number, speed: number, delay: number?, length: number?): Layer
	assert(SoundAssets[asset], `No sound called "{asset}" in SoundAssets`)
	return { asset = asset, volume = volume, speed = speed, delay = delay, length = length }
end

local function sound(group: "Effects" | "Machines", layers: { Layer }, more: { [string]: any }?): Sound
	local made: any = { group = group, layers = layers }
	for key, value in (more or {}) :: { [string]: any } do
		made[key] = value
	end
	return made
end

local function effect(layers: { Layer }, more: { [string]: any }?): Sound
	return sound("Effects", layers, more)
end

local STEADY = { steady = true }

local Sounds: { [string]: Sound } = {
	-- Mining and selling.
	Swing = effect({ layer("swingWhoosh", 0.16, 1.15, nil, 0.4) }),
	Hit = effect({ layer("pickDig", 0.45, 1.05, nil, 0.6), layer("rockHit", 0.3, 1.1, nil, 0.6) }),
	Crack = effect({ layer("rockCrack", 0.55, 1, nil, 0.9), layer("pickDig", 0.35, 0.9, nil, 0.5) }),
	Gem = effect({
		layer("rockBreak", 0.45, 1.1, nil, 0.8),
		layer("sparklePin", 0.4, 1, 0.05),
		layer("chimeCluster", 0.3, 1.1, 0.1),
	}),
	BagFull = effect({ layer("bonk", 0.3, 0.85, nil, 0.5) }, { gap = 1, steady = true }),
	SellBag = effect({
		layer("cashRegister", 0.48, 1.05),
		layer("coinsJingle", 0.35, 1.1, 0.05),
		layer("sparkleBurst", 0.3, 1, 0.12),
	}),
	Sale = effect(
		{ layer("brightClick", 0.036, 1), layer("bellDingSoft", 0.045, 1, nil, 0.35) },
		{ climbs = true, gap = 0.08, steady = true }
	),
	Coin = effect({ layer("bellDing", 0.09, 1.2, nil, 0.3) }, { climbs = true, gap = 0.04, steady = true }),

	-- Building.
	Place = effect({
		layer("thunk", 0.2, 1.2, nil, 0.5),
		layer("toggleSwitch", 0.3, 1),
		layer("bellDingSoft", 0.1, 1.5, 0.05, 0.4),
	}, { gap = 0.05 }),
	Remove = effect({ layer("uiWhoosh", 0.3, 1.1), layer("suctionPop", 0.25, 1.2, nil, 0.5) }, { gap = 0.05 }),
	-- A soft sweep of the broom: quieter than Remove, with nothing that pops or rings.
	Clear = effect({ layer("swingWhoosh", 0.35, 0.8, nil, 0.5), layer("uiWhoosh", 0.15, 0.85, 0.04) }, { gap = 0.1 }),
	Upgrade = effect({ layer("powerUpSweetener", 0.4, 1), layer("anvil", 0.17, 1.1, 0.06, 0.9) }),
	Refused = effect({ layer("dullPop", 0.1, 0.8), layer("dullPop", 0.08, 0.65, 0.09) }, { gap = 0.2, steady = true }),
	BlueprintBuild = effect({
		layer("pistonSlide", 0.3, 1.1, nil, 1.2),
		layer("toggleSwitch", 0.25, 1, 0.15),
		layer("bellDingSoft", 0.12, 1.26, 0.2, 0.4),
	}, { gap = 0.1 }),

	-- Getting on, smallest to biggest.
	Step = effect({ layer("guiSelect", 0.3, 1) }, STEADY),
	Discovery = effect({ layer("tonalStinger", 0.4, 1), layer("thunk", 0.2, 1.5, nil, 0.4) }, STEADY),
	Bought = effect({ layer("guiPurchase", 0.2, 1), layer("coinsJingleShort", 0.3, 1.1, 0.04) }, STEADY),
	QuestComplete = effect({
		layer("chimeCluster", 0.35, 1),
		layer("sparklePin", 0.4, 1.1, 0.08),
		layer("coinsJingle", 0.25, 1, 0.15),
	}, STEADY),
	Unlock = effect({
		layer("risingWhoosh", 0.3, 1),
		layer("sparkleBurst", 0.4, 1, 0.25),
		layer("chimeCluster", 0.35, 0.9, 0.3),
		layer("harpSting", 0.25, 1, 0.3),
	}, STEADY),
	Variant = effect({
		layer("sparkleBurst", 0.45, 1),
		layer("harpSting", 0.3, 1, 0.05),
		layer("sparklePass", 0.35, 1, 0.1),
	}, STEADY),

	-- Rare finds, rarer and louder: Variant is a Shiny's, then a Golden's, then the big moment for a Prismatic or a
	-- Voidheart, whose world holds still for 0.7 s before it lands.
	Golden = effect({
		layer("sparkleBurst", 0.45, 0.9),
		layer("harpSting", 0.3, 0.9, 0.05),
		layer("sparklePass", 0.3, 1.05, 0.15),
		layer("chimeCluster", 0.35, 1, 0.25),
	}, STEADY),
	RareMoment = effect({
		layer("windSuck", 0.35, 1.6, nil, 0.75),
		layer("warpBoom", 0.41, 1.05, 0.65),
		layer("sparkleBurst", 0.35, 0.8, 0.8),
		layer("harpSting", 0.3, 0.8, 0.8),
		layer("sparklePass", 0.25, 1, 1),
	}, STEADY),
	-- A Prismatic or a Voidheart sold.
	RareSale = effect({
		layer("cashRegisterTwo", 0.55, 1),
		layer("coinsJingle", 0.5, 1, 0.08),
		layer("fireworks", 0.4, 1.1, 0.15),
	}, STEADY),

	-- The Codex. Discovery is the stamp on a new card.
	CodexSelect = effect({ layer("guiSelect", 0.2, 1.1) }, { gap = 0.05, steady = true }),
	CodexClaim = effect(
		{ layer("coinsJingleShort", 0.35, 1.1), layer("sparklePin", 0.35, 1.1, 0.04) },
		{ climbs = true, gap = 0.06, steady = true }
	),
	CodexClaimAll = effect({
		layer("coinsJingle", 0.45, 1),
		layer("chimeCluster", 0.35, 1, 0.08),
		layer("sparkleBurst", 0.4, 1, 0.2),
	}, STEADY),

	-- The Offline Vault.
	VaultOpen = effect({ layer("unlockDoor", 0.45, 1), layer("uiWhoosh", 0.3, 0.9, 0.1) }, STEADY),
	VaultFull = effect({ layer("bellDing", 0.3, 1.26, nil, 0.6) }, STEADY),
	VaultClaim = effect({
		layer("cashRegisterTwo", 0.5, 1),
		layer("coinsJingle", 0.45, 1, 0.08),
		layer("sparkleBurst", 0.3, 1, 0.15),
	}, STEADY),

	-- The breakthrough, the loudest thing until the Finale.
	Rumble = effect({ layer("quakeCrack", 0.6, 0.9), layer("cloudRumble", 0.5, 0.8) }, STEADY),
	Breakthrough = effect({
		layer("quakeBlast", 0.7, 1),
		layer("warpBoom", 0.42, 0.9, 0.05),
		layer("quakeDebris", 0.35, 1, 0.3),
	}, STEADY),
	Ride = effect({ layer("windRide", 0.45, 1, 0, 3.2) }, STEADY),
	Arrive = effect({
		layer("sonicLand", 0.37, 1),
		layer("sparkleBurst", 0.4, 1, 0.15),
		layer("chimeCluster", 0.35, 1, 0.2),
		layer("coinsJingle", 0.3, 1, 0.3),
	}, STEADY),

	-- Layers 4 to 6.
	TubeLaunch = effect({ layer("tubeWhoosh", 0.3, 1.1) }, { gap = 0.1 }),
	TubeCatch = effect({ layer("tubePop", 0.3, 1.1) }, { gap = 0.1 }),
	SorterClick = effect({ layer("relayClick", 0.2, 1) }, { gap = 0.06 }),
	PowerUp = effect(
		{ layer("synthRise", 0.3, 1, nil, 1.2), layer("bellDingSoft", 0.15, 1, 0.2, 0.4) },
		{ climbs = true, steady = true }
	),
	PowerSurge = effect({
		layer("servoPowerUp", 0.5, 1),
		layer("poweredChimes", 0.3, 1, 0.3),
		layer("sparkleBurst", 0.4, 1, 0.5),
	}, STEADY),
	RecoreCharge = effect({ layer("chargeUp", 0.45, 1) }, { climbs = true, steady = true }),
	Recore = effect({
		layer("windSuck", 0.6, 1),
		layer("searingBoom", 0.65, 0.9, 3.5),
		layer("quakeDebris", 0.5, 1.1, 3.6),
		layer("sparklePass", 0.45, 1, 4.4),
	}, STEADY),
	Finale = effect({
		layer("warpBoomTwo", 0.7, 0.95),
		layer("fireworks", 0.7, 1, 0.4),
		layer("harpSting", 0.3, 0.9, 0.3),
		layer("chimeCluster", 0.45, 0.85, 0.5),
		layer("sparklePass", 0.7, 1, 0.8),
		layer("coinsJingle", 0.4, 1, 1),
	}, STEADY),

	-- Hyper Veins, Rush Quests and the server's events.
	VeinSpawn = effect({ layer("tonalStinger", 0.35, 1.1), layer("sparklePin", 0.3, 1, 0.05) }, STEADY),
	VeinHit = effect(
		{ layer("pickDig", 0.45, 1.05, nil, 0.6), layer("bellDingSoft", 0.25, 1, nil, 0.5) },
		{ climbs = true, steady = true }
	),
	Overcharge = effect({
		layer("servoPowerUp", 0.5, 1.1),
		layer("chargeUp", 0.35, 1.2, 0.05),
		layer("sparkleBurst", 0.4, 1, 0.35),
	}, STEADY),
	Helped = effect({ layer("harpSting", 0.25, 1.2) }, { gap = 1, steady = true }),
	RushOffer = effect({ layer("guiSelect", 0.35, 1), layer("bellDing", 0.2, 1, 0.08, 0.5) }, STEADY),
	RushWin = effect({
		layer("chimeCluster", 0.4, 1.1),
		layer("coinsJingle", 0.35, 1, 0.1),
		layer("sparkleBurst", 0.35, 1, 0.15),
	}, STEADY),
	EventStart = effect({
		layer("risingWhoosh", 0.35, 1),
		layer("harpSting", 0.3, 1, 0.2),
		layer("sparklePass", 0.3, 1, 0.3),
	}, STEADY),
	OverdriveCharge = effect({ layer("chargeUp", 0.45, 0.9), layer("synthRise", 0.35, 1, 0.4, 2) }, STEADY),
	MeteorLand = effect({ layer("quakeCrack", 0.35, 1.2, nil, 1), layer("thunk", 0.3, 0.8, nil, 0.5) }, { gap = 0.15 }),
	GeodeCrack = effect({
		layer("quakeBlast", 0.45, 1.1),
		layer("rockBreak", 0.45, 0.9, 0.05),
		layer("sparkleBurst", 0.4, 1, 0.2),
		layer("fireworks", 0.35, 1, 0.3),
	}, STEADY),
	Ticker = effect({ layer("bellDingSoft", 0.2, 1.2, nil, 0.5) }, { gap = 0.5, steady = true }),

	-- A machine near the camera finished something. MachineSound plays it; the gap keeps a busy factory from rattling.
	MachineDone = sound("Machines", { layer("doneTick", 0.05, 1.3) }, { gap = 0.09 }),
	-- What the Machines slider in Settings plays: the tick, loud enough on its own to hear what the slider does.
	MachinesPreview = sound("Machines", { layer("doneTick", 0.12, 1.3) }, { gap = 0.09 }),
}

return Sounds
