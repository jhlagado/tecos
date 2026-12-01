// Host-only trial of packed range analysis and native Z80 lowering.
import assert from 'node:assert/strict';
import {createHarness} from './tecos-harness.mjs';

const wordMin = -32768;
const wordMax = 32767;
const widthMask = 0x3f;
const mayBeNegative = 0x40;
const wholeNumber = 0x80;
const powerOfTwoMagnitude = 0x100;

function describe(min, max, powerOfTwo = false) {
  const signed = min < 0;
  const needed = signed ? Math.max(-min, max + 1) : max + 1;
  const width = Math.max(1, Math.ceil(Math.log2(needed)) + Number(signed));
  return width | wholeNumber | (signed ? mayBeNegative : 0) |
    (powerOfTwo ? powerOfTwoMagnitude : 0);
}

function bounds(descriptor) {
  const width = descriptor & widthMask;
  return descriptor & mayBeNegative
    ? [-(2 ** (width - 1)), 2 ** (width - 1) - 1]
    : [0, 2 ** width - 1];
}

function analyze(stream) {
  const stack = [];
  const facts = [];
  for (const [op, literal] of stream) {
    let descriptor;
    switch (op) {
      case 'load':
        descriptor = describe(wordMin, wordMax);
        break;
      case 'const':
        descriptor = describe(literal, literal, Number.isInteger(Math.log2(Math.abs(literal))));
        break;
      case 'idiv':
      case 'mul':
      case 'add': {
        const right = stack.pop();
        const left = stack.pop();
        assert.ok(left.descriptor & right.descriptor & wholeNumber);
        const [min, max] = bounds(left.descriptor);
        const exact = stream[right.producer];
        let range;
        if (op === 'add') {
          const [low, high] = exact[0] === 'const' ? [exact[1], exact[1]] : bounds(right.descriptor);
          range = [min + low, max + high];
        } else {
          assert.equal(exact[0], 'const', 'this trial lowers constant multiply and division');
          assert.notEqual(exact[1], 0);
          range = op === 'mul' ? [min * exact[1], max * exact[1]]
            : [Math.trunc(min / exact[1]), Math.trunc(max / exact[1])];
        }
        descriptor = describe(Math.min(...range), Math.max(...range));
        break;
      }
      default:
        assert.fail('unhandled instruction ' + op);
    }
    const producer = facts.push(descriptor) - 1;
    stack.push({descriptor, producer});
  }
  assert.equal(stack.length, 1);
  return facts;
}

function fitsWord(descriptor) {
  const [min, max] = bounds(descriptor);
  return min >= wordMin && max <= wordMax;
}

function lower(stream, facts) {
  const [, [, constant], [op]] = stream;
  assert.ok(facts[1] & powerOfTwoMagnitude);
  const shifts = Math.log2(Math.abs(constant));
  const result = facts.at(-1);
  if (op === 'idiv') {
    assert.deepEqual(stream.slice(3), [['const', 1], ['add']]);
    assert.ok(constant > 1 && fitsWord(result));
    // The arithmetic shift rounds down. Bias negative values to truncate toward zero.
    return [
      '  bit 7,h', '  jr z,SHIFT', '  ld de,' + (constant - 1), '  add hl,de',
      'SHIFT:',
      ...Array.from({length: shifts}, () => ['  sra h', '  rr l']).flat(),
      '  inc hl', '  or a',
    ];
  }

  assert.equal(op, 'mul');
  assert.ok(constant < 0 && !fitsWord(result));
  // Guard the input against the signed bounds of the final product.
  const low = Math.ceil(wordMax / constant);
  const span = Math.floor(wordMin / constant) - low;
  return [
    '  ld de,' + (low & 0xffff), '  or a', '  sbc hl,de',
    '  ld de,' + (span + 1), '  or a', '  sbc hl,de', '  ccf', '  jr c,DONE',
    '  add hl,de', '  ld de,' + (low & 0xffff), '  add hl,de',
    ...Array.from({length: shifts}, () => '  add hl,hl'),
    '  xor a', '  sub l', '  ld l,a', '  sbc a,a', '  sub h', '  ld h,a', '  or a',
  ];
}

