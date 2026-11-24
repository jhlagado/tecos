// Native prepared forward replacement over one RPI1 record: PPPREP, PPMOVE
// and cold resumption after every completed sector write.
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

const bases = {}, prepared = {};
for (const drive of [1, 2]) bases[drive] = make(drive);

for (const drive of [1, 2]) {
  const b = bases[drive];
  { const p = clone(b), before = Buffer.from(p.image), q = machine(p).call('PPMOVE');
    assert.equal(q.error, 3); assert.equal(q.ok, 0); assert.equal(q.actualSectorWrites, 0); assert.equal(q.renameCalls, 0); assert.deepEqual(Buffer.from(p.image), before);
    rows.push({case: 'flag 0 recorded request grants no move: PPMOVE refuses with no write', drive, ...q}); }
  { const p = clone(b), before = Buffer.from(p.image), q = machine(p).call('PPPREP');
    assert.equal(q.error, 0, JSON.stringify(q)); assert.equal(q.ok, 1); assert.equal(q.flag, 1); assert.equal(q.wstate, 2); assert.equal(q.renameCalls, 0);
    onlyAllowed(p, before); pristine(p); assert.equal(flagOf(p), 1);
    const c = machine(p).call('PPCHECK'); assert.equal(c.state, 1); assert.equal(c.flag, 1);
    const again = machine(p), a2 = Buffer.from(p.image), r2 = again.call('PPPREP'); assert.equal(r2.error, 3); assert.equal(r2.actualSectorWrites, 0); assert.deepEqual(Buffer.from(p.image), a2);
    const l = machine(p).call('RPLOAD'); assert.equal(l.error, 3, 'RPI1 readers refuse a prepared record');
    prepared[drive] = clone(p);
    rows.push({case: 'PPPREP writes only the header flag 1 from the pristine partition; repeat refuses; RPI1 loader refuses prepared', drive, prep: q, check: c, repeat: r2, rpload: l}); }
  { const p = partition(b, {old: [0]}), before = Buffer.from(p.image), q = machine(p).call('PPPREP');
    assert.equal(q.error, 3); assert.equal(q.actualSectorWrites, 0); assert.deepEqual(Buffer.from(p.image), before);
    rows.push({case: 'PPPREP refuses a non-pristine partition with no write', drive, ...q}); }
  { const p = clone(prepared[drive]), before = Buffer.from(p.image), q = machine(p).call('PPMOVE');
    assert.equal(q.error, 0, JSON.stringify(q)); assert.equal(q.ok, 1); assert.equal(q.state, 5); assert.equal(q.flag, 2); assert.equal(q.renameCalls, 2);
    onlyAllowed(p, before); complete(p); assert.equal(flagOf(p), 2);
    const again = clone(p), a2 = Buffer.from(again.image), r2 = machine(again).call('PPMOVE');
    assert.equal(r2.error, 0); assert.equal(r2.state, 5); assert.equal(r2.renameCalls, 0); assert.equal(r2.actualSectorWrites, 0); assert.deepEqual(Buffer.from(again.image), a2);
    prepared[drive].moveWrites = q.actualSectorWrites;
    rows.push({case: 'PPMOVE renames old to PRIOR then new to SOURCE, verifies, marks complete; a repeat changes nothing', drive, move: q, repeat: r2}); }
}

// Every completed sector write of prepare and move, then a cold resume on a new machine.
for (const drive of [1, 2]) {
  const total = (() => { const p = clone(bases[drive]), r = machine(p); return [r.call('PPPREP').actualSectorWrites, r.call('PPMOVE').actualSectorWrites]; })();
  for (let k = 1; k <= total[0]; k++) {
    const p = clone(bases[drive]), q = machine(p).call('PPPREP', -k);
    assert.equal(q.stopped, true); pristine(p);
    const c = machine(p).call('PPCHECK'); assert.equal(c.error, 0); assert.equal(c.state, 1); assert.ok([0, 1].includes(c.flag));
    const m = machine(p).call('PPMOVE');
    if (c.flag === 1) { assert.equal(m.error, 0, JSON.stringify(m)); complete(p); } else { assert.equal(m.error, 3); assert.equal(m.actualSectorWrites, 0); pristine(p); }
    rows.push({case: 'prepare stopped after a completed sector write: cold state is pristine with flag 0 or 1, and resumes or refuses accordingly', drive, k, of: total[0], check: c, resume: m});
  }
  for (let k = 1; k <= total[1]; k++) {
    const p = clone(prepared[drive]), q = machine(p).call('PPMOVE', -k);
    assert.equal(q.stopped, true);
    const c = machine(p).call('PPCHECK'); assert.equal(c.error, 0, JSON.stringify({k, c})); assert.ok([1, 2].includes(c.flag));
    const m = machine(p).call('PPMOVE'); assert.equal(m.error, 0, JSON.stringify({k, m})); assert.equal(m.state, 5); assert.equal(m.flag, 2); complete(p);
    const z = machine(p).call('PPMOVE'); assert.equal(z.renameCalls, 0); assert.equal(z.actualSectorWrites, 0);
    rows.push({case: 'move stopped after a completed sector write: a fresh machine recognises the partition and finishes', drive, k, of: total[1], cut: c, resume: m});
  }
}

