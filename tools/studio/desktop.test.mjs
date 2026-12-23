// Tests that nothing here touches a Studio on the owner's screen. Each runs the real script with stand-in.mjs loaded,
// which says what Studio is running and writes down every program the script tries to start.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../..", import.meta.url));
const CLI = "tools/studio/cli.mjs";
const DEV_OPEN = "scripts/dev-open.mjs";
const LINE = "Studio is on the owner's screen: left alone";

/** Runs a script while these Studios are running. started is what it tried to start. */
function run(t, studios, ...args) {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-desktop-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	writeFileSync(path.join(dir, "studios.txt"), studios.join("\n"));
	writeFileSync(path.join(dir, "started.txt"), "");
	const env = { ...process.env, STAND_IN: dir, TEMP: dir, TMP: dir, TMPDIR: dir };
	const done = spawnSync(process.execPath, ["--import", "./tools/studio/stand-in.mjs", ...args], {
		cwd: ROOT,
		env,
		encoding: "utf8",
	});
	const started = readFileSync(path.join(dir, "started.txt"), "utf8").split("\n").filter(Boolean);
	return { code: done.status, text: (done.stdout + done.stderr).trim(), started };
}

const REFUSED = [
	[CLI, "exec", "--code", "return 1"],
	[CLI, "play", "start"],
	[CLI, "play", "stop"],
	[CLI, "capture", "--out", "x.png"],
	[CLI, "key", "press", "E"],
	[CLI, "mouse", "click", "1", "1"],
	[CLI, "navigate", "0", "0", "0"],
	[CLI, "open", "package.json"],
	[CLI, "close"],
	[CLI, "save"],
	[CLI, "call", "get_studio_state"],
	[CLI, "align"],
	[CLI, "test-multiplayer", "--players", "2"],
	[CLI, "window", "park"],
	[DEV_OPEN],
	[DEV_OPEN, "--force"],
];

for (const args of REFUSED) {
	test(`${args.join(" ")} leaves the owner's Studio alone`, (t) => {
		assert.deepEqual(run(t, ["101 owner answering"], ...args), { code: 4, text: LINE, started: [] });
	});
}

test("the owner's Studio is left alone beside a hidden one too, and so is one that can't be placed", (t) => {
	const both = ["202 hidden answering", "101 owner answering"];
	assert.deepEqual(run(t, both, CLI, "close"), { code: 4, text: LINE, started: [] });
	assert.deepEqual(run(t, ["303 unknown silent"], CLI, "close"), { code: 4, text: LINE, started: [] });
});

test("commands that only read are not refused", (t) => {
	// They get as far as connecting, which the stand-in does not do.
	for (const name of ["studios", "state", "tools", "console"]) {
		const { code, text } = run(t, ["101 owner answering"], CLI, name);
		assert.notEqual(code, 4, text);
		assert.doesNotMatch(text, /left alone/);
	}
	assert.deepEqual(run(t, ["101 owner answering"], CLI, "window", "status").started, ["powershell.exe window.ps1 status"]);
});

test("a hidden Studio is stopped as before, by its process id", (t) => {
	const { code, text, started } = run(t, ["202 hidden answering"], CLI, "close");
	assert.deepEqual([code, text, started], [0, "Stopped Studio.", ["taskkill /pid 202 /t /f"]]);
	assert.equal(run(t, [], CLI, "close").text, "Studio was not running.");
});

/** What startOn, which dev-open.mjs opens Studio with, does to these Studios. */
const start = (t, studios, options) =>
	run(
		t,
		studios,
		"--input-type=module",
		"--eval",
		`import { startOn } from "./tools/studio/session.mjs"; await startOn("Deepbelt.rbxl", ${JSON.stringify(options)});`,
	).started;

test("the owner's button stops a test's hidden Studio, and the owner's own, and opens Studio on screen", (t) => {
	const started = start(t, ["202 hidden answering", "101 owner answering"], { show: true });
	assert.equal(started[0], "taskkill /pid 202 /pid 101 /t /f");
	assert.match(started[1], /^powershell\.exe window\.ps1 launch -Place .*Deepbelt\.rbxl -Show$/);
});

test("when whose Studio it is can't be told, a test leaves it alone and the owner's button still works", (t) => {
	const { code, text, started } = run(t, ["101 error"], CLI, "close");
	assert.deepEqual([code, started], [4, []]);
	assert.match(text, /^Could not tell whose screen Studio is on, so it was left alone: no answer$/);
	assert.deepEqual(start(t, ["101 error"], {}), []);
	const button = start(t, ["101 error"], { show: true });
	assert.equal(button[0], "taskkill /pid 101 /t /f");
	assert.match(button[1], /launch -Place .*Deepbelt\.rbxl -Show$/);
});

test("a test's start replaces a hidden Studio with a hidden one, and none of the owner's", (t) => {
	const started = start(t, ["202 hidden answering"], {});
	assert.equal(started[0], "taskkill /pid 202 /t /f");
	assert.match(started[1], /launch -Place .*Deepbelt\.rbxl$/);
	assert.deepEqual(start(t, ["101 owner answering"], {}), []);
});
