// Checks the Markdown docs: every relative link goes to a file that exists (and to a heading in it, when it names one),
// and every repo path written in backticks, such as `src/shared/content/Quests.luau`, exists.
// Run: node scripts/docs.mjs

import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";

import { ROOT, ScriptError, main } from "./lib.mjs";

/** Folders that hold no docs of ours. */
const SKIP = new Set([".git", "build", "node_modules", "Packages", "ServerPackages", "DevPackages"]);

/** The top folders a path in backticks may start with. */
const TOPS = ["src/", "scripts/", "tools/", "tests/", "assets/", "docs/"];

/** Every .md file in the repo, relative to its root. */
function markdownFiles(dir = ROOT, found = []) {
	for (const name of readdirSync(dir)) {
		if (SKIP.has(name)) continue;
		const full = path.join(dir, name);
		if (statSync(full).isDirectory()) markdownFiles(full, found);
		else if (name.endsWith(".md")) found.push(full);
	}
	return found;
}

/** The anchor GitHub gives a heading. */
export function slug(heading) {
	return heading
		.trim()
		.toLowerCase()
		.replace(/[^\p{L}\p{N} _-]/gu, "")
		.replaceAll(" ", "-");
}

/** The anchors of a Markdown file's headings, with GitHub's -1, -2 for repeats. */
function anchors(file) {
	const seen = new Map();
	const result = new Set();
	let fenced = false;
	for (const line of readFileSync(file, "utf8").split(/\r?\n/)) {
		if (line.startsWith("```")) fenced = !fenced;
		const match = !fenced && /^#{1,6}\s+(.*)$/.exec(line);
		if (!match) continue;
		const base = slug(match[1].replaceAll("`", ""));
		const count = seen.get(base) ?? 0;
		seen.set(base, count + 1);
		result.add(count === 0 ? base : `${base}-${count}`);
	}
	return result;
}

/** Whether a repo path is there: a file, a folder, a Luau module named without its extension, or something git ignores
 * on purpose, such as a folder of renders. */
function present(relative) {
	const full = path.join(ROOT, relative);
	if (existsSync(full) || existsSync(`${full}.luau`)) return true;
	return spawnSync("git", ["check-ignore", "-q", "--no-index", relative], { cwd: ROOT }).status === 0;
}

/** What is wrong in one file, as lines to print. */
function problems(file) {
	const found = [];
	const where = path.relative(ROOT, file).replaceAll("\\", "/");
	const text = readFileSync(file, "utf8").replace(/```[\s\S]*?```/g, "");
	for (const [, target] of text.matchAll(/\]\(([^)\s]+)\)/g)) {
		if (/^[a-z]+:/i.test(target)) continue;
		const [link, anchor] = target.split("#");
		const resolved = link === "" ? file : path.resolve(path.dirname(file), decodeURIComponent(link));
		if (!existsSync(resolved)) {
			found.push(`${where}: the link to ${target} goes nowhere`);
		} else if (anchor && resolved.endsWith(".md") && !anchors(resolved).has(anchor)) {
			found.push(`${where}: ${target} names no heading in that file`);
		}
	}
	// A path alone, or the script of a command such as `node scripts/build.mjs --show`.
	const quotes = [...text.matchAll(/`([^`\s]+)`/g), ...text.matchAll(/`node ([^`\s]+)[^`]*`/g)];
	for (const [, quoted] of quotes) {
		if (!TOPS.some((top) => quoted.startsWith(top))) continue;
		// A pattern, a placeholder or a folder to make, not a path to check.
		if (/[*<>{}]/.test(quoted)) continue;
		const plain = quoted.replace(/[.,:;]$/, "").replace(/:\d+$/, "");
		if (!present(plain)) found.push(`${where}: \`${plain}\` does not exist`);
	}
	return found;
}

await main(async () => {
	const found = markdownFiles().flatMap(problems);
	for (const line of found) console.error(line);
	if (found.length > 0) throw new ScriptError(`${found.length} broken links or paths in the docs.`);
	console.log("Every link and path in the docs resolves.");
});
