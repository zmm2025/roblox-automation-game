// Studio only stays connected while some proxy process is alive, and needs several seconds to connect to a new one. The
// hold process keeps a proxy open, so other commands find Studio at once. It listens on a named pipe, which is how the
// CLI tells whether one is running: the pipe goes away with the process, so there is no stale state to clean up. It
// also kills a hidden Studio that has hung (see process.mjs).

import { spawn } from "node:child_process";
import net from "node:net";
import os from "node:os";
import { fileURLToPath } from "node:url";

import { StudioClient, StudioError, sleep } from "./client.mjs";
import { pingStudio, watchForHang } from "./process.mjs";

const PIPE = `\\\\.\\pipe\\deepbelt-studio-hold-${os.userInfo().username}`;
// The word a hold process answers in kind if it watches for hangs and never kills a Studio on the owner's screen. One
// from an older checkout answers any word it doesn't know with its pid alone, and is replaced. That checkout asks for
// OLD_WORD, and this process answers that too, so the two don't keep replacing each other.
const WORD = "spares-owner";
const OLD_WORD = "watching";
const CHECK_MS = 15000;
// Checks in a row without a Studio before the proxy is replaced, in case it lost its connection.
const CHECKS_BEFORE_RESTART = 3;

/** Sends a word to the running hold process. Resolves to its reply, or null if none is running. */
function ask(word) {
	return new Promise((resolve) => {
		const socket = net.connect(PIPE);
		let reply = "";
		socket.setEncoding("utf8");
		socket.setTimeout(3000, () => socket.destroy());
		socket.on("connect", () => socket.write(word + "\n"));
		socket.on("data", (data) => (reply += data));
		socket.on("error", () => resolve(null));
		socket.on("close", () => resolve(reply.trim() || null));
	});
}

export const holdPid = async () => Number((await ask("pid")) ?? 0) || null;

export async function stopHold() {
	const pid = await holdPid();
	if (pid) await ask("stop");
	return pid;
}

/** Starts a detached hold process unless one is running. Returns true if it started one. */
export async function ensureHold() {
	const reply = await ask(WORD);
	if (reply?.startsWith(WORD)) return false;
	if (reply) {
		await ask("stop");
		for (let i = 0; i < 50 && (await holdPid()); i++) await sleep(100);
	}
	const cli = fileURLToPath(new URL("./cli.mjs", import.meta.url));
	// Runs from the home folder, because a process's working directory can't be deleted and this one outlives worktrees.
	spawn(process.execPath, [cli, "hold"], {
		cwd: os.homedir(),
		detached: true,
		stdio: "ignore",
		windowsHide: true,
	}).unref();
	for (let i = 0; i < 50; i++) {
		await sleep(100);
		if (await holdPid()) return true;
	}
	throw new StudioError('The hold process did not start. Run "hold" in a terminal to see why.');
}

/** Runs the hold process in the foreground until it is stopped. */
export async function runHold(log) {
	let client = null;
	let stopping = false;

	const stop = async () => {
		stopping = true;
		await client?.close();
		process.exit(0);
	};

	const server = net.createServer((socket) => {
		socket.setEncoding("utf8");
		socket.on("error", () => {});
		socket.once("data", (word) => {
			const asked = word.trim();
			socket.end([WORD, OLD_WORD].includes(asked) ? `${asked} ${process.pid}\n` : `${process.pid}\n`);
			if (asked === "stop") socket.once("close", stop);
		});
	});
	await new Promise((resolve, reject) => {
		server.once("error", (error) => {
			reject(error.code === "EADDRINUSE" ? new StudioError("A hold process is already running.") : error);
		});
		server.listen(PIPE, resolve);
	});
	process.on("SIGINT", stop);
	process.on("SIGTERM", stop);
	log(`Holding the Studio connection open (pid ${process.pid}). Ctrl+C to stop.`);

	// This process outlives every command, so it is also the one that catches a Studio that hangs between commands.
	let pingId = null;
	// After a hang the Studio that was watched is gone, so the next one seen is new and gets its time to load.
	const watch = (fresh = false) =>
		watchForHang(
			(what) => {
				log(what);
				watch(true);
			},
			{ ping: () => pingStudio(client?.closed ? null : client, pingId), fresh },
		);
	watch();

	let connected = [];
	while (!stopping) {
		try {
			client = await StudioClient.start();
			let misses = 0;
			while (!stopping && !client.closed && misses < CHECKS_BEFORE_RESTART) {
				const studios = await client.studios();
				pingId = studios.find((studio) => studio.name)?.id ?? null;
				const names = studios.map((studio) => studio.name ?? "(no place open)");
				if (names.join() !== connected.join()) {
					log(names.length > 0 ? `Connected: ${names.join(", ")}` : "No Studio connected.");
					connected = names;
				}
				misses = names.length > 0 ? 0 : misses + 1;
				await sleep(names.length > 0 ? CHECK_MS : 5000);
			}
		} catch (error) {
			if (!stopping) log(`${error.message} Retrying.`);
		}
		await client?.close();
		if (!stopping) await sleep(2000);
	}
}
