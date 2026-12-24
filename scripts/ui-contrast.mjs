// Finds text and icons of the UI that are hard to see against what is behind them, without Studio. For every label and
// icon in src/client it works out, from the code, each colour it can have and each fill it can be on (see
// contrast/screens.mjs), and measures the WCAG contrast between them: see contrast/colour.mjs for the ratios and
// contrast/icons.mjs for how an icon is judged. The colours are the ones in the code, so a new colour, a new fill or a
// component used on another panel is checked without a list to keep up to date.
//
// A pair that is meant, such as a dark shape shown for a moment before its picture fills in, says why in a
// `-- contrast:` comment on the line that makes the label or icon, the line of its colour, or the line above either.
//
//   node scripts/ui-contrast.mjs            checks src/client
//   node scripts/ui-contrast.mjs --list     also lists every pair it measured, and what it couldn't work out

import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { contrast, INK, judgeText, over, toHex } from "./contrast/colour.mjs";
import { drawArt, drawShapes, judgeIcon } from "./contrast/icons.mjs";
import { Screens, UNKNOWN, classOf, isColour, readSources } from "./contrast/screens.mjs";
import { ROOT, ScriptError, main } from "./lib.mjs";

const ALLOWED = /--\s*contrast:\s*(.+)/;
const ICON = "src/client/ui/components/Icon.luau";
const COMPONENTS = "src/client/ui/components/";
const WHITE = [1, 1, 1];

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

export class ContrastCheck {
	constructor(sources) {
		this.screens = new Screens(sources);
		this.pairs = new Map();
		// Labels and icons with a colour, a fill or a name the code alone doesn't say, by where they are made.
		this.unsure = new Set();
		this.reached = new Set();
	}

	/** Every pair in the UI: { kind, where, reason, ratio, needed, colour, against, note }. */
	run() {
		for (const script of this.screens.scripts.values()) {
			// An icon's own letters are judged with the icon.
			if (!script.file.startsWith("src/client/") || script.file === ICON) continue;
			for (const call of script.calls) {
				const name = classOf(call);
				if (name === "TextLabel" || name === "TextButton") this.screens.follow(call, (way) => this.text(call, way));
			}
		}
		this.icons();
		return [...this.pairs.values()];
	}

	// The worst pair of each kind at each place, so that one fault is one line.
	note(pair, made, extra = []) {
		const call = nameOf(made);
		this.reached.add(where(call));
		const reason = reasonAt([...made, ...extra]);
		const key = `${pair.kind}|${where(call)}|${pair.name ?? ""}|${pair.colour && toHex(pair.colour)}`;
		const before = this.pairs.get(key);
		const fails = (one) => one.ratio / one.needed;
		if (!before || fails(pair) < fails(before)) this.pairs.set(key, { ...pair, where: where(call), reason });
	}

	/** What is behind something, for every way it can be: [{ behind, known, fade }]. */
	behind(way) {
		const { screens } = this;
		const { known } = way;
		const fades = screens.fades(way.holders, known);
		const plain = screens.backdrops(way.holders, known).map((back) => ({ ...back, fade: (colour) => colour }));
		return plain.flatMap((back) => {
			const faded = fades.flatMap(({ outside, alpha, known: when }) => {
				const answers = screens.both(back.known, when);
				if (!answers || !back.behind) return [];
				// A group that is see-through as one piece lets what is behind it into the text and its fill alike.
				return screens
					.backdrops(outside, answers)
					.filter((out) => out.behind)
					.map((out) => {
						const fade = (colour) => over(colour, out.behind[0], alpha);
						return { behind: back.behind.map(fade), known: out.known, fade };
					});
			});
			return [back, ...faded];
		});
	}

