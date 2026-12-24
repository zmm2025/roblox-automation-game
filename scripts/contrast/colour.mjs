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

/** The lowest contrast of a colour against any of several. */
export const worst = (color, others) => Math.min(...others.map((other) => contrast(color, other)));

export const INK = fromHex("150A2B");

/**
 * How well text reads: { ratio, needed, against }. An outline of at least OUTLINE is what the letters are seen against;
 * a thinner one still helps, so the text only has to pass as large text does. `behind` is every colour behind it (a
 * gradient's two ends), or null over the 3D world, which can be any colour: there only an outline will do.
 */
export function judgeText({ color, size, stroke = 0, strokeColor = INK, behind }) {
	const outlined = stroke > 0;
	const needed = outlined || size >= LARGE_TEXT ? RATIOS.large : RATIOS.text;
	if (stroke >= OUTLINE) return { ratio: contrast(color, strokeColor), needed, against: "outline" };
	if (behind === null) return { ratio: 1, needed, against: "world" };
	return { ratio: worst(color, behind), needed, against: "fill" };
}
