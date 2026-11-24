// The chained-line change's mutants: each is tas/src with one edit,
// assembled with dist/TAS.COM, and must fail the cases named for it. One
// passes every case: the mutant without the room check at each statement
// after a backslash. The check is needed. The 128-character bound is tested
// at the line's end, after every statement on it has emitted, and a line
// that starts early in the source window can be several hundred characters,
// enough to emit past ROOMQ's 257-byte margin before its refusal. Here that
// overrun is never observable, since such a line is always refused, so the
// mutant's cases come out as recorded.
import assert from "node:assert/strict";
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { assemble } from "../tas.mjs";
import { DIST, ROOT, build, cases, chain, decode, expected, result } from "./chain-lib.mjs";

async function mutant(file, from, to) {
  const dir = mkdtempSync(join(tmpdir(), "chain-mut-"));
  try {
    cpSync(join(ROOT, "tas/src"), dir, { recursive: true });
    const text = readFileSync(join(dir, file), "latin1");
    const n = text.split(from).length - 1;
    assert.ok(n >= 1, `${file}: the edit's text is not there`);
    writeFileSync(join(dir, file), text.split(from).join(to), "latin1");
    const r = await assemble({ dir, root: "tas.asm", com: DIST });
    assert.equal(r.code, 0, r.console);
    const com = join(dir, "MUT.COM");
    writeFileSync(com, r.bytes);
    return { com, done: () => rmSync(dir, { recursive: true, force: true }) };
  } catch (e) { rmSync(dir, { recursive: true, force: true }); throw e; }
}

/** How many of the named cases give other than their recorded result. */
async function killed(com, file, out, names, dbg = false) {
  const want = expected(out);
  let n = 0;
  for (const c of cases(file).filter((x) => names.includes(x.name.split(" ")[0]))) {
    const r = await build(c.text, com);
    if ((dbg && !r.error ? decode(r.dbg) : result(r)) !== want.get(c.name)) n += 1;
  }
  return n;
}

const MUTANTS = [
  ["M1: STMTEND takes no backslash", "stmt.asm", "  jr nz,ONEEND\n", "  jr ONEEND\n", ["cases.txt", "cases.out", ["C01", "C02", "C04"]]],
  ["M2: an instruction doesn't stop at a backslash", "encode.asm", "  cp '\\\\'        ; Nor before a\n                 ; backslash.\n  jr z,.match\n", "", ["cases.txt", "cases.out", ["C04", "C05", "C34"]]],
  ["M3: % lines end at STMTEND", "cond.asm", "jp ONEEND ", "jp STMTEND", ["cases.txt", "cases.out", ["R07", "R16", "R17"]]],
  ["M4: no new statement after a gap", "dirs.asm", "  ld (DBGDONE),a\n  jr FILL", "  jr FILL", ["debug.txt", "debug.out", ["D03", "D04", "E03"], true]],
  ["M6: an empty statement is taken", "stmt.asm", "  call SKIPB\n  jr PIECE", "  call SKIPB\n  call EOLQ\n  jp z,LINEEND\n  cp '\\\\'\n  jr z,STMTEND\n  jr PIECE", ["cases.txt", "cases.out", ["R01", "R02", "R19"]]],
  ["M9: no bound on a line's code", "stmt.asm", "  jr c,LONG\n", "", ["lines.txt", "lines.out", ["B14", "B21", "F01"]]],
  ["M10: a colon no longer ends a first name's label", "stmt.asm", "  cp ':'         ; A colon makes it a", "  cp 0           ; A colon makes it a", ["cases.txt", "cases.out", ["L01", "L05", "C03"]]],
];

for (const [name, file, from, to, [cf, of, names, dbg]] of MUTANTS) {
  test(`${name}: fails its cases`, async () => {
    const m = await mutant(file, from, to);
    try { assert.equal(await killed(m.com, cf, of, names, dbg), names.length); } finally { m.done(); }
  });
}

test("M9 also takes 129 characters where the window allows", async () => {
  const m = await mutant("stmt.asm", "  jr c,LONG\n", "");
  try { assert.equal((await build(chain(129), m.com)).bytes?.length, 21); } finally { m.done(); }
});

test("M8, no room check after a backslash: every case as recorded, since an overrun before a refusal is not observable", async () => {
  const m = await mutant("stmt.asm", "  call ROOMQ     ; Room for its bytes,\n                 ; as for a new line.\n", "");
  try {
    for (const [cf, of, dbg] of [["cases.txt", "cases.out"], ["debug.txt", "debug.out", true], ["lines.txt", "lines.out"]])
      assert.equal(await killed(m.com, cf, of, cases(cf).map((c) => c.name.split(" ")[0]), dbg), 0, cf);
  } finally { m.done(); }
});