	text(call, way) {
		const { screens } = this;
		const frame = way.start;
		let backs = null;
		for (const { value: props, known } of screens.propsOf(call, frame, way.known)) {
			const words = screens.property(props, "Text", known).filter(({ value }) => value !== "");
			if (words.length === 0) continue;
			const outlines = screens.childrenOf(props, known).filter((child) => classOf(child.call) === "UIStroke");
			const gradients = screens.childrenOf(props, known).filter((child) => classOf(child.call) === "UIGradient");
			const colourNodes = screens.source(props, "TextColor3").map(({ node }) => node);
			for (const { value: colour, known: one } of screens.property(props, "TextColor3", known)) {
				const colours = gradients.length > 0 ? this.gradient(gradients, one) : [{ value: colour, known: one }];
				for (const { value: seen, known: two } of colours) {
					if (!isColour(seen)) {
						this.unsure.add(where(nameOf(way.made)));
						continue;
					}
					for (const { size, stroke, strokeColor, known: three } of this.sizes(props, outlines, two)) {
						backs ??= this.behind(way);
						for (const { behind, known: four, fade } of backs) {
							const answers = screens.both(three, four);
							if (!answers || !words.some((said) => screens.both(answers, said.known))) continue;
							if (behind === undefined) {
								this.unsure.add(where(nameOf(way.made)));
								continue;
							}
							const judged = judgeText({ color: fade(seen), size, stroke, strokeColor: fade(strokeColor), behind });
							const against =
								judged.against === "outline"
									? fade(strokeColor)
									: behind && behind.reduce((a, b) => (contrast(fade(seen), a) <= contrast(fade(seen), b) ? a : b));
							const note = `${size > 0 ? `${Math.round(size * 10) / 10} px` : "size not known"}, ${
								stroke > 0 ? `${Math.round(stroke * 10) / 10} px outline` : "no outline"
							}`;
							this.note({ kind: "text", ...judged, colour: fade(seen), against, note }, way.made, colourNodes);
						}
					}
				}
			}
		}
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
					const thick = screens.property(outline, "Thickness", then);
					const colours = screens.property(outline, "Color", then).filter(({ value: colour }) => isColour(colour));
					const strokeColor = colours[0]?.value ?? INK;
					return thick.map(({ value: stroke, known: last }) => ({
						size,
						stroke: typeof stroke === "number" ? stroke : 0,
						strokeColor,
						known: last,
					}));
				});
			});
			// Labels without an outline have no UIStroke in the way of the `if` that makes it.
			return strokes.length > 0 ? strokes : [{ size, stroke: 0, strokeColor: INK, known: now }];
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
		const table = (name) => {
			const def = script.names.names.get(name);
			return Object.fromEntries(screens.entries({ table: def.value }).map(([key, node]) => [key, node.value]));
		};
		const [aliases, tinted] = [table("ART"), table("TINTED")];
		const uses = [];
		screens.follow(holder, (way) => {
			const { def } = way.component.params[0];
			const props = screens.values({ kind: "name", name: "props", def, script, line: 0 }, way.start, way.known);
			for (const { value: given, known } of props) if (given?.table) uses.push(...this.iconUses(given, known, way));
		});
		const shapes = [];
		for (const use of uses) {
			const art = aliases[use.name] ?? use.name;
			const has = existsSync(path.join(ROOT, "assets", "source", "icons", `icon_${art}.png`));
			if (has && (tinted[art] || use.color === null)) use.drawn = drawArt(art, use.color ?? use.tint ?? WHITE);
			else shapes.push(use);
		}
		const drawings = readShapes(shapes);
		for (const use of shapes) {
			const outline = Math.max(use.size * drawings.outline, drawings.leastOutline);
			use.drawn = drawShapes(drawings.icons.get(shapeKey(use)), outline);
		}
		for (const { drawn, behind, fade, name, says = name, size, made } of uses) {
			const faults = judgeIcon(drawn, behind, fade);
			const at = `${size > 0 ? `${Math.round(size * 10) / 10} px` : "size not known"}`;
			for (const { colour, against, ratio, seen } of faults) {
				const note = `${says}, ${at}, ${Math.round(seen * 100)}% of it seen`;
				this.note({ kind: "icon", name, ratio: Math.min(ratio, 2.99), needed: 3, against, colour, note }, made);
			}
			if (faults.length === 0) this.note({ kind: "icon", name, ratio: 3, needed: 3, note: `${says}, ${at}` }, made);
		}
	}

	iconUses(props, known, way) {
		const { screens } = this;
		const uses = [];
		const backs = this.behind(way);
		const unsure = () => this.unsure.add(where(nameOf(way.made)));
		const optional = (name, when) => {
			const found = screens.property(props, name, when);
			return found.length > 0 ? found : [{ value: null, known: when }];
		};
		for (const { value: name, known: one } of screens.property(props, "name", known)) {
			for (const { value: color, known: two } of optional("color", one)) {
				for (const { value: tint, known: three } of optional("imageColor", two)) {
					for (const { value: size, known: four } of optional("size", three)) {
						// Visible says when it shows at all.
						const shown = screens.source(props, "Visible").reduce((when, { node }) => shownWhen(screens, when, node), four);
						if (shown === null) continue;
						for (const { behind, known: five, fade } of backs) {
							if (!screens.both(shown, five)) continue;
							if (behind === undefined || color === UNKNOWN || tint === UNKNOWN) unsure();
							else if (typeof name === "string") {
								uses.push({ name, color, tint, size: typeof size === "number" ? size : 0, behind, fade, made: way.made });
							} else {
								unsure();
								// Some item or machine: its art has an outline of its own, but its tint can drown it.
								if (tint) uses.push({ name: "coin", says: "an item", color, tint, size: 0, behind, fade, made: way.made });
							}
						}
					}
				}
			}
		}
		return uses;
	}
}

