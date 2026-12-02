import assert from "node:assert/strict";
import { pinnedBytes } from "./pins.mjs";

// Position-independent PlayTone from programs/DIGTONE.INC. The hardware
// service tests compare these bytes with TAS's assembly of that routine.
export const bounceTone = [122, 179, 200, 62, 64, 238, 128, 211, 1, 72, 13, 32, 253,
  27, 79, 122, 179, 121, 32, 241, 62, 64, 211, 1, 175, 201];

const changes = [
  ["40 REM tone beeps and the font gives its address",
    "40 REM the font service gives one glyph's rows"],
  ["50 DEF CALL vi = ROM 3: DEF CALL bp = ROM 4: DEF CALL ft = ROM 15",
    ["50 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17",
      "51 REM PlayTone lives in a fixed integer array",
      `52 DIM tt%(12): ta = VARPTR(tt%(0)): FOR i = 0 TO ${bounceTone.length - 1}: READ tb: POKE ta + i, tb: NEXT`,
      "53 DEF CALL bp = ta",
      `54 DATA ${bounceTone.slice(0, 13).join(", ")}`,
      `55 DATA ${bounceTone.slice(13).join(", ")}`].join("\n")],
  ['170 CALL ft: f = REG("HL"): CALL vw, hl = 256, de = f, bc = 768',
    '170 g$ = "12345678": FOR c% = 32 TO 127: CALL gl, b = c%, hl = g$: CALL vw, hl = 256 + 8 * (c% - 32), de = g$, bc = 8: NEXT'],
];

// Adapt font and tone in an LF source.
// Validate every complete line before
// replacing any of them. The caller's
// bytes and all other lines stay intact.
export function adaptBounce(raw) {
  const text = raw.toString("latin1");
  assert.ok(!/[\r\x1a]/.test(text), "BOUNCE source must be LF text without a CP/M terminator");
  const lines = text.split("\n");
  const positions = changes.map(([before]) => {
    const matches = lines.flatMap((line, at) => line === before ? [at] : []);
    assert.equal(matches.length, 1, `BOUNCE adaptation requires exactly one complete line ${before.split(" ")[0]}`);
    return matches[0];
  });
  for (const [i, [, after]] of changes.entries()) lines[positions[i]] = after;
  return Buffer.from(lines.join("\n"), "latin1");
}

// Check the upstream input's whole-file
// pin before adapting its hardware calls.
// The result is LF text. Media creation
// adds CRLF and the CP/M terminator.
export function bounceSource(root) {
  return adaptBounce(pinnedBytes(root, "BOUNCE.BAS"));
}
