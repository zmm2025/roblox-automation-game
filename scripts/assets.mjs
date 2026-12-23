// Turns the FBX files under assets/source into the models under assets/models, and the icons there into sprite sheets.
// See assets/README.md.
//
//   node scripts/assets.mjs upload      uploads new and changed FBX files to Roblox
//   node scripts/assets.mjs import      reads the uploaded meshes back through the running Studio
//   node scripts/assets.mjs generate    writes assets/models from the lock file and the manifests
//   node scripts/assets.mjs hitshapes   writes HitShapes.luau, the boxes the pointer is tested against, from the FBX files
//   node scripts/assets.mjs icons       packs and uploads the icons, and writes IconAtlas.luau
//   node scripts/assets.mjs all         all of them, in that order
//   node scripts/assets.mjs atlas       rewrites IconAtlas.luau from the sheets already uploaded, without uploading
//   node scripts/assets.mjs check       checks the icons are uploaded as they are, and drawn centred or corrected
//
// Each step skips what is already done. upload and icons need ROBLOX_ASSETS_KEY_FILE, and import needs
// Studio.

import { generateModels } from "./assets/generate.mjs";
import { writeHitShapes } from "./assets/hitshapes.mjs";
import { checkIcons, uploadIcons } from "./assets/icons.mjs";
import { importMeshes } from "./assets/import.mjs";
import { uploadMeshes } from "./assets/upload.mjs";
import { ScriptError, main } from "./lib.mjs";

const steps = {
	upload: uploadMeshes,
	import: importMeshes,
	generate: generateModels,
	hitshapes: writeHitShapes,
	icons: uploadIcons,
};

/** Prints the icons drawn off centre, which IconAtlas.luau corrects. */
function reportIcons(write) {
	const offCentred = checkIcons({ write });
	const percent = (value) => `${(value * 100).toFixed(1)}%`;
	for (const { name, off } of offCentred) {
		console.log(`icon_${name}.png is drawn ${percent(off.x)} across, ${percent(off.y)} down: centred by IconAtlas.luau`);
	}
	console.log(`Icons: up to date, ${offCentred.length} drawn off centre and corrected.`);
}
const offline = { atlas: () => reportIcons(true), check: () => reportIcons(false) };

await main(async () => {
	const [name, ...extra] = process.argv.slice(2);
	if (extra.length === 0 && Object.hasOwn(offline, name ?? "")) return offline[name]();
	if (extra.length > 0 || (name !== "all" && !Object.hasOwn(steps, name ?? ""))) {
		const names = [...Object.keys(steps), "all", ...Object.keys(offline)];
		throw new ScriptError(`usage: node scripts/assets.mjs <${names.join("|")}>`);
	}
	for (const step of name === "all" ? Object.keys(steps) : [name]) await steps[step]();
});
