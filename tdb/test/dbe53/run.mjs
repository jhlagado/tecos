// Use a reviewed native input bundle.
// Imports neither build nor run tests.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { lstatSync, readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const ROM = '6fa88ae5f7769205ca3144e3f361306fc34cd352327cd2bf39687e769cc85794';
const sha = b => createHash('sha256').update(b).digest('hex');
const MAX_OUTPUT = 65536;
const MAX_CYCLES = 80000000;
const REQUIRED = ['body0200', 'body0300', 'bodyRelocated', 'body', 'bitmap', 'patches', 'loader', 'com', 'sizes', 'sym0200', 'sym0300', 'symRelocated', 'listing0200'];

function input(row) {
  assert.equal(typeof row.path, 'string');
  const stat = lstatSync(row.path);
  assert.equal(stat.isFile(), true, 'regular input required');
  assert.ok(Number.isSafeInteger(row.bytes) && row.bytes >= 0 && row.bytes <= 8 * 1024 * 1024, 'input bound');
  assert.equal(stat.size, row.bytes, 'size before read');
  const b = readFileSync(row.path);
  assert.equal(b.length, row.bytes, 'input size');
  assert.equal(sha(b), row.sha256, 'input hash');
  return b;
}
function symbol(text, name) {
  const rows = text.split(/\r?\n/).filter(x => x.endsWith(' ' + name));
  assert.equal(rows.length, 1, 'unique symbol ' + name);
  assert.match(rows[0], /^[0-9A-F]{4} [A-Za-z_][A-Za-z0-9_]*$/);
  return parseInt(rows[0].slice(0, 4), 16);
}
function native(rows) {
  assert.deepEqual(Object.keys(rows).sort(), [...REQUIRED].sort());
  const n = Object.fromEntries(REQUIRED.map(k => [k, input(rows[k])]));
  const sym = n.sym0200.toString('latin1');
  const bodyLen = symbol(sym, 'VARBASE') - 0x200;
  const varLen = symbol(sym, 'VAREND') - symbol(sym, 'VARBASE');
  assert.ok(bodyLen > 0 && varLen >= 0 && bodyLen + varLen <= 8192, 'resident cap');
  assert.ok(symbol(sym, 'TDBONCE') - symbol(sym, 'TDBBODY') >= 67, 'command overlay');
  assert.equal(n.body0200.length, bodyLen + varLen);
  assert.equal(n.body0300.length, n.body0200.length);
  assert.equal(n.bodyRelocated.length, n.body0200.length);
  assert.deepEqual(n.body, n.body0200.subarray(0, bodyLen));
  assert.equal(n.bitmap.length, Math.ceil(bodyLen / 8));
  const page = (0xb400 - bodyLen - varLen) >> 8;
  for (let i = 0; i < bodyLen; i++) {
    const bit = (n.bitmap[i >> 3] >> (7 - (i & 7))) & 1;
    assert.equal((n.body0300[i] - n.body0200[i]) & 255, bit, 'bitmap delta');
    assert.equal(n.bodyRelocated[i], (n.body[i] + bit * (page - 2)) & 255, 'relocated byte');
  }
  for (let i = bodyLen; i < n.body0200.length; i++) {
    assert.equal(n.body0200[i] | n.body0300[i] | n.bodyRelocated[i], 0, 'zero variables');
  }
  if (bodyLen & 7) assert.equal(n.bitmap.at(-1) & ((1 << (8 - (bodyLen & 7))) - 1), 0);
  assert.deepEqual(n.loader, n.com);
  return { n, sym, bodyLen, varLen, resident: bodyLen + varLen, origin: page << 8 };
}
function statements(text) {
  return text.replace(/\r/g, '').split('\n').filter(x => /^[0-9A-F]{4}    /.test(x));
}
function addressLines(text, addresses) {
  const lines = statements(text);
  assert.deepEqual(lines.map(x => x.slice(0, 4)), addresses, 'statement progress');
  return lines;
}
function checkCase(id, side, commands) {
  const old = side === 'baseline';
  let lines;
  if (id === 'no-dbg') {
    lines = addressLines(commands[0].output, old ? ['0100', '0100'] : ['0100', '0101']);
    assert.equal(lines[0], old ? '0100    DB   $DDDB   ' : '0100    DB   $DD');
    if (old) assert.equal(lines[1], lines[0]);
    else assert.match(lines[1], /^0101    NOP\s*$/);
    lines = addressLines(commands[1].output, [old ? '0100' : '0102']);
    if (old) assert.equal(lines[0], '0100    DB   $DDDB   ');
    else assert.match(lines[0], /^0102    RET\s*$/);
  } else if (id === 'boundary') {
    lines = addressLines(commands[0].output, ['0100']);
    assert.equal(lines[0], old ? '0100    DB   $21DB   ' : '0100    DB   $21');
    lines = addressLines(commands[1].output, [old ? '0100' : '0101']);
    if (old) assert.equal(lines[0], '0100    DB   $21DB   ');
    else assert.match(commands[1].output.replace(/\r/g, ''), /^NEXT:$/m);
  } else if (id === 'nop') {
    lines = addressLines(commands[0].output, ['0100', '0101']);
    assert.match(lines[0], /^0100    NOP\s*$/);
    assert.match(lines[1], /^0101    RET\s*$/);
    lines = addressLines(commands[1].output, ['0102']);
    assert.match(lines[0], /^0102    NOP\s*$/);
  } else {
    assert.equal(id, 'wide');
    lines = addressLines(commands[0].output, ['0100', '0103']);
    assert.match(lines[0], /^0100    LD   HL,/);
    assert.match(lines[1], /^0103    RET\s*$/);
    lines = addressLines(commands[1].output, ['0104']);
    assert.match(lines[0], /^0104    NOP\s*$/);
  }
}

