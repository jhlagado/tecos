// Build every file of LIVE that goes on a card into build/live.
//
//   TECOS_ROOT=/path/to/tecos TAS_ROOT=/path/to/tas npm run build
//
// TECOS_ROOT is a Tecos checkout. TAS_ROOT is TAS at the commit in
// pins.json. The names and addresses the tests watch go to build/map.json.
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { live } from './live.mjs';

const { TECOS_ROOT, TAS_ROOT } = process.env;
if (!TECOS_ROOT || !TAS_ROOT) throw Error('Set TECOS_ROOT and TAS_ROOT');
const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/live');
const { files, maps } = await live({
  tas: resolve(TAS_ROOT), tecos: resolve(TECOS_ROOT),
  src: join(root, 'src'), examples: join(root, 'examples'), work: join(root, 'build/work'),
});
mkdirSync(out, { recursive: true });
writeFileSync(join(root, 'build/map.json'), JSON.stringify(maps));
for (const [name, bytes] of Object.entries(files)) {
  writeFileSync(join(out, name), bytes);
  console.log(name.padEnd(12), String(bytes.length).padStart(6), createHash('sha256').update(bytes).digest('hex'));
}
