// Runs a multiplayer test: a server and clients that Studio starts as Studios of their own, unseen and unheard.
//
// Unseen: Studio starts them as ordinary child programs, and Windows puts a child on the desktop of the program that
// started it, which for a test is the hidden one (see window.ps1). Unheard: the place is silenced before the test
// starts (see silence.luau), and every Studio is muted besides. None of that is taken on trust: guard.ps1 looks 20 to 28
// times a second and stops every Studio of the test at the first window or sound. It holds the test's Studios in a
// Windows job object that ends them when the guard does, and the guard ends when this command does. So none of the three
// can go on without the others.

import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { StudioError, sleep } from "./client.mjs";
import { LeftAloneError, leaveOwnersStudioAlone } from "./desktop.mjs";
import { markLoading } from "./process.mjs";

const GUARD = fileURLToPath(new URL("./guard.ps1", import.meta.url));
const SILENCE = readFileSync(new URL("./silence.luau", import.meta.url), "utf8");
// PowerShell compiles the guard first, which takes a second or two, and far longer on a busy PC.
const READY_MS = 120000;
const LOOK_MS = 1000;
// How long the server and clients get to close by themselves once the test has ended.
const CLOSE_MS = 30000;
// The longest a test may take, unless --timeout says otherwise.
const TEST_MS = 1800000;

// How long the guard may say nothing before it counts as stuck. It speaks every second.
const SILENT_MS = 15000;
// How long the guard gets to stop what it was asked to stop, before it stops everything, and how long it gets to say so.
const STOP_MS = 5000;
const SAY_MS = 10000;
// How long the Studio that ran a test gets to be done with it, and to take the place's sound and title back.
const BACK_MS = 30000;
const BACK_CALL_MS = 10000;

// How many times in a row a Studio that is starting others may fail to say how the test is going.
const MISSES = 5;

const RESULT = "MultiplayerTestResult";
const WAITING = "waiting";

// These run inside Studio, in Edit mode. The test's result is left in an attribute and fetched from there, because a
// call to Studio that takes minutes can lose its answer. JSON keeps the arguments and result readable on both sides. The
// result carries the test's id, so what another test left there is never taken for this one's.
const startScript = (id, players, argsJson, title) => `
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")
local args = HttpService:JSONDecode(${JSON.stringify(argsJson)})
ServerStorage:SetAttribute("${RESULT}", nil)
workspace:SetAttribute("SkipTitle", ${title ? "nil" : "true"})
task.spawn(function()
	local ok, result = pcall(function()
		return game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(${players}, args)
	end)
	ServerStorage:SetAttribute(
		"${RESULT}",
		HttpService:JSONEncode({ id = "${id}", ok = ok, result = if ok then result else tostring(result) })
	)
end)
return "started"`;
const READ_SCRIPT = `return game:GetService("ServerStorage"):GetAttribute("${RESULT}") or "${WAITING}"`;
const CLEAR_SCRIPT = `
game:GetService("ServerStorage"):SetAttribute("${RESULT}", nil)
workspace:SetAttribute("SkipTitle", nil)
return "cleared"`;

/**
 * Starts guard.ps1 over the hidden Studios with these process ids. Resolves once it has looked and found no fault.
 * The options are for its tests, which run it on programs of their own.
 */
