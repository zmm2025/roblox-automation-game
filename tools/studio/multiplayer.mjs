// Runs a multiplayer test: a server and clients that Studio starts as Studios of their own, unseen and unheard.
//
// Unseen: Studio starts them as ordinary child programs, and Windows puts a child on the desktop of the program that
// started it, which for a test is the hidden one (see window.ps1). Unheard: the place is silenced before the test
// starts (see silence.luau), and every Studio is muted besides. None of that is taken on trust: guard.ps1 looks about 40
// times a second and stops every Studio of the test at the first window or sound.

import { spawn } from "node:child_process";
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
const READY_MS = 60000;
const LOOK_MS = 1000;
// How long the server and clients get to close by themselves once the test has ended.
const CLOSE_MS = 30000;
// The longest a test may take, unless --timeout says otherwise.
const TEST_MS = 1800000;

// How many times in a row a Studio that is starting others may fail to say how the test is going.
const MISSES = 5;

const RESULT = "MultiplayerTestResult";
const WAITING = "waiting";

// These run inside Studio, in Edit mode. The test's result is left in an attribute and fetched from there, because a
// call to Studio that takes minutes can lose its answer. JSON keeps the arguments and result readable on both sides.
const startScript = (players, argsJson, title) => `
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
		HttpService:JSONEncode({ ok = ok, result = if ok then result else tostring(result) })
	)
end)
return "started"`;
const READ_SCRIPT = `return game:GetService("ServerStorage"):GetAttribute("${RESULT}") or "${WAITING}"`;
const CLEAR_SCRIPT = `
game:GetService("ServerStorage"):SetAttribute("${RESULT}", nil)
workspace:SetAttribute("SkipTitle", nil)`;

/** Starts guard.ps1 over the hidden Studios with these process ids. Resolves once it has looked and found no fault. */
export async function startGuard(pids, log = console.error) {
	const until = path.join(os.tmpdir(), `deepbelt-guard-${process.pid}.done`);
	for (const file of [until, `${until}.stop`]) rmSync(file, { force: true });
	const args = ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", GUARD];
	const child = spawn(
		"powershell.exe",
		[...args, "-Studios", pids.join(","), "-Parent", String(process.pid), "-Until", until],
		{ stdio: ["ignore", "pipe", "pipe"], windowsHide: true },
	);

	const guard = { added: new Set(), summary: null, failure: null };
	let isReady = false;
	let trouble = "";
	const ended = new Promise((resolve) => {
		let text = "";
		child.stdout.setEncoding("utf8");
		child.stdout.on("data", (data) => {
			const lines = (text + data).split(/\r?\n/);
			text = lines.pop();
			for (const line of lines) {
				const [word, ...rest] = line.split(" ");
				const said = rest.join(" ");
				if (word === "ready") isReady = true;
				else if (word === "started") guard.added.add(said);
				else if (word === "ended") guard.added.delete(said);
				else if (word === "summary") guard.summary = said;
				else if (word === "owner") guard.failure = new LeftAloneError();
				else if (word === "fault") guard.failure = new StudioError(`Every Studio of the test was stopped: ${said}.`);
				else if (word === "broken") trouble = said;
				if (word !== "ready") log(`guard: ${line}`);
			}
		});
		child.stderr.setEncoding("utf8");
		child.stderr.on("data", (data) => (trouble += data));
		child.on("error", (error) => (trouble += error.message));
		child.on("close", () => {
			if (guard.summary === null || trouble) {
				guard.failure ??= new StudioError(`The guard ended before the test: ${trouble.trim() || "it did not say why"}`);
			}
			resolve();
		});
	});

	/** Throws if the guard has stopped the test, or has ended itself. */
	guard.check = () => {
		if (guard.failure) throw guard.failure;
	};
	/** Ends the guard, and the Studios the test added if stop is set. Throws if it saw or heard anything. */
	guard.end = async ({ stop = false } = {}) => {
		if (stop) writeFileSync(`${until}.stop`, "");
		writeFileSync(until, "");
		await ended;
		for (const file of [until, `${until}.stop`]) rmSync(file, { force: true });
		guard.check();
	};

	const deadline = Date.now() + READY_MS;
	while (!isReady && !guard.failure && Date.now() < deadline) await sleep(50);
	if (!isReady) {
		if (!guard.failure) child.kill();
		guard.check();
		throw new StudioError(`The guard did not start within ${READY_MS / 1000} s.`);
	}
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
		find = leaveOwnersStudioAlone,
		guardWith = startGuard,
	} = {},
) {
	const { hidden } = await find();
	const guard = await guardWith(hidden.map((studio) => studio.pid));
	try {
		const result = await play(session, players, args, guard, { title, testMs, lookMs, closeMs });
		await guard.end();
		return result;
	} catch (error) {
		// If the guard stopped the test, that is why everything else failed.
		await guard.end({ stop: true });
		throw error;
	}
}

async function play(session, players, args, guard, { title, testMs, lookMs, closeMs }) {
	const luau = (code) => session.luau(code, "Edit");
	const silence = (mode) => luau(`local mode = "${mode}"\n${SILENCE}`);

	const said = await silence("add");
	if (!said.includes("The place is silent.")) throw new StudioError(`The place could not be silenced: ${said}`);
	// The Studios that start are loading, and the one that starts them may answer nothing meanwhile.
	markLoading();
	guard.check();
	await luau(startScript(players, JSON.stringify(args), title));

	const deadline = Date.now() + testMs;
	let text = WAITING;
	for (let misses = 0; text === WAITING; ) {
		await sleep(lookMs);
		guard.check();
		if (Date.now() > deadline) throw new StudioError(`The test did not end within ${testMs / 1000} s, so it was stopped.`);
		try {
			text = (await luau(READ_SCRIPT)).trim();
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
	await luau(CLEAR_SCRIPT);
	await silence("remove");
	if (guard.added.size > 0) throw new StudioError("The test's Studios did not close by themselves, so they were stopped.");
	const { ok, result } = JSON.parse(text);
	if (!ok) throw new StudioError(result);
	return result ?? null;
}
