// Tests for the Studio lock's line. Each test runs the real script against its own temporary folder, so nothing here
// touches the lock that shares the real Studio, and with stand-in.mjs loaded, so what the owner has open changes nothing.
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = fileURLToPath(new URL("./lock.mjs", import.meta.url));
const NODE_ARGS = ["--import", new URL("./stand-in.mjs", import.meta.url).href, SCRIPT];

/** A lock of its own: now() runs a command to its end, later() starts one and resolves to what it printed. */
function sandbox(t) {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-lock-test-"));
	t.after(() => rmSync(dir, { recursive: true, force: true }));
	const env = { ...process.env, STAND_IN: dir, TEMP: dir, TMP: dir, TMPDIR: dir };
	const now = (...args) => {
		const done = spawnSync(process.execPath, [...NODE_ARGS, ...args], { env, encoding: "utf8" });
		return { code: done.status, text: (done.stdout + done.stderr).trim() };
	};
	const later = (...args) =>
		new Promise((resolve) => {
			const child = spawn(process.execPath, [...NODE_ARGS, ...args], { env });
			let text = "";
			child.stdout.on("data", (data) => (text += data));
			child.stderr.on("data", (data) => (text += data));
			child.on("exit", (code) => resolve({ code, text: text.trim() }));
		});
	const waitFor = async (pattern) => {
		for (let i = 0; i < 100; i++) {
			if (pattern.test(now("status").text)) return;
			await new Promise((r) => setTimeout(r, 100));
		}
		assert.fail(`status never matched ${pattern}: ${now("status").text}`);
	};
	/** Says which Studios are running, as desktop.ps1 would: "101 owner". */
	const studios = (text) => writeFileSync(path.join(dir, "studios.txt"), text);
	return { dir, now, later, waitFor, studios };
}

test("the lock goes to whoever asked first, and a release hands it straight on", async (t) => {
	const { now, later, waitFor } = sandbox(t);
	assert.equal(now("acquire", "A").text, "acquired by A");

	const b = later("acquire", "B", "--wait-min", "1");
	await waitFor(/1\. B,/);
	const c = later("acquire", "C", "--wait-min", "1");
	await waitFor(/2\. C,/);

	assert.match(now("release", "B").text, /held by A, not released/);
	assert.equal(now("release", "A").text, "released to B");
	assert.equal((await b).text, "acquired by B");
	assert.match(now("status").text, /^held by B for \d+s\n1\. C,/);

	assert.equal(now("release", "B").text, "released to C");
	assert.equal((await c).text, "acquired by C");
	assert.equal(now("release", "C").text, "released");
	assert.equal(now("status").text, "free");
});

test("--first goes ahead of those already waiting", async (t) => {
	const { now, later, waitFor } = sandbox(t);
	now("acquire", "A");
	const b = later("acquire", "B", "--wait-min", "1");
	await waitFor(/1\. B,/);
	const c = later("acquire", "C", "--wait-min", "1", "--first");
	await waitFor(/1\. C, .*put first\n2\. B,/);

	assert.equal(now("release", "A").text, "released to C");
	assert.equal((await c).code, 0);
	assert.equal(now("release", "C").text, "released to B");
	assert.equal((await b).code, 0);
});

test("an abandoned lock, or one freed under its holder, goes to the first in line", async (t) => {
	const { dir, now, later, waitFor } = sandbox(t);
	const lock = path.join(dir, "deepbelt-studio.lock");
	mkdirSync(lock);
	writeFileSync(path.join(lock, "owner.json"), JSON.stringify({ owner: "gone", at: 1 }));
	assert.equal(now("acquire", "A", "--wait-min", "1").text, "acquired by A");

	// The hang watchdog removes the lock folder when it kills Studio.
	const b = later("acquire", "B", "--wait-min", "1");
	await waitFor(/1\. B,/);
	rmSync(lock, { recursive: true, force: true });
	assert.equal((await b).text, "acquired by B");
	assert.match(now("touch", "A").text, /not the holder/);
});

test("a wait that runs out gives up its place", async (t) => {
	const { now } = sandbox(t);
	now("acquire", "A");
	const late = now("acquire", "B", "--wait-min", "0.02");
	assert.equal(late.code, 1);
	assert.match(late.text, /timed out; held by A/);
	assert.match(now("status").text, /^held by A for \d+s$/);
});

test("nobody gets a turn while Studio is on the owner's screen, and waiting for it does not run out", async (t) => {
	const { now, later, waitFor, studios } = sandbox(t);
	const line = "Studio is on the owner's screen: left alone";
	assert.equal(now("acquire", "A").text, "acquired by A");
	studios("101 owner");
	assert.match(now("status").text, new RegExp(`^${line}\nheld by A for \\d+s$`));
	assert.deepEqual(now("touch", "A"), { code: 4, text: `touched\n${line}` });

	// B's 0.05 minutes are over long before the owner is done.
	const b = later("acquire", "B", "--wait-min", "0.05");
	await waitFor(/1\. B,/);
	assert.equal(now("release", "A").text, "released to B");
	await new Promise((r) => setTimeout(r, 6000));
	assert.match(now("status").text, new RegExp(`^${line}\nheld by B for \\d+s$`));
	studios("202 hidden");
	assert.deepEqual(await b, { code: 0, text: `${line}. Waiting for it to close.\nacquired by B` });
	assert.equal(now("touch", "B").code, 0);
	assert.equal(now("release", "B").text, "released");
});

test("a lock freed while its new holder asks whose Studio is running does not end the wait", async (t) => {
	const { dir, now, later } = sandbox(t);
	const lock = path.join(dir, "deepbelt-studio.lock");
	mkdirSync(lock);
	writeFileSync(path.join(lock, "owner.json"), JSON.stringify({ owner: "A", at: Date.now() }));
	// The hang watch frees it in just that moment.
	writeFileSync(path.join(dir, "remove-on-ask.txt"), lock);
	assert.deepEqual(await later("acquire", "A", "--wait-min", "1"), { code: 0, text: "acquired by A" });
	assert.match(now("status").text, /^held by A for/);
});

test("a free lock stays free while Studio is on the owner's screen", async (t) => {
	const { now, later, waitFor, studios } = sandbox(t);
	studios("101 owner");
	const a = later("acquire", "A", "--wait-min", "1");
	await waitFor(/left alone\nfree\n1\. A,/);
	await new Promise((r) => setTimeout(r, 5000));
	assert.match(now("status").text, /left alone\nfree\n1\. A,/);
	studios("");
	assert.equal((await a).code, 0);
});