export async function startGuard(pids, log = console.error, { program, hidden, silentMs = SILENT_MS, stopMs = STOP_MS } = {}) {
	const until = path.join(os.tmpdir(), `deepbelt-guard-${process.pid}.done`);
	const files = [until, `${until}.stop`, `${until}.all`];
	const tidy = () => files.forEach((file) => rmSync(file, { force: true }));
	tidy();
	const args = ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", GUARD];
	args.push("-Studios", pids.join(","), "-Parent", String(process.pid), "-Until", until, "-StopMs", String(stopMs));
	if (program) args.push("-Program", program);
	if (hidden) args.push("-Hidden", hidden);
	const child = spawn("powershell.exe", args, { stdio: ["ignore", "pipe", "pipe"], windowsHide: true });

	let fail;
	const guard = { pid: child.pid, added: new Set(), summary: null, failure: null, failed: new Promise((_, reject) => (fail = reject)) };
	// Whoever waits for it hears of it. Nobody has to.
	guard.failed.catch(() => {});
	const setFailure = (error) => {
		guard.failure ??= error;
		fail(guard.failure);
	};
	let isReady = false;
	let hasCleared = false;
	let hasEnded = false;
	let trouble = "";
	let heardAt = Date.now();
	const ended = new Promise((resolve) => {
		let text = "";
		child.stdout.setEncoding("utf8");
		child.stdout.on("data", (data) => {
			heardAt = Date.now();
			const lines = (text + data).split(/\r?\n/);
			text = lines.pop();
			for (const line of lines) {
				const [word, ...rest] = line.split(" ");
				const said = rest.join(" ");
				if (word === "ready") isReady = true;
				else if (word === "cleared") hasCleared = true;
				else if (word === "started") guard.added.add(said);
				else if (word === "ended") guard.added.delete(said);
				else if (word === "summary") guard.summary = said;
				else if (word === "owner") setFailure(new LeftAloneError());
				else if (word === "fault") setFailure(new StudioError(`Every Studio of the test was stopped: ${said}.`));
				else if (word === "stuck") {
					setFailure(new StudioError("Some of the test's Studios would not stop, so every Studio of the test was stopped."));
				} else if (word === "broken") trouble = said;
				if (!["ready", "alive", "cleared"].includes(word)) log(`guard: ${line}`);
			}
		});
		child.stderr.setEncoding("utf8");
		child.stderr.on("data", (data) => (trouble += data));
		child.on("error", (error) => (trouble += error.message));
		child.on("close", () => {
			hasEnded = true;
			tidy();
			if (guard.summary === null || trouble) {
				const why = trouble.trim() || "it did not say why";
				setFailure(new StudioError(`The guard ended before the test, which ended every Studio of the test: ${why}`));
			}
			resolve();
		});
	});

	/** Throws if the guard has stopped the test, or has ended itself. */
	guard.check = () => {
		if (guard.failure) throw guard.failure;
	};
	const wait = async (isDone, ms) => {
		const deadline = Date.now() + ms;
		while (!isDone() && !hasEnded && Date.now() < deadline) await sleep(20);
		return isDone();
	};
	/** Stops the Studios the test added, and any it still starts, and goes on watching. Throws if they would not stop. */
	guard.clear = async () => {
		if (!hasEnded) writeFileSync(`${until}.stop`, "");
		if (await wait(() => hasCleared, stopMs + SAY_MS)) return;
		// Ending the guard ends every Studio of the test.
		trouble ||= "it did not stop the test's Studios in time";
		child.kill();
		await ended;
		guard.check();
	};
	/** Ends the guard, and with all set every Studio of the test too. Throws if it saw or heard anything. */
	guard.end = async ({ all = false } = {}) => {
		if (!hasEnded) writeFileSync(all ? `${until}.all` : until, "");
		// Ending the guard ends every Studio of the test.
		if (!(await wait(() => hasEnded, stopMs + SAY_MS))) child.kill();
		await ended;
		guard.check();
	};

	const deadline = Date.now() + READY_MS;
	while (!isReady && !guard.failure && Date.now() < deadline) await sleep(20);
	if (!isReady) {
		if (!guard.failure) child.kill();
		await ended;
		if (trouble) throw new StudioError(`The guard did not start: ${trouble.trim()}`);
		guard.check();
		throw new StudioError(`The guard did not start within ${READY_MS / 1000} s.`);
	}

	// One that is stuck watches nothing. It has to look silent twice, as this command may have been the one that was busy.
	let wasSilent = false;
	const timer = setInterval(() => {
		const isSilent = Date.now() - heardAt > silentMs;
		if (isSilent && wasSilent) {
			clearInterval(timer);
			trouble ||= "it stopped looking, so it was stopped";
			child.kill();
		}
		wasSilent = isSilent;
	}, 1000);
	timer.unref();
	ended.then(() => clearInterval(timer));
	return guard;
}

/**
 * Runs a test with this many players in the session's Studio. Resolves to what the test passed to EndTest. The clients
 * skip the title on joining, as in `play start`, unless title is set.
 */
