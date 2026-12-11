// Puts screenshots and clips in a pull request's Preview section.
//
//   node scripts/pr-evidence.mjs <pr-number> <file> [--caption "..."] [<file> [--caption "..."]]... [--table]
//
// A caption describes the file before it, or the whole section when it comes before every file. --table shows the files
// side by side, with the captions as headings. Running it again replaces what the last run put there.
//
// The files go in a commit at refs/pr-evidence/pulls/<number>, so they never show up in a branch or a clone. The links
// name that commit, so they keep working after the pull request merges. Images and GIFs show inline. GitHub only plays
// a video that was dragged into the description in a browser, so a video becomes a link.

import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, statSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { ROOT, ScriptError, main } from "./lib.mjs";

const BLOCK = /<!-- pr-evidence:start sha=[0-9a-f]{40} -->[\s\S]*?<!-- pr-evidence:end -->/;
const IMAGES = new Set([".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg"]);
const MAX_BYTES = 100 * 1024 * 1024; // GitHub refuses a push with a larger file.

function capture(command, args, { input, env } = {}) {
	const result = spawnSync(command, args, {
		cwd: ROOT,
		input,
		encoding: "utf8",
		env: env ? { ...process.env, ...env } : process.env,
	});
	if (result.error) throw new ScriptError(`Could not run ${command}: ${result.error.message}`);
	if (result.status !== 0) throw new ScriptError(`${command} ${args[0]} failed: ${result.stderr.trim()}`);
	return result.stdout.trim();
}

const git = (args, options) => capture("git", args, options);
const gh = (args, options) => capture("gh", args, options);

function parse(argv) {
	const [number, ...rest] = argv;
	const files = [];
	let intro = null;
	let table = false;
	for (let i = 0; i < rest.length; i++) {
		if (rest[i] === "--table") table = true;
		else if (rest[i] === "--caption") {
			const caption = rest[++i];
			if (caption === undefined) throw new ScriptError("--caption needs some text.");
			if (files.length > 0) files.at(-1).caption = caption;
			else intro = caption;
		} else if (rest[i].startsWith("--")) throw new ScriptError(`Unknown option ${rest[i]}.`);
		else files.push({ path: path.resolve(rest[i]), name: path.basename(rest[i]), caption: null });
	}
	if (!/^\d+$/.test(number ?? "") || files.length === 0) {
		throw new ScriptError('usage: node scripts/pr-evidence.mjs <pr-number> <file> [--caption "..."]... [--table]');
	}
	for (const file of files) {
		if (!existsSync(file.path)) throw new ScriptError(`${file.path} does not exist.`);
		if (statSync(file.path).size > MAX_BYTES) throw new ScriptError(`${file.name} is over 100 MB.`);
		if (files.some((other) => other !== file && other.name === file.name)) {
			throw new ScriptError(`Two files are called ${file.name}. Rename one.`);
		}
	}
	return { number, files, intro, table };
}

/** Commits the files to the pull request's evidence ref, and returns the commit. */
function upload(number, files) {
	const ref = `refs/pr-evidence/pulls/${number}`;
	const parent = git(["ls-remote", "origin", ref]).split("\t")[0] || null;
	const dir = mkdtempSync(path.join(os.tmpdir(), "pr-evidence-"));
	const env = { GIT_INDEX_FILE: path.join(dir, "index") };
	try {
		const entries = files.map((file) => {
			// --no-filters stores the exact bytes, without line-ending conversion.
			const sha = git(["hash-object", "-w", "--no-filters", "--", file.path]);
			return `100644 ${sha}\t${file.name}\n`;
		});
		git(["update-index", "--add", "--index-info"], { env, input: entries.join("") });
		const tree = git(["write-tree"], { env });
		if (parent) {
			git(["fetch", "--no-tags", "--quiet", "origin", ref]);
			if (git(["rev-parse", `${parent}^{tree}`]) === tree) return parent;
		}
		const commit = git(["commit-tree", tree, "-m", `PR evidence for #${number}`, ...(parent ? ["-p", parent] : [])]);
		git(["push", "--quiet", "origin", `${commit}:${ref}`]);
		return commit;
	} finally {
		rmSync(dir, { recursive: true, force: true });
	}
}

function render(repo, sha, { files, intro, table }) {
	// raw.githubusercontent.com needs a token in a private repo. This form uses the viewer's own GitHub sign-in.
	const url = (file) => `https://github.com/${repo}/blob/${sha}/${encodeURIComponent(file.name)}?raw=true`;
	const embed = (file) => {
		const text = (file.caption ?? file.name).replace(/[[\]]/g, "\\$&").replaceAll("\n", " ");
		return IMAGES.has(path.extname(file.name).toLowerCase()) ? `![${text}](${url(file)})` : `[${text}](${url(file)})`;
	};
	const cell = (text) => text.replaceAll("|", "\\|").replaceAll("\n", " ");
	const isImage = (file) => embed(file).startsWith("!");
	const body = table
		? [files.map((file) => cell(file.caption ?? file.name)), files.map(() => "---"), files.map((file) => cell(embed(file)))]
				.map((row) => `| ${row.join(" | ")} |`)
				.join("\n")
		: files.map((file) => (file.caption && isImage(file) ? `${file.caption}\n\n` : "") + embed(file)).join("\n\n");
	return [
		`<!-- pr-evidence:start sha=${sha} -->`,
		...(intro ? [intro, ""] : []),
		body,
		"",
		`<sub>[All evidence files](https://github.com/${repo}/tree/${sha})</sub>`,
		"<!-- pr-evidence:end -->",
	].join("\n");
}

function insert(body, block) {
	if (BLOCK.test(body)) return body.replace(BLOCK, () => block);
	const heading = /^## Preview[ \t]*$/m;
	if (heading.test(body)) return body.replace(heading, () => `## Preview\n\n${block}`);
	const testing = /^## Testing[ \t]*$/m;
	if (testing.test(body)) return body.replace(testing, () => `## Preview\n\n${block}\n\n## Testing`);
	return `${body.trimEnd()}\n\n## Preview\n\n${block}\n`.trimStart();
}

await main(() => {
	const options = parse(process.argv.slice(2));
	const repo = gh(["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"]);
	const pull = `repos/${repo}/pulls/${options.number}`;
	const { body, html_url } = JSON.parse(gh(["api", pull]));
	const sha = upload(options.number, options.files);
	const updated = insert((body ?? "").replaceAll("\r\n", "\n"), render(repo, sha, options));
	gh(["api", "--method", "PATCH", pull, "--input", "-"], { input: JSON.stringify({ body: updated }) });
	console.log(`Updated the Preview of ${html_url} from ${sha.slice(0, 10)}.`);
});
