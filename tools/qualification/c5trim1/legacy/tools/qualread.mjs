// C5-C6's bounded reading controls. These do not run or pass a product gate.
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const INPUTS = JSON.parse(readFileSync(new URL('../evidence/c5-c6/inputs.json', import.meta.url)));
export function approvedCommandFile(bytes) {
  return createHash('sha256').update(bytes).digest('hex') === INPUTS.approvedCommandFile.sha256;
}
export function machineEntry(machine) {
  const entry = machine.read(6) | (machine.read(7) << 8);
  if (entry <= 0x100 || entry >= 0xc000) throw new Error(`invalid BDOS entry ${entry.toString(16)}`);
  return entry;
}
export function capacityOptions(entry) {
  if (!Number.isInteger(entry) || entry <= 0x100 || entry >= 0xc000) throw new Error('invalid capacity entry');
  return { top: entry, maxCycles: 8_000_000_000 };
}

export function assertMachineEntry(machine, expected) {
  const actual = machineEntry(machine);
  if (actual !== expected) throw new Error(`BDOS entry changed: ${actual.toString(16)} != ${expected.toString(16)}`);
  return actual;
}
export function capacityRunner(runCpm, entry) {
  capacityOptions(entry);
  return (com, args, files, options = {}) => runCpm(com, args, files, { ...options, ...capacityOptions(entry) });
}
export function preservationEdits(file, diff, original, current) {
  // Only this exact command file is exempted; other files keep the old rule.
  if (file === 'editor-command.asm' && approvedCommandFile(current)) return [];
  const allowed = { 'editor-main.asm': ['RUN', 'MAINLOOP', 'COMEXI', 'RUNERROR'], 'editor-save.asm': ['SAVSUC'], 'editor-screen.asm': ['SELSCR', 'SELSCRCL', 'STAMES', 'STAMESDO', 'STAMESTE'] };
  const old = original.split('\n'), edited = [];
  for (const m of diff.matchAll(/^@@ -(\d+)/gm)) {
    let i = +m[1] - 1, label = null;
    for (; i >= 0 && !label; i -= 1) label = /^([A-Z0-9]+):/.exec(old[i])?.[1];
    if (!(allowed[file] ?? []).includes(label)) edited.push(`${file}:${label}`);
  }
  return edited;
}
