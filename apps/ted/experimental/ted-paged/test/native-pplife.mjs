// Native Save lifecycle: repeated resizing Saves, each reserving, capturing and
// sealing a catalog, recording, preparing, moving and retiring it natively.
import assert from 'node:assert/strict';
import {readFileSync, writeFileSync, mkdirSync} from 'node:fs';
import {dirname, resolve, join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32} from 'node:zlib';
import {assemble} from '../../../tools/tas.mjs';
import {symbols} from '../../../tools/dbg-sym.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const {boot, standardCard, volume} = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const rows = [];
const files = ['bdprobe.asm', 'dirpage.asm', 'crc32.asm', 'dstream.asm', 'dguard.asm', 'dalloc.asm', 'dcreate.asm', 'crprobe.asm', 'cseal.asm', 'csprobe.asm', 'idcore.asm', 'ribind.asm', 'rbprobe.asm', 'rrecord.asm', 'ppart.asm', 'ppmove.asm', 'ppprobe.asm'];
const sources = Object.fromEntries(files.map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))]));
const runnerSha256 = sha(readFileSync(fileURLToPath(import.meta.url)));
const runtimePaths = ['test/lib/fixtures.mjs', 'host/machine.mjs', 'tools/lib/cpmfs.mjs', 'node_modules/@jhlagado/debug80-runtime/dist/platforms/tec1g/sd-spi.js'];
const runtimeHashes = Object.fromEntries(runtimePaths.map(f => [f, sha(readFileSync(join(tecos, f)))]));
const bin = await assemble({dir: join(root, 'experimental/ted-paged/src'), root: 'ppprobe.asm', out: 'PP.COM'});
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg));
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const setword = (m, p, n) => { m.write(p, n & 255); m.write(p + 1, n >> 8); };
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> 8 * i & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({length: n}, (_, i) => m.read(p + i)));
const NAMES = {old: 'SOURCE  TXT', prior: 'PRIOR   TXT', new: 'EXPORT  TXT'};
// BDOS services a read-only inspector must never reach.
const MUTATING = [16, 19, 21, 22, 23, 30, 34, 40, 45, 48];
const MOVING = [19, 21, 22, 30, 40, 45];

function bytes(n, c) {
  if (n === 0) return Buffer.alloc(0);
  const b = Buffer.alloc(n, c);
  if (n > 10) { b[2] = 0; b[3] = 233; b[5] = 13; b[6] = 10; }
  return Buffer.concat([b, Buffer.from([26, 87])]);
}

function setup(drive, {oldSize = 65537, newSize = 32769, user = 0} = {}) {
  const image = standardCard(), letter = drive === 1 ? 'A' : 'B', v = volume(image, letter);
  volume(image, 'A').write('PP.COM', bin.bytes);
  v.write('SOURCE.TXT', bytes(oldSize, 65), {user});
  v.write('EXPORT.TXT', bytes(newSize, 66), {user});
  v.write('KEEP.BIN', Buffer.alloc(256, 119));
  v.write('SOURCE.TXT', Buffer.alloc(128, 113), {user: user === 1 ? 2 : 1});
  for (let i = 0; i < 8; i++) v.write('ROW' + String(i).padStart(5, '0') + '.TXT', Buffer.alloc(0));
  const p = {image, drive, letter, user, records: v.entries / 4};
  v.write('CATALOG.DAT', Buffer.alloc((p.records + 1) * 128), {user});
  snapshot(p);
  assert.deepEqual(v.verify(), []);
  return p;
}

function snapshot(p) {
  const v = volume(p.image, p.letter), body = Buffer.from(v.data.subarray(0, v.entries * 32)), h = Buffer.alloc(128);
  h.write('DCS1'); h[4] = 1; h[5] = p.drive; h[6] = p.user; h[7] = 1;
  h.writeUInt32LE(0x13579bdf, 8); h.writeUInt32LE(1, 12);
  h.writeUInt16LE(v.entries, 16); h.writeUInt16LE(p.records, 18); h.writeUInt16LE(p.records + 1, 20);
  h.writeUInt32LE(crc32(body), 22); h.write('CATALOG DAT', 26); h.writeUInt32LE(crc32(h.subarray(0, 124)), 124);
  putfile(p, Buffer.concat([body, h]));
}

