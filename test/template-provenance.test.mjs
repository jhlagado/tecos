import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {verifyTemplates,verifyControlTemplate} from '../tools/template-provenance.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8'),core=read('src/generated/runtime.inc'),go=read('src/generated/goto.inc'),consoleSource=read('src/runtime/console.asm'),gotoSource=read('src/runtime/goto.asm');
const verified=verifyTemplates(core,go,consoleSource,gotoSource);assert.equal(verified.consoleBytes,390);assert.ok(verified.gotoBytes>0);
assert.throws(()=>verifyTemplates(core,go,consoleSource+'\n; unbuilt source edit\n',gotoSource),/source changed/);
assert.throws(()=>verifyTemplates(core,go,consoleSource,gotoSource+'\n; unbuilt source edit\n'),/source changed/);
const flip=text=>text.replace(/(  DB \$)([0-9A-F]{2})/,(_,a,b)=>a+(parseInt(b,16)^1).toString(16).padStart(2,'0').toUpperCase());
assert.throws(()=>verifyTemplates(flip(core),go,consoleSource,gotoSource),/payload changed|bytes changed/);
assert.throws(()=>verifyTemplates(core,flip(go),consoleSource,gotoSource),/payload changed|bytes changed/);
const wrongLink=go.replace(/(; Core SHA256:\n; )([0-9a-f])/,(_,a,b)=>a+(b==='0'?'1':'0'));
assert.throws(()=>verifyTemplates(core,wrongLink,consoleSource,gotoSource),/different console core/);
for(const [template,name]of [[go,'GOTOADDR'],[core,'RTENTRY'],[core,'RTLEN'],[go,'GOLEN'],[core,'RT_CTX'],[core,'RT_SRC'],[core,'RT_LIT'],[core,'RT_EOL']]){const changed=template.replace(new RegExp('('+name+' EQU \\$)([0-9A-F]+)'),(_,a,b)=>a+(parseInt(b,16)+1).toString(16).toUpperCase());assert.notEqual(changed,template);assert.throws(()=>verifyTemplates(template===core?changed:core,template===go?changed:go,consoleSource,gotoSource),/payload changed/);}
assert.throws(()=>verifyTemplates(core,go+'  db $00\n',consoleSource,gotoSource),/unexpected generated/);
console.log(JSON.stringify({check:'native-template-provenance',negativeControls:14,result:'pass',nativeExecutions:0}));

const control=read('src/generated/control.inc'),boot=Buffer.from(read('src/runtime/ctrlboot.asm')),library=Buffer.from(read('src/runtime/control.asm'));
assert.equal(verifyControlTemplate(control,core,go,boot,library).controlBytes,423);
assert.throws(()=>verifyControlTemplate(control,core,go,Buffer.concat([boot,Buffer.from(';edit')]),library),/source changed/);
assert.throws(()=>verifyControlTemplate(control,core,go,boot,Buffer.concat([library,Buffer.from(';edit')])),/source changed/);
assert.throws(()=>verifyControlTemplate(flip(control),core,go,boot,library),/payload changed|bytes changed/);
for(const [kind,template]of [['Core',core],['Transfer',go]]){const edited=control.replace(new RegExp('(; '+kind+' SHA256:\\n; )([0-9a-f])'),(_,a,b)=>a+(b==='0'?'1':'0'));assert.notEqual(edited,control);assert.throws(()=>verifyControlTemplate(edited,core,go,boot,library),/different/);}
for(const name of ['CT_PUSH','CT_NEXT']){const edited=control.replace(new RegExp('('+name+' EQU \\$)([0-9A-F]+)'),(_,a,b)=>a+(parseInt(b,16)+1).toString(16).toUpperCase());assert.notEqual(edited,control);assert.throws(()=>verifyControlTemplate(edited,core,go,boot,library),/payload changed/);}
assert.throws(()=>verifyControlTemplate(control+'  db $00\n',core,go,boot,library),/unexpected generated/);
console.log(JSON.stringify({check:'native-control-template-provenance',negativeControls:8,result:'pass',nativeExecutions:0}));
