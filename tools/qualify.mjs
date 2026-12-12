// Run strict checks serially, with a fresh process and retained log per file.
// Run directly under the process-tree memory guard to avoid an npm wrapper.
import { spawn, execFileSync } from 'node:child_process';
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const out = resolve(root, args[0] ?? `build/qualification/${Date.now()}`);
const files = args.length > 1 ? args.slice(1) : readdirSync(resolve(root, 'test')).filter(n => n.endsWith('.test.mjs')).sort();
for (const file of files) {
  if (!/^[\w-]+\.test\.mjs$/.test(file)) throw new Error(`not a test filename: ${file}`);
}
if (existsSync(out) && readdirSync(out).length) throw new Error(`qualification directory is not empty: ${out}`);
mkdirSync(out, { recursive: true });
const git = (...a) => execFileSync('git', a, { cwd: root, encoding: 'utf8' }).trim();
const record = { commit: git('rev-parse', 'HEAD'), dirty: git('status', '--porcelain') !== '',
  strict: true, started: new Date().toISOString(), files, results: [] };
const save = () => writeFileSync(resolve(out, 'results.json'), JSON.stringify(record, null, 2) + '\n');
save();
for (const file of files) {
  const fd = openSync(resolve(out, `${file}.log`), 'w'), start = Date.now();
  console.log(`START ${file}`);
  const child = spawn(process.execPath, ['--expose-gc', '--import', resolve(root, 'tools/lib/reclaim.mjs'),
    resolve(root, 'test', file)],
  { cwd: root, env: { ...process.env, STRICT: '1' }, stdio: ['ignore', fd, fd] });
  const exit = await new Promise((done, reject) => { child.on('error', reject); child.on('exit', (code, signal) => done({ code, signal })); });
  closeSync(fd);
  const log = readFileSync(resolve(out, `${file}.log`), 'utf8');
  const count = name => Number(log.match(new RegExp(`(?:ℹ |# )${name} (\\d+)`))?.[1] ?? 0);
  const row = { file, ...exit, tests: count('tests'), passed: count('pass'), failed: count('fail'),
    skipped: count('skipped'), seconds: Math.round((Date.now() - start) / 100) / 10 };
  record.results.push(row);
  console.log(`END ${file} ${JSON.stringify(row)}`);
  save();
}
record.finished = new Date().toISOString();
save();
process.exitCode = record.results.some(r => r.code !== 0) ? 1 : 0;
