// Lints and runs the unit tests. Extra arguments filter the tests by name: node scripts/test.mjs hash

import { generateNet, installPackages, main, run } from "./lib.mjs";

await main(() => {
	run("stylua", ["--check", "src", "tests", "tools/balance", "tools/sim"]);
	run("selene", ["src", "tests", "tools/balance", "tools/sim", "tools/studio"]);
	installPackages();
	generateNet();
	run("lune", ["run", "tests/run", ...process.argv.slice(2)]);
});
