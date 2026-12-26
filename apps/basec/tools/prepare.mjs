// Rebuild what build-rtl.mjs packages from the runtime's sources, after an
// edit to any of them: src/generated's console, transfer and control
// templates and their fixups, and the binding manifests in test/.
//
//   node tools/prepare.mjs
import {execFileSync} from 'node:child_process';
import {mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
const at=p=>fileURLToPath(new URL('../'+p,import.meta.url)),gen=n=>at('src/generated/'+n+'.inc'),work=n=>at('build/prepare/'+n);
mkdirSync(at('build/prepare'),{recursive:true});
const run=(name,...args)=>execFileSync(process.execPath,[at('tools/prepare-'+name+'.mjs'),...args],{stdio:'inherit'});
run('console-runtime',at('src/runtime/console.asm'),gen('runtime'),work('console.json'));
run('goto-runtime',work('console.json'),gen('goto'),work('goto.json'));
run('control-runtime',work('console.json'),work('goto.json'),gen('control'),work('control.json'));
run('template-fixups',gen('rtfix'),work('fixups.json'));
run('numeric-binding',work('numeric.inc'),at('test/numeric-binding.json'));
run('arithmetic-binding',work('arithmetic.inc'),at('test/arithmetic-binding.json'));
run('floor-binding',work('floor.inc'),at('test/floor-binding.json'));
run('logic-binding',at('test/logic-binding.json'));
