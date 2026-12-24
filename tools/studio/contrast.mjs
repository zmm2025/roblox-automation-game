// Works out what is behind every label and icon that contrast.luau measured in the playtest, and lists the ones that
// can't be seen against it. The ratios, and how text and icons are judged, are those of scripts/ui-contrast.mjs, which
// checks the same from the code. See `contrast` in README.md.

import { existsSync } from "node:fs";
import path from "node:path";

import { fromHex, judgeText, lerp, toHex } from "../../scripts/contrast/colour.mjs";
import { drawArt, drawShapes, judgeIcon } from "../../scripts/contrast/icons.mjs";
import { ROOT } from "../../scripts/lib.mjs";

// Where in a label's or icon's box to look at what is behind it: a grid this many points across and down, this far in.
const ACROSS = 7;
const DOWN = 5;
const INSET = 0.1;
/** How much of a label or icon has to be hard to see before it counts: less is the edge of a bar passing under it. */
const ENOUGH = 0.2;
/** Under paint this thick, something is covered up, such as the HUD behind an open window. */
const COVERED = 0.5;
/** With less paint than this behind it, something is straight over the 3D world. */
const BARE = 0.1;
const SOLID = 0.98;
const BLACK = [0, 0, 0];
const WHITE = [1, 1, 1];

/** Whether a point is in a painted box, with its turn and its round corners, and inside what clips it. */
function covers({ box: [x, y, w, h], clip, turned = 0, radius = 0 }, px, py) {
	if (px < clip[0] || py < clip[1] || px > clip[0] + clip[2] || py > clip[1] + clip[3]) return false;
	const angle = (-turned * Math.PI) / 180;
	const [dx, dy] = [px - x - w / 2, py - y - h / 2];
	const across = Math.abs(dx * Math.cos(angle) - dy * Math.sin(angle));
	const down = Math.abs(dx * Math.sin(angle) + dy * Math.cos(angle));
	if (across > w / 2 || down > h / 2) return false;
	const [overX, overY] = [across - (w / 2 - radius), down - (h / 2 - radius)];
	return overX <= 0 || overY <= 0 || Math.hypot(overX, overY) <= radius;
}

/** The colour of a gradient's stops at a point of its box, and how much of it shows: { colour, alpha }. */
function gradientAt(stops, angle, [x, y, w, h], px, py) {
	const turn = (angle * Math.PI) / 180;
	const [cos, sin] = [Math.cos(turn), Math.sin(turn)];
	const long = Math.abs(w * cos) + Math.abs(h * sin);
	const at = 0.5 + ((px - x - w / 2) * cos + (py - y - h / 2) * sin) / Math.max(long, 1e-6);
	const after = stops.findIndex(([time]) => time >= at);
	const next = Math.max(1, after < 0 ? stops.length - 1 : after);
	const [from, to] = [stops[next - 1], stops[next] ?? stops[next - 1]];
	const share = Math.min(Math.max((at - from[0]) / Math.max(to[0] - from[0], 1e-6), 0), 1);
	return { colour: lerp(fromHex(from[1]), fromHex(to[1]), share), alpha: from[2] + (to[2] - from[2]) * share };
}

function paintAt(paint, px, py) {
	if (!covers(paint, px, py)) return null;
	const { colour, alpha } = paint.stops
		? gradientAt(paint.stops, paint.angle ?? 0, paint.box, px, py)
		: { colour: fromHex(paint.color), alpha: 1 };
	return { colour, alpha: alpha * paint.opacity, picture: paint.picture === true };
}

/** A layer of paint: its colour, how much of it shows, and whether a picture is the top of it. */
const clear = () => ({ colour: BLACK, alpha: 0, picture: false });
function lay(layer, { colour, alpha, picture }) {
	const together = alpha + layer.alpha * (1 - alpha);
	if (together <= 0) return layer;
	return {
		colour: lerp(layer.colour, colour, alpha / together),
		alpha: together,
		picture: alpha > COVERED ? picture : layer.picture || (picture && alpha > BARE),
	};
}