export async function run(bundlePath, outputDirectory) {
  assert.ok(lstatSync(bundlePath).isFile() && lstatSync(bundlePath).size <= 1024 * 1024, 'bundle bound');
  const b = JSON.parse(readFileSync(bundlePath, 'utf8'));
  assert.equal(b.format, 'dbe53-native01');
  assert.equal(b.ready, true, 'inactive or incomplete input bundle');
  assert.equal(b.historicalCommit, '814bc441440d866cfa5d0f177ad5b4792c51f640');
  assert.equal(b.runtimeVersion, '0.2.0');
  assert.ok(Array.isArray(b.closure) && b.closure.length > 0);
  for (const row of b.closure) input(row);
  const closure = new Map(b.closure.map(row => [row.path, row.sha256]));
  for (const path of [b.machine, b.container, b.cpmfs]) assert.ok(closure.has(path), 'bound provider');
  const rom = input(b.rom);
  assert.equal(sha(rom), ROM, 'historical ROM only');
  const d8 = JSON.parse(input(b.symbols).toString('utf8'));
  const baseline = native(b.baseline), current = native(b.current);
  assert.equal(current.bodyLen, baseline.bodyLen + 2);
  assert.equal(current.varLen, baseline.varLen);
  const stDb1 = symbol(current.sym, 'STDB1') - 0x200;
  const stPast = symbol(current.sym, 'STPAST') - 0x200;
  assert.equal(current.n.body[stPast - 12], 0x18, 'new JR opcode');
  assert.equal(current.n.body[stPast - 11], 0x0a, 'new JR displacement');
  assert.ok(stDb1 < stPast - 12, 'JR within fallback');
  const fixtures = Object.fromEntries(Object.entries(b.fixtures).map(([k, row]) => [k, input(row)]));
  assert.deepEqual(Object.keys(fixtures).sort(), ['CUT.COM', 'CUT.DBG', 'DB53.COM', 'OK.COM', 'WIDE.COM']);
  const { Machine, symbolsFromD8 } = await import(pathToFileURL(b.machine));
  const { createContainer, parseContainer, findVolume, volumePayload } = await import(pathToFileURL(b.container));
  const { CpmVolume } = await import(pathToFileURL(b.cpmfs));
  mkdirSync(outputDirectory, { recursive: false });
  const results = [];
  let observedError;
  try {
    for (const side of ['baseline', 'current']) {
      const built = side === 'baseline' ? baseline : current;
      for (const [id, name] of [['no-dbg', 'DB53'], ['boundary', 'CUT'], ['nop', 'OK'], ['wide', 'WIDE']]) {
        const image = createContainer([{ geometry: 'G1M', label: 'SYSTEM', mount: 'A' }]);
        const info = parseContainer(image), volume = findVolume(info, 'A');
        const fs = new CpmVolume(volumePayload(image, volume), volume.g, { readOnly: false });
        fs.write('TDB.COM', built.n.com, { text: false });
        fs.write(name + '.COM', fixtures[name + '.COM'], { text: false });
        if (id === 'boundary') fs.write('CUT.DBG', fixtures['CUT.DBG'], { text: false });
        const m = new Machine({ rom, symbols: symbolsFromD8(d8), sdImage: image, tms: false, matrix: false, clock: new Date('2026-01-01T00:00:00Z') });
        const record = { side, id, commands: [], outcome: 'INCOMPLETE' };
        results.push(record);
        const execute = (line, prompt) => {
          m.mark = m.output.length;
          m.type(line + '\r', MAX_CYCLES);
          const output = m.expect(prompt, { maxCycles: MAX_CYCLES });
          assert.ok(m.output.length <= MAX_OUTPUT, 'session output bound');
          assert.equal(m.violations.length, 0, 'machine memory violations');
          const row = { line, output, cycles: m.cycles };
          record.commands.push(row);
          return row;
        };
        try {
          record.boot = m.expect(/A>$/, { from: 0, maxCycles: MAX_CYCLES });
          execute('TDB ' + name, /\r\n>$/);
          const first = execute(id === 'boundary' ? 'L $100,1' : 'L $100,2', /\r\n>$/);
          const next = execute('L ,1', /\r\n>$/);
          checkCase(id, side, [first, next]);
          execute('Q', /\r\nA>$/);
          record.outcome = 'EXPECTED_NATIVE_BEHAVIOUR';
        } finally {
          record.rawOutput = m.text();
          record.rawSerial = m.serialText();
          record.violations = m.violations;
          record.cycles = m.cycles;
          writeFileSync(resolve(outputDirectory, side + '-' + id + '.json'), JSON.stringify(record, null, 2) + '\n', { flag: 'wx' });
        }
      }
    }
    for (const id of ['nop', 'wide']) {
      const a = results.find(x => x.side === 'baseline' && x.id === id);
      const c = results.find(x => x.side === 'current' && x.id === id);
      assert.deepEqual(a.commands.slice(1, 3).map(x => statements(x.output)), c.commands.slice(1, 3).map(x => statements(x.output)), 'ordinary statements unchanged');
    }
  } catch (error) {
    observedError = error;
  } finally {
    writeFileSync(resolve(outputDirectory, 'summary.json'), JSON.stringify({ format: b.format, outcome: observedError ? 'FAILED_OR_INCOMPLETE' : 'FINITE_NATIVE_CANDIDATE', error: observedError ? String(observedError.stack ?? observedError) : null, baselineResident: baseline.resident, currentResident: current.resident, sessions: results.map(({ side, id, outcome }) => ({ side, id, outcome })), acceptance: false }, null, 2) + '\n', { flag: 'wx' });
  }
  if (observedError) throw observedError;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  if (process.argv.length !== 4) throw new Error('usage: run.mjs BUNDLE.json FRESH_OUTPUT_DIRECTORY');
  await run(resolve(process.argv[2]), resolve(process.argv[3]));
}
