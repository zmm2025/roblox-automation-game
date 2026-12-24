// The labels and icons that ui-contrast.mjs can't measure from the code, and why each can be seen all the same. It fails
// on one that isn't here, and on one that is here for nothing. `places` are as it prints them: the function the label or
// icon is made in, what makes it, and its name or its words. One that is there twice is made in two places.
//
// Before adding one, see whether the code can say it: a colour from Theme.luau, a fill in `Shape.fill`. Then look at it
// in Studio, or work its colours out by hand, and write down what makes it all right.

const at = (file, ...places) => ({ file: `src/client/${file}`, places });
const because = (why, ...entries) => entries.map((entry) => ({ ...entry, why }));

export const UNREAD = [
	...because(
		"white or bright words with a dark outline of 2 px or more",
		at("build/ChannelTags.luau", "tagAt: TextLabel"),
		at("build/Popups.luau", "the script: TextLabel"),
		at("factory/Machines.luau", "label: TextLabel"),
		at("opening/Opening.luau", "showMarker: TextLabel"),
		at("play/GeodePips.luau", "build: TextLabel"),
		at("play/Marks.luau", "newMark: TextLabel"),
		at("play/Meteors.luau", "newLabel: TextLabel"),
		at("play/Popups.luau", "show: TextLabel"),
		at("world/Signs.luau", "newSign: TextLabel", "newPadSign: TextButton"),
		at("ui/components/Counter.luau", "the script: Label props.format(shown)"),
		at("ui/hud/RevealView.luau", "Slam: Label Name"),
	),
	...because(
		"a picture from the art, which has a thick dark outline right round",
		at("factory/Machines.luau", "newBadge: ImageLabel", "newFuel: ImageLabel"),
		at("play/Marks.luau", "newMark: ImageLabel"),
		at("ui/hud/CoinBurst.luau", "fly: Icon icon"),
	),
	...because(
		"the ghost's green, red, blue, gold or white, on a pill of the outline's dark colour: 5.4 to 1 at the least",
		at("build/Ghosts.luau", "newTag: TextLabel"),
	),
	...because("the disc a number is on, and the number has a dark outline", at("build/ChannelTags.luau", "tagAt: ImageLabel")),
	...because("white on black, and only in Studio", at("sim/SimDebugClient.luau", "buildOverlay: TextLabel")),
	...because("a clear area for touches, with no words in it", at("ui/components/TouchArea.luau", "areaOf: TextButton")),
	...because("a controller's button as Roblox draws it, on its own dark pill", at("ui/components/KeyHint.luau", "the script: ImageLabel")),
	...because("a player's own picture", at("play/Leaderboards.luau", "rowFrame: ImageLabel Face")),
	...because("dark words on a layer's bright glow colour: 6 to 1 at the least", at("play/Leaderboards.luau", "chip: Label text")),
	...because("a variant's colour on a dark well: 3.9 to 1 at the least", at("play/Leaderboards.luau", "figure: Icon mark.symbol")),
	...because(
		"white, gold or a variant's pale colour on the dark card, from build/Facts.luau: 4.8 to 1 at the least",
		at("ui/hud/InspectCard.luau", "rateSlot: Label Number", "the script: Label Words", "the script: Label Words"),
	),
	...because(
		"on a pane whose rows pulse, measured in Studio with the page open",
		at("ui/screens/CodexScreen.luau", "the script: Label variantName(variant.id)", "the script: Label", "the script: Label Status"),
	),
	...because(
		"a mark with a dark outline right round, over a faint glow of its own colour while it waits to be claimed",
		at("ui/screens/CodexScreen.luau", "VariantChip: Icon mark.symbol", "VariantChip: Icon mark.symbol"),
	),
	...because("on a layer's bright glow colour, with a dark outline", at("ui/screens/CodexScreen.luau", "Part: Label")),
	...because("on the panel's own colour, fading out above it, with a dark outline", at("ui/screens/Shop.luau", "the script: Label Strings.shop.more")),
];