// What has to be so for `Visible = node` to be true.
function shownWhen(screens, known, node) {
	const only = node.kind === "function" && node.body.length === 1 && node.body[0].kind === "return" ? node.body[0].values[0] : null;
	if (only) return screens.assume(known, only, true);
	if (node.kind !== "name") return known;
	return screens.assume(known, { kind: "call", callee: node, args: [], script: node.script, line: node.line }, true);
}

const shapeKey = ({ name, color }) => `${name} ${color ? toHex(color) : ""}`;

/** The shapes of every icon drawn from them, and how thick their outline is, read by running Icons.luau. */
function readShapes(uses) {
	const icons = [...new Map(uses.map((use) => [shapeKey(use), use])).entries()];
	if (icons.length === 0) return { icons: new Map() };
	const asked = icons.map(([, { name, color }]) => ({ name, color: color ? toHex(color) : undefined }));
	const key = Object.keys(process.env).find((name) => name.toUpperCase() === "PATH") ?? "PATH";
	const env = { ...process.env, [key]: [path.join(os.homedir(), ".rokit", "bin"), process.env[key]].join(path.delimiter) };
	const args = ["run", "scripts/contrast/shapes", JSON.stringify(asked)];
	const { status, stdout, stderr, error } = spawnSync("lune", args, { cwd: ROOT, encoding: "utf8", env });
	if (error?.code === "ENOENT") throw new ScriptError("lune isn't installed. Run: rokit install");
	if (status !== 0) throw new ScriptError(`Could not read the icons' shapes: ${stderr || error}`);
	const { icons: drawn, outline, leastOutline } = JSON.parse(stdout);
	return { icons: new Map(drawn.map((shapes, index) => [icons[index][0], shapes])), outline, leastOutline };
}

export function describe({ where: at, note, colour, against, ratio, needed, kind }) {
	const on = against === null || against === undefined ? "the 3D world" : toHex(against);
	return `${at}: ${kind === "icon" ? "" : "text, "}${note}: ${toHex(colour)} on ${on} is ${ratio.toFixed(2)} to 1, needs ${needed}`;
}

/** Every pair in the UI, sorted, and what couldn't be worked out. */
export function checkContrast(sources = readSources()) {
	const check = new ContrastCheck(sources);
	const pairs = check.run().sort((a, b) => a.where.localeCompare(b.where, "en", { numeric: true }));
	return { pairs, unsure: [...check.unsure].sort() };
}

async function report() {
	const { pairs, unsure } = checkContrast();
	const failing = pairs.filter((pair) => pair.ratio < pair.needed);
	const faults = failing.filter((pair) => pair.reason === null);
	if (process.argv.includes("--list")) {
		for (const pair of pairs) if (pair.colour) console.log(describe(pair));
		for (const place of unsure) console.log(`not worked out: ${place}`);
	}
	for (const pair of failing.filter(({ reason }) => reason !== null)) console.log(`allowed  ${describe(pair)} (${pair.reason})`);
	const counted = `${pairs.length} pairs measured, ${unsure.length} places left to \`contrast\` in Studio`;
	if (faults.length > 0) {
		throw new ScriptError(
			`${faults.length} hard to see against what is behind them (${counted}):\n  ${faults.map(describe).join("\n  ")}\n` +
				"Use a brighter or different colour that Theme.luau already has. If it is meant, say why in a " +
				"`-- contrast:` comment on its line or the line above. See Contrast in docs/design/ux-spec.md.",
		);
	}
	console.log(`UI contrast: everything can be seen against what is behind it (${counted}).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(report);
