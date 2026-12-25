// Decides which icons and labels should share a centre line, from what align.luau measured in the playtest, and lists
// the ones that don't, the ones that draw past the edge of the button, card or panel they are on, and the outlines that
// a list or anything else that clips cuts off, or that a list's fade is painted over. See `align` in README.md.

/** How far apart, in pixels at the current scale, two centres may be before it counts as a fault. */
export const TOLERANCE = 1.5;
// How far past a clip's edge, in pixels, an outline may be before it counts as cut: less than a pixel can't be seen.
const CUT = 0.5;
// How far past the edge of what it is on, in pixels, a word or an icon may draw.
const SPILL = 1;
// How far apart the outlines of two buttons have to be, in pixels, to be seen as two.
const APART = 1;
// A box this close to its container's centre was meant to be centred in it.
const CENTRED = 0.5;
// A box this close to its container's centre, but not within CENTRED, looks nudged off it by hand.
const NUDGE = 6;
// The layers that coins, Sparks and ore fly across (CoinBurst): two that pass each other were never meant to line up.
const IN_FLIGHT = /\.Coins(Under)?$/;

// Studio cuts off what a script returns here.
const MOST_CHARACTERS = 100000;

/** What align.luau returned, with each item's whole path. */
export function read(text) {
	let measured;
	try {
		measured = JSON.parse(text);
	} catch (error) {
		if (text.length < MOST_CHARACTERS) throw error;
		throw new Error(
			`There is too much on the screen to measure at once: Studio cut the result off at ${MOST_CHARACTERS} characters.`,
		);
	}
	for (const { path, items, lines = [] } of measured.containers) {
		for (const item of [...items, ...lines]) item.path = `${path}.${item.name}`;
	}
	return measured;
}

const centre = (rect, axis) => (axis === "x" ? rect.x + rect.w / 2 : rect.y + rect.h / 2);
const start = (rect, axis) => (axis === "x" ? rect.x : rect.y);
const extent = (rect, axis) => (axis === "x" ? rect.w : rect.h);
const other = (axis) => (axis === "x" ? "y" : "x");

/** How much two boxes overlap along an axis, as a share of the shorter. */
function overlap(a, b, axis) {
	const from = Math.max(start(a, axis), start(b, axis));
	const to = Math.min(start(a, axis) + extent(a, axis), start(b, axis) + extent(b, axis));
	return Math.max(0, to - from) / Math.max(1, Math.min(extent(a, axis), extent(b, axis)));
}

/**
 * Whether two boxes sit side by side along an axis: neither's centre is within the other's extent, as a caption's box
 * often reaches a little into the icon over it.
 */
function apart(a, b, axis) {
	const inside = (point, rect) => point > start(rect, axis) && point < start(rect, axis) + extent(rect, axis);
	return !inside(centre(a, axis), b) && !inside(centre(b, axis), a);
}

/** Whether an item is meant to be centred on this axis: text and lines only when aligned to the centre on it. */
function centres(item, axis) {
	if (item.kind === "icon") return true;
	return (axis === "x" ? item.alignX : item.alignY) === "Center";
}

const name = (item) => item.path.split(".").slice(-2).join(".");
const round = (value) => Math.round(value * 10) / 10;

/**
 * The faults in one measurement: { path, axis, a, b, off, why } for each pair of things that should share a centre
 * line and don't. Also counts the pairs it compared.
 */
