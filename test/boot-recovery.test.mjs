// Bootstrap errors keep incomplete disk state out of normal command dispatch.
// Exercise real FCB/SPI failure and recovery, saved-drive startup, user escape
// and missing A, including actual minimal-RETN synthetic NMI stack checks.
import { test } from "node:test";
import assert from "node:assert/strict";
import { card, dirBlocks } from "./lib/coalesce.mjs";
import { Machine } from "./lib/machine.mjs";
import { romFor, volume, TEST_CLOCK } from "./lib/fixtures.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { watch } from "./lib/census.mjs";
import { finishBarePrompt } from "./lib/public-caller.mjs";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
const sha = (bytes) => createHash("sha256").update(bytes).digest("hex");
const classic = (m, at) => {
  assert.ok(at >= 0x8000 && at < 0xc000);
  return m.cpu.hardware.memory[at];
};
const word = (m, at) => classic(m, at) | (classic(m, at + 1) << 8);

function delayedStartup(syntheticNMI) {
  const image = card();
  volume(image, "A").write("STARTUP.CMD", Buffer.from("CON\r\n"), {
    text: true,
  });
  const imageBefore = sha(image);
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK });
  const byte = (at) => m.cpu.hardware.memory[at];
  const word = (at) => byte(at) | (byte(at + 1) << 8);
  const named = (name) => byte(m.sym(name));
  const run = (done, why) =>
    m.runUntil(() => (m.pumpInput(), done()), 30_000_000, why);
  run(
    () => m.pc === m.sym("CCPENT"),
    "cold bootstrap entry before CCP executes",
  );
  assert.equal(named("STPOS"), 0);
  assert.equal(m.sd.ready, true);
  assert.equal(m.expand, undefined);
  // Exercise the documented CCP entry register contract at a genuine cold
  // bootstrap boundary; B is intentional input, not a normal cold default, and
  // the 3 in the user nibble is there to be ignored.
  m.cpu.cpu.c = 0x31;
  if (syntheticNMI) {
    m.write(0x66, 0xed);
    m.write(0x67, 0x45); // Test-only minimal RETN, no OS handler guarantee.
  } else assert.ok(m.read(0x66) !== 0xed || m.read(0x67) !== 0x45);
  const census = watch(m);
  const refusedBlocks = dirBlocks(image, "B");
  let refuse = true,
    refusedReads = 0;
  const handle = m.sd.handleCommand.bind(m.sd);
  m.sd.handleCommand = (command) => {
    if (
      refuse &&
      command.cmd === 17 &&
      refusedBlocks.has(m.sd.resolveAddress(command.arg) / 512)
    ) {
      refusedReads++;
      m.sd.pendingResponse = [0x04];
      m.sd.delayBytes = 1;
      return;
    }
    return handle(command);
  };
  const labels = [
    "CCPENT",
    "WBOOTR",
    "FNRESET",
    "FNSEL",
    "STBOOT",
    "SCROPEN",
    "SCRLINE",
    "MLTAKE",
    "FNCIN",
    "SDINIT",
  ];
  const counts = Object.fromEntries(labels.map((n) => [n, 0]));
  counts.NMI = 0;
  const at = new Map(labels.map((n) => [m.sym(n), n]));
  at.set(0x66, "NMI");
  const step = m.step.bind(m);
  m.step = () => {
    const n = at.get(m.pc);
    if (n) counts[n]++;
    return step();
  };
  const recovery = () =>
    counts.FNCIN > 0 &&
    m.classicBankIn &&
    named("ERRMODE") === 0xff &&
    named("HKDEP") === 1 &&
    named("HKBUSY") === 0 &&
    word(m.sym("OLDSP")) === m.sym("CSTKTOP") - 2 &&
    word(word(m.sym("OLDSP"))) === m.sym("CCPRKEY") + 5 &&
    m.waitingForInput();
  const start = m.cycles,
    mark = m.output.length;
  run(
    recovery,
    "saved B selection failure enters recovery after buffering startup",
  );
  assert.equal(named("USERNO"), 0, "the entry byte's user nibble is not taken");
  assert.equal(named("STPOS"), 0x80, "startup is tried once");
  const script = () => ({
    open: named("SOPEN"),
    name: Buffer.from(Array.from({ length: 11 }, (_, i) => byte(m.sym("SFCB") + 1 + i))).toString(),
    record: word(m.sym("SFCB") + 33),
    offset: named("SOFF"),
    loaded: named("SLOAD"),
  });
  const load = script();
  assert.notEqual(load.open, 0, "STARTUP.CMD is open, pending");
  // SCROPEN leaves the script at record 0, offset 0, with no record buffered.
  assert.deepEqual([load.name, load.record, load.offset, load.loaded], ["STARTUP CMD", 0, 0, 0], "and no line read yet");
  assert.deepEqual(
    [
      counts.FNRESET,
      counts.FNSEL,
      counts.STBOOT,
      counts.SCROPEN,
      counts.SCRLINE,
      counts.MLTAKE,
    ],
    [1, 1, 1, 1, 0, 0],
  );
  assert.equal(
    refusedReads,
    1,
    "first failure really reaches B-directory SPI read",
  );
  const recoverySP = m.cpu.cpu.sp;
  const retries = [];
  for (const key of ["\r", "\n", "\r"]) {
    const previous = counts.FNCIN,
      resets = counts.FNRESET,
      selects = counts.FNSEL,
      refusedBefore = refusedReads;
    m.type(key);
    run(
      () => counts.FNCIN > previous && recovery(),
      "failed selection retry retains pending startup",
    );
    assert.equal(
      counts.FNRESET - resets,
      key === "\r" ? 1 : 0,
      "CRLF retries only once",
    );
    assert.equal(
      counts.FNSEL - selects,
      key === "\r" ? 1 : 0,
      "each reset succeeds and reaches saved-B selection",
    );
    assert.equal(
      refusedReads - refusedBefore,
      key === "\r" ? 1 : 0,
      "each failed selection reaches one refused SPI B-directory read",
    );
    assert.equal(m.cpu.cpu.sp, recoverySP);
    assert.equal(named("USERNO"), 0);
    assert.equal(named("STPOS"), 0x80);
    assert.deepEqual(script(), load);
    assert.deepEqual(
      [
        counts.SCROPEN,
        counts.SCRLINE,
        counts.MLTAKE,
        counts.WBOOTR,
      ],
      [1, 0, 0, 0],
    );
    retries.push({ key, counts: { ...counts }, sp: m.cpu.cpu.sp });
  }
  refuse = false;
  m.type("\r");
  run(
    () => m.ready() && /CON: TTY\r\nB:WORK>$/.test(m.text(mark)),
    "buffered startup executes after valid saved-drive restoration",
  );
  assert.equal(named("ERRMODE"), 0);
  assert.equal(named("USERNO"), 0, "the delayed startup line ran, in area 0");
  assert.equal(named("DEFDRV"), 1);
  const dph = m.sym("DPHTAB") + 16;
  assert.equal(word(m.sym("DEFDPB")), word(dph + 10));
  assert.equal(word(m.sym("DEFALV")), word(dph + 14));
  assert.ok(word(m.sym("LOGINV")) & 2);
  assert.equal(word(m.sym("WARMV")) & 2, 0);
  assert.deepEqual(
    [counts.SCROPEN, counts.MLTAKE, counts.WBOOTR, counts.SDINIT],
    [1, 1, 0, 0],
  );
  assert.equal(
    sha(image),
    imageBefore,
    "read-only bootstrap/startup does not alter card bytes",
  );
  const stacks = census();
  for (const [name, s] of Object.entries(stacks))
    assert.ok(
      s.deepest <= Math.floor((s.reserved * 3) / 4),
      name + " quarter-stack reserve",
    );
  if (syntheticNMI)
    assert.ok(counts.NMI > 0, "minimal test NMI actually entered");
  else assert.equal(counts.NMI, 0);
  const successful = {
    counts: { ...counts },
    stacks,
    cycles: m.cycles - start,
    text: m.text(mark),
    user: named("USERNO"),
    drive: named("DEFDRV"),
    sp: m.cpu.cpu.sp,
  };
  const normalization = finishBarePrompt(m);
  if (!syntheticNMI) {
    const allowances = { bdos: 8, bios: 12, ccp: 6, worker: 12 };
    for (const [name, s] of Object.entries(stacks))
      assert.ok(
        s.deepest + allowances[name] + 2 <= Math.floor((s.reserved * 3) / 4),
        name + " base plus service/NMI allowance",
      );
  }
}

