// Git's pre-push hook. A push to a pull request that is ready for review runs CI, so format, lint and types are checked
// here first, and the push is stopped if one fails. Drafts, and branches without a pull request, push freely.
//
//   node scripts/pre-push.mjs install
//
// puts it in the hooks folder that every worktree of this clone shares, as a copy, so it also runs on branches that
// don't have this file yet. Run it again when this file changes.

import { execFileSync, spawnSync } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const STEPS = ["format", "lint", "types"];
const BRANCH = "refs/heads/";
const NONE = /^0+$/;
/** What the steps read. A change to one of these that isn't committed would make them check something else. */
const CHECKED = ["src", "tests", "tools", "scripts", ":(glob)*"];

/** The branches a push updates, from the lines git gives the hook: local ref, local commit, remote ref, remote commit. */
export function pushedBranches(input) {
	return input
		.split("\n")
		.map((line) => line.trim().split(/\s+/))
		.filter(([, commit, ref]) => ref?.startsWith(BRANCH) && !NONE.test(commit))
		.map(([, commit, ref]) => ({ name: ref.slice(BRANCH.length), commit }));
}

/**
 * Why a push must be stopped, or null. `pulls(branch)` gives a branch's open pull requests as { number, isDraft }, or
 * null when GitHub can't be asked; the checks then run, as the pull request may be ready.
 */
export function whyStopped(branches, { pulls, head, uncommitted, check, say = () => {} }) {
	let passed = false;
	for (const { name, commit } of branches) {
		const open = pulls(name);
		const ready = open?.find((pull) => !pull.isDraft);
		if (open && !ready) continue;
		const what = ready ? `Pull request ${ready.number} is ready for review` : `GitHub didn't say if ${name} is a draft`;
		say(`${what}, so ${STEPS.join(", ")} are checked before the push.`);
		const toDraft = ready ? ` Or make it a draft while you work on it: gh pr ready ${ready.number} --undo` : "";
		if (commit !== head()) return `Check out ${name} first: the checks read the files in this folder.${toDraft}`;
		const files = uncommitted();
		if (files) return `Commit these first, or the checks read files that aren't in the push:\n${files}\n${toDraft.trim()}`;
		if (!passed && !check()) return `Fix what failed above, commit it and push again.${toDraft}`;
		passed = true;
	}
	return null;
}

/** Git sets GIT_DIR and the like for a hook, which would lead the git commands inside the checks astray. */
function cleanEnv() {
	return Object.fromEntries(Object.entries(process.env).filter(([name]) => !/^GIT_(DIR|INDEX_FILE|WORK_TREE|PREFIX)$/.test(name)));
}

function hook() {
	const env = cleanEnv();
	const root = execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8" }).trim();
	const git = (...args) => execFileSync("git", args, { cwd: root, env, encoding: "utf8" }).trimEnd();
	const reason = whyStopped(pushedBranches(readFileSync(0, "utf8")), {
		pulls: (branch) => {
			const args = ["pr", "list", "--head", branch, "--state", "open", "--json", "number,isDraft"];
			const result = spawnSync("gh", args, { cwd: root, env, encoding: "utf8", timeout: 20_000 });
			try {
				return result.status === 0 ? JSON.parse(result.stdout) : null;
			} catch {
				return null;
			}
		},
		head: () => git("rev-parse", "HEAD"),
		uncommitted: () => git("status", "--porcelain", "--", ...CHECKED),
		check: () => spawnSync(process.execPath, ["scripts/check.mjs", ...STEPS], { cwd: root, env, stdio: "inherit" }).status === 0,
		say: (text) => console.error(`pre-push: ${text}`),
	});
	if (reason === null) return;
	console.error(`\npre-push: not pushed. ${reason}`);
	process.exitCode = 1;
}

const MARK = "scripts/pre-push.mjs";

function install() {
	const folder = path.resolve(execFileSync("git", ["rev-parse", "--git-path", "hooks"], { encoding: "utf8" }).trim());
	const file = path.join(folder, "pre-push");
	if (existsSync(file) && !readFileSync(file, "utf8").includes(MARK)) {
		console.error(`error: ${file} is another hook. Move it away first.`);
		process.exitCode = 1;
		return;
	}
	mkdirSync(folder, { recursive: true });
	copyFileSync(fileURLToPath(import.meta.url), path.join(folder, "pre-push.mjs"));
	writeFileSync(file, `#!/bin/sh\n# Put here by ${MARK}\nexec node "$(dirname "$0")/pre-push.mjs"\n`);
	chmodSync(file, 0o755);
	console.log(`Installed ${file}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
	if (process.argv[2] === "install") install();
	else hook();
}
