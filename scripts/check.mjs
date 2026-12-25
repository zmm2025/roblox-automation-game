// Runs the checks CI runs. Give step names to run only those: node scripts/check.mjs format lint
// "quick" runs every step but the pacing check: node scripts/check.mjs quick

import { existsSync, mkdirSync, renameSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { checkHitShapes } from "./assets/hitshapes.mjs";
import {
	BUILD,
	ROOT,
	ScriptError,
	buildPlace,
	download,
	generateNet,
	installPackages,
	main,
	run,
	toolVersion,
} from "./lib.mjs";

/** Where the Luau that gets checked is. */
const LUAU = ["src", "tests", "tools/balance", "tools/sim"];

/** Downloads the Roblox API types that match the pinned luau-lsp. */
function robloxTypes() {
	const version = toolVersion("luau-lsp");
	const file = path.join(BUILD, `globalTypes-${version}.d.luau`);
	if (!existsSync(file)) {
		const url = `https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/${version}/scripts/globalTypes.None.d.luau`;
		mkdirSync(BUILD, { recursive: true });
		const part = `${file}.part`;
		download("Roblox's types", () => run("curl", ["-fsSL", "--max-time", "60", "-o", part, url]));
		renameSync(part, file);
	}
	return path.relative(ROOT, file).replaceAll("\\", "/");
}

/** Installs the types of Lune's own modules, which .luaurc points at. */
function luneTypes() {
	if (existsSync(path.join(os.homedir(), ".lune", ".typedefs", toolVersion("lune")))) return;
	// Run from build/, because this rewrites the .luaurc in the folder it runs in.
	mkdirSync(BUILD, { recursive: true });
	download("Lune's types", () => run("lune", ["setup"], { cwd: BUILD }));
}

/** Finds mistakes in the Luau. Selene needs Roblox's list of its own API, which a new machine doesn't have yet. */
function lint() {
	if (process.env.CI) download("Roblox's API", () => run("selene", ["update-roblox-std"]));
	run("selene", [...LUAU, "tools/studio"]);
}

const steps = {
	packages: installPackages,
	format: () => run("stylua", ["--check", ...LUAU]),
	lint,
	types: () => {
		installPackages();
		generateNet();
		luneTypes();
		const definitions = robloxTypes();
		run("rojo", ["sourcemap", "-o", "sourcemap.json"]);
		run("luau-lsp", [
			"analyze",
			"--platform=roblox",
			"--sourcemap=sourcemap.json",
			`--definitions:@roblox=${definitions}`,
			...LUAU,
		]);
	},
	unit: () => {
		installPackages();
		generateNet();
		run("lune", ["run", "tests/run"]);
	},
	balance: () => run("node", ["scripts/balance.mjs", "check"]),
	icons: () => run("node", ["scripts/assets.mjs", "check"]),
	offsets: () => run("node", ["scripts/ui-offsets.mjs"]),
	contrast: () => run("node", ["scripts/ui-contrast.mjs"]),
	clips: () => run("node", ["scripts/ui-clips.mjs"]),
	tools: () =>
		run("node", [
			"--test",
			// One file at a time: some start dozens of programs, and at the same time they run each other out of time.
			"--test-concurrency=1",
			"tools/heavy.test.mjs",
			"tools/balance/pace.test.mjs",
			"tools/studio/desktop.test.mjs",
			"tools/studio/process.test.mjs",
			"tools/studio/lock.test.mjs",
			"tools/studio/multiplayer.test.mjs",
			"tools/studio/guard.test.mjs",
			"tools/studio/align.test.mjs",
			"tools/studio/contrast.test.mjs",
			"scripts/ui-offsets.test.mjs",
			"scripts/ui-contrast.test.mjs",
			"tools/studio/phone.test.mjs",
			"scripts/ui-clips.test.mjs",
			"scripts/pre-push.test.mjs",
			"scripts/lib.test.mjs",
		]),
	hitshapes: checkHitShapes,
	docs: () => run("node", ["scripts/docs.mjs"]),
	build: buildPlace,
};

await main(async () => {
	// "quick" is every step but the pacing check, which takes most of the time and only a balance change can break.
	const quick = Object.keys(steps).filter((name) => name !== "balance");
	const asked = process.argv.slice(2).flatMap((name) => (name === "quick" ? quick : [name]));
	const names = asked.length > 0 ? asked : Object.keys(steps);
	const unknown = names.filter((name) => !Object.hasOwn(steps, name));
	if (unknown.length > 0) {
		throw new ScriptError(`No step called ${unknown.join(", ")}. Steps: ${Object.keys(steps).join(", ")}`);
	}
	for (const [index, name] of names.entries()) {
		console.log(`\n== ${name} (${index + 1} of ${names.length})`);
		try {
			await steps[name]();
		} catch (error) {
			// Name the step, whatever went wrong in it, so a failure is never hidden in the output above.
			const passed = names.slice(0, index);
			if (!(error instanceof ScriptError)) console.error(error);
			const reason = error instanceof Error ? error.message : String(error);
			throw new ScriptError(
				`The ${name} step failed: ${reason}` + (passed.length > 0 ? ` Passed before it: ${passed.join(", ")}.` : ""),
			);
		}
	}
	console.log(`\nPassed: ${names.join(", ")}`);
});