export function findFaults(measured, tolerance = TOLERANCE) {
	const faults = [];
	let pairs = 0;
	const fault = (item, axis, a, b, why) => {
		const off = round(a - b);
		if (Math.abs(a - b) > tolerance) faults.push({ path: item.path, axis, a: round(a), b: round(b), off, why });
	};
	for (const container of measured.containers) {
		if (IN_FLIGHT.test(container.path)) continue;
		const items = container.items;
		for (const axis of ["x", "y"]) {
			// Things side by side along the other axis, overlapping on this one, share a centre line on this one: an
			// icon beside its label shares their middle height. The other axis's overlap must be small, and this one's
			// large. In a heap (ui/components/Heap) they lie any way they fall.
			const beside = (a, b) =>
				!container.heap &&
				apart(a.box, b.box, other(axis)) &&
				overlap(a.box, b.box, axis) >= 0.5 &&
				centres(a, axis) &&
				centres(b, axis);
			// An icon beside two lines or more, one over the other, is centred on the block of them, not on each line.
			const blocks = new Map();
			for (const icon of items) {
				if (icon.kind === "text") continue;
				const lines = items.filter((item) => item.kind === "text" && beside(icon, item));
				if (!lines.some((a) => lines.some((b) => a !== b && apart(a.box, b.box, axis)))) continue;
				blocks.set(icon, lines);
				const from = Math.min(...lines.map((line) => start(line.drawn, axis)));
				const to = Math.max(...lines.map((line) => start(line.drawn, axis) + extent(line.drawn, axis)));
				pairs++;
				fault(icon, axis, centre(icon.drawn, axis), (from + to) / 2, `beside ${lines.map(name).join(" and ")}`);
			}
			for (let i = 0; i < items.length; i++) {
				for (let j = i + 1; j < items.length; j++) {
					const [a, b] = [items[i], items[j]];
					if (a.kind === "text" && b.kind === "text") continue;
					if (!beside(a, b)) continue;
					if (blocks.get(a)?.includes(b) || blocks.get(b)?.includes(a)) continue;
					pairs++;
					fault(a, axis, centre(a.drawn, axis), centre(b.drawn, axis), `beside ${name(b)}`);
				}
			}
			// An icon beside lines in a frame of their own is level with them.
			for (const icon of items) {
				if (axis !== "y" || icon.kind !== "icon") continue;
				for (const lines of container.lines ?? []) {
					if (!beside(icon, lines)) continue;
					pairs++;
					fault(icon, axis, centre(icon.drawn, axis), centre(lines.drawn, axis), `beside ${name(lines)}`);
				}
			}
			// Something whose box is centred in its container draws centred in it.
			for (const item of items) {
				if (!centres(item, axis)) continue;
				const box = centre(item.box, axis) - centre(container.box, axis);
				const stacked = items.some(
					(sibling) =>
						sibling !== item && apart(sibling.box, item.box, axis) && overlap(sibling.box, item.box, other(axis)) > 0,
				);
				if (Math.abs(box) <= CENTRED) {
					pairs++;
					fault(item, axis, centre(item.drawn, axis), centre(container.box, axis), `in ${container.path}`);
				} else if (
					!stacked &&
					// Anchored at its middle on this axis, so meant to be centred: not a badge in a corner.
					item.anchor?.[axis] === 0.5 &&
					Math.abs(box) <= NUDGE &&
					Math.abs(box) > tolerance &&
					extent(item.box, axis) >= extent(container.box, axis) / 2
				) {
					// Big and nearly centred, with nothing beside it on this axis: nudged off the centre by hand.
					pairs++;
					fault(item, axis, centre(item.drawn, axis), centre(container.box, axis), `nudged in ${container.path}`);
				}
			}
		}
	}
	return { faults, pairs, items: measured.items, containers: measured.containers.length };
}

/**
 * The outlines cut off in one measurement, together for each edge that cuts: { clip, edge, past, paths }, with the
 * furthest any goes past it.
 */
export function findCuts(measured, tolerance = CUT) {
	const found = new Map();
	for (const { path, clip, edge, past } of measured.outlines.cuts) {
		if (past <= tolerance) continue;
		const key = `${clip}|${edge}`;
		const cut = found.get(key) ?? { clip, edge, past: 0, paths: [] };
		cut.past = Math.max(cut.past, round(past));
		cut.paths.push(path);
		found.set(key, cut);
	}
	return [...found.values()];
}

/** What draws past the edge of the button, card or panel it is on in one measurement: { path, on, edge, past }. */
export function findSpills(measured, tolerance = SPILL) {
	return measured.spills.found.flatMap(({ path, on, ink, box }) =>
		Object.entries({
			left: box.x - ink.x,
			top: box.y - ink.y,
			right: ink.x + ink.w - box.x - box.w,
			bottom: ink.y + ink.h - box.y - box.h,
		})
			.filter(([, past]) => past > tolerance)
			.map(([edge, past]) => ({ path, on, edge, past: round(past) })),
	);
}