/** The groups something is in, outermost first: [[its index, how much of it shows], ...]. */
function groupsOf(surface, group) {
	const chain = [];
	for (let at = group; at > 0; at = surface.groups[at - 1][0]) chain.unshift([at, surface.groups[at - 1][1]]);
	return chain;
}

/**
 * What is painted at a point before an item: a layer for what is outside every see-through group it is in, and one for
 * inside each. What is in a group is painted together first, and then the group over what is behind it.
 */
function layersAt(surface, item, px, py) {
	const layers = [{ group: 0, opacity: 1, ...clear() }];
	const moveTo = (group) => {
		const chain = [[0, 1], ...groupsOf(surface, group)];
		while (!chain.some(([at]) => at === layers.at(-1).group)) {
			const { colour, alpha, picture, opacity } = layers.pop();
			Object.assign(layers.at(-1), lay(layers.at(-1), { colour, alpha: alpha * opacity, picture }));
		}
		for (const [at, opacity] of chain.slice(layers.length)) layers.push({ group: at, opacity, ...clear() });
	};
	for (const paint of surface.paints.slice(0, item.after)) {
		const here = paintAt(paint, px, py);
		if (!here || here.alpha <= 0) continue;
		moveTo(paint.group);
		Object.assign(layers.at(-1), lay(layers.at(-1), here));
	}
	moveTo(item.group);
	return layers;
}

/** What `colour` looks like laid on those layers over a world of one colour, or what is there without it. */
function seen(layers, world, colour = null, alpha = 1) {
	let top = colour && { colour, alpha, picture: false };
	for (const layer of [...layers].reverse()) {
		const own = top ? lay(layer, top) : layer;
		top = { ...own, alpha: own.alpha * layer.opacity };
	}
	return lerp(world, top.colour, top.alpha);
}

/** What is drawn over an item at a point: "covered", "picture" for one that could be hiding it, or null for nothing much. */
function whatIsOver(surface, item, px, py) {
	const own = new Set(groupsOf(surface, item.group).map(([at]) => at));
	let bare = 1;
	let picture = false;
	for (const paint of surface.paints.slice(item.upTo ?? item.after)) {
		const here = paintAt(paint, px, py);
		if (!here) continue;
		// Paint in a see-through group, such as a window that is fading in, covers only as much as shows of the group.
		// A group the item is in too fades both, so it makes no difference between them.
		const shows = groupsOf(surface, paint.group).reduce((all, [at, opacity]) => (own.has(at) ? all : all * opacity), 1);
		// Which parts of a picture are see-through isn't known.
		if (here.picture) picture ||= here.alpha * shows > COVERED;
		else bare *= 1 - here.alpha * shows;
	}
	if (1 - bare > COVERED) return "covered";
	return picture ? "picture" : null;
}

function pointsIn([x, y, w, h]) {
	const at = (i, count) => INSET + ((1 - 2 * INSET) * i) / (count - 1);
	return Array.from({ length: ACROSS * DOWN }, (_, i) => [
		x + w * at(i % ACROSS, ACROSS),
		y + h * at(Math.floor(i / ACROSS), DOWN),
	]);
}

const isDrawn = (name) => existsSync(path.join(ROOT, "assets", "source", "icons", `icon_${name}.png`));

/** How well one item is seen on `behind` (null over the world or a picture): the worst { ratio, needed, colour, against }. */
function judge(item, behind, tint) {
	if (item.kind === "text") {
		const colours = item.stops ? item.stops.map(([, colour]) => fromHex(colour)) : [fromHex(item.color)];
		const strokeColor = tint(fromHex(item.strokeColor ?? "150a2b"), item.strokeOpacity ?? 1);
		return colours
			.map((colour) => tint(colour))
			.map((colour) => {
				return { ...judgeText({ color: colour, size: item.size, stroke: item.stroke, strokeColor, behind: behind && [behind] }), colour };
			})
			.reduce((worst, next) => (next.ratio / next.needed < worst.ratio / worst.needed ? next : worst));
	}
	const [fault] = judgeIcon(item.drawn, behind && [behind], tint);
	if (!fault) return { ratio: 3, needed: 3, colour: null, against: behind };
	return { ...fault, ratio: Math.min(fault.ratio, 2.99), needed: 3 };
}

