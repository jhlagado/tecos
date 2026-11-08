import assert from 'node:assert/strict';

const word = value => ((value % 65536) + 65536) % 65536;
const key = (file, line) => file + ':' + line;

// Raw SYM order and framing are evidence.
export function symbols(bytes) {
  const text = Buffer.from(bytes).toString('latin1');
  assert.ok(text.endsWith('\r\n\x1a') && text.indexOf('\x1a') === text.length - 1, 'raw SYM framing');
  const rows = text.slice(0, -3).split('\r\n').map(line => {
    const match = /^([0-9A-F]{4}) ([A-Z_][A-Z0-9_]*)$/.exec(line);
    assert.ok(match, 'raw global row');
    return {name: match[2], value: parseInt(match[1], 16), raw: line};
  });
  assert.equal(new Set(rows.map(row => row.name)).size, rows.length, 'unique raw global names');
  return rows;
}

// Parse only the frozen renderer format.
// Continuation rows retain their source.
export function listing(text) {
  const groups = new Map(); const declarations = [];
  let previous; let symbolsSection = false; let byteCount = 0;
  for (const line of text.split('\n')) {
    if (line === 'Symbols:') { symbolsSection = true; continue; }
    if (symbolsSection) {
      const match = /^(\S+)\s+(=?)([0-9A-F]{4}) (\S+):(\d+)$/.exec(line);
      if (match) declarations.push({name: match[1], constant: match[2] === '=',
        value: parseInt(match[3], 16), file: match[4], line: Number(match[5])});
      continue;
    }
    if (!/^[0-9A-F]{4}  /.test(line)) continue;
    const address = parseInt(line.slice(0, 4), 16);
    const gutter = line.slice(6, 29).trim();
    const identity = line.slice(31, 55).trim();
    if (identity) {
      const match = /^(\S+):(\d+)$/.exec(identity);
      assert.ok(match, 'listing source identity');
      previous = {file: match[1], line: Number(match[2])};
    }
    assert.ok(previous, 'continuation has source');
    const id = key(previous.file, previous.line);
    const reserve = /^<(\d+) reserved>$/.exec(gutter);
    if (reserve) assert.ok(Number(reserve[1]) <= 65535, 'bounded reserve');
    const bytes = reserve ? Array(Number(reserve[1])).fill(0) : gutter.split(' ').map(token => {
      assert.match(token, /^[0-9A-F]{2}$/); return parseInt(token, 16);
    });
    byteCount += bytes.length; assert.ok(byteCount <= 65535, 'bounded listing image');
    let group = groups.get(id);
    if (!group) {
      group = {...previous, address, bytes: [], reserve: Boolean(reserve)};
      groups.set(id, group);
    }
    assert.equal(group.address + group.bytes.length, address, 'contiguous source emission');
    assert.equal(group.reserve, Boolean(reserve), 'one source emission kind');
    group.bytes.push(...bytes);
  }
  return {groups, declarations};
}

function uncomment(text) {
  let quote = null;
  for (let index = 0; index < text.length; index++) {
    const char = text[index];
    if (quote) { if (char === quote) quote = null; }
    else if (char === '"' || char === "'" && (index === 0 || !/[A-Za-z0-9_]/.test(text[index - 1]))) quote = char;
    else if (char === ';') return text.slice(0, index).trim();
  }
  return text.trim();
}
function statement(text) {
  return uncomment(text).replace(/^\.?[A-Za-z_][A-Za-z0-9_]*\s*:\s*/, '').trim();
}
function split(text) {
  const out = []; let start = 0; let depth = 0; let quote = null;
  for (let index = 0; index < text.length; index++) {
    const char = text[index];
    if (quote) { if (char === quote) quote = null; continue; }
    if (char === '"' || char === "'" && (index === 0 || !/[A-Za-z0-9_]/.test(text[index - 1]))) quote = char;
    else if (char === '(') depth++;
    else if (char === ')') depth--;
    else if (char === ',' && depth === 0) { out.push(text.slice(start, index).trim()); start = index + 1; }
  }
  assert.equal(depth, 0); assert.equal(quote, null);
  out.push(text.slice(start).trim()); return out;
}

