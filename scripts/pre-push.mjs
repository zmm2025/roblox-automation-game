// Git's pre-push hook. A push to a pull request that is ready for review runs CI, so format, lint and types are checked
// here first, and the push is stopped if one fails. Drafts, and branches without a pull request, push freely. So does
// everything while GitHub can't be asked: a push is also how work is backed up, and one failed run costs less.
//
//   node scripts/pre-push.mjs install
//
// puts it in the hooks folder that every worktree of this clone shares, as a copy, so it also runs on branches that
// don't have this file yet. Run it again when this file changes: the hook says so when its copy isn't main's.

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
		// From the end: the local ref is what was typed, and can have spaces in it, as in "HEAD@{1 hour ago}".
		.map((line) => line.trim().split(" ").slice(-3))
		.filter(([commit, ref]) => ref?.startsWith(BRANCH) && !NONE.test(commit))
		.map(([commit, ref]) => ({ name: ref.slice(BRANCH.length), commit }));
}

/**
 * Why a push must be stopped, or null. `pulls(branch)` gives a branch's open pull requests as { number, isDraft }, or a
 * text saying why GitHub couldn't be asked.
 */
export function whyStopped(branches, { pulls, head, uncommitted, check, say = () => {} }) {
	let passed = false;
	for (const { name, commit } of branches) {
		const open = pulls(name);
		if (typeof open === "string") {
			say(`nothing was checked, as GitHub didn't say if ${name} is a draft (${open}). If its pull request is ready for review, run: node scripts/check.mjs ${STEPS.join(" ")}`);
			continue;
		}
		const ready = open.find((pull) => !pull.isDraft);
		if (!ready) continue;
		say(`Pull request ${ready.number} is ready for review, so ${STEPS.join(", ")} are checked before the push.`);
		const toDraft = ` Or make it a draft while you work on it: gh pr ready ${ready.number} --undo`;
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

/** Whether main has this file with something else in it than the copy that is running. */
function outOfDate(root, env) {
	const main = spawnSync("git", ["show", "origin/main:scripts/pre-push.mjs"], { cwd: root, env, encoding: "utf8" });
	const lines = (text) => text.replaceAll("\r\n", "\n");
	return main.status === 0 && lines(main.stdout) !== lines(readFileSync(fileURLToPath(import.meta.url), "utf8"));
}

function hook() {
	const env = cleanEnv();
	const root = execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8" }).trim();
	const git = (...args) => execFileSync("git", args, { cwd: root, env, encoding: "utf8" }).trimEnd();
	const say = (text) => console.error(`pre-push: ${text}`);
	if (outOfDate(root, env)) say("this hook isn't the one on main. In an up-to-date checkout, run: node scripts/pre-push.mjs install");
	const reason = whyStopped(pushedBranches(readFileSync(0, "utf8")), {
		pulls: (branch) => {
			const args = ["pr", "list", "--head", branch, "--state", "open", "--json", "number,isDraft"];
			const result = spawnSync("gh", args, { cwd: root, env, encoding: "utf8", timeout: 20_000 });
			if (result.status !== 0) return result.error?.message ?? result.stderr.trim().split("\n")[0];
			try {
				return JSON.parse(result.stdout);
			} catch {
				return "gh gave no list";
			}
		},
		head: () => git("rev-parse", "HEAD"),
		uncommitted: () => git("status", "--porcelain", "--", ...CHECKED),
		check: () => spawnSync(process.execPath, ["scripts/check.mjs", ...STEPS], { cwd: root, env, stdio: "inherit" }).status === 0,
		say,
	});
	if (reason === null) return;
	console.error(`\npre-push: not pushed. ${reason}`);
	process.exitCode = 1;
}

const MARK = "# Put here by scripts/pre-push.mjs";

function install() {
	const folder = path.resolve(execFileSync("git", ["rev-parse", "--git-path", "hooks"], { encoding: "utf8" }).trim());
	const file = path.join(folder, "pre-push");
	const copy = path.join(folder, "pre-push.mjs");
	const ours = existsSync(file) && readFileSync(file, "utf8").split(/\r?\n/).includes(MARK);
	const other = [file, copy].find((each) => !ours && existsSync(each));
	if (other) {
		console.error(`error: ${other} belongs to another hook. Move it away first.`);
		process.exitCode = 1;
		return;
	}
	mkdirSync(folder, { recursive: true });
	copyFileSync(fileURLToPath(import.meta.url), copy);
	writeFileSync(file, `#!/bin/sh\n${MARK}\nexec node "$(dirname "$0")/pre-push.mjs"\n`);
	chmodSync(file, 0o755);
	console.log(`Installed ${file}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
	if (process.argv[2] === "install") install();
	else hook();
}