/** The spills of a second measurement that were in the first too: the rest were something popping up or flying past. */
export function lastingSpills(first, second) {
	const keyOf = ({ path, on, edge }) => `${path}|${on}|${edge}`;
	const before = new Set(first.map(keyOf));
	return second.filter((spill) => before.has(keyOf(spill)));
}

/** One line per word or icon that draws past an edge, for the terminal. */
export function describeSpills(spills, { measured }) {
	const lines = spills.map(({ path, on, edge, past }) => `${path}: ${past} px past the ${edge} edge of ${on}`);
	lines.push(`${spills.length} past the edge of what they are on, of ${measured} words and icons on something.`);
	return lines.join("\n");
}

/** The fades painted over an outline in one measurement: { path, over, past }, with how far each goes over it. */
export function findCovered(measured, tolerance = CUT) {
	return (measured.outlines.covered ?? [])
		.filter(({ past }) => past > tolerance)
		.map(({ path, over, past }) => ({ path, over, past: round(past) }));
}

/** One line per fade that is painted over an outline, for the terminal. */
export function describeCovered(covered, { fades }) {
	const lines = covered.map(({ path, over, past }) => `${path}: painted over the outline of ${over}, by ${past} px`);
	lines.push(`${covered.length} of ${fades} fade${fades === 1 ? "" : "s"} painted over an outline.`);
	return lines.join("\n");
}

/** The badges and keycaps that something beside them is painted over: { path, over, past }, with how far it reaches. */
export function findBuried(measured, tolerance = SPILL) {
	return measured.badges.buried
		.filter(({ past }) => past > tolerance)
		.map(({ path, over, past }) => ({ path, over, past: round(past) }));
}

/** One line per badge or keycap that is partly hidden, for the terminal. */
export function describeBuried(buried, { measured }) {
	const lines = buried.map(({ path, over, past }) => `${path}: under ${over}, by ${past} px`);
	lines.push(`${buried.length} of ${measured} badge${measured === 1 ? "" : "s"} and keycaps partly hidden.`);
	return lines.join("\n");
}

/** The pairs of buttons whose outlines touch, or as good as: { path, beside, apart }, with the pixels between them. */
export function findCrowded(measured, least = APART) {
	return measured.buttons.crowded
		.filter(({ apart }) => apart < least)
		.map(({ path, beside, apart }) => ({ path, beside, apart: round(apart) }));
}

/** One line per pair of buttons that touch, for the terminal. */
export function describeCrowded(crowded, { measured }) {
	const lines = crowded.map(({ path, beside, apart }) =>
		apart < 0 ? `${path}: runs ${-apart} px into ${beside}` : `${path}: ${apart} px from ${beside}`,
	);
	lines.push(`${crowded.length} pair${crowded.length === 1 ? "" : "s"} of buttons touching, of ${measured} buttons.`);
	return lines.join("\n");
}

/** One line per edge that cuts outlines off, for the terminal. */
export function describeCuts(cuts, { measured, lists }) {
	const lines = cuts.map(({ clip, edge, past, paths }) => {
		const names = paths.map((path) => (path.startsWith(`${clip}.`) ? path.slice(clip.length + 1) : path));
		const shown = names.slice(0, 5).join(", ") + (names.length > 5 ? ` and ${names.length - 5} more` : "");
		return `${clip}: cuts off ${paths.length} outline${paths.length === 1 ? "" : "s"} at its ${edge} edge, by up to ${past} px: ${shown}`;
	});
	lines.push(
		`Outlines cut off at ${cuts.length} edge${cuts.length === 1 ? "" : "s"}, of ${measured} outlines in something ` +
			`that clips, with ${lists} list${lists === 1 ? "" : "s"} scrolled to both ends.`,
	);
	return lines.join("\n");
}

/** One line per fault, for the terminal. */
export function describe({ faults, pairs, items, containers }) {
	const lines = faults.map(
		({ path, axis, a, b, off, why }) => `${path}: centre ${axis} ${a} vs ${b} (${off > 0 ? "+" : ""}${off} px), ${why}`,
	);
	lines.push(
		`${faults.length} fault${faults.length === 1 ? "" : "s"} in ${pairs} pairs measured, ` +
			`${items} icons and labels in ${containers} containers.`,
	);
	return lines.join("\n");
}
