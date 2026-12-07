// The ROM's line editor (BDOS 10) as a test sees it: the caller's buffer at
// PARAM, its capacity at byte 0 and its count at byte 1, the text after
// them, and the cursor at LINPOS.

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

/** The buffer BDOS 10 is editing. */
export const lineBuffer = (m) => word(m, m.sym("PARAM"));

/** The capacity of the line being edited. */
export const lineMax = (m) => m.read(lineBuffer(m));

/** The count of the line being edited. */
export const lineCount = (m) => m.read(lineBuffer(m) + 1);

/** The text of the line being edited. */
export function lineText(m) {
  const p = lineBuffer(m);
  return String.fromCharCode(...Array.from({ length: m.read(p + 1) }, (_, i) => m.read(p + 2 + i)));
}

/** The cursor's offset in the line. */
export const linePos = (m) => m.read(m.sym("LINPOS"));

/** Runs until a BDOS 10 of capacity MAX waits for a key. */
export function waitLine(m, max, limit = 200_000_000, what = "line input") {
  m.runUntil(() => lineMax(m) === max && m.waitingForInput(), limit, what);
}
