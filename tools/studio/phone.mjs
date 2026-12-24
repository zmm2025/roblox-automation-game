// Decides, from what phone.luau measured in the playtest, which buttons are too small for a thumb, which words are too
// small to read and what runs off the screen on a phone. See `phone` in README.md.

/** The least a button takes touches over, each way, and the least words are drawn at, in points. */
export const LEAST_TOUCH = 44;
export const LEAST_TEXT = 11;
// Sizes come out a little off a whole number where the layout is scaled.
const ROUNDING = 0.6;
const TEXT_ROUNDING = 0.05;
const EDGE = 1;

/** The phones the layout is drawn for: the smallest, and a longer, lower one. */
export const SIZES = [
	[667, 375],
	[780, 360],
];

// Picks a building of a type in Build mode, which opens what sets it, and builds one on layer 1 first where the plot has
// none.
const pickerOf = (typeId) => `sim("build", true)
task.wait(0.3)
for _, z in { 2, 8, 14, 20 } do
	if sim("pick", "${typeId}") == true then break end
	game:GetService("ServerStorage").PlayDebug:Invoke("place", player, { { typeId = "${typeId}", floor = 1, x = 2, z = z, rot = 0 } })
	task.wait(0.8)
end
assert(sim("pick", "${typeId}") == true, "There is no ${typeId} to pick, nor room for one")`;

/** What to put on the screen before each measurement, by the client commands in README.md. */
export const SCREENS = {
	hud: "",
	layers: 'sim("layers")',
	quests: 'sim("quests", 1)',
	shop: 'sim("openScreen", "shop")',
	settings: 'sim("openScreen", "settings")',
	collection: 'sim("openCodex", "sunstone_bar")',
	recore: 'sim("openScreen", "recore")',
	build: 'sim("build", true)',
	part: 'sim("hold", "drill")',
	parts: 'sim("build", true) task.wait(0.3) sim("openScreen", "build")',
	sorter: pickerOf("sorter"),
	tube: pickerOf("tube_in"),
	vault: 'sim("vault", 1250000, 4)',
	banner: 'sim("banner", "Giant Geode", "Mine it on the Top Level")',
	// Under a key of its own each time: one that has been up lately isn't shown again.
	tip: 'sim("tip", "spend_sparks", nil, nil, `phone{os.clock()}`)',
};

const width = (box) => box.right - box.left;
const height = (box) => box.bottom - box.top;
const overlap = (a, b) => ({
	x: Math.min(a.right, b.right) - Math.max(a.left, b.left),
	y: Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top),
});
const inside = (path, parent) => path === parent || path.startsWith(`${parent}.`);
const size = (box) => `${Math.round(width(box))}x${Math.round(height(box))}`;
const short = (path) => path.split(".").slice(-4).join(".");

// What of a button takes touches: its area, or what is drawn, as far as its list shows it.
const takesOf = ({ box, touch, clip }) => {
	const takes = touch ?? box;
	if (!touch || !clip) return takes;
	return {
		left: Math.max(takes.left, clip.left),
		top: Math.max(takes.top, clip.top),
		right: Math.min(takes.right, clip.right),
		bottom: Math.min(takes.bottom, clip.bottom),
	};
};
// How much of a button its list shows, from 0 to 1.
const shareOf = ({ box, seen }) =>
	(Math.max(0, width(seen)) * Math.max(0, height(seen))) / (width(box) * height(box));

