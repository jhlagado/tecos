// Compare assembler peaks with and
// without the original capture work.
// Only the reviewed outer may launch
// either arm under one shared deadline.
const ENTRY = { usage: process.resourceUsage(), at: process.hrtime.bigint().toString() };
const assert = (await import('node:assert/strict')).default;
const fs = await import('node:fs');
const { createHash } = await import('node:crypto');
const { dirname, resolve, join, relative, isAbsolute } = await import('node:path');
const { fileURLToPath, pathToFileURL } = await import('node:url');
const HERE = dirname(fileURLToPath(import.meta.url));
const DESCRIPTOR = join(HERE, 'peak.dat');
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const need = (ok, message) => assert.ok(ok, message);
const owned = new Map(), ownedDirs = new Map();
let journal = null, journalBytes = 0, nextMark = 0, apiCalls = 0;
let previousRSS = ENTRY.usage.maxRSS;

function stable(path, maximum = 16 * 1024 * 1024, expected = null) {
  const fd = fs.openSync(path, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW | fs.constants.O_NONBLOCK);
  try {
    const before = fs.fstatSync(fd);
    need(before.isFile() && before.nlink === 1 && before.size <= maximum, 'bounded plain input');
    need(fs.realpathSync(path) === path, 'canonical input');
    const value = fs.readFileSync(fd);
    const after = fs.fstatSync(fd), named = fs.lstatSync(path);
    need(value.length === before.size && after.size === before.size &&
      after.ino === before.ino && after.dev === before.dev &&
      named.ino === before.ino && named.dev === before.dev &&
      after.mtimeMs === before.mtimeMs && after.ctimeMs === before.ctimeMs,
      'stable complete input');
    if (expected) need(value.length === expected.bytes && sha(value) === expected.sha256 &&
      (before.mode & 0o777) === Number.parseInt(expected.mode.slice(2), 8), 'input identity');
    return value;
  } finally { fs.closeSync(fd); }
}

need(process.argv.length === 4 && process.argv[2] === DESCRIPTOR &&
  ['1', '2'].includes(process.argv[3]), 'closed internal arm');
const PLAN_BYTES = stable(DESCRIPTOR, 2097152);
const PLAN = JSON.parse(PLAN_BYTES.toString('utf8'));
// Incomplete source cannot create inputs
// or enter the SDK while awaiting review.
need(PLAN.completeImplementation === true, 'ROMPRICE_INCOMPLETE_SOURCE');
need(PLAN.runtimeAuthority === false && PLAN.design.nativeQualification === false,
  'descriptor grants no runtime authority');
const GRANT_PATH = PLAN.design.rootOutputPaths.allocation.path;
const GRANT_BYTES = stable(GRANT_PATH, 16384);
const grant = JSON.parse(GRANT_BYTES.toString('utf8'));
need(grant.kind === 'ROMPRICE_EXECUTION_ALLOCATION' && grant.actualAuthority === true &&
  grant.state === 'ISSUED_BY_ROOT' && /^[0-9a-f]{40}$/.test(grant.publicationCommit ?? '') &&
  grant.descriptorSha256 === sha(PLAN_BYTES) && grant.descriptorBytes === PLAN_BYTES.length &&
  grant.workerSha256 === sha(stable(fileURLToPath(import.meta.url), 32768)), 'outside exact allocation');
need(grant.sourceAdmission === true && grant.originalPreflightPassed === true &&
  /^[1-9][0-9]*$/.test(grant.originalExternalEntryNs ?? ''), 'outside source and clock binding');
need(process.execPath === PLAN.node && process.cwd() === '/workspace/thorium' &&
  process.execArgv.length === 0 && process.env.NODE_OPTIONS === '--max-old-space-size=64' &&
  /^[1-9][0-9]*$/.test(process.env.ORIGO_GUARD ?? '') &&
  Number(process.env.ORIGO_GUARD) === process.ppid, 'real guard and interpreter');
const ARM = PLAN.design.arms[Number(process.argv[3]) - 1];
need(ARM.ordinal === Number(process.argv[3]) && ARM.allocated === false,
  'source declaration is not an actual grant');
