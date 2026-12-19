// TED's workspace addresses for an image, from the ted.sym beside it.
// The workspace moves with the code, so a test reads LENGTH, CURSOR and
// TEXCAP from the image's own map. An image with no map beside it is
// taken to have the workspace at 2400h, as every build to 6d316cb has.

import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";

const FIXED = { LENGTH: 0x24c8, CURSOR: 0x24ca, TEXCAP: 0x2551 };

/** The addresses of LENGTH, CURSOR and TEXCAP for the image at PATH. */
export function tedAddrs(path) {
  const sym = join(dirname(path), "ted.sym");
  if (!existsSync(sym)) return { ...FIXED, from: "2400h" };
  const at = new Map(readFileSync(sym, "utf8").trim().split(/\r?\n/)
    .map((l) => l.trim().split(/\s+/)).map(([a, n]) => [n, parseInt(a, 16)]));
  const out = { from: sym };
  for (const n of Object.keys(FIXED)) {
    if (!at.has(n)) throw new Error(`${sym}: no ${n}`);
    out[n] = at.get(n);
  }
  return out;
}
