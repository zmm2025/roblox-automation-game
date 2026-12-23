// Finds lists that scroll made any way but with ScrollBox (src/client/ui/components/ScrollBox.luau). A ScrollingFrame
// clips what is in it, and an outline draws outside its frame, so a row flush with the edge of a bare one has its
// outline cut off. ScrollBox leaves the room. A bare one that is meant says why in a `-- clip:` comment on its line or
// the line above.
//
//   node scripts/ui-clips.mjs            checks src
//   node scripts/ui-clips.mjs --list     also lists the ones that are allowed, with their reasons

import { readFileSync } from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { ROOT, ScriptError, main } from "./lib.mjs";
import { luauFiles } from "./ui-offsets.mjs";

const FOLDER = path.join(ROOT, "src");
const SCROLL_BOX = "src/client/ui/components/ScrollBox.luau";
// The name in any kind of Luau string. One put together from parts, and a copy made with Clone, get past it.
const CLASS = /(["'`])ScrollingFrame\1|\[(=*)\[ScrollingFrame\]\2\]/g;
// The class's name is also used to ask what something is, which makes nothing.
const ASKS = /(?:\b(?:IsA|FindFirst\w*|QueryDescendants)\s*\(?|[=~]=)\s*$/;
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

/** Every ScrollingFrame one file makes: { line, reason }, with reason set when it's allowed. */
export function findBareScrollers(text) {
	const lines = text.split("\n");
	const found = [];
	for (const [index, line] of lines.entries()) {
		const code = line.slice(0, commentAt(line));
		for (const match of code.matchAll(CLASS)) {
			if (ASKS.test(code.slice(0, match.index))) continue;
			const comment = [line, lines[index - 1] ?? ""].find((source) => ALLOWED.test(source));
			const reason = comment ? comment.slice(comment.search(ALLOWED)).replace(ALLOWED, "").trim() : null;
			// An empty reason is no reason.
			found.push({ line: index + 1, reason: reason || null });
		}
	}
	return found;
}

function checkAll() {
	const list = process.argv.includes("--list");
	const faults = [];
	let allowed = 0;
	for (const file of luauFiles(FOLDER).sort()) {
		const relative = path.relative(ROOT, file).replaceAll("\\", "/");
		if (relative === SCROLL_BOX) continue;
		for (const { line, reason } of findBareScrollers(readFileSync(file, "utf8").replaceAll("\r\n", "\n"))) {
			const where = `${relative}:${line}: a bare ScrollingFrame`;
			if (reason === null) faults.push(where);
			else {
				allowed++;
				if (list) console.log(`allowed  ${where} (${reason})`);
			}
		}
	}
	if (faults.length > 0) {
		throw new ScriptError(
			`${faults.length} list${faults.length === 1 ? "" : "s"} that scroll${faults.length === 1 ? "s" : ""} made without ScrollBox:\n  ${faults.join("\n  ")}\n` +
				"A ScrollingFrame cuts off the outline of a row at its edge. Make it with ScrollBox.View " +
				`(${SCROLL_BOX}), which leaves the room. If a bare one is meant, say why in a \`-- clip:\` comment on its ` +
				"line or the line above.",
		);
	}
	console.log(`UI clips: every list that scrolls is made with ScrollBox (${allowed} allowed with a reason).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main(checkAll);