// Torn header records: lost authority is safe, because no namespace change happens across a header write.
for (const drive of [1, 2]) for (const [label, src, want] of [['prepare', () => clone(bases[drive]), 'pristine'], ['complete', () => { const p = clone(prepared[drive]); const r = machine(p); r.call('PPMOVE', -(prepared[drive].moveWrites)); return p; }, 'complete']]) {
  const p = src(), f = file(p), h = p.records * 128;
  const flagWas = f[h + 7]; f[h + 7] = flagWas ^ 3; f.writeUInt32LE(0, h + 124); putfile(p, f.subarray(0, (p.records + 1) * 128).length ? f : f);
  const c = machine(p).call('PPCHECK'), m = machine(p).call('PPMOVE');
  assert.equal(c.error, 3); assert.equal(m.error, 3); assert.equal(m.actualSectorWrites, 0); assert.equal(m.renameCalls, 0);
  if (want === 'pristine') pristine(p); else complete(p);
  rows.push({case: 'torn header record refuses; the namespace is ' + want + ' with both versions intact', drive, label, check: c, move: m});
}

// Resume from already-split partitions under a prepared record.
for (const drive of [1, 2]) {
  const b = prepared[drive], n = b.oldSlots.length;
  for (const [label, shape] of [['old extent zero under PRIOR', {old: [0]}], ['old later extents under PRIOR', {old: [...Array(n).keys()].slice(1)}], ['old moved, new extent zero under SOURCE', {old: [...Array(n).keys()], neu: [0]}], ['all moved, not marked', {old: [...Array(n).keys()], neu: [...b.newSlots.keys()]}]]) {
    const p = partition(b, shape), q = machine(p).call('PPMOVE');
    assert.equal(q.error, 0, JSON.stringify({label, q})); assert.equal(q.state, 5); assert.equal(q.flag, 2); complete(p);
    rows.push({case: 'prepared resume from a split partition finishes forward', drive, label, renames: q.renameCalls, ...q});
  }
  { const p = partition(b, {old: [0], neu: [0]}), before = Buffer.from(p.image), q = machine(p).call('PPMOVE');
    assert.equal(q.error, 3); assert.equal(q.actualSectorWrites, 0); assert.deepEqual(Buffer.from(p.image), before);
    rows.push({case: 'prepared record with two SOURCE families refuses with no write', drive, ...q}); }
}

// Returned errors before and after a rename's or flush's effects; a fresh PPMOVE decides.
for (const [fn, n] of [[23, 1], [23, 2], [48, 1], [48, 2]]) for (const mode of ['before', 'after']) {
  const p = clone(prepared[1]), r = machine(p), done = r.fault(fn, n, mode), q = r.call('PPMOVE');
  done(); assert.equal(q.pending, 0);
  if (fn === 23 && mode === 'after') {
    // The rename took effect; the next inspection, not the return code, proves it.
    assert.equal(q.error, 0, JSON.stringify({fn, n, mode, q})); assert.equal(q.state, 5); assert.equal(q.flag, 2); complete(p);
    rows.push({case: 'rename error returned after its effect: re-inspection proves the move and the mover finishes', fn, n, mode, ...q});
    continue;
  }
  assert.notEqual(q.error, 0, JSON.stringify({fn, n, mode, q})); assert.equal(q.ok, 0);
  const m = machine(p).call('PPMOVE'); assert.equal(m.error, 0, JSON.stringify(m)); complete(p);
  rows.push({case: 'returned rename/flush error withholds success; a fresh PPMOVE finishes', fn, n, mode, failed: q, resume: m});
}

for (const owner of ['PPACT', 'RPACT', 'DPBUSY', 'DGACT']) {
  const p = clone(prepared[1]), r = machine(p); r.m.write(s[owner], 1);
  const before = Buffer.from(p.image), q = r.call('PPMOVE');
  assert.equal(q.error, 4); assert.equal(q.actualSectorWrites, 0); assert.deepEqual(Buffer.from(p.image), before); assert.equal(r.m.read(s[owner]), 1);
  rows.push({case: 'busy owner refuses PPMOVE with no write', owner, ...q});
}

{ const b = make(2, {oldSize: 131073, newSize: 262145}), p = clone(b), r = machine(p), a = r.call('PPPREP'), m = r.call('PPMOVE');
  assert.equal(a.error, 0); assert.equal(m.error, 0); assert.equal(m.state, 5); complete(p);
  rows.push({case: 'B 128/256-KiB prepare and move', prep: a, move: m}); }

for (const [f, h] of Object.entries(sources)) assert.equal(sha(readFileSync(join(root, 'experimental/ted-paged/src', f))), h);
for (const [f, h] of Object.entries(runtimeHashes)) assert.equal(sha(readFileSync(join(tecos, f))), h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))), runnerSha256);
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/ppmove.json'));
mkdirSync(dirname(out), {recursive: true});
writeFileSync(out, JSON.stringify({
  scope: 'Native prepared forward replacement over one RPI1 record: PPPREP flags a pristine request prepared; PPMOVE finishes old-to-PRIOR then new-to-SOURCE renames from any recognised partition, re-inspecting after each, and marks it complete after full verification. Cold resumption after every completed sector write, torn header records and returned rename/flush errors. No editor integration, cleanup of PRIOR, arbitrary controller/hardware faults, review or promotion.',
  node: process.version, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), buffersBytes: 640, crcTableBytes: 1024, stackBytes: 512,
  sources, runnerSha256, runtimeHashes, romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows,
}, null, 2) + '\n');
console.log(`Native prepared forward replacement: ${rows.length} cases passed; ${out}`);