// This finite expression grammar uses no eval.
// Unknown names and forms stop comparison.
function expression(text, value, cursor) {
  const tokens = [];
  for (let offset = 0; offset < text.length;) {
    const match = /^(\s+|\$[0-9A-Fa-f]+|\$|[0-9]+|\.?[A-Za-z_][A-Za-z0-9_]*|'[^']'|[()+*\/-])/.exec(text.slice(offset));
    assert.ok(match, 'unsupported expression: ' + text);
    offset += match[0].length;
    if (!/^\s+$/.test(match[0])) tokens.push(match[0]);
  }
  let at = 0;
  function atom() {
    const token = tokens[at++]; assert.ok(token, 'expression atom');
    if (token === '+') return atom();
    if (token === '-') return -atom();
    if (token === '(') { const result = sum(); assert.equal(tokens[at++], ')'); return result; }
    if (token === '$') { assert.ok(Number.isSafeInteger(cursor)); return cursor; }
    if (/^\$[0-9A-Fa-f]+$/.test(token)) return parseInt(token.slice(1), 16);
    if (/^[0-9]+$/.test(token)) return Number(token);
    if (/^'[^']'$/.test(token)) return token.charCodeAt(1);
    return value(token.toUpperCase());
  }
  function product() {
    let result = atom();
    while (tokens[at] === '*' || tokens[at] === '/') {
      const op = tokens[at++]; const right = atom();
      assert.ok(op !== '/' || right !== 0);
      result = op === '*' ? result * right : Math.trunc(result / right);
    }
    return result;
  }
  function sum() {
    let result = product();
    while (tokens[at] === '+' || tokens[at] === '-') {
      const op = tokens[at++]; const right = product(); result = op === '+' ? result + right : result - right;
    }
    return result;
  }
  const result = sum(); assert.equal(at, tokens.length, 'whole expression');
  assert.ok(Number.isSafeInteger(result)); return result;
}

function sourceLine(sources, file, line) {
  assert.ok(Object.hasOwn(sources, file), 'bound source part ' + file);
  const lines = sources[file].toString('latin1').split(/\r\n|\n|\r/);
  assert.ok(line > 0 && line <= lines.length); return lines[line - 1];
}
function globalIndex(raw, listed, sources) {
  return new Map(raw.map(row => {
    const matches = listed.declarations.filter(item => item.name.toUpperCase() === row.name);
    assert.equal(matches.length, 1, 'global declaration source ' + row.name);
    const declaration = matches[0]; assert.equal(declaration.value, row.value);
    const source = uncomment(sourceLine(sources, declaration.file, declaration.line));
    const match = /^([A-Za-z_][A-Za-z0-9_]*)(?:\s*:\s*|\s+)(.*)$/.exec(source);
    assert.ok(match && match[1].toUpperCase() === row.name, 'native declaration/source join ' + row.name);
    const equ = /^EQU\s+(.+)$/i.exec(match[2]);
    assert.equal(Boolean(equ), declaration.constant, 'EQU classification ' + row.name);
    return [row.name, {...row, ...declaration, expression: equ?.[1] ?? null, source}];
  }));
}

