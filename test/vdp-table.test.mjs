// abi.inc's VDPREG to VDPWID, and the places a debugger reads, against
// VDP.SVC's table (KD-485; the ROM's build checked the ROM console's table
// until the console left the ROM). Each entry is the word at its offset in
// VDBLK, and each place lies at its offset from VDBLK.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { ROOT } from "./lib/fixtures.mjs";

test("VDP.SVC's table matches abi.inc's offsets", async () => {
  const { file, symbols } = await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") });
  const inc = readFileSync(resolve(ROOT, "src/abi.inc"), "utf8");
  const offsets = new Map([...inc.matchAll(/^(VDP[A-Z]+)\s+EQU\s+(\d+)\b/gm)].filter((m) => m[1] !== "VDPWVER").map((m) => [m[1], Number(m[2])]));
  const entries = { VDPREG: "GFXREG", VDPFIL: "GFXFIL", VDPWR: "GFXWR", VDPRD: "GFXRD", VDPWID: "TMSWID" };
  const places = { VDPVRB: ["VDREC", 10], VDPTPD: ["VDTPD", 0], VDPTPS: ["VDTPS", 0] };
  assert.equal(offsets.size, Object.keys(entries).length + Object.keys(places).length + 1, "abi.inc's VDP offsets");
  const word = (at) => file[at] | (file[at + 1] << 8);
  const blk = symbols.VDBLK;
  assert.equal(file[blk + offsets.get("VDPVRB")], offsets.get("VDPVER"), "the record's version byte is VDPVER");
  for (const [n, label] of Object.entries(entries)) assert.equal(word(blk + offsets.get(n)), symbols[label], `${n} is ${label}`);
  for (const [n, [label, plus]] of Object.entries(places)) assert.equal(blk + offsets.get(n), symbols[label] + plus, `${n} is ${label}+${plus}`);
  assert.equal(Buffer.from(file.subarray(symbols.VDREC + 2, symbols.VDREC + 10)).toString("latin1"), "VDP     ", "the record's name");
  for (const [i, n] of ["VDTPD", "VDTPS", "VDMV"].entries()) assert.equal(symbols[n], symbols.VDTPD + i, `${n} follows VDTPD (TMSW's reset)`);
});
