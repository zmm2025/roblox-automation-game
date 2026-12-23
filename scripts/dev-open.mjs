// Builds the place and opens it in Studio. Options: --force, --show
//
// Studio is stopped and started again on the new build, hidden and muted. It is never asked to
// close a place, because that can bring up its "Save changes?" prompt, and a close request that met that prompt has
// hung Studio and frozen the PC (see tools/studio/process.mjs). Stopping Studio loses whatever was open, so this only
// does it when nothing can be lost: an earlier build of this place, or a new place nobody has put anything in.
// --force skips that check.
//
// A Studio on the owner's screen is left alone: this then does nothing and exits with code 4, --force or not.
//
// --show is for the owner, and is the one exception: it stops any Studio, a test's hidden one without asking, and
// Studio ends up on the main screen with its sound on, instead of hidden and muted.

import { leaveOwnersStudioAlone } from "../tools/studio/desktop.mjs";
import { killStudio } from "../tools/studio/process.mjs";
import { startOn } from "../tools/studio/session.mjs";
import { PLACE, buildPlace, main } from "./lib.mjs";
import { checkNothingToLose } from "./nothing-to-lose.mjs";

const show = process.argv.includes("--show");

await main(async () => {
	// Asked before the build, so a refusal comes at once. startOn asks again.
	if (!show) await leaveOwnersStudioAlone();
	buildPlace();
	// A hidden Studio holds a test's build and nothing of the owner's.
	if (show) await killStudio({ whose: "hidden" }).catch(() => {});
	if (!process.argv.includes("--force")) await checkNothingToLose({ show });
	const session = await startOn(PLACE, { show });
	await session.close();
	console.log(`Opened ${PLACE}`);
});
