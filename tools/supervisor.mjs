// Build the optional supervisor and a complete disposable demonstration card.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { makeSvc, packSvc } from './lib/svc.mjs';
import { assembleProgram } from './lib/assemble.mjs';
import { createContainer, findVolume, parseContainer, volumePayload } from './lib/container.mjs';
import { CpmVolume } from './lib/cpmfs.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const out = resolve(root, 'build/supv');
mkdirSync(out, { recursive: true });
const service = await makeSvc(resolve(root, 'services/supv.asm'), { work: out });
const demo = await assembleProgram(resolve(root, 'programs/SUPDEMO.ASM'));
const files = { 'SUPV.SVC': service.file, 'SUPDEMO.COM': demo.bytes };

// Two inert, removable v4 services make the card self-contained. Their INIT
// publishes no records; the supervisor is the only registered demo service.
for (const name of ['ONE', 'TWO']) {
  const image = new Uint8Array(32);
  image[0] = 0x44;
  image[3] = 1;
  image.set(Buffer.from(name.padEnd(8)), 17);
  image.set([0xaf, 0x21, 0, 0, 0xc9, 0xb7, 0xc9], 25);
  files[`${name}.SVC`] = packSvc(image, { INIT: 0x119, REMOVE: 0x11e }, []).file;
}
const card = createContainer([{ geometry: 'G1M', label: 'SUPERVISOR', mount: 'A' }]);
const vol = findVolume(parseContainer(card), 'A');
const a = new CpmVolume(volumePayload(card, vol), vol.g, { readOnly: false });
for (const [name, bytes] of Object.entries(files)) {
  writeFileSync(resolve(out, name), bytes);
  a.write(name, bytes);
}
a.write('STARTUP.CMD', Buffer.from('SUPV.SVC\r\n\x1a'));
writeFileSync(resolve(out, 'demo.img'), card);
writeFileSync(resolve(out, 'symbols.json'), JSON.stringify(service.symbols, null, 2) + '\n');
console.log(JSON.stringify({ imageBytes: service.image, fileBytes: service.file.length,
  pages: Math.ceil(service.image / 256), pageSlack: Math.ceil(service.image / 256) * 256 - service.image,
  serviceWorkspaceBytes: 0, callerContextBytes: 55, demoBytes: demo.bytes.length, directory: out }));