const clone = p => ({...p, image: Buffer.from(p.image)});
const file = p => Buffer.from(volume(p.image, p.letter).read('CATALOG.DAT', {user: p.user}));
function putfile(p, b) {
  const v = volume(p.image, p.letter), f = v.find('CATALOG.DAT', p.user);
  for (let i = 0; i < b.length; i += 128) v.data.set(b.subarray(i, i + 128), f.entries[0].blocks[Math.floor(i / v.blockBytes)] * v.blockBytes + i % v.blockBytes);
}
function reseal(p, b) {
  const h = b.subarray(p.records * 128);
  h.writeUInt32LE(crc32(h.subarray(0, 124)), 124);
  putfile(p, b);
}

function machine(p) {
  const m = boot(p.image), cpu = m.cpu.cpu;
  m.type('PP\r');
  m.runUntil(() => m.pc === s.PARK, 1e9);
  m.write(s.DPDRIVE, p.drive); put(m, s.DSNONCE, 0x13579bdf); put(m, s.DSSEQ, 1); m.write(s.RIFAST, 1);
  const wboot = word(m, 1), biosRead = wboot + 36, biosWrite = wboot + 39;
  const trace = [], step = m.step.bind(m), cut = {};
  let inject = null, pending = null, biosFault = null, biosPending = null, ppReads = 0, biosWrites = 0;
  m.step = () => {
    if (m.pc === biosWrite) biosWrites++;
    if (m.pc === biosRead) {
      const ret = word(m, cpu.sp);
      if (ret > s.PPREAD && ret < s.PPADDR) {
        ppReads++;
        if (biosFault && ppReads === biosFault.at) biosPending = {pc: ret, sp: cpu.sp + 2};
      }
    }
    if (m.pc === 5) {
      trace.push({fn: cpu.c});
      if (inject && inject.remaining && cpu.c === inject.fn && --inject.left === 0) {
        inject.remaining--;
        const ret = {pc: word(m, cpu.sp), sp: cpu.sp + 2};
        if (inject.mode === 'before') { cpu.pc = ret.pc; cpu.sp = ret.sp; cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; } else pending = ret;
      }
    }
    const q = step();
    if (pending && m.pc === pending.pc && cpu.sp === pending.sp) { cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; pending = null; }
    if (biosPending && m.pc === biosPending.pc && cpu.sp === biosPending.sp) { cpu.a = 1; biosPending = null; biosFault.hit = true; }
    return q;
  };
  const call = (entry, stopWrite = 0) => {
    const at = trace.length, start = m.cycles, before = Buffer.from(p.image);
    let writes = 0;
    ppReads = 0; biosWrites = 0;
    m.sd.onWrite = () => { writes++; if (stopWrite < 0 && writes === -stopWrite) throw cut; };
    if (entry !== 'PPCHECK') m.write(s.RPFMASK, 1);
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8); cpu.pc = s[entry];
    let stopped = false;
    try { m.runUntil(() => m.pc === s.PARK, 4e9); } catch (e) { if (e !== cut) throw e; stopped = true; }
    m.sd.onWrite = undefined;
    assert.deepEqual(m.violations, []);
    const t = trace.slice(at);
    if (['PPPREP', 'PPMOVE'].includes(entry)) assert.deepEqual(t.filter(x => MOVING.includes(x.fn)), [], 'mover reached a service it never needs');
    if (entry === 'PPCHECK') {
      assert.deepEqual(t.filter(x => MUTATING.includes(x.fn)), [], 'inspector reached a mutating BDOS service');
      assert.equal(writes, 0, 'inspector issued an SD write');
      assert.equal(biosWrites, 0, 'inspector reached BIOS WRITE');
      assert.deepEqual(Buffer.from(p.image), before, 'inspector changed the card');
    }
    return {
      error: m.read(s.DPERR), ok: m.read(s.PPOK), state: m.read(s.PPSTATE), rpok: m.read(s.RPOK), rfresh: m.read(s.RPFOK),
      counts: [...ram(m, s.PPCNT, 4)], flag: m.read(s.PPFLAG), wstate: m.read(s.PPWSTATE), renameCalls: t.filter(x => x.fn === 23).length, flushCalls: t.filter(x => x.fn === 48).length, pending: m.read(s.DPPEND), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4e6,
      biosRecordReads: entry === 'PPCHECK' ? ppReads : undefined, bdosRecordReads: t.filter(x => x.fn === 33).length,
      searchCalls: t.filter(x => [17, 18].includes(x.fn)).length, actualSectorWrites: writes, stopped,
    };
  };
  const bdos = (fn, param = 0) => { m.write(s.FN, fn); setword(m, s.PARAM, param); call('INVOKE'); return m.read(s.RESULT); };
  bdos(45, 255);
  if (p.user) bdos(32, p.user);
  return {
    m, call, bdos,
    fault(fn, n = 1, mode = 'after') { inject = {fn, left: n, remaining: 1, mode}; return () => { assert.equal(inject.remaining, 0); inject = null; }; },
    biosFault(at) { biosFault = {at}; return () => { assert.equal(biosFault.hit, true); biosFault = null; }; },
  };
}

