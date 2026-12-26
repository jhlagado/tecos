// The service can be absent on a partially updated card. A missing
// writer must leave no partial new pair and keep an edited one open.
import assert from 'node:assert/strict';
import { built } from './built.mjs';
import { boot, card, files, key, mode, quit, volume, wait } from './keyboard.mjs';

const old = card(), source = volume(old, 'A'), original = boot(old, mode);
original.type('LIVE MAZE\r');
wait(original, /Create project/);
key(original, 60);
wait(original, /0100>RET.*DEBUG/);
quit(original);

for (const which of ['missing', 'short', 'wrong header']) {
  const image = card(), a = volume(image, 'A');
  if (a.find('LIVESAV.SVC')) a.erase('LIVESAV.SVC');
  if (which !== 'missing') {
    const file = built('LIVESAV.SVC');
    // The supervisor loads LIVESAV by itself and needs its entry. The
    // routing Disk compares the header first.
    const name = file.indexOf('LIVFILE ');
    assert(name > 0 && name < 38);
    if (which === 'wrong header') file[name] = 0;
    a.write('LIVESAV.SVC', which === 'short' ? file.subarray(0, 128) : file);
  }
  const m = boot(image, mode);
  m.type('LIVE MAZE\r');
  wait(m, /Create project/);
  key(m, 60);
  m.runUntil(() => m.ready(), 250e6, 'missing writer');
  assert.match(m.text(), /LIVE failed/);
  assert(!a.list().some(f => f.name.startsWith('MAZE.')));
  assert.deepEqual(m.violations, []);

  for (const f of files) a.write(f, source.read(f));
  const again = boot(image, mode);
  again.type('LIVE MAZE\r');
  wait(again, /0100>RET.*DEBUG/);
  key(again, 13);
  wait(again, /SET 0100/);
  key(again, 54);
  wait(again, /Save failed|Project saved/);
  assert.match(again.lcdScreen().join(''), /Save failed/);
  for (const f of files) assert.deepEqual(a.read(f), source.read(f));
  key(again, 13);
  wait(again, /REMOVED 0100/);
  assert.deepEqual(again.violations, []);
  assert.deepEqual(a.verify(), []);
  console.log(which, 'writer refused creation and left the stopped session usable');
}
