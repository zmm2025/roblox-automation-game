// Finds everything in the interface that clips what is in it: a list that scrolls (ScrollingFrame), a CanvasGroup, and
// anything with ClipsDescendants on. An outline draws outside its frame, so one on something flush with the edge of any
// of these is cut off. A list is made with ScrollBox (src/client/ui/components/ScrollBox.luau), which leaves the room.
// Anything else that clips says why nothing in it is cut off, in a `-- clip:` comment on its line or the line above.
//
//   node scripts/ui-clips.mjs            checks src
//   node scripts/ui-clips.mjs --list     also lists the ones that are allowed, with their reasons

import { readFileSync } from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { ROOT, ScriptError, main } from "./lib.mjs";
import { luauFiles } from "./ui-offsets.mjs";

const FOLDER = path.join(ROOT, "src");
// The names of the classes that clip, in any kind of Luau string. One put together from parts, and a copy made with
// Clone, get past it.
const CLASS = /(["'`])(ScrollingFrame|CanvasGroup)\1|\[(=*)\[(ScrollingFrame|CanvasGroup)\]\3\]/g;
// The class's name is also used to ask what something is, which makes nothing.
const ASKS = /(?:\b(?:IsA|FindFirst\w*|QueryDescendants)\s*\(?|[=~]=)\s*$/;
// ClipsDescendants given anything but a plain `false`, as in `gui.ClipsDescendants = true`, `ClipsDescendants = long` and
// `["ClipsDescendants"] = true`. Reading it, or comparing it, is neither.
const CLIPS = /\bClipsDescendants\b(?:["'`]\s*\])?\s*=(?!=)(?!\s*false\s*(?:[,;})]|$))/g;
const ALLOWED = /--\s*clip:/;

/** Where a comment starts on a line, outside strings, or the line's length. */
function commentAt(line) {
	let quote = null;
	for (let i = 0; i < line.length; i++) {
		if (quote !== null) {
			if (line[i] === "\\") i++;
			else if (line[i] === quote) quote = null;
		} else if ("\"'`".includes(line[i])) quote = line[i];
		else if (line.startsWith("--", i)) return i;
	}
	return line.length;
}

/** Everything one file makes that clips: { line, what, reason }, with reason set when it's allowed. */
export function findClips(text) {
	const lines = text.split("\n");
	const found = [];
	for (const [index, line] of lines.entries()) {
		const code = line.slice(0, commentAt(line));
		const made = [...code.matchAll(CLASS)]
			.filter((match) => !ASKS.test(code.slice(0, match.index)))
			.map((match) => match[2] ?? match[4]);
		if (code.search(CLIPS) >= 0) made.push("ClipsDescendants");
		if (made.length === 0) continue;
		const comment = [line, lines[index - 1] ?? ""].find((source) => ALLOWED.test(source));
		const reason = comment ? comment.slice(comment.search(ALLOWED)).replace(ALLOWED, "").trim() : null;
		// An empty reason is no reason.
		for (const what of made) found.push({ line: index + 1, what, reason: reason || null });
	}
	return found;
}

function checkAll() {
	const list = process.argv.includes("--list");
	const faults = [];
	let allowed = 0;
	for (const file of luauFiles(FOLDER).sort()) {
		const relative = path.relative(ROOT, file).replaceAll("\\", "/");
		for (const { line, what, reason } of findClips(readFileSync(file, "utf8").replaceAll("\r\n", "\n"))) {
			const where = `${relative}:${line}: ${what}`;
			if (reason === null) faults.push(where);
			else {
				allowed++;
				if (list) console.log(`allowed  ${where} (${reason})`);
			}
		}
	}
	if (faults.length > 0) {
		throw new ScriptError(
			`${faults.length} place${faults.length === 1 ? " clips what is in it" : "s clip what is in them"}, with no reason given:\n  ${faults.join("\n  ")}\n` +
				"What clips cuts off the outline of anything at its edge. Make a list that scrolls with ScrollBox.View " +
				"(src/client/ui/components/ScrollBox.luau), which leaves the room. For anything else, leave at least the " +
				"outline's thickness inside its edges, and say why nothing in it is cut off in a `-- clip:` comment on its " +
				"line or the line above.",
		);
	}
	console.log(`UI clips: nothing clips without a reason (${allowed} with one).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(checkAll);
