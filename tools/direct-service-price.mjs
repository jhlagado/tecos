#!/usr/bin/env node
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { basename, resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { Machine, symbolsFromD8 } from '../host/machine.mjs';
import { createContainer, findVolume, parseContainer, volumePayload } from './lib/container.mjs';
import { CpmVolume } from './lib/cpmfs.mjs';
import { finishBarePrompt } from '../test/lib/public-caller.mjs';

const root = resolve(import.meta.dirname, '..');
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const put = (m, at, n) => { m.write(at, n & 255); m.write(at + 1, n >> 8); };
const range = (m, start, end) => Uint8Array.from({ length: end - start }, (_, i) => m.read(start + i));

function price(dir, file) {
  const rom = readFileSync(resolve(dir, 'tecos.rom'));
  const symbols = symbolsFromD8(JSON.parse(readFileSync(resolve(dir, 'tecos.d8.json'))));
  const census = JSON.parse(readFileSync(resolve(dir, 'census.json')));
  assert.equal(sha(rom), census.sha256);
  const card = createContainer([{ geometry: 'G1M', label: 'SYSTEM', mount: 'A' },
    { geometry: 'G8M', label: 'WORK', mount: 'B' }]);
  const a = findVolume(parseContainer(card), 'A');
  new CpmVolume(volumePayload(card, a), a.g, { readOnly: false }).write('INPUT.SVC', file);
  const m = new Machine({ rom, symbols, sdImage: card, clock: new Date(2026, 0, 1, 12) });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, 'boot prompt');
  finishBarePrompt(m);
  const fcb = m.sym('CMDFCB');
  for (let i = 0; i < 36; i += 1) m.write(fcb + i, 0);
  [...Buffer.from('INPUT   SVC')].forEach((b, i) => m.write(fcb + 1 + i, b));
  const ceiling = word(m, 6), image = file.readUInt16LE(6), extra = file.readUInt16LE(8);
  const pages = Math.ceil((image + extra) / 256), base = (ceiling & 0xff00) - pages * 256;
  for (let at = 0x100; at < 0x8100; at += 1) m.write(at, at * 17 & 255);
  const protectedBytes = range(m, 0x100, 0x8100);
  const step = m.step.bind(m), readBlock = m.sd.readBlock.bind(m.sd);
  let records = 0, blocks = 0, directRecords = 0, lowSp = m.sym('CSTKTOP');
  m.sd.readBlock = arg => { blocks += 1; return readBlock(arg); };
  m.step = () => {
    const c = m.cpu.cpu;
    if (m.pc === 5 && c.c === 20 && c.d * 256 + c.e === fcb) {
      records += 1;
      const dma = word(m, m.sym('CURDMA'));
      if (dma >= base && dma + 128 <= base + image) directRecords += 1;
    }
    if (m.classicBankIn && c.sp >= m.sym('CSTKBAS') && c.sp <= m.sym('CSTKTOP')) lowSp = Math.min(lowSp, c.sp);
    return step();
  };
  const sp = m.sym('CSTKTOP') - 2;
  put(m, sp, 0x60);
  Object.assign(m.cpu.cpu, { pc: m.sym('SVCGO'), sp });
  const start = m.cycles;
  m.runUntil(() => m.pc === m.sym('SVCCALL') || m.pc === 0x60, 100_000_000, 'pre-INIT boundary');
  assert.equal(m.pc, m.sym('SVCCALL'), 'unchanged input reaches INIT');
  assert.equal(word(m, 6), base);
  return { romSha256: sha(rom), romUsed: census.rom.used, romFree: census.rom.free,
    workspaceBytes: 0xc000 - census.ram.fixedBase, bareTpa: ceiling - 0x100,
    preInitTstates: m.cycles - start, sequentialReads: records, physicalReads: blocks,
    directRecords, ccpStackDepth: m.sym('CSTKTOP') - lowSp,
    imageBytes: image, extraBytes: extra, pages, pageSlack: pages * 256 - image - extra,
    ceilingSlack: ceiling & 255, remainingTpa: base - 0x100,
    protectedTpaIntact: Buffer.from(range(m, 0x100, 0x8100)).equals(Buffer.from(protectedBytes)) };
}

const oldDir = resolve(root, 'build/direct-service-baseline');
const newDir = resolve(root, 'build/tecos');
const paths = process.argv.slice(2);
assert.ok(paths.length, 'give one or more unchanged .SVC files');
const results = paths.map(path => {
  const file = readFileSync(path), baseline = price(oldDir, file), direct = price(newDir, file);
  assert.equal(direct.protectedTpaIntact, true);
  return { input: basename(path), fileBytes: file.length, fileSha256: sha(file), baseline, direct,
    delta: { rom: direct.romUsed - baseline.romUsed,
      workspace: direct.workspaceBytes - baseline.workspaceBytes,
      preInitTstates: direct.preInitTstates - baseline.preInitTstates,
      ccpStack: direct.ccpStackDepth - baseline.ccpStackDepth } };
});
console.log(JSON.stringify(results, null, 2));
