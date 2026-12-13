// Disposable LIVEDEV integration card. Build both managed services first.
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { makeSvc } from './lib/svc.mjs';
import { displayFiles } from './lib/starter.mjs';
import { createContainer, findVolume, parseContainer, volumePayload } from './lib/container.mjs';
import { CpmVolume } from './lib/cpmfs.mjs';

const root = resolve(import.meta.dirname, '..');
const out = resolve(root, 'build/develop');
const tea = resolve(process.env.TEA_ROOT ?? resolve(root, '../tea'));
const tbug = resolve(process.env.TBUG_ROOT ?? resolve(root, '../tbug'));
const { Project } = await import(pathToFileURL(resolve(tea, 'model/project.mjs')));
const { commit } = await import(pathToFileURL(resolve(tea, 'model/editor.mjs')));
mkdirSync(out, { recursive: true });
export const shell = await makeSvc(resolve(root, 'services/shell.asm'), {
  work: out, defs: { V_LIVE: 1, V_DEV: 1 },
});
const sizes = {};
function measure(name, bytes) {
  const image = bytes.readUInt16LE(6), extra = bytes.readUInt16LE(8);
  const pages = Math.ceil((image + extra) / 256);
  sizes[name] = { image, extra, pages, slack: pages * 256 - image - extra };
}
measure('SHELL.SVC', Buffer.from(shell.file));
const image = createContainer([{ geometry: 'G1M', label: 'DEVELOP', mount: 'A' }]);
const vol = findVolume(parseContainer(image), 'A');
const disk = new CpmVolume(volumePayload(image, vol), vol.g, { readOnly: false });
for (const { name, bytes } of await displayFiles(root, { assembleShell: () => shell.file })) disk.write(name, bytes);
for (const [dir, file] of [[tea, 'TEA.SVC'], [tbug, 'TBUG.SVC']]) {
  const bytes = readFileSync(resolve(dir, 'build/managed', file));
  if (bytes.toString('ascii', 27, 35) !== 'LIVEDEV ' || bytes[35] !== 2) throw new Error(file + ': expected LIVEDEV v2');
  measure(file, bytes);
  disk.write(file, bytes);
}
export function writeProject(disk, populate, capacity = 512) {
  const stage = mkdtempSync(resolve(out, 'project-'));
  try {
    const project = Project.create(stage, 'HELLO', { capacity, batch: true });
    try {
      populate(project, text => commit(project, project.lineCount, text, { insert: true }));
      project.reconcile();
      project.save();
    } finally {
      project.close();
    }
    for (const type of ['TEA', 'LIN', 'SYM', 'REF']) {
      const file = 'HELLO.' + type;
      disk.write(file, readFileSync(resolve(stage, file)));
    }
  } finally {
    rmSync(stage, { recursive: true });
  }
}

writeProject(disk, (_, line) => {
  for (const text of ['  LD A,41', '  LD E,A', '  LD C,2', '  CALL 0005', '  RET']) line(text);
});
disk.write('HELLO.ENV', Buffer.from('TEA TBUG\n'), { text: true });
export const cardPath = resolve(out, 'develop.img');
writeFileSync(cardPath, image);
console.log({ cardPath, sizes });
