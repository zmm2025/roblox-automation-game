// Tests the order a multiplayer test is run in, and that nothing goes on once something is wrong. The guard and Studio
// are stand-ins here: whether a window or a sound is seen is guard.ps1's own work, which only Windows can show.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { StudioError } from "./client.mjs";
import { LeftAloneError } from "./desktop.mjs";
import { runMultiplayerTest } from "./multiplayer.mjs";

const RESULT = JSON.stringify({ ok: true, result: { passed: true } });

/** Runs a test against stand-ins, and writes down what happens in what order. */
function rig({ answers = {}, added = [], failure = () => null } = {}) {
	const events = [];
	const reads = [...(answers.read ?? ["waiting", RESULT])];
	const guard = {
		added: new Set(added),
		check() {
			const error = failure(events);
			if (error) throw error;
		},
		async end({ stop = false } = {}) {
			events.push(stop ? "guard stops the test" : "guard ends");
			guard.check();
		},
	};
	const session = {
		async luau(code, datamodel) {
			assert.equal(datamodel, "Edit");
			if (code.startsWith('local mode = "add"')) return events.push("silence"), answers.silence ?? "The place is silent.";
			if (code.startsWith('local mode = "remove"')) return events.push("sound back"), "";
			if (code.includes("ExecuteMultiplayerTestAsync")) return events.push("start"), "started";
			if (code.startsWith("return")) {
				events.push("read");
				const next = reads.length > 1 ? reads.shift() : reads[0];
				if (next instanceof Error) throw next;
				return next;
			}
			return events.push("clear"), "";
		},
	};
	const run = () =>
		runMultiplayerTest(session, 2, { seed: 7 }, {
			lookMs: 1,
			closeMs: 300,
			testMs: 2000,
			find: async () => ({ hidden: [{ pid: 202 }], owners: [] }),
			guardWith: async (pids) => {
				events.push(`guard over ${pids.join()}`);
				return guard;
			},
		});
	return { events, run };
}

test("the guard watches and the place is silent before the test starts, and until it has ended", async () => {
	const { events, run } = rig();
	assert.deepEqual(await run(), { passed: true });
	assert.deepEqual(events, ["guard over 202", "silence", "start", "read", "read", "clear", "sound back", "guard ends"]);
});

test("a place that can't be silenced never starts a test", async () => {
	const { events, run } = rig({ answers: { silence: "something else" } });
	await assert.rejects(run(), /could not be silenced: something else/);
	assert.deepEqual(events, ["guard over 202", "silence", "guard stops the test"]);
});

test("a window, a sound or the owner's Studio ends the test at once, and is what the command reports", async () => {
	for (const error of [new StudioError("window of 5"), new LeftAloneError()]) {
		const { events, run } = rig({ failure: (sofar) => (sofar.includes("start") ? error : null), answers: { read: ["waiting"] } });
		await assert.rejects(run(), error);
		assert.deepEqual(events, ["guard over 202", "silence", "start", "guard stops the test"]);
	}
});

test("a fault seen before the test starts keeps it from starting", async () => {
	const error = new StudioError("sound of 202");
	const { events, run } = rig({ failure: (sofar) => (sofar.includes("silence") ? error : null) });
	await assert.rejects(run(), error);
	assert.ok(!events.includes("start"));
});

test("a Studio that is slow to say how the test goes is asked again, but not for ever", async () => {
	const slow = new StudioError("timeout");
	assert.deepEqual(await rig({ answers: { read: [slow, slow, "waiting", slow, RESULT] } }).run(), { passed: true });
	const silent = rig({ answers: { read: [slow] } });
	await assert.rejects(silent.run(), slow);
	assert.equal(silent.events.at(-1), "guard stops the test");
});

test("a test that fails in Studio, runs out of time or leaves Studios open says so and leaves none", async () => {
	const failed = rig({ answers: { read: [JSON.stringify({ ok: false, result: "no server" })] } });
	await assert.rejects(failed.run(), /no server/);
	const endless = rig({ answers: { read: ["waiting"] } });
	await assert.rejects(endless.run(), /did not end within 2 s/);
	const open = rig({ added: ["301"] });
	await assert.rejects(open.run(), /did not close by themselves/);
	for (const { events } of [failed, endless, open]) assert.equal(events.at(-1), "guard stops the test");
});

test("the command itself starts nothing in Studio when the guard does not come up", (t) => {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-multiplayer-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	writeFileSync(path.join(dir, "studios.txt"), "202 hidden answering");
	writeFileSync(path.join(dir, "started.txt"), "");
	// The stand-in starts no guard.
	const done = spawnSync(
		process.execPath,
		["--import", "./tools/studio/stand-in.mjs", "tools/studio/cli.mjs", "test-multiplayer", "--players", "2"],
		{
			cwd: fileURLToPath(new URL("../..", import.meta.url)),
			env: { ...process.env, STAND_IN: dir, TEMP: dir, TMP: dir, TMPDIR: dir },
			encoding: "utf8",
		},
	);
	assert.notEqual(done.status, 0);
	const started = readFileSync(path.join(dir, "started.txt"), "utf8");
	assert.match(started, /guard\.ps1 -Studios 202 -Parent \d+ -Until/);
	assert.doesNotMatch(started, /execute_luau/);
});
