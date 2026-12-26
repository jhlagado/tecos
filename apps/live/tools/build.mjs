// Build every file of LIVE that goes on a card into build/live.
//
//   npm run build
//
// The names and addresses the tests watch go to build/map.json.
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { live } from './live.mjs';

const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/live');
const { files, maps } = await live();
mkdirSync(out, { recursive: true });
writeFileSync(join(root, 'build/map.json'), JSON.stringify(maps));
for (const [name, bytes] of Object.entries(files)) {
  writeFileSync(join(out, name), bytes);
  console.log(name.padEnd(12), String(bytes.length).padStart(6), createHash('sha256').update(bytes).digest('hex'));
}