const trials = [
  {
    name: 'divide-by-four-then-add-one',
    stream: [['load'], ['const', 4], ['idiv'], ['const', 1], ['add']],
    reference: n => [n, 4n, n / 4n, 1n, n / 4n + 1n],
    widths: [16, 3, 14, 1, 15],
  },
  {
    name: 'multiply-by-negative-four',
    stream: [['load'], ['const', -4], ['mul']],
    reference: n => [n, -4n, n * -4n],
    widths: [16, 3, 19],
  },
];

const [root, packet] = process.argv.slice(2);
assert.ok(root && packet, 'usage: node tools/probe-expression-ranges.mjs TECOS_ROOT QUALIFIED_PACKET');
const harness = await createHarness(root, packet);
const machine = harness.boot(harness.card());
const cpu = machine.cpu.cpu;
const write = machine.cpu.hardware.memWrite;
const entry = 0x100;
const originalWord = 0x5aa5;

for (const trial of trials) {
  const facts = analyze(trial.stream);
  assert.deepEqual(facts.map(fact => fact & widthMask), trial.widths);
  const lines = lower(trial.stream, facts);
  const source = [
    '  org $0100', ...lines, '  ld (RESULT),hl', 'DONE:', '  halt',
    'RESULT:', '  dw 0', '  db "RNGE"', '  dw DONE,RESULT', '',
  ].join('\n');
  const {bytes} = harness.assemble(source, 'RNGPROBE');
  const image = Buffer.from(bytes);
  const marker = image.lastIndexOf('RNGE');
  assert.ok(marker > 0);
  const done = image.readUInt16LE(marker + 4);
  const destination = image.readUInt16LE(marker + 6);
  for (let i = 0; i < marker; i++) write(entry + i, image[i]);

  let minCycles = Infinity;
  let maxCycles = 0;
  let quantityErrors = 0;
  for (let input = wordMin; input <= wordMax; input++) {
    const possibleValues = trial.reference(BigInt(input));
    for (let i = 0; i < facts.length; i++) {
      const [min, max] = bounds(facts[i]);
      const value = possibleValues[i];
      assert.ok(value >= min && value <= max, trial.name + ' unsound range at instruction ' + i);
      if (facts[i] & powerOfTwoMagnitude) {
        const magnitude = value < 0n ? -value : value;
        assert.ok(magnitude > 0n && (magnitude & (magnitude - 1n)) === 0n);
      }
    }
    const result = Number(possibleValues.at(-1));
    const fails = result < wordMin || result > wordMax;
    write(destination, originalWord & 0xff);
    write(destination + 1, originalWord >> 8);
    cpu.h = (input >> 8) & 0xff;
    cpu.l = input & 0xff;
    cpu.pc = entry;
    const startCycles = machine.cycles;
    machine.runUntil(() => machine.pc === done, 500, trial.name);
    const cycles = machine.cycles - startCycles;
    minCycles = Math.min(minCycles, cycles);
    maxCycles = Math.max(maxCycles, cycles);
    const stored = machine.read(destination) | (machine.read(destination + 1) << 8);
    assert.equal(Boolean(cpu.flags.C), fails, trial.name + ' status for ' + input);
    assert.equal(stored, fails ? originalWord : result & 0xffff, trial.name + ' store for ' + input);
    quantityErrors += Number(fails);
  }
  console.log(JSON.stringify({
    trial: trial.name,
    inputs: wordMax - wordMin + 1,
    analyzedWidths: trial.widths,
    emittedBytes: done - entry,
    minCycles,
    maxCycles,
    quantityErrors,
  }));
}
assert.deepEqual(machine.violations, []);
