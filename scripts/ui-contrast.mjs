// Finds text and icons of the UI that are hard to see against what is behind them, without Studio. For every label and
// icon in src/client it works out, from the code, each colour it can have and each fill it can be on (see
// contrast/screens.mjs), and measures the WCAG contrast between them: see contrast/colour.mjs for the ratios and
// contrast/icons.mjs for how an icon is judged. The colours are the ones in the code, so a new colour, a new fill or a
// component used on another panel is checked without a list to keep up to date.
//
// Not everything can be worked out from the code: a colour the server sends, a label made with Instance.new. No label or
// icon is passed over for that. Each one is either measured on every way it is used, or printed with its file and line,
// and fails the check unless contrast/unread.mjs has it, with what makes it all right.
//
// A pair that is meant, such as a dark shape shown for a moment before its picture fills in, says why in a
// `-- contrast:` comment on the line that makes the label or icon, the line of its colour, or the line above either.
//
//   node scripts/ui-contrast.mjs            checks src/client
//   node scripts/ui-contrast.mjs --list     also lists every pair it measured, and what it couldn't work out

import { spawnSync } from "node:child_process";
import { existsSync, readdirSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { INK, judgeText, OUTLINE, over, toHex } from "./contrast/colour.mjs";
import { drawArt, drawShapes, judgeIcon } from "./contrast/icons.mjs";
import { Screens, UNKNOWN, classOf, isColour, readSources, text as written } from "./contrast/screens.mjs";
import { UNREAD } from "./contrast/unread.mjs";
import { ROOT, ScriptError, main } from "./lib.mjs";

const ALLOWED = /--\s*contrast:\s*(.+)/;
const ICON = "src/client/ui/components/Icon.luau";
const ICONS = "src/client/ui/Icons.luau";
const COMPONENTS = "src/client/ui/components/";
const WHITE = [1, 1, 1];
const WORLD = [WHITE, [0, 0, 0]];
const TEXTS = new Set(["TextLabel", "TextButton"]);
const PICTURES = new Set(["ImageLabel", "ImageButton"]);

// Why a place couldn't be measured.
const NO_COLOUR = "its colour isn't in the code";
const NO_FILL = "what it is on isn't in the code";
const NO_OUTLINE = "its outline isn't in the code";
const FADES = "how see-through it is isn't in the code";
const CHANGED = "later code gives it another colour";
const RICH = "rich text can have colours of its own";
const PICTURE = "a picture that isn't an Icon";
const BY_HAND = "made with Instance.new";
const NOWHERE = "the code doesn't show where on the screen it goes";

const where = (call) => `${call.script.file}:${call.line}`;

// The call a person would look for: the first one outside the components, or else the last one.
const nameOf = (made) => made.find((call) => !call.script.file.startsWith(COMPONENTS)) ?? made.at(-1);

/** The reason in a `-- contrast:` comment on any of these nodes' lines or the line above, or null. */
function reasonAt(nodes) {
	for (const { script, line } of nodes) {
		for (const at of [line - 1, line - 2]) {
			const found = ALLOWED.exec(script.lines[at] ?? "");
			if (found) return found[1].trim();
		}
	}
	return null;
}

/** The function something is made in, by name, or null at the top of a script. */
function functionOf(node) {
	for (let at = node.parent; at; at = at.parent) {
		if (at.kind === "function" && at.parent?.kind === "local") return at.parent.names[at.parent.values.indexOf(at)];
	}
	return null;
}

/** A name for a place that stays the same when lines are added above it: "Slam: Label Name". */
export function titleOf(call) {
	const made = classOf(call) ?? (written(call.callee) === "Instance.new" ? call.args[0].value : written(call.callee));
	const items = call.args.find((arg) => arg.kind === "table")?.items ?? [];
	const given = (name) => items.find((item) => item.name === name)?.value;
	const names = ["Name", "name", "Text", "icon"].map(given).filter((node) => node && !/@\d/.test(written(node)));
	const name = names[0] && (names[0].kind === "string" ? names[0].value : written(names[0]));
	return `${functionOf(call) ?? "the script"}: ${name ? `${made} ${name}` : made}`;
}

export class ContrastCheck {
	constructor(sources) {
		this.screens = new Screens(sources);
		this.pairs = new Map();
		// Labels and icons the code alone doesn't say enough about: the call that makes each, and every reason.
		this.unread = new Map();
		// Every call that hands on something that was measured, or is in `unread`.
		this.settled = new Set();
	}

	/** Every pair in the UI: { kind, where, reason, ratio, needed, colour, against, note }. */
	run() {
		const { screens } = this;
		const makers = [];
		for (const script of screens.scripts.values()) {
			// An icon's own letters are judged with the icon.
			if (!script.file.startsWith("src/client/") || script.file === ICON) continue;
			for (const call of script.calls) {
				const name = classOf(call);
				const byHand = call.callee && written(call.callee) === "Instance.new" ? call.args[0]?.value : null;
				if (TEXTS.has(byHand) || PICTURES.has(byHand)) this.leave([call], BY_HAND);
				else if (PICTURES.has(name)) this.leave([call], PICTURE);
				else if (TEXTS.has(name)) screens.follow(call, (way) => this.text(call, way));
				if (TEXTS.has(name) || ["Label", "Icon"].includes(call.callee?.name)) makers.push(call);
			}
		}
		this.icons();
		// Whatever no way was followed to the end of has not been looked at, so it can't count as fine.
		for (const call of new Set([...makers, ...screens.hopped])) if (!this.settled.has(call)) this.leave([call], NOWHERE);
		return [...this.pairs.values()];
	}

	/** Puts something on the list of what couldn't be measured. */
	leave(made, why) {
		const call = nameOf(made);
		this.unread.set(call, (this.unread.get(call) ?? new Set()).add(why));
		for (const one of made) this.settled.add(one);
	}

	// The worst pair of each kind at each place, so that one fault is one line.
	note(pair, made, extra = []) {
		const call = nameOf(made);
		const reason = reasonAt([...made, ...extra]);
		const key = `${pair.kind}|${where(call)}|${pair.name ?? ""}|${pair.colour && toHex(pair.colour)}`;
		const before = this.pairs.get(key);
		const fails = (one) => one.ratio / one.needed;
		if (!before || fails(pair) < fails(before)) this.pairs.set(key, { ...pair, where: where(call), reason });
	}

	/** What code after an element was made gives one of its properties, by a local that holds it or by moving it. */
	later(made, property) {
		const nodes = [];
		for (const { parent } of made) {
			if (parent.kind !== "local") continue;
			const def = parent.defs[parent.values.findIndex((value) => made.includes(value))];
			nodes.push(...(def?.fields.get(property) ?? []));
			for (const ref of def?.refs ?? []) {
				const { parent: call } = ref;
				if (call.kind !== "call" || call.args[0] !== ref || call.args[2]?.kind !== "table") continue;
				nodes.push(...call.args[2].items.filter(({ name }) => name === property).map(({ value }) => value));
			}
		}
		return nodes;
	}

	/** What is behind something, for every way it can be: [{ behind, known, fade }]. */
	behind(way) {
		const { screens } = this;
		const { known } = way;
		const fades = screens.fades(way.holders, known);
		const same = (colour) => colour;
		const plain = screens.backdrops(way.holders, known).map((back) => ({ ...back, fade: same }));
		const beside = screens
			.beside(way)
			.flatMap(({ holders, known: when }) => screens.backdrops(holders, when))
			.filter(({ behind }) => behind !== null)
			.map((back) => ({ ...back, fade: same }));
		return [...plain, ...beside].flatMap((back) => {
			const faded = fades.flatMap(({ outside, alpha, known: when }) => {
				const answers = screens.both(back.known, when);
				if (!answers || !back.behind) return [];
				// A group that is see-through as one piece lets what is behind it into the text and its fill alike.
				return screens
					.backdrops(outside, answers)
					.map((out) => {
						// What the group lets through isn't known, or is the world, which could be anything.
						if (!out.behind) return { behind: undefined, known: out.known, fade: same };
						const fade = (colour) => over(colour, out.behind[0], alpha);
						return { behind: back.behind.map(fade), known: out.known, fade };
					});
			});
			return [back, ...faded];
		});
	}

	text(call, way) {
		const { screens } = this;
		const { made } = way;
		const laterText = this.later(made, "Text").length > 0;
		const fadesOut = (node) => node.kind === "number" && node.value === 1;
		if (this.later(made, "TextColor3").length > 0) this.leave(made, CHANGED);
		if (this.later(made, "TextTransparency").some((node) => !fadesOut(node))) this.leave(made, FADES);
		let backs = null;
		for (const { value: props, known } of screens.propsOf(call, way.start, way.known)) {
			const given = screens.property(props, "Text", known);
			const words = laterText || given.length === 0 ? [{ value: UNKNOWN, known }] : given.filter(({ value }) => value !== "");
			// A button without words draws none.
			if (words.length === 0 || (classOf(call) === "TextButton" && given.length === 0 && !laterText)) {
				this.settle(way);
				continue;
			}
			if (screens.property(props, "RichText", known).some(({ value }) => value !== false)) this.leave(made, RICH);
			const children = screens.childrenOf(props, known);
			const outlines = children.filter((child) => classOf(child.call) === "UIStroke");
			const gradients = children.filter((child) => classOf(child.call) === "UIGradient");
			const colourNodes = screens.source(props, "TextColor3").map(({ node }) => node);
			for (const look of this.looks(props, { outlines, gradients }, known)) {
				if (look.why) {
					this.leave(made, look.why);
					continue;
				}
				backs ??= this.behind(way);
				for (const { behind, known: on, fade } of backs) {
					const answers = screens.both(look.known, on);
					if (!answers || !words.some((said) => screens.both(answers, said.known))) continue;
					this.settle(way);
					if (behind === undefined) {
						this.leave(made, NO_FILL);
						continue;
					}
					const pair = this.judge(look, behind, fade);
					const { size, stroke } = look;
					const note = `${size > 0 ? `${Math.round(size * 10) / 10} px` : "size not known"}, ${
						stroke > 0 ? `${Math.round(stroke * 10) / 10} px outline` : "no outline"
					}`;
					this.note({ kind: "text", ...pair, note }, made, colourNodes);
				}
			}
		}
	}

	settle(way) {
		for (const call of way.hops) this.settled.add(call);
	}

	/** One look of some text on one backdrop, the see-through parts of it blended with what is behind them. */
	judge({ colour, size, stroke, strokeColor, shows, strokeShows }, behind, fade) {
		const isSolid = shows === 1 && (strokeShows === 1 || stroke === 0);
		if (isSolid) return { ...judgeText({ color: fade(colour), size, stroke, strokeColor: fade(strokeColor), behind }), colour: fade(colour) };
		return (behind ?? WORLD)
			.map((back) => {
				const color = over(fade(colour), back, shows);
				const line = over(fade(strokeColor), back, strokeShows);
				// Over the world an outline still has to be there, however bright or dark it is.
				const bare = behind === null && stroke < OUTLINE;
				return { ...judgeText({ color, size, stroke, strokeColor: line, behind: bare ? null : [back] }), colour: color };
			})
			.reduce((worst, next) => (next.ratio < worst.ratio ? next : worst));
	}

	/**
	 * Every way some text can look: { colour, size, stroke, strokeColor, shows, strokeShows, known }, the last two being
	 * how much of the letters and of their outline shows, or { why } for one the code doesn't say.
	 */
	looks(props, { outlines, gradients }, known) {
		const { screens } = this;
		return screens.property(props, "TextColor3", known).flatMap(({ value, known: one }) => {
			const colours = gradients.length > 0 ? this.gradient(gradients, one) : [{ value, known: one }];
			return colours.flatMap(({ value: colour, known: two }) => {
				if (!isColour(colour)) return [{ why: NO_COLOUR }];
				return this.shown(props, "TextTransparency", two).flatMap(({ shows, known: three }) => {
					if (shows === null) return [{ why: FADES }];
					// Hidden altogether.
					if (shows <= 0) return [];
					return this.sizes(props, outlines, three).map((size) => ({ colour, shows, ...size }));
				});
			});
		});
	}

	/** How much a property leaves to be seen: [{ shows, known }], with null for what isn't in the code. */
	shown(props, property, known) {
		const found = this.screens.property(props, property, known);
		if (found.length === 0) return [{ shows: 1, known }];
		return found.map(({ value, known: now }) => ({ shows: typeof value === "number" ? 1 - value : null, known: now }));
	}

	gradient(gradients, known) {
		return gradients.flatMap(({ call, frame, known: when }) => {
			const answers = this.screens.both(known, when);
			if (!answers) return [];
			return this.screens.propsOf(call, frame, answers).flatMap(({ value: props, known: now }) => {
				const [made] = this.screens.source(props, "Color");
				if (made?.node.kind !== "call") return [{ value: UNKNOWN, known: now }];
				return made.node.args.flatMap((arg) => this.screens.called(arg, made.frame, now));
			});
		});
	}

	sizes(props, outlines, known) {
		const { screens } = this;
		const sizes = screens.property(props, "TextSize", known);
		return (sizes.length > 0 ? sizes : [{ value: 0, known }]).flatMap(({ value, known: now }) => {
			const size = typeof value === "number" ? value : 0;
			const strokes = outlines.flatMap(({ call, frame, known: when }) => {
				const answers = screens.both(now, when);
				if (!answers) return [];
				return screens.propsOf(call, frame, answers).flatMap(({ value: outline, known: then }) => {
					const colours = screens.property(outline, "Color", then);
					// Black, unless it says otherwise.
					return (colours.length > 0 ? colours : [{ value: [0, 0, 0], known: then }]).flatMap(({ value: strokeColor, known: next }) => {
						if (!isColour(strokeColor)) return [{ why: NO_OUTLINE }];
						return this.shown(outline, "Transparency", next).flatMap(({ shows: strokeShows, known: last }) => {
							if (strokeShows === null) return [{ why: NO_OUTLINE }];
							// An outline whose thickness isn't known is as good as none, so a doubt never hides a fault.
							const thick = screens.property(outline, "Thickness", last);
							return (thick.length > 0 ? thick : [{ value: 1, known: last }]).map(({ value: stroke, known: end }) => ({
								size,
								stroke: typeof stroke === "number" && strokeShows > 0 ? stroke : 0,
								strokeColor,
								strokeShows,
								known: end,
							}));
						});
					});
				});
			});
			// Labels without an outline have no UIStroke in the way of the `if` that makes it.
			return strokes.length > 0 ? strokes : [{ size, stroke: 0, strokeColor: INK, strokeShows: 1, known: now }];
		});
	}

	// Icons --------------------------------------------------------------------------------------------------------------

	icons() {
		const { screens } = this;
		const script = screens.scripts.get(ICON);
		const holder = script?.calls.find((call) => {
			const props = classOf(call) === "Frame" && screens.propsOf(call, { binds: new Map(), outer: null }, new Map())[0]?.value;
			return props && screens.property(props, "Name", new Map()).some(({ value }) => value === "Icon");
		});
		if (!holder) return;
		const table = (name, from) => {
			const def = from.names.names.get(name);
			return Object.fromEntries(screens.entries({ table: def.value }).map(([key, node]) => [key, node.value]));
		};
		const [aliases, tinted] = [table("ART", screens.scripts.get(ICONS)), table("TINTED", script)];
		const uses = [];
		screens.follow(holder, (way) => {
			const { def } = way.component.params[0];
			const props = screens.values({ kind: "name", name: "props", def, script, line: 0 }, way.start, way.known);
			for (const { value: given, known } of props) if (given?.table) uses.push(...this.iconUses(given, known, way));
		});
		const shapes = [];
		const hasArt = (name) => existsSync(path.join(ICON_ART, `icon_${aliases[name] ?? name}.png`));
		// An icon whose name only the running game knows could be any of them.
		const every = uses.some(({ name }) => name === null) ? everyIcon(screens.scripts.values()) : [];
		const named = uses.flatMap((use) =>
			use.name !== null ? [use] : every.map((name) => ({ ...use, name, says: `${name}, one it could be` })),
		);
		// The same icon is on the same thing over and over, so what is worked out once is kept.
		const kept = new Map();
		const once = (key, make) => {
			if (!kept.has(key)) kept.set(key, make());
			return kept.get(key);
		};
		const has = new Map(named.map(({ name }) => [name, null]));
		for (const name of has.keys()) has.set(name, hasArt(name));
		for (const use of named) {
			const art = aliases[use.name] ?? use.name;
			if (has.get(use.name) && (tinted[art] || use.color === null)) {
				const tint = use.color ?? use.tint ?? WHITE;
				use.look = `art ${art} ${tint}`;
				use.drawn = once(use.look, () => drawArt(art, tint));
			} else shapes.push(use);
		}
		const drawings = readShapes(shapes);
		for (const use of shapes) {
			const outline = Math.max(use.size * drawings.outline, drawings.leastOutline);
			use.look = `shapes ${shapeKey(use)}`;
			use.drawn = { ...once(use.look, () => drawShapes(drawings.icons.get(shapeKey(use)))), outline };
		}
		const doubts = new Map();
		for (const { drawn, look, behind, fade, name, says = name, size, made } of named) {
			// A fade mixes in one colour, so what it does to white and to black says all it does.
			const key = [look, drawn.outline >= OUTLINE, behind?.map(toHex), ...WORLD.map((colour) => toHex(fade(colour)))];
			const faults = once(key.join("|"), () => judgeIcon(drawn, behind, fade));
			// If none of the icons it could be can be seen, which one it is makes no difference: it is a fault.
			if (says !== name && faults.length > 0) {
				const doubt = doubts.get(nameOf(made)) ?? { made, names: new Set(), faults: [] };
				doubts.set(nameOf(made), doubt);
				doubt.faults.push(...faults.map((fault) => ({ ...fault, name, size })));
				if (doubt.names.add(name).size < every.length) continue;
				const { colour, against, ratio, name: which } = doubt.faults.reduce((worst, next) => (next.ratio < worst.ratio ? next : worst));
				this.note({ kind: "icon", name: which, ratio: Math.min(ratio, 2.99), needed: 3, against, colour, note: "whichever icon it is" }, made);
				doubts.delete(nameOf(made));
				continue;
			}
			const at = `${size > 0 ? `${Math.round(size * 10) / 10} px` : "size not known"}`;
			for (const { colour, against, ratio, seen } of faults) {
				const note = `${says}, ${at}, ${Math.round(seen * 100)}% of it seen`;
				this.note({ kind: "icon", name, ratio: Math.min(ratio, 2.99), needed: 3, against, colour, note }, made);
			}
			if (faults.length === 0) this.note({ kind: "icon", name, ratio: 3, needed: 3, note: `${says}, ${at}` }, made);
		}
		for (const { made, names } of doubts.values()) {
			const few = [...names].slice(0, 3).join(" or ");
			const more = names.size > 3 ? `, or ${names.size - 3} others` : "";
			this.leave(made, `which icon it is isn't in the code, and ${few}${more} couldn't be seen there`);
		}
	}

	iconUses(props, known, way) {
		const { screens } = this;
		const uses = [];
		const backs = this.behind(way);
		const { made } = way;
		const optional = (name, when) => {
			const found = screens.property(props, name, when);
			return found.length > 0 ? found : [{ value: null, known: when }];
		};
		for (const { value: name, known: one } of screens.property(props, "name", known)) {
			for (const { value: color, known: two } of optional("color", one)) {
				for (const { value: tint, known: three } of optional("imageColor", two)) {
					for (const { value: size, known: four } of optional("size", three)) {
						// Visible says when it shows at all.
						const shown = screens.shown(props, four);
						if (shown === null) continue;
						for (const { behind, known: five, fade } of backs) {
							if (!screens.both(shown, five)) continue;
							this.settle(way);
							if (behind === undefined) this.leave(made, NO_FILL);
							else if (color === UNKNOWN || tint === UNKNOWN) this.leave(made, NO_COLOUR);
							else {
								const known = typeof name === "string" ? name : null;
								uses.push({ name: known, color, tint, size: typeof size === "number" ? size : 0, behind, fade, made });
							}
						}
					}
				}
			}
		}
		return uses;
	}
}

// Where the icons themselves are listed.
const ICON_LISTS = new Set([ICONS, "src/shared/content/IconAtlas.luau"]);
const ICON_ART = path.join(ROOT, "assets", "source", "icons");

/**
 * The name of every icon that a place could turn out to show, drawn from art or from shapes, and of one there isn't, which
 * is drawn as a stand-in. An icon that the code only ever asks for by name, right where it is drawn, isn't one of them.
 */
function everyIcon(scripts) {
	const art = readdirSync(ICON_ART).flatMap((file) => /^icon_(.+)\.png$/.exec(file)?.[1] ?? []);
	const code = [...scripts]
		.filter(({ file }) => !ICON_LISTS.has(file))
		.map(({ file, lines }) => ({ isClient: file.startsWith("src/client/"), source: lines.join("\n").replace(/--.*/g, "") }));
	const count = (of, pattern) => of.reduce((sum, { source }) => sum + (source.match(pattern)?.length ?? 0), 0);
	const isAsked = (name) => {
		const asked = count(code.filter(({ isClient }) => isClient), new RegExp(`(\\bname = |\\bIcons\\.\\w+\\()"${name}"`, "g"));
		return asked > 0 && asked === count(code, new RegExp(`\\b${name}\\b`, "g"));
	};
	return [...new Set([...art, ...runLune(["--names"])])].filter((name) => !isAsked(name)).concat("an item without art");
}

const shapeKey = ({ name, color }) => `${name} ${color ? toHex(color) : ""}`;

/** The shapes of every icon drawn from them, and how thick their outline is, read by running Icons.luau. */
function readShapes(uses) {
	const icons = [...new Map(uses.map((use) => [shapeKey(use), use])).entries()];
	if (icons.length === 0) return { icons: new Map() };
	const asked = icons.map(([, { name, color }]) => ({ name, color: color ? toHex(color) : undefined }));
	const { icons: drawn, outline, leastOutline } = runLune([], JSON.stringify(asked));
	return { icons: new Map(drawn.map((shapes, index) => [icons[index][0], shapes])), outline, leastOutline };
}

function runLune(args, input = "") {
	const key = Object.keys(process.env).find((name) => name.toUpperCase() === "PATH") ?? "PATH";
	const env = { ...process.env, [key]: [path.join(os.homedir(), ".rokit", "bin"), process.env[key]].join(path.delimiter) };
	const options = { cwd: ROOT, encoding: "utf8", env, input };
	const { status, stdout, stderr, error } = spawnSync("lune", ["run", "scripts/contrast/shapes", ...args], options);
	if (error?.code === "ENOENT") throw new ScriptError("lune isn't installed. Run: rokit install");
	if (status !== 0) throw new ScriptError(`Could not read the icons' shapes: ${stderr || error}`);
	return JSON.parse(stdout);
}

export function describe({ where: at, note, colour, against, ratio, needed, kind }) {
	const on = against === null || against === undefined ? "the 3D world" : toHex(against);
	return `${at}: ${kind === "icon" ? "" : "text, "}${note}: ${toHex(colour)} on ${on} is ${ratio.toFixed(2)} to 1, needs ${needed}`;
}

/** Every pair in the UI, sorted, and every place that couldn't be measured: { file, line, title, why }. */
export function checkContrast(sources = readSources()) {
	const check = new ContrastCheck(sources);
	const pairs = check.run().sort((a, b) => a.where.localeCompare(b.where, "en", { numeric: true }));
	const unread = [...check.unread]
		.map(([call, why]) => ({ file: call.script.file, line: call.line, title: titleOf(call), why: [...why].join("; ") }))
		.sort((a, b) => a.file.localeCompare(b.file, "en") || a.line - b.line);
	return { pairs, unread };
}

/**
 * Sets what couldn't be measured against the list of what is known to be all right without it: { listed, missing, gone },
 * where `missing` isn't on the list and `gone` is on it for nothing. A place that is on the list once excuses one place.
 */
export function compareUnread(unread, list = UNREAD) {
	const left = list.flatMap(({ file, places, why }) => places.map((title) => ({ file, title, reason: why })));
	const listed = [];
	const missing = [];
	for (const place of unread) {
		const at = left.findIndex(({ file, title }) => file === place.file && title === place.title);
		if (at < 0) missing.push(place);
		else listed.push({ ...place, reason: left.splice(at, 1)[0].reason });
	}
	return { listed, missing, gone: left };
}

async function report() {
	const { pairs, unread } = checkContrast();
	const { listed, missing, gone } = compareUnread(unread);
	const failing = pairs.filter((pair) => pair.ratio < pair.needed);
	const faults = failing.filter((pair) => pair.reason === null);
	if (process.argv.includes("--list")) for (const pair of pairs) if (pair.colour) console.log(describe(pair));
	for (const pair of failing.filter(({ reason }) => reason !== null)) console.log(`allowed  ${describe(pair)} (${pair.reason})`);
	const place = ({ file, line, title, why }) => `${file}:${line}: ${title}: ${why}`;
	for (const one of listed) console.log(`not measured  ${place(one)} (${one.reason})`);
	const problems = [];
	const add = (title, lines, advice) => lines.length > 0 && problems.push(`${title}:\n  ${lines.join("\n  ")}\n${advice}`);
	add(
		`${faults.length} hard to see against what is behind them`,
		faults.map(describe),
		"Use a brighter or different colour that Theme.luau already has. If it is meant, say why in a " +
			"`-- contrast:` comment on its line or the line above. See Contrast in docs/design/ux-spec.md.",
	);
	add(
		`${missing.length} that can't be measured from the code and that nobody has looked at`,
		missing.map(place),
		"Write it so that its colours can be read, or look at it in Studio with `node tools/studio/cli.mjs contrast` and add " +
			"it to scripts/contrast/unread.mjs with what makes it all right.",
	);
	add(
		`${gone.length} in scripts/contrast/unread.mjs for nothing`,
		gone.map(({ file, title }) => `${file}: ${title}`),
		"The code can be read there now, or it has changed. Take it off the list.",
	);
	const counted = `${pairs.length} pairs measured; ${unread.length} places the code can't show, ${listed.length} of them on the list`;
	if (problems.length > 0) throw new ScriptError(`${problems.join("\n\n")}\n\n(${counted})`);
	console.log(`UI contrast: everything measured can be seen against what is behind it (${counted}).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(report);
