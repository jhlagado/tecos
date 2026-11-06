// Erase types/imports only in the pinned Vea harness; use runCom exclusively.
import {readFileSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
const [source,runtime,out]=process.argv.slice(2);
const original=readFileSync(source,'utf8');
const stripped=stripTypeScriptTypes(original.replace(/^import .*;\r?\n/gm,''),{mode:'strip'});
writeFileSync(out,`import {createZ80Runtime} from ${JSON.stringify(pathToFileURL(resolve(runtime)).href)};\n`+stripped);
console.log(JSON.stringify({transform:'type erasure and imports for runCom only',logicPatches:0,unusedAssemblerEntry:'assembleFile unavailable; never invoke'}));
