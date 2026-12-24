// Finds icons and labels nudged by hand off the line they are centred on: an Icon, IconButton, Badge, KeyHint or Label
// whose AnchorPoint is 0.5 on an axis and whose Position on it is the middle plus some pixels, or a scale a little off
// the middle (between 0.4 and 0.6). Such a
// nudge hides a fault somewhere else (art drawn off centre, a font that sits high) and breaks again when the size
// changes. Centre by layout instead. A nudge that is meant, such as art that overhangs on purpose, says why in an
// `-- offset:` comment on its line or the line above.
//
//   node scripts/ui-offsets.mjs            checks src/client/ui
//   node scripts/ui-offsets.mjs --list     also lists the nudges that are allowed, with their reasons

import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { ROOT, ScriptError, main } from "./lib.mjs";

const FOLDER = path.join(ROOT, "src", "client", "ui");
const COMPONENTS = ["Icon", "IconButton", "Badge", "KeyHint", "Label"];
const CALL = new RegExp(`\\b(${COMPONENTS.join("|")})\\(\\{`, "g");
const ALLOWED = /--\s*offset:/;

/** Every Luau file under a folder. */
export function luauFiles(folder) {
	return readdirSync(folder, { withFileTypes: true }).flatMap((entry) => {
		const file = path.join(folder, entry.name);
		if (entry.isDirectory()) return luauFiles(file);
		return entry.name.endsWith(".luau") ? [file] : [];
	});
}

/** Where the bracket or string that opens at `start` closes, skipping strings and comments inside it. */
function closing(text, start) {
	let depth = 0;
	for (let i = start; i < text.length; i++) {
		const char = text[i];
		if (char === "-" && text[i + 1] === "-") {
			i = text.indexOf("\n", i);
			if (i < 0) return text.length;
		} else if (char === '"' || char === "'" || char === "`") {
			for (i++; i < text.length && text[i] !== char; i++) if (text[i] === "\\") i++;
			if (depth === 0) return i;
		} else if ("({[".includes(char)) depth++;
		else if (")}]".includes(char) && --depth === 0) return i;
	}
	return text.length;
}

/** The top-level `Key = value` fields of the table that opens at `start`, each with where its value starts. */
function fields(text, start) {
	const end = closing(text, start);
	const found = [];
	let i = start + 1;
	while (i < end) {
		const match = /^\s*(?:--[^\n]*\n\s*)*([A-Za-z_]\w*)\s*=(?!=)/.exec(text.slice(i, end));
		let next = i;
		// The end of this field: the next comma or semicolon that isn't inside brackets, strings or comments.
		for (; next < end; next++) {
			const char = text[next];
			if (char === "-" && text[next + 1] === "-") next = text.indexOf("\n", next);
			else if ("({[\"'`".includes(char)) next = closing(text, next);
			else if (char === "," || char === ";") break;
			if (next < 0) next = end;
		}
		if (match) found.push({ key: match[1], value: text.slice(i + match[0].length, next).trim(), at: i + match[0].length });
		i = next + 1;
	}
	return found;
}

/** The arguments of each `name(...)` call in `text`, split at top-level commas. */
function calls(text, name) {
	const found = [];
	for (let at = text.indexOf(name); at >= 0; at = text.indexOf(name, at + 1)) {
		const open = at + name.length - 1;
		const close = closing(text, open);
		const args = [];
		let from = open + 1;
		for (let i = from; i < close; i++) {
			if ("({[\"'`".includes(text[i])) i = closing(text, i);
			else if (text[i] === ",") {
				args.push(text.slice(from, i).trim());
				from = i + 1;
			}
		}
		args.push(text.slice(from, close).trim());
		found.push({ args, at });
	}
	return found;
}

const lineOf = (text, index) => text.slice(0, index).split("\n").length;

/** Every nudge in one file: { line, component, axis, offset, reason } with reason set when it's allowed. */
export function findNudges(text) {
	const lines = text.split("\n");
	const nudges = [];
	for (const match of text.matchAll(CALL)) {
		const component = match[1];
		const props = fields(text, match.index + match[0].length - 1);
		const anchor = props.find((field) => field.key === "AnchorPoint");
		const position = props.find((field) => field.key === "Position");
		if (!anchor || !position) continue;
		const anchorArgs = calls(anchor.value, "Vector2.new(")[0]?.args;
		if (!anchorArgs) continue;
		const positions = [
			...calls(position.value, "UDim2.new(").map(({ args, at }) => ({ at, x: [args[0], args[1]], y: [args[2], args[3]] })),
			...calls(position.value, "UDim2.fromScale(").map(({ args, at }) => ({ at, x: [args[0], "0"], y: [args[1], "0"] })),
		];
		const positionLine = lineOf(text, position.at);
		for (const { at, x, y } of positions) {
			for (const [axis, anchorValue, [scale, offset]] of [
				["x", anchorArgs[0], x],
				["y", anchorArgs[1], y],
			]) {
				if (anchorValue !== "0.5" || scale === undefined) continue;
				// Nudged by pixels from the middle, or put a little off the middle by its scale (0.45 for 0.5).
				const byPixels = scale === "0.5" && offset !== "0" && offset !== undefined;
				const byScale = (scale.match(/\d*\.\d+/g) ?? []).map(Number).some((v) => v >= 0.4 && v <= 0.6 && v !== 0.5);
				if (!byPixels && !byScale) continue;
				const line = lineOf(text, position.at + at);
				const near = [line, line - 1, positionLine, positionLine - 1].map((n) => lines[n - 1] ?? "");
				const comment = near.find((source) => ALLOWED.test(source));
				const reason = comment ? comment.slice(comment.search(ALLOWED)).replace(ALLOWED, "").trim() : null;
				nudges.push({ line, component, axis, offset: byPixels ? offset : `scale ${scale}`, reason });
			}
		}
	}
	return nudges;
}

function checkAll() {
	const list = process.argv.includes("--list");
	const faults = [];
	let allowed = 0;
	for (const file of luauFiles(FOLDER).sort()) {
		const relative = path.relative(ROOT, file).replaceAll("\\", "/");
		for (const nudge of findNudges(readFileSync(file, "utf8").replaceAll("\r\n", "\n"))) {
			const where = `${relative}:${nudge.line}: ${nudge.component} centred on ${nudge.axis} but nudged by ${nudge.offset}`;
			if (nudge.reason === null) faults.push(where);
			else {
				allowed++;
				if (list) console.log(`allowed  ${where} (${nudge.reason})`);
			}
		}
	}
	if (faults.length > 0) {
		throw new ScriptError(
			`${faults.length} icon or label nudged by hand off the line it is centred on:\n  ${faults.join("\n  ")}\n` +
				"Centre it by layout instead: a UIListLayout with centre alignment, or a centre anchor with no offset. " +
				"If it is off centre because of its art or its font, fix that at the source (see docs/design/ux-spec.md). " +
				"If the nudge is meant, such as art that overhangs on purpose, say why in an `-- offset:` comment on " +
				"its line or the line above.",
		);
	}
	console.log(`UI offsets: no icon or label nudged off its centre line (${allowed} allowed with a reason).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(checkAll);