function selectionRefusal() {
  const image = createContainer(
    [
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry: "G8M", label: "WORK", mount: "B" },
    ],
    { drives: 3 },
  );
  const imageBefore = sha(image);
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK });
  const byte = (a) => m.cpu.hardware.memory[a],
    word = (a) => byte(a) | (byte(a + 1) << 8),
    named = (n) => byte(m.sym(n));
  const run = (done, why) =>
    m.runUntil(() => (m.pumpInput(), done()), 20_000_000, why);
  run(
    () => m.pc === m.sym("CCPENT"),
    "legitimate cold bootstrap before installing a selection-refusal hook",
  );
  assert.equal(m.sd.ready, true);
  assert.equal(named("DRVIDX"), 1);
  assert.equal(m.expand, undefined);
  // A normal container must assign A. Deliberately install a normal-return
  // BIOS SELDSK hook which refuses selection, to test error4 robustness after
  // a legitimate mount; this does not claim a supported no-A cold card.
  const hook = 0x5000;
  [0x21, 0, 0, 0xc9].forEach((v, i) => m.write(hook + i, v));
  [0xc3, hook & 255, hook >> 8].forEach((v, i) =>
    m.write(m.sym("BIOSEL") + i, v),
  );
  const counts = Object.fromEntries(
    [
      "CCPENT",
      "WBOOTR",
      "FNRESET",
      "FNCIN",
      "STBOOT",
      "MLTAKE",
      "SDINIT",
      "SDWRITE",
    ].map((n) => [n, 0]),
  );
  const at = new Map(Object.keys(counts).map((n) => [m.sym(n), n]));
  const returns = [];
  let hookCalls = 0;
  const step = m.step.bind(m);
  m.step = () => {
    const n = at.get(m.pc);
    if (n) counts[n]++;
    if (m.pc === hook) hookCalls++;
    if (m.pc === m.sym("CCPRST") + 5)
      returns.push({ a: m.cpu.cpu.a, h: m.cpu.cpu.h });
    return step();
  };
  const recovery = () =>
    counts.FNCIN > 0 &&
    m.classicBankIn &&
    named("ERRMODE") === 255 &&
    named("HKDEP") === 1 &&
    named("HKBUSY") === 0 &&
    word(m.sym("OLDSP")) === m.sym("CSTKTOP") - 2 &&
    word(word(m.sym("OLDSP"))) === m.sym("CCPRKEY") + 5 &&
    m.waitingForInput();
  const mark = m.output.length,
    start = m.cycles;
  run(recovery, "selection error4 returns to distinct recovery input");
  const sp = m.cpu.cpu.sp;
  const retries = [];
  for (const key of ["x", "\r", "\n", "\r"]) {
    const resets = counts.FNRESET,
      inputs = counts.FNCIN;
    m.type(key);
    run(
      () => counts.FNCIN > inputs && recovery(),
      "unavailable A retry remains bounded",
    );
    assert.equal(counts.FNRESET - resets, key === "\r" ? 1 : 0);
    assert.equal(m.cpu.cpu.sp, sp);
    assert.equal(named("HKCNT"), 0);
    assert.equal(named("CPEND"), 0);
    assert.equal(word(m.sym("LOGINV")), 0);
    assert.equal(word(m.sym("WARMV")), 0);
    assert.equal(word(m.sym("DEFDPB")), 0);
    assert.equal(word(m.sym("DEFALV")), 0);
    assert.deepEqual(
      [
        counts.STBOOT,
        counts.MLTAKE,
        counts.WBOOTR,
        counts.SDINIT,
        counts.SDWRITE,
      ],
      [0, 0, 0, 0, 0],
    );
    retries.push({ key, counts: { ...counts }, sp: m.cpu.cpu.sp });
  }
  assert.deepEqual(returns, [
    { a: 255, h: 4 },
    { a: 255, h: 4 },
    { a: 255, h: 4 },
  ]);
  assert.equal(
    hookCalls,
    3,
    "each reset failure really takes the injected BIOS selection hook",
  );
  assert.equal(counts.CCPENT, 1);
  assert.equal(sha(image), imageBefore);
  assert.match(m.text(mark), /Disk reset failed\r\nEnter retries/);
  assert.deepEqual(m.violations, []);
}

