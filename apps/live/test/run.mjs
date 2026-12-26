// The tests of LIVE, run against the build in build/live.
//
//   node test/run.mjs [WORDS]
//
// Each job boots the services on a card of its own, and six run at
// a time. WORDS picks the jobs whose names hold one of them. TECOS_ROOT is
// a Tecos checkout with dist/starter.img built, and TAS_ROOT the TAS that
// built LIVE. Output goes to build/test, one log for each job.
//
// A new test must name a fault of the product that none here would catch,
// and must run the product. A slow one takes the place of another. The
// whole set stays within five minutes and 950 MB.
import { spawn } from 'node:child_process';
import { createWriteStream, mkdirSync } from 'node:fs';
import { resolve } from 'node:path';

const { TECOS_ROOT, TAS_ROOT } = process.env;
if (!TECOS_ROOT || !TAS_ROOT) throw Error('Set TECOS_ROOT and TAS_ROOT');
const here = import.meta.dirname, root = resolve(here, '..');
const rows = names => names.split(' ').map(n => 'rows ' + n);
// The longest first.
const jobs = [
  ...rows('TED TAS IFS WORDS SHOWN'), 'rows RICH FAULT=1', 'reads HELLO', 'cut HELLO', 'tables TWOK', 'bank-retry', 'proof TWOK', 'power TWOK',
  ...rows('EQUTWINS HERE2 IFOPS IFHERE'), 'guest-lcd', 'consoles', 'proof MAKER',
  ...rows('REFLIM LARGE SYMLIM OTHER IFDEAD PRIVOP'), 'guest POKE', 'stale STALE', 'find FINDRUN', 'flip HELLO',
  ...rows('FAULTY EDGE RANGE REFUSE RICH PASTED OPERATE RESCOPE POINTS EXPFULL EXPOVER'),
  'views', 'missing-writer',
];
const words = process.argv.slice(2), chosen = jobs.filter(j => !words.length || words.some(w => j.includes(w)));
const out = resolve(root, 'build/test'), failed = [], started = Date.now();
mkdirSync(out, { recursive: true });

function run(job) {
  const [mode, name, ...set] = job.split(' '), t = Date.now(), log = createWriteStream(resolve(out, job.replaceAll(' ', '-') + '.log'));
  const p = spawn(process.execPath, name ? [resolve(here, 'projects.mjs'), mode, name] : [resolve(here, mode + '.mjs')],
    { cwd: root, env: { ...process.env, ...Object.fromEntries(set.map(v => v.split('='))) }, stdio: ['ignore', 'pipe', 'pipe'] });
  let tail = '';
  for (const s of [p.stdout, p.stderr]) s.on('data', d => { log.write(d); tail = (tail + d).slice(-4000); });
  return new Promise(done => p.on('close', code => {
    log.end();
    if (code) {
      failed.push(job);
      console.log(tail);
    }
    console.log(code ? 'FAIL' : 'pass', job, Math.round((Date.now() - t) / 1000) + ' s');
    done();
  }));
}
const left = [...chosen];
await Promise.all(Array.from({ length: Number(process.env.JOBS ?? 6) }, async () => { while (left.length) await run(left.shift()); }));
console.log(chosen.length - failed.length, 'of', chosen.length, 'passed in', Math.round((Date.now() - started) / 1000), 's', failed.length ? 'FAILED ' + failed.join(', ') : '');
process.exitCode = failed.length ? 1 : 0;
