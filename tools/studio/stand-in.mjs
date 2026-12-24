// Stands in for Studio, so the scripts here can be tested against a Studio on the owner's screen without one. Load it
// before a script:
//
//   STAND_IN=<folder> node --import ./tools/studio/stand-in.mjs tools/studio/cli.mjs close
//
// No program is started while it is loaded: what the script tries to start is written to started.txt in the folder,
// one line each, and so is every tool it calls in a Studio, as "<process id> <tool>". So a script that fails to leave
// the owner's Studio alone shows up there, and never reaches a real Studio.
//
// studios.txt in the folder says which Studios are running, one line each: what desktop.ps1 would print for it, and
// after that the place it has open, if not the game's: "101 owner answering Other.rbxl".
//
// - "101 error" makes desktop.ps1 fail while Studio 101 runs.
// - A line "---" separates what is running now from what is running after desktop.ps1 is next asked.
// - A taskkill takes its Studios out.
//
// The folder can also hold offline.txt, for a Studio that never connects, and remove-on-ask.txt, which names a folder
// to delete the next time desktop.ps1 is asked.

import childProcess from "node:child_process";
import { EventEmitter } from "node:events";
import { appendFileSync, existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { syncBuiltinESMExports } from "node:module";
import net from "node:net";
import path from "node:path";
import { PassThrough } from "node:stream";

const inFolder = (name) => path.join(process.env.STAND_IN, name);
const STUDIOS = inFolder("studios.txt");
const REMOVE = inFolder("remove-on-ask.txt");
const note = (line) => appendFileSync(inFolder("started.txt"), line + "\n");

const stages = () => (existsSync(STUDIOS) ? readFileSync(STUDIOS, "utf8").split("---\n") : [""]);
const studios = () => stages()[0].split("\n").filter(Boolean);

function askDesktop(answers) {
	const now = studios();
	if (stages().length > 1) writeFileSync(STUDIOS, stages().slice(1).join("---\n"));
	if (existsSync(REMOVE)) {
		rmSync(readFileSync(REMOVE, "utf8"), { recursive: true, force: true });
		rmSync(REMOVE);
	}
	if (now.some((line) => line.endsWith(" error"))) return null;
	return now.map((line) => line.split(" ").slice(0, answers ? 3 : 2).join(" ")).join("\n");
}

/** What a program would have printed. Null if it would have failed. */
function answer(program, args, env) {
	// desktop.ps1. Looking is allowed at any time, so it isn't written down.
	if (env?.STUDIO_DESKTOP_SCRIPT?.includes("GetThreadDesktop")) return askDesktop(args.at(-1).endsWith("-Answers"));
	if (program === "tasklist") return studios().map((line) => `"RobloxStudioBeta.exe","${line.split(" ")[0]}"`).join("\n");
	const script = args.find((arg) => arg.endsWith(".ps1"));
	note([program, ...(script ? [path.basename(script), ...args.slice(args.indexOf(script) + 1)] : args)].join(" "));
	if (program === "taskkill") {
		const left = studios().filter((line) => !args.includes(`PID eq ${line.split(" ")[0]}`));
		writeFileSync(STUDIOS, [left.join("\n") + "\n", ...stages().slice(1)].join("---\n"));
	}
	return "";
}

/** The proxy that Studio's tools are called through (see client.mjs). It lists the Studios running at the time. */
function proxy() {
	const child = Object.assign(new EventEmitter(), { stdin: new PassThrough(), stdout: new PassThrough(), exitCode: null });
	const listed = () =>
		studios().map((line) => {
			const [pid, , , place = "Deepbelt.rbxl"] = line.split(" ");
			return { id: `studio-${pid}`, name: place, file: place, mode: "Edit" };
		});
	const call = ({ name, arguments: args }) => {
		if (name === "list_roblox_studios") return JSON.stringify({ studios: listed() });
		note(`${args.studio_id.replace("studio-", "")} ${name}`);
		return "done";
	};
	child.stdin.setEncoding("utf8");
	child.stdin.on("data", (text) => {
		for (const line of text.split("\n").filter(Boolean)) {
			const { id, method, params } = JSON.parse(line);
			if (id === undefined) continue;
			const result = method === "tools/call" ? { content: [{ type: "text", text: call(params) }] } : {};
			child.stdout.write(JSON.stringify({ jsonrpc: "2.0", id, result }) + "\n");
		}
	});
	child.stdin.on("end", () => {
		child.exitCode = 0;
		child.emit("exit", 0);
	});
	return child;
}

childProcess.execFile = (program, args, options, done) => {
	setImmediate(() => {
		const text = answer(program, args, options.env);
		if (text === null) done(new Error("no answer"), "", "");
		else done(null, text, "");
	});
};
childProcess.spawnSync = (program, args) => ({ status: 0, stdout: answer(program, args), stderr: "" });
childProcess.spawn = (program, args) => {
	if (program === "cmd.exe" && !existsSync(inFolder("offline.txt"))) return proxy();
	answer(program, args);
	throw new Error(`the stand-in does not start ${program}`);
};
// The hold process. The real one may be running for the real Studio, so it is never asked.
net.connect = () => {
	const socket = Object.assign(new EventEmitter(), { setEncoding() {}, setTimeout() {}, destroy() {} });
	socket.write = (word) =>
		setImmediate(() => {
			socket.emit("data", `${word.trim()} 1\n`);
			socket.emit("close");
		});
	setImmediate(() => socket.emit("connect"));
	return socket;
};
// The stand-in's Studios have made-up process ids. They run for as long as they are listed.
const kill = process.kill.bind(process);
process.kill = (pid, signal) => {
	if (signal !== 0) return kill(pid, signal);
	if (studios().some((line) => line.startsWith(`${pid} `))) return true;
	throw Object.assign(new Error("no such process"), { code: "ESRCH" });
};
// client.mjs only works on Windows, with Studio's proxy installed. These tests run anywhere.
Object.defineProperty(process, "platform", { value: "win32" });
const exists = existsSync;
const { default: fs } = await import("node:fs");
fs.existsSync = (file) => String(file).endsWith("mcp.bat") || exists(file);
syncBuiltinESMExports();
