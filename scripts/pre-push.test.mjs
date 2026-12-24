// Tests for the pre-push hook. The last ones push with real git, from one temporary folder to another.
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { pushedBranches, whyStopped } from "./pre-push.mjs";

const SCRIPT = fileURLToPath(new URL("./pre-push.mjs", import.meta.url));
const A = "a".repeat(40);
const B = "b".repeat(40);
const ZERO = "0".repeat(40);

/** whyStopped for one branch at commit A, with everything in order unless `state` says otherwise. */
function push(state, branches = [{ name: "fix/a", commit: A }]) {
	let checks = 0;
	const reason = whyStopped(branches, {
		pulls: (branch) => (Array.isArray(state.pulls) || typeof state.pulls === "string" ? state.pulls : state.pulls[branch]),
		head: () => state.head ?? A,
		uncommitted: () => state.uncommitted ?? "",
		check: () => {
			checks++;
			return state.passes ?? true;
		},
	});
	return { reason, checks };
}

test("only pushes of a commit to a branch count", () => {
	const lines = [
		`refs/heads/fix/a ${A} refs/heads/fix/a ${B}`,
		`HEAD ${B} refs/heads/other ${ZERO}`,
		`HEAD@{0 seconds ago} ${A} refs/heads/typed ${ZERO}`,
		`(delete) ${ZERO} refs/heads/old ${A}`,
		`${A} ${A} refs/pr-evidence/pulls/9 ${ZERO}`,
		"",
	];
	assert.deepEqual(pushedBranches(lines.join("\n")), [
		{ name: "fix/a", commit: A },
		{ name: "other", commit: B },
		{ name: "typed", commit: A },
	]);
	assert.deepEqual(pushedBranches(""), []);
});

test("a draft, or a branch without a pull request, is pushed unchecked", () => {
	assert.deepEqual(push({ pulls: [{ number: 9, isDraft: true }], passes: false }), { reason: null, checks: 0 });
	assert.deepEqual(push({ pulls: [], passes: false }), { reason: null, checks: 0 });
});

test("a ready pull request is pushed only when the checks pass", () => {
	const pulls = [{ number: 9, isDraft: false }];
	assert.deepEqual(push({ pulls }), { reason: null, checks: 1 });
	const { reason, checks } = push({ pulls, passes: false });
	assert.equal(checks, 1);
	assert.match(reason, /gh pr ready 9 --undo/);
});

test("nothing is stopped when GitHub can't be asked", () => {
	assert.deepEqual(push({ pulls: "not signed in", passes: false, head: B, uncommitted: " M src/a.luau" }), { reason: null, checks: 0 });
});

test("a ready pull request is stopped when the files here aren't what is pushed", () => {
	const pulls = [{ number: 9, isDraft: false }];
	assert.match(push({ pulls, head: B }).reason, /Check out fix\/a/);
	assert.match(push({ pulls, uncommitted: " M src/a.luau" }).reason, /src\/a\.luau/);
	const two = [
		{ name: "fix/a", commit: A },
		{ name: "fix/b", commit: B },
	];
	assert.match(push({ pulls }, two).reason, /Check out fix\/b/);
});

test("a draft pushed along with a ready pull request doesn't stop it, and one commit is checked once", () => {
	const ready = [{ number: 9, isDraft: false }];
	const draft = [{ number: 8, isDraft: true }];
	const branches = (commit) => [
		{ name: "fix/a", commit: A },
		{ name: "fix/b", commit },
	];
	assert.deepEqual(push({ pulls: { "fix/a": ready, "fix/b": draft } }, branches(B)), { reason: null, checks: 1 });
	assert.deepEqual(push({ pulls: { "fix/a": ready, "fix/b": ready } }, branches(A)), { reason: null, checks: 1 });
});