/** The faults in one measurement: { kind, path, text }, one for each thing that breaks a rule. */
export function findPhoneFaults(measured) {
	const faults = [];
	const fault = (kind, path, text) => faults.push({ kind, path, text });
	const least = LEAST_TOUCH - ROUNDING;
	for (const { path, text, size: drawn, fits } of measured.texts) {
		if (drawn < LEAST_TEXT - TEXT_ROUNDING) fault("SMALLTEXT", path, `${drawn.toFixed(1)} "${text}"`);
		if (!fits) fault("CUT", path, `"${text}"`);
	}
	// What a panel's backdrop lies over can't be pressed, so nothing is in its way and it is in nothing's.
	const backs = measured.backs ?? [];
	const isReached = (button) => !backs.some((back) => back.order > button.order);
	const fills = (box) => width(box) >= measured.width * 0.9 && height(box) >= measured.height * 0.9;
	const reached = measured.buttons.filter((button) => isReached(button) && !fills(button.box));
	const related = (a, b) => inside(a.path, b.path) || inside(b.path, a.path);
	for (const button of measured.buttons) {
		const { path, box, seen, touch, clip } = button;
		const takes = takesOf(button);
		const shown = shareOf(button);
		// One scrolled partly out of its list is as small as what is left of it, until it is scrolled back.
		const counts = shown > 0.99 || (!touch && shown > 0.55);
		if (counts && (width(takes) < least || height(takes) < least)) {
			fault("SMALLBTN", path, touch ? `${size(takes)}, drawn ${size(box)}` : size(box));
		}
		if (!touch) continue;
		if (shown < 0.45) {
			fault("PASTLIST", path, `takes touches with ${Math.round(shown * 100)}% of it in sight`);
		} else if (clip) {
			const past = Math.max(clip.left - touch.left, clip.top - touch.top, touch.right - clip.right, touch.bottom - clip.bottom);
			if (past > 1) fault("PASTLIST", path, `reaches ${past.toFixed(1)} past the edge of its list`);
		}
		if (!reached.includes(button)) continue;
		for (const other of reached) {
			if (other === button || related(button, other)) continue;
			const isUnder = other.order > button.order;
			const over = overlap(takes, other.seen);
			const drawn = overlap(seen, other.seen);
			if (over.x > 1 && over.y > 1) {
				if (isUnder && !button.world) {
					fault("UNDER", path, `${over.x.toFixed(1)}x${over.y.toFixed(1)} of it is under ${short(other.path)}`);
				} else if (!isUnder && !(drawn.x > 1 && drawn.y > 1)) {
					fault("COVERS", path, `reaches ${over.x.toFixed(1)}x${over.y.toFixed(1)} over ${short(other.path)}`);
				}
			} else if (other.touch && measured.buttons.indexOf(button) < measured.buttons.indexOf(other)) {
				// Each pair once. An area that reaches the other's drawn button is said above.
				const both = overlap(takes, takesOf(other));
				const reaches = overlap(takesOf(other), seen);
				if (both.x > 1 && both.y > 1 && !(reaches.x > 1 && reaches.y > 1)) {
					fault("SHARED", path, `shares ${both.x.toFixed(1)}x${both.y.toFixed(1)} with ${short(other.path)}`);
				}
			}
		}
	}
	for (const { path, seen } of measured.objects) {
		if (width(seen) >= measured.width * 1.5) continue;
		if (seen.left < -EDGE || seen.right > measured.width + EDGE || seen.bottom > measured.height + EDGE) {
			// Only the outermost thing that is over the edge.
			if (faults.some((other) => other.kind === "OFFEDGE" && inside(path, other.path))) continue;
			fault("OFFEDGE", path, `${Math.round(seen.left)},${Math.round(seen.top)} ${size(seen)}`);
		}
	}
	return faults;
}

/**
 * The faults that are in two measurements taken a moment apart: what was only passing through, such as coins on their
 * way to the cash or a button still popping up, isn't one.
 */
export function lastingFaults(faults, later) {
	const same = (a, b) => a.kind === b.kind && a.path === b.path && (a.kind !== "OFFEDGE" || a.text === b.text);
	return later.filter((fault) => faults.some((before) => same(before, fault)));
}

export function describePhone(faults, measured) {
	const lines = faults.map((fault) => `${fault.kind} ${fault.text} ${short(fault.path)}`);
	const counted = `${measured.buttons.length} buttons and ${measured.texts.length} lines of words measured`;
	const count = faults.length === 0 ? "no faults" : faults.length === 1 ? "1 fault" : `${faults.length} faults`;
	return [...lines, `${count}, ${counted}.`].join("\n");
}

/** Server code that lays the UI out as a phone and puts one of SCREENS up. A command a build lacks is skipped. */
export function screenScript([wide, tall], code) {
	return `local player = game:GetService("Players"):GetPlayers()[1]
local function sim(...)
	return select(2, pcall(function(...) return game:GetService("ServerStorage").SimDebug:Invoke("client", player, ...) end, ...))
end
sim("presence", true)
sim("pretend", ${wide}, ${tall}, true)
sim("closeScreen")
sim("vault")
sim("hold")
sim("layers", false)
sim("build", false)
task.wait(0.4)
${code}
task.wait(1.2)
return "ok"`;
}

/** Server code that puts the UI back as it was. */
export const DONE_SCRIPT = `local player = game:GetService("Players"):GetPlayers()[1]
for _, command in { { "closeScreen" }, { "vault" }, { "hold" }, { "build", false }, { "pretend" }, { "presence" } } do
	pcall(function() game:GetService("ServerStorage").SimDebug:Invoke("client", player, table.unpack(command)) end)
end
return "ok"`;

/** phone.luau, for a screen of this size. */
export function measureScript(script, [wide, tall]) {
	const filled = script.replace("local WIDTH, HEIGHT = 0, 0", `local WIDTH, HEIGHT = ${wide}, ${tall}`);
	if (filled === script) throw new Error("phone.luau has no size to fill in.");
	return filled;
}
