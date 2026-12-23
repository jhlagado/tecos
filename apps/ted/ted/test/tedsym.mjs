// TED's workspace addresses for an image, from its map: NAME.sym beside
// NAME.COM, or ted.sym when the image is the only COM in its directory.
// The workspace moves with the code, so a test reads LENGTH, CURSOR and
// TEXCAP from the image's own map. Only an image whose file name begins
// "baseline" may lack one: it is taken to have the workspace at 2400h,
// as every build to 6d316cb has.

import { readdirSync, readFileSync } from "node:fs";
import { basename, dirname, join } from "node:path";

const FIXED = { LENGTH: 0x24c8, CURSOR: 0x24ca, TEXCAP: 0x2551 };

/** LENGTH, CURSOR, TEXCAP and any extra symbols from this image’s map. */
export function tedAddrs(path, extra = []) {
  const dir = dirname(path), files = readdirSync(dir);
  const named = (n) => files.find((f) => f.toLowerCase() === n.toLowerCase());
  const own = basename(path).replace(/\.com$/i, ".sym"), coms = files.filter((f) => /\.com$/i.test(f));
  const found = named(own) ?? (coms.length === 1 ? named("ted.sym") : undefined);
  const sym = found ? join(dir, found) : null;
  if (!sym) {
    if (!extra.length && /^baseline/i.test(basename(path))) return { ...FIXED, from: "2400h" };
    throw new Error(`${path}: no map (${basename(own)}, or ted.sym with the image alone in its directory)`);
  }
  const rows = readFileSync(sym, "utf8").trim().split(/\r?\n/).map((l) => l.trim().split(/\s+/));
  for (const [a, n] of rows) if (!/^[0-9A-F]{4}$/i.test(a) || !n) throw new Error(`${sym}: bad row "${a} ${n ?? ""}"`);
  const at = new Map(rows.map(([a, n]) => [n, parseInt(a, 16)]));
  const out = { from: sym };
  for (const n of [...Object.keys(FIXED), ...extra]) {
    if (!at.has(n)) throw new Error(`${sym}: no ${n}`);
    out[n] = at.get(n);
  }
  return out;
}

/** RAM's fill at power-on: RAMFILL=0x76 shows a variable TED never clears. */
export const RAMFILL = Number(process.env.RAMFILL ?? 0);
if (!Number.isInteger(RAMFILL) || RAMFILL < 0 || RAMFILL > 255) throw new Error(`RAMFILL ${process.env.RAMFILL}: want 0 to 255`);