need(grant.arms?.length === 2 && grant.arms[ARM.ordinal - 1] === ARM.root, 'closed arm roots');
need(process.umask(0o077) === 0o077, 'inherited private creation mask');
const ROOT = join(ARM.root, 'history');
const SRC = join(ROOT, 'src'), GEN = join(SRC, 'gen');
const maximumFile = 16 * 1024 * 1024;

function directory(path, recursive = false) {
  need(path === ARM.root || path.startsWith(ARM.root + '/'), 'owned directory scope');
  if (ownedDirs.has(path)) {
    const now = fs.lstatSync(path), old = ownedDirs.get(path);
    need(now.isDirectory() && !now.isSymbolicLink() && now.ino === old.ino &&
      now.dev === old.dev && (now.mode & 0o777) === 0o700, 'owned directory identity');
    return;
  }
  if (path !== ARM.root && !ownedDirs.has(dirname(path))) {
    need(recursive, 'parent already owned'); directory(dirname(path), true);
  }
  const parent = fs.lstatSync(dirname(path));
  need(parent.isDirectory() && !parent.isSymbolicLink() && fs.realpathSync(dirname(path)) === dirname(path),
    'plain canonical parent');
  fs.mkdirSync(path, { mode: 0o700 });
  const value = fs.lstatSync(path);
  need(value.isDirectory() && (value.mode & 0o777) === 0o700, 'private owned directory');
  ownedDirs.set(path, value);
}

function writeAll(fd, bytes) {
  let offset = 0;
  while (offset < bytes.length) {
    const count = fs.writeSync(fd, bytes, offset, bytes.length - offset);
    need(count > 0 && count <= bytes.length - offset, 'positive bounded write'); offset += count;
  }
}

function writeFileSync(path, value) {
  if (typeof path === 'number') {
    need(Buffer.isBuffer(value) && value.length <= maximumFile, 'complete capture Buffer bound');
    writeAll(path, value); return;
  }
  const bytes = Buffer.isBuffer(value) ? value : Buffer.from(value);
  need(bytes.length <= maximumFile, 'complete output file bound');
  need(path.startsWith(ARM.root + '/') && ownedDirs.has(dirname(path)), 'owned output scope');
  directory(dirname(path));
  const old = owned.get(path);
  if (old) {
    need(path.startsWith(GEN + '/') && sha(stable(path)) === old.sha256,
      'only owned generated inputs may be rewritten');
  }
  const flags = fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW |
    (old ? 0 : fs.constants.O_CREAT | fs.constants.O_EXCL);
  const fd = fs.openSync(path, flags, 0o600);
  try {
    const before = fs.fstatSync(fd);
    need(before.isFile() && before.nlink === 1 && (before.mode & 0o777) === 0o600,
      'private owned output');
    if (old) need(before.ino === old.ino && before.dev === old.dev, 'owned rewrite identity');
    fs.ftruncateSync(fd, 0); writeAll(fd, bytes); fs.fsyncSync(fd);
    const after = fs.fstatSync(fd), named = fs.lstatSync(path);
    need(after.size === bytes.length && after.ino === named.ino && after.dev === named.dev,
      'complete owned output');
    owned.set(path, { ino: after.ino, dev: after.dev, sha256: sha(bytes) });
  } finally { fs.closeSync(fd); }
  need(stable(path).equals(bytes), 'complete output readback');
}
const readFileSync = (path, encoding) => {
  const bytes = stable(path); return encoding ? bytes.toString(encoding) : bytes;
};
const mkdirSync = (path, options) => directory(path, options?.recursive === true);
const { closeSync, fsyncSync, lstatSync, openSync } = fs;