function id(p, name) {
  const b = Buffer.from(volume(p.image, p.letter).read(name, {user: p.user})), q = Buffer.alloc(25), sub = b.indexOf(26);
  q.writeUInt32LE(crc32(b)); q.writeUInt32LE(b.length / 128, 4); q.writeUInt32LE(sub < 0 ? b.length : sub, 8);
  q[12] = p.user; q[13] = p.drive; q.write(name === 'SOURCE.TXT' ? NAMES.old : NAMES.new, 14);
  return q;
}

// Record a request natively, then remember both family slot lists in extent order.
function recorded(p) {
  const r = machine(p), expected = Buffer.concat([id(p, 'SOURCE.TXT'), id(p, 'EXPORT.TXT')]);
  expected.forEach((b, i) => r.m.write(s.RPINOLD + i, b));
  const q = r.call('RPWRITE');
  assert.equal(q.error, 0, JSON.stringify(q)); assert.equal(q.rpok, 1);
  const v = volume(p.image, p.letter), slots = n => v.find(n, p.user).entries.map(e => e.index);
  return {...p, expected, oldSlots: slots('SOURCE.TXT'), newSlots: slots('EXPORT.TXT')};
}

const setName = (p, slot, name) => Buffer.from(name, 'latin1').copy(volume(p.image, p.letter).entry(slot), 1);
function partition(base, {old = [], neu = []} = {}) {
  const p = clone(base);
  for (const i of old) setName(p, base.oldSlots[i], NAMES.prior);
  for (const i of neu) setName(p, base.newSlots[i], NAMES.old);
  return p;
}

