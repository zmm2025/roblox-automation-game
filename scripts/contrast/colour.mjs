// How far apart two colours are in brightness, as WCAG counts it, and what the game asks for. Colours are
// [red, green, blue], each 0 to 1. See "Contrast" in docs/design/ux-spec.md.

/** The least contrast for small text, for text that is big or outlined, and for what an icon draws. */
export const RATIOS = { text: 4.5, large: 3, icon: 3 };
/** Text at least this tall, in design pixels, counts as large. */
export const LARGE_TEXT = 24;
/** An outline at least this thick, in design pixels, carries what is inside it: it is seen as a line of its own. */
export const OUTLINE = 2;

export const fromHex = (code) => {
	const digits = code.replace("#", "");
	return [0, 2, 4].map((at) => parseInt(digits.slice(at, at + 2), 16) / 255);
};

export const toHex = (color) =>
	`#${color.map((part) => Math.round(Math.min(Math.max(part, 0), 1) * 255).toString(16).padStart(2, "0")).join("")}`;

export const lerp = (a, b, share) => a.map((part, i) => part + (b[i] - part) * share);

/** What a colour looks like over another when `alpha` of it shows. */
export const over = (color, behind, alpha) => lerp(behind, color, alpha);

export function luminance([red, green, blue]) {
	const linear = (part) => (part <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4);
	return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue);
}

/** 1 for the same brightness, up to 21 for black on white. */
export function contrast(a, b) {
	const [one, two] = [luminance(a), luminance(b)];
	return (Math.max(one, two) + 0.05) / (Math.min(one, two) + 0.05);
}

export const INK = fromHex("150A2B");

const GRADIENT_STEPS = 4;

/** The colours a gradient passes through, its two ends and between. */
export function along(stops) {
	if (stops.length !== 2) return stops;
	return Array.from({ length: GRADIENT_STEPS + 1 }, (_, i) => lerp(stops[0], stops[1], i / GRADIENT_STEPS));
}

/**
 * How well text reads: { ratio, needed, against }, `against` being the colour it is hardest to tell from. An outline of
 * at least OUTLINE sets the letters off when they can be told from it, and wherever it, or the letters themselves, can
 * be told from what is behind: a dark line on a dark panel shows nothing, so purple words with one are still purple on
 * purple. A thinner outline still helps, so the text only has to pass as large text does. `behind` is every colour
 * behind it (a gradient's two ends), or null over the 3D world, which can be any colour: there only an outline will do.
 */
export function judgeText({ color, size, stroke = 0, strokeColor = INK, behind }) {
	const needed = stroke > 0 || size >= LARGE_TEXT ? RATIOS.large : RATIOS.text;
	const hardest = (backs, ratioOn) =>
		backs.map((against) => ({ ratio: ratioOn(against), needed, against })).reduce((a, b) => (b.ratio < a.ratio ? b : a));
	if (stroke < OUTLINE) {
		if (behind === null) return { ratio: 1, needed, against: null };
		return hardest(behind, (back) => contrast(color, back));
	}
	const inside = { ratio: contrast(color, strokeColor), needed, against: strokeColor };
	if (behind === null || inside.ratio < needed) return inside;
	const outside = hardest(along(behind), (back) => Math.max(contrast(color, back), contrast(strokeColor, back)));
	return outside.ratio < inside.ratio ? outside : inside;
}
