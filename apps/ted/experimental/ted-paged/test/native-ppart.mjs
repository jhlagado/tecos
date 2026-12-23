// Native read-only partial-partition inspector over one RPI1 record.
// A host oracle classifies every constructed directory independently.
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
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8); cpu.pc = s[entry];
    let stopped = false;
    try { m.runUntil(() => m.pc === s.PARK, 4e9); } catch (e) { if (e !== cut) throw e; stopped = true; }
    m.sd.onWrite = undefined;
    assert.deepEqual(m.violations, []);
    const t = trace.slice(at);
    if (entry === 'PPCHECK') {
      assert.deepEqual(t.filter(x => MUTATING.includes(x.fn)), [], 'inspector reached a mutating BDOS service');
      assert.equal(writes, 0, 'inspector issued an SD write');
      assert.equal(biosWrites, 0, 'inspector reached BIOS WRITE');
      assert.deepEqual(Buffer.from(p.image), before, 'inspector changed the card');
    }
    return {
      error: m.read(s.DPERR), ok: m.read(s.PPOK), state: m.read(s.PPSTATE), rpok: m.read(s.RPOK), rfresh: m.read(s.RPFOK),
      counts: [...ram(m, s.PPCNT, 4)], pending: m.read(s.DPPEND), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4e6,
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

const bases = {};
for (const drive of [1, 2]) bases[drive] = recorded(setup(drive));
const small = {1: recorded(setup(1, {oldSize: 0, newSize: 0})), 2: recorded(setup(2, {oldSize: 0, newSize: 0}))};

// Every allowed ordered partition, including extent zero and later extents under different names.
for (const drive of [1, 2]) {
  const b = bases[drive], n = b.oldSlots.length, k = b.newSlots.length, all = [...Array(n).keys()], allNew = [...Array(k).keys()];
  const shapes = [
    ['pristine', {}, 1],
    ['old extent zero under PRIOR, later extents under SOURCE', {old: [0]}, 2],
    ['old last extent under PRIOR, extent zero under SOURCE', {old: [n - 1]}, 2],
    ['old later extents under PRIOR, extent zero under SOURCE', {old: all.slice(1)}, 2],
    ['old complete under PRIOR, new complete under EXPORT', {old: all}, 3],
    ['old under PRIOR, new extent zero under SOURCE', {old: all, neu: [0]}, 4],
    ['old under PRIOR, new last extent under SOURCE', {old: all, neu: [k - 1]}, 4],
    ['old under PRIOR, new complete under SOURCE', {old: all, neu: allNew}, 5],
  ];
  if (n > 3) shapes.push(['old sparse extents under PRIOR', {old: [1, 3]}, 2]);
  for (const [label, shape, state] of shapes) {
    const p = partition(b, shape), {q, r} = inspect(p, 'allowed partition reconstructs both complete versions: ' + label, {shape});
    assert.equal(q.state, state, label);
    const again = r.call('PPCHECK');
    assert.equal(again.error, 0); assert.equal(again.state, state); assert.deepEqual(again.counts, q.counts);
    rows.push({case: 'repeated inspection on the same machine gives the same partition result', drive, label, ...again});
  }
  for (const [label, shape] of [['pristine', {}], ['old moved', {old: [0]}], ['both moved', {old: [0], neu: [0]}]]) inspect(partition(small[drive], shape), 'physically empty old/new files: ' + label, {shape});
}

// Pristine cost comparison with the RPFRESH whole-file reader on identical cards.
for (const drive of [1, 2]) {
  const p = clone(bases[drive]), part = machine(p).call('PPCHECK'), fresh = machine(p).call('RPFRESH');
  assert.equal(part.error, 0); assert.equal(fresh.error, 0); assert.equal(fresh.rfresh, 1);
  rows.push({case: 'pristine cost: partition inspector versus pristine whole-file inspector', drive, part, fresh});
}

// Disallowed or conflicting partitions refuse without guessing.
for (const drive of [1, 2]) {
  const b = bases[drive], n = b.oldSlots.length;
  const bad = {
    'two SOURCE families: old partly moved and new extent under SOURCE': p => { setName(p, b.oldSlots[0], NAMES.prior); setName(p, b.newSlots[0], NAMES.old); },
    'two SOURCE families: old unmoved and new extent under SOURCE': p => setName(p, b.newSlots[0], NAMES.old),
    'new extent under PRIOR': p => setName(p, b.newSlots[0], NAMES.prior),
    'old extent under EXPORT alias': p => setName(p, b.oldSlots[0], NAMES.new),
    'old extent under unknown name': p => setName(p, b.oldSlots[n - 1], 'OTHER   TXT'),
    'renamed old extent carries read-only attribute': p => { setName(p, b.oldSlots[0], NAMES.prior); volume(p.image, p.letter).entry(b.oldSlots[0])[9] |= 128; },
    'family block map cells swapped': p => { const e = volume(p.image, p.letter).entry(b.oldSlots[0]), t = Buffer.from(e.subarray(16, 18)); e.copy(e, 16, 18, 20); t.copy(e, 18); },
    'family record count changed': p => { volume(p.image, p.letter).entry(b.oldSlots[n - 1])[15]--; },
    'family extent byte changed': p => { volume(p.image, p.letter).entry(b.oldSlots[n - 1])[12] ^= 1; },
    'family user byte changed': p => { volume(p.image, p.letter).entry(b.oldSlots[0])[0] = 3; },
    'unrelated slot renamed': p => { const v = volume(p.image, p.letter); Buffer.from('KEPT    BIN').copy(v.entry(v.find('KEEP.BIN').entries[0].index), 1); },
    'deleted slot now aliases an old extent under PRIOR': p => { const v = volume(p.image, p.letter); let at = 0; while (v.entry(at)[0] !== 229) at++; v.entry(b.oldSlots[1]).copy(v.entry(at)); Buffer.from(NAMES.prior).copy(v.entry(at), 1); setName(p, b.oldSlots[1], NAMES.prior); },
    'old content byte changed while partly moved': p => { setName(p, b.oldSlots[0], NAMES.prior); const v = volume(p.image, p.letter), e = v.entry(b.oldSlots[0]); v.data[(e[16] | e[17] << 8) * v.blockBytes + 7] ^= 1; },
    'new content byte after SUB changed while moving': p => { for (let i = 0; i < n; i++) setName(p, b.oldSlots[i], NAMES.prior); setName(p, b.newSlots[0], NAMES.old); const v = volume(p.image, p.letter), f = b.newSlots.at(-1), e = v.entry(f); v.data[(e[16] | e[17] << 8) * v.blockBytes + 127] ^= 1; },
  };
  for (const [label, edit] of Object.entries(bad)) {
    const p = clone(b); edit(p);
    const {q, want} = inspect(p, 'refuse unknown, conflicting or damaged partition: ' + label);
    assert.ok(want.refuse, label);
    rows.at(-1).metadataRefusal = q.error !== 3 ? q.error : undefined;
  }
  // Stored expectations, not host fixture state, drive the content comparison.
  for (const [label, off] of [['old CRC', 37], ['old record count', 41], ['old logical length', 45], ['new CRC', 62], ['new logical length', 70]]) {
    const p = partition(b, {old: [0]}), f = file(p), h = f.subarray(p.records * 128);
    h.writeUInt32LE(h.readUInt32LE(off) + (off === 41 ? -1 : 1), off); reseal(p, f);
    const {q, want} = inspect(p, 'resealed stored identity differs from captured-map content: ' + label);
    assert.ok(want.refuse); assert.equal(q.error, 3);
  }
}

// Native renames, complete and stopped at the first completed directory sector.
for (const drive of [1, 2]) for (const stop of [0, -1]) {
  const p = clone(bases[drive]), fcb = s.PPCAP, ren = (r, from, to) => {
    for (let i = 0; i < 36; i++) r.m.write(fcb + i, 0);
    r.m.write(fcb, drive); Buffer.from(from).forEach((c, i) => r.m.write(fcb + 1 + i, c));
    r.m.write(fcb + 16, drive); Buffer.from(to).forEach((c, i) => r.m.write(fcb + 17 + i, c));
    r.m.write(s.FN, 23); setword(r.m, s.PARAM, fcb);
    return r.call('INVOKE', stop);
  };
  const a = ren(machine(p), NAMES.old, NAMES.prior);
  assert.equal(a.stopped, stop < 0);
  inspect(p, 'native SOURCE to PRIOR rename' + (stop ? ' stopped at first sector write' : ' complete'), {move: a});
  if (stop) continue;
  for (const second of [0, -1]) {
    const pp = clone(p), r = machine(pp);
    const c = (() => { for (let i = 0; i < 36; i++) r.m.write(fcb + i, 0); r.m.write(fcb, drive); Buffer.from(NAMES.new).forEach((x, i) => r.m.write(fcb + 1 + i, x)); r.m.write(fcb + 16, drive); Buffer.from(NAMES.old).forEach((x, i) => r.m.write(fcb + 17 + i, x)); r.m.write(s.FN, 23); setword(r.m, s.PARAM, fcb); return r.call('INVOKE', second); })();
    inspect(pp, 'native EXPORT to SOURCE rename after complete prior move' + (second ? ' stopped at first sector write' : ' complete'), {move: c});
  }
}

// Native BIOS record-read status errors withhold any result.
for (const at of [1, 2, 3, 70, 200]) {
  const p = partition(bases[1], {old: [0]}), r = machine(p), done = r.biosFault(at), q = r.call('PPCHECK');
  done();
  assert.equal(q.error, 2, JSON.stringify(q)); assert.equal(q.ok, 0); assert.equal(q.state, 0); assert.equal(q.pending, 0);
  assert.equal(r.bdos(25), 0);
  rows.push({case: 'native BIOS record-read error withholds the partition result and restores context', at, ...q});
}
for (const [fn, n] of [[14, 3], [31, 2], [26, 1]]) for (const mode of ['before', 'after']) {
  const p = partition(bases[2], {old: [0]}), r = machine(p), done = r.fault(fn, n, mode), q = r.call('PPCHECK');
  done();
  if (fn === 26) { assert.ok([0, 2].includes(q.error)); } else { assert.notEqual(q.error, 0, JSON.stringify({fn, n, mode, q})); assert.equal(q.ok, 0); }
  rows.push({case: 'selected native BDOS rebind/geometry/DMA errors before BIOS reads', fn, n, mode, ...q});
}

// BIOS selection stays consistent with BDOS after inspecting B from default A.
{
  const p = partition(bases[2], {old: [0]}), r = machine(p);
  assert.equal(r.call('PPCHECK').ok, 1);
  const fcb = s.PPCAP;
  for (let i = 0; i < 36; i++) r.m.write(fcb + i, 0);
  Buffer.from('PP      COM').forEach((c, i) => r.m.write(fcb + 1 + i, c));
  r.bdos(26, s.PPBUF);
  const found = r.bdos(17, fcb);
  assert.ok(found < 4, 'default-drive search after inspection finds A:PP.COM');
  rows.push({case: 'after B inspection, default A directory search uses A, not stale BIOS selection', found});
}

// Inputs, busy owners and pending context.
for (const [label, edit, err] of [['zero nonce', r => put(r.m, s.DSNONCE, 0), 1], ['drive C', r => r.m.write(s.DPDRIVE, 3), 1], ['other carrier name', r => r.m.write(s.DSNAME, 68), 1], ['wrong pinned nonce', r => put(r.m, s.DSNONCE, 0x13579bde), 3]]) {
  const p = clone(bases[1]), r = machine(p); edit(r);
  const q = r.call('PPCHECK');
  assert.equal(q.error, err, label); assert.equal(q.ok, 0);
  rows.push({case: 'invalid input refuses', label, ...q});
}
for (const owner of ['PPACT', 'RPACT', 'RIACT', 'DPBUSY', 'SCACT', 'DCACT', 'DGACT']) {
  const p = clone(bases[1]), r = machine(p);
  assert.equal(r.call('PPCHECK').ok, 1);
  r.m.write(s[owner], 1); r.m.write(s.DPPEND, 1); r.m.write(s.DPDEF, 1);
  const q = r.call('PPCHECK');
  assert.equal(q.error, 4); assert.equal(q.ok, 0); assert.equal(q.state, 0); assert.equal(q.pending, 1); assert.equal(r.m.read(s[owner]), 1);
  rows.push({case: 'busy owner and pending default context survive refusal; stale result cleared', owner, ...q});
}

// Larger B pair, moving new extents.
{
  const b = recorded(setup(2, {oldSize: 131073, newSize: 262145}));
  inspect(partition(b, {old: [...b.oldSlots.keys()], neu: [0, 2]}), 'B 128/256-KiB pair with new extents 0 and 2 under SOURCE');
  inspect(partition(b, {old: [1]}), 'B 128/256-KiB pair with old extent 1 under PRIOR');
}

// User 15 with other-user SOURCE/PRIOR names untouched.
{
  const p = setup(2, {oldSize: 40000, newSize: 70000, user: 15});
  volume(p.image, 'B').write('PRIOR.TXT', Buffer.alloc(0));
  snapshot(p);
  const b = recorded(p);
  inspect(partition(b, {old: [...b.oldSlots.keys()], neu: [0]}), 'user 15 partition beside user 0 PRIOR and user 1 SOURCE');
}

for (const [f, h] of Object.entries(sources)) assert.equal(sha(readFileSync(join(root, 'experimental/ted-paged/src', f))), h);
for (const [f, h] of Object.entries(runtimeHashes)) assert.equal(sha(readFileSync(join(tecos, f))), h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))), runnerSha256);
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/ppart.json'));
mkdirSync(dirname(out), {recursive: true});
writeFileSync(out, JSON.stringify({
  scope: 'Native read-only partial-partition inspector over one RPI1 recorded request. Reconstructs old and new versions from exact captured slots and block maps through BIOS record reads, classifies the ordered old-to-prior then new-to-source partition, and refuses unknown, conflicting or damaged states. No namespace mutation, redundant prepared/terminal protocol, replay authority, editor integration, arbitrary controller/hardware faults, review or promotion.',
  node: process.version, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), buffersBytes: 640, crcTableBytes: 1024, stackBytes: 512,
  sources, runnerSha256, runtimeHashes, romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows,
}, null, 2) + '\n');
console.log(`Native partial-partition inspection: ${rows.length} cases passed; ${out}`);