// Independent host oracle: exact captured rows, allowed names, ordered policy, captured-map content.
function oracle(p) {
  const v = volume(p.image, p.letter), b = file(p), body = b.subarray(0, p.records * 128), h = b.subarray(p.records * 128);
  const fam = row => row[0] !== h[6] ? null : row.subarray(1, 12).equals(h.subarray(51, 62)) ? 0 : row.subarray(1, 12).equals(h.subarray(76, 87)) ? 1 : null;
  const allowed = [[h.subarray(51, 62), h.subarray(87, 98)], [h.subarray(76, 87), h.subarray(51, 62)]];
  const counts = [0, 0, 0, 0], members = [[], []];
  for (let i = 0; i < v.entries; i++) {
    const c = body.subarray(i * 32, i * 32 + 32), r = v.entry(i), f = fam(c);
    if (f === null) { if (!c.equals(r)) return {refuse: 'unrelated slot changed', slot: i}; continue; }
    if (c[0] !== r[0] || !c.subarray(12).equals(r.subarray(12))) return {refuse: 'family row bytes changed', slot: i};
    const k = allowed[f].findIndex(n => n.equals(r.subarray(1, 12)));
    if (k < 0) return {refuse: 'family name not allowed', slot: i};
    counts[f * 2 + k]++; members[f].push(c);
  }
  const [oS, oP, nE, nS] = counts;
  if (oS && nS) return {refuse: 'two SOURCE families'};
  const state = oS ? (oP ? 2 : 1) : nS ? (nE ? 4 : 5) : 3;
  for (const f of [0, 1]) {
    const rowsInOrder = members[f].sort((x, y) => (x[12] | x[14] << 5) - (y[12] | y[14] << 5)), parts = [];
    for (const row of rowsInOrder) {
      const n = (row[12] & v.d.exm) * 128 + row[15];
      for (let q = 0; q < n; q++) {
        const blk = row[16 + 2 * Math.floor(q * 128 / v.blockBytes)] | row[17 + 2 * Math.floor(q * 128 / v.blockBytes)] << 8;
        parts.push(v.data.subarray(blk * v.blockBytes + q * 128 % v.blockBytes, blk * v.blockBytes + q * 128 % v.blockBytes + 128));
      }
    }
    const data = Buffer.concat(parts), sub = data.indexOf(26), t = h.subarray(37 + 25 * f, 62 + 25 * f);
    if (crc32(data) !== t.readUInt32LE(0) || data.length / 128 !== t.readUInt32LE(4) || (sub < 0 ? data.length : sub) !== t.readUInt32LE(8)) return {refuse: 'version content differs', family: f};
  }
  return {state, counts};
}

function inspect(p, label, extra = {}) {
  const want = oracle(p), r = machine(p), q = r.call('PPCHECK');
  if (want.refuse) {
    assert.notEqual(q.error, 0, JSON.stringify({label, want, q})); assert.equal(q.ok, 0); assert.equal(q.state, 0);
  } else {
    assert.equal(q.error, 0, JSON.stringify({label, want, q})); assert.equal(q.ok, 1);
    assert.equal(q.state, want.state, label); assert.deepEqual(q.counts, want.counts, label);
  }
  assert.equal(q.pending, 0);
  assert.equal(r.bdos(25), 0, 'caller default drive restored');
  rows.push({case: label, drive: p.drive, oracle: want, ...extra, ...q});
  return {q, r, want};
}


// Where a successful prepare/move may write: the directory and the carrier's header record.
function allowed(p) {
  const v = volume(p.image, p.letter), base = v.data.byteOffset - p.image.byteOffset, f = v.find('CATALOG.DAT', p.user);
  const at = f.entries[0].blocks[Math.floor(p.records * 128 / v.blockBytes)] * v.blockBytes + p.records * 128 % v.blockBytes;
  return [[base, base + v.entries * 32], [base + at, base + at + 128]];
}
function onlyAllowed(p, before) {
  const out = Buffer.from(p.image), b = Buffer.from(before);
  for (const [x, y] of allowed(p)) { b.copy(out, x, x, y); }
  assert.deepEqual(out, b, 'bytes outside the directory and header record changed');
}
const oldBytes = p => bytes(p.oldSize, 65), newBytes = p => bytes(p.newSize, 66);
function complete(p) {
  const v = volume(p.image, p.letter), pad = b => Buffer.concat([b, Buffer.alloc((128 - b.length % 128) % 128)]);
  const cur = Buffer.from(v.read('SOURCE.TXT', {user: p.user})), prior = Buffer.from(v.read('PRIOR.TXT', {user: p.user}));
  assert.equal(v.find('EXPORT.TXT', p.user), undefined, 'EXPORT left');
  assert.deepEqual(cur.subarray(0, newBytes(p).length), newBytes(p)); assert.equal(cur.length, pad(newBytes(p)).length);
  assert.deepEqual(prior.subarray(0, oldBytes(p).length), oldBytes(p)); assert.equal(prior.length, pad(oldBytes(p)).length);
  assert.deepEqual(Buffer.from(v.read('SOURCE.TXT', {user: p.user === 1 ? 2 : 1})), Buffer.alloc(128, 113), 'other user source changed');
  assert.deepEqual(v.verify(), []);
}
function pristine(p) {
  const v = volume(p.image, p.letter);
  assert.deepEqual(Buffer.from(v.read('SOURCE.TXT', {user: p.user})).subarray(0, oldBytes(p).length), oldBytes(p));
  assert.deepEqual(Buffer.from(v.read('EXPORT.TXT', {user: p.user})).subarray(0, newBytes(p).length), newBytes(p));
  assert.equal(v.find('PRIOR.TXT', p.user), undefined);
}
const flagOf = p => file(p)[p.records * 128 + 7];
function make(drive, o = {}) { const p = recorded(setup(drive, o)); p.oldSize = o.oldSize ?? 65537; p.newSize = o.newSize ?? 32769; return p; }