for (const nmi of [false, true])
  test(`RIG4/5 saved-drive failure delays startup with ${nmi ? "minimal RETN NMI" : "base"} stack reserve`, () =>
    delayedStartup(nmi));
test(
  "RIG4/5 injected BIOS selection refusal returns error4 in bounded recovery",
  selectionRefusal,
);

// The documents' wording, from the shell's second stage.

test("the recovery, shell, container, compatibility and MON3 documents keep their stated wording", () => {
  const read = (n) => readFileSync(new URL(`../${n}`, import.meta.url), "utf8");
  const flat = (n) => read(n).replace(/\s+/g, " ");
  const recovery = flat("docs/recovery.md");
  for (const s of [
    "Each admitted outer BDOS, hardware service or returning BIOS call attempts one eligible dirty block before its normal work",
    "Updates already received merge into that block without duplicating its entry or moving its first-dirty position",
    "A frozen round records the eligible first-dirty order",
    "New arrivals join the next round; continuously arriving writes cannot indefinitely postpone a failed line's next retry",
    "Nested calls inherit that operation instead of starting another maintenance pass",
    "The worker owns a private stack and excludes unsafe bank/SD spans",
    "This is cooperative service, with no timer or wall-clock deadline",
    "The logged drive can keep multiple changed blocks",
    "Other drives retain their existing single pending-block boundary",
    "a file written one record at a time reaches the card once for each block when no failure episode is already open",
    "A read-only volume continues to refuse writes",
    "A directory write first tries all other dirty data in a bounded pass, then writes the directory block only if those prerequisites succeeded",
    "Either prerequisite or metadata failure rejects and drops that unpublished directory image",
    "Later retries must not publish rejected metadata",
    "Console input through BDOS1,6 input,10 or11 and BIOS CONIN drains pending data before waiting",
    "A complete pass attempts each eligible line once and continues after failure",
    "Failed acknowledged data remains dirty and queued, including across warm boot",
    "A maintenance failure during an unrelated call does not replace that call's functional result",
    "Function45's silent FFh mode defers notices without losing the event",
    "A block that a sequential write is still filling is held until writing moves on",
    "A private worker stack does not make BDOS generally reentrant",
    "Warm-boot flush failure also drops the remaining chained command text while retaining the failed data",
    "A program that hangs without calling the OS can hold data indefinitely",
    "committing record data alone does not finish an unclosed new file's metadata",
    "completed browser persistence are separate stages",
  ]) assert.ok(recovery.includes(s), `recovery.md: ${s}`);
  assert.doesNotMatch(recovery, /cross-call write coalescing is no longer promised/, "sequential writes coalesce across calls");
  assert.doesNotMatch(recovery, /Only warm boot drops a flushed line that still fails/, "warm boot retains failed acknowledged data");
  const shell = flat("docs/shell.md");
  for (const s of ["`CD NAME`", "`CD D:NAME`", "`CD ?`", "`B:GAMES>`", "`C:>`", "`CLS`", "`ECHO text`", "`PAUSE`", "`DIR /W` is the fast listing", "a file over 32 KiB on a G2M or G8M volume", "is shown at the next prompt", "BDOS 14 and comes back with no warm boot", "Power off and on gives the card's own drives"])
    assert.ok(shell.includes(s), `shell.md: ${s}`);
  const container = flat("docs/container-format.md");
  assert.match(container, /\| 15 \| 1 \| Reserved: written zero, never read/);
  assert.doesNotMatch(container, /--volume [^ ]*:wb/, "no :wb taught");
  const compat = flat("docs/compatibility.md");
  assert.ok(compat.includes("47,158 bytes"), "compatibility.md: 47,158 bytes");
  assert.doesNotMatch(compat, /46,564|45,568 is the least|47,152|47,038|44,288|44,032/, "the old ceiling's figures gone");
  // The card's standalone MON3.SVC, twelve pages, under the shell's
  // startup, and with VDP.SVC's three pages or GLCD.SVC's four too.
  assert.match(flat("docs/mon3.md"), /takes it to `AD00h` and the TPA from 47,158 bytes to \*\*44,032\*\*/);
  assert.match(flat("docs/mon3.md"), /it is `AA00h`, a TPA of \*\*43,264\*\*/);
  assert.match(flat("docs/mon3.md"), /`A900h`, \*\*43,008\*\*/);
  // The figures are measured ones: no doc speaks of a projection or of a qualification still to come.
  for (const n of ["README.md", "docs/shell.md", "docs/compatibility.md", "docs/memory-map.md", "docs/mon3.md"])
    assert.doesNotMatch(flat(n), /\bprojects? (word|A400h|text|41,|these)|projected|projections?\b|pending (current )?runtime|qualification must confirm|to be confirmed/i, `${n}: measured figures, stated plainly`);
  // No doc teaches MOUNT.COM or a volume marked written behind.
  for (const n of ["README.md", "docs/shell.md", "docs/recovery.md", "docs/compatibility.md", "docs/container-format.md", "docs/rom-services.md", "docs/wip.md", "docs/mon3.md"]) {
    const t = flat(n);
    assert.doesNotMatch(t, /MOUNT\.COM (is|on) |type MOUNT|`MOUNT B:/, `${n}: no MOUNT.COM taught`);
    assert.doesNotMatch(t, /B: is an empty work disk, written behind|B: written behind|WORK[^.]{0,20}written behind/, `${n}: no B: or WORK written behind`);
    assert.doesNotMatch(t, /`:wb`[^.]*writes|takes `:wb`/, `${n}: no :wb`);
  }
  // The brief's comments: bios.asm's above BWRITE, abi.inc's opening.
  const bios = read("src/bios.asm");
  const at = bios.indexOf("\n\nHKBI14:\n  call HKBENTER\n\nBWRITE:"); // BWRITE's hooked entry, which falls into it
  assert.ok(at > 0, "BWRITE under its hooked entry");
  const bw = bios.slice(bios.lastIndexOf("\n\n", at - 1), at);
  assert.match(bw.replace(/\n; /g, " "), /A directory write's success includes card output/);
  assert.doesNotMatch(bw, /Write-through success/);
  assert.match(read("src/abi.inc").replace(/\n; /g, " "), /An interface may also change in place with the version fields unchanged/);
});