/**
 * What is hard to see in one measurement: { path, kind, name, size, stroke, colour, against, ratio, needed, share } for
 * each label or icon of which at least a fifth is, with the worst of it. Also counts what it measured, and lists what it
 * couldn't, as { path, why }.
 */
export function findFaint({ surfaces }) {
	const faults = [];
	const unread = new Map();
	let measured = 0;
	let covered = 0;
	for (const surface of surfaces) {
		for (const item of surface.items) {
			if (item.kind === "art" && !(item.name && isDrawn(item.name))) {
				unread.set(item.path, "its picture isn't one of the game's icons");
				continue;
			}
			if (item.rich) unread.set(item.path, "its rich text can have colours of its own");
			if (item.kind === "art") item.drawn = drawArt(item.name, fromHex(item.tint));
			if (item.kind === "shapes") {
				const shapes = item.shapes.map((shape) => ({ ...shape, color: fromHex(shape.color) }));
				item.drawn = drawShapes(shapes, item.outline);
			}
			const points = pointsIn(item.box).filter(([x, y]) => covers({ box: item.clip, clip: item.clip }, x, y));
			if (points.length === 0) continue;
			const over = points.map(([x, y]) => whatIsOver(surface, item, x, y));
			const open = points.filter((_, i) => over[i] === null);
			if (open.length < points.length / 2) {
				if (over.filter((what) => what === "covered").length >= points.length / 2) covered++;
				else unread.set(item.path, "it is under a picture");
				continue;
			}
			measured++;
			const results = open.map(([x, y]) => {
				const layers = layersAt(surface, item, x, y);
				// What shows of the world is how much changing its colour changes.
				const painted = 1 - (seen(layers, WHITE)[0] - seen(layers, BLACK)[0]);
				const isPicture = layers.at(-1).picture;
				const worlds = painted >= SOLID ? [BLACK] : [BLACK, WHITE];
				return worlds
					.map((world) => {
						const tint = (colour, opacity = item.opacity) => seen(layers, world, colour, opacity);
						return judge(item, painted < BARE || isPicture ? null : seen(layers, world), tint);
					})
					.reduce((worst, next) => (next.ratio / next.needed < worst.ratio / worst.needed ? next : worst));
			});
			const failing = results.filter(({ ratio, needed }) => ratio < needed);
			if (failing.length < results.length * ENOUGH) continue;
			const worst = failing.reduce((most, next) => (next.ratio < most.ratio ? next : most));
			const { path: where, kind, size, stroke, text } = item;
			const name = text ?? item.name ?? "shapes";
			faults.push({ path: where, kind, name, size, stroke, ...worst, share: failing.length / results.length });
		}
	}
	return { faults, measured, covered, unread: [...unread].map(([where, why]) => ({ path: where, why })) };
}

/** One line per fault, for the terminal. The same thing in several rows of a list is one line. */
export function describeFaint({ faults, measured, covered, unread }) {
	const lines = new Map();
	for (const { path: where, kind, name, size, stroke, colour, against, ratio, needed } of faults) {
		const what =
			kind === "text" ? `"${name}", ${size} px, ${stroke > 0 ? `${stroke} px outline` : "no outline"}` : `icon ${name}, ${size} px`;
		const on = against ? toHex(against) : "the 3D world or a picture";
		const line = `${where}: ${what}: ${toHex(colour)} on ${on} is ${ratio.toFixed(2)} to 1, needs ${needed}`;
		const key = `${where.replace(/\d+/g, "#")}|${toHex(colour)}|${on}`;
		const before = lines.get(key);
		if (before) before.more++;
		else lines.set(key, { line, more: 0 });
	}
	const out = [...lines.values()].map(({ line, more }) => (more > 0 ? `${line} (and ${more} more like it)` : line));
	for (const { path: where, why } of unread) out.push(`${where}: not measured, as ${why}`);
	out.push(
		`${faults.length} hard to see, of ${measured} labels and icons measured against what is behind them ` +
			`(${covered} more are covered up, and ${unread.length} can't be measured).`,
	);
	return out.join("\n");
}