const RET = [19, 48, 17];
// A card with SOURCE.TXT only: each Save writes EXPORT.TXT as an export would.
function fresh(drive, size) {
  const image = standardCard(), letter = drive === 1 ? 'A' : 'B', v = volume(image, letter);
  volume(image, 'A').write('PP.COM', bin.bytes);
  v.write('SOURCE.TXT', bytes(size, 65));
  v.write('KEEP.BIN', Buffer.alloc(256, 119));
  v.write('SOURCE.TXT', Buffer.alloc(128, 113), {user: 1});
  return {image, drive, letter, user: 0, records: v.entries / 4};
}
const pad = b => Buffer.concat([b, Buffer.alloc((128 - b.length % 128) % 128)]);
const content = (p, n) => { const v = volume(p.image, p.letter), f = v.find(n, p.user); return f ? Buffer.from(v.read(n, {user: p.user})) : null; };
function fcbAt(r, name, drive) {
  const at = s.PPCAP; for (let i = 0; i < 36; i++) r.m.write(at + i, 0);
  r.m.write(at, drive); Buffer.from(name).forEach((c, i) => r.m.write(at + 1 + i, c)); return at;
}
// One complete resizing Save from the current SOURCE to NEXT, then checks of the namespace.
function save(p, next, seed) {
  const v = volume(p.image, p.letter), prev = content(p, 'SOURCE.TXT');
  v.write('EXPORT.TXT', next);
  const r = machine(p), steps = {};
  if (content(p, 'PRIOR.TXT')) { assert.notEqual(r.bdos(19, fcbAt(r, 'PRIOR   TXT', p.drive)), 255); assert.equal(content(p, 'PRIOR.TXT'), null); steps.backupDeleted = true; }
  for (const e of ['DCCREATE', 'DGCAP', 'SCSEAL']) { const q = r.call(e); assert.equal(q.error, 0, JSON.stringify({e, q})); steps[e] = q.secondsAt4MHz; }
  r.bdos(14, p.drive === 1 ? 1 : 0); // As RPI1's native cycle: the caller's default is the other drive.
  Buffer.concat([id(p, 'SOURCE.TXT'), id(p, 'EXPORT.TXT')]).forEach((b, i) => r.m.write(s.RPINOLD + i, b));
  for (const e of ['RPWRITE', 'PPPREP', 'PPMOVE', 'PPRETIRE']) { const q = r.call(e); assert.equal(q.error, 0, JSON.stringify({e, q})); steps[e] = q.secondsAt4MHz; }
  assert.deepEqual(content(p, 'SOURCE.TXT'), pad(next), 'SOURCE is the new version');
  assert.deepEqual(content(p, 'PRIOR.TXT'), prev, 'PRIOR is the previous version');
  assert.equal(content(p, 'EXPORT.TXT'), null); assert.equal(content(p, 'CATALOG.DAT'), null);
  assert.deepEqual(Buffer.from(v.read('SOURCE.TXT', {user: 1})), Buffer.alloc(128, 113));
  assert.deepEqual(v.verify(), []);
  steps.total = Object.values(steps).filter(x => typeof x === 'number').reduce((a, b) => a + b, 0);
  return steps;
}

