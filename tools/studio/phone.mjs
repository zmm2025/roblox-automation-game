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

/** The faults in one measurement: { kind, path, text }, one for each thing that breaks a rule. */
export function findPhoneFaults(measured) {
	const faults = [];
	const fault = (kind, path, text) => faults.push({ kind, path, text });
	const least = LEAST_TOUCH - ROUNDING;
	for (const { path, text, size: drawn, fits } of measured.texts) {
		if (drawn < LEAST_TEXT - TEXT_ROUNDING) fault("SMALLTEXT", path, `${drawn.toFixed(1)} "${text}"`);
		if (!fits) fault("CUT", path, `"${text}"`);
	}
	for (const button of measured.buttons) {
		const { path, gui, box, seen, touch } = button;
		const takes = touch ?? box;
		// A button half scrolled out of its list is measured whole.
		if (width(takes) < least || height(takes) < least) {
			fault("SMALLBTN", path, touch ? `${size(takes)}, drawn ${size(box)}` : size(box));
		}
		if (!touch) continue;
		for (const other of measured.buttons) {
			if (other === button || other.gui !== gui) continue;
			if (inside(path, other.path) || inside(other.path, path)) continue;
			// What fills the screen behind a panel, to close it, is no neighbour.
			if (width(other.box) >= measured.width * 0.9 && height(other.box) >= measured.height * 0.9) continue;
			const over = overlap(touch, other.seen);
			const drawn = overlap(seen, other.seen);
			if (over.x > 1 && over.y > 1 && !(drawn.x > 1 && drawn.y > 1)) {
				fault("COVERS", path, `reaches ${over.x.toFixed(1)}x${over.y.toFixed(1)} over ${short(other.path)}`);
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
sim("layers", false)
sim("build", false)
task.wait(0.4)
${code}
task.wait(1.2)
return "ok"`;
}

/** Server code that puts the UI back as it was. */
export const DONE_SCRIPT = `local player = game:GetService("Players"):GetPlayers()[1]
for _, command in { { "closeScreen" }, { "build", false }, { "pretend" }, { "presence" } } do
	pcall(function() game:GetService("ServerStorage").SimDebug:Invoke("client", player, table.unpack(command)) end)
end
return "ok"`;

/** phone.luau, for a screen of this size. */
export function measureScript(script, [wide, tall]) {
	const filled = script.replace("local WIDTH, HEIGHT = 0, 0", `local WIDTH, HEIGHT = ${wide}, ${tall}`);
	if (filled === script) throw new Error("phone.luau has no size to fill in.");
	return filled;
}
