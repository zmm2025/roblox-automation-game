// Tests for the line of heavy commands. Each test runs the real script against its own temporary folder, so nothing here
// waits for, or holds up, the real line.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = fileURLToPath(new URL("./heavy.mjs", import.meta.url));

/** A line of its own. start(name) queues a command that writes its name to the log and runs until end(name). */
function sandbox(t) {
	const dir = mkdtempSync(path.join(os.tmpdir(), "deepbelt-heavy-test-"));
	const children = [];
	t.after(async () => {
		for (const child of children) child.kill("SIGKILL");
		// What a killed one had started runs on, and keeps the folder in use until it is told to end.
		for (const name of "ABCD") end(name);
		for (let tries = 0; existsSync(dir) && tries < 50; tries++) {
			try {
				rmSync(dir, { recursive: true, force: true });
			} catch {
				await new Promise((r) => setTimeout(r, 100));
			}
		}
	});
	const env = { ...process.env, TEMP: dir, TMP: dir, TMPDIR: dir };
	const log = path.join(dir, "log.txt");
	const run = (...args) => {
		const child = spawn(process.execPath, [SCRIPT, ...args], { env, cwd: dir });
		children.push(child);
		const job = { child, text: "" };
		child.stdout.on("data", (data) => (job.text += data));
		child.stderr.on("data", (data) => (job.text += data));
		job.done = new Promise((resolve) => child.on("exit", resolve));
		return job;
	};
	// It also ends when the folder is gone, or after a minute, so none outlives its test.
	const body = (name) =>
		`const fs = require("fs"); fs.appendFileSync("log.txt", "${name} ");` +
		`setInterval(() => (fs.existsSync("end-${name}") || !fs.existsSync("log.txt")) && process.exit(7), 50);` +
		`setTimeout(() => process.exit(8), 60000)`;
	const start = (name) => run(process.execPath, "-e", body(name));
	const end = (name) => writeFileSync(path.join(dir, `end-${name}`), "");
	const order = () => (existsSync(log) ? readFileSync(log, "utf8").trim() : "");
	const places = () => {
		const line = path.join(dir, "deepbelt-heavy.line");
		return existsSync(line) ? readdirSync(line).length : 0;
	};
	const until = async (what, ready, waitMs = 15000) => {
		for (let i = 0; i < waitMs / 50; i++) {
			if (ready()) return;
			await new Promise((r) => setTimeout(r, 50));
		}
		assert.fail(`${what} never happened. Ran: ${order()}; ${places()} in line`);
	};
	return { dir, run, start, end, order, places, until };
}

test("three waiting commands run in the order they came, each told where it stands", async (t) => {
	const { start, end, order, places, until } = sandbox(t);
	const first = start("A");
	await until("A", () => order() === "A");
	const jobs = {};
	for (const [index, name] of ["B", "C", "D"].entries()) {
		jobs[name] = start(name);
		await until(`${name} in line`, () => places() === index + 1 && /in line/.test(jobs[name].text));
	}
	assert.match(jobs.B.text, /^heavy: number 1 in line\. Running now: ".*A .*" in deepbelt-heavy-test-/);
	assert.match(jobs.D.text, /^heavy: number 3 in line, behind ".*B .*" in .*, ".*C .*" in .*\. Running now: /);

	let ran = "A";
	for (const [ending, next] of ["AB", "BC", "CD"].map((pair) => [...pair])) {
		end(ending);
		ran += ` ${next}`;
		await until(ran, () => order() === ran);
	}
	end("D");
	assert.equal(await first.done, 7);
	assert.equal(await jobs.D.done, 7);
	assert.equal(places(), 0);
	// Said once, because less than a minute went by.
	assert.equal(jobs.D.text.match(/in line/g).length, 1);
});

test("one that dies waiting leaves the line, and a turn left by one that died is taken over", async (t) => {
	const { start, end, order, places, until } = sandbox(t);
	const a = start("A");
	await until("A", () => order() === "A");
	const b = start("B");
	await until("B in line", () => places() === 1);
	const c = start("C");
	await until("C in line", () => places() === 2);
	b.child.kill("SIGKILL");
	a.child.kill("SIGKILL");
	await until("C", () => order() === "A C");
	end("A");
	end("C");
	assert.equal(await c.done, 7);
	assert.equal(places(), 0);
});

test("a place and a turn left behind don't count when their process id is another program's now", async (t) => {
	// This test's own process stands for that program: it runs, and has nothing to do with the line.
	const left = JSON.stringify({ pid: process.pid, cwd: "gone", command: "left behind", beat: 5 });
	const waiting = sandbox(t);
	mkdirSync(path.join(waiting.dir, "deepbelt-heavy.line"));
	writeFileSync(path.join(waiting.dir, "deepbelt-heavy.line", `1000000000000-${process.pid}.json`), left);
	const running = sandbox(t);
	mkdirSync(path.join(running.dir, "deepbelt-heavy.lock"));
	writeFileSync(path.join(running.dir, "deepbelt-heavy.lock", "owner.json"), left);

	const from = Date.now();
	for (const { start } of [waiting, running]) start("A");
	for (const { until, order } of [waiting, running]) await until("A", () => order() === "A", 40000);
	assert.ok(Date.now() - from > 15000, "a file is given time before it counts as left behind");
});

test("a command that runs for long keeps its turn", async (t) => {
	const { start, end, order, until } = sandbox(t);
	start("A");
	await until("A", () => order() === "A");
	start("B");
	await new Promise((r) => setTimeout(r, 25000));
	assert.equal(order(), "A");
	end("A");
	await until("B", () => order() === "A B");
	end("B");
});

test("opening Studio does not wait", async (t) => {
	const { run, start, order, places, until } = sandbox(t);
	start("A");
	await until("A", () => order() === "A");
	// There is no such file in the sandbox, so what runs straight away is only a failure to find it.
	const open = run(process.execPath, "scripts/dev-open.mjs");
	assert.equal(await open.done, 1);
	assert.match(open.text, /Cannot find module/);
	assert.doesNotMatch(open.text, /in line/);
	assert.equal(order(), "A");
	assert.equal(places(), 0);
});