function row(index, usage, at, returned = apiCalls) {
  const phase = PLAN.design.phaseMarks[index];
  need(phase.ordinal === index && Number.isSafeInteger(usage.maxRSS * 1024) &&
    usage.maxRSS > 0 && usage.maxRSS >= previousRSS,
    'public actual SELF');
  previousRSS = usage.maxRSS;
  return { kind: 'ROMPRICE_SELF', arm: ARM.arm, ordinal: index, id: phase.id,
    label: phase.label, pid: process.pid, ppid: process.ppid, guard: process.env.ORIGO_GUARD,
    nativeCallsReturned: returned, captureCallsCompleted: calls,
    captureEnabled: ARM.captureEnabled, atNs: at, resourceUsage: usage,
    maxRSSKiB: usage.maxRSS, maxRSSBytes: usage.maxRSS * 1024 };
}
function mark(index, returned = apiCalls) {
  const usage = process.resourceUsage(), at = process.hrtime.bigint().toString();
  need(index === nextMark && index <= 16, 'ordered SELF journal');
  const bytes = Buffer.from(JSON.stringify(row(index, usage, at, returned)) + '\n');
  need(bytes.length <= 2048 && journalBytes + bytes.length <= 65536, 'complete journal bound');
  writeAll(journal, bytes); fs.fsyncSync(journal); journalBytes += bytes.length; nextMark++;
}