function addressMap(splices) {
  const sorted = [...splices].sort((a, b) => a.address - b.address);
  for (let index = 1; index < sorted.length; index++) assert.ok(sorted[index - 1].address + sorted[index - 1].before <= sorted[index].address);
  return address => {
    let delta = 0;
    for (const splice of sorted) {
      if (address < splice.address) break;
      if (splice.before && address < splice.address + splice.before) {
        assert.equal(address, splice.address, 'no inferred address inside replaced binary');
        return address + delta;
      }
      delta += splice.after - splice.before;
    }
    return address + delta;
  };
}
function expectedGlobals(index, relocate, overrides) {
  const cache = new Map(); const visiting = new Set(); const rows = [];
  const oldValue = name => { assert.ok(index.has(name), 'old symbol ' + name); return index.get(name).value; };
  function current(name) {
    if (cache.has(name)) return cache.get(name);
    assert.ok(index.has(name) && !visiting.has(name), 'defined acyclic global ' + name);
    visiting.add(name); const row = index.get(name); let expected; let oldCursor = null; let newCursor = null;
    if (Object.hasOwn(overrides, name)) expected = overrides[name];
    else if (row.expression === null) expected = relocate(row.value);
    else {
      const at0 = expression(row.expression, oldValue, 0);
      const at1 = expression(row.expression, oldValue, 1);
      const coefficient = at1 - at0;
      if (coefficient) {
        oldCursor = (row.value - at0) / coefficient;
        assert.ok(Number.isSafeInteger(oldCursor)); newCursor = relocate(oldCursor);
      }
      assert.equal(word(expression(row.expression, oldValue, oldCursor ?? 0)), row.value, 'before expression ' + name);
      expected = word(expression(row.expression, current, newCursor ?? 0));
    }
    expected = word(expected); cache.set(name, expected); visiting.delete(name);
    rows.push({name, file: row.file, line: row.line, source: row.source,
      kind: row.expression === null ? 'label-at-mapped-emission-position' : 'source-EQU-expression',
      expression: row.expression, before: row.value, expected, oldCursor, newCursor,
      generatedOverride: Object.hasOwn(overrides, name)});
    return expected;
  }
  for (const name of index.keys()) current(name);
  return {values: cache, rows};
}

function operand(text, before, oldValues, newValues, oldAddress, newAddress, relocate) {
  const locals = [...text.matchAll(/\.[A-Za-z_][A-Za-z0-9_]*/g)].map(match => match[0].toUpperCase());
  if (locals.length) {
    assert.equal(new Set(locals).size, 1, 'one local operand');
    const local = locals[0];
    const get = name => { if (name === local) return 0; assert.ok(oldValues.has(name)); return oldValues.get(name); };
    const zero = expression(text, get, oldAddress);
    const one = expression(text, name => name === local ? 1 : get(name), oldAddress);
    assert.equal(one - zero, 1, 'affine local target');
    const target = word(before - zero);
    return word(expression(text, name => {
      if (name === local) return relocate(target);
      assert.ok(newValues.has(name)); return newValues.get(name);
    }, newAddress));
  }
  const get = (values, name) => { assert.ok(values.has(name), 'operand global ' + name); return values.get(name); };
  assert.equal(word(expression(text, name => get(oldValues, name), oldAddress)), before, 'before operand');
  return word(expression(text, name => get(newValues, name), newAddress));
}

function expectedBytes(group, source, address, oldValues, newValues, relocate) {
  const before = group.bytes; const result = [...before];
  const text = statement(source); const match = /^(\S+)\s*(.*)$/.exec(text);
  assert.ok(match); const mnemonic = match[1].toUpperCase(); const args = split(match[2]);
  const changeWord = expr => {
    assert.ok(before.length >= 2);
    const at = before.length - 2; const old = before[at] | before[at + 1] << 8;
    const value = operand(expr, old, oldValues, newValues, group.address, address, relocate);
    result[at] = value & 255; result[at + 1] = value >>> 8;
  };
  let rule = 'byte-exact-unchanged-instruction-or-literal';
  if (mnemonic === 'JR' || mnemonic === 'DJNZ') {
    assert.equal(before.length, 2); const raw = before[1]; const oldTarget = word(group.address + 2 + (raw < 128 ? raw : raw - 256));
    const target = operand(args.at(-1), oldTarget, oldValues, newValues, group.address, address, relocate);
    const displacement = target - (address + 2); assert.ok(displacement >= -128 && displacement <= 127);
    result[1] = displacement & 255; rule = 'mapped-native-relative-target';
  } else if ((mnemonic === 'JP' || mnemonic === 'CALL') && !/^\((HL|IX|IY)\)$/i.test(args.at(-1))) {
    changeWord(args.at(-1)); rule = 'source-absolute-control-operand';
  } else if (mnemonic === 'LD' && args.length === 2) {
    const pair = /^(BC|DE|HL|SP|IX|IY)$/i;
    const indirect = value => /^\((.+)\)$/.exec(value);
    const left = indirect(args[0]); const right = indirect(args[1]);
    if (left && !/^(BC|DE|HL|SP|C|IX(?:[+-].*)?|IY(?:[+-].*)?)$/i.test(left[1])) {
      changeWord(left[1]); rule = 'source-absolute-store-address';
    } else if (right && !/^(BC|DE|HL|SP|C|IX(?:[+-].*)?|IY(?:[+-].*)?)$/i.test(right[1])) {
      changeWord(right[1]); rule = 'source-absolute-load-address';
    } else if (pair.test(args[0]) && !pair.test(args[1]) && !right) {
      changeWord(args[1]); rule = 'source-word-immediate';
    }
  } else if (mnemonic === 'DW') {
    assert.equal(before.length, args.length * 2);
    for (let index = 0; index < args.length; index++) {
      const old = before[index * 2] | before[index * 2 + 1] << 8;
      const value = operand(args[index], old, oldValues, newValues, group.address + index * 2, address + index * 2, relocate);
      result[index * 2] = value & 255; result[index * 2 + 1] = value >>> 8;
    }
    rule = 'source-word-data-expressions';
  }
  return {bytes: result, rule};
}

