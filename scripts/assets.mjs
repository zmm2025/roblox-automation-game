// Turns the FBX files under assets/source into the models under assets/models. See assets/README.md.
//
//   node scripts/assets.mjs upload      uploads new and changed FBX files to Roblox
//   node scripts/assets.mjs import      reads the uploaded meshes back through the running Studio
//   node scripts/assets.mjs generate    writes assets/models from the lock file and the manifests
//   node scripts/assets.mjs all         all three, in that order
//
// Each step skips what is already done. upload needs ROBLOX_ASSETS_KEY_FILE, and import needs Studio.

import { generateModels } from "./assets/generate.mjs";
import { importMeshes } from "./assets/import.mjs";
import { uploadMeshes } from "./assets/upload.mjs";
import { ScriptError, main } from "./lib.mjs";

const steps = { upload: uploadMeshes, import: importMeshes, generate: generateModels };

await main(async () => {
	const [name, ...extra] = process.argv.slice(2);
	if (extra.length > 0 || (name !== "all" && !Object.hasOwn(steps, name ?? ""))) {
		throw new ScriptError(`usage: node scripts/assets.mjs <${[...Object.keys(steps), "all"].join("|")}>`);
	}
	for (const step of name === "all" ? Object.keys(steps) : [name]) await steps[step]();
});
