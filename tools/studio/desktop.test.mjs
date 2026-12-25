// Tests that nothing here touches a Studio on the owner's screen. Each runs the real script with stand-in.mjs loaded,
// which says what Studio is running and writes down every program the script tries to start.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = fileURLToPath(new URL("../..", import.meta.url));
const CLI = "tools/studio/cli.mjs";
const DEV_OPEN = "scripts/dev-open.mjs";
const LINE = "Studio is on the owner's screen: left alone";
/** How a Studio is stopped: by its process id, and only if that is still a Studio's. */
const KILL = (pid) => `taskkill /fi PID eq ${pid} /fi IMAGENAME eq RobloxStudioBeta.exe /t /f`;

/** Runs a script while these Studios are running. started is what it tried to start. */
function run(t, studios, ...args) {
	return runWith(t, { studios }, ...args);
}

/** The same, with more files for the stand-in's folder: { name: text }. */
function runWith(t, { studios, files = {} }, ...args) {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-desktop-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	writeFileSync(path.join(dir, "studios.txt"), studios.join("\n"));
	writeFileSync(path.join(dir, "started.txt"), "");
	for (const [name, text] of Object.entries(files)) writeFileSync(path.join(dir, name), text);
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
	for (const name of ["studios", "state", "tools", "console"]) {
		const { code, text } = run(t, ["101 owner answering"], CLI, name);
		assert.equal(code, 0, text);
	}
	assert.deepEqual(run(t, ["101 owner answering"], CLI, "window", "status").started, ["powershell.exe window.ps1 status"]);
});

test("a hidden Studio is stopped as before, by its process id", (t) => {
	const { code, text, started } = run(t, ["202 hidden answering"], CLI, "close");
	assert.deepEqual([code, text, started], [0, "Stopped Studio.", [KILL(202)]]);
	assert.equal(run(t, [], CLI, "close").text, "Studio was not running.");
});

test("a command does nothing to a Studio the owner opens after the first look", (t) => {
	// The owner's button stops the hidden Studio, and the owner's is the only one left to connect to.
	const swapped = ["202 hidden answering", "---", "101 owner answering"];
	for (const args of [["exec", "--code", "return 1"], ["key", "press", "E"], ["save"], ["play", "start"]]) {
		assert.deepEqual(run(t, swapped, CLI, ...args), { code: 4, text: LINE, started: [] });
		assert.deepEqual(run(t, ["---", "101 owner answering"], CLI, ...args), { code: 4, text: LINE, started: [] });
	}
	// Without the owner, the same commands do reach the hidden one.
	const hidden = run(t, ["202 hidden answering"], CLI, "exec", "--code", "return 1");
	assert.deepEqual(hidden, { code: 0, text: "done", started: ["202 execute_luau"] });
});

test("a kill asks whose Studio it is right before, and leaves the owner's", (t) => {
	const kill = (studios, whose) =>
		run(
			t,
			studios,
			"--input-type=module",
			"--eval",
			`import { killStudio } from "./tools/studio/process.mjs"; console.log(await killStudio(${JSON.stringify(whose)}));`,
		);
	const both = ["202 hidden answering", "101 owner answering"];
	const refused = kill(both);
	assert.match(refused.text, /left alone/);
	assert.deepEqual(refused.started, []);
	assert.deepEqual(kill(both, { whose: "hidden" }).started, [KILL(202)]);
	// startOn asks once, with nothing between that and the kill.
	assert.deepEqual(start(t, both, {}), []);
});

test("whose Studio it is can still be told after the worktree is gone", (t) => {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-worktree-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	for (const name of ["desktop.mjs", "desktop.ps1", "native.ps1"]) copyFileSync(path.join(ROOT, "tools/studio", name), path.join(dir, name));
	const { code, text } = run(
		t,
		["202 hidden answering"],
		"--input-type=module",
		"--eval",
		`import { rmSync } from "node:fs";
		const { findStudios } = await import(${JSON.stringify(pathToFileURL(path.join(dir, "desktop.mjs")).href)});
		rmSync(${JSON.stringify(dir)}, { recursive: true });
		console.log(JSON.stringify(await findStudios()));`,
	);
	assert.deepEqual([code, text], [0, '{"hidden":[{"pid":202,"answers":null}],"owners":[]}']);
});

/** What the check for unsaved work says, with the owner's button pressed. Empty if nothing would be lost. */
const lost = (t, studios) =>
	run(
		t,
		studios,
		"--input-type=module",
		"--eval",
		`import { checkNothingToLose } from "./scripts/nothing-to-lose.mjs";
		await checkNothingToLose({ show: true }).catch((error) => console.log(error.message));`,
	).text;

test("the owner's button checks for unsaved work unless Windows calls every Studio hung twice", (t) => {
	const other = /^Studio has "Other\.rbxl" open\./;
	const hung = "101 owner hung Other.rbxl";
	const fine = "101 owner answering Other.rbxl";
	assert.match(lost(t, [fine]), other);
	assert.match(lost(t, [hung, "---", fine]), other);
	assert.match(lost(t, ["202 hidden hung", fine]), other);
	assert.equal(lost(t, [hung]), "");
	assert.equal(lost(t, []), "");
});

test("the owner's Studio gets its sound back even when a later step fails", (t) => {
	const { started } = startWith(t, { studios: [], files: { "offline.txt": "" } }, { show: true });
	assert.match(started[0], /launch .* -Show$/);
	assert.equal(started.at(-1), "powershell.exe audio.ps1 unmute");
	// A test's Studio is never unmuted.
	const test = startWith(t, { studios: [], files: { "offline.txt": "" } }, {});
	assert.ok(!test.started.some((line) => line.includes("unmute")));
});

/** What startOn, which dev-open.mjs opens Studio with, does to these Studios. */
const start = (t, studios, options) => startWith(t, { studios }, options).started;
const startWith = (t, setup, options) =>
	runWith(
		t,
		setup,
		"--input-type=module",
		"--eval",
		`import { startOn } from "./tools/studio/session.mjs"; await startOn("Deepbelt.rbxl", ${JSON.stringify({ waitMs: 1000, ...options })});`,
	);

test("the owner's button stops a test's hidden Studio, and the owner's own, and opens Studio on screen", (t) => {
	const started = start(t, ["202 hidden answering", "101 owner answering"], { show: true });
	assert.deepEqual(started.slice(0, 2), [KILL(202), KILL(101)]);
	assert.match(started[2], /^powershell\.exe window\.ps1 launch -Place .*Deepbelt\.rbxl -Show$/);
});

test("when whose Studio it is can't be told, a test leaves it alone and the owner's button still works", (t) => {
	const { code, text, started } = run(t, ["101 error"], CLI, "close");
	assert.deepEqual([code, started], [4, []]);
	assert.match(text, /^Could not tell whose screen Studio is on, so it was left alone: no answer$/);
	assert.deepEqual(start(t, ["101 error"], {}), []);
	const button = start(t, ["101 error"], { show: true });
	assert.equal(button[0], KILL(101));
	assert.match(button[1], /launch -Place .*Deepbelt\.rbxl -Show$/);
});

test("a test's start replaces a hidden Studio with a hidden one, and none of the owner's", (t) => {
	const started = start(t, ["202 hidden answering"], {});
	assert.equal(started[0], KILL(202));
	assert.match(started[1], /launch -Place .*Deepbelt\.rbxl$/);
	assert.deepEqual(start(t, ["101 owner answering"], {}), []);
});