// Repeated Saves that shrink and grow, each a full native cycle on a freshly booted machine.
for (const drive of [1, 2]) {
  const sizes = drive === 1 ? [65537, 32769, 98305, 1025] : [65537, 32769, 131073, 1025];
  const p = fresh(drive, sizes[0]);
  for (let i = 1; i < sizes.length; i++) {
    const steps = save(p, bytes(sizes[i], 66 + i));
    rows.push({case: 'repeated resizing Save: backup removed, catalog reserved/captured/sealed, request recorded, prepared, moved and retired natively', drive, from: sizes[i - 1], to: sizes[i], steps});
  }
}

// Retire refuses without a complete record, and changes nothing.
for (const drive of [1, 2]) {
  const p = fresh(drive, 65537); volume(p.image, p.letter).write('EXPORT.TXT', bytes(32769, 66));
  const r = machine(p); for (const e of ['DCCREATE', 'DGCAP', 'SCSEAL']) assert.equal(r.call(e).error, 0);
  Buffer.concat([id(p, 'SOURCE.TXT'), id(p, 'EXPORT.TXT')]).forEach((b, i) => r.m.write(s.RPINOLD + i, b));
  assert.equal(r.call('RPWRITE').error, 0);
  for (const [label, prep] of [['flag 0 recorded', []], ['flag 1 prepared, not moved', ['PPPREP']]]) {
    const pp = clone(p), rr = machine(pp); for (const e of prep) assert.equal(rr.call(e).error, 0);
    const before = Buffer.from(pp.image), q = rr.call('PPRETIRE');
    assert.equal(q.error, 3); assert.equal(q.actualSectorWrites, 0); assert.deepEqual(Buffer.from(pp.image), before);
    rows.push({case: 'PPRETIRE refuses a request that is not complete, with no write', drive, label, ...q});
  }
  // Every completed sector write of a retire, then a cold check and the next Save.
  const done = clone(p), rd = machine(done); assert.equal(rd.call('PPPREP').error, 0); assert.equal(rd.call('PPMOVE').error, 0);
  const total = machine(clone(done)).call('PPRETIRE').actualSectorWrites;
  for (let k = 1; k <= total; k++) {
    const pp = clone(done), q = machine(pp).call('PPRETIRE', -k);
    assert.equal(q.stopped, true);
    const again = machine(pp).call('PPRETIRE');
    const cat = content(pp, 'CATALOG.DAT');
    if (cat) { assert.equal(again.error, 0, JSON.stringify(again)); } else { assert.notEqual(again.error, 0); assert.equal(again.actualSectorWrites, 0); }
    assert.equal(content(pp, 'CATALOG.DAT'), null);
    assert.deepEqual(content(pp, 'SOURCE.TXT'), pad(bytes(32769, 66))); assert.deepEqual(content(pp, 'PRIOR.TXT'), pad(bytes(65537, 65)));
    const steps = save(pp, bytes(40000, 77));
    rows.push({case: 'retire stopped after a completed sector write: a fresh retire finishes or finds nothing left, and the next Save works', drive, k, of: total, catalogLeft: !!cat, again: {error: again.error}, next: steps.total});
  }
}

for (const [f, h] of Object.entries(sources)) assert.equal(sha(readFileSync(join(root, 'experimental/ted-paged/src', f))), h);
for (const [f, h] of Object.entries(runtimeHashes)) assert.equal(sha(readFileSync(join(tecos, f))), h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))), runnerSha256);
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/pplife.json'));
mkdirSync(dirname(out), {recursive: true});
writeFileSync(out, JSON.stringify({
  scope: 'Native Save lifecycle: repeated growing and shrinking Saves, each removing the previous PRIOR backup, reserving/capturing/sealing a catalog, recording the request with caller identities, preparing, moving and retiring it, all through native entries on freshly booted machines; retire refusals and cold resumption after every completed retire sector write. Export is supplied by the host; no live-editor integration, arbitrary controller/hardware faults, review or promotion.',
  node: process.version, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), buffersBytes: 640, crcTableBytes: 1024, stackBytes: 512,
  sources, runnerSha256, runtimeHashes, romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows,
}, null, 2) + '\n');
console.log(`Native Save lifecycle: ${rows.length} cases passed; ${out}`);