export async function runMultiplayerTest(
	session,
	players,
	args,
	{
		title = false,
		testMs = TEST_MS,
		lookMs = LOOK_MS,
		closeMs = CLOSE_MS,
		backMs = BACK_MS,
		find = leaveOwnersStudioAlone,
		guardWith = startGuard,
	} = {},
) {
	const { hidden } = await find();
	const guard = await guardWith(hidden.map((studio) => studio.pid));
	// A call to Studio can take minutes to return. A guard that fails or ends is not kept waiting for that.
	const unless = (work) => {
		work.catch(() => {});
		return Promise.race([guard.failed, work]);
	};
	const run = { id: randomUUID(), isAsked: false, result: null };
	let error = null;
	try {
		await unless(play(session, players, args, guard, run, { title, testMs, lookMs, closeMs }));
	} catch (reason) {
		// If the guard stopped the test, or is gone, so is every Studio of the test, and that is why the rest failed.
		guard.check();
		error = reason;
	}

	// What the test added goes first, and the guard stays until nothing can start any more.
	await unless(guard.clear());
	const isBack = await unless(giveBack(session, run, backMs));
	if (!isBack) {
		error ??= new StudioError("The test ended.");
		error.message +=
			" The Studio that ran the test was not done with it, or would not take its sound and title back, so it was stopped too: open the place again.";
	}
	await guard.end({ all: !isBack });
	if (error) throw error;
	if (!run.result.ok) throw new StudioError(run.result.result);
	return run.result.result ?? null;
}

/**
 * Gives the place its sound and title back. Resolves to whether that worked in time. A Studio that was asked to start
 * the test can still do so for as long as that call has not returned, so until then the place stays silent.
 */
async function giveBack(session, run, ms) {
	const deadline = Date.now() + ms;
	const attempt = async () => {
		if (run.isAsked) run.result ??= await readResult(session, run.id, BACK_CALL_MS);
		if (run.isAsked && !run.result) return false;
		await putBack(session);
		return true;
	};
	while (Date.now() < deadline) {
		const work = attempt().catch(() => false);
		if (await within(work, deadline - Date.now())) return true;
		await sleep(Math.min(500, Math.max(0, deadline - Date.now())));
	}
	return false;
}

/** What the work resolves to, or false if it takes longer than this. */
async function within(work, ms) {
	let timer;
	const late = new Promise((resolve) => (timer = setTimeout(resolve, ms, false)));
	return Promise.race([work, late]).finally(() => clearTimeout(timer));
}

async function setSilence(session, mode, callMs) {
	return session.luau(`local mode = "${mode}"\n${SILENCE}`, "Edit", callMs);
}

/** Leaves the place as it was before the test. */
async function putBack(session) {
	await session.luau(CLEAR_SCRIPT, "Edit", BACK_CALL_MS);
	const said = await setSilence(session, "remove", BACK_CALL_MS);
	if (!said.includes("The place has its sound again.")) throw new StudioError(`The place did not get its sound back: ${said}`);
}

/** How the test with this id ended: { ok, result }. Null while the call that started it has not returned. */
async function readResult(session, id, callMs) {
	const text = (await session.luau(READ_SCRIPT, "Edit", callMs)).trim();
	if (text === WAITING) return null;
	const said = JSON.parse(text);
	return said.id === id ? said : null;
}

/** Starts the test and waits for its Studios to close. Leaves its result in run. */
async function play(session, players, args, guard, run, { title, testMs, lookMs, closeMs }) {
	const said = await setSilence(session, "add");
	if (!said.includes("The place is silent.")) throw new StudioError(`The place could not be silenced: ${said}`);
	// The Studios that start are loading, and the one that starts them may answer nothing meanwhile.
	markLoading();
	guard.check();
	// From here on, also if this call fails: Studio may have taken it.
	run.isAsked = true;
	await session.luau(startScript(run.id, players, JSON.stringify(args), title), "Edit");

	const deadline = Date.now() + testMs;
	for (let misses = 0; !run.result; ) {
		await sleep(lookMs);
		guard.check();
		if (Date.now() > deadline) throw new StudioError(`The test did not end within ${testMs / 1000} s, so it was stopped.`);
		try {
			run.result = await readResult(session, run.id);
			misses = 0;
		} catch (error) {
			if (++misses >= MISSES) throw error;
		}
	}

	const closeBy = Date.now() + closeMs;
	while (guard.added.size > 0 && Date.now() < closeBy) {
		await sleep(200);
		guard.check();
	}
	if (guard.added.size > 0) throw new StudioError("The test's Studios did not close by themselves, so they were stopped.");
}