/** A repo with the hook installed, whose checks pass until fail() is called, and a second worktree of it. */
function sandbox(t) {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-pre-push-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 }));
	const env = Object.fromEntries(Object.entries(process.env).filter(([name]) => !name.startsWith("GIT_")));
	const repo = path.join(dir, "repo");
	const tree = path.join(dir, "tree");
	const git = (cwd, ...args) => execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], { cwd, env, stdio: "pipe" });
	mkdirSync(path.join(repo, "scripts"), { recursive: true });
	git(dir, "init", "--quiet", "--bare", "remote.git");
	git(repo, "init", "--quiet", "--initial-branch=main");
	git(repo, "remote", "add", "origin", path.join(dir, "remote.git"));
	const commitCheck = (cwd, exitCode) => {
		mkdirSync(path.join(cwd, "scripts"), { recursive: true });
		writeFileSync(path.join(cwd, "scripts", "check.mjs"), `console.log("checked", ...process.argv.slice(2)); process.exit(${exitCode});\n`);
		git(cwd, "add", ".");
		git(cwd, "commit", "--quiet", "--message", `exit ${exitCode}`);
	};
	commitCheck(repo, 0);
	git(repo, "worktree", "add", "--quiet", "-b", "fix/a", tree);
	execFileSync(process.execPath, [SCRIPT, "install"], { cwd: tree, env, stdio: "pipe" });
	// Answers for gh inside the hook: the pull requests in GH_SAYS, or a failure without it.
	const gh = path.join(dir, "gh.mjs");
	writeFileSync(
		gh,
		`import child from "node:child_process";
		import { syncBuiltinESMExports } from "node:module";
		const real = child.spawnSync;
		const says = process.env.GH_SAYS;
		const answer = says ? { status: 0, stdout: says, stderr: "" } : { status: 1, stdout: "", stderr: "not signed in\\nmore" };
		child.spawnSync = (file, ...rest) => (file === "gh" ? answer : real(file, ...rest));
		syncBuiltinESMExports();`,
	);
	const ready = JSON.stringify([{ number: 9, isDraft: false }]);
	const pushWhile = (says, cwd, ...args) => {
		const hookEnv = { ...env, NODE_OPTIONS: `--import=${pathToFileURL(gh).href}`, GH_SAYS: says };
		const result = spawnSync("git", ["push", "origin", ...args], { cwd, env: hookEnv, encoding: "utf8" });
		return { ok: result.status === 0, text: result.stdout + result.stderr };
	};
	const push = (cwd, ...args) => pushWhile(ready, cwd, ...args);
	return { repo, tree, push, pushWhile, commitCheck, git, env };
}

test("installed from one worktree, it checks pushes from every worktree", (t) => {
	const { repo, tree, push, commitCheck } = sandbox(t);
	const first = push(tree, "fix/a");
	assert.ok(first.ok, first.text);
	assert.match(first.text, /checked format lint types/);
	assert.ok(push(repo, "main").ok);
	commitCheck(tree, 1);
	const second = push(tree, "fix/a");
	assert.ok(!second.ok);
	assert.match(second.text, /not pushed/);
	commitCheck(tree, 0);
	assert.ok(push(tree, "fix/a").ok);
	assert.ok(push(tree, "--delete", "fix/a").ok);
});

test("install leaves another pre-push hook alone", (t) => {
	const { repo, env } = sandbox(t);
	writeFileSync(path.join(repo, ".git", "hooks", "pre-push"), "#!/bin/sh\n");
	const result = spawnSync(process.execPath, [SCRIPT, "install"], { cwd: repo, env, encoding: "utf8" });
	assert.equal(result.status, 1);
	assert.match(result.stderr, /another hook/);
});

test("install leaves a hook alone that calls this script, and a file with its copy's name", (t) => {
	const { repo, env } = sandbox(t);
	const hooks = path.join(repo, ".git", "hooks");
	const install = () => spawnSync(process.execPath, [SCRIPT, "install"], { cwd: repo, env, encoding: "utf8" }).status;
	assert.equal(install(), 0);
	writeFileSync(path.join(hooks, "pre-push"), "#!/bin/sh\nnode scripts/pre-push.mjs || exit 1\n");
	assert.equal(install(), 1);
	rmSync(path.join(hooks, "pre-push"));
	assert.equal(install(), 1);
	rmSync(path.join(hooks, "pre-push.mjs"));
	assert.equal(install(), 0);
});

test("a push goes through with a word about it when GitHub can't be asked", (t) => {
	const { tree, pushWhile, commitCheck } = sandbox(t);
	commitCheck(tree, 1);
	const { ok, text } = pushWhile("", tree, "fix/a");
	assert.ok(ok, text);
	assert.match(text, /nothing was checked.*\(not signed in\)/);
});

test("the hook says when main has another version of it", (t) => {
	const { repo, tree, push, git } = sandbox(t);
	const onMain = (text) => {
		writeFileSync(path.join(repo, "scripts", "pre-push.mjs"), text);
		git(repo, "add", ".");
		git(repo, "commit", "--quiet", "--message", "hook");
		push(repo, "main");
		return push(tree, "--dry-run", "fix/a").text;
	};
	assert.doesNotMatch(push(tree, "--dry-run", "fix/a").text, /isn't the one on main/);
	assert.match(onMain("// newer\n"), /isn't the one on main/);
	assert.doesNotMatch(onMain(readFileSync(SCRIPT, "utf8").replaceAll("\r\n", "\n")), /isn't the one on main/);
});
