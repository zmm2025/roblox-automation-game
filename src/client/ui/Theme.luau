--!strict
-- Design tokens: every colour, font, size and timing the UI uses.

local function hex(code: string): Color3
	return Color3.fromHex(code)
end

-- A filled shape: its gradient from top to bottom, and the darker lip under a button.
export type Fill = { top: Color3, bottom: Color3, lip: Color3 }

-- Always show a rarity's symbol next to its colour, so it doesn't depend on colour vision. Symbols are Icon names.
-- `text` is for its words, nearly white with a touch of `color`, when `color` itself is too dark to read on a panel.
export type Rarity = { color: Color3, symbol: string, rainbow: boolean?, text: Color3? }

-- A layer's palette: rock, light and accent.
export type Layer = { wall: Color3, glow: Color3, accent: Color3 }

local function fill(top: string, bottom: string, lip: string): Fill
	return { top = hex(top), bottom = hex(bottom), lip = hex(lip) }
end

local colors = {
	ink = hex("150A2B"), -- outlines
	white = hex("FFFFFF"),
	muted = hex("CFC2F2"), -- secondary text
	mint = hex("7DFFB2"), -- income
	gold = hex("FFD64A"),
	danger = hex("FF4D6D"),
	short = hex("FF97A3"), -- a price there isn't enough for: the red fill's, paler, to be seen on purple and on grey
	track = hex("1C1036"), -- empty part of a bar
	backdrop = hex("12062B"), -- behind a modal
}

local fills = {
	panel = fill("5A35C8", "331A80", "1C0E47"),
	panelDeep = fill("38208A", "24125C", "140A33"),
	green = fill("8BFF6E", "1FC84E", "0F7F36"),
	gold = fill("FFE95C", "FFA51F", "C4660A"),
	blue = fill("5FD8FF", "1C84FF", "0E4DB8"),
	purple = fill("CF96FF", "7D35F5", "4C16AB"),
	pink = fill("FF8BDD", "F0369F", "A11468"),
	orange = fill("FFC04D", "FF6A1F", "B23A0A"),
	red = fill("FF6B7C", "E3173F", "8F0E2E"),
	white = fill("FFFFFF", "D9D2F0", "8F83BD"),
	disabled = fill("8A81A3", "5A5173", "3B3452"),
	progress = fill("FFF27A", "FF9A2E", "C4660A"),
}

local rarities: { [string]: Rarity } = {
	common = { color = hex("AEB9C7"), symbol = "circle" },
	uncommon = { color = hex("5BE36A"), symbol = "triangle" },
	rare = { color = hex("1F8BFF"), symbol = "diamond" },
	epic = { color = hex("D07BFF"), symbol = "hexagon" },
	legendary = { color = hex("FFD02E"), symbol = "star" },
	mythic = { color = hex("FF2E5F"), symbol = "burst" },
	secret = { color = hex("FFFFFF"), symbol = "crown", rainbow = true },
}

local variants: { [string]: Rarity } = {
	shiny = { color = hex("8FF3FF"), symbol = "sparkle" },
	golden = { color = hex("FFD02E"), symbol = "star" },
	prismatic = { color = hex("FF7BE5"), symbol = "burst", rainbow = true },
	voidheart = { color = hex("9B4DFF"), symbol = "heart", text = hex("EBDBFF") },
}

local layers: { Layer } = {
	{ wall = hex("6A2BD9"), glow = hex("FFC82E"), accent = hex("3DE8FF") },
	{ wall = hex("067A7E"), glow = hex("5CFFC0"), accent = hex("FF6FC8") },
	{ wall = hex("2440E0"), glow = hex("3FE0FF"), accent = hex("FF3FA4") },
	{ wall = hex("8A1458"), glow = hex("FF6A1A"), accent = hex("FFD93B") },
	{ wall = hex("0E5A43"), glow = hex("F4FF3B"), accent = hex("A45CFF") },
	{ wall = hex("3A1FB8"), glow = hex("FF45E0"), accent = hex("DFFFF2") },
}

local BUILDER_SANS = "rbxasset://fonts/families/BuilderSans.json"

local fonts = {
	display = Font.new("rbxasset://fonts/families/FredokaOne.json"),
	body = Font.new(BUILDER_SANS, Enum.FontWeight.Bold),
	bodyHeavy = Font.new(BUILDER_SANS, Enum.FontWeight.ExtraBold),
}

-- Draw order of the ScreenGuis.
local zIndex = {
	world = 5, -- what floats over the factory
	hud = 10,
	modal = 20,
	overlay = 30, -- tooltips and flying coins
	preview = 35, -- an upgrade's price while it waits for a second press, over every card
	answer = 40, -- a screen waiting for an answer, such as the Vault's Claim, over every notice and card
	title = 42, -- the title on joining, over everything the game has (which waits for it)
	dev = 45, -- Studio's developer panel, over everything
}

local function timing(seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): TweenInfo
	return TweenInfo.new(seconds, style, direction or Enum.EasingDirection.Out)
end

local motion = {
	press = timing(0.08, Enum.EasingStyle.Quad),
	release = timing(0.25, Enum.EasingStyle.Back),
	panelIn = timing(0.28, Enum.EasingStyle.Back),
	panelOut = timing(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	slideIn = timing(0.32, Enum.EasingStyle.Back),
	slideOut = timing(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	bar = timing(0.3, Enum.EasingStyle.Quad),
	travel = timing(0.5, Enum.EasingStyle.Back), -- the depth gauge's markers
	pop = timing(0.08, Enum.EasingStyle.Quad),
	settle = timing(0.22, Enum.EasingStyle.Back),
	fade = timing(0.2, Enum.EasingStyle.Quad),
	flash = timing(0.6, Enum.EasingStyle.Quad),
	breathe = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	roll = 0.4, -- seconds for a number to reach its new value
}

return {
	colors = colors,
	fills = fills,
	rarities = rarities,
	variants = variants,
	layers = layers,
	fonts = fonts,
	zIndex = zIndex,
	motion = motion,
	text = { tiny = 13, small = 16, body = 19, title = 24, heading = 34, cash = 52 },
	radius = { small = 8, medium = 14, large = 20, round = 999 },
	stroke = { thin = 2, medium = 3, thick = 4 },
	space = { xs = 4, sm = 8, md = 12, lg = 16, xl = 24 },
}