// This joins renderer bytes to the raw
// generation. It is not an owner witness.
function generationJoin(actual, listed, image, base) {
  const parts = new Map(actual.project.parts.map(part => [part.ordinal, part]));
  const coverage = new Map();
  const add = (source, address, count) => {
    assert.ok(source && parts.has(source.ordinal), 'native image source');
    const file = parts.get(source.ordinal).logicalIdentity;
    for (let index = 0; index < count; index++) {
      const position = address + index;
      assert.ok(!coverage.has(position), 'non-overlapping native emission');
      coverage.set(position, key(file, source.line));
    }
  };
  for (const op of actual.generation.images) add(op.source, op.address, op.bytes.length);
  for (const event of actual.generation.layout ?? []) if (event.kind === 'reserve') add(event.source, event.address, event.count);
  for (const group of listed.groups.values()) {
    for (let index = 0; index < group.bytes.length; index++) {
      const address = group.address + index;
      assert.equal(coverage.get(address), key(group.file, group.line), 'listing/generation coordinate');
      assert.equal(image[address - base], group.bytes[index], 'listing/materialized byte');
    }
  }
  assert.equal(coverage.size, image.length, 'complete native emission coverage');
}

export function comparePhase({kind, before, current, oldSources, newSources, payloads = {}, generated = {}}) {
  const oldList = listing(before.listing); const newList = listing(current.listing);
  const oldRaw = before.sym ? symbols(before.sym) : oldList.declarations.filter(row => !row.name.startsWith('.')).map(row => ({name: row.name.toUpperCase(), value: row.value}));
  const newRaw = symbols(current.sym);
  assert.equal(oldRaw.length, kind === 'body' ? 509 : 32);
  assert.equal(newRaw.length, oldRaw.length);
  if (kind === 'body') assert.deepEqual(newRaw.map(row => row.name), oldRaw.map(row => row.name), 'raw native global order');
  else assert.deepEqual(newRaw.map(row => row.name).toSorted(), oldRaw.map(row => row.name).toSorted(), 'loader complete global set');
  const index = globalIndex(oldRaw, oldList, oldSources);
  const oldValues = new Map(oldRaw.map(row => [row.name, row.value]));
  const insertion = kind === 'body' ? oldValues.get('SAYDB') : null;
  const splices = [];
  if (kind === 'body') splices.push({address: insertion, before: 0, after: 2});
  else {
    for (const group of oldList.groups.values()) {
      const line = statement(sourceLine(oldSources, group.file, group.line));
      const match = /^INCBIN\s+"([^"]+)"/i.exec(line);
      if (match) {
        assert.ok(Object.hasOwn(payloads, match[1]), 'three bound binary includes');
        splices.push({address: group.address, before: group.bytes.length, after: payloads[match[1]].length});
      }
    }
    assert.equal(splices.length, 3);
  }
  const relocate = addressMap(splices);
  const expected = expectedGlobals(index, relocate, generated);
  const matrix = newRaw.map(row => {
    const declaration = index.get(row.name); assert.ok(declaration);
    assert.equal(row.value, expected.values.get(row.name), 'complete expression-aware global ' + row.name);
    const line = declaration.line + (kind === 'body' && declaration.file === 'list2.asm' && declaration.line > 417 ? 1 : 0);
    const actual = current.raw.generation.symbols.filter(symbol => symbol.name === row.name);
    assert.ok(actual.length > 0, 'current generation global source');
    for (const symbol of actual) assert.ok(symbol.value === row.value && symbol.source?.logicalIdentity === declaration.file && symbol.source?.line === line, 'current global generation/source join');
    return {...expected.rows.find(item => item.name === row.name), current: row.value, currentLine: line};
  });
  const emissions = []; const used = new Set();
  for (const [id, group] of oldList.groups) {
    const mappedLine = group.line + (kind === 'body' && group.file === 'list2.asm' && group.line > 417 ? 1 : 0);
    const mappedId = key(group.file, mappedLine); const next = newList.groups.get(mappedId);
    assert.ok(next, 'corresponding source emission ' + id); used.add(mappedId);
    assert.equal(next.address, relocate(group.address), 'mapped emission address');
    const oldSource = sourceLine(oldSources, group.file, group.line);
    assert.equal(sourceLine(newSources, group.file, mappedLine), oldSource, 'unchanged source emission text');
    let value; let rule;
    const binary = /^INCBIN\s+"([^"]+)"/i.exec(statement(oldSource));
    if (kind === 'loader' && binary) { value = [...payloads[binary[1]]]; rule = 'separately-verified-bound-INCBIN-payload'; }
    else if (group.reserve) { value = [...group.bytes]; rule = 'unchanged-zero-reservation'; }
    else { const answer = expectedBytes(group, oldSource, next.address, oldValues, expected.values, relocate); value = answer.bytes; rule = answer.rule; }
    assert.deepEqual(next.bytes, value, 'fully explained emission bytes ' + id);
    emissions.push({before: {file: group.file, line: group.line, address: group.address, bytes: group.bytes},
      current: {file: next.file, line: next.line, address: next.address, bytes: next.bytes}, rule});
  }
  if (kind === 'body') {
    const added = newList.groups.get('list2.asm:418'); assert.ok(added);
    assert.equal(added.address, insertion); assert.deepEqual(added.bytes, [0x18, 0x0a]);
    assert.equal(statement(sourceLine(newSources, 'list2.asm', 418)).toUpperCase(), 'JR STPAST');
    used.add('list2.asm:418'); emissions.push({before: null, current: added, rule: 'sole-reviewed-DBE53-JR-insertion'});
  }
  assert.deepEqual([...used].toSorted(), [...newList.groups.keys()].toSorted(), 'no unexplained new emission');
  const base = kind === 'body' ? oldValues.get('TDBBODY') : oldValues.get('LDSTART');
  generationJoin(current.raw, newList, current.bin, base);
  return {kind, globals: matrix, rawOrderBefore: oldRaw.map(row => row.name), rawOrderCurrent: newRaw.map(row => row.name),
    emissions, splices, complete: true, nativeOwnerQualified: false, nativeComplete: false};
}

// Check the complete old grammar before
// spending any native assembly call.
export function precheck({kind, before, sources}) {
  const listed = listing(before.listing);
  const raw = before.sym ? symbols(before.sym) : listed.declarations.filter(row => !row.name.startsWith('.')).map(row => ({name: row.name.toUpperCase(), value: row.value}));
  assert.equal(raw.length, kind === 'body' ? 509 : 32);
  const index = globalIndex(raw, listed, sources);
  const expected = expectedGlobals(index, value => value, {});
  const values = new Map(raw.map(row => [row.name, row.value]));
  for (const row of raw) assert.equal(expected.values.get(row.name), row.value);
  for (const group of listed.groups.values()) {
    if (group.reserve) assert.ok(group.bytes.every(byte => byte === 0));
    else assert.deepEqual(expectedBytes(group, sourceLine(sources, group.file, group.line),
      group.address, values, values, value => value).bytes, group.bytes, 'complete before operand grammar');
  }
  return {globals: raw.length, sourceEmissions: listed.groups.size, complete: true};
}