function checkGenerated(phase) {
  for (const expected of PLAN.design.phaseInputExpectedGeneratedBytes.filter(x => x.phase === phase)) {
    const value = stable(join(GEN, expected.name));
    need(value.length === expected.identity.bytes && sha(value) === expected.identity.sha256,
      'actual generated input ' + phase + '/' + expected.name);
  }
}
function checkAuthorities() {
  for (const [path, bytes, mode] of [[DESCRIPTOR, PLAN_BYTES, '0o644'], [GRANT_PATH, GRANT_BYTES, '0o600']])
    stable(path, bytes.length, { bytes: bytes.length, sha256: sha(bytes), mode });
}
function closeDirectories() {
  for (const path of Array.from(ownedDirs.keys()).reverse()) {
    directory(path); const fd = fs.openSync(path, fs.constants.O_RDONLY | fs.constants.O_DIRECTORY);
    try { fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  }
}
let assembleAtomProject, materializeAtomGeneration, writeAtomD8, writeAtomListing, format, geometryInfo;
const LIMIT = 16 * 1024 * 1024, TOTAL = 128 * 1024 * 1024;
const generated = ['config.asm', 'format.asm', 'font.asm', 'geom.asm'];
let calls = 0, written = 0;
function regular(path) {
  const value = lstatSync(path);
  assert.ok(value.isFile() && !value.isSymbolicLink());
  assert.equal(value.mode & 0o777, 0o600);
  assert.ok(value.size <= LIMIT);
  return readFileSync(path);
}

// Preserve typed bytes without turning a
// missing optional field into a value.
function serial(value) {
  let nodes = 0;
  const active = new Set();
  function convert(item, depth) {
    assert.ok(++nodes <= 1000000 && depth <= 128, 'finite capture value');
    if (item === null || typeof item === 'string' || typeof item === 'boolean') return item;
    if (typeof item === 'number') {
      assert.ok(Number.isSafeInteger(item), 'exact finite integer');
      return item;
    }
    assert.ok(typeof item === 'object' && !active.has(item), 'acyclic capture record');
    if (item instanceof Uint8Array) return {$type: 'Uint8Array', encoding: 'base64',
      byteLength: item.byteLength, data: Buffer.from(item).toString('base64')};
    assert.ok(Array.isArray(item) || Object.getPrototypeOf(item) === Object.prototype ||
      Object.getPrototypeOf(item) === null, 'plain record or array');
    active.add(item);
    let output;
    if (Array.isArray(item)) {
      assert.equal(Object.keys(item).length, item.length, 'dense ordinary array');
      output = item.map(child => convert(child, depth + 1));
    } else {
      output = Object.create(null);
      for (const [key, child] of Object.entries(item)) {
        if (child === undefined) {
          assert.equal(key, 'source', 'only the optional source may be absent');
        } else output[key] = convert(child, depth + 1);
      }
    }
    active.delete(item);
    return output;
  }
  return Buffer.from(JSON.stringify(convert(value, 0), null, 2) + '\n');
}

function put(directory, name, bytes) {
  if (typeof bytes === 'string') bytes = Buffer.from(bytes);
  assert.ok(Buffer.isBuffer(bytes) && bytes.length <= LIMIT && written + bytes.length <= TOTAL,
    'complete encoded capture size');
  const fd = openSync(join(directory, name), 'wx', 0o600);
  try { writeFileSync(fd, bytes); fsyncSync(fd); } finally { closeSync(fd); }
  written += bytes.length;
}

function captureAssembly({root, source, result, d8, writeAtomListing}) {
  assert.equal(root, ROOT);
  assert.equal(source, join(ROOT, 'src'));
  assert.ok(/^[1-9][0-9]*$/.test(process.env.ORIGO_GUARD ?? ''));
  assert.equal(Number(process.env.ORIGO_GUARD), process.ppid);
  assert.equal(process.env.NODE_OPTIONS, '--max-old-space-size=64');
  assert.ok(calls < 2, 'probe and final only');
  const phase = ['probe', 'final'][calls++];
  assert.deepEqual(Object.keys(result).sort(), ['core', 'execution', 'generation', 'memoryLayout', 'native', 'project']);
  assert.equal(result.native.status, 0);
  assert.equal(result.native.carry, 0);
  assert.deepEqual(result.generation.target, {start: 0, capacity: 65535});
  assert.ok(Array.isArray(result.generation.symbols) && Array.isArray(d8.symbols));
  assert.equal(typeof writeAtomListing, 'function');
  const capture = resolve(ROOT, '../capture');
  if (phase === 'probe') mkdirSync(capture, {mode: 0o700});
  const directory = join(capture, phase);
  mkdirSync(directory, {mode: 0o700});
  put(directory, 'project.dat', serial(result.project));
  put(directory, 'generat.dat', serial(result.generation));
  put(directory, 'native.dat', serial({native: result.native, execution: result.execution,
    core: result.core, memoryLayout: result.memoryLayout}));
  put(directory, 'map.dat', serial(d8));
  put(directory, 'symbols.dat', serial(result.generation.symbols));
  put(directory, 'source.lst', writeAtomListing(result.project, result.generation));
  for (const name of generated) put(directory, name, regular(join(source, 'gen', name)));
  const fd = openSync(directory, 'r');
  try { fsyncSync(fd); } finally { closeSync(fd); }
  console.log(JSON.stringify({kind: 'ROM814_CAPTURE', phase, calls, pid: process.pid,
    ppid: process.ppid, guard: process.env.ORIGO_GUARD, nativeStatus: result.native.status,
    nativeCarry: result.native.carry, nativeIntegration: false}));
}

const ROM_START = 0xc000;
const ROM_SIZE = 0x4000;
const RAMBIOS = 0xbf00; // src/layout.asm; the workspace below it sets TPATOP
const CPU_HZ = 4_000_000;
const BAUD = 4800;
const VERSION = { major: 0, minor: 1 };

const PROFILES = {
  debug80: { id: 1, nbanks: 9, tmsCols: 80, description: "Debug80 TEC-1G model: nine expansion banks, PICO9918 80 columns" },
  debug80t40: { id: 4, nbanks: 9, tmsCols: 40, description: "Debug80 TEC-1G model: nine expansion banks, PICO9918 40 columns" },
  debug80g32: { id: 3, nbanks: 9, tmsCols: 32, description: "Debug80 TEC-1G model: nine expansion banks, PICO9918 Graphics I, 32 columns" },
  board: { id: 2, nbanks: 1, tmsCols: 80, description: "TEC-1G as documented: EXPAND 0 only, PICO9918 80 columns" },
};

const hex = (value, width = 4) => `$${value.toString(16).toUpperCase().padStart(width, "0")}`;

// Match serial delays to 4800 baud on
// the 4 MHz CPU used by this build.
function serialTiming() {
  const bit = CPU_HZ / BAUD;
  const txdly = Math.round((bit - 49) / 16); // TXB loop: 49 + 16n T-states
  const rxdly = Math.round((bit - 38) / 16); // RXB loop: 38 + 16n
  const kbLate = 38; // longest gap between start-bit polls in the serial loops
  const rxhalf = Math.round((1.5 * bit - 51 - kbLate / 2) / 16); // edge to the middle of bit 0
  const txstop = Math.round((2 * bit) / 16) + 1;
  const rxpoll = Math.ceil((3.5 * bit) / 38); // CSTPOLL loop: 38 T-states
  for (const [name, n] of Object.entries({ txdly, rxdly, rxhalf, txstop, rxpoll })) {
    if (n < 1 || n > 255) throw new Error(`serial delay ${name}=${n} does not fit a byte`);
  }
  return {
    txdly,
    rxdly,
    rxhalf,
    txstop,
    rxpoll,
    txBitCycles: 49 + 16 * txdly,
    rxBitCycles: 38 + 16 * rxdly,
    bitCycles: bit,
  };
}

function writeGenerated(profile, wsbase) {
  mkdirSync(GEN, { recursive: true });
  const s = serialTiming();
  writeFileSync(
    resolve(GEN, "config.asm"),
    `; Generated by tools/build.mjs for profile ${profile.name}. Do not edit.
PROFILE EQU     ${profile.id}
NBANKS  EQU     ${profile.nbanks}
WSBASE  EQU     ${hex(wsbase)}
VERHI   EQU     ${VERSION.major}
VERLO   EQU     ${VERSION.minor}
ROMVER  EQU     ${hex((VERSION.major << 8) | VERSION.minor)}
TXDLY   EQU     ${s.txdly}
TXSTOP  EQU     ${s.txstop}
RXDLY   EQU     ${s.rxdly}
RXHALF  EQU     ${s.rxhalf}
RXPOLL  EQU     ${s.rxpoll}
TMSCOLS EQU     ${profile.tmsCols}
TMSNAME EQU     ${profile.tmsCols === 80 ? "$1000" : "$0800"}
`,
  );
  const h = format.header.fields;
  const d = format.descriptor.fields;
  writeFileSync(
    resolve(GEN, "format.asm"),
    `; Generated from format/format.json. Do not edit.
FMTMAJ  EQU     ${format.formatVersion.major}
HDRSZ   EQU     ${format.header.bytes}
DSCSZ   EQU     ${format.descriptor.bytes}
MAXVOL  EQU     ${format.header.maxVolumes}
MAXVOL0 EQU     ${format.header.maxVolumesMinor0}
DSCBLK0 EQU     ${format.header.descriptorsInBlock0}
HMAJOR  EQU     ${h.major.offset}
HMINOR  EQU     ${h.minor.offset}
HDRIVES EQU     ${h.drives.offset}
HTSUM   EQU     ${h.tableSum.offset}
HHDRSZ  EQU     ${h.headerBytes.offset}
HDSCSZ  EQU     ${h.descriptorBytes.offset}
HCOUNT  EQU     ${h.volumeCount.offset}
HBLOCKS EQU     ${h.containerBlocks.offset}
HCKSUM  EQU     ${h.checksum.offset}
HDESC   EQU     ${format.header.descriptorsOffset}
DVOLID  EQU     ${d.volumeId.offset}
DSTART  EQU     ${d.startBlock.offset}
DLEN    EQU     ${d.lengthBlocks.offset}
DGEOM   EQU     ${d.geometry.offset}
DFLAGS  EQU     ${d.flags.offset}
DMOUNT  EQU     ${d.mount.offset}
DLABEL  EQU     ${d.label.offset}
DFREAD  EQU     ${format.descriptor.flags.readOnly}
DUNMNT  EQU     ${format.descriptor.unmounted}
ALIGNB  EQU     ${format.descriptor.startAlignBlocks}
GEOCNT  EQU     ${format.geometries.length}
GEOESZ  EQU     6
`,
  );
  const lines = [
    "; Generated from format/format.json. Do not edit.",
    `FMTMAG: DB      "${format.header.magic}"`,
    "; Geometry table: id, 0, payload blocks, DPB address.",
    "GEOTAB:",
  ];
  for (const g of format.geometries) {
    lines.push(`        DB      ${g.id},0`, `        DW      ${g.payloadBlocks},DPB${g.id}`);
  }
  for (const g of format.geometries) {
    const p = geometryInfo(g).dpb;
    lines.push(
      `; ${g.name}: ${g.description}`,
      `DPB${g.id}:   DW      ${p.spt}`,
      `        DB      ${p.bsh},${p.blm},${p.exm}`,
      `        DW      ${p.dsm},${p.drm}`,
      `        DB      ${p.al0},${p.al1}`,
      `        DW      ${p.cks},${p.off}`,
    );
  }
  writeFileSync(resolve(GEN, "geom.asm"), lines.join("\n") + "\n");
  writeFileSync(resolve(GEN, "font.asm"), fontSource());
  return s;
}

// Encode the 96 console glyphs from
// format/font5x7.txt as DB rows.
function fontSource() {
  const text = readFileSync(resolve(ROOT, "format/font5x7.txt"), "utf8");
  const glyphs = new Map();
  let code;
  let rows;
  for (const line of text.split(/\r?\n/)) {
    if (line.trim() === "" || (line.startsWith("#") && !/^[#.]{5}$/.test(line))) continue;
    const head = /^= ([0-9A-F]{2})$/.exec(line);
    if (head) {
      code = parseInt(head[1], 16);
      rows = [];
      glyphs.set(code, rows);
      continue;
    }
    if (!/^[#.]{5}$/.test(line)) throw new Error(`font: bad row ${JSON.stringify(line)}`);
    rows.push(parseInt(line.replace(/#/g, "1").replace(/\./g, "0"), 2) << 3);
  }
  const out = ["; Generated from format/font5x7.txt. Do not edit.", "FONT:"];
  for (let c = 0x20; c < 0x80; c += 1) {
    const g = glyphs.get(c);
    if (!g || g.length !== 8) throw new Error(`font: glyph ${c.toString(16)} missing or not 8 rows`);
    out.push(`        DB      ${g.map((v) => "$" + v.toString(16).toUpperCase().padStart(2, "0")).join(",")}`);
  }
  return out.join("\n") + "\n";
}

let currentDefinitions = {};

async function assemble() {
  mark(apiCalls === 0 ? 6 : 12);
  const result = await assembleAtomProject({ root: SRC, entry: "rom.asm", definitions: currentDefinitions });
  mark(apiCalls === 0 ? 7 : 13, apiCalls + 1);
  apiCalls++;
  assert.deepEqual(Object.keys(result).sort(), ['core', 'execution', 'generation', 'memoryLayout', 'native', 'project']);
  assert.equal(result.native.status, 0); assert.equal(result.native.carry, 0);
  assert.deepEqual(result.generation.target, { start: 0, capacity: 65535 });
  const d8 = writeAtomD8(result.project, result.generation, { base: ROM_START });
  mark(apiCalls === 1 ? 8 : 14);
  if (ARM.captureEnabled) captureAssembly({ root: ROOT, source: SRC, result, d8, writeAtomListing });
  mark(apiCalls === 1 ? 9 : 15);
  const symbols = new Map();
  for (const symbol of d8.symbols) symbols.set(symbol.name, symbol.address ?? symbol.value);
  return { result, d8, symbols };
}

function symbolValue(symbols, name) {
  const value = symbols.get(name);
  if (typeof value !== "number") throw new Error(`symbol ${name} missing from the map`);
  return value;
}

function check(condition, message) {
  if (!condition) throw new Error(`placement check failed: ${message}`);
}

// Allocation limits by drive for the
// starter and four-volume 8 MiB cards.
const CARDS = { starter: [511, 2047], fourG8M: [2047, 2047, 2047, 2047] };

// Allocation vectors grow below WSBASE.
// Place the BDOS jump below them at
// the highest available xx06h address.
function cardLayout(wsbase, dsms) {
  const alvBase = wsbase - dsms.reduce((n, dsm) => n + (dsm >> 3) + 1, 0);
  const entry = ((alvBase - 9) & 0xff00) + 6;
  return { entry, alvBase, tpa: entry - 0x100 };
}

// Resident workspace size is independent
// of the profile. The probe measures it
// before the final placement is chosen.
let workspaceBytes;

async function buildProfile(name) {
  const profile = { name, ...PROFILES[name] };
  currentDefinitions = { TMS32: profile.tmsCols === 32 ? 1 : 0, TMS80: profile.tmsCols === 80 ? 1 : 0 };
  if (workspaceBytes === undefined) {
    writeGenerated(profile, 0x8000); checkGenerated('probe'); mark(5);
    const probe = await assemble();
    workspaceBytes = symbolValue(probe.symbols, "BDOSRME") - 0x8000; mark(10);
  }
  const wsbase = RAMBIOS - workspaceBytes;
  const serial = writeGenerated(profile, wsbase); checkGenerated('final'); mark(11);
  const { result, d8, symbols } = await assemble();

  for (const image of result.generation.images) {
    check(image.address >= ROM_START, `ROM byte emitted at ${hex(image.address)}`);
  }
  const { bytes } = materializeAtomGeneration(result.generation, { base: ROM_START, fill: 0xff });
  check(bytes.length <= ROM_SIZE, `image is ${bytes.length} bytes`);
  const rom = new Uint8Array(ROM_SIZE).fill(0xff);
  rom.set(bytes);

  const at = (n) => symbolValue(symbols, n);
  check(at("RESET") === 0xc000, "RESET must be at C000h");
  check(at("INT38") === 0xc038, "INT38 must be at C038h");
  check(at("COLD") < 0xc800, "cold boot entry must be inside the overlay window");
  check(at("CODEEND") <= at("ABITAB"), "code overruns the table at FF00h");
  check(at("ABITAB") === 0xff00, "ABI table must be at FF00h");
  check(at("RAMBIOS") === RAMBIOS, `RAM BIOS table must be at ${hex(RAMBIOS)}`);
  check(at("BDOSRME") === RAMBIOS, `the fixed workspace must end at the RAM BIOS table, not ${hex(at("BDOSRME"))}`);
  check(at("SDBYTE") === RAMBIOS + 51, "the state above the RAM BIOS table follows it");
  check(at("WSEND") <= 0xc000, `workspace ends at ${hex(at("WSEND"))}`);
  check((at("BENTRY") - at("BDOSBAS")) === 6, "BDOS entry is six bytes into the BDOS");
  check(at("BSTK") <= at("CCPRAM"), "BIOS stack overlaps the CCP workspace");

  const starter = cardLayout(at("WSBASE"), CARDS.starter);
  check(starter.entry - 0x100 >= 45830, `the starter card's TPA is ${starter.entry - 0x100} bytes`);

  const outDir = resolve(ROOT, "build", name);
  mkdirSync(outDir, { recursive: true });
  writeFileSync(resolve(outDir, "tecos.rom"), rom);
  writeFileSync(resolve(outDir, "tecos.d8.json"), JSON.stringify(d8, null, 2));

  const census = {
    profile: name,
    description: profile.description,
    nbanks: profile.nbanks,
    sha256: createHash("sha256").update(rom).digest("hex"),
    serial,
    rom: {
      bytes: ROM_SIZE,
      used: at("CODEEND") - ROM_START + (at("ABIEND") - at("ABITAB")),
      free: at("ABITAB") - at("CODEEND") + (0x10000 - at("ABIEND")),
      regions: [
        ["vectors and boot", at("RESET"), at("BIOSBAS")],
        ["BIOS", at("BIOSBAS"), at("CONINIT")],
        ["console", at("CONINIT"), at("SPIW")],
        ["SD driver", at("SPIW"), at("MOUNT")],
        ["volume mount", at("MOUNT"), at("FMTMAG")],
        ["format tables", at("FMTMAG"), at("DIAG")],
        ["diagnostics", at("DIAG"), at("CCPBAS")],
        ["CCP", at("CCPBAS"), at("CCPROM")],
        ["BDOS", at("BDOSBAS"), at("BDOSROM")],
        ["hardware services", at("HWSVC"), at("CODEEND")],
        ["ABI table", at("ABITAB"), at("ABIEND")],
      ].map(([label, start, end]) => ({ label, start, end, bytes: end - start })),
    },
    ram: {
      tpa: { start: 0x0100, end: starter.entry, bytes: starter.entry - 0x100, card: "starter" },
      bdosVector: starter.entry,
      cards: Object.fromEntries(Object.entries(CARDS).map(([k, dsms]) => [k, cardLayout(at("WSBASE"), dsms)])),
      fixedBase: at("WSBASE"),
      ramBios: at("RAMBIOS"),
      regions: [
        ["BDOS entry jump, starter card", starter.entry, starter.entry + 3],
        ["unused", starter.entry + 3, starter.alvBase],
        ["allocation vectors, starter card", starter.alvBase, at("WSBASE")],
        ["BIOS disk state and buffers", at("WSBASE"), at("BSTKB")],
        ["BIOS stack", at("BSTKB"), at("BSTK")],
        ["CCP state and stack", at("CCPRAM"), at("CCPRME")],
        ["BDOS state and stack", at("BDOSRAM"), at("BDOSRME")],
        ["RAM BIOS table", at("RAMBIOS"), at("SDBYTE")],
        ["SD, keyboard and GLCD state", at("SDBYTE"), at("WSEND")],
        ["unused", at("WSEND"), 0xc000],
      ].map(([label, start, end]) => ({ label, start, end, bytes: end - start })),
      stacks: {
        boot: { top: 0x8000 },
        bios: { base: at("BSTKB"), top: at("BSTK"), bytes: at("BSTK") - at("BSTKB") },
        ccp: { base: at("CSTKBAS"), top: at("CSTKTOP"), bytes: at("CSTKTOP") - at("CSTKBAS") },
        bdos: { base: at("STKBASE"), top: at("STKTOP"), bytes: at("STKTOP") - at("STKBASE") },
      },
    },
  };
  writeFileSync(resolve(outDir, "census.json"), JSON.stringify(census, null, 2) + "\n");
  return census;
}


try {
  checkAuthorities();
  directory(ARM.root);
  journal = fs.openSync(ARM.journal, fs.constants.O_WRONLY | fs.constants.O_CREAT |
    fs.constants.O_EXCL | fs.constants.O_NOFOLLOW, 0o600);
  const first = Buffer.from(JSON.stringify(row(0, ENTRY.usage, ENTRY.at)) + '\n');
  need(first.length <= 2048, 'initial SELF row');
  writeAll(journal, first); fs.fsyncSync(journal); journalBytes = first.length; nextMark = 1;
  mark(1); mark(2);
  ({ assembleAtomProject, materializeAtomGeneration, writeAtomD8, writeAtomListing } =
    await import(pathToFileURL(PLAN.design.api.module).href));
  ({ format, geometryInfo } = await import(pathToFileURL(PLAN.formatHelper).href));
  mark(3);
  for (const copy of ARM.projection) {
    const destination = resolve(ARM.root, relative(ARM.root, copy.destination));
    need(!isAbsolute(relative(ARM.root, destination)) && destination.startsWith(ARM.root + '/'),
      'closed copy destination');
    const bytes = stable(copy.source.path, maximumFile, copy.source);
    directory(dirname(destination), true); writeFileSync(destination, bytes);
  }
  mark(4);
  const census = await buildProfile('debug80');
  need(apiCalls === 2 && calls === (ARM.captureEnabled ? 2 : 0), 'two genuine calls');
  need(census.sha256 === PLAN.design.ROMOracle &&
    sha(stable(join(ROOT, 'build/debug80/tecos.rom'))) === PLAN.design.ROMOracle,
    'historical native ROM');
  closeDirectories(); checkAuthorities(); mark(16);
  fs.fsyncSync(journal); fs.closeSync(journal); journal = null;
  const last = row(17, process.resourceUsage(), process.hrtime.bigint().toString());
  const marker = JSON.stringify({ kind: 'ROMPRICE_LEAF_FINAL', actual: last,
    interpreterShutdownPending: true, nativeQualification: false });
  need(Buffer.byteLength(marker + '\n') <= 4096, 'final SELF marker bound');
  process.stdout.write(marker + '\n');
} catch (error) {
  console.error(error?.stack ?? String(error)); process.exitCode = 70;
} finally {
  if (journal !== null) {
    try { fs.fsyncSync(journal); } catch (error) { console.error(error?.stack ?? String(error)); process.exitCode = 70; }
    try { fs.closeSync(journal); } catch (error) { console.error(error?.stack ?? String(error)); process.exitCode = 70; }
  }
}
