// Stands in for Studio, so the scripts here can be tested against a Studio on the owner's screen without one. Load it
// before a script:
//
//   STAND_IN=<folder> node --import ./tools/studio/stand-in.mjs tools/studio/cli.mjs close
//
// No program is started while it is loaded: what the script tries to start is written to started.txt in the folder,
// one line each, and answered from studios.txt there. That file holds what desktop.ps1 would print, such as
// "101 owner", and a taskkill takes its Studios out of it. "101 error" makes desktop.ps1 fail while Studio 101 runs. So a script that fails to leave the owner's Studio alone
// shows up as a line in started.txt, and never reaches a real Studio.

import childProcess from "node:child_process";
import { appendFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";
import { syncBuiltinESMExports } from "node:module";
import net from "node:net";
import path from "node:path";

const STUDIOS = path.join(process.env.STAND_IN, "studios.txt");
const STARTED = path.join(process.env.STAND_IN, "started.txt");

const studios = () => (existsSync(STUDIOS) ? readFileSync(STUDIOS, "utf8").split("\n").filter(Boolean) : []);

/** What a program would have printed. */
function answer(program, args) {
	const script = args.find((arg) => arg.endsWith(".ps1"));
	const words = [program, ...(script ? [path.basename(script), ...args.slice(args.indexOf(script) + 1)] : args)];
	// Looking is allowed at any time, so it isn't written down.
	if (words[1] === "desktop.ps1") {
		return studios()
			.map((line) => (args.includes("-Answers") ? line : line.split(" ").slice(0, 2).join(" ")))
			.join("\n");
	}
	if (program === "tasklist") return studios().map((line) => `"RobloxStudioBeta.exe","${line.split(" ")[0]}"`).join("\n");
	appendFileSync(STARTED, words.join(" ") + "\n");
	if (program === "taskkill") {
		writeFileSync(STUDIOS, studios().filter((line) => !args.includes(line.split(" ")[0])).join("\n"));
	}
	return "";
}

childProcess.execFile = (program, args, options, done) => {
	const fails = args.some((arg) => arg.endsWith("desktop.ps1")) && studios().some((line) => line.endsWith(" error"));
	setImmediate(() => (fails ? done(new Error("no answer"), "", "") : done(null, answer(program, args), "")));
};
childProcess.spawnSync = (program, args) => ({ status: 0, stdout: answer(program, args), stderr: "" });
childProcess.spawn = (program, args) => {
	answer(program, args);
	throw new Error(`the stand-in does not start ${program}`);
};
// The connection to the hold process, which may be running for the real Studio.
net.connect = () => {
	const socket = new net.Socket();
	setImmediate(() => socket.destroy(new Error("the stand-in has no hold process")));
	return socket;
};
// The stand-in's Studios have made-up process ids. They run for as long as they are listed.
const kill = process.kill.bind(process);
process.kill = (pid, signal) => {
	if (signal !== 0) return kill(pid, signal);
	if (studios().some((line) => line.startsWith(`${pid} `))) return true;
	throw Object.assign(new Error("no such process"), { code: "ESRCH" });
};
syncBuiltinESMExports();
