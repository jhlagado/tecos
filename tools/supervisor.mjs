// Build the optional supervisor and three disposable demonstration cards.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { makeSvc, packSvc } from './lib/svc.mjs';
import { displayFiles } from './lib/starter.mjs';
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
const managed = await makeSvc(resolve(root, 'services/supv.asm'), { work: out, defs: { MANAGED: 1 } });
const handoff = await assembleProgram(resolve(root, 'programs/HANDOFF.ASM'));
const tools = {};
for (const name of ['RED', 'BLUE']) {
  tools[name] = await makeSvc(resolve(root, 'services/tool.asm'), {
    work: out, defs: { TOOLNAME: name.padEnd(8) }, deps: [{ name: 'SUPV', version: 2 }],
  });
}

function buildCard(label, image, directory, files) {
  mkdirSync(directory, { recursive: true });
  const card = createContainer([{ geometry: 'G1M', label, mount: 'A' }]);
  const vol = findVolume(parseContainer(card), 'A');
  const a = new CpmVolume(volumePayload(card, vol), vol.g, { readOnly: false });
  for (const [name, bytes] of Object.entries(files)) {
    writeFileSync(resolve(directory, name), bytes);
    a.write(name, bytes, { text: name.endsWith('.ENV') });
  }
  if (!files['STARTUP.CMD']) a.write('STARTUP.CMD', Buffer.from('SUPV.SVC\r\n\x1a'));
  writeFileSync(resolve(out, image), card);
}

buildCard('SUPERVISOR', 'demo.img', out, files);
buildCard('HANDOFF', 'handoff.img', resolve(out, 'managed'), {
  'SUPV.SVC': managed.file, 'HANDOFF.COM': handoff.bytes,
  'RED.SVC': tools.RED.file, 'BLUE.SVC': tools.BLUE.file,
});
const shell = await makeSvc(resolve(root, 'services/shell.asm'), { work: out, defs: { V_LIVE: 1 } });
const colours = {};
// Use the normal startup order. Only LIVE may start the managed loop.
const startup = await displayFiles(root, { assembleShell: () => shell.file });
const liveFiles = Object.fromEntries(startup.map(({ name, bytes }) => [name, bytes]));
liveFiles['DEMO.ENV'] = readFileSync(resolve(root, 'programs/DEMO.ENV'));
for (const name of ['RED', 'BLUE', 'GREEN']) {
  colours[name] = await makeSvc(resolve(root, 'services/tool.asm'), {
    work: out, defs: { TOOLNAME: name.padEnd(8) },
  });
  liveFiles[name + '.SVC'] = colours[name].file;
}
buildCard('LIVE', 'live.img', resolve(out, 'live'), liveFiles);
export { managed, handoff, tools, shell, colours };
writeFileSync(resolve(out, 'symbols.json'), JSON.stringify(service.symbols, null, 2) + '\n');
function size(svc) {
  const extra = svc.file[8] + 256 * svc.file[9];
  const total = svc.image + extra;
  return { imageBytes: svc.image, fileBytes: svc.file.length, extra,
    pages: Math.ceil(total / 256), pageSlack: -total & 255 };
}
console.log(JSON.stringify({ ...size(service), serviceWorkspaceBytes: 0, callerContextBytes: 55,
  demoBytes: demo.bytes.length, directory: out, live: {
    shell: size(shell), tool: size(colours.GREEN), sessionBytes: shell.symbols.LIVEEND - shell.symbols.LIVEBASE,
    stackBytes: shell.symbols.LIVEEND - shell.symbols.STACKLOW, overlayRecords: shell.overlay.records,
  }, handoff: {
    supervisor: size(managed), red: size(tools.RED), blue: size(tools.BLUE),
    contextBytes: handoff.symbols.STACKLOW - handoff.symbols.CONTEXT,
    stackBytes: handoff.symbols.STACKTOP - handoff.symbols.STACKLOW, comBytes: handoff.bytes.length,
  } }));
